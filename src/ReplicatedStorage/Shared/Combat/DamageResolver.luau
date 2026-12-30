--!strict
--!optimize 2
-- DamageResolver.luau
-- Unified 7-step deterministic combat damage pipeline for "Cinder Vigil":
--   1) ChainDepth <= 3 proc guard
--   2) PRE_CALC (CombatEventBus:OnHit -> CanCrit / CritChance overrides, e.g. Blood Reaper vs Dusk 6)
--   3) Crit & Overcrit (>100% crit chance converts to +0.5% CritDamage per 1% excess)
--   4) MODIFY (status multipliers, armor shred / IgnoreArmorPercent, EliteDamageMult)
--   5) ON_APPLY (HP deduction, 70ms Hit-Flash, floating damage number hook, Knockback w/ 85% Boss resist)
--   6) Instant Execute check (non-boss HP/MaxHP <= threshold; bosses/elites take +25% bonus instead)
--   7) POST_EFFECT (OnHit, OnCrit, single-fire OnKill guarded by target.isDead = true, Doom explosion cap)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")

local CombatEventBus = require(Systems:WaitForChild("CombatEventBus"))
local StatusEffectManager = require(script.Parent:WaitForChild("StatusEffectManager"))

local DamageResolver = {}
DamageResolver.__index = DamageResolver

export type DamageRequest = {
	SourceId: string,
	Target: any,
	BaseDamage: number,
	Schools: { string }?,
	HitPos: Vector3?,
	IsProc: boolean?,
	IsDoT: boolean?,
	DoTStatus: StatusEffectManager.StatusId?,
	ChainDepth: number?,
	BonusCritChance: number?,
	IgnoreArmorPercent: number?,
	BonusDamageMult: number?,
	ExecuteThreshold: number?,
	Knockback: number?,
	KnockbackDir: Vector3?,
	CanCritOverride: boolean?,
	StatusToApply: { { Status: StatusEffectManager.StatusId, Stacks: number?, Duration: number?, BonusMult: number? } }?,
}

export type DamageResult = {
	Applied: boolean,
	FinalDamage: number,
	IsCrit: boolean,
	Killed: boolean,
	Executed: boolean,
	DoomDetonated: boolean,
	DoomExplosionDamage: number,
}

export type DamageCallbacks = {
	OnDamageNumber: ((pos: Vector3, amount: number, isCrit: boolean, isDoT: boolean, colorHex: string, executed: boolean) -> ())?,
	OnDoomExplosion: ((pos: Vector3, damage: number, radius: number, sourceId: string, chainDepth: number) -> ())?,
}

export type ResolverInstance = {
	_bus: CombatEventBus.BusInstance,
	_statuses: StatusEffectManager.StatusManagerInstance,
	_callbacks: DamageCallbacks?,
	_rng: Random,
	_scratchStatuses: { [string]: number },
	DealDamage: (self: ResolverInstance, req: DamageRequest, stats: any) -> DamageResult,
	SetCallbacks: (self: ResolverInstance, callbacks: DamageCallbacks?) -> (),
}

local BOSS_KNOCKBACK_RESIST = 0.85
local HIT_FLASH_DURATION = 0.07 -- 70 ms
local NORMAL_DMG_HEX = "#DCE4EE"
local CRIT_DMG_HEX = "#F5B942"
local EXECUTE_DMG_HEX = "#FF3B5C"

local EMPTY_RESULT: DamageResult = {
	Applied = false,
	FinalDamage = 0,
	IsCrit = false,
	Killed = false,
	Executed = false,
	DoomDetonated = false,
	DoomExplosionDamage = 0,
}

function DamageResolver.new(
	bus: CombatEventBus.BusInstance?,
	statuses: StatusEffectManager.StatusManagerInstance?,
	callbacks: DamageCallbacks?
): ResolverInstance
	local b = bus or CombatEventBus.GetDefault()
	local self = setmetatable({
		_bus = b,
		_statuses = statuses or StatusEffectManager.new(b),
		_callbacks = callbacks,
		_rng = Random.new(),
		_scratchStatuses = {} :: { [string]: number },
	}, DamageResolver)
	return (self :: any) :: ResolverInstance
end

function DamageResolver.SetCallbacks(self: ResolverInstance, callbacks: DamageCallbacks?)
	self._callbacks = callbacks
end

