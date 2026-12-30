--!strict
-- UpgradeAndShopConfig.luau
-- Strictly European Dark-Gothic Meta-Upgrades, Altar Offerings & 12 Deeds for "Cinder Vigil"

local UpgradeAndShopConfig = {}

UpgradeAndShopConfig.GLOBAL_INFLATION_PER_RANK = 25

UpgradeAndShopConfig.GoldUpgradeOrder = {
	"might", "armor", "max_hp", "regen", "cooldown", "area", "proj_speed", "duration",
	"amount", "move_speed", "magnet", "luck", "greed", "growth", "rerolls", "revival",
}

UpgradeAndShopConfig.GoldUpgrades = {
	might = { id = "might", colorHex = "#D93848", titleRU = "Закалка Клинка", titleEN = "Tempered Edge", descRU = "+6% ко всему базовому урону за ранг.", descEN = "+6% Base Damage per rank.", baseCost = 120, maxRank = 5, perRank = 0.06 },
	armor = { id = "armor", colorHex = "#9AA5B4", titleRU = "Кованые Латы", titleEN = "Forged Plate", descRU = "+1.5 Брони (снижение входящего урона) за ранг.", descEN = "+1.5 Armor (incoming damage reduction) per rank.", baseCost = 140, maxRank = 3, perRank = 1.5 },
	max_hp = { id = "max_hp", colorHex = "#E05A5A", titleRU = "Кровь Стража", titleEN = "Warden's Blood", descRU = "+12% максимального здоровья за ранг.", descEN = "+12% Max Vitality per rank.", baseCost = 110, maxRank = 3, perRank = 0.12 },
	regen = { id = "regen", colorHex = "#4CC9B0", titleRU = "Милость Лампады", titleEN = "Sanctuary Grace", descRU = "+0.35 ОЗ/сек восстановления за ранг.", descEN = "+0.35 HP/s Recovery per rank.", baseCost = 130, maxRank = 5, perRank = 0.35 },
	cooldown = { id = "cooldown", colorHex = "#6B8CFF", titleRU = "Стремительный Ритм", titleEN = "Swift Cadence", descRU = "-4% перезарядки оружия за ранг.", descEN = "-4% Weapon Cooldown per rank.", baseCost = 280, maxRank = 2, perRank = 0.04 },
	area = { id = "area", colorHex = "#B56BFF", titleRU = "Широта Замаха", titleEN = "Sweeping Reach", descRU = "+7% области и радиуса атак за ранг.", descEN = "+7% Attack Area per rank.", baseCost = 160, maxRank = 3, perRank = 0.07 },
	proj_speed = { id = "proj_speed", colorHex = "#F28C38", titleRU = "Полёт Стрелы", titleEN = "Arrow Velocity", descRU = "+10% скорости снарядов за ранг.", descEN = "+10% Projectile Speed per rank.", baseCost = 130, maxRank = 2, perRank = 0.10 },
	duration = { id = "duration", colorHex = "#E5C07B", titleRU = "Стойкость Чар", titleEN = "Enduring Rite", descRU = "+12% длительности эффектов и аур за ранг.", descEN = "+12% Effect Duration per rank.", baseCost = 150, maxRank = 2, perRank = 0.12 },
	amount = { id = "amount", colorHex = "#56C2E6", titleRU = "Печать Эха", titleEN = "Seal of Echoes", descRU = "+1 дополнительный снаряд ко всему оружию.", descEN = "+1 Bonus Projectile to all weapons.", baseCost = 1200, maxRank = 1, perRank = 1 },
	move_speed = { id = "move_speed", colorHex = "#4CC9B0", titleRU = "Лёгкий Шаг", titleEN = "Fleet Stride", descRU = "+6% скорости бега за ранг.", descEN = "+6% Move Speed per rank.", baseCost = 120, maxRank = 3, perRank = 0.06 },
	magnet = { id = "magnet", colorHex = "#4BA3FF", titleRU = "Зов Фонаря", titleEN = "Lantern's Call", descRU = "+25% радиуса притяжения душ и золота за ранг.", descEN = "+25% Soul & Gold pickup reach per rank.", baseCost = 140, maxRank = 3, perRank = 0.25 },
	luck = { id = "luck", colorHex = "#7FB069", titleRU = "Благосклонность Судьбы", titleEN = "Fortune's Favor", descRU = "+10% Удачи (редкие дары и криты) за ранг.", descEN = "+10% Luck (rarer gifts & crits) per rank.", baseCost = 170, maxRank = 3, perRank = 0.10 },
	greed = { id = "greed", colorHex = "#F5B942", titleRU = "Дань Дозору", titleEN = "Vigil Tribute", descRU = "+12% собираемого золота за ранг.", descEN = "+12% Gold Gain per rank.", baseCost = 150, maxRank = 5, perRank = 0.12 },
	growth = { id = "growth", colorHex = "#56C2E6", titleRU = "Мудрость Хроник", titleEN = "Chronicle Wisdom", descRU = "+8% получаемого опыта за ранг.", descEN = "+8% XP Gain per rank.", baseCost = 160, maxRank = 5, perRank = 0.08 },
	rerolls = { id = "rerolls", colorHex = "#B56BFF", titleRU = "Воля Инквизитора", titleEN = "Inquisitor's Will", descRU = "+1 Реролл, +1 Пропуск и +1 Изгнание на забег за ранг.", descEN = "+1 Reroll, +1 Skip & +1 Banish per run per rank.", baseCost = 220, maxRank = 3, perRank = 1 },
	revival = { id = "revival", colorHex = "#FFF1C1", titleRU = "Обет Возврата", titleEN = "Vow of Return", descRU = "+1 бесплатное воскрешение с 100% ОЗ в каждом забеге.", descEN = "+1 Free Revival (100% HP) every run.", baseCost = 1500, maxRank = 1, perRank = 1 },
}

