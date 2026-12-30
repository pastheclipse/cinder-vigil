--!strict
-- GameConfig.luau
-- Strictly European Dark-Gothic Heroes, Districts (Stages), Bestiary & Vigil World Layout for "Cinder Vigil"
-- 0% IT jargon, 0% clone names. Includes v1 -> v2 ID resolvers for seamless save migration.

local GameConfig = {}

GameConfig.DefaultMaxWeaponSlots = 6
GameConfig.OverclockMaxWeaponSlots = 7
GameConfig.MaxPassiveSlots = 6
GameConfig.ArenaSpacing = 900
GameConfig.HyperClockMult = 1.8
GameConfig.HyperGoldBonus = 0.50

GameConfig.HeroIdAliases = {
	antonio = "hero_cassian",
	imelda = "hero_celeste",
	pasqualina = "hero_aurelia",
	gennaro = "hero_corvin",
	dracul = "hero_dracul",
	architect = "hero_seraph",
}

GameConfig.StageIdAliases = {
	forest = "stage_01",
	library = "stage_02",
	mainframe = "stage_03",
	chapel = "stage_04",
}

function GameConfig.resolveHeroId(id: string?): string
	if not id or id == "" then
		return "hero_cassian"
	end
	local mapped = GameConfig.HeroIdAliases[id] or id
	if GameConfig.Heroes and GameConfig.Heroes[mapped] then
		return mapped
	end
	return "hero_cassian"
end

function GameConfig.resolveStageId(id: string?): string
	if not id or id == "" then
		return "stage_01"
	end
	local mapped = GameConfig.StageIdAliases[id] or id
	if GameConfig.Stages and GameConfig.Stages[mapped] then
		return mapped
	end
	return "stage_01"
end

GameConfig.HeroOrder = {
	"hero_cassian",
	"hero_celeste",
	"hero_aurelia",
	"hero_veyla",
	"hero_corvin",
	"hero_mordecai",
	"hero_brand",
	"hero_soren",
	"hero_dracul",
	"hero_seraph",
}

GameConfig.Heroes = {
	hero_cassian = {
		id = "hero_cassian",
		asciiId = "hero_cassian",
		unlockType = "free",
		cost = 0,
		crystalCost = 0,
		startWeapon = "w_cinder_lash",
		maxHp = 120,
		moveSpeed = 24.5,
		dashCooldown = 3.8,
		slashCooldown = 2.4,
		slashDmgMult = 1.0,
		slashReachMult = 1.05,
		bonus = { mightPer5Lv = 0.10 },
		titleRU = "Кассиан",
		titleEN = "Cassian",
		roleRU = "Охотник Пепла",
		roleEN = "Ash Hunter",
		descRU = "Плеть Пепла. Универсал: +10% мощи каждые 5 ур., сбалансированный рывок и взмах.",
		descEN = "Cinder Lash. All-rounder: +10% Might every 5 lv, balanced dash & slash.",
		colorHex = "#3AF2C8",
	},
	hero_celeste = {
		id = "hero_celeste",
		asciiId = "hero_celeste",
		unlockType = "gold",
		cost = 300,
		crystalCost = 0,
		startWeapon = "w_herald_bolt",
		maxHp = 95,
		moveSpeed = 24.0,
		dashCooldown = 4.8,
		slashCooldown = 3.5,
		slashDmgMult = 0.90,
		slashReachMult = 1.00,
		bonus = { growth = 0.30, cooldown = 0.05 },
		titleRU = "Селеста",
		titleEN = "Celeste",
		roleRU = "Архивариус",
		roleEN = "Archivist",
		descRU = "Стрела Вестника. Хрупкий маг: +30% опыта, -5% КД, долгий рывок и взмах.",
		descEN = "Herald's Bolt. Fragile caster: +30% XP, -5% CD, longer dash & strike CD.",
		colorHex = "#4BA3FF",
	},
	hero_aurelia = {
		id = "hero_aurelia",
		asciiId = "hero_aurelia",
		unlockType = "gold",
		cost = 500,
		crystalCost = 0,
		startWeapon = "w_crypt_breviary",
		maxHp = 100,
		moveSpeed = 24.0,
		dashCooldown = 4.6,
		slashCooldown = 3.4,
		slashDmgMult = 0.95,
		slashReachMult = 1.10,
		bonus = { projSpeed = 0.25, duration = 0.25 },
		titleRU = "Аурелия",
		titleEN = "Aurelia",
		roleRU = "Хранительница Рун",
		roleEN = "Rune Keeper",
		descRU = "Требник Склепа. Заклинательница: +25% скор. и длит. снарядов.",
		descEN = "Crypt Breviary. Mystic caster: +25% Projectile Speed & Duration.",
		colorHex = "#F5B942",
	},
	hero_corvin = {
		id = "hero_corvin",
		asciiId = "hero_corvin",
		unlockType = "gold",
		cost = 800,
		crystalCost = 0,
		startWeapon = "w_dusk_stilettos",
		maxHp = 95,
		moveSpeed = 27.0,
		dashCooldown = 2.6,
		slashCooldown = 1.8,
		slashDmgMult = 0.95,
		slashReachMult = 0.95,
		bonus = { amount = 1, critChance = 0.10 },
		titleRU = "Корвин",
		titleEN = "Corvin",
		roleRU = "Мастер Стилетов",
		roleEN = "Stiletto Master",
		descRU = "Стилеты Сумерек. Ассасин: +1 снаряд, +10% крита, быстрейший рывок и удар.",
		descEN = "Dusk Stilettos. Assassin: +1 Projectile, +10% Crit, fastest dash & strike.",
		colorHex = "#FF3B5C",
	},
	hero_veyla = {
		id = "hero_veyla",
		asciiId = "hero_veyla",
		unlockType = "gold",
		cost = 650,
		crystalCost = 0,
		startWeapon = "w_frost_crown",
		maxHp = 105,
		moveSpeed = 23.5,
		dashCooldown = 4.5,
		slashCooldown = 3.2,
		slashDmgMult = 1.00,
		slashReachMult = 1.18,
		bonus = { area = 0.18, cooldown = 0.10 },
		titleRU = "Вейла",
		titleEN = "Veyla",
		roleRU = "Ледяная Вдова",
		roleEN = "Frost Cantor",
		descRU = "Венец Инея. Криомант: +18% области, -10% КД, широкий взмах скипетра.",
		descEN = "Frost Crown. Cryomancer: +18% Area, -10% Cooldown, wide scepter sweep.",
		colorHex = "#56C2E6",
	},
	hero_mordecai = {
		id = "hero_mordecai",
		asciiId = "hero_mordecai",
		unlockType = "gold",
		cost = 950,
		crystalCost = 0,
		startWeapon = "w_vial_pestilence",
		maxHp = 115,
		moveSpeed = 23.5,
		dashCooldown = 4.4,
		slashCooldown = 3.0,
		slashDmgMult = 1.05,
		slashReachMult = 1.05,
		bonus = { duration = 0.30, might = 0.12 },
		titleRU = "Мордекай",
		titleEN = "Mordecai",
		roleRU = "Чумной Звонарь",
		roleEN = "Plague Bellringer",
		descRU = "Склянка Мора. Алхимик: +30% длит. эффектов и +12% мощи.",
		descEN = "Vial of Pestilence. Alchemist: +30% Effect Duration & +12% Might.",
		colorHex = "#7FB069",
	},
	hero_brand = {
		id = "hero_brand",
		asciiId = "hero_brand",
		unlockType = "gold",
		cost = 1100,
		crystalCost = 0,
		startWeapon = "w_briar_bulwark",
		maxHp = 175,
		moveSpeed = 21.5,
		dashCooldown = 6.0,
		slashCooldown = 3.8,
		slashDmgMult = 1.55,
		slashReachMult = 1.20,
		bonus = { armor = 5, regen = 1.0 },
		titleRU = "Бранд",
		titleEN = "Brand",
		roleRU = "Железный Исповедник",
		roleEN = "Iron Penitent",
		descRU = "Терновый Оплот. Танк: +5 брони, +1 ОЗ/с, сокрушительный удар булавой (1.55×).",
		descEN = "Briar Bulwark. Tank: +5 Armor, +1 HP/s, crushing heavy mace slam (1.55×).",
		colorHex = "#C8A464",
	},
	hero_soren = {
		id = "hero_soren",
		asciiId = "hero_soren",
		unlockType = "gold",
		cost = 1250,
		crystalCost = 0,
		startWeapon = "w_cinder_censer",
		maxHp = 115,
		moveSpeed = 24.5,
		dashCooldown = 4.2,
		slashCooldown = 2.8,
		slashDmgMult = 1.15,
		slashReachMult = 1.12,
		bonus = { might = 0.15, area = 0.15 },
		titleRU = "Сорен",
		titleEN = "Soren",
		roleRU = "Дьякон Пепла",
		roleEN = "Cinder Deacon",
		descRU = "Кадило Пепла. Боевой пиромант: +15% мощи, +15% области и мощный взмах.",
		descEN = "Cinder Censer. Battle pyromancer: +15% Might, +15% Area & heavy cleave.",
		colorHex = "#F28C38",
	},
	hero_dracul = {
		id = "hero_dracul",
		asciiId = "hero_dracul",
		unlockType = "vip_or_crystal",
		passId = "pass_vip",
		cost = 0,
		crystalCost = 120,
		startWeapon = "w_vigil_sanctum",
		maxHp = 135,
		moveSpeed = 26.0,
		dashCooldown = 3.2,
		slashCooldown = 2.2,
		slashDmgMult = 1.20,
		slashReachMult = 1.15,
		bonus = { lifesteal = 0.03, might = 0.15 },
		titleRU = "Лорд Дракул",
		titleEN = "Lord Dracul",
		roleRU = "Владыка Крови",
		roleEN = "Blood Lord",
		descRU = "Обетный Пропуск или 120 ❖. Круг Отпевания, 3% вампиризм, +15% мощи, быстрый меч.",
		descEN = "Vow Pass or 120 ❖. Vigil Sanctum, 3% lifesteal, +15% Might, swift greatsaber.",
		colorHex = "#FF1E38",
	},
	hero_seraph = {
		id = "hero_seraph",
		asciiId = "hero_seraph",
		unlockType = "pass_or_crystal",
		passId = "pass_seraph",
		cost = 0,
		crystalCost = 180,
		startWeapon = "w_tempest_signet",
		maxHp = 120,
		moveSpeed = 25.5,
		dashCooldown = 3.4,
		slashCooldown = 2.7,
		slashDmgMult = 1.10,
		slashReachMult = 1.15,
		bonus = { cooldown = 0.12, luck = 0.30, amount = 1 },
		titleRU = "Серафим Затмения",
		titleEN = "Eclipse Seraph",
		roleRU = "Падший Страж",
		roleEN = "Fallen Warden",
		descRU = "Печать Затмения или 180 ❖. Перстень Грозы, -12% КД, +1 снаряд, +30% удачи.",
		descEN = "Eclipse Seal or 180 ❖. Tempest Signet, -12% CD, +1 Projectile, +30% Luck.",
		colorHex = "#B56BFF",
	},
}

