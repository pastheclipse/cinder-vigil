--!strict
--!optimize 2
-- WeaponConfig.luau
-- Complete Dark-Gothic Combat Catalog for "Cinder Vigil":
-- 24 Base Weapons + 24 Ascensions + 24 Relics (0% IT jargon, 0% clones, full RU/EN)

local WeaponConfig = {}

WeaponConfig.LegacyIdAliases = {
	-- Prompt 2 Section 0.1 mandatory legacy itemId migrations
	whip = "w_cinder_lash",
	firewall_aura = "w_vigil_sanctum",
	garlic = "w_vigil_sanctum",
	bit_blades = "w_dusk_stilettos",
	knife = "w_dusk_stilettos",
	magic_cursor = "w_herald_bolt",
	wand = "w_herald_bolt",
	kings_grimoire = "w_crypt_breviary",
	bible = "w_crypt_breviary",
	acid_dump = "w_vial_pestilence",
	water = "w_vial_pestilence",
	lightning_ring = "w_tempest_signet",
	lightning = "w_tempest_signet",
	cross = "w_reapers_crescent",

	-- Ascensions legacy aliases
	bloody_stream = "a_crimson_cleave",
	holy_compiler = "a_astral_verdict",
	soul_eater = "a_inquisitor_dome",
	unholy_vespers = "a_codex_damned",
	thousand_edge = "a_wraith_barrage",
	storm_loop = "a_heavens_scourge",
	la_borra = "a_miasma_font",
	heaven_sword = "a_ossuary_scythe",

	-- Relics legacy aliases
	pummarola = "r_crimson_chalice",
	spellbinder = "r_shackles_time",
	hollow_heart = "r_martyr_heart",
	duplicator = "r_echoing_mirror",
	spinach = "r_iron_crown",
	empty_tome = "r_vigil_hourglass",
	bracer = "r_shadow_gauntlet",
	attractorb = "r_ferryman_lantern",
	clover = "r_gallows_clover",
	stone_mask = "r_scribes_crown",
}

local function round2(v: number): number
	return math.floor(v * 100 + 0.5) / 100
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

type CurveSpec = {
	maxLv: number,
	dmg1: number, dmgMax: number,
	cd1: number, cdMax: number,
	area1: number, areaMax: number,
	amt1: number, amtMax: number,
	speed: number,
	dur1: number, durMax: number,
	pierce1: number, pierceMax: number,
	kb1: number, kbMax: number,
	pairRU: string, pairEN: string,
	milestones: { [number]: { ru: string, en: string } }?,
}

local function buildLevels(s: CurveSpec): { [number]: any }
	local levels: { [number]: any } = {}
	local denom = math.max(1, s.maxLv - 1)
	local prevAmt = s.amt1
	local prevPierce = s.pierce1
	for lv = 1, s.maxLv do
		local t = (lv - 1) / denom
		local dmg = math.floor(lerp(s.dmg1, s.dmgMax, t) + 0.5)
		local cd = round2(lerp(s.cd1, s.cdMax, t))
		local area = round2(lerp(s.area1, s.areaMax, t))
		local amt = math.floor(lerp(s.amt1, s.amtMax, t) + 0.001)
		local dur = round2(lerp(s.dur1, s.durMax, t))
		local pierce = if s.pierce1 >= 999 then 999 else math.floor(lerp(s.pierce1, s.pierceMax, t) + 0.001)
		local kb = round2(lerp(s.kb1, s.kbMax, t))

		local descRU: string
		local descEN: string
		local custom = s.milestones and s.milestones[lv]
		if custom then
			descRU = custom.ru
			descEN = custom.en
		elseif lv == s.maxLv then
			descRU = string.format("МАКС: %d урона, КД %.2fс. Возвышение: %s!", dmg, cd, s.pairRU)
			descEN = string.format("MAX: %d dmg, %.2fs CD. Ascends with %s!", dmg, cd, s.pairEN)
		elseif amt > prevAmt then
			descRU = string.format("+%d к количеству ударов/снарядов, урон до %d.", amt - prevAmt, dmg)
			descEN = string.format("+%d Projectile/Strike count, damage up to %d.", amt - prevAmt, dmg)
		elseif pierce < 999 and pierce > prevPierce then
			descRU = string.format("+%d к пробитию, урон до %d, КД %.2fс.", pierce - prevPierce, dmg, cd)
			descEN = string.format("+%d Pierce, damage up to %d, %.2fs CD.", pierce - prevPierce, dmg, cd)
		elseif lv % 2 == 0 then
			descRU = string.format("Ускорение перезарядки (%.2fс) и усиление мощи (%d).", cd, dmg)
			descEN = string.format("Faster cooldown (%.2fs) and empowered strikes (%d).", cd, dmg)
		else
			descRU = string.format("Урон %d, область ×%.2f, длительность %.2fс.", dmg, area, dur)
			descEN = string.format("Damage %d, Area ×%.2f, Duration %.2fs.", dmg, area, dur)
		end

		levels[lv] = {
			dmg = dmg, cd = cd, area = area, amount = amt, speed = s.speed,
			duration = dur, pierce = pierce, knockback = kb,
			descRU = descRU, descEN = descEN,
		}
		prevAmt = amt
		prevPierce = pierce
	end
	return levels
end

WeaponConfig.WeaponOrder = {
	-- School 1: Blood
	"w_cinder_lash", "w_vigil_sanctum", "w_ritual_blade",
	-- School 2: Ash
	"w_cinder_censer", "w_sepulcher_pillar", "w_eclipse_eye",
	-- School 3: Frost
	"w_frost_crown", "w_rime_shard", "w_crystalline_pendulum",
	-- School 4: Storm
	"w_herald_bolt", "w_tempest_signet", "w_tempest_spire",
	-- School 5: Dusk
	"w_dusk_stilettos", "w_reapers_crescent", "w_assassins_shade",
	-- School 6: Doom
	"w_vial_pestilence", "w_vespers_bell", "w_heretics_chains",
	-- School 7: Crypt
	"w_crypt_breviary", "w_ossuary_choir", "w_murder_crows",
	-- School 8: Iron
	"w_briar_bulwark", "w_penitent_lance", "w_executioner_cleaver",
}

WeaponConfig.EvolutionOrder = {
	"a_crimson_cleave", "a_inquisitor_dome", "a_scarlet_covenant",
	"a_cathedral_pyre", "a_ruinous_circle", "a_black_sun",
	"a_blizzard_oblivion", "a_glacial_shroud", "a_northern_verdict",
	"a_astral_verdict", "a_heavens_scourge", "a_thunder_vault",
	"a_wraith_barrage", "a_ossuary_scythe", "a_legion_shades",
	"a_miasma_font", "a_requiem_toll", "a_abyssal_fetters",
	"a_codex_damned", "a_crypt_vanguard", "a_eclipse_flock",
	"a_iron_maiden", "a_sovereign_spire", "a_vigil_guillotine",
}

WeaponConfig.PassiveOrder = {
	"r_martyr_heart", "r_crimson_chalice", "r_shadow_gauntlet", "r_vigil_hourglass", "r_shackles_time",
	"r_ferryman_lantern", "r_frozen_heart", "r_echoing_mirror", "r_horsemen_spurs", "r_anvil_resolve",
	"r_vigil_candle", "r_iron_crown", "r_burial_whistle", "r_winters_tear", "r_gallows_clover",
	"r_sanguine_fang", "r_scribes_crown", "r_frost_pendulum", "r_inquisition_rod", "r_executioner_brand",
	"r_bell_clapper", "r_cursed_ossuary", "r_ash_pact", "r_faceless_veil",
}