function UpgradeAndShopConfig.countTotalGoldRanks(goldUpgradesTable: { [string]: number }?): number
	if not goldUpgradesTable then return 0 end
	local total = 0
	for id, rank in pairs(goldUpgradesTable) do
		if UpgradeAndShopConfig.GoldUpgrades[id] and type(rank) == "number" and rank > 0 then total += math.floor(rank) end
	end
	return total
end

function UpgradeAndShopConfig.getGoldUpgradeCost(id: string, currentRank: number?, totalRanksBought: number?): number
	local cfg = UpgradeAndShopConfig.GoldUpgrades[id]
	if not cfg then return 0 end
	local rank = math.max(0, math.floor(currentRank or 0))
	if rank >= cfg.maxRank then return 0 end
	local total = math.max(0, math.floor(totalRanksBought or 0))
	return cfg.baseCost * (rank + 1) + UpgradeAndShopConfig.GLOBAL_INFLATION_PER_RANK * total
end

function UpgradeAndShopConfig.calcTotalGoldSpent(goldUpgradesTable: { [string]: number }?): number
	if not goldUpgradesTable then return 0 end
	local baseSum = 0
	local totalRanks = 0
	for id, rawRank in pairs(goldUpgradesTable) do
		local cfg = UpgradeAndShopConfig.GoldUpgrades[id]
		if cfg and type(rawRank) == "number" and rawRank > 0 then
			local r = math.min(cfg.maxRank, math.floor(rawRank))
			for step = 0, r - 1 do baseSum += cfg.baseCost * (step + 1) end
			totalRanks += r
		end
	end
	local inflationSum = UpgradeAndShopConfig.GLOBAL_INFLATION_PER_RANK * math.floor((totalRanks * (totalRanks - 1)) / 2)
	return baseSum + inflationSum
end

UpgradeAndShopConfig.CrystalUpgradeOrder = { "start_level", "double_chest", "terminal_shield", "crit_overclock", "soul_magnet", "bounty_hunter" }