GameConfig.StageOrder = { "stage_01", "stage_02", "stage_03", "stage_04" }

GameConfig.Stages = {
	stage_01 = {
		id = "stage_01",
		titleRU = "[01] Проклятая Чаща",
		titleEN = "[01] Cursed Thicket",
		descRU = "Мрачный ночной лес, кишащий нетопырями, скелетами-дозорными и оборотнями.",
		descEN = "Dark nocturnal woods swarming with bats, watch-skeletons, ghouls, and werewolves.",
		colorHex = "#4CC9B0",
		unlockedDefault = true,
		unlockGold = 0,
		bounds = { minX = -290, maxX = 290, minZ = -290, maxZ = 290 },
		goldMult = 1.0,
		xpMult = 1.0,
		difficultyMult = 1.0,
		breakableId = "torch",
		bossId = "boss_ent",
		durationSec = 720,
		waves = {
			{ startSec = 0, endSec = 120, spawnInterval = 1.05, batchSize = 3, maxMobs = 36, mobs = { "bat", "bat", "skeleton" }, eliteId = "skeleton" },
			{ startSec = 120, endSec = 240, spawnInterval = 0.92, batchSize = 4, maxMobs = 56, mobs = { "bat", "skeleton", "skeleton" }, eliteId = "ghoul" },
			{ startSec = 240, endSec = 360, spawnInterval = 0.80, batchSize = 5, maxMobs = 78, mobs = { "skeleton", "ghoul", "ghoul" }, eliteId = "ghoul" },
			{ startSec = 360, endSec = 480, spawnInterval = 0.70, batchSize = 5, maxMobs = 102, mobs = { "ghoul", "ghoul", "werewolf" }, eliteId = "werewolf" },
			{ startSec = 480, endSec = 600, spawnInterval = 0.60, batchSize = 6, maxMobs = 128, mobs = { "skeleton", "ghoul", "werewolf", "werewolf" }, eliteId = "werewolf" },
			{ startSec = 600, endSec = 720, spawnInterval = 0.50, batchSize = 7, maxMobs = 155, mobs = { "ghoul", "werewolf", "werewolf" }, eliteId = "werewolf" },
		},
	},
	stage_02 = {
		id = "stage_02",
		titleRU = "[02] Забытый Скрипторий",
		titleEN = "[02] Forgotten Scriptorium",
		descRU = "Древние своды рукописей и свечей. Вдоль нефа сокрыты Песочные Часы Дозора и Корона Книжника.",
		descEN = "Ancient vaulted scriptorium of candles and tomes. Forgotten relics await along the nave.",
		colorHex = "#E5C07B",
		unlockedDefault = false,
		unlockGold = 400,
		bounds = { minX = -350, maxX = 350, minZ = -170, maxZ = 170 },
		goldMult = 1.25,
		xpMult = 1.2,
		difficultyMult = 1.25,
		breakableId = "bookshelf",
		bossId = "boss_librarian",
		durationSec = 720,
		floorPassives = {
			{ id = "r_vigil_hourglass", x = -110, z = 0 },
			{ id = "r_scribes_crown", x = 110, z = 0 },
		},
		waves = {
			{ startSec = 0, endSec = 120, spawnInterval = 1.00, batchSize = 3, maxMobs = 38, mobs = { "tome", "tome", "scholar" }, eliteId = "scholar" },
			{ startSec = 120, endSec = 240, spawnInterval = 0.88, batchSize = 4, maxMobs = 60, mobs = { "tome", "scholar", "scholar" }, eliteId = "gargoyle" },
			{ startSec = 240, endSec = 360, spawnInterval = 0.78, batchSize = 5, maxMobs = 82, mobs = { "scholar", "gargoyle", "gargoyle" }, eliteId = "gargoyle" },
			{ startSec = 360, endSec = 480, spawnInterval = 0.68, batchSize = 5, maxMobs = 106, mobs = { "gargoyle", "gargoyle", "armor" }, eliteId = "armor" },
			{ startSec = 480, endSec = 600, spawnInterval = 0.58, batchSize = 6, maxMobs = 132, mobs = { "scholar", "gargoyle", "armor", "armor" }, eliteId = "armor" },
			{ startSec = 600, endSec = 720, spawnInterval = 0.48, batchSize = 7, maxMobs = 156, mobs = { "gargoyle", "armor", "armor" }, eliteId = "armor" },
		},
	},
	stage_03 = {
		id = "stage_03",
		titleRU = "[03] Катакомбы Оссуария",
		titleEN = "[03] Ossuary Catacombs",
		descRU = "Костяные галереи под городом, пронизанные полосами багрового пламени. Высокая добыча.",
		descEN = "Subterranean bone galleries swept by crimson flame wards. Rich gold and soul bounty.",
		colorHex = "#6B8CFF",
		unlockedDefault = false,
		unlockGold = 900,
		bounds = { minX = -275, maxX = 275, minZ = -275, maxZ = 275 },
		goldMult = 1.5,
		xpMult = 1.4,
		difficultyMult = 1.55,
		breakableId = "pillar",
		bossId = "boss_kernel",
		durationSec = 720,
		hasLaserHazard = true,
		waves = {
			{ startSec = 0, endSec = 120, spawnInterval = 0.98, batchSize = 3, maxMobs = 40, mobs = { "bug", "bug", "worm" }, eliteId = "worm" },
			{ startSec = 120, endSec = 240, spawnInterval = 0.86, batchSize = 4, maxMobs = 64, mobs = { "bug", "worm", "worm" }, eliteId = "drone" },
			{ startSec = 240, endSec = 360, spawnInterval = 0.76, batchSize = 5, maxMobs = 88, mobs = { "worm", "drone", "drone" }, eliteId = "drone" },
			{ startSec = 360, endSec = 480, spawnInterval = 0.66, batchSize = 5, maxMobs = 112, mobs = { "drone", "drone", "golem" }, eliteId = "golem" },
			{ startSec = 480, endSec = 600, spawnInterval = 0.56, batchSize = 6, maxMobs = 136, mobs = { "worm", "drone", "golem", "golem" }, eliteId = "golem" },
			{ startSec = 600, endSec = 720, spawnInterval = 0.46, batchSize = 7, maxMobs = 158, mobs = { "drone", "golem", "golem" }, eliteId = "golem" },
		},
	},
	stage_04 = {
		id = "stage_04",
		titleRU = "[04] Капелла Пепла",
		titleEN = "[04] Chapel of Ash",
		descRU = "Последний рубеж Дозора. Удвоенное золото за выживание среди жнецов, серафимов и рыцарей крови.",
		descEN = "Final sanctum of the Vigil. 2x Gold multiplier amidst reapers, seraphs, and blood knights.",
		colorHex = "#D93848",
		unlockedDefault = false,
		unlockGold = 1600,
		bounds = { minX = -285, maxX = 285, minZ = -285, maxZ = 285 },
		goldMult = 2.0,
		xpMult = 1.75,
		difficultyMult = 1.95,
		breakableId = "pillar",
		bossId = "boss_overlord",
		durationSec = 720,
		waves = {
			{ startSec = 0, endSec = 120, spawnInterval = 0.95, batchSize = 3, maxMobs = 42, mobs = { "cultist", "cultist", "reaper" }, eliteId = "reaper" },
			{ startSec = 120, endSec = 240, spawnInterval = 0.84, batchSize = 4, maxMobs = 66, mobs = { "cultist", "reaper", "reaper" }, eliteId = "seraph" },
			{ startSec = 240, endSec = 360, spawnInterval = 0.74, batchSize = 5, maxMobs = 92, mobs = { "reaper", "seraph", "seraph" }, eliteId = "seraph" },
			{ startSec = 360, endSec = 480, spawnInterval = 0.64, batchSize = 6, maxMobs = 116, mobs = { "seraph", "seraph", "vampire_knight" }, eliteId = "vampire_knight" },
			{ startSec = 480, endSec = 600, spawnInterval = 0.54, batchSize = 6, maxMobs = 140, mobs = { "reaper", "seraph", "vampire_knight", "vampire_knight" }, eliteId = "vampire_knight" },
			{ startSec = 600, endSec = 720, spawnInterval = 0.45, batchSize = 7, maxMobs = 160, mobs = { "seraph", "vampire_knight", "vampire_knight" }, eliteId = "vampire_knight" },
		},
	},
}