-- ============================================================================
-- 24 BASE WEAPONS (8 Schools × 3 Weapons)
-- ============================================================================
WeaponConfig.Weapons = {
	-- SCHOOL 1: BLOOD
	w_cinder_lash = {
		id = "w_cinder_lash", asciiId = "whip", schools = { "Blood", "Ash" }, rarity = "Common", unlockWave = 1, colorHex = "#D93848",
		titleRU = "Плеть Пепла", titleEN = "Cinder Lash",
		descRU = "Серповидный удар шипастой плетью с кровотечением и тлеющими искрами.", descEN = "Crescent lash of barbed iron inflicting Bleed and searing cinders.",
		catalystPassiveId = "r_martyr_heart", evoId = "a_crimson_cleave", maxLevel = 8, status = "Bleed", critMult = 2.0,
		levels = buildLevels({
			maxLv = 8, dmg1 = 22, dmgMax = 68, cd1 = 1.35, cdMax = 1.00, area1 = 1.00, areaMax = 1.45,
			amt1 = 1, amtMax = 2, speed = 0, dur1 = 0.24, durMax = 0.28, pierce1 = 999, pierceMax = 999, kb1 = 7.0, kbMax = 10.5,
			pairRU = "Сердце Мученика", pairEN = "Martyr's Heart",
			milestones = {
				[1] = { ru = "Широкий удар плетью вперёд, накладывает Кровотечение (1 стак).", en = "Sweeping forward lash inflicting 1 Bleed stack." },
				[2] = { ru = "Двусторонний удар: вперёд и за спину одновременно.", en = "Dual strike: cleaves both ahead and behind." },
				[4] = { ru = "+20% ширины дуги и +10% шанса критического удара.", en = "+20% Arc Width and +10% Crit Chance." },
				[6] = { ru = "Второй хлёсткий удар в серии с задержкой 0.12с.", en = "Follow-up whip crack 0.12s after the first sweep." },
				[8] = { ru = "МАКС: +25% урона и 2 стака Кровотечения. Возвышение: Сердце Мученика!", en = "MAX: +25% Damage & 2 Bleed stacks. Ascends with Martyr's Heart!" },
			},
		}),
	},
	w_vigil_sanctum = {
		id = "w_vigil_sanctum", asciiId = "garlic", schools = { "Blood", "Iron" }, rarity = "Common", unlockWave = 1, colorHex = "#D93848",
		titleRU = "Круг Отпевания", titleEN = "Vigil Sanctum",
		descRU = "Освящённый рунический круг вокруг Стража, ослабляющий стойкость врагов к контролю.", descEN = "Consecrated runic circle pulsing around the Warden, weakening enemy knockback and slow resistance by 35%.",
		catalystPassiveId = "r_crimson_chalice", evoId = "a_inquisitor_dome", maxLevel = 8, baseRadius = 11, maxRadius = 18,
		levels = buildLevels({
			maxLv = 8, dmg1 = 10, dmgMax = 34, cd1 = 0.60, cdMax = 0.42, area1 = 1.00, areaMax = 1.64,
			amt1 = 1, amtMax = 1, speed = 0, dur1 = 0.60, durMax = 0.42, pierce1 = 999, pierceMax = 999, kb1 = 5.5, kbMax = 9.0,
			pairRU = "Алая Чаша", pairEN = "Crimson Chalice",
			milestones = {
				[1] = { ru = "Рунический круг (11 ст.), снижает стойкость врагов к контролю на 35%.", en = "Runic circle (11 st) reducing enemy slow/knockback resistance by 35%." },
				[3] = { ru = "+25% радиуса освящённого круга.", en = "+25% consecrated circle radius." },
				[5] = { ru = "-0.10с интервала пульсации круга.", en = "-0.10s pulse interval." },
				[7] = { ru = "Усиленное отбрасывание мелкой нежити.", en = "Empowered knockback against lesser undead." },
				[8] = { ru = "МАКС: внешнее кольцо отпевания. Возвышение: Алая Чаша!", en = "MAX: outer sanctum ring. Ascends with Crimson Chalice!" },
			},
		}),
	},
	w_ritual_blade = {
		id = "w_ritual_blade", asciiId = "whip", schools = { "Blood", "Doom" }, rarity = "Cursed", unlockWave = 8, colorHex = "#FF3B5C",
		titleRU = "Клинок Ритуала", titleEN = "Ritual Blade",
		descRU = "180° жертвенный разрез: +1.5% урона за каждый 1% недостающего ОЗ (до +120%).", descEN = "180° sacrificial cleave: +1.5% damage per 1% missing HP (up to +120%).",
		riskRU = "Каждый взмах отнимает 2% текущего ОЗ (не ниже 1 ОЗ).", riskEN = "Each swing drains 2% current HP (cannot drop below 1 HP).",
		catalystPassiveId = "r_ash_pact", evoId = "a_scarlet_covenant", maxLevel = 4, baseRadius = 18, maxRadius = 26,
		levels = buildLevels({
			maxLv = 4, dmg1 = 55, dmgMax = 130, cd1 = 1.60, cdMax = 1.15, area1 = 1.00, areaMax = 1.44,
			amt1 = 1, amtMax = 1, speed = 0, dur1 = 0.28, durMax = 0.34, pierce1 = 999, pierceMax = 999, kb1 = 8.0, kbMax = 11.5,
			pairRU = "Пакт Пепла", pairEN = "Ash Pact",
			milestones = {
				[1] = { ru = "180° разрез (18 ст.). Дар: до +120% урона от потери ОЗ.", en = "180° cleave (18 st). Gift: up to +120% damage from missing HP." },
				[2] = { ru = "Урон 80, радиус 21 ст., быстрее замах (1.45с).", en = "Damage 80, radius 21 st, faster swing (1.45s)." },
				[3] = { ru = "Урон 105, радиус 23 ст., -0.15с КД.", en = "Damage 105, radius 23 st, -0.15s CD." },
				[4] = { ru = "МАКС: 130 урона, 26 ст. Возвышение с Пактом Пепла снимает потерю ОЗ!", en = "MAX: 130 dmg, 26 st. Ascends with Ash Pact to remove self-bleed!" },
			},
		}),
	},

	-- SCHOOL 2: ASH
	w_cinder_censer = {
		id = "w_cinder_censer", asciiId = "water", schools = { "Ash" }, rarity = "Rare", unlockWave = 4, colorHex = "#F28C38",
		titleRU = "Кадило Пепла", titleEN = "Cinder Censer",
		descRU = "Бросает по дуге раскалённые ядра, пробивающие толпу и поджигающие врагов (2 стака Горения).", descEN = "Hurls molten iron spheres along parabolic arcs, piercing hordes and inflicting 2 Burn stacks.",
		catalystPassiveId = "r_vigil_candle", evoId = "a_cathedral_pyre", maxLevel = 7, status = "Burn",
		levels = buildLevels({
			maxLv = 7, dmg1 = 28, dmgMax = 74, cd1 = 2.10, cdMax = 1.45, area1 = 1.00, areaMax = 1.45,
			amt1 = 1, amtMax = 4, speed = 36, dur1 = 1.8, durMax = 2.4, pierce1 = 3, pierceMax = 8, kb1 = 5.0, kbMax = 8.0,
			pairRU = "Поминальная Свеча", pairEN = "Vigil Candle",
		}),
	},
	w_sepulcher_pillar = {
		id = "w_sepulcher_pillar", asciiId = "beacon", schools = { "Ash", "Crypt" }, rarity = "Epic", unlockWave = 7, colorHex = "#F28C38",
		titleRU = "Погребальный Столп", titleEN = "Sepulcher Pillar",
		descRU = "Устанавливает каменные столпы-жаровни, обстреливающие врагов и соединяющиеся огненными лучами.", descEN = "Erects stone brazier pillars that fire at foes and link via searing flame beams within 32 studs.",
		catalystPassiveId = "r_bell_clapper", evoId = "a_ruinous_circle", maxLevel = 6,
		levels = buildLevels({
			maxLv = 6, dmg1 = 22, dmgMax = 54, cd1 = 4.50, cdMax = 3.00, area1 = 1.00, areaMax = 1.40,
			amt1 = 1, amtMax = 3, speed = 0, dur1 = 8.0, durMax = 12.0, pierce1 = 999, pierceMax = 999, kb1 = 3.0, kbMax = 5.0,
			pairRU = "Язык Колокола", pairEN = "Bell Clapper",
		}),
	},
	w_eclipse_eye = {
		id = "w_eclipse_eye", asciiId = "star_evo", schools = { "Ash", "Doom" }, rarity = "Mythic", unlockWave = 8, colorHex = "#F5B942",
		titleRU = "Око Затмения", titleEN = "Eclipse Eye",
		descRU = "Сгусток чёрного пламени в центре скопления врагов затягивает толпу и схлопывается сокрушительным взрывом.", descEN = "Spawns in the densest cluster, pulling regular foes inward for 2.5s before collapsing in a massive blast.",
		catalystPassiveId = "r_cursed_ossuary", evoId = "a_black_sun", maxLevel = 4,
		levels = buildLevels({
			maxLv = 4, dmg1 = 120, dmgMax = 290, cd1 = 5.50, cdMax = 4.00, area1 = 1.00, areaMax = 1.40,
			amt1 = 1, amtMax = 1, speed = 0, dur1 = 2.5, durMax = 2.5, pierce1 = 999, pierceMax = 999, kb1 = 10.0, kbMax = 14.0,
			pairRU = "Череп Проклятия", pairEN = "Cursed Ossuary",
		}),
	},

	-- SCHOOL 3: FROST
	w_frost_crown = {
		id = "w_frost_crown", asciiId = "crystal", schools = { "Frost", "Iron" }, rarity = "Common", unlockWave = 2, colorHex = "#56C2E6",
		titleRU = "Морозный Венец", titleEN = "Frost Crown",
		descRU = "Обрушивает ледяные глыбы, оставляющие морозные лужи с Ознобом.", descEN = "Drops glacial shards that shatter into lingering frost pools inflicting Chill.",
		catalystPassiveId = "r_frozen_heart", evoId = "a_blizzard_oblivion", maxLevel = 8, status = "Chill",
		levels = buildLevels({
			maxLv = 8, dmg1 = 20, dmgMax = 56, cd1 = 2.40, cdMax = 1.70, area1 = 1.00, areaMax = 1.50,
			amt1 = 1, amtMax = 4, speed = 0, dur1 = 3.5, durMax = 3.5, pierce1 = 999, pierceMax = 999, kb1 = 4.0, kbMax = 6.5,
			pairRU = "Оледеневшее Сердце", pairEN = "Frozen Heart",
		}),
	},
	w_rime_shard = {
		id = "w_rime_shard", asciiId = "crystal", schools = { "Frost" }, rarity = "Rare", unlockWave = 3, colorHex = "#56C2E6",
		titleRU = "Осколок Инея", titleEN = "Rime Shard",
		descRU = "Выпускает вращающийся веер хрустальных игл (+45° за залп), накапливающих Озноб и Заморозку.", descEN = "Fires a rotating fan of crystal needles (+45° per volley) stacking Chill into Freeze.",
		catalystPassiveId = "r_winters_tear", evoId = "a_glacial_shroud", maxLevel = 7, status = "Chill",
		levels = buildLevels({
			maxLv = 7, dmg1 = 16, dmgMax = 44, cd1 = 1.60, cdMax = 1.10, area1 = 1.00, areaMax = 1.30,
			amt1 = 3, amtMax = 8, speed = 48, dur1 = 1.6, durMax = 2.0, pierce1 = 1, pierceMax = 3, kb1 = 2.5, kbMax = 4.5,
			pairRU = "Слеза Зимы", pairEN = "Winter's Tear",
		}),
	},
	w_crystalline_pendulum = {
		id = "w_crystalline_pendulum", asciiId = "cross", schools = { "Frost", "Dusk" }, rarity = "Epic", unlockWave = 6, colorHex = "#56C2E6",
		titleRU = "Хрустальный Маятник", titleEN = "Crystalline Pendulum",
		descRU = "Рассекает 140° дугу ледяным полумесяцем; наносит ×2.5 урона по целям под Ознобом и Заморозкой.", descEN = "Sweeps a 140° glacial crescent dealing ×2.5 damage against Chilled and Frozen foes without breaking Freeze.",
		catalystPassiveId = "r_frost_pendulum", evoId = "a_northern_verdict", maxLevel = 6,
		levels = buildLevels({
			maxLv = 6, dmg1 = 42, dmgMax = 110, cd1 = 2.20, cdMax = 1.50, area1 = 1.00, areaMax = 1.40,
			amt1 = 1, amtMax = 1, speed = 0, dur1 = 0.35, durMax = 0.42, pierce1 = 999, pierceMax = 999, kb1 = 8.0, kbMax = 11.5,
			pairRU = "Маятник Стужи", pairEN = "Frost Pendulum",
		}),
	},

	-- SCHOOL 4: STORM
	w_herald_bolt = {
		id = "w_herald_bolt", asciiId = "wand", schools = { "Storm", "Dusk" }, rarity = "Common", unlockWave = 1, colorHex = "#6B8CFF",
		titleRU = "Стрела Вестника", titleEN = "Herald's Bolt",
		descRU = "Ритуальные стрелы лунного света поражают ближайшего врага с сильным отбрасыванием.", descEN = "Moonlit ritual bolts seek the nearest foe with heavy knockback.",
		catalystPassiveId = "r_vigil_hourglass", evoId = "a_astral_verdict", maxLevel = 8,
		levels = buildLevels({
			maxLv = 8, dmg1 = 18, dmgMax = 50, cd1 = 1.20, cdMax = 0.80, area1 = 1.00, areaMax = 1.25,
			amt1 = 1, amtMax = 4, speed = 46, dur1 = 1.6, durMax = 2.0, pierce1 = 1, pierceMax = 3, kb1 = 6.5, kbMax = 10.0,
			pairRU = "Песочные Часы Дозора", pairEN = "Vigil Hourglass",
		}),
	},
	w_tempest_signet = {
		id = "w_tempest_signet", asciiId = "lightning", schools = { "Storm" }, rarity = "Rare", unlockWave = 3, colorHex = "#6B8CFF",
		titleRU = "Перстень Грозы", titleEN = "Tempest Signet",
		descRU = "Призывает ветвящиеся разряды молний по области, оглушая врагов (Shock 0.25с).", descEN = "Calls down branching thunderbolts with AoE blast and 0.25s Shock stun.",
		catalystPassiveId = "r_echoing_mirror", evoId = "a_heavens_scourge", maxLevel = 7, status = "Shock",
		levels = buildLevels({
			maxLv = 7, dmg1 = 32, dmgMax = 84, cd1 = 2.80, cdMax = 1.90, area1 = 1.00, areaMax = 1.57,
			amt1 = 2, amtMax = 6, speed = 0, dur1 = 0.25, durMax = 0.32, pierce1 = 999, pierceMax = 999, kb1 = 4.5, kbMax = 7.5,
			pairRU = "Зеркало Эха", pairEN = "Echoing Mirror",
		}),
	},
	w_tempest_spire = {
		id = "w_tempest_spire", asciiId = "lightning", schools = { "Storm", "Ash" }, rarity = "Epic", unlockWave = 6, colorHex = "#6B8CFF",
		titleRU = "Шпиль Бури", titleEN = "Tempest Spire",
		descRU = "Выпускает медленные шаровые молнии, бьющие дугами по 3 ближайшим врагам каждые 0.25с.", descEN = "Launches drifting storm orbs that arc lightning to 3 nearby enemies every 0.25s.",
		catalystPassiveId = "r_inquisition_rod", evoId = "a_thunder_vault", maxLevel = 6, status = "Shock",
		levels = buildLevels({
			maxLv = 6, dmg1 = 18, dmgMax = 46, cd1 = 3.60, cdMax = 2.60, area1 = 1.00, areaMax = 1.35,
			amt1 = 1, amtMax = 3, speed = 11, dur1 = 4.5, durMax = 4.5, pierce1 = 999, pierceMax = 999, kb1 = 3.0, kbMax = 5.0,
			pairRU = "Громоотвод Инквизиции", pairEN = "Inquisition Rod",
		}),
	},

	-- SCHOOL 5: DUSK
	w_dusk_stilettos = {
		id = "w_dusk_stilettos", asciiId = "knife", schools = { "Dusk" }, rarity = "Common", unlockWave = 1, colorHex = "#A76BFF",
		titleRU = "Стилеты Сумерек", titleEN = "Dusk Stilettos",
		descRU = "Скоростная очередь тонких стилетов строго по направлению взгляда Стража.", descEN = "Rapid directional stream of slender stilettos along your facing direction.",
		catalystPassiveId = "r_shadow_gauntlet", evoId = "a_wraith_barrage", maxLevel = 8,
		levels = buildLevels({
			maxLv = 8, dmg1 = 14, dmgMax = 36, cd1 = 1.00, cdMax = 0.65, area1 = 1.00, areaMax = 1.15,
			amt1 = 1, amtMax = 6, speed = 58, dur1 = 1.3, durMax = 1.5, pierce1 = 1, pierceMax = 3, kb1 = 3.5, kbMax = 5.5,
			pairRU = "Перчатка Тени", pairEN = "Shadow Gauntlet",
		}),
	},
	w_reapers_crescent = {
		id = "w_reapers_crescent", asciiId = "cross", schools = { "Dusk", "Crypt" }, rarity = "Rare", unlockWave = 3, colorHex = "#A76BFF",
		titleRU = "Серп Жнеца", titleEN = "Reaper's Crescent",
		descRU = "Боевой серп пробивает орду на 26 ст., зависает на 0.45с (3 среза) и бумерангом летит за спину.", descEN = "Piercing sickle flies 26 studs, hovers for 0.45s (3 rapid hits), then boomerangs back through the Warden.",
		catalystPassiveId = "r_horsemen_spurs", evoId = "a_ossuary_scythe", maxLevel = 7,
		levels = buildLevels({
			maxLv = 7, dmg1 = 26, dmgMax = 66, cd1 = 2.20, cdMax = 1.50, area1 = 1.00, areaMax = 1.45,
			amt1 = 1, amtMax = 3, speed = 38, dur1 = 2.5, durMax = 3.0, pierce1 = 999, pierceMax = 999, kb1 = 6.0, kbMax = 9.5,
			pairRU = "Шпоры Всадника", pairEN = "Horsemen's Spurs",
		}),
	},
	w_assassins_shade = {
		id = "w_assassins_shade", asciiId = "knife", schools = { "Dusk", "Blood" }, rarity = "Mythic", unlockWave = 8, colorHex = "#F5B942",
		titleRU = "Тень Убийцы", titleEN = "Assassin's Shade",
		descRU = "При рывке (или раз в 4с) призывает теневого двойника, повторяющего атаки основного оружия.", descEN = "On Dash (or every 4.0s automatically) spawns a shadow double mimicking your primary weapon at 55%-80% power.",
		catalystPassiveId = "r_faceless_veil", evoId = "a_legion_shades", maxLevel = 4,
		levels = buildLevels({
			maxLv = 4, dmg1 = 55, dmgMax = 80, cd1 = 4.00, cdMax = 4.00, area1 = 1.00, areaMax = 1.25,
			amt1 = 1, amtMax = 2, speed = 0, dur1 = 3.0, durMax = 4.5, pierce1 = 999, pierceMax = 999, kb1 = 4.0, kbMax = 6.0,
			pairRU = "Вуаль Безликого", pairEN = "Faceless Veil",
		}),
	},

	-- SCHOOL 6: DOOM
	w_vial_pestilence = {
		id = "w_vial_pestilence", asciiId = "water", schools = { "Doom" }, rarity = "Common", unlockWave = 2, colorHex = "#7FB069",
		titleRU = "Фиал Мора", titleEN = "Vial of Pestilence",
		descRU = "Бросает алхимические колбы, оставляющие кипящие лужи чумы (Plague: DoT и срез брони).", descEN = "Hurls alchemical flasks creating bubbling Plague pools that deal DoT and shred armor.",
		catalystPassiveId = "r_ferryman_lantern", evoId = "a_miasma_font", maxLevel = 8, status = "Plague",
		levels = buildLevels({
			maxLv = 8, dmg1 = 12, dmgMax = 34, cd1 = 3.20, cdMax = 2.30, area1 = 1.00, areaMax = 1.62,
			amt1 = 1, amtMax = 5, speed = 0, dur1 = 3.5, durMax = 5.0, pierce1 = 999, pierceMax = 999, kb1 = 1.5, kbMax = 3.0,
			pairRU = "Фонарь Паромщика", pairEN = "Ferryman's Lantern",
		}),
	},
	w_vespers_bell = {
		id = "w_vespers_bell", asciiId = "beacon", schools = { "Doom", "Crypt" }, rarity = "Epic", unlockWave = 5, colorHex = "#7FB069",
		titleRU = "Колокол Заупокоя", titleEN = "Vespers Bell",
		descRU = "Гулкий набат накрывает арену и вешает Метку Рока (+20% урона, взрыв на 25% ОЗ при гибели).", descEN = "Tolls an expansive wave afflicting foes with Doom (+20% damage taken and 25% MaxHP death blast).",
		catalystPassiveId = "r_gallows_clover", evoId = "a_requiem_toll", maxLevel = 6, status = "Doom",
		levels = buildLevels({
			maxLv = 6, dmg1 = 20, dmgMax = 52, cd1 = 4.80, cdMax = 3.40, area1 = 1.00, areaMax = 1.50,
			amt1 = 1, amtMax = 1, speed = 0, dur1 = 0.60, durMax = 0.70, pierce1 = 999, pierceMax = 999, kb1 = 5.0, kbMax = 8.0,
			pairRU = "Клевер Висельника", pairEN = "Gallows Clover",
		}),
	},
	w_heretics_chains = {
		id = "w_heretics_chains", asciiId = "whip", schools = { "Doom", "Blood" }, rarity = "Epic", unlockWave = 6, colorHex = "#D93848",
		titleRU = "Цепи Еретика", titleEN = "Heretic's Chains",
		descRU = "Приковывает врагов огненными цепями (-25% скорости); при разрыве рывком или смерти цель взрывается (×3).", descEN = "Tethers foes with burning chains (-25% speed); snapping the chain via Dash or killing them triggers a ×3 blast.",
		catalystPassiveId = "r_sanguine_fang", evoId = "a_abyssal_fetters", maxLevel = 6,
		levels = buildLevels({
			maxLv = 6, dmg1 = 14, dmgMax = 38, cd1 = 0.35, cdMax = 0.35, area1 = 1.00, areaMax = 1.25,
			amt1 = 2, amtMax = 5, speed = 0, dur1 = 5.0, durMax = 6.0, pierce1 = 999, pierceMax = 999, kb1 = 2.0, kbMax = 4.0,
			pairRU = "Кровавый Клык", pairEN = "Sanguine Fang",
		}),
	},

	-- SCHOOL 7: CRYPT
	w_crypt_breviary = {
		id = "w_crypt_breviary", asciiId = "bible", schools = { "Crypt", "Storm" }, rarity = "Common", unlockWave = 1, colorHex = "#4CC9B0",
		titleRU = "Требник Склепа", titleEN = "Crypt Breviary",
		descRU = "Фолианты вращаются на орбите 12 ст. вокруг Стража, уничтожая мелкие снаряды врагов.", descEN = "Gothic tomes orbit at 12 studs around the Warden, knocking back foes and destroying minor projectiles.",
		catalystPassiveId = "r_shackles_time", evoId = "a_codex_damned", maxLevel = 8,
		levels = buildLevels({
			maxLv = 8, dmg1 = 16, dmgMax = 44, cd1 = 2.50, cdMax = 1.80, area1 = 1.00, areaMax = 1.45,
			amt1 = 1, amtMax = 5, speed = 4.8, dur1 = 3.5, durMax = 5.0, pierce1 = 999, pierceMax = 999, kb1 = 7.0, kbMax = 10.5,
			pairRU = "Оковы Времени", pairEN = "Shackles of Time",
		}),
	},
	w_ossuary_choir = {
		id = "w_ossuary_choir", asciiId = "kills", schools = { "Crypt", "Iron" }, rarity = "Rare", unlockWave = 4, colorHex = "#4CC9B0",
		titleRU = "Костяной Хор", titleEN = "Ossuary Choir",
		descRU = "Призывает скелетов-стражей с алебардами; погибая, страж взрывается осколками костей (×2.5).", descEN = "Summons skeletal halberdiers that strike nearby foes and detonate in bone shards (×2.5) upon death.",
		catalystPassiveId = "r_burial_whistle", evoId = "a_crypt_vanguard", maxLevel = 7,
		levels = buildLevels({
			maxLv = 7, dmg1 = 20, dmgMax = 52, cd1 = 0.90, cdMax = 0.90, area1 = 1.00, areaMax = 1.30,
			amt1 = 2, amtMax = 5, speed = 18, dur1 = 6.0, durMax = 6.0, pierce1 = 999, pierceMax = 999, kb1 = 5.0, kbMax = 7.5,
			pairRU = "Погребальный Свисток", pairEN = "Burial Whistle",
		}),
	},
	w_murder_crows = {
		id = "w_murder_crows", asciiId = "knife", schools = { "Crypt", "Dusk" }, rarity = "Epic", unlockWave = 6, colorHex = "#4CC9B0",
		titleRU = "Рой Воронов", titleEN = "Murder of Crows",
		descRU = "Стая воронов пикирует на стрелков и элиток, а на обратном пути приносит до 3 кристаллов XP/золота.", descEN = "Flock of crows dives ranged foes and elites, fetching up to 3 XP/gold shards on return.",
		catalystPassiveId = "r_scribes_crown", evoId = "a_eclipse_flock", maxLevel = 6,
		levels = buildLevels({
			maxLv = 6, dmg1 = 24, dmgMax = 64, cd1 = 0.75, cdMax = 0.75, area1 = 1.00, areaMax = 1.30,
			amt1 = 2, amtMax = 5, speed = 34, dur1 = 999, durMax = 999, pierce1 = 999, pierceMax = 999, kb1 = 3.5, kbMax = 6.0,
			pairRU = "Корона Книжника", pairEN = "Scribe's Crown",
		}),
	},

	-- SCHOOL 8: IRON
	w_briar_bulwark = {
		id = "w_briar_bulwark", asciiId = "shield", schools = { "Iron", "Blood" }, rarity = "Rare", unlockWave = 3, colorHex = "#9AA5B4",
		titleRU = "Терновый Оплот", titleEN = "Briar Bulwark",
		descRU = "Шипастые щиты вращаются вокруг Стража (+150% от Брони); при получении удара выстреливают 8 шипов.", descEN = "Orbiting spiked shields scaling with +150% Armor; taking damage fires a ring of 8 iron thorns.",
		catalystPassiveId = "r_anvil_resolve", evoId = "a_iron_maiden", maxLevel = 7,
		levels = buildLevels({
			maxLv = 7, dmg1 = 18, dmgMax = 46, cd1 = 0.50, cdMax = 0.50, area1 = 1.00, areaMax = 1.30,
			amt1 = 2, amtMax = 4, speed = 3.8, dur1 = 999, durMax = 999, pierce1 = 999, pierceMax = 999, kb1 = 9.0, kbMax = 13.0,
			pairRU = "Наковальня Стойкости", pairEN = "Anvil of Resolve",
		}),
	},
	w_penitent_lance = {
		id = "w_penitent_lance", asciiId = "slash", schools = { "Iron", "Storm" }, rarity = "Rare", unlockWave = 4, colorHex = "#9AA5B4",
		titleRU = "Копьё Исповедника", titleEN = "Penitent Lance",
		descRU = "Пробивает линию через самого живучего врага на экране с бесконечным пробитием и +35% по элиткам/боссам.", descEN = "Pierces the highest-HP target on screen with infinite pierce and +35% bonus damage vs elites and bosses.",
		catalystPassiveId = "r_iron_crown", evoId = "a_sovereign_spire", maxLevel = 7,
		levels = buildLevels({
			maxLv = 7, dmg1 = 45, dmgMax = 125, cd1 = 2.30, cdMax = 1.50, area1 = 1.00, areaMax = 1.35,
			amt1 = 1, amtMax = 1, speed = 82, dur1 = 1.4, durMax = 1.6, pierce1 = 999, pierceMax = 999, kb1 = 7.0, kbMax = 10.5,
			pairRU = "Железный Венец", pairEN = "Iron Crown",
		}),
	},
	w_executioner_cleaver = {
		id = "w_executioner_cleaver", asciiId = "slash", schools = { "Iron", "Doom" }, rarity = "Epic", unlockWave = 7, colorHex = "#9AA5B4",
		titleRU = "Топор Палача", titleEN = "Executioner's Cleaver",
		descRU = "Обрушивается на самое плотное скопление врагов, мгновенно казня обычных врагов ниже 20% ОЗ.", descEN = "Crashes onto the densest cluster, instantly executing regular enemies below 20% HP.",
		catalystPassiveId = "r_executioner_brand", evoId = "a_vigil_guillotine", maxLevel = 6,
		levels = buildLevels({
			maxLv = 6, dmg1 = 70, dmgMax = 180, cd1 = 3.20, cdMax = 2.20, area1 = 1.00, areaMax = 1.42,
			amt1 = 1, amtMax = 1, speed = 0, dur1 = 0.30, durMax = 0.30, pierce1 = 999, pierceMax = 999, kb1 = 10.0, kbMax = 14.0,
			pairRU = "Клеймо Палача", pairEN = "Executioner's Brand",
		}),
	},
}