UpgradeAndShopConfig.CrystalUpgrades = {
	start_level = { id = "start_level", colorHex = "#B56BFF", titleRU = "Раннее Благословение", titleEN = "Early Blessing", descRU = "+1 стартовый выбор дара в начале забега за ранг.", descEN = "+1 Starting Gift choice at run start per rank.", maxRank = 3, costs = { 25, 45, 75 }, perRank = 1 },
	double_chest = { id = "double_chest", colorHex = "#F5B942", titleRU = "Двойная Реликвия", titleEN = "Twin Coffer", descRU = "+20% шанс удвоить добычу и золото из Сундуков Стражей.", descEN = "+20% chance for Double Coffer Loot & Gold per rank.", maxRank = 3, costs = { 30, 55, 85 }, perRank = 0.20 },
	terminal_shield = { id = "terminal_shield", colorHex = "#56C2E6", titleRU = "Освящённый Оберег", titleEN = "Sanctified Ward", descRU = "Авто-щит каждые 25с (18с на 2 ранге): блокирует удар и отбрасывает врагов.", descEN = "Auto-regenerating 1-hit ward every 25s (18s at rank 2) + shockwave.", maxRank = 2, costs = { 35, 70 }, perRank = 1 },
	crit_overclock = { id = "crit_overclock", colorHex = "#FF3B5C", titleRU = "Печать Разящего", titleEN = "Executioner's Seal", descRU = "+25% к множителю критического урона (+5% шанса крита) за ранг.", descEN = "+25% Critical Damage Multiplier (+5% Crit Chance) per rank.", maxRank = 4, costs = { 20, 35, 55, 80 }, perRank = 0.25 },
	soul_magnet = { id = "soul_magnet", colorHex = "#4BA3FF", titleRU = "Жатва Душ", titleEN = "Soul Harvest", descRU = "Автоматически притягивает все далёкие души (XP) раз в 45с (30с на 2 ранге).", descEN = "Auto-gathers all distant souls (XP) every 45s (30s at rank 2).", maxRank = 2, costs = { 30, 60 }, perRank = 1 },
	bounty_hunter = { id = "bounty_hunter", colorHex = "#B56BFF", titleRU = "Трофей Стража", titleEN = "Warden's Trophy", descRU = "+1 дополнительный Кристалл Бездны ❖ за победу над Боссом округа за ранг.", descEN = "+1 bonus Abyss Crystal ❖ dropped by District Bosses per rank.", maxRank = 3, costs = { 25, 50, 80 }, perRank = 1 },
}

function UpgradeAndShopConfig.getCrystalUpgradeCost(id: string, currentRank: number?): number
	local cfg = UpgradeAndShopConfig.CrystalUpgrades[id]
	if not cfg then return 0 end
	local r = math.max(0, math.floor(currentRank or 0))
	if r >= cfg.maxRank then return 0 end
	return cfg.costs[r + 1] or 50
end

UpgradeAndShopConfig.ShopItemOrder = {
	"pass_vip", "pass_x2_xp", "pass_magnet", "pass_slot7", "pass_seraph",
	"prod_gold_1000", "prod_gold_5000", "prod_crystals_50", "prod_crystals_200",
	"drop_evo_chest", "drop_nuke_magnet", "drop_revive",
	"mob_goblin_rush", "mob_mimic", "mob_chaos_boss",
}

