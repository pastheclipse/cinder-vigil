--!strict
--!optimize 2
-- StatusEffectManager.luau
-- Deterministic 7-status engine (Bleed, Burn, Chill, Freeze, Shock, Doom, Plague)
-- Batched 0.25s DoT ticking scaled by DoTTickRateMult, Boss Diminishing Returns & caps,
-- zero-alloc active mob list, integrated with CombatEventBus (ChainDepth <= 3).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")

local CombatEventBus = require(Systems:WaitForChild("CombatEventBus"))

local StatusEffectManager = {}
StatusEffectManager.__index = StatusEffectManager

export type StatusId = "Bleed" | "Burn" | "Chill" | "Freeze" | "Shock" | "Doom" | "Plague"

export type StatusEntry = {
	Stacks: number,
	Remaining: number,
	MaxDuration: number,
	BaseHitDamage: number, -- snapshot of hit base damage for DoT / Doom cap
	SourceId: string,
	BonusMult: number, -- e.g. Ash 6 stacking burn bonus
}

export type MobStatusState = {
	Mob: any,
	Effects: { [string]: StatusEntry },
	FreezeImmuneUntil: number,
	ShockImmuneUntil: number,
	BrittleUntil: number, -- Boss 3-stack Chill replacement (+20% damage taken for 3.0s)
	LastX: number,
	LastZ: number,
	IsMoving: boolean,
	ActiveIndex: number,
}

export type StatusApplyRequest = {
	Target: any,
	Status: StatusId,
	Stacks: number?,
	Duration: number?,
	BaseHitDamage: number?,
	SourceId: string?,
	IsProc: boolean?,
	ChainDepth: number?,
	BonusMult: number?,
}

export type DoTTickCallback = (target: any, status: StatusId, damage: number, sourceId: string, stacks: number) -> ()

export type StatusManagerInstance = {
	_bus: CombatEventBus.BusInstance,
	_states: { [any]: MobStatusState },
	_activeList: { MobStatusState },
	_tickAccum: number,
	_clock: number,
	ApplyStatus: (self: StatusManagerInstance, req: StatusApplyRequest, stats: any?) -> boolean,
	Tick: (self: StatusManagerInstance, dt: number, stats: any?, onDoTDamage: DoTTickCallback?) -> (),
	GetStacks: (self: StatusManagerInstance, target: any, status: StatusId) -> number,
	HasStatus: (self: StatusManagerInstance, target: any, status: StatusId) -> boolean,
	GetActiveStatuses: (self: StatusManagerInstance, target: any, outTable: { [string]: number }?) -> { [string]: number },
	GetDoomBaseDamage: (self: StatusManagerInstance, target: any) -> number,
	GetBurnBaseDamage: (self: StatusManagerInstance, target: any) -> number,
	GetMoveSpeedMult: (self: StatusManagerInstance, target: any) -> number,
	GetIncomingDamageMult: (self: StatusManagerInstance, target: any, stats: any?) -> number,
	GetArmorReductionPct: (self: StatusManagerInstance, target: any) -> number,
	IsFrozen: (self: StatusManagerInstance, target: any) -> boolean,
	IsShocked: (self: StatusManagerInstance, target: any) -> boolean,
	IsImmobilized: (self: StatusManagerInstance, target: any) -> boolean,
	ClearTarget: (self: StatusManagerInstance, target: any) -> (),
	ResetAll: (self: StatusManagerInstance) -> (),
	GetTrackedCount: (self: StatusManagerInstance) -> number,
}

StatusEffectManager.TICK_INTERVAL = 0.25
StatusEffectManager.DOOM_EXPLOSION_HP_PCT = 0.25
StatusEffectManager.DOOM_EXPLOSION_BASE_CAP_MULT = 6.0 -- 600% of weapon base damage cap

