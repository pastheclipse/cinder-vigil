--!strict
--!optimize 2
local StatAggregator = {}
StatAggregator.__index = StatAggregator
StatAggregator.MIN_MAX_HP = 25
StatAggregator.MIN_COOLDOWN_MULT = 0.25
StatAggregator.MAX_BONUS_PROJECTILES = 10

export type StatKey = "MaxHP" | "Regen" | "HealPower" | "Armor" | "ArmorPercent" | "DamageMult" | "EliteDamageMult" | "AttackSpeedMult" | "CooldownMultiplier" | "CritChance" | "CritDamage" | "MoveSpeedMultiplier" | "AreaMultiplier" | "DurationMultiplier" | "ProjectileSpeedMult" | "BonusProjectiles" | "PierceBonus" | "KnockbackMult" | "PickupRadiusMult" | "Luck" | "GoldMult" | "XPMult" | "BleedDamageMult" | "BurnDamageMult" | "ChillBuildupMult" | "ControlDurationMult" | "DoTTickRateMult" | "SummonDamageMult" | "SummonDurationMult" | "DashCooldownMult" | "BloodShieldCapPct" | "ExecuteThreshold" | "BonusRevives"
export type StatModifier = { Stat: StatKey, Flat: number?, AddPct: number?, Mult: number? }
export type ComputedStats = {
	MaxHP: number, Regen: number, HealPower: number, Armor: number, ArmorPercent: number, DamageMult: number, EliteDamageMult: number, AttackSpeedMult: number, CooldownMultiplier: number, RawCritChance: number, CritChance: number, CritDamage: number, MoveSpeedMultiplier: number, AreaMultiplier: number, DurationMultiplier: number, ProjectileSpeedMult: number, BonusProjectiles: number, PierceBonus: number, KnockbackMult: number, PickupRadiusMult: number, Luck: number, GoldMult: number, XPMult: number, BleedDamageMult: number, BurnDamageMult: number, ChillBuildupMult: number, ControlDurationMult: number, DoTTickRateMult: number, SummonDamageMult: number, SummonDurationMult: number, DashCooldownMult: number, BloodShieldCapPct: number, ExecuteThreshold: number, BonusRevives: number,
	CanCrit: boolean, DashDisabled: boolean, SummonsInheritCrit: boolean, ExtraSummons: number, ChainTargetsBonus: number, FrozenDamageMult: number, DoomedDamageMult: number, IronArmorToDamagePct: number,
}
local DEFAULT_BASE: { [string]: number } = {
	MaxHP = 100, Regen = 0, HealPower = 1.0, Armor = 0, ArmorPercent = 0, DamageMult = 1.0, EliteDamageMult = 1.0, AttackSpeedMult = 1.0, CooldownMultiplier = 1.0, CritChance = 0.05, CritDamage = 1.75, MoveSpeedMultiplier = 1.0, AreaMultiplier = 1.0, DurationMultiplier = 1.0, ProjectileSpeedMult = 1.0, BonusProjectiles = 0, PierceBonus = 0, KnockbackMult = 1.0, PickupRadiusMult = 1.0, Luck = 0, GoldMult = 1.0, XPMult = 1.0, BleedDamageMult = 1.0, BurnDamageMult = 1.0, ChillBuildupMult = 1.0, ControlDurationMult = 1.0, DoTTickRateMult = 1.0, SummonDamageMult = 1.0, SummonDurationMult = 1.0, DashCooldownMult = 1.0, BloodShieldCapPct = 0.0, ExecuteThreshold = 0.0, BonusRevives = 0,
}
export type Aggregator = {
	_base: { [string]: number }, _sources: { [string]: { StatModifier } }, _flagSources: { [string]: { [string]: any } }, _cached: ComputedStats, _dirty: boolean,
	SetBase: (self: Aggregator, stat: StatKey, value: number) -> (),
	SetSource: (self: Aggregator, sourceId: string, mods: { StatModifier }, flags: { [string]: any }?) -> (),
	RemoveSource: (self: Aggregator, sourceId: string) -> (),
	ClearAllSources: (self: Aggregator) -> (),
	GetStats: (self: Aggregator) -> ComputedStats,
	ForceRecalculate: (self: Aggregator) -> ComputedStats,
}