UpgradeAndShopConfig.ShopItems = {
	pass_vip = { id = "pass_vip", kind = "pass", robloxId = 0, studioPriceRobux = 299, colorHex = "#D93848", titleRU = "Обетный Пропуск Дозора", titleEN = "Vigil Vow Pass", descRU = "Навсегда: x2 Золото, Страж Лорд Дракул и +2 Реролла в каждом забеге.", descEN = "Permanent: x2 Gold, Warden Lord Dracul, and +2 Rerolls every run." },
	pass_x2_xp = { id = "pass_x2_xp", kind = "pass", robloxId = 0, studioPriceRobux = 199, colorHex = "#4BA3FF", titleRU = "Благословение Опыта x2", titleEN = "Permanent x2 XP Blessing", descRU = "Навсегда удваивает весь получаемый в забегах опыт.", descEN = "Permanently doubles all XP gained during runs." },
	pass_magnet = { id = "pass_magnet", kind = "pass", robloxId = 0, studioPriceRobux = 129, colorHex = "#4CC9B0", titleRU = "Фонарь Собирателя +100%", titleEN = "Harvester's Lantern +100%", descRU = "Навсегда удваивает базовый радиус сбора душ и золота.", descEN = "Permanently boosts pickup reach by +100%." },
	pass_slot7 = { id = "pass_slot7", kind = "pass", robloxId = 0, studioPriceRobux = 249, colorHex = "#E5C07B", titleRU = "Седьмой Оружейный Обет", titleEN = "Seventh Weapon Slot", descRU = "Расширяет предел активного оружия с 6 до 7 слотов навсегда.", descEN = "Expands active weapon arsenal from 6 to 7 slots permanently." },
	pass_seraph = { id = "pass_seraph", kind = "pass", robloxId = 0, studioPriceRobux = 349, colorHex = "#B56BFF", titleRU = "Печать Затмения: Серафим", titleEN = "Eclipse Seal: Seraph", descRU = "Открывает Падшего Стража — Серафима Затмения с Перстнем Грозы.", descEN = "Unlocks the Fallen Warden — Eclipse Seraph with Tempest Signet." },
	prod_gold_1000 = { id = "prod_gold_1000", kind = "currency", robloxId = 0, studioPriceRobux = 49, goldAmount = 1500, colorHex = "#F5B942", titleRU = "+1 500 Золота", titleEN = "+1,500 Gold Purse", descRU = "Мгновенное пополнение казны на 1 500 Золота для прокачки и Урн Пепла.", descEN = "Instantly grants +1,500 Gold for upgrades, districts, and Ash Urns." },
	prod_gold_5000 = { id = "prod_gold_5000", kind = "currency", robloxId = 0, studioPriceRobux = 179, goldAmount = 8000, colorHex = "#FFF1C1", titleRU = "+8 000 Золота (Сокровищница)", titleEN = "+8,000 Gold Treasury", descRU = "Казна Дозора: мгновенно даёт +8 000 Золота.", descEN = "Vigil Treasury: instantly grants +8,000 Gold." },
	prod_crystals_50 = { id = "prod_crystals_50", kind = "currency", robloxId = 0, studioPriceRobux = 79, crystalAmount = 60, colorHex = "#B56BFF", titleRU = "+60 Кристаллов Бездны ❖", titleEN = "+60 Abyss Crystals ❖", descRU = "60 Кристаллов Бездны ❖ для Реликвариев, Стражей и даров Алтаря.", descEN = "60 Abyss Crystals ❖ for Reliquaries, Wardens, and Altar offerings." },
	prod_crystals_200 = { id = "prod_crystals_200", kind = "currency", robloxId = 0, studioPriceRobux = 249, crystalAmount = 250, colorHex = "#D93848", titleRU = "+250 Кристаллов Бездны ❖", titleEN = "+250 Abyss Crystals ❖", descRU = "Реликварий Затмения: +250 Кристаллов Бездны ❖ с бонусом +25%.", descEN = "Eclipse Coffer: +250 Abyss Crystals ❖ (+25% bonus value)." },
	drop_evo_chest = { id = "drop_evo_chest", kind = "drop", robloxId = 0, studioPriceRobux = 39, crystalPrice = 25, isRandom = true, odds = { { labelRU = "Обычный (1 дар)", labelEN = "Common (1 gift)", pct = 60 }, { labelRU = "Редкий (3 дара)", labelEN = "Rare (3 gifts)", pct = 30 }, { labelRU = "Великий (5 даров)", labelEN = "Grand (5 gifts)", pct = 10 } }, colorHex = "#F5B942", titleRU = "Ковчег Возвышения", titleEN = "Ascension Coffer", descRU = "Призывает Ковчег Возвышения на арену (60% 1 дар / 30% 3 дара / 10% 5 даров).", descEN = "Drops an Ascension Coffer on your arena (60% 1x / 30% 3x / 10% 5x)." },
	drop_nuke_magnet = { id = "drop_nuke_magnet", kind = "drop", robloxId = 0, studioPriceRobux = 25, crystalPrice = 15, isRandom = false, colorHex = "#56C2E6", titleRU = "Очищающий Набат + Сбор Душ", titleEN = "Purifying Toll + Soul Harvest", descRU = "Испепеляет обычных врагов вокруг и мгновенно стягивает все души и золото.", descEN = "Purges regular hordes on screen and gathers every soul & coin instantly." },
	drop_revive = { id = "drop_revive", kind = "drop", robloxId = 0, studioPriceRobux = 29, crystalPrice = 20, isRandom = false, colorHex = "#4CC9B0", titleRU = "Обет Воскрешения", titleEN = "Revival Offering", descRU = "Воскрешает (или исцеляет на 100% ОЗ + даёт +1 заряд воскрешения) со вспышкой.", descEN = "Revives (or heals 100% HP + grants +1 revive charge) with a shockwave." },
	mob_goblin_rush = { id = "mob_goblin_rush", kind = "mob_donate", robloxId = 0, studioPriceRobux = 25, crystalPrice = 15, isRandom = false, colorHex = "#F5B942", titleRU = "Набег Золотых Гоблинов (×10)", titleEN = "Golden Goblin Pack (×10)", descRU = "Призывает на арену стаю из 10 Золотых Гоблинов с мешками золота и душ.", descEN = "Summons 10 Golden Goblins overflowing with Gold and Souls." },
	mob_mimic = { id = "mob_mimic", kind = "mob_donate", robloxId = 0, studioPriceRobux = 35, crystalPrice = 20, isRandom = false, colorHex = "#F28C38", titleRU = "Призыв Алчного Мимика", titleEN = "Summon Greedy Mimic", descRU = "Призывает сундук-монстра: роняет гарантированный Ковчег Возвышения + 5 ❖.", descEN = "Spawns the Greedy Mimic: drops a guaranteed Ascension Coffer + 5 ❖." },
	mob_chaos_boss = { id = "mob_chaos_boss", kind = "mob_donate", robloxId = 0, studioPriceRobux = 59, crystalPrice = 35, isRandom = false, colorHex = "#FF3B5C", titleRU = "Призыв: Вестник Затмения", titleEN = "Summon: Herald of the Eclipse", descRU = "Вызов древнего Стража Затмения с тройной наградой Золота, Ковчегом и 12 ❖.", descEN = "Summons the Herald of the Eclipse for massive Gold, Coffer & 12 ❖." },
}