StatusEffectManager.Config = {
	Bleed = { MaxStacks = 5, BaseDuration = 3.0, DotPctPerSec = 0.20, MovingBonus = 0.30, ColorHex = "#D93848" },
	Burn = { MaxStacks = 5, BaseDuration = 3.0, DotPctPerSec = 0.25, ColorHex = "#F28C38" },
	Chill = { MaxStacks = 3, BaseDuration = 3.5, SlowPerStack = 0.14, BossMaxSlow = 0.20, BrittleDuration = 3.0, BrittleBonus = 0.20, ColorHex = "#56C2E6" },
	Freeze = { MaxStacks = 1, BaseDuration = 1.5, MaxDuration = 2.5, BossDRCooldown = 4.0, ColorHex = "#AEEBFF" },
	Shock = { MaxStacks = 1, BaseDuration = 0.30, MinDuration = 0.25, MaxDuration = 0.40, BossDRCooldown = 5.0, ColorHex = "#6B8CFF" },
	Doom = { MaxStacks = 1, BaseDuration = 5.0, IncomingDamageBonus = 0.20, ColorHex = "#F5B942" },
	Plague = { MaxStacks = 3, BaseDuration = 4.0, DotPctPerSec = 0.15, ArmorShredPerStack = 0.08, ColorHex = "#7FB069" },
}

local function isBossMob(target: any): boolean
	return (target.isBoss == true) or (target.IsBoss == true) or (target.flags == 2) or (target.isStageBoss == true)
end

local function isMobDead(target: any): boolean
	return (target.isDead == true) or (target.IsDead == true) or (target.hp ~= nil and target.hp <= 0)
end

function StatusEffectManager.new(bus: CombatEventBus.BusInstance?): StatusManagerInstance
	local self = setmetatable({
		_bus = bus or CombatEventBus.GetDefault(),
		_states = {} :: { [any]: MobStatusState },
		_activeList = {} :: { MobStatusState },
		_tickAccum = 0,
		_clock = 0,
	}, StatusEffectManager)
	return (self :: any) :: StatusManagerInstance
end

local function getOrCreateState(self: StatusManagerInstance, target: any): MobStatusState
	local st = self._states[target]
	if st then
		return st
	end
	local list = self._activeList
	local idx = #list + 1
	st = {
		Mob = target,
		Effects = {},
		FreezeImmuneUntil = -10,
		ShockImmuneUntil = -10,
		BrittleUntil = -10,
		LastX = target.x or 0,
		LastZ = target.z or 0,
		IsMoving = false,
		ActiveIndex = idx,
	}
	self._states[target] = st
	list[idx] = st
	return st
end

local function removeStateByIndex(self: StatusManagerInstance, idx: number)
	local list = self._activeList
	local lastIdx = #list
	local st = list[idx]
	if not st then
		return
	end
	self._states[st.Mob] = nil
	if idx ~= lastIdx then
		local swapped = list[lastIdx]
		list[idx] = swapped
		swapped.ActiveIndex = idx
	end
	list[lastIdx] = nil
end