GameConfig.Mobs = {
	bat = { id = "bat", asciiId = "bat", isFlying = true, titleRU = "Ночной Нетопырь", titleEN = "Night Bat", hp = 14, dmg = 7, speed = 13.5, xp = 3, radius = 1.9, kbMult = 1.2, colorHex = "#AA88FF" },
	skeleton = { id = "skeleton", asciiId = "skeleton", isFlying = false, titleRU = "Скелет-Дозорный", titleEN = "Watch Skeleton", hp = 30, dmg = 10, speed = 10.5, xp = 5, radius = 2.2, kbMult = 1.0, colorHex = "#DDDDDD" },
	ghoul = { id = "ghoul", asciiId = "ghoul", isFlying = false, titleRU = "Чумной Упырь", titleEN = "Plague Ghoul", hp = 56, dmg = 13, speed = 12.5, xp = 8, radius = 2.3, kbMult = 0.85, colorHex = "#77DD88" },
	werewolf = { id = "werewolf", asciiId = "werewolf", isFlying = false, titleRU = "Волк-Оборотень", titleEN = "Dire Werewolf", hp = 98, dmg = 17, speed = 15.0, xp = 13, radius = 2.6, kbMult = 0.65, colorHex = "#FF8855" },
	tome = { id = "tome", asciiId = "tome", isFlying = true, titleRU = "Проклятый Фолиант", titleEN = "Cursed Tome", hp = 18, dmg = 9, speed = 14.0, xp = 4, radius = 2.0, kbMult = 1.15, colorHex = "#FFCC66" },
	scholar = { id = "scholar", asciiId = "scholar", isFlying = false, titleRU = "Падший Архивариус", titleEN = "Fallen Scholar", hp = 38, dmg = 12, speed = 11.0, xp = 6, radius = 2.2, kbMult = 0.95, colorHex = "#88CCFF" },
	gargoyle = { id = "gargoyle", asciiId = "gargoyle", isFlying = true, titleRU = "Каменная Гаргулья", titleEN = "Stone Gargoyle", hp = 72, dmg = 15, speed = 13.5, xp = 10, radius = 2.5, kbMult = 0.70, colorHex = "#BBAAEE" },
	armor = { id = "armor", asciiId = "armor", isFlying = false, titleRU = "Оживший Доспех", titleEN = "Living Armor", hp = 130, dmg = 20, speed = 10.0, xp = 16, radius = 2.8, kbMult = 0.40, colorHex = "#AACCFF" },
	bug = { id = "bug", asciiId = "bug", isFlying = false, titleRU = "Склепный Скарабей", titleEN = "Crypt Scarab", hp = 20, dmg = 10, speed = 15.0, xp = 5, radius = 1.9, kbMult = 1.1, colorHex = "#66FFAA" },
	worm = { id = "worm", asciiId = "worm", isFlying = false, titleRU = "Могильный Червь", titleEN = "Grave Wyrm", hp = 45, dmg = 13, speed = 12.5, xp = 8, radius = 2.3, kbMult = 0.90, colorHex = "#FFAA44" },
	drone = { id = "drone", asciiId = "drone", isFlying = true, titleRU = "Астральный Сигил", titleEN = "Astral Sigil", hp = 82, dmg = 16, speed = 15.5, xp = 12, radius = 2.3, kbMult = 0.80, colorHex = "#44EEFF" },
	golem = { id = "golem", asciiId = "golem", isFlying = false, titleRU = "Костяной Колосс", titleEN = "Ossuary Colossus", hp = 165, dmg = 22, speed = 9.5, xp = 20, radius = 3.0, kbMult = 0.30, colorHex = "#66AAFF" },
	cultist = { id = "cultist", asciiId = "cultist", isFlying = false, titleRU = "Адепт Пепла", titleEN = "Ash Cultist", hp = 24, dmg = 12, speed = 13.0, xp = 6, radius = 2.1, kbMult = 1.0, colorHex = "#DD77FF" },
	reaper = { id = "reaper", asciiId = "reaper", isFlying = true, titleRU = "Жнец Савана", titleEN = "Shroud Reaper", hp = 68, dmg = 18, speed = 14.5, xp = 11, radius = 2.4, kbMult = 0.75, colorHex = "#FF5588" },
	seraph = { id = "seraph", asciiId = "seraph", isFlying = true, titleRU = "Падший Серафим", titleEN = "Fallen Seraph", hp = 115, dmg = 20, speed = 16.0, xp = 16, radius = 2.6, kbMult = 0.65, colorHex = "#FFEE77" },
	vampire_knight = { id = "vampire_knight", asciiId = "vampire_knight", isFlying = false, titleRU = "Рыцарь Крови", titleEN = "Blood Knight", hp = 195, dmg = 25, speed = 13.5, xp = 24, radius = 2.9, kbMult = 0.40, colorHex = "#FF3355" },
	boss_ent = { id = "boss_ent", asciiId = "boss_ent", isFlying = false, titleRU = "ДРЕВНИЙ ДРЕВОСТРАЖ", titleEN = "ANCIENT BRIAR WARDEN", hp = 3200, dmg = 26, speed = 12.5, xp = 180, radius = 4.6, kbMult = 0.12, isBoss = true, goldDrop = 180, crystalDrop = 3, guaranteedChest = true, colorHex = "#55FF77" },
	boss_librarian = { id = "boss_librarian", asciiId = "boss_librarian", isFlying = false, titleRU = "ХРАНИТЕЛЬ СКРИПТОРИЯ", titleEN = "KEEPER OF THE SCRIPTORIUM", hp = 4500, dmg = 30, speed = 13.5, xp = 240, radius = 4.6, kbMult = 0.12, isBoss = true, goldDrop = 250, crystalDrop = 4, guaranteedChest = true, colorHex = "#FFCC33" },
	boss_kernel = { id = "boss_kernel", asciiId = "boss_kernel", isFlying = false, titleRU = "ВЛАДЫКА ОССУАРИЯ", titleEN = "OSSUARY SOVEREIGN", hp = 6200, dmg = 34, speed = 14.0, xp = 320, radius = 4.8, kbMult = 0.10, isBoss = true, goldDrop = 350, crystalDrop = 5, guaranteedChest = true, colorHex = "#56C2E6" },
	boss_overlord = { id = "boss_overlord", asciiId = "boss_overlord", isFlying = true, titleRU = "ВЛАДЫКА ЗАТМЕНИЯ", titleEN = "LORD OF THE ECLIPSE", hp = 8500, dmg = 40, speed = 15.0, xp = 450, radius = 5.2, kbMult = 0.08, isBoss = true, goldDrop = 500, crystalDrop = 8, guaranteedChest = true, colorHex = "#D93848" },
	donate_goblin = { id = "donate_goblin", asciiId = "donate_goblin", isFlying = false, titleRU = "Золотой Гоблин", titleEN = "Golden Goblin", hp = 55, dmg = 5, speed = 15.0, xp = 28, radius = 2.2, kbMult = 1.0, isDonate = true, goldDrop = 45, crystalDrop = 0, colorHex = "#FFD700" },
	donate_mimic = { id = "donate_mimic", asciiId = "donate_mimic", isFlying = false, titleRU = "Алчный Мимик", titleEN = "Greedy Mimic", hp = 850, dmg = 18, speed = 13.0, xp = 120, radius = 3.4, kbMult = 0.25, isDonate = true, goldDrop = 200, crystalDrop = 5, guaranteedChest = true, colorHex = "#FFAA22" },
	donate_chaos_boss = { id = "donate_chaos_boss", asciiId = "donate_chaos_boss", isFlying = true, titleRU = "ВЕСТНИК ЗАТМЕНИЯ", titleEN = "HERALD OF THE ECLIPSE", hp = 2600, dmg = 28, speed = 14.0, xp = 300, radius = 4.8, kbMult = 0.10, isBoss = true, isDonate = true, goldDrop = 600, crystalDrop = 12, guaranteedChest = true, colorHex = "#FF3B5C" },
}