UpgradeAndShopConfig.AchievementOrder = {
	"ach_kills_100", "ach_kills_1000", "ach_kills_5000",
	"ach_time_180", "ach_time_360", "ach_time_720",
	"ach_evo_1", "ach_evo_5", "ach_stage_1", "ach_stage_4", "ach_gold_2000", "ach_gold_10000",
}

UpgradeAndShopConfig.Achievements = {
	ach_kills_100 = { id = "ach_kills_100", stat = "totalKills", target = 100, rewardGold = 150, rewardCrystals = 5, rewardUrnKey = 1, titleRU = "Первая Стража", titleEN = "First Vigil", descRU = "Сразить 100 врагов суммарно (+1 Ключ Урны).", descEN = "Slay 100 total enemies (+1 Ash Urn Key)." },
	ach_kills_1000 = { id = "ach_kills_1000", stat = "totalKills", target = 1000, rewardGold = 400, rewardCrystals = 10, rewardUrnKey = 1, titleRU = "Жнец Тьмы", titleEN = "Reaper in the Dark", descRU = "Сразить 1 000 врагов суммарно (+1 Ключ Урны).", descEN = "Slay 1,000 total enemies (+1 Ash Urn Key)." },
	ach_kills_5000 = { id = "ach_kills_5000", stat = "totalKills", target = 5000, rewardGold = 1000, rewardCrystals = 25, rewardUrnKey = 2, titleRU = "Бич Оссуария", titleEN = "Scourge of the Ossuary", descRU = "Сразить 5 000 врагов суммарно (+2 Ключа Урны).", descEN = "Slay 5,000 total enemies (+2 Ash Urn Keys)." },
	ach_time_180 = { id = "ach_time_180", stat = "bestTime", target = 180, rewardGold = 200, rewardCrystals = 5, titleRU = "Ночной Караул (3:00)", titleEN = "Night Watch (3:00)", descRU = "Продержаться 3 минуты (180 сек) в одном забеге.", descEN = "Survive 3 minutes (180s) in a single run." },
	ach_time_360 = { id = "ach_time_360", stat = "bestTime", target = 360, rewardGold = 450, rewardCrystals = 12, titleRU = "Полуночный Обет (6:00)", titleEN = "Midnight Vow (6:00)", descRU = "Продержаться 6 минут (360 сек) в одном забеге.", descEN = "Survive 6 minutes (360s) in a single run." },
	ach_time_720 = { id = "ach_time_720", stat = "bestTime", target = 720, rewardGold = 900, rewardCrystals = 25, rewardUrnKey = 1, titleRU = "Хранитель Рассвета (12:00)", titleEN = "Keeper of the Dawn (12:00)", descRU = "Выстоять полные 12 минут до прихода Стража округа.", descEN = "Survive a full 12-minute vigil!" },
	ach_evo_1 = { id = "ach_evo_1", stat = "evolutionsUnlocked", target = 1, rewardGold = 300, rewardCrystals = 10, rewardUrnKey = 1, titleRU = "Первое Возвышение", titleEN = "First Ascension", descRU = "Пробудить Возвышение оружия в Ковчеге Стража.", descEN = "Awaken any weapon Ascension from a Coffer." },
	ach_evo_5 = { id = "ach_evo_5", stat = "evolutionsUnlocked", target = 5, rewardGold = 800, rewardCrystals = 25, rewardUrnKey = 2, titleRU = "Мастер Возвышений", titleEN = "Master of Ascensions", descRU = "Совершить 5 Возвышений оружия за всё время.", descEN = "Perform 5 weapon Ascensions across runs." },
	ach_stage_1 = { id = "ach_stage_1", stat = "stagesCleared", target = 1, rewardGold = 350, rewardCrystals = 10, rewardUrnKey = 1, titleRU = "Падение Стража", titleEN = "Fall of a Warden", descRU = "Победить финального Босса любого округа.", descEN = "Defeat the District Boss and clear 1 district." },
	ach_stage_4 = { id = "ach_stage_4", stat = "stagesCleared", target = 4, rewardGold = 1500, rewardCrystals = 50, rewardUrnKey = 3, titleRU = "Повелитель Четырёх Округов", titleEN = "Sovereign of Four Districts", descRU = "Очистить все 4 округа Дозора.", descEN = "Clear all 4 districts of the Vigil." },
	ach_gold_2000 = { id = "ach_gold_2000", stat = "totalGoldEarned", target = 2000, rewardGold = 300, rewardCrystals = 10, titleRU = "Казначей Дозора", titleEN = "Vigil Treasurer", descRU = "Собрать 2 000 Золота суммарно.", descEN = "Earn 2,000 total Gold across runs." },
	ach_gold_10000 = { id = "ach_gold_10000", stat = "totalGoldEarned", target = 10000, rewardGold = 1200, rewardCrystals = 35, rewardUrnKey = 2, titleRU = "Хранитель Золотой Урны", titleEN = "Keeper of the Gilded Urn", descRU = "Собрать 10 000 Золота суммарно.", descEN = "Earn 10,000 total Gold across runs." },
}