function StatusEffectManager.ApplyStatus(self: StatusManagerInstance, req: StatusApplyRequest, stats: any?): boolean
	local target = req.Target
	if not target or isMobDead(target) then
		return false
	end
	local chainDepth = req.ChainDepth or 0
	if chainDepth > CombatEventBus.MAX_EVENT_DEPTH then
		return false
	end

	local status = req.Status
	local cfg = StatusEffectManager.Config[status]
	if not cfg then
		return false
	end

	local st = getOrCreateState(self, target)
	local now = self._clock
	local isBoss = isBossMob(target)
	local durationMult = if stats and stats.DurationMultiplier then stats.DurationMultiplier else 1.0
	local controlMult = if stats and stats.ControlDurationMult then stats.ControlDurationMult else 1.0
	local chillMult = if stats and stats.ChillBuildupMult then stats.ChillBuildupMult else 1.0

	-- Diminishing Returns & Boss Control Immunity checks
	if status == "Freeze" then
		if isBoss then
			-- Bosses cannot be hard-frozen: convert to Brittle (+20% damage taken for 3s) respecting DR
			if now < st.FreezeImmuneUntil then
				return false
			end
			st.BrittleUntil = math.max(st.BrittleUntil, now + StatusEffectManager.Config.Chill.BrittleDuration)
			st.FreezeImmuneUntil = now + StatusEffectManager.Config.Freeze.BossDRCooldown
			return true
		end
		if now < st.FreezeImmuneUntil then
			return false
		end
	elseif status == "Shock" then
		if isBoss and now < st.ShockImmuneUntil then
			return false
		end
	end

	local addStacks = req.Stacks or 1
	if status == "Chill" and chillMult > 1.0 and addStacks == 1 then
		-- Probabilistic extra Chill buildup from Frost 2 (+30% buildup rate)
		local extra = chillMult - 1.0
		if math.random() < extra then
			addStacks += 1
		end
	end

	local baseDur = req.Duration or cfg.BaseDuration
	local finalDur = baseDur
	if status == "Freeze" then
		finalDur = math.min(StatusEffectManager.Config.Freeze.MaxDuration, baseDur * controlMult)
	elseif status == "Shock" then
		finalDur = math.clamp(baseDur * controlMult, StatusEffectManager.Config.Shock.MinDuration, StatusEffectManager.Config.Shock.MaxDuration)
	elseif status == "Chill" then
		finalDur = baseDur * controlMult
	else
		finalDur = baseDur * durationMult
	end

	local existing = st.Effects[status]
	local newStacks = math.min(cfg.MaxStacks, (if existing then existing.Stacks else 0) + addStacks)

	-- Chill 3rd-stack shatter rule: resets Chill and triggers Freeze (or Brittle on bosses)
	if status == "Chill" and newStacks >= 3 then
		st.Effects.Chill = nil
		if isBoss then
			st.BrittleUntil = math.max(st.BrittleUntil, now + StatusEffectManager.Config.Chill.BrittleDuration)
		else
			self:ApplyStatus({
				Target = target,
				Status = "Freeze",
				Stacks = 1,
				Duration = StatusEffectManager.Config.Freeze.BaseDuration,
				BaseHitDamage = req.BaseHitDamage,
				SourceId = req.SourceId,
				IsProc = true,
				ChainDepth = chainDepth + 1,
			}, stats)
		end
		self._bus:Emit("OnStatusApplied", {
			Target = target,
			Status = "Chill",
			Stacks = 3,
			Duration = finalDur,
			IsProc = req.IsProc == true,
			ChainDepth = chainDepth,
		})
		return true
	end

	if existing then
		existing.Stacks = newStacks
		existing.Remaining = math.max(existing.Remaining, finalDur)
		existing.MaxDuration = math.max(existing.MaxDuration, finalDur)
		if req.BaseHitDamage and req.BaseHitDamage > existing.BaseHitDamage then
			existing.BaseHitDamage = req.BaseHitDamage
		end
		if req.SourceId then
			existing.SourceId = req.SourceId
		end
		if req.BonusMult and req.BonusMult > existing.BonusMult then
			existing.BonusMult = req.BonusMult
		end
	else
		st.Effects[status] = {
			Stacks = newStacks,
			Remaining = finalDur,
			MaxDuration = finalDur,
			BaseHitDamage = math.max(1, req.BaseHitDamage or 10),
			SourceId = req.SourceId or "status",
			BonusMult = req.BonusMult or 1.0,
		}
	end

	if status == "Shock" and isBoss then
		st.ShockImmuneUntil = now + finalDur + StatusEffectManager.Config.Shock.BossDRCooldown
	end

	-- Mirror status flags onto mob for fast client sync / VFX readout
	if not target.statuses then
		target.statuses = {}
	end
	target.statuses[status] = newStacks

	self._bus:Emit("OnStatusApplied", {
		Target = target,
		Status = status,
		Stacks = newStacks,
		Duration = finalDur,
		IsProc = req.IsProc == true,
		ChainDepth = chainDepth,
	})
	return true