-- Level-Milestone Boss Roster (Lv. 10, 25, 35, 40, 50 + Endless every +15 levels) — unique per District!
GameConfig.MilestoneBossLevels = { 10, 25, 35, 40, 50 }
GameConfig.MilestoneBosses = {
	stage_01 = {
		[10] = { id = "ms_s1_10", baseMob = "boss_ent", titleRU = "ЛОВЧИЙ КАМЫШЕЙ", titleEN = "REEDWATER STALKER", hpMult = 0.28, dmgMult = 0.72, speedMult = 1.04, gold = 85, crystals = 1, isBloodMoon = false, pattern = { "dash", "slam" } },
		[25] = { id = "ms_s1_25", baseMob = "boss_ent", titleRU = "ПАЛАЧ СТАРОЙ ПЛОТИНЫ", titleEN = "EXECUTIONER OF THE DAM", hpMult = 0.54, dmgMult = 0.88, speedMult = 1.00, gold = 140, crystals = 2, isBloodMoon = true, pattern = { "slam", "ring" } },
		[35] = { id = "ms_s1_35", baseMob = "boss_ent", titleRU = "МАТРОНА ЛУННОГО ОМУТА", titleEN = "MATRON OF MOON POOL", hpMult = 0.78, dmgMult = 0.98, speedMult = 1.06, gold = 200, crystals = 3, isBloodMoon = true, pattern = { "volley", "ring", "slam" } },
		[40] = { id = "ms_s1_40", baseMob = "boss_ent", titleRU = "КРОВАВЫЙ РОГОНОСЕЦ ЧАЩИ", titleEN = "BLOOD-ANTLERED RAVAGER", hpMult = 1.06, dmgMult = 1.08, speedMult = 1.12, gold = 260, crystals = 4, isBloodMoon = true, pattern = { "dash", "slam", "ring" } },
		[50] = { id = "ms_s1_50", baseMob = "boss_ent", titleRU = "ДРЕВНИЙ КОРЕНЬ ЧАРНЕЛВЕЙКА", titleEN = "PRIMEVAL ROOT OF CHARNELWAKE", hpMult = 1.48, dmgMult = 1.22, speedMult = 1.10, gold = 380, crystals = 6, isBloodMoon = true, pattern = { "slam", "dash", "volley", "ring" } },
	},
	stage_02 = {
		[10] = { id = "ms_s2_10", baseMob = "boss_librarian", titleRU = "ЦЕНЗОР СГОРЕВШИХ СВИТКОВ", titleEN = "CENSOR OF ASH SCROLLS", hpMult = 0.28, dmgMult = 0.72, speedMult = 1.02, gold = 110, crystals = 1, isBloodMoon = false, pattern = { "volley", "slam" } },
		[25] = { id = "ms_s2_25", baseMob = "boss_librarian", titleRU = "БРОНЗОВЫЙ СЕКРЕТАРЬ ИНКВИЗИЦИИ", titleEN = "BRONZE INQUISITOR-SCRIBE", hpMult = 0.54, dmgMult = 0.88, speedMult = 1.00, gold = 175, crystals = 2, isBloodMoon = true, pattern = { "slam", "ring" } },
		[35] = { id = "ms_s2_35", baseMob = "boss_librarian", titleRU = "АББАТ ЗАПРЕТНОГО НЕФА", titleEN = "ABBOT OF THE FORBIDDEN NAVE", hpMult = 0.80, dmgMult = 1.00, speedMult = 1.06, gold = 240, crystals = 3, isBloodMoon = true, pattern = { "volley", "ring", "slam" } },
		[40] = { id = "ms_s2_40", baseMob = "boss_librarian", titleRU = "БАГРОВЫЙ КОММЕНТАТОР", titleEN = "CRIMSON EXEGETE", hpMult = 1.08, dmgMult = 1.10, speedMult = 1.12, gold = 320, crystals = 4, isBloodMoon = true, pattern = { "dash", "volley", "slam" } },
		[50] = { id = "ms_s2_50", baseMob = "boss_librarian", titleRU = "АРХИЕРЕТИК НЕУГАСИМЫХ СВЕЧЕЙ", titleEN = "ARCH-HERETIC OF ENDLESS TAPERS", hpMult = 1.50, dmgMult = 1.24, speedMult = 1.10, gold = 460, crystals = 7, isBloodMoon = true, pattern = { "volley", "slam", "dash", "ring" } },
	},
	stage_03 = {
		[10] = { id = "ms_s3_10", baseMob = "boss_kernel", titleRU = "ХРАНИТЕЛЬ КОСТЯНЫХ ВРАТ", titleEN = "BONE-GATE CUSTODIAN", hpMult = 0.28, dmgMult = 0.74, speedMult = 1.02, gold = 135, crystals = 2, isBloodMoon = false, pattern = { "slam", "dash" } },
		[25] = { id = "ms_s3_25", baseMob = "boss_kernel", titleRU = "ЖНЕЦ СКЛЕПНЫХ АКВЕДУКОВ", titleEN = "AQUEDUCT SCYTHE-WARDEN", hpMult = 0.56, dmgMult = 0.90, speedMult = 1.08, gold = 210, crystals = 3, isBloodMoon = true, pattern = { "dash", "ring" } },
		[35] = { id = "ms_s3_35", baseMob = "boss_kernel", titleRU = "САРКОФАГОВЫЙ КОЛОСС", titleEN = "SARCOPHAGUS BEHEMOTH", hpMult = 0.82, dmgMult = 1.02, speedMult = 0.96, gold = 290, crystals = 4, isBloodMoon = true, pattern = { "slam", "ring", "dash" } },
		[40] = { id = "ms_s3_40", baseMob = "boss_kernel", titleRU = "ЛИЧ СЕДЬМОЙ КАПЕЛЛЫ", titleEN = "LICH OF THE SEVENTH VAULT", hpMult = 1.10, dmgMult = 1.12, speedMult = 1.08, gold = 380, crystals = 5, isBloodMoon = true, pattern = { "volley", "slam", "ring" } },
		[50] = { id = "ms_s3_50", baseMob = "boss_kernel", titleRU = "ПЕРВОРОДНЫЙ КОРОЛЬ ПРАХА", titleEN = "FIRSTBORN KING OF DUST", hpMult = 1.52, dmgMult = 1.26, speedMult = 1.12, gold = 540, crystals = 8, isBloodMoon = true, pattern = { "dash", "slam", "volley", "ring" } },
	},
	stage_04 = {
		[10] = { id = "ms_s4_10", baseMob = "boss_overlord", titleRU = "РЫЦАРЬ ПОТУХШЕГО АЛТАРЯ", titleEN = "KNIGHT OF THE COLD ALTAR", hpMult = 0.30, dmgMult = 0.76, speedMult = 1.04, gold = 160, crystals = 2, isBloodMoon = false, pattern = { "dash", "slam" } },
		[25] = { id = "ms_s4_25", baseMob = "boss_overlord", titleRU = "СЕРАФИМ РАСКОЛОТЫХ КРЫЛЬЕВ", titleEN = "SHATTERED-WING SERAPH", hpMult = 0.58, dmgMult = 0.92, speedMult = 1.10, gold = 260, crystals = 4, isBloodMoon = true, pattern = { "volley", "dash", "ring" } },
		[35] = { id = "ms_s4_35", baseMob = "boss_overlord", titleRU = "КНЯЗЬ БАГРОВОГО ПРИЧАСТИЯ", titleEN = "PRINCE OF SCARLET COMMUNION", hpMult = 0.84, dmgMult = 1.04, speedMult = 1.08, gold = 360, crystals = 5, isBloodMoon = true, pattern = { "dash", "slam", "ring" } },
		[40] = { id = "ms_s4_40", baseMob = "boss_overlord", titleRU = "ВЕСТНИК ЧЁРНОГО СОЛНЦА", titleEN = "HARBINGER OF THE BLACK SUN", hpMult = 1.12, dmgMult = 1.14, speedMult = 1.12, gold = 480, crystals = 6, isBloodMoon = true, pattern = { "slam", "volley", "dash" } },
		[50] = { id = "ms_s4_50", baseMob = "boss_overlord", titleRU = "АВАТАР КРОВАВОГО ЗАТМЕНИЯ", titleEN = "AVATAR OF THE BLOOD ECLIPSE", hpMult = 1.56, dmgMult = 1.28, speedMult = 1.15, gold = 700, crystals = 10, isBloodMoon = true, pattern = { "dash", "slam", "volley", "ring" } },
	},
}