-- ============================================================================
-- 24 ASCENSIONS (×1.75 - ×2.1 Base DPS over MaxLv + Signature Mechanic)
-- ============================================================================
local function makeEvo(
	id: string, asciiId: string, baseId: string, pairId: string, schools: { string }, colorHex: string,
	titleRU: string, titleEN: string, descRU: string, descEN: string,
	dmg: number, cd: number, area: number, amount: number, speed: number, duration: number, pierce: number, knockback: number,
	extra: { [string]: any }?
): any
	local obj: any = {
		id = id, asciiId = asciiId, baseWeaponId = baseId, catalystPassiveId = pairId,
		schools = schools, rarity = "Ascended", isEvolution = true, maxLevel = 1, colorHex = colorHex,
		titleRU = titleRU, titleEN = titleEN, descRU = descRU, descEN = descEN,
		dmg = dmg, cd = cd, area = area, amount = amount, speed = speed, duration = duration, pierce = pierce, knockback = knockback,
		levels = { [1] = { dmg = dmg, cd = cd, area = area, amount = amount, speed = speed, duration = duration, pierce = pierce, knockback = knockback, descRU = descRU, descEN = descEN } },
	}
	if extra then
		for k, v in pairs(extra) do obj[k] = v end
	end
	return obj
end

WeaponConfig.Evolutions = {
	-- School 1: Blood
	a_crimson_cleave = makeEvo("a_crimson_cleave", "bloody_stream", "w_cinder_lash", "r_martyr_heart", { "Blood", "Ash" }, "#FF3B5C",
		"Багряный Росчерк", "Crimson Cleave",
		"ВОЗВЫШЕНИЕ: Гигантские двойные полумесяцы игнорируют 50% брони; криты лечат +3 ОЗ и вызывают 3 кровавых разреза.",
		"ASCENDED: Giant twin crescents ignore 50% armor; crits heal +3 HP and trigger 3 blood bursts.",
		118, 0.85, 1.85, 2, 0, 0.30, 999, 12.5, { ignoreArmor = 0.50, healOnCrit = 3, bonusCrit = 0.25 }),
	a_inquisitor_dome = makeEvo("a_inquisitor_dome", "soul_eater", "w_vigil_sanctum", "r_crimson_chalice", { "Blood", "Iron" }, "#D93848",
		"Купол Инквизиции", "Inquisitor's Dome",
		"ВОЗВЫШЕНИЕ: Тики лечат 0.6 ОЗ/цель (кап 4 ОЗ); каждые 15 ОЗ лечения взрывают купол на +60% радиуса (400% урона).",
		"ASCENDED: Pulses heal 0.6 HP/target (cap 4); every 15 HP healed surges the dome +60% radius for 400% damage.",
		58, 0.36, 2.20, 1, 0, 0.36, 999, 11.0, { healPerTarget = 0.6, healCap = 4, surgeThreshold = 15 }),
	a_scarlet_covenant = makeEvo("a_scarlet_covenant", "bloody_stream", "w_ritual_blade", "r_ash_pact", { "Blood", "Doom" }, "#FF2052",
		"Алый Завет", "Scarlet Covenant",
		"ВОЗВЫШЕНИЕ: Снимает потерю ОЗ (мин. +40% урона), лечит +1 ОЗ за 5 убийств; криты обрушивают 3 кровавых клинка.",
		"ASCENDED: Removes HP drain (min +40% damage), heals +1 HP per 5 kills; crits call down 3 blood blades.",
		220, 0.95, 1.75, 1, 0, 0.36, 999, 13.0, { minMissingBonus = 0.40, bladesOnCrit = 3 }),

	-- School 2: Ash
	a_cathedral_pyre = makeEvo("a_cathedral_pyre", "la_borra", "w_cinder_censer", "r_vigil_candle", { "Ash" }, "#FF7B29",
		"Костёр Собора", "Cathedral Pyre",
		"ВОЗВЫШЕНИЕ: Бесконечное пробитие, огненный взрыв на каждом враге и пылающая борозда огня (3.0с) за снарядом.",
		"ASCENDED: Infinite pierce, fiery blast on every pierced foe, and a 3.0s burning trail behind each sphere.",
		126, 1.20, 1.80, 4, 38, 3.0, 999, 9.5, { trailDuration = 3.0, status = "Burn" }),
	a_ruinous_circle = makeEvo("a_ruinous_circle", "beacon", "w_sepulcher_pillar", "r_bell_clapper", { "Ash", "Crypt" }, "#FF9933",
		"Круг Погибели", "Ruinous Circle",
		"ВОЗВЫШЕНИЕ: 3 столпа заливают треугольник пылающим барьером (×2.2 урона, Горение) и сжигают вражеские снаряды.",
		"ASCENDED: 3 pillars fill their triangle with a blazing barrier (×2.2 tick damage, Burn) destroying enemy projectiles.",
		96, 2.50, 1.65, 3, 0, 14.0, 999, 6.0, { triangleBarrier = true, status = "Burn" }),
	a_black_sun = makeEvo("a_black_sun", "star_evo", "w_eclipse_eye", "r_cursed_ossuary", { "Ash", "Doom" }, "#FF3B5C",
		"Чёрное Солнце", "Black Sun",
		"ВОЗВЫШЕНИЕ: Два спаренных светила вращаются вокруг Стража, поглощая снаряды, стягивая толпу и взрываясь раз в 3.0с.",
		"ASCENDED: Twin eclipsed suns orbit the Warden, devouring projectiles, pulling crowds and collapsing every 3.0s.",
		460, 3.00, 1.85, 2, 3.2, 999, 999, 15.0, { twinOrbit = true, absorbProjectiles = true }),

	-- School 3: Frost
	a_blizzard_oblivion = makeEvo("a_blizzard_oblivion", "crystal", "w_frost_crown", "r_frozen_heart", { "Frost", "Iron" }, "#7CE0FF",
		"Вьюга Забвения", "Blizzard of Oblivion",
		"ВОЗВЫШЕНИЕ: Непрерывная буря радиусом 22 ст. вокруг Стража; враги ближе 10 ст. получают сразу 2 стака Озноба.",
		"ASCENDED: Continuous 22-stud blizzard around the Warden; foes within 10 studs take 2 Chill stacks per pulse.",
		64, 0.40, 2.00, 1, 0, 999, 999, 7.5, { innerRadius = 10, outerRadius = 22, status = "Chill" }),
	a_glacial_shroud = makeEvo("a_glacial_shroud", "crystal", "w_rime_shard", "r_winters_tear", { "Frost" }, "#6CE5FF",
		"Ледяной Саван", "Glacial Shroud",
		"ВОЗВЫШЕНИЕ: Двойной противоположный веер игл; гибель замороженного взрывается 6 пробивными осколками (+2 Озноба).",
		"ASCENDED: Fires opposing twin fans; frozen foes shatter into 6 piercing shards (+2 Chill) on death.",
		76, 0.90, 1.50, 8, 54, 2.2, 4, 5.5, { shatterShards = 6, status = "Chill" }),
	a_northern_verdict = makeEvo("a_northern_verdict", "heaven_sword", "w_crystalline_pendulum", "r_frost_pendulum", { "Frost", "Dusk" }, "#88ECFF",
		"Северный Приговор", "Northern Verdict",
		"ВОЗВЫШЕНИЕ: Два перекрёстных маятника навсегда раскалывают 40% брони элиток/боссов и оставляют дугу ледяных шипов.",
		"ASCENDED: Twin crossed pendulums permanently shatter 40% Elite/Boss armor and leave 2s glacial spike arcs.",
		185, 1.15, 1.75, 2, 0, 2.0, 999, 13.0, { armorShredPermanent = 0.40, frozenMult = 2.5 }),

	-- School 4: Storm
	a_astral_verdict = makeEvo("a_astral_verdict", "holy_compiler", "w_herald_bolt", "r_vigil_hourglass", { "Storm", "Dusk" }, "#88A8FF",
		"Приговор Звёзд", "Astral Verdict",
		"ВОЗВЫШЕНИЕ: Непрерывный залп из 3 копий лунного света без пауз, взрывающихся по области (радиус 6 ст.).",
		"ASCENDED: Relentless stream of 3 moonlit lances bursting in a 6-stud AoE on impact.",
		62, 0.24, 1.40, 3, 66, 2.0, 3, 9.0, { impactAoeRadius = 6 }),
	a_heavens_scourge = makeEvo("a_heavens_scourge", "storm_loop", "w_tempest_signet", "r_echoing_mirror", { "Storm" }, "#80D8FF",
		"Кара Небес", "Heaven's Scourge",
		"ВОЗВЫШЕНИЕ: Каждая молния бьёт дважды (+35% на 2-м ударе через 0.30с) и перескакивает цепью ещё на 4 цели.",
		"ASCENDED: Each bolt strikes twice (+35% second hit after 0.30s) and chains to 4 additional targets.",
		134, 1.55, 1.85, 6, 0, 0.36, 999, 8.5, { doubleStrike = true, chainTargets = 4, status = "Shock" }),
	a_thunder_vault = makeEvo("a_thunder_vault", "storm_loop", "w_tempest_spire", "r_inquisition_rod", { "Storm", "Ash" }, "#90B4FF",
		"Громовой Свод", "Thunder Vault",
		"ВОЗВЫШЕНИЕ: Активные шаровые молнии соединяются режущими электрическими дугами с удвоенным уроном и Оглушением.",
		"ASCENDED: Active storm spheres link via searing electric arcs dealing double damage and Shock.",
		88, 2.10, 1.65, 3, 12, 5.5, 999, 6.5, { linkArcs = true, status = "Shock" }),

	-- School 5: Dusk
	a_wraith_barrage = makeEvo("a_wraith_barrage", "thousand_edge", "w_dusk_stilettos", "r_shadow_gauntlet", { "Dusk" }, "#C490FF",
		"Шквал Призраков", "Wraith Barrage",
		"ВОЗВЫШЕНИЕ: Непрерывный поток стилетов (КД 0.18с); критические попадания рикошетят до 2 раз (+15% за отскок).",
		"ASCENDED: Relentless stiletto stream (0.18s CD); critical hits ricochet up to 2 times (+15% damage per bounce).",
		48, 0.18, 1.25, 2, 76, 1.6, 4, 6.0, { critRicochet = 2, ricochetBonus = 0.15 }),
	a_ossuary_scythe = makeEvo("a_ossuary_scythe", "heaven_sword", "w_reapers_crescent", "r_horsemen_spurs", { "Dusk", "Crypt" }, "#DFBFFF",
		"Вихрь Костей", "Ossuary Scythe",
		"ВОЗВЫШЕНИЕ: Гигантские призрачные косы раскручиваются по расширяющейся спирали через весь экран.",
		"ASCENDED: Colossal spectral scythes expand outward along an Archimedean spiral across the arena.",
		122, 1.25, 1.95, 3, 52, 3.4, 999, 12.5, { spiralTrajectory = true, bonusCrit = 0.30 }),
	a_legion_shades = makeEvo("a_legion_shades", "thousand_edge", "w_assassins_shade", "r_faceless_veil", { "Dusk", "Blood" }, "#C490FF",
		"Легион Теней", "Legion of Shades",
		"ВОЗВЫШЕНИЕ: До 3 активных двойников (85% урона); исчезая, каждый взрывается веером из 8 теневых стилетов.",
		"ASCENDED: Up to 3 active shadow doubles (85% power); each explodes into 8 shadow stilettos on expiry.",
		85, 3.00, 1.45, 3, 0, 5.0, 999, 7.0, { maxShades = 3, deathStilettos = 8 }),

	-- School 6: Doom
	a_miasma_font = makeEvo("a_miasma_font", "la_borra", "w_vial_pestilence", "r_ferryman_lantern", { "Doom" }, "#4CC9B0",
		"Купель Миазмов", "Miasma Font",
		"ВОЗВЫШЕНИЕ: Лужи на +45% шире, плавно плывут за Стражем, мягко втягивают врагов и срезают -25% брони.",
		"ASCENDED: Pools are 45% wider, drift toward the Warden, gently pull regular foes and shred -25% armor.",
		66, 1.85, 2.35, 5, 8.0, 5.5, 999, 3.5, { creeping = true, armorShred = 0.25, status = "Plague" }),
	a_requiem_toll = makeEvo("a_requiem_toll", "beacon", "w_vespers_bell", "r_gallows_clover", { "Doom", "Crypt" }, "#FFE49E",
		"Набат Конца", "Requiem Toll",
		"ВОЗВЫШЕНИЕ: Взрыв каждого погибшего под Меткой Рока перекидывает Рок на всех выживших в радиусе взрыва.",
		"ASCENDED: Every Doom death detonation spreads Doom to all survivors in blast radius (up to 3 chain jumps).",
		104, 2.70, 1.90, 1, 0, 0.80, 999, 9.5, { spreadDoomOnKill = true, status = "Doom" }),
	a_abyssal_fetters = makeEvo("a_abyssal_fetters", "bloody_stream", "w_heretics_chains", "r_sanguine_fang", { "Doom", "Blood" }, "#B56BFF",
		"Кандалы Бездны", "Abyssal Fetters",
		"ВОЗВЫШЕНИЕ: До 8 цепей одновременно; 30% любого урона одному скованному мгновенно дублируется всем остальным.",
		"ASCENDED: Up to 8 active chains; 30% of any damage dealt to one chained foe echoes to all other chained targets.",
		72, 0.30, 1.50, 8, 0, 6.5, 999, 5.0, { damageSharePct = 0.30 }),

	-- School 7: Crypt
	a_codex_damned = makeEvo("a_codex_damned", "unholy_vespers", "w_crypt_breviary", "r_shackles_time", { "Crypt", "Storm" }, "#F5B942",
		"Книга Проклятых", "Codex of the Damned",
		"ВОЗВЫШЕНИЕ: Бесконечное вращение без пауз (×1.8 скорости) + внешнее кольцо горящих страниц (19 ст., Горение).",
		"ASCENDED: Perpetual rotation at ×1.8 speed plus an outer ring of burning pages (19 st) inflicting Burn.",
		78, 0.01, 1.80, 5, 8.6, 999, 999, 11.5, { permanentOrbit = true, outerFireRing = true, status = "Burn" }),
	a_crypt_vanguard = makeEvo("a_crypt_vanguard", "kills", "w_ossuary_choir", "r_burial_whistle", { "Crypt", "Iron" }, "#7CE8D4",
		"Стража Склепа", "Crypt Vanguard",
		"ВОЗВЫШЕНИЕ: Латные рыцари склепа (×2.5 ОЗ, провоцируют элиток) бьют круговыми взмахами и отражают 40% урона шипами.",
		"ASCENDED: Armored crypt knights (×2.5 HP, taunt elites) cleave in wide arcs and reflect 40% damage as thorns.",
		102, 0.80, 1.65, 5, 20, 6.0, 999, 9.5, { tauntElites = true, reflectPct = 0.40 }),
	a_eclipse_flock = makeEvo("a_eclipse_flock", "heaven_sword", "w_murder_crows", "r_scribes_crown", { "Crypt", "Dusk" }, "#C490FF",
		"Стая Затмения", "Eclipse Flock",
		"ВОЗВЫШЕНИЕ: Вороны оставляют шлейф чёрного пламени, а при крите порождают теневого клона на 4.0с (до 2 на ворона).",
		"ASCENDED: Crows trail black fire DoT and spawn 4.0s shadow crow clones on critical dives (cap 2 per crow).",
		118, 0.65, 1.50, 5, 42, 999, 999, 7.0, { blackFireTrail = true, clonesOnCrit = 2 }),

	-- School 8: Iron
	a_iron_maiden = makeEvo("a_iron_maiden", "shield", "w_briar_bulwark", "r_anvil_resolve", { "Iron", "Blood" }, "#DCE4EE",
		"Железная Дева", "Iron Maiden",
		"ВОЗВЫШЕНИЕ: Сплошная шипастая крепость (+250% от Брони), вешает Кровотечение и с 50% шансом отражает снаряды (×3).",
		"ASCENDED: Continuous spiked fortress (+250% Armor scaling), inflicts Bleed and reflects 50% of enemy shots at ×3 damage.",
		88, 0.35, 1.65, 6, 4.8, 999, 999, 14.5, { armorScaling = 2.5, reflectChance = 0.50, status = "Bleed" }),
	a_sovereign_spire = makeEvo("a_sovereign_spire", "holy_compiler", "w_penitent_lance", "r_iron_crown", { "Iron", "Storm" }, "#FFF1C1",
		"Шпиль Приговора", "Sovereign Spire",
		"ВОЗВЫШЕНИЕ: Мгновенный луч через весь экран, игнорирует 100% брони, +60% по боссам и 5 ромбовидных взрывов вдоль пути.",
		"ASCENDED: Instant full-screen beam ignoring 100% armor, +60% vs bosses/elites, and 5 sequential diamond blasts.",
		235, 1.25, 1.70, 1, 0, 0.45, 999, 13.0, { ignoreArmor = 1.0, bossBonus = 0.60, trailBlasts = 5 }),
	a_vigil_guillotine = makeEvo("a_vigil_guillotine", "slash", "w_executioner_cleaver", "r_executioner_brand", { "Iron", "Doom" }, "#FF2052",
		"Гильотина Дозора", "Vigil Guillotine",
		"ВОЗВЫШЕНИЕ: Крестообразная волна на 30 ст. по X/Z; каждая казнённая элитка навсегда даёт +1% ко всему урону (до +50%).",
		"ASCENDED: 30-stud X/Z shockwave cross; every executed elite permanently grants +1% total damage (cap +50%).",
		340, 1.80, 1.90, 1, 0, 0.36, 999, 16.0, { crossLength = 30, executeThreshold = 0.20, eliteKillStackCap = 50 }),
}