end

function StatusEffectManager.Tick(self: StatusManagerInstance, dt: number, stats: any?, onDoTDamage: DoTTickCallback?)
	if dt <= 0 then
		return
	end
	self._clock += dt
	local now = self._clock
	local dotRateMult = if stats and stats.DoTTickRateMult then stats.DoTTickRateMult else 1.0
	local bleedMult = if stats and stats.BleedDamageMult then stats.BleedDamageMult else 1.0
	local burnMult = if stats and stats.BurnDamageMult then stats.BurnDamageMult else 1.0

	self._tickAccum += dt * dotRateMult
	local doTicks = 0
	local interval = StatusEffectManager.TICK_INTERVAL
	while self._tickAccum >= interval do
		self._tickAccum -= interval
		doTicks += 1
	end

	local list = self._activeList
	local i = #list
	while i >= 1 do
		local st = list[i]
		local mob = st.Mob
		if not mob or isMobDead(mob) then
			removeStateByIndex(self, i)
			i -= 1
			continue
		end

		-- Track enemy movement for Bleed +30% moving bonus
		local mx, mz = mob.x or 0, mob.z or 0
		local dx = mx - st.LastX
		local dz = mz - st.LastZ
		st.IsMoving = (dx * dx + dz * dz) > 0.0004
		st.LastX = mx
		st.LastZ = mz

		local hasAnyActive = (now < st.BrittleUntil) or (now < st.FreezeImmuneUntil) or (now < st.ShockImmuneUntil)
		local effects = st.Effects

		for statusName, entry in pairs(effects) do
			entry.Remaining -= dt
			if entry.Remaining <= 0 then
				effects[statusName] = nil
				if mob.statuses then
					mob.statuses[statusName] = nil
				end
				-- Grant Freeze DR cooldown after unfreeze
				if statusName == "Freeze" then
					st.FreezeImmuneUntil = now + StatusEffectManager.Config.Freeze.BossDRCooldown
				end
			else
				hasAnyActive = true
				if doTicks > 0 and onDoTDamage then
					local tickDmg = 0
					if statusName == "Bleed" then
						local perSec = entry.BaseHitDamage * StatusEffectManager.Config.Bleed.DotPctPerSec * entry.Stacks * bleedMult
						if st.IsMoving then
							perSec *= (1 + StatusEffectManager.Config.Bleed.MovingBonus)
						end
						tickDmg = perSec * interval * doTicks * entry.BonusMult
					elseif statusName == "Burn" then
						local perSec = entry.BaseHitDamage * StatusEffectManager.Config.Burn.DotPctPerSec * entry.Stacks * burnMult
						tickDmg = perSec * interval * doTicks * entry.BonusMult
					elseif statusName == "Plague" then
						local perSec = entry.BaseHitDamage * StatusEffectManager.Config.Plague.DotPctPerSec * entry.Stacks
						tickDmg = perSec * interval * doTicks * entry.BonusMult
					end
					if tickDmg > 0 then
						onDoTDamage(mob, statusName :: StatusId, math.max(1, tickDmg), entry.SourceId, entry.Stacks)
						if isMobDead(mob) then
							break
						end
					end
				end
			end
		end

		if not hasAnyActive or isMobDead(mob) then
			removeStateByIndex(self, i)
		end
		i -= 1
	end
end

function StatusEffectManager.GetStacks(self: StatusManagerInstance, target: any, status: StatusId): number
	local st = self._states[target]
	if not st then
		return 0
	end
	local e = st.Effects[status]
	return if e then e.Stacks else 0
end

function StatusEffectManager.HasStatus(self: StatusManagerInstance, target: any, status: StatusId): boolean
	return self:GetStacks(target, status) > 0
end

