--!strict
--!optimize 2
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Systems = Shared:WaitForChild("Systems")
local SchoolConfig = require(Config:WaitForChild("SchoolConfig"))
local CombatEventBus = require(Systems:WaitForChild("CombatEventBus"))
local StatAggregator = require(Systems:WaitForChild("StatAggregator"))

local SchoolSynergies = {}
SchoolSynergies.__index = SchoolSynergies
export type InventoryItemStub = { Id: string, Category: string?, Schools: { string }? }
export type SchoolRuntimeHooks = {
	GetMaxHP: () -> number, GetHeroPos: () -> Vector3, AddBloodShield: (number, number) -> (number, number), ConsumeBloodShield: () -> number,
	SpawnCrimsonWave: (Vector3, number, number) -> (), SpawnAshExplosion: (Vector3, number, number, boolean, number) -> (),
	SpawnFrostNeedles: (Vector3, number, number, number) -> (), SpawnFreeLightning: (Vector3, number) -> (),
	SpawnShadowStiletto: (Vector3, number) -> (), SpawnPlagueWave: (Vector3, number, number, number) -> (),
	SpawnIronThornBurst: (Vector3, number, number) -> (), SetDuskGuaranteedCrit: (number) -> (),
}
export type SynergyState = {
	_bus: CombatEventBus.BusInstance, _stats: StatAggregator.Aggregator, _hooks: SchoolRuntimeHooks?,
	_counts: { [string]: number }, _tiers: { [string]: number }, _stormHitCounter: number, _lastBlood6Wave: number, _activeSubIds: { string },
	Recalculate: (self: SynergyState, uniqueItems: { InventoryItemStub }) -> { [string]: number },
	GetCounts: (self: SynergyState) -> { [string]: number }, GetTiers: (self: SynergyState) -> { [string]: number },
	GetTier: (self: SynergyState, schoolId: string) -> number, Reset: (self: SynergyState) -> (),
}

function SchoolSynergies.ComputeCounts(uniqueItems: { InventoryItemStub }): { [string]: number }
	local counts: { [string]: number } = {}
	for _, sId in ipairs(SchoolConfig.Order) do counts[sId] = 0 end
	local seenIds: { [string]: boolean } = {}
	for _, item in ipairs(uniqueItems) do
		if not item or not item.Id or seenIds[item.Id] then continue end
		seenIds[item.Id] = true
		local weight = if item.Category == "Fusion" then 2 else 1
		if item.Schools then
			for _, sId in ipairs(item.Schools) do
				if SchoolConfig.IsValid(sId) then counts[sId] = (counts[sId] or 0) + weight end
			end
		end
	end
	return counts
end

function SchoolSynergies.PreviewUnlockThresholds(currentCounts: { [string]: number }, candidate: InventoryItemStub, alreadyOwned: boolean): { { SchoolId: string, NewTier: number } }
	local unlocked: { { SchoolId: string, NewTier: number } } = {}
	if alreadyOwned or not candidate.Schools then return unlocked end
	local delta = if candidate.Category == "Fusion" then 2 else 1
	for _, sId in ipairs(candidate.Schools) do
		if SchoolConfig.IsValid(sId) then
			local cur = currentCounts[sId] or 0
			local newTier = SchoolConfig.GetActiveTier(cur + delta)
			if newTier > SchoolConfig.GetActiveTier(cur) then table.insert(unlocked, { SchoolId = sId, NewTier = newTier }) end
		end
	end
	return unlocked
end

function SchoolSynergies.new(bus: CombatEventBus.BusInstance, stats: StatAggregator.Aggregator, hooks: SchoolRuntimeHooks?): SynergyState
	local counts, tiers = {}, {}
	for _, sId in ipairs(SchoolConfig.Order) do counts[sId] = 0; tiers[sId] = 0 end
	local self = setmetatable({ _bus = bus, _stats = stats, _hooks = hooks, _counts = counts, _tiers = tiers, _stormHitCounter = 0, _lastBlood6Wave = -10, _activeSubIds = {} }, SchoolSynergies)
	return (self :: any) :: SynergyState
end

local function clearSubscriptions(self: SynergyState)
	for i = 1, #self._activeSubIds do self._bus:Unsubscribe(self._activeSubIds[i]) end
	table.clear(self._activeSubIds)