local function compute(self: Aggregator): ComputedStats
	local flat: { [string]: number } = {}
	local addPct: { [string]: number } = {}
	local mult: { [string]: number } = {}
	for _, mods in pairs(self._sources) do
		for i = 1, #mods do
			local m = mods[i]
			local k = m.Stat
			if m.Flat and m.Flat ~= 0 then flat[k] = (flat[k] or 0) + m.Flat end
			if m.AddPct and m.AddPct ~= 0 then addPct[k] = (addPct[k] or 0) + m.AddPct end
			if m.Mult and m.Mult ~= 1 then mult[k] = (mult[k] or 1) * m.Mult end
		end
	end
	local function eval(k: string): number
		local base = self._base[k]
		if base == nil then base = DEFAULT_BASE[k] or 0 end
		return ((base + (flat[k] or 0)) * (1 + (addPct[k] or 0))) * (mult[k] or 1)
	end
	local canCrit, dashDisabled, summonsInheritCrit = true, false, false
	local extraSummons, chainTargetsBonus, frozenDamageMult, doomedDamageMult, ironArmorToDamagePct = 0, 0, 1.0, 1.0, 0.0
	for _, fl in pairs(self._flagSources) do
		if fl.CanCrit == false then canCrit = false end
		if fl.DashDisabled == true then dashDisabled = true end
		if fl.SummonsInheritCrit == true then summonsInheritCrit = true end
		if type(fl.ExtraSummons) == "number" then extraSummons += fl.ExtraSummons end
		if type(fl.ChainTargetsBonus) == "number" then chainTargetsBonus += fl.ChainTargetsBonus end
		if type(fl.FrozenDamageMult) == "number" then frozenDamageMult *= fl.FrozenDamageMult end
		if type(fl.DoomedDamageMult) == "number" then doomedDamageMult *= fl.DoomedDamageMult end
		if type(fl.IronArmorToDamagePct) == "number" then ironArmorToDamagePct += fl.IronArmorToDamagePct end
	end
	local armor = math.max(0, eval("Armor"))
	local armorPct = math.clamp(eval("ArmorPercent"), 0, 0.75)
	local dmgMult = math.max(0.1, eval("DamageMult") * (1 + armor * ironArmorToDamagePct))
	local atkSpd = math.max(0.25, eval("AttackSpeedMult"))
	local cdMult = math.max(StatAggregator.MIN_COOLDOWN_MULT, eval("CooldownMultiplier") / atkSpd)
	local rawCrit = math.max(0, eval("CritChance"))
	local effCrit = if canCrit then math.min(1.0, rawCrit) else 0
	local critDmg = math.max(1.0, eval("CritDamage") + math.max(0, rawCrit - 1.0) * 0.5)
	local out: ComputedStats = {
		MaxHP = math.max(StatAggregator.MIN_MAX_HP, math.floor(eval("MaxHP") + 0.5)),
		Regen = math.max(0, eval("Regen")), HealPower = math.max(0.1, eval("HealPower")),
		Armor = armor, ArmorPercent = armorPct, DamageMult = dmgMult, EliteDamageMult = math.max(0.25, eval("EliteDamageMult")),
		AttackSpeedMult = atkSpd, CooldownMultiplier = cdMult, RawCritChance = rawCrit, CritChance = effCrit, CritDamage = critDmg,
		MoveSpeedMultiplier = math.clamp(eval("MoveSpeedMultiplier"), 0.5, 2.4), AreaMultiplier = math.clamp(eval("AreaMultiplier"), 0.5, 3.0),
		DurationMultiplier = math.clamp(eval("DurationMultiplier"), 0.25, 3.5), ProjectileSpeedMult = math.clamp(eval("ProjectileSpeedMult"), 0.4, 3.0),
		BonusProjectiles = math.clamp(math.floor(eval("BonusProjectiles") + 0.0001), 0, StatAggregator.MAX_BONUS_PROJECTILES),
		PierceBonus = math.max(0, math.floor(eval("PierceBonus") + 0.0001)), KnockbackMult = math.clamp(eval("KnockbackMult"), 0.1, 4.0),
		PickupRadiusMult = math.clamp(eval("PickupRadiusMult"), 0.5, 5.0), Luck = math.max(0, eval("Luck")),
		GoldMult = math.max(0.1, eval("GoldMult")), XPMult = math.max(0.1, eval("XPMult")),
		BleedDamageMult = math.max(0.1, eval("BleedDamageMult")), BurnDamageMult = math.max(0.1, eval("BurnDamageMult")),
		ChillBuildupMult = math.max(0.1, eval("ChillBuildupMult")), ControlDurationMult = math.clamp(eval("ControlDurationMult"), 0.25, 3.0),
		DoTTickRateMult = math.clamp(eval("DoTTickRateMult"), 0.25, 3.5), SummonDamageMult = math.max(0.1, eval("SummonDamageMult")),
		SummonDurationMult = math.clamp(eval("SummonDurationMult"), 0.25, 3.5), DashCooldownMult = math.clamp(eval("DashCooldownMult"), 0.25, 2.5),
		BloodShieldCapPct = math.clamp(eval("BloodShieldCapPct"), 0, 0.75), ExecuteThreshold = math.clamp(eval("ExecuteThreshold"), 0, 0.35),
		BonusRevives = math.max(0, math.floor(eval("BonusRevives") + 0.0001)),
		CanCrit = canCrit, DashDisabled = dashDisabled, SummonsInheritCrit = summonsInheritCrit,
		ExtraSummons = math.max(0, math.floor(extraSummons)), ChainTargetsBonus = math.max(0, math.floor(chainTargetsBonus)),
		FrozenDamageMult = math.max(1.0, frozenDamageMult), DoomedDamageMult = math.max(1.0, doomedDamageMult), IronArmorToDamagePct = math.max(0, ironArmorToDamagePct),
	}
	self._cached = out
	self._dirty = false
	return out
