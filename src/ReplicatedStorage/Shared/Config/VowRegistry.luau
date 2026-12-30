--!strict
-- VowRegistry.luau
-- All 18 Vigil Vows (Beacon rewards) with conflict matrix metadata & RU/EN localization

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local ItemRegistry = require(Config:WaitForChild("ItemRegistry"))

local VowRegistry = {}

export type VowDef = {
	Id: string, Rarity: "Rare" | "Epic" | "Mythic" | "Cursed", Schools: { string }, IconKey: string,
	TitleRU: string, TitleEN: string, DescRU: string, DescEN: string, RiskRU: string?, RiskEN: string?,
	ColorHex: string, Bonuses: { [string]: number }?, Flags: { [string]: any }?,
	BlockedByRelics: { string }?, BlocksDrops: { string }?,
}

VowRegistry.Order = {
	"v_lone_blade", "v_immovable_bastion", "v_blood_reaper", "v_ricochet", "v_eclipse", "v_living_blood",
	"v_avarice", "v_glass_cannon", "v_necromancer", "v_thunderlord", "v_thorn_martyr", "v_ephemerality",
	"v_chain_plague", "v_black_mirror", "v_templar", "v_night_hunter", "v_last_breath", "v_reforge",
}

VowRegistry.Vows = {
	v_lone_blade = {
		Id = "v_lone_blade", Rarity = "Mythic", Schools = { "Dusk", "Iron" }, IconKey = "v_lone_blade",
		TitleRU = "Обет Одинокого Клинка", TitleEN = "Vow of the Lone Blade",
		DescRU = "При <= 2 занятых слотах оружия их урон и скорость атаки +90% (пересчитывается динамически).",
		DescEN = "While holding <= 2 weapon slots, weapon damage and attack speed gain +90% (dynamically toggled).",
		ColorHex = "#F5B942", Flags = { LoneBlade = true },
	},
	v_immovable_bastion = {
		Id = "v_immovable_bastion", Rarity = "Cursed", Schools = { "Iron", "Ash" }, IconKey = "v_immovable_bastion",
		TitleRU = "Обет Неподвижного Бастиона", TitleEN = "Vow of the Immovable Bastion",
		DescRU = "+6 Брони и +45% области всех атак.",
		DescEN = "+6 Armor and +45% Area for all attacks.",
		RiskRU = "Отключает Рывок (Shift).", RiskEN = "Disables Dash (Shift).",
		ColorHex = "#FF3B5C", Bonuses = { armor = 6, area = 0.45 }, Flags = { DashDisabled = true },
		BlocksDrops = { "r_faceless_veil", "r_frost_pendulum", "v_thunderlord" },
	},
	v_blood_reaper = {
		Id = "v_blood_reaper", Rarity = "Cursed", Schools = { "Blood", "Doom" }, IconKey = "v_blood_reaper",
		TitleRU = "Обет Кровавого Жнеца", TitleEN = "Vow of the Blood Reaper",
		DescRU = "+65% базового урона; каждое прямое попадание вешает Кровотечение.",
		DescEN = "+65% Base Damage; every direct hit inflicts Bleed.",
		RiskRU = "Отключает критические удары.", RiskEN = "Disables Critical Hits.",
		ColorHex = "#FF3B5C", Bonuses = { might = 0.65 }, Flags = { CanCrit = false, DirectHitsBleed = true },
		BlockedByRelics = { "r_sanguine_fang", "r_executioner_brand" },
		BlocksDrops = { "r_executioner_brand" },
	},
	v_ricochet = {
		Id = "v_ricochet", Rarity = "Epic", Schools = { "Dusk", "Storm" }, IconKey = "v_ricochet",
		TitleRU = "Обет Рикошета", TitleEN = "Vow of Ricochet",
		DescRU = "Все летящие снаряды отскакивают от границ видимого экрана до 2 раз.",
		DescEN = "All flying projectiles bounce off visible screen edges up to 2 times.",
		ColorHex = "#B56BFF", Flags = { ScreenRicochet = 2 },
	},
	v_eclipse = {
		Id = "v_eclipse", Rarity = "Mythic", Schools = { "Frost", "Ash" }, IconKey = "v_eclipse",
		TitleRU = "Обет Затмения", TitleEN = "Vow of the Eclipse",
		DescRU = "Наложение Озноба или Заморозки дополнительно накладывает 1 стак Горения.",
		DescEN = "Applying Chill or Freeze also inflicts 1 stack of Burn (up to 3 chain triggers).",
		ColorHex = "#F5B942", Flags = { ChillAppliesBurn = true },
	},
	v_living_blood = {
		Id = "v_living_blood", Rarity = "Epic", Schools = { "Blood" }, IconKey = "v_living_blood",
		TitleRU = "Обет Живой Крови", TitleEN = "Vow of Living Blood",
		DescRU = "Каждые 10 восстановленных ОЗ (включая избыток) выпускают кровавое копьё в ближайшего врага (80 урона).",
		DescEN = "Every 10 HP healed (including overheal) fires a blood lance at the nearest foe (80 base damage).",
		ColorHex = "#D93848", Flags = { LivingBlood = true },
	},
	v_avarice = {
		Id = "v_avarice", Rarity = "Cursed", Schools = { "Doom" }, IconKey = "v_avarice",
		TitleRU = "Обет Алчности", TitleEN = "Vow of Avarice",
		DescRU = "Каждые 100 золота, собранного в забеге, дают +3% урона (кап +90%).",
		DescEN = "Every 100 Gold collected this run grants +3% Damage (cap +90%).",
		RiskRU = "Враги быстрее на +10%.", RiskEN = "Enemies move 10% faster.",
		ColorHex = "#FF3B5C", Bonuses = { enemySpeedPct = 0.10 }, Flags = { AvariceGoldMight = true },
	},
	v_glass_cannon = {
		Id = "v_glass_cannon", Rarity = "Cursed", Schools = { "Storm", "Dusk" }, IconKey = "v_glass_cannon",
		TitleRU = "Обет Стеклянной Пушки", TitleEN = "Vow of the Glass Cannon",
		DescRU = "+85% урона всего оружия и +15% шанса крита.",
		DescEN = "+85% All Weapon Damage and +15% Crit Chance.",
		RiskRU = "Максимальное ОЗ режется вдвое (минимум 25 ОЗ).", RiskEN = "Max HP is halved (floor 25 HP).",
		ColorHex = "#FF3B5C", Bonuses = { might = 0.85, critChance = 0.15, maxHpMult = 0.50 }, Flags = { GlassCannon = true },
	},
	v_necromancer = {
		Id = "v_necromancer", Rarity = "Epic", Schools = { "Crypt" }, IconKey = "v_necromancer",
		TitleRU = "Обет Некроманта", TitleEN = "Vow of the Necromancer",
		DescRU = "Гибель элитного врага поднимает его призрачную тень сражаться за Стража на 15с (кап 3 тени).",
		DescEN = "Slaying an Elite raises its spectral shade to fight for you for 15s (cap 3 active shades).",
		ColorHex = "#4CC9B0", Flags = { RaiseEliteShade = 3 },
	},
	v_thunderlord = {
		Id = "v_thunderlord", Rarity = "Epic", Schools = { "Storm" }, IconKey = "v_thunderlord",
		TitleRU = "Обет Громовержца", TitleEN = "Vow of the Thunderlord",
		DescRU = "Рывок заряжает Стража на 3.0с: каждые 0.35с вокруг бьёт малая молния (45 урона + Оглушение).",
		DescEN = "Finishing Dash charges you for 3.0s: zaps a random nearby foe every 0.35s (45 dmg + Shock).",
		ColorHex = "#6B8CFF", Flags = { ThunderlordDash = true },
	},
	v_thorn_martyr = {
		Id = "v_thorn_martyr", Rarity = "Rare", Schools = { "Iron", "Doom" }, IconKey = "v_thorn_martyr",
		TitleRU = "Обет Тернового Мученика", TitleEN = "Vow of the Thorn Martyr",
		DescRU = "Весь урон шипов и ответных колец может критовать и накладывает Метку Рока.",
		DescEN = "All thorn and retaliation bursts can critically strike and inflict Doom.",
		ColorHex = "#9AA5B4", Flags = { ThornsCritDoom = true },
	},
	v_ephemerality = {
		Id = "v_ephemerality", Rarity = "Cursed", Schools = { "Ash", "Doom" }, IconKey = "v_ephemerality",
		TitleRU = "Обет Скоротечности", TitleEN = "Vow of Ephemerality",
		DescRU = "Частота тиков всех DoT, луж и призывов +80%.",
		DescEN = "+80% tick rate for all DoT effects, pools, and summons.",
		RiskRU = "Длительность DoT, луж и призывов -35%.", RiskEN = "-35% duration for DoT, pools, and summons.",
		ColorHex = "#FF3B5C", Bonuses = { dotTickRate = 0.80, duration = -0.35 }, Flags = { Ephemerality = true },
	},
	v_chain_plague = {
		Id = "v_chain_plague", Rarity = "Epic", Schools = { "Doom", "Ash" }, IconKey = "v_chain_plague",
		TitleRU = "Обет Цепной Чумы", TitleEN = "Vow of Chain Plague",
		DescRU = "Гибель врага переносит активные Горение, Кровотечение и Мор на 2 ближайших врагов в радиусе 12 ст.",
		DescEN = "On kill, transfers active Burn, Bleed, and Plague to 2 nearest foes within 12 studs (up to 3 chain jumps).",
		ColorHex = "#7FB069", Flags = { ChainPlague = true },
	},
	v_black_mirror = {
		Id = "v_black_mirror", Rarity = "Mythic", Schools = { "Dusk", "Storm" }, IconKey = "v_black_mirror",
		TitleRU = "Обет Чёрного Зеркала", TitleEN = "Vow of the Black Mirror",
		DescRU = "15% шанс при активации любого оружия сработать дважды подряд (задержка 0.15с, без расхода КД).",
		DescEN = "15% chance for any weapon trigger to fire twice in a row (0.15s delay, no extra cooldown).",
		ColorHex = "#F5B942", Flags = { BlackMirrorChance = 0.15 },
	},
	v_templar = {
		Id = "v_templar", Rarity = "Rare", Schools = { "Blood", "Iron" }, IconKey = "v_templar",
		TitleRU = "Обет Храмовника", TitleEN = "Vow of the Templar",
		DescRU = "Пока Страж стоит внутри своей ауры, лужи или зоны столпа, он восстанавливает +2.5 ОЗ/сек.",
		DescEN = "While standing inside your own aura, pool, or pillar zone, regenerate +2.5 HP/s.",
		ColorHex = "#E5C07B", Flags = { TemplarZoneRegen = 2.5 },
	},
	v_night_hunter = {
		Id = "v_night_hunter", Rarity = "Rare", Schools = { "Dusk" }, IconKey = "v_night_hunter",
		TitleRU = "Обет Ночного Охотника", TitleEN = "Vow of the Night Hunter",
		DescRU = "Снаряды получают до +75% бонусного урона пропорционально пройденной дистанции (макс. на 38 ст.).",
		DescEN = "Projectiles gain up to +75% bonus damage scaled by distance traveled (max at 38 studs).",
		ColorHex = "#A76BFF", Flags = { NightHunterMaxBonus = 0.75, NightHunterMaxDist = 38 },
	},
	v_last_breath = {
		Id = "v_last_breath", Rarity = "Epic", Schools = { "Frost", "Blood" }, IconKey = "v_last_breath",
		TitleRU = "Обет Последнего Вздоха", TitleEN = "Vow of the Last Breath",
		DescRU = "При падении ОЗ ниже 30% замедляет врагов и их снаряды на 35% (4.0с) и ускоряет КД вдвое (ICD 45с).",
		DescEN = "Dropping below 30% HP slows enemies and enemy shots by 35% for 4.0s and halves your cooldowns (45s ICD).",
		ColorHex = "#56C2E6", Flags = { LastBreathICD = 45 },
	},
	v_reforge = {
		Id = "v_reforge", Rarity = "Rare", Schools = { "Iron", "Ash" }, IconKey = "v_reforge",
		TitleRU = "Обет Перековки", TitleEN = "Vow of Reforging",
		DescRU = "Мгновенно даёт +1 уровень 2 случайным предметам ниже макс. уровня и выдаёт +2 Реролла и +2 Изгнания.",
		DescEN = "Instantly grants +1 level to 2 random non-maxed items plus +2 Rerolls and +2 Banishes.",
		ColorHex = "#F28C38", Flags = { InstantReforge = true },
	},
} :: { [string]: VowDef }