function GameConfig.getXpForLevel(lv: number): number
	local l = math.max(1, math.floor(lv))
	return math.floor(8 + (l - 1) * 7 + math.pow(l - 1, 1.35) * 2.5)
end

local VigilWorld = {}

VigilWorld.BridgeXs = { -168, -78, -8, 66, 168 }
VigilWorld.BridgeHalfWidth = 7.0
VigilWorld.BridgeLength = 18.0
VigilWorld.BridgeRampPadding = 2.0
VigilWorld.RiverHalfWidth = 7.2
VigilWorld.MoonPool = { x = 11.0, z = 16.0, rx = 9.0, rz = 4.8 }

function VigilWorld.riverZ(lx: number): number
	return 28 + 5.2 * math.sin(lx / 42)
end

function VigilWorld.riverSlope(lx: number): number
	return (5.2 / 42) * math.cos(lx / 42)
end

function VigilWorld.isOnBridge(lx: number): boolean
	for _, bx in ipairs(VigilWorld.BridgeXs) do
		if math.abs(lx - bx) <= (VigilWorld.BridgeHalfWidth - 0.8) then
			return true
		end
	end
	return false
end

VigilWorld.FenceZ = 10
-- Fence spans cleanly clear both bridge_west_mill (x = -78) and Moon Pool (x = 11 ± 9)!
VigilWorld.FenceSpans = { { x1 = -62, x2 = -26 }, { x1 = 23, x2 = 52 } }