end

function StatAggregator.new(initialBase: { [string]: number }?): Aggregator
	local baseCopy: { [string]: number } = {}
	for k, v in pairs(DEFAULT_BASE) do baseCopy[k] = v end
	if initialBase then for k, v in pairs(initialBase) do baseCopy[k] = v end end
	local self = setmetatable({ _base = baseCopy, _sources = {}, _flagSources = {}, _cached = nil :: any, _dirty = true }, StatAggregator)
	compute((self :: any) :: Aggregator)
	return (self :: any) :: Aggregator
end
function StatAggregator.SetBase(self: Aggregator, stat: StatKey, value: number) if self._base[stat] ~= value then self._base[stat] = value; self._dirty = true end end
function StatAggregator.SetSource(self: Aggregator, sourceId: string, mods: { StatModifier }, flags: { [string]: any }?)
	self._sources[sourceId] = mods; self._flagSources[sourceId] = flags; self._dirty = true
end
function StatAggregator.RemoveSource(self: Aggregator, sourceId: string)
	if self._sources[sourceId] ~= nil or self._flagSources[sourceId] ~= nil then self._sources[sourceId] = nil; self._flagSources[sourceId] = nil; self._dirty = true end
end
function StatAggregator.ClearAllSources(self: Aggregator) table.clear(self._sources); table.clear(self._flagSources); self._dirty = true end
function StatAggregator.GetStats(self: Aggregator): ComputedStats if self._dirty then return compute(self) end return self._cached end
function StatAggregator.ForceRecalculate(self: Aggregator): ComputedStats self._dirty = true; return compute(self) end
function StatAggregator.MitigateDamage(rawDamage: number, stats: ComputedStats): number
	if rawDamage <= 0 then return 0 end
	return math.max(1, math.floor((rawDamage - stats.Armor) * (1 - stats.ArmorPercent) + 0.5))
end
return StatAggregator