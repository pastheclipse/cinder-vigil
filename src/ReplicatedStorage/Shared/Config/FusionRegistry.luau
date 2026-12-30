--!strict
-- FusionRegistry.luau
-- 4 Legendary Hybrid Fusions (Wave >= 7, both base weapons MaxLevel, frees 1 weapon slot, +2 points to both Schools)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local ItemRegistry = require(Config:WaitForChild("ItemRegistry"))

local FusionRegistry = {}

export type FusionDef = {
	Id: string, WeaponA: string, WeaponB: string, UnlockWave: number, Schools: { string },
	AsciiId: string, IconKey: string, TitleRU: string, TitleEN: string, DescRU: string, DescEN: string, ColorHex: string,
	CombatStats: { dmg: number, cd: number, area: number, amount: number, speed: number, duration: number, pierce: number, knockback: number, bonusCrit: number?, lifesteal: boolean? },
}

FusionRegistry.Order = { "f_thermal_ruin", "f_sanguine_maelstrom", "f_dirge_flock", "f_phantom_execution" }

FusionRegistry.Fusions = {
	f_thermal_ruin = {
		Id = "f_thermal_ruin", WeaponA = "w_cinder_censer", WeaponB = "w_rime_shard", UnlockWave = 7, Schools = { "Ash", "Frost" },
		AsciiId = "la_borra", IconKey = "f_thermal_ruin", TitleRU = "Паровой Катаклизм", TitleEN = "Thermal Ruin",
		DescRU = "ГИБРИДНОЕ СЛИЯНИЕ: Запускает 3 спаренных огненно-ледяных метеора (КД 1.3с), вызывая «Термический Раскол» (×3.0 урона в радиусе 14 ст., Burn+Freeze). Освобождает 1 слот!",
		DescEN = "HYBRID FUSION: Launches 3 twin fire-and-ice meteors every 1.3s, inflicting Burn + Freeze and triggering Thermal Shatter (×3.0 dmg in 14 st). Frees 1 weapon slot!",
		ColorHex = "#FFF1C1",
		CombatStats = { dmg = 165, cd = 1.30, area = 2.10, amount = 3, speed = 44, duration = 2.6, pierce = 999, knockback = 12.0, bonusCrit = 0.25 },
	},
	f_sanguine_maelstrom = {
		Id = "f_sanguine_maelstrom", WeaponA = "w_cinder_lash", WeaponB = "w_tempest_signet", UnlockWave = 7, Schools = { "Blood", "Storm" },
		AsciiId = "bloody_stream", IconKey = "f_sanguine_maelstrom", TitleRU = "Багровая Буря", TitleEN = "Sanguine Maelstrom",
		DescRU = "ГИБРИДНОЕ СЛИЯНИЕ: Каждые 0.95с бьёт 360° алой дугой хлыста с кровавыми цепными молниями по 10 целям; криты лечат +2 ОЗ и оглушают. Освобождает 1 слот!",
		DescEN = "HYBRID FUSION: Every 0.95s sweeps a 360° crimson whip arc firing blood chain lightning across 10 foes; crits heal +2 HP and inflict Shock. Frees 1 weapon slot!",
		ColorHex = "#FFF1C1",
		CombatStats = { dmg = 152, cd = 0.95, area = 2.25, amount = 10, speed = 0, duration = 0.34, pierce = 999, knockback = 12.5, bonusCrit = 0.35, lifesteal = true },
	},
	f_dirge_flock = {
		Id = "f_dirge_flock", WeaponA = "w_murder_crows", WeaponB = "w_vespers_bell", UnlockWave = 7, Schools = { "Crypt", "Doom" },
		AsciiId = "heaven_sword", IconKey = "f_dirge_flock", TitleRU = "Похоронный Хор", TitleEN = "Dirge of the Flock",
		DescRU = "ГИБРИДНОЕ СЛИЯНИЕ: 6 золотисто-чёрных воронов вешают Рок и бьют набатом; смерть помеченного взрывается (25% ОЗ) и призывает ворона на 4с (кап 12). Освобождает 1 слот!",
		DescEN = "HYBRID FUSION: 6 gilded crows inflict Doom with mini-tolls; doomed kills detonate (25% MaxHP) and spawn 4s crows (cap 12). Frees 1 weapon slot!",
		ColorHex = "#FFF1C1",
		CombatStats = { dmg = 138, cd = 0.65, area = 2.00, amount = 6, speed = 46, duration = 4.0, pierce = 999, knockback = 8.5, bonusCrit = 0.25 },
	},
	f_phantom_execution = {
		Id = "f_phantom_execution", WeaponA = "w_dusk_stilettos", WeaponB = "w_executioner_cleaver", UnlockWave = 7, Schools = { "Dusk", "Iron" },
		AsciiId = "thousand_edge", IconKey = "f_phantom_execution", TitleRU = "Суд Гильотины", TitleEN = "Phantom Execution",
		DescRU = "ГИБРИДНОЕ СЛИЯНИЕ: Непрерывный поток пробивных стилетов (КД 0.16с); каждый 10-й крит или удар по цели <20% ОЗ обрушивает Гильотину с казнью. Освобождает 1 слот!",
		DescEN = "HYBRID FUSION: Relentless piercing stiletto stream (0.16s CD); every 10th crit or hit below 20% HP drops Vigil Guillotine with execution. Frees 1 weapon slot!",
		ColorHex = "#FFF1C1",
		CombatStats = { dmg = 78, cd = 0.16, area = 1.65, amount = 2, speed = 78, duration = 1.6, pierce = 5, knockback = 9.0, bonusCrit = 0.35 },
	},
} :: { [string]: FusionDef }