function VigilWorld.isBlockedByFence(lx: number, lz: number, yHeight: number): boolean
	if yHeight > 1.0 then return false end
	if math.abs(lz - VigilWorld.FenceZ) > 2.4 then return false end
	for _, sp in ipairs(VigilWorld.FenceSpans) do
		if lx >= sp.x1 and lx <= sp.x2 then return true end
	end
	return false
end

function VigilWorld.isBlockedByRiver(lx: number, lz: number, _yHeight: number, _isDashing: boolean): boolean
	if VigilWorld.isOnBridge(lx) then
		local rz = VigilWorld.riverZ(lx)
		if math.abs(lz - rz) <= (VigilWorld.BridgeLength * 0.5 + VigilWorld.BridgeRampPadding) then
			return false
		end
	end
	local rz = VigilWorld.riverZ(lx)
	if math.abs(lz - rz) <= VigilWorld.RiverHalfWidth then
		return true
	end
	local pool = VigilWorld.MoonPool
	if pool then
		local dx = (lx - pool.x) / pool.rx
		local dz = (lz - pool.z) / pool.rz
		if dx * dx + dz * dz <= 1.0 then
			return true
		end
	end
	return false
end

VigilWorld.Obstacles = {
	{ x = -18, z = -37, r = 13 }, { x = -38, z = -37, r = 10 }, { x = 2, z = -37, r = 10 },
	{ x = -112, z = 10, r = 9 }, { x = -44, z = 102, r = 8 }, { x = 96, z = 82, r = 7 },
}

-- Stage 4 Overhaul: Scenic Gothic Waterfall Sites (Northern / Upper water rims so full vertical cascade faces camera!)
-- Each entry defines both visual anchor (x, z = plunge lip) and impassable cliff rock collider (colX, colZ, colRx, colRz)
VigilWorld.Waterfalls = {
	stage_01 = {
		{
			id = "wf_moon_falls",
			style = "CliffCascade",
			nameRU = "Водопад Лунной Чаши",
			nameEN = "Moon Pool Cascade",
			x = 12.0,
			z = 9.5,
			plungeZ = 13.0,
			width = 13.5,
			height = 15.5,
			colX = 12.0,
			colZ = 6.8,
			colRx = 7.4,
			colRz = 3.4,
		},
		{
			id = "wf_west_dam",
			style = "GothicDam",
			nameRU = "Плотина Старой Мельницы",
			nameEN = "Old Mill Ruined Dam",
			x = -132.0,
			z = 19.2,
			plungeZ = 22.8,
			width = 14.5,
			height = 16.5,
			colX = -132.0,
			colZ = 16.4,
			colRx = 7.8,
			colRz = 3.6,
		},
		{
			id = "wf_east_gorge",
			style = "CliffCascade",
			nameRU = "Утёс Восточного Порога",
			nameEN = "Eastern Gorge Falls",
			x = 114.0,
			z = 20.6,
			plungeZ = 24.4,
			width = 15.0,
			height = 17.5,
			colX = 114.0,
			colZ = 17.6,
			colRx = 8.0,
			colRz = 3.6,
		},
	},
	stage_03 = {
		{
			id = "wf_oss_west_aqueduct",
			style = "Aqueduct",
			nameRU = "Западный Акведук Оссуария",
			nameEN = "West Ossuary Aqueduct",
			x = -56.0,
			z = -114.0,
			plungeZ = -109.5,
			width = 14.0,
			height = 16.5,
			colX = -56.0,
			colZ = -117.2,
			colRx = 7.8,
			colRz = 3.6,
		},
		{
			id = "wf_oss_east_aqueduct",
			style = "Aqueduct",
			nameRU = "Восточный Акведук Оссуария",
			nameEN = "East Ossuary Aqueduct",
			x = 56.0,
			z = -114.0,
			plungeZ = -109.5,
			width = 14.0,
			height = 16.5,
			colX = 56.0,
			colZ = -117.2,
			colRx = 7.8,
			colRz = 3.6,
		},
	},
}

function VigilWorld.getWaterfalls(stageId: string?): { any }
	local s = stageId or "stage_01"
	if s == "forest" then s = "stage_01" end
	if s == "mainframe" then s = "stage_03" end
	return VigilWorld.Waterfalls[s] or {}
end

-- Stage-specific structural pillar colliders for Stages 2, 3, 4 (zero phantom Stage 1 river/fence walls!)
VigilWorld.Stage2Pillars = {
	{ x = -220, z = -36, r = 5.5 }, { x = -140, z = -36, r = 5.5 }, { x = -60, z = -36, r = 5.5 },
	{ x = 60, z = -36, r = 5.5 }, { x = 140, z = -36, r = 5.5 }, { x = 220, z = -36, r = 5.5 },
	{ x = -220, z = 36, r = 5.5 }, { x = -140, z = 36, r = 5.5 }, { x = -60, z = 36, r = 5.5 },
	{ x = 60, z = 36, r = 5.5 }, { x = 140, z = 36, r = 5.5 }, { x = 220, z = 36, r = 5.5 },
}

VigilWorld.Stage3Pillars = {
	{ x = -112, z = -112, r = 6.0 }, { x = 0, z = -112, r = 6.0 }, { x = 112, z = -112, r = 6.0 },
	{ x = -112, z = 0, r = 6.0 }, { x = 112, z = 0, r = 6.0 },
	{ x = -112, z = 112, r = 6.0 }, { x = 0, z = 112, r = 6.0 }, { x = 112, z = 112, r = 6.0 },
}

VigilWorld.Stage4Pillars = {
	{ x = -72, z = -72, r = 6.5 }, { x = 72, z = -72, r = 6.5 },
	{ x = -72, z = 72, r = 6.5 }, { x = 72, z = 72, r = 6.5 },
	{ x = -156, z = -144, r = 7.0 }, { x = 156, z = -144, r = 7.0 },
	{ x = -156, z = 144, r = 7.0 }, { x = 156, z = 144, r = 7.0 },
}

function VigilWorld.hasRiver(stageId: string?): boolean
	local s = stageId or "stage_01"
	return s == "stage_01" or s == "forest"
end

function VigilWorld.isBlocked(lx: number, lz: number, yHeight: number, isDashing: boolean, stageId: string?): boolean
	local s = stageId or "stage_01"
	if s == "stage_01" or s == "forest" then
		if VigilWorld.isBlockedByFence(lx, lz, yHeight) then return true end
		if VigilWorld.isBlockedByRiver(lx, lz, yHeight, isDashing) then return true end
		for _, ob in ipairs(VigilWorld.Obstacles) do
			local dx = lx - ob.x
			local dz = lz - ob.z
			if dx * dx + dz * dz < ob.r * ob.r then return true end
		end
		return false
	end

	local pillars = if (s == "stage_02" or s == "library") then VigilWorld.Stage2Pillars
		elseif (s == "stage_03" or s == "mainframe") then VigilWorld.Stage3Pillars
		else VigilWorld.Stage4Pillars
	for _, ob in ipairs(pillars) do
		local dx = lx - ob.x
		local dz = lz - ob.z
		if dx * dx + dz * dz < ob.r * ob.r then return true end
	end
	return false
end