function StatusEffectManager.GetActiveStatuses(
	self: StatusManagerInstance,
	target: any,
	outTable: { [string]: number }?
): { [string]: number }
	local out = outTable or {}
	table.clear(out)
	local st = self._states[target]
	if st then
		for k, e in pairs(st.Effects) do
			if e.Stacks > 0 and e.Remaining > 0 then
				out[k] = e.Stacks
			end
		end
	end
	return out
end

function StatusEffectManager.GetDoomBaseDamage(self: StatusManagerInstance, target: any): number
	local st = self._states[target]
	if st and st.Effects.Doom then
		return st.Effects.Doom.BaseHitDamage
	end
	return 20
end

function StatusEffectManager.GetBurnBaseDamage(self: StatusManagerInstance, target: any): number
	local st = self._states[target]
	if st and st.Effects.Burn then
		return st.Effects.Burn.BaseHitDamage * st.Effects.Burn.Stacks
	end
	return 15
end

function StatusEffectManager.IsFrozen(self: StatusManagerInstance, target: any): boolean
	return self:GetStacks(target, "Freeze") > 0
end

function StatusEffectManager.IsShocked(self: StatusManagerInstance, target: any): boolean
	return self:GetStacks(target, "Shock") > 0
end

function StatusEffectManager.IsImmobilized(self: StatusManagerInstance, target: any): boolean
	local st = self._states[target]
	if not st then
		return false
	end
	return (st.Effects.Freeze ~= nil) or (st.Effects.Shock ~= nil)
end

function StatusEffectManager.GetMoveSpeedMult(self: StatusManagerInstance, target: any): number
	local st = self._states[target]
	if not st then
		return 1.0
	end
	if st.Effects.Freeze or st.Effects.Shock then
		return 0.0
	end
	local chill = st.Effects.Chill
	if chill and chill.Stacks > 0 then
		local slow = chill.Stacks * StatusEffectManager.Config.Chill.SlowPerStack
		if isBossMob(target) then
			slow = math.min(slow, StatusEffectManager.Config.Chill.BossMaxSlow)
		else
			slow = math.min(slow, 0.42)
		end
		return math.max(0.2, 1.0 - slow)
	end
	return 1.0
end

function StatusEffectManager.GetIncomingDamageMult(self: StatusManagerInstance, target: any, stats: any?): number
	local st = self._states[target]
	if not st then
		return 1.0
	end
	local mult = 1.0
	if st.Effects.Doom then
		mult *= (1 + StatusEffectManager.Config.Doom.IncomingDamageBonus)
	end
	if st.Effects.Freeze and stats and stats.FrozenDamageMult and stats.FrozenDamageMult > 1.0 then
		mult *= stats.FrozenDamageMult
	end
	if (st.Effects.Doom or st.Effects.Plague) and stats and stats.DoomedDamageMult and stats.DoomedDamageMult > 1.0 then
		mult *= stats.DoomedDamageMult
	end
	if self._clock < st.BrittleUntil then
		mult *= (1 + StatusEffectManager.Config.Chill.BrittleBonus)
	end
	return mult
end

function StatusEffectManager.GetArmorReductionPct(self: StatusManagerInstance, target: any): number
	local st = self._states[target]
	if not st or not st.Effects.Plague then
		return 0
	end
	return math.min(0.24, st.Effects.Plague.Stacks * StatusEffectManager.Config.Plague.ArmorShredPerStack)
end

function StatusEffectManager.ClearTarget(self: StatusManagerInstance, target: any)
	local st = self._states[target]
	if st then
		removeStateByIndex(self, st.ActiveIndex)
	end
	if target and target.statuses then
		table.clear(target.statuses)
	end
end

function StatusEffectManager.ResetAll(self: StatusManagerInstance)
	table.clear(self._states)
	table.clear(self._activeList)
	self._tickAccum = 0
	self._clock = 0
end

function StatusEffectManager.GetTrackedCount(self: StatusManagerInstance): number
	return #self._activeList
end

return StatusEffectManager