for _, fId in ipairs(FusionRegistry.Order) do
	local f = FusionRegistry.Fusions[fId]
	ItemRegistry.RegisterExternal({
		Id = f.Id, Category = "Fusion", Rarity = "Fusion", Schools = f.Schools, UnlockWave = f.UnlockWave,
		MaxLevel = 1, BaseWeight = 100, IconKey = f.IconKey, NameKey = "item_" .. f.Id .. "_name", DescKey = "item_" .. f.Id .. "_desc",
		TitleRU = f.TitleRU, TitleEN = f.TitleEN, DescRU = f.DescRU, DescEN = f.DescEN, ColorHex = f.ColorHex,
	})
	if not WeaponConfig.Evolutions[f.Id] then
		local cs = f.CombatStats
		WeaponConfig.Evolutions[f.Id] = {
			id = f.Id, asciiId = f.AsciiId, schools = f.Schools, rarity = "Fusion", isEvolution = true, isFusion = true,
			fusionPair = { f.WeaponA, f.WeaponB }, maxLevel = 1, colorHex = f.ColorHex, titleRU = f.TitleRU, titleEN = f.TitleEN,
			descRU = f.DescRU, descEN = f.DescEN, dmg = cs.dmg, cd = cs.cd, area = cs.area, amount = cs.amount,
			speed = cs.speed, duration = cs.duration, pierce = cs.pierce, knockback = cs.knockback,
			bonusCrit = cs.bonusCrit, lifesteal = cs.lifesteal,
			levels = { [1] = { dmg = cs.dmg, cd = cs.cd, area = cs.area, amount = cs.amount, speed = cs.speed, duration = cs.duration, pierce = cs.pierce, knockback = cs.knockback, descRU = f.DescRU, descEN = f.DescEN } },
		}
	end
end

function FusionRegistry.Get(id: string?): FusionDef?
	if not id then return nil end
	return FusionRegistry.Fusions[id]
end

function FusionRegistry.GetReadyFusions(weapons: { { id: string, lv: number, evolved: boolean? } }, currentWave: number): { FusionDef }
	local ready: { FusionDef } = {}
	local maxOwned: { [string]: boolean } = {}
	local hasFusion: { [string]: boolean } = {}
	for _, ws in ipairs(weapons) do
		if FusionRegistry.Fusions[ws.id] then hasFusion[ws.id] = true
		else
			local wDef = WeaponConfig.Weapons[ws.id]
			if wDef and ws.lv >= (wDef.maxLevel or 8) then maxOwned[ws.id] = true end
		end
	end
	for _, fId in ipairs(FusionRegistry.Order) do
		local f = FusionRegistry.Fusions[fId]
		if not hasFusion[f.Id] and currentWave >= f.UnlockWave and maxOwned[f.WeaponA] and maxOwned[f.WeaponB] then
			table.insert(ready, f)
		end
	end
	return ready
end

return FusionRegistry