VigilWorld.Watchfires = {
	{ id = "fire_grove", kind = "watchfire", index = 1, x = -76, z = -12, nameRU = "Лесной Маяк", nameEN = "Grove Beacon", actionRU = "Зажечь лесной маяк", actionEN = "Kindle grove beacon", noteRU = "В западной роще тлеет древняя жаровня. Удерживайте круг 15 сек, чтобы пробудить Обет Дозора.", noteEN = "An ancient brazier smolders in the western grove. Hold the circle for 15s to awaken a Vigil Vow." },
	{ id = "fire_market", kind = "watchfire", index = 2, x = 68, z = 2, nameRU = "Рыночный Маяк", nameEN = "Market Beacon", actionRU = "Зажечь рыночный маяк", actionEN = "Kindle market beacon", noteRU = "Маяк у опустевших торговых рядов. Пробуждает Обет Дозора и освещает восточную тропу.", noteEN = "Beacon beside the abandoned market stalls. Awakens a Vigil Vow and lights the eastern trail." },
	{ id = "fire_kiln", kind = "watchfire", index = 3, x = 14, z = 62, nameRU = "Маяк у Печей", nameEN = "Kiln Beacon", actionRU = "Зажечь маяк у печей", actionEN = "Kindle kiln beacon", noteRU = "За речным мостом на террасе плавильных печей. Пробуждает Обет Дозора.", noteEN = "Across the stone bridge on Kiln Terrace. Awakens a Vigil Vow." },
}

VigilWorld.SanctuaryBell = {
	id = "bell", kind = "bell", x = -18, z = -21, nameRU = "Колокол Дозора", nameEN = "Watchhouse Bell",
	actionRU = "Ударить в Колокол Дозора", actionEN = "Sound the Watchhouse Bell",
	noteRU = "Бронзовый колокол Ратуши. Когда горят все 3 маяка, его звон исцеляет героя, дарует Реликвию и призывает Стража.",
	noteEN = "Bronze bell of the Watchhouse. Once all 3 beacons burn, tolling heals vitality, grants a Coffer, and summons the Warden.",
}

VigilWorld.SurveyDesk = {
	id = "desk", kind = "desk", x = -48, z = -15, nameRU = "Стол картографа", nameEN = "Cartographer's Desk",
	actionRU = "Изучить карту переправы", actionEN = "Read the river chart",
	noteRU = "Незаконченный атлас дозорных дорог. Отметьте 3 станции вокруг реки, чтобы открыть быстрое перемещение.",
	noteEN = "An unfinished river chart. Record all 3 survey stations to unlock fast travel across the district.",
}

VigilWorld.SurveyStations = {
	{ id = "mill", kind = "survey", x = -112, z = 14, nameRU = "Водяная мельница", nameEN = "Waterwheel Mill", actionRU = "Снять оттиск у мельницы", actionEN = "Record mill watermarks", bonusRU = "-10% перезарядки оружия и +10% скорости бега", bonusEN = "-10% Weapon Cooldown & +10% Move Speed", noteRU = "Старое колесо крутится в западном протоке. Запись в атласе ускоряет атаки и шаг героя.", noteEN = "The timber wheel turns along the west channel. Recording hastens your step and weapon cadence." },
	{ id = "stars", kind = "survey", x = -44, z = 104, nameRU = "Обсерватория колец", nameEN = "Armillary Observatory", actionRU = "Навести латунные кольца", actionEN = "Align the brass rings", bonusRU = "+16% радиуса атак и +10% шанса крита", bonusEN = "+16% Attack Area & +10% Crit Chance", noteRU = "Три латунных кольца ловят путеводную звезду над южным холмом. Расширяет радиус боя и точность.", noteEN = "Interlocking brass rings frame the pilot star on the southern ridge, widening attack reach and precision." },
	{ id = "beacon", kind = "survey", x = 96, z = 84, nameRU = "Башня Маяка", nameEN = "Headland Watchtower", actionRU = "Зажечь линзу башни", actionEN = "Kindle the watchtower lens", bonusRU = "+1 дополнительный снаряд и +80 золота", bonusEN = "+1 Projectile Amount & +80 Gold", noteRU = "Высокая каменная башня за восточным мостом. Её свет прибавляет +1 снаряд ко всему арсеналу.", noteEN = "Tall watchtower beyond the eastern bridge. Its lens grants +1 projectile across your arsenal." },
}

VigilWorld.WaysideHearth = {
	id = "hearth", kind = "rest", x = 86, z = -46, nameRU = "Придорожный очаг", nameEN = "Wayside Hearth",
	actionRU = "Отдохнуть у очага", actionEN = "Rest by the hearth",
	noteRU = "Каменная ниша с тёплым огнём на северной тропе. Восстанавливает здоровье и даёт +25 к макс. ОЗ.",
	noteEN = "Sheltered stone alcove along the north trail. Restores vitality and grants +25 Max HP.",
}

VigilWorld.MarketStalls = {
	{ x = 38, z = -12, color = "crimson" }, { x = 52, z = -10, color = "slate" },
	{ x = 66, z = -8, color = "ochre" }, { x = 80, z = -6, color = "crimson" },
	{ x = 42, z = 12, color = "ochre" }, { x = 56, z = 14, color = "crimson" },
	{ x = 72, z = 16, color = "slate" },
}

VigilWorld.Kilns = { { x = -22, z = 54 }, { x = -6, z = 58 }, { x = -28, z = 70 }, { x = 4, z = 74 } }

VigilWorld.Trees = {
	{ x = -96, z = -54, v = 3 }, { x = -68, z = -58, v = 1 }, { x = 22, z = -52, v = 3 },
	{ x = 44, z = -46, v = 1 }, { x = 64, z = -54, v = 2 }, { x = 104, z = -34, v = 3 },
	{ x = 30, z = -28, v = 1 }, { x = 54, z = -30, v = 3 }, { x = -96, z = -26, v = 3 },
	{ x = -62, z = -28, v = 2 }, { x = -94, z = 2, v = 1 }, { x = -62, z = 4, v = 2 },
	{ x = -128, z = -14, v = 3 }, { x = 24, z = -4, v = 3 }, { x = 22, z = 16, v = 2 },
	{ x = 96, z = 10, v = 1 }, { x = -54, z = 46, v = 3 }, { x = -36, z = 44, v = 1 },
	{ x = 32, z = 48, v = 3 }, { x = 50, z = 46, v = 2 }, { x = 84, z = 50, v = 1 },
	{ x = -88, z = 58, v = 3 }, { x = -76, z = 92, v = 2 }, { x = 18, z = 96, v = 3 },
	{ x = 64, z = 102, v = 1 },
}

VigilWorld.Roads = {
	-- Core inner roads (Watchhouse, River Crossings, Kilns, Observatory, Market, Hearth)
	{ { -18, -18 }, { -18, 10 }, { -8, 28 }, { 6, 56 }, { -18, 82 }, { -44, 104 } },
	{ { -48, -15 }, { -76, -12 }, { -96, 0 }, { -112, 14 } },
	{ { 16, -4 }, { 68, 2 }, { 66, 28 }, { 82, 58 }, { 96, 84 } },
	{ { 24, -18 }, { 56, -34 }, { 86, -46 } },
	-- Outer District 1: NW Cursed Cemetery & West Crossing (-168)
	{ { -76, -12 }, { -116, -54 }, { -156, -112 }, { -182, -168 } },
	{ { -112, 14 }, { -158, 14 }, { -168, 28 }, { -168, 84 }, { -124, 96 } },
	-- Outer District 2: North Barrows & NE Cathedral Ruins (Merchant 1 & Altar 2)
	{ { -18, -46 }, { 16, -98 }, { 68, -142 }, { 142, -164 }, { 188, -138 } },
	{ { 86, -46 }, { 136, -68 }, { 148, -76 }, { 174, -42 }, { 168, 28 } },
	-- Outer District 3: SW Rotting Mire (Altar 1 & Deep Swamp)
	{ { -44, 104 }, { -92, 104 }, { -124, 96 }, { -166, 142 }, { -186, 182 } },
	-- Outer District 4: SE Quarry Bastion (Merchant 2 & East Crossing +168)
	{ { 96, 84 }, { 112, 98 }, { 154, 134 }, { 184, 174 } },
	{ { 168, 28 }, { 164, 72 }, { 112, 98 } },
}