function DamageResolver.DealDamage(self: ResolverInstance, req: DamageRequest, stats: any): DamageResult
	local target = req.Target
	if not target then
		return EMPTY_RESULT
	end
	if target.isDead or target.IsDead or (target.hp ~= nil and target.hp <= 0) then
		return EMPTY_RESULT
	end

	-- Step 1: Proc overload guard (ChainDepth <= 3)
	local chainDepth = req.ChainDepth or 0
	if chainDepth > CombatEventBus.MAX_EVENT_DEPTH then
		return EMPTY_RESULT
	end

	local isBoss = (target.isBoss == true) or (target.IsBoss == true) or (target.flags == 2) or (target.isStageBoss == true)
	local isElite = (target.isElite == true) or (target.IsElite == true) or (target.flags == 1)
	local isDoT = (req.IsDoT == true)
	local hitPos = req.HitPos or Vector3.new(target.x or 0, 0, target.z or 0)
	local P = CombatEventBus.Priority

	local rawCritChance = (if stats and stats.RawCritChance ~= nil then stats.RawCritChance else (if stats and stats.CritChance then stats.CritChance else 0.05))
		+ (req.BonusCritChance or 0)
	local canCrit = if req.CanCritOverride ~= nil then req.CanCritOverride else (if stats and stats.CanCrit ~= nil then stats.CanCrit else true)
	if isDoT then
		canCrit = false
	end

	local baseDmg = math.max(1, req.BaseDamage * (if isDoT then 1.0 else (if stats and stats.DamageMult then stats.DamageMult else 1.0)))

	-- Step 2: Build HitContext and emit PRE_CALC
	local ctx: any = {
		SourceId = req.SourceId,
		Target = target,
		BaseDamage = baseDmg,
		FinalDamage = baseDmg,
		IsCrit = false,
		CanCrit = canCrit,
		CritChance = rawCritChance,
		Schools = req.Schools or {},
		HitPos = hitPos,
		IsProc = req.IsProc == true,
		IsDoT = isDoT,
		ChainDepth = chainDepth,
		IgnoreArmorPercent = req.IgnoreArmorPercent or 0,
		BonusDamageMult = req.BonusDamageMult or 1.0,
		WasExecuted = false,
	}

	self._bus:Emit("OnHit", ctx, P.PRE_CALC)

	-- Step 3: Crit & Overcrit resolution (CanCrit == false ALWAYS beats CritChance == 1.0!)
	local isCrit = false
	local critMult = 1.0
	if ctx.CanCrit ~= false and not isDoT then
		local effRawCrit = math.max(0, ctx.CritChance or 0)
		local rollChance = math.min(1.0, effRawCrit)
		if rollChance >= 1.0 or (rollChance > 0 and self._rng:NextNumber() < rollChance) then
			isCrit = true
			local baseCritDmg = if stats and stats.CritDamage then stats.CritDamage else 1.75
			local overcritBonus = math.max(0, effRawCrit - 1.0) * 0.5
			critMult = baseCritDmg + overcritBonus
		end
	end
	ctx.IsCrit = isCrit

	-- Step 4: Target modifiers (MODIFY bucket + statuses + armor + elite/boss mult)
	self._bus:Emit("OnHit", ctx, P.MODIFY)

	local statusMult = self._statuses:GetIncomingDamageMult(target, stats)
	local eliteMult = if (isBoss or isElite) and stats and stats.EliteDamageMult then stats.EliteDamageMult else 1.0
	local dmg = ctx.BaseDamage * critMult * (ctx.BonusDamageMult or 1.0) * statusMult * eliteMult

	-- Target armor mitigation minus IgnoreArmorPercent & Plague armor shred
	local targetArmor = target.armor or 0
	if targetArmor > 0 then
		local plagueShred = self._statuses:GetArmorReductionPct(target)
		local ignorePct = math.clamp((ctx.IgnoreArmorPercent or 0) + plagueShred, 0, 1.0)
		local effArmor = targetArmor * (1 - ignorePct)
		dmg = math.max(1, dmg - effArmor)
	end

	-- Execute threshold bonus (+25% for Bosses & Elites below threshold)
	local executeThreshold = math.max(
		req.ExecuteThreshold or 0,
		if stats and stats.ExecuteThreshold then stats.ExecuteThreshold else 0
	)
	local maxHp = math.max(1, target.maxHp or target.hp or 1)
	if (isBoss or isElite) and executeThreshold > 0 and (target.hp / maxHp) <= executeThreshold then
		dmg *= 1.25
	end

	local finalDmg = math.max(1, math.floor(dmg + 0.5))
	ctx.FinalDamage = finalDmg

	-- Step 5: ON_APPLY (deduct HP, 70ms Hit-Flash, Knockback w/ 85% boss resist)
	self._bus:Emit("OnHit", ctx, P.ON_APPLY)
	finalDmg = math.max(1, math.floor((ctx.FinalDamage or finalDmg) + 0.5))

	-- Apply attached statuses BEFORE deducting HP so 1-shot kills still register freshly applied Doom/Burn/Chill on OnKill!
	if req.StatusToApply then
		for i = 1, #req.StatusToApply do
			local sa = req.StatusToApply[i]
			self._statuses:ApplyStatus({
				Target = target,
				Status = sa.Status,
				Stacks = sa.Stacks,
				Duration = sa.Duration,
				BaseHitDamage = req.BaseDamage,
				SourceId = req.SourceId,
				IsProc = req.IsProc,
				ChainDepth = chainDepth,
				BonusMult = sa.BonusMult,
			}, stats)
		end
	end

	target.hp = (target.hp or maxHp) - finalDmg
	target.hitFlashTimer = HIT_FLASH_DURATION

	-- Apply Knockback
	local kb = req.Knockback or 0
	if kb > 0 and not isDoT and target.hp > 0 then
		local kbMult = if stats and stats.KnockbackMult then stats.KnockbackMult else 1.0
		local resist = if isBoss then (1 - BOSS_KNOCKBACK_RESIST) else (target.kbResist or 1.0)
		local effKb = kb * kbMult * resist
		if effKb > 0.05 and req.KnockbackDir then
			local dir = req.KnockbackDir
			local len = math.sqrt(dir.X * dir.X + dir.Z * dir.Z)
			if len > 1e-4 then
				target.x = (target.x or 0) + (dir.X / len) * effKb * 0.25
				target.z = (target.z or 0) + (dir.Z / len) * effKb * 0.25
			end
		end
	end

	-- Step 6: Instant Execute check (non-bosses only)
	local executed = false
	if not isBoss and not isElite and executeThreshold > 0 and target.hp > 0 then
		if (target.hp / maxHp) <= executeThreshold then
			target.hp = 0
			executed = true
			ctx.WasExecuted = true
		end
	end

	-- Spawn floating damage number
	if self._callbacks and self._callbacks.OnDamageNumber then
		local hex = NORMAL_DMG_HEX
		if executed then
			hex = EXECUTE_DMG_HEX
		elseif isCrit then
			hex = CRIT_DMG_HEX
		elseif isDoT and req.DoTStatus then
			local sc = StatusEffectManager.Config[req.DoTStatus]
			if sc then
				hex = sc.ColorHex
			end
		end
		self._callbacks.OnDamageNumber(hitPos, finalDmg, isCrit, isDoT, hex, executed)
	end

	-- Step 7: POST_EFFECT (OnHit, OnCrit, single-fire OnKill guarded by IsDead = true)
	self._bus:Emit("OnHit", ctx, P.POST_EFFECT)
	if isCrit then
		self._bus:Emit("OnCrit", ctx)
	end

	local killed = false
	local doomDetonated = false
	local doomDmg = 0

	if target.hp <= 0 and not target.isDead and not target.IsDead then
		-- Strict single-fire guard BEFORE emitting OnKill (prevents double corpse explosion!)
		target.isDead = true
		target.IsDead = true
		killed = true

		local activeSnapshot = self._statuses:GetActiveStatuses(target, self._scratchStatuses)
		local hasDoom = (activeSnapshot.Doom or 0) > 0
		if hasDoom and chainDepth < CombatEventBus.MAX_EVENT_DEPTH then
			local weaponBase = self._statuses:GetDoomBaseDamage(target)
			local rawExplosion = maxHp * StatusEffectManager.DOOM_EXPLOSION_HP_PCT
			local capExplosion = weaponBase * StatusEffectManager.DOOM_EXPLOSION_BASE_CAP_MULT
			doomDmg = math.max(1, math.floor(math.min(rawExplosion, capExplosion) + 0.5))
			doomDetonated = true
		end

		-- Copy snapshot into KillContext so nested procs don't overwrite _scratchStatuses
		local killStatuses: { [string]: number } = {}
		for k, v in pairs(activeSnapshot) do
			killStatuses[k] = v
		end

		self._statuses:ClearTarget(target)

		local killCtx: CombatEventBus.KillContext = {
			Target = target,
			KillPos = Vector3.new(target.x or hitPos.X, 0, target.z or hitPos.Z),
			MaxHP = maxHp,
			IsElite = isElite,
			IsBoss = isBoss,
			ActiveStatuses = killStatuses,
			KillerSourceId = req.SourceId,
			ChainDepth = chainDepth,
		}
		self._bus:Emit("OnKill", killCtx)

		if doomDetonated and self._callbacks and self._callbacks.OnDoomExplosion then
			self._callbacks.OnDoomExplosion(killCtx.KillPos, doomDmg, 11, req.SourceId, chainDepth + 1)
		end
	end

	return {
		Applied = true,
		FinalDamage = finalDmg,
		IsCrit = isCrit,
		Killed = killed,
		Executed = executed,
		DoomDetonated = doomDetonated,
		DoomExplosionDamage = doomDmg,
	}
end

return DamageResolver