-- Register all 18 Vows into ItemRegistry & LocaleRegistry so 24+24+4+24+18 = 94 entities are unified
for _, vId in ipairs(VowRegistry.Order) do
	local v = VowRegistry.Vows[vId]
	ItemRegistry.RegisterExternal({
		Id = v.Id, Category = "Vow", Rarity = v.Rarity, Schools = v.Schools,
		UnlockWave = 1, MaxLevel = 1, BaseWeight = 100, IconKey = v.IconKey,
		NameKey = "vow_" .. v.Id .. "_name", DescKey = "vow_" .. v.Id .. "_desc",
		RiskKey = if v.RiskRU then "vow_" .. v.Id .. "_risk" else nil,
		TitleRU = v.TitleRU, TitleEN = v.TitleEN, DescRU = v.DescRU, DescEN = v.DescEN,
		RiskRU = v.RiskRU, RiskEN = v.RiskEN, ColorHex = v.ColorHex, Bonuses = v.Bonuses,
	})
end

function VowRegistry.Get(id: string?): VowDef?
	if not id then return nil end
	return VowRegistry.Vows[id]
end

function VowRegistry.IsVowEligible(vDef: VowDef, ownedVows: { [string]: boolean }, passiveMap: { [string]: number }?): boolean
	if ownedVows[vDef.Id] then return false end
	-- Conflict Matrix enforcement
	if vDef.BlockedByRelics and passiveMap then
		for _, rId in ipairs(vDef.BlockedByRelics) do
			if (passiveMap[rId] or 0) > 0 then
				return false
			end
		end
	end
	if vDef.Id == "v_thunderlord" and ownedVows["v_immovable_bastion"] then
		return false
	end
	return true
end

function VowRegistry.GetBlockedDropIds(ownedVows: { [string]: boolean }?): { [string]: boolean }
	local blocked: { [string]: boolean } = {}
	if not ownedVows then return blocked end
	for vId, active in pairs(ownedVows) do
		if active then
			local vDef = VowRegistry.Vows[vId]
			if vDef and vDef.BlocksDrops then
				for _, dropId in ipairs(vDef.BlocksDrops) do
					blocked[dropId] = true
				end
			end
		end
	end
	return blocked
end

function VowRegistry.RollThree(ownedVows: { [string]: boolean }?, passiveMap: { [string]: number }?): { VowDef }
	local owned = ownedVows or {}
	local pool: { VowDef } = {}
	for _, id in ipairs(VowRegistry.Order) do
		local vDef = VowRegistry.Vows[id]
		if VowRegistry.IsVowEligible(vDef, owned, passiveMap) then
			table.insert(pool, vDef)
		end
	end
	local out: { VowDef } = {}
	while #out < 3 and #pool > 0 do
		local idx = math.random(1, #pool)
		table.insert(out, pool[idx]); table.remove(pool, idx)
	end
	return out
end

return VowRegistry