function VigilWorld.getDistrictName(lx: number, lz: number, stageId: string?): (string, string)
	local s = stageId or "stage_01"
	if s == "stage_02" or s == "library" then
		if math.abs(lz) <= 18 then
			if lx < -150 then return "ЗАПАДНЫЙ НЕФ СКРИПТОРИЯ", "WESTERN NAVE" end
			if lx > 150 then return "ВОСТОЧНЫЙ НЕФ СКРИПТОРИЯ", "EASTERN NAVE" end
			return "ВЕЛИКИЙ НЕФ РУКОПИСЕЙ", "GRAND SCRIPTORIUM NAVE"
		end
		if lz < -40 then return "СЕВЕРНЫЕ СВОДЫ АРХИВА", "NORTHERN ARCHIVE CLOISTER" end
		if lz > 40 then return "ЮЖНЫЙ ЗАЛ СВЕЧЕЙ", "SOUTHERN CANDLE GALLERY" end
		return "ЧИТАЛЬНАЯ ГАЛЕРЕЯ", "READING GALLERY"
	elseif s == "stage_03" or s == "mainframe" then
		if lx * lx + lz * lz < 55 * 55 then return "СЕРДЦЕ ОССУАРИЯ", "HEART OF THE OSSUARY" end
		if lz < -90 then return "СЕВЕРНЫЕ КОСТЯНЫЕ СВОДЫ", "NORTHERN BONE VAULTS" end
		if lz > 90 then return "ЮЖНАЯ КРИПТА СИГИЛОВ", "SOUTHERN SIGIL CRYPT" end
		if lx < -90 then return "ЗАПАДНЫЕ КАТАКОМБЫ", "WESTERN CATACOMBS" end
		if lx > 90 then return "ВОСТОЧНЫЙ КОСТЯНИК", "EASTERN CHARNEL HALL" end
		return "ГАЛЕРЕЯ КАТАКОМБ", "CATACOMB GALLERY"
	elseif s == "stage_04" or s == "chapel" then
		if lx * lx + lz * lz < 58 * 58 then return "АЛТАРЬ ЗАТМЕНИЯ", "ALTAR OF THE ECLIPSE" end
		if lz < -95 then return "СЕВЕРНЫЙ ПРИДЕЛ ПЕПЛА", "NORTHERN ASH TRANSEPT" end
		if lz > 95 then return "РАЗЛОМ ОГНЕННОГО ДВОРА", "MOLTEN COURTYARD RIFT" end
		if lx < -95 then return "ЗАПАДНАЯ КОЛОКОЛЬНЯ", "WESTERN BELFRY RUINS" end
		if lx > 95 then return "ВОСТОЧНАЯ КАПЕЛЛА КРОВИ", "EASTERN BLOOD CHAPEL" end
		return "НЕФ КАПЕЛЛЫ ПЕПЛА", "CHAPEL OF ASH NAVE"
	end

	local rz = VigilWorld.riverZ(lx)
	if math.abs(lz - rz) < 11 then return "ПЕРЕПРАВА РИДВОТЕР", "REEDWATER CROSSING" end
	if lx < -105 and lz < -64 then return "ПРОКЛЯТОЕ КЛАДБИЩЕ", "CURSED CEMETERY" end
	if lx > 90 and lz < -72 then return "РУИНЫ СОБОРА", "CATHEDRAL RUINS" end
	if lz < -96 then return "СЕВЕРНЫЙ ПОГОСТ", "NORTHERN BARROWS" end
	if lx < -100 and lz > 72 then return "ГНИЛЫЕ ТОПИ", "ROTTING MIRE" end
	if lx > 98 and lz > 106 then return "БАСТИОН КАМЕНОЛОМНИ", "QUARRY BASTION" end
	if lz > 136 then return "ЮЖНЫЕ КРЯЖИ", "SOUTHERN CRAGS" end
	if lx < -92 and lz < rz + 12 then return "МЕЛЬНИЧНЫЙ ПРОТОК", "MILLWATER REACH" end
	if lz > 84 and lx < 20 then return "ХОЛМ ОБСЕРВАТОРИИ", "OBSERVATORY RIDGE" end
	if lz > 64 and lx >= 48 then return "МЫС МАЯКА", "BEACON HEADLAND" end
	if lz > rz + 8 then return "ТЕРРАСА ПЕЧЕЙ", "KILN TERRACE" end
	if lx > 30 and lz > -24 then return "РЫНОК КРАСИЛЬЩИКОВ", "DYERS MARKET" end
	if lx > 56 and lz <= -24 then return "СЕВЕРНЫЙ ОЧАГ", "NORTHERN HEARTH" end
	if lx < -58 then return "ЗАПАДНАЯ РОЩА", "WESTERN GROVE" end
	return "ДВОР ФОНАРЕЙ", "LANTERN COURT"
end

function VigilWorld.getCompassBearing(px: number, pz: number, tx: number, tz: number, targetNameRU: string, targetNameEN: string, stageId: string?): (string, string, string)
	local wx, wz = tx, tz
	local labelRU, labelEN = targetNameRU, targetNameEN
	if VigilWorld.hasRiver(stageId) then
		local pBank = VigilWorld.riverZ(px)
		local tBank = VigilWorld.riverZ(tx)
		if (pz - pBank) * (tz - tBank) < 0 and math.abs(pz - pBank) > 5 then
			local bestBx = VigilWorld.BridgeXs[1]
			local bestCost = math.huge
			for _, bx in ipairs(VigilWorld.BridgeXs) do
				local bz = VigilWorld.riverZ(bx)
				local c = math.sqrt((px - bx) ^ 2 + (pz - bz) ^ 2) + math.sqrt((tx - bx) ^ 2 + (tz - bz) ^ 2)
				if c < bestCost then bestCost = c; bestBx = bx end
			end
			if math.abs(px - bestBx) > 12 then
				wx = bestBx; wz = VigilWorld.riverZ(bestBx)
				labelRU = targetNameRU .. " (через мост)"
				labelEN = targetNameEN .. " (via bridge)"
			end
		end
	end
	local dx, dz = wx - px, wz - pz
	local dist = math.floor(math.sqrt((tx - px) ^ 2 + (tz - pz) ^ 2) + 0.5)
	local dirsRU = { "В", "ЮВ", "Ю", "ЮЗ", "З", "СЗ", "С", "СВ" }
	local dirsEN = { "E", "SE", "S", "SW", "W", "NW", "N", "NE" }
	local idx = ((math.floor(math.atan2(dz, dx) / (math.pi / 4) + 0.5)) % 8) + 1
	return string.format("%s / %s · %dм", labelRU, dirsRU[idx] or "В", dist),
		string.format("%s / %s · %dm", labelEN, dirsEN[idx] or "E", dist),
		dirsEN[idx] or "E"
end

GameConfig.VigilWorld = VigilWorld

return GameConfig