end
local function addSub(self: SynergyState, eventName: CombatEventBus.EventName, id: string, priority: number, icdSec: number, cb: (any) -> ())
	self._bus:Subscribe(eventName, id, priority, icdSec, cb)
	table.insert(self._activeSubIds, id)
end

function SchoolSynergies.Recalculate(self: SynergyState, uniqueItems: { InventoryItemStub }): { [string]: number }
	clearSubscriptions(self)
	local counts = SchoolSynergies.ComputeCounts(uniqueItems)
	self._counts = counts
	local mods: { StatAggregator.StatModifier } = {}
	local flags: { [string]: any } = {}
	local hooks = self._hooks
	local P = CombatEventBus.Priority
	for _, sId in ipairs(SchoolConfig.Order) do self._tiers[sId] = SchoolConfig.GetActiveTier(counts[sId] or 0) end

	local tBlood = self._tiers.Blood
	if tBlood >= 2 then table.insert(mods, { Stat = "HealPower", AddPct = 0.15 }); table.insert(mods, { Stat = "BleedDamageMult", AddPct = 0.15 }) end
	if tBlood >= 4 then
		table.insert(mods, { Stat = "BloodShieldCapPct", Flat = 0.30 })
		if hooks then
			addSub(self, "OnHeal", "synergy_blood_4_shield", P.POST_EFFECT, 0, function(ctx: CombatEventBus.HealContext)
				if ctx.Overflow and ctx.Overflow > 0 then
					local st = self._stats:GetStats()
					local newShield, maxShield = hooks.AddBloodShield(ctx.Overflow, st.BloodShieldCapPct)
					if tBlood >= 6 and maxShield > 0 and newShield >= maxShield then
						local now = os.clock()
						if (now - self._lastBlood6Wave) >= 1.5 then self._lastBlood6Wave = now; hooks.SpawnCrimsonWave(hooks.GetHeroPos(), maxShield * 2.0, 18) end
					end
				end
			end)
		end
	end
	if tBlood >= 6 and hooks then
		addSub(self, "OnTakeDamage", "synergy_blood_6_break", P.POST_EFFECT, 0, function(ctx: CombatEventBus.TakeDamageContext)
			if ctx.BlockedByShield and ctx.BlockedByShield > 0 then
				local now = os.clock()
				if (now - self._lastBlood6Wave) >= 1.5 then
					local st = self._stats:GetStats()
					local maxShield = hooks.GetMaxHP() * math.max(0.30, st.BloodShieldCapPct)
					if maxShield > 0 then self._lastBlood6Wave = now; hooks.SpawnCrimsonWave(hooks.GetHeroPos(), maxShield * 2.0, 18) end
				end
			end
		end)
	end

	local tAsh = self._tiers.Ash
	if tAsh >= 2 then table.insert(mods, { Stat = "BurnDamageMult", AddPct = 0.25 }) end
	if tAsh >= 4 and hooks then
		addSub(self, "OnKill", "synergy_ash_4_detonate", P.POST_EFFECT, 0.08, function(ctx: CombatEventBus.KillContext)
			local burnStacks = ctx.ActiveStatuses and ctx.ActiveStatuses.Burn or 0
			if burnStacks > 0 and ctx.ChainDepth < CombatEventBus.MAX_EVENT_DEPTH then
				hooks.SpawnAshExplosion(ctx.KillPos, math.max(12, ctx.MaxHP * 0.12) * 0.40 * math.min(5, burnStacks), 10, tAsh >= 6, ctx.ChainDepth + 1)
			end
		end)
	end

	local tFrost = self._tiers.Frost
	if tFrost >= 2 then table.insert(mods, { Stat = "ChillBuildupMult", AddPct = 0.30 }) end
	if tFrost >= 4 then flags.FrozenDamageMult = 1.5 end
	if tFrost >= 6 and hooks then
		addSub(self, "OnKill", "synergy_frost_6_shatter", P.POST_EFFECT, 0.12, function(ctx: CombatEventBus.KillContext)
			if (ctx.ActiveStatuses and ctx.ActiveStatuses.Freeze or 0) > 0 and ctx.ChainDepth < CombatEventBus.MAX_EVENT_DEPTH then
				hooks.SpawnFrostNeedles(ctx.KillPos, 6, 2, ctx.ChainDepth + 1)
			end
		end)
	end

	local tStorm = self._tiers.Storm
	if tStorm >= 2 then table.insert(mods, { Stat = "AttackSpeedMult", AddPct = 0.12 }) end
	if tStorm >= 4 then flags.ChainTargetsBonus = 2 end
	if tStorm >= 6 and hooks then
		addSub(self, "OnHit", "synergy_storm_6_bolt", P.POST_EFFECT, 0.25, function(ctx: CombatEventBus.HitContext)
			if ctx.IsProc or ctx.ChainDepth >= CombatEventBus.MAX_EVENT_DEPTH then return end
			self._stormHitCounter += 1
			if self._stormHitCounter >= 5 then self._stormHitCounter = 0; hooks.SpawnFreeLightning(ctx.HitPos, ctx.ChainDepth + 1) end
		end)
	end

	local tDusk = self._tiers.Dusk
	if tDusk >= 2 then table.insert(mods, { Stat = "CritChance", Flat = 0.10 }); table.insert(mods, { Stat = "PierceBonus", Flat = 1 }) end
	if tDusk >= 4 and hooks then
		addSub(self, "OnCrit", "synergy_dusk_4_stiletto", P.POST_EFFECT, 0.15, function(ctx: CombatEventBus.HitContext)
			if ctx.ChainDepth < CombatEventBus.MAX_EVENT_DEPTH then hooks.SpawnShadowStiletto(hooks.GetHeroPos(), ctx.ChainDepth + 1) end
		end)
	end
	if tDusk >= 6 and hooks then
		addSub(self, "OnDash", "synergy_dusk_6_dashcrit", P.POST_EFFECT, 0, function(ctx: CombatEventBus.DashContext)
			if ctx.Phase == "End" then hooks.SetDuskGuaranteedCrit(2.0) end
		end)
	end

	local tDoom = self._tiers.Doom
	if tDoom >= 2 then flags.DoomedDamageMult = 1.15 end
	if tDoom >= 6 then
		table.insert(mods, { Stat = "ExecuteThreshold", Flat = 0.25 })
		if hooks then
			addSub(self, "OnKill", "synergy_doom_6_plague", P.POST_EFFECT, 0.15, function(ctx: CombatEventBus.KillContext)
				if ctx.ChainDepth < CombatEventBus.MAX_EVENT_DEPTH and ctx.ActiveStatuses and ((ctx.ActiveStatuses.Doom or 0) > 0 or (ctx.ActiveStatuses.Plague or 0) > 0) then
					hooks.SpawnPlagueWave(ctx.KillPos, math.max(20, ctx.MaxHP * 0.20), 12, ctx.ChainDepth + 1)
				end
			end)
		end
	elseif tDoom >= 4 then
		table.insert(mods, { Stat = "ExecuteThreshold", Flat = 0.15 })
	end

	local tCrypt = self._tiers.Crypt
	if tCrypt >= 2 then table.insert(mods, { Stat = "SummonDurationMult", AddPct = 0.25 }) end
	if tCrypt >= 4 then flags.SummonsInheritCrit = true end
	if tCrypt >= 6 then flags.ExtraSummons = 1 end

	local tIron = self._tiers.Iron
	if tIron >= 2 then table.insert(mods, { Stat = "Armor", Flat = 3 }); table.insert(mods, { Stat = "KnockbackMult", AddPct = 0.25 }) end
	if tIron >= 4 and hooks then
		addSub(self, "OnTakeDamage", "synergy_iron_4_thorns", P.POST_EFFECT, 0.60, function(ctx: CombatEventBus.TakeDamageContext)
			if ctx.IsSelfDamage then return end
			hooks.SpawnIronThornBurst(hooks.GetHeroPos(), math.max(10, self._stats:GetStats().Armor * 3.0), 14)
		end)
	end
	if tIron >= 6 then flags.IronArmorToDamagePct = 0.04 end

	self._stats:SetSource("school_synergies", mods, flags)
	return counts
end

function SchoolSynergies.GetCounts(self: SynergyState): { [string]: number } return self._counts end
function SchoolSynergies.GetTiers(self: SynergyState): { [string]: number } return self._tiers end
function SchoolSynergies.GetTier(self: SynergyState, schoolId: string): number return self._tiers[schoolId] or 0 end
function SchoolSynergies.Reset(self: SynergyState)
	clearSubscriptions(self); self._stormHitCounter = 0; self._lastBlood6Wave = -10
	for _, sId in ipairs(SchoolConfig.Order) do self._counts[sId] = 0; self._tiers[sId] = 0 end
	self._stats:RemoveSource("school_synergies")
end
return SchoolSynergies