-- ============================================================================
-- 24 PASSIVE & TRIGGER RELICS (Exact 1-to-1 Ascension Pairs)
-- ============================================================================
WeaponConfig.Passives = {
	r_martyr_heart = { id = "r_martyr_heart", schools = { "Blood" }, rarity = "Common", unlockWave = 1, colorHex = "#D93848", titleRU = "Сердце Мученика", titleEN = "Martyr's Heart", descRU = "+20% максимального здоровья за уровень.", descEN = "+20% Max HP per level.", maxLevel = 5, evoWeaponId = "w_cinder_lash", bonuses = { maxHpPct = 0.20 } },
	r_crimson_chalice = { id = "r_crimson_chalice", schools = { "Blood" }, rarity = "Common", unlockWave = 1, colorHex = "#D93848", titleRU = "Алая Чаша", titleEN = "Crimson Chalice", descRU = "+0.8 ОЗ/сек регенерации и +8% силы лечения за уровень.", descEN = "+0.8 HP/s Regeneration and +8% Heal Power per level.", maxLevel = 5, evoWeaponId = "w_vigil_sanctum", bonuses = { regen = 0.80, healPower = 0.08 } },
	r_shadow_gauntlet = { id = "r_shadow_gauntlet", schools = { "Dusk" }, rarity = "Common", unlockWave = 1, colorHex = "#A76BFF", titleRU = "Перчатка Тени", titleEN = "Shadow Gauntlet", descRU = "+15% скорости снарядов и +6% шанса крита за уровень.", descEN = "+15% Projectile Speed and +6% Crit Chance per level.", maxLevel = 5, evoWeaponId = "w_dusk_stilettos", bonuses = { projSpeed = 0.15, critChance = 0.06 } },
	r_vigil_hourglass = { id = "r_vigil_hourglass", schools = { "Storm" }, rarity = "Common", unlockWave = 1, colorHex = "#6B8CFF", titleRU = "Песочные Часы Дозора", titleEN = "Vigil Hourglass", descRU = "-8% времени перезарядки всех навыков за уровень.", descEN = "-8% Cooldown for all weapons and skills per level.", maxLevel = 5, evoWeaponId = "w_herald_bolt", bonuses = { cooldown = 0.08 } },
	r_shackles_time = { id = "r_shackles_time", schools = { "Crypt" }, rarity = "Common", unlockWave = 1, colorHex = "#4CC9B0", titleRU = "Оковы Времени", titleEN = "Shackles of Time", descRU = "+15% длительности эффектов, луж и орбиталов за уровень.", descEN = "+15% Duration for effects, pools, and orbitals per level.", maxLevel = 5, evoWeaponId = "w_crypt_breviary", bonuses = { duration = 0.15 } },
	r_ferryman_lantern = { id = "r_ferryman_lantern", schools = { "Doom" }, rarity = "Common", unlockWave = 2, colorHex = "#7FB069", titleRU = "Фонарь Паромщика", titleEN = "Ferryman's Lantern", descRU = "+35% радиуса и скорости притяжения душ (XP) и золота за уровень.", descEN = "+35% Soul (XP) and Gold pickup radius and pull speed per level.", maxLevel = 5, evoWeaponId = "w_vial_pestilence", bonuses = { magnet = 0.35 } },
	r_frozen_heart = { id = "r_frozen_heart", schools = { "Frost" }, rarity = "Common", unlockWave = 2, colorHex = "#56C2E6", titleRU = "Оледеневшее Сердце", titleEN = "Frozen Heart", descRU = "При получении удара (КД 5с) замораживает врагов (14 ст., 1.5с); убийство замороженных даёт +10% урона на 4с.", descEN = "On taking damage (5s ICD): freezes foes within 14 studs for 1.5s; killing Frozen foes grants +10% damage for 4s (up to 1+Lv stacks).", maxLevel = 5, evoWeaponId = "w_frost_crown", bonuses = {}, trigger = "OnTakeDamage_Freeze_OnKill_Stack" },
	r_echoing_mirror = { id = "r_echoing_mirror", schools = { "Storm" }, rarity = "Rare", unlockWave = 3, colorHex = "#6B8CFF", titleRU = "Зеркало Эха", titleEN = "Echoing Mirror", descRU = "+1 дополнительный снаряд/удар ко всему оружию за уровень.", descEN = "+1 Bonus Projectile/Strike to all weapons per level.", maxLevel = 3, evoWeaponId = "w_tempest_signet", bonuses = { amount = 1 } },
	r_horsemen_spurs = { id = "r_horsemen_spurs", schools = { "Dusk" }, rarity = "Rare", unlockWave = 3, colorHex = "#A76BFF", titleRU = "Шпоры Всадника", titleEN = "Horsemen's Spurs", descRU = "+12% скорости бега, -10% КД рывка; рывок оставляет огненный след пепла (18×ур./сек, 2.5с).", descEN = "+12% Move Speed, -10% Dash CD; Dash leaves a 2.5s burning ash trail (18×Lv dmg/s, Burn).", maxLevel = 5, evoWeaponId = "w_reapers_crescent", bonuses = { moveSpeed = 0.12, dashCooldown = 0.10 }, trigger = "OnDash_AshTrail" },
	r_anvil_resolve = { id = "r_anvil_resolve", schools = { "Iron" }, rarity = "Rare", unlockWave = 3, colorHex = "#9AA5B4", titleRU = "Наковальня Стойкости", titleEN = "Anvil of Resolve", descRU = "Стоя на месте: +3 Брони и +22% скорости атаки за уровень (держится ещё 0.6с после шага).", descEN = "While standing still: +3 Armor and +22% Attack Speed per level (lingers 0.6s after moving).", maxLevel = 4, evoWeaponId = "w_briar_bulwark", bonuses = {}, trigger = "OnStandStill_Anvil" },
	r_vigil_candle = { id = "r_vigil_candle", schools = { "Ash" }, rarity = "Rare", unlockWave = 4, colorHex = "#F28C38", titleRU = "Поминальная Свеча", titleEN = "Vigil Candle", descRU = "+12% области и размера всех атак за уровень.", descEN = "+12% Area and size for all attacks per level.", maxLevel = 5, evoWeaponId = "w_cinder_censer", bonuses = { area = 0.12 } },
	r_iron_crown = { id = "r_iron_crown", schools = { "Iron" }, rarity = "Rare", unlockWave = 4, colorHex = "#9AA5B4", titleRU = "Железный Венец", titleEN = "Iron Crown", descRU = "+12% базового урона и +8% урона по элиткам и боссам за уровень.", descEN = "+12% Base Damage and +8% Elite/Boss damage per level.", maxLevel = 5, evoWeaponId = "w_penitent_lance", bonuses = { might = 0.12, eliteDamage = 0.08 } },
	r_burial_whistle = { id = "r_burial_whistle", schools = { "Crypt" }, rarity = "Rare", unlockWave = 4, colorHex = "#4CC9B0", titleRU = "Погребальный Свисток", titleEN = "Burial Whistle", descRU = "+20% урона призывов; каждые 18-2×ур. убийств выпускает самонаводящийся пылающий череп (60×ур. AoE).", descEN = "+20% Summon Damage; every max(8, 18-2×Lv) kills fires a homing flaming skull (60×Lv AoE).", maxLevel = 4, evoWeaponId = "w_ossuary_choir", bonuses = { summonDamage = 0.20 }, trigger = "OnKill_FlamingSkull" },
	r_winters_tear = { id = "r_winters_tear", schools = { "Frost" }, rarity = "Rare", unlockWave = 5, colorHex = "#56C2E6", titleRU = "Слеза Зимы", titleEN = "Winter's Tear", descRU = "+2 Брони и +15% длительности контроля (Freeze / Shock / Chill) за уровень.", descEN = "+2 Armor and +15% Control duration (Freeze / Shock / Chill) per level.", maxLevel = 5, evoWeaponId = "w_rime_shard", bonuses = { armor = 2, controlDuration = 0.15 } },
	r_gallows_clover = { id = "r_gallows_clover", schools = { "Doom" }, rarity = "Rare", unlockWave = 5, colorHex = "#7FB069", titleRU = "Клевер Висельника", titleEN = "Gallows Clover", descRU = "+15% Удачи за уровень.", descEN = "+15% Luck per level.", maxLevel = 5, evoWeaponId = "w_vespers_bell", bonuses = { luck = 0.15 } },
	r_sanguine_fang = { id = "r_sanguine_fang", schools = { "Blood" }, rarity = "Epic", unlockWave = 6, colorHex = "#D93848", titleRU = "Кровавый Клык", titleEN = "Sanguine Fang", descRU = "При крите (ICD 0.15с): +2%×ур. вампиризма (кап 5 ОЗ); избыток лечения копит щит до 20% макс. ОЗ.", descEN = "On Crit (0.15s ICD): +2%×Lv lifesteal (cap 5 HP); overheal builds a shield up to 20% Max HP (stacks with Blood 4 to 50%).", maxLevel = 3, evoWeaponId = "w_heretics_chains", bonuses = { bloodShieldCap = 0.20 }, trigger = "OnCrit_LifestealShield" },
	r_scribes_crown = { id = "r_scribes_crown", schools = { "Crypt" }, rarity = "Epic", unlockWave = 6, colorHex = "#4CC9B0", titleRU = "Корона Книжника", titleEN = "Scribe's Crown", descRU = "+15% опыта/золота; подбор XP даёт +2% скорости атаки на 3.5с (до 5×ур. стаков).", descEN = "+15% XP/Gold; picking up XP grants +2% Attack Speed for 3.5s (up to 5×Lv stacks).", maxLevel = 4, evoWeaponId = "w_murder_crows", bonuses = { greed = 0.15, growth = 0.15 }, trigger = "OnPickupXP_Haste" },
	r_frost_pendulum = { id = "r_frost_pendulum", schools = { "Frost" }, rarity = "Epic", unlockWave = 6, colorHex = "#56C2E6", titleRU = "Маятник Стужи", titleEN = "Frost Pendulum", descRU = "Рывок оставляет ледяную полосу (+2 Озноба, 2+ур. сек) и гарантирует 100% крит на следующую атаку.", descEN = "Dash leaves an ice strip (+2 Chill, 2+Lv sec) and charges 100% Crit Chance on your next attack.", maxLevel = 3, evoWeaponId = "w_crystalline_pendulum", bonuses = {}, trigger = "OnDash_IceCrit" },
	r_inquisition_rod = { id = "r_inquisition_rod", schools = { "Storm" }, rarity = "Epic", unlockWave = 6, colorHex = "#6B8CFF", titleRU = "Громоотвод Инквизиции", titleEN = "Inquisition Rod", descRU = "Каждые 14-2×ур. прямых попаданий (ICD 0.2с) бьёт бесплатной цепной молнией по 3+ур. целям (35×ур.).", descEN = "Every 14-2×Lv direct hits (0.2s ICD) unleashes free chain lightning across 3+Lv targets (35×Lv dmg).", maxLevel = 3, evoWeaponId = "w_tempest_spire", bonuses = {}, trigger = "OnHit_ChainLightning" },
	r_executioner_brand = { id = "r_executioner_brand", schools = { "Iron" }, rarity = "Epic", unlockWave = 7, colorHex = "#9AA5B4", titleRU = "Клеймо Палача", titleEN = "Executioner's Brand", descRU = "+25% крит. урона за ур.; криты по целям ниже 30% ОЗ наносят ещё +40% урона.", descEN = "+25% Crit Damage per level; crits against foes below 30% HP deal an extra +40% damage.", maxLevel = 3, evoWeaponId = "w_executioner_cleaver", bonuses = { critMult = 0.25 }, trigger = "OnCrit_LowHPBonus" },
	r_bell_clapper = { id = "r_bell_clapper", schools = { "Ash" }, rarity = "Epic", unlockWave = 7, colorHex = "#F28C38", titleRU = "Язык Колокола", titleEN = "Bell Clapper", descRU = "+15% частоты тиков DoT/аур/столпов и +20% силы отбрасывания за уровень.", descEN = "+15% DoT/aura/pillar tick rate and +20% Knockback force per level.", maxLevel = 3, evoWeaponId = "w_sepulcher_pillar", bonuses = { dotTickRate = 0.15, knockback = 0.20 } },
	r_cursed_ossuary = { id = "r_cursed_ossuary", schools = { "Doom" }, rarity = "Cursed", unlockWave = 7, colorHex = "#FF3B5C", titleRU = "Череп Проклятия", titleEN = "Cursed Ossuary", descRU = "+25% урона и +30% опыта/золота за уровень.", descEN = "+25% Damage and +30% XP/Gold per level.", riskRU = "+20% числа и +10% скорости врагов за уровень.", riskEN = "+20% enemy count and +10% enemy speed per level.", maxLevel = 3, evoWeaponId = "w_eclipse_eye", bonuses = { might = 0.25, growth = 0.30, greed = 0.30, enemyCountPct = 0.20, enemySpeedPct = 0.10 } },
	r_ash_pact = { id = "r_ash_pact", schools = { "Blood" }, rarity = "Cursed", unlockWave = 8, colorHex = "#FF3B5C", titleRU = "Пакт Пепла", titleEN = "Ash Pact", descRU = "+30% урона при ОЗ ниже 60% и +1 заряд Воскрешения на 3 уровне.", descEN = "+30% Damage while below 60% HP, plus +1 Revival charge at Level 3.", riskRU = "-10% максимального ОЗ за уровень.", riskEN = "-10% Max HP per level.", maxLevel = 3, evoWeaponId = "w_ritual_blade", bonuses = { maxHpPct = -0.10 }, trigger = "LowHP_Might_Lv3_Revive" },
	r_faceless_veil = { id = "r_faceless_veil", schools = { "Dusk" }, rarity = "Mythic", unlockWave = 8, colorHex = "#F5B942", titleRU = "Вуаль Безликого", titleEN = "Faceless Veil", descRU = "Рывок даёт 0.8+0.35×ур. сек неуязвимости, проход сквозь врагов и +40% крит. урона на 2.5с.", descEN = "Dash grants 0.8+0.35×Lv sec invulnerability, phasing through enemies, and +40% Crit Damage for 2.5s.", maxLevel = 3, evoWeaponId = "w_assassins_shade", bonuses = {}, trigger = "OnDash_PhaseCrit" },
}

function WeaponConfig.resolveId(id: string): string
	return WeaponConfig.LegacyIdAliases[id] or id
end

function WeaponConfig.getWeaponDef(id: string): any
	local resolved = WeaponConfig.resolveId(id)
	return WeaponConfig.Weapons[resolved] or WeaponConfig.Evolutions[resolved]
end

return WeaponConfig