function UpgradeAndShopConfig.getAchievementProgress(achId: string, profile: any): { current: number, target: number, isComplete: boolean, isClaimed: boolean }
	local ach = UpgradeAndShopConfig.Achievements[achId]
	if not ach or not profile then return { current = 0, target = 1, isComplete = false, isClaimed = false } end
	local current = 0
	if ach.stat == "totalKills" then current = tonumber(profile.totalKills or (profile.Stats and profile.Stats.TotalKills)) or 0
	elseif ach.stat == "bestTime" then current = math.floor(tonumber(profile.bestTime or (profile.Stats and profile.Stats.BestTimeSec)) or 0)
	elseif ach.stat == "evolutionsUnlocked" then current = tonumber(profile.evolutionsDone or (profile.Stats and profile.Stats.EvolutionsDone)) or 0
	elseif ach.stat == "stagesCleared" then
		local sc = profile.stagesCleared or profile.StagesCleared
		if type(sc) == "table" then
			local cnt = 0
			for _, cleared in pairs(sc) do if cleared then cnt += 1 end end
			current = cnt
		else current = tonumber(sc) or 0 end
	elseif ach.stat == "totalGoldEarned" then current = math.floor(tonumber(profile.totalGoldEarned or (profile.Stats and profile.Stats.TotalGoldEarned)) or 0) end
	local cl = profile.claimedAchievements or profile.ClaimedAchievements
	local claimed = (type(cl) == "table" and cl[achId] == true) or false
	return { current = current, target = ach.target, isComplete = current >= ach.target, isClaimed = claimed }
end

return UpgradeAndShopConfig