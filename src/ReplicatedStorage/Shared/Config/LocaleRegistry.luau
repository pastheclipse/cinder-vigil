--!strict
-- LocaleRegistry.luau
-- Centralized [ RU / EN ] localization for "Cinder Vigil" (European Dark Gothic — 0% IT jargon, 0% clones)

local LocaleRegistry = {}

export type LangCode = "RU" | "EN"

local currentLang: LangCode = "RU"
local listeners: { [string]: (LangCode) -> () } = {}

local STRINGS: { [string]: { RU: string, EN: string } } = {
	GAME_TITLE = { RU = "Cinder Vigil", EN = "Cinder Vigil" },
	GAME_SUBTITLE = { RU = "ЗАЛ ДОЗОРА  //  НОЧНАЯ СТРАЖА", EN = "VIGIL HALL  //  NIGHT WATCH" },
	TAB_LAUNCH = { RU = "Ночной дозор", EN = "Night Watch" },
	TAB_UPGRADES = { RU = "Прокачка (G)", EN = "Sanctum (G)" },
	TAB_RELIQUARY = { RU = "Алтарь Реликвариев", EN = "Reliquary Altar" },
	TAB_SHOP = { RU = "Алтарь и дары", EN = "Altar & Offerings" },
	TAB_ATLAS = { RU = "Атлас и устав", EN = "Atlas & Charter" },
	TAB_SETTINGS = { RU = "Настройки", EN = "Settings" },

	HERO_CASSIAN_NAME = { RU = "Кассиан", EN = "Cassian" },
	HERO_CASSIAN_ROLE = { RU = "Охотник Пепла", EN = "Ash Hunter" },
	HERO_CASSIAN_DESC = { RU = "Плеть Пепла. Универсал: +10% мощи каждые 5 ур., сбалансированный рывок и взмах.", EN = "Cinder Lash. All-rounder: +10% Might every 5 lv, balanced dash & slash." },
	HERO_CELESTE_NAME = { RU = "Селеста", EN = "Celeste" },
	HERO_CELESTE_ROLE = { RU = "Архивариус", EN = "Archivist" },
	HERO_CELESTE_DESC = { RU = "Стрела Вестника. Хрупкий маг: +30% опыта, -5% КД, долгий рывок и взмах.", EN = "Herald's Bolt. Fragile caster: +30% XP, -5% CD, longer dash & strike CD." },
	HERO_AURELIA_NAME = { RU = "Аурелия", EN = "Aurelia" },
	HERO_AURELIA_ROLE = { RU = "Хранительница Рун", EN = "Rune Keeper" },
	HERO_AURELIA_DESC = { RU = "Требник Склепа. Заклинательница: +25% скор. и длит. снарядов.", EN = "Crypt Breviary. Mystic caster: +25% Projectile Speed & Duration." },
	HERO_CORVIN_NAME = { RU = "Корвин", EN = "Corvin" },
	HERO_CORVIN_ROLE = { RU = "Мастер Стилетов", EN = "Stiletto Master" },
	HERO_CORVIN_DESC = { RU = "Стилеты Сумерек. Ассасин: +1 снаряд, +10% крита, быстрейший рывок и удар.", EN = "Dusk Stilettos. Assassin: +1 Projectile, +10% Crit, fastest dash & strike." },
	HERO_DRACUL_NAME = { RU = "Лорд Дракул", EN = "Lord Dracul" },
	HERO_DRACUL_ROLE = { RU = "Владыка Крови", EN = "Blood Lord" },
	HERO_DRACUL_DESC = { RU = "Круг Отпевания. 3% вампиризм, +15% мощи и быстрый меч.", EN = "Vigil Sanctum. 3% lifesteal, +15% Might & swift greatsaber." },
	HERO_SERAPH_NAME = { RU = "Серафим Затмения", EN = "Eclipse Seraph" },
	HERO_SERAPH_ROLE = { RU = "Падший Страж", EN = "Fallen Warden" },
	HERO_SERAPH_DESC = { RU = "Перстень Грозы. -12% перезарядки, +1 снаряд, +30% удачи.", EN = "Tempest Signet. -12% Cooldown, +1 Projectile, +30% Luck." },
	HERO_VEYLA_NAME = { RU = "Вейла", EN = "Veyla" },
	HERO_VEYLA_ROLE = { RU = "Ледяная Вдова", EN = "Frost Cantor" },
	HERO_VEYLA_DESC = { RU = "Венец Инея. Криомант: +18% области, -10% КД, широкий взмах скипетра.", EN = "Frost Crown. Cryomancer: +18% Area, -10% Cooldown, wide scepter sweep." },
	HERO_MORDECAI_NAME = { RU = "Мордекай", EN = "Mordecai" },
	HERO_MORDECAI_ROLE = { RU = "Чумной Звонарь", EN = "Plague Bellringer" },
	HERO_MORDECAI_DESC = { RU = "Склянка Мора. Алхимик: +30% длит. эффектов и +12% мощи.", EN = "Vial of Pestilence. Alchemist: +30% Effect Duration & +12% Might." },
	HERO_BRAND_NAME = { RU = "Бранд", EN = "Brand" },
	HERO_BRAND_ROLE = { RU = "Железный Исповедник", EN = "Iron Penitent" },
	HERO_BRAND_DESC = { RU = "Терновый Оплот. Танк: +5 брони, +1 ОЗ/с, сокрушительный удар булавой (1.55×).", EN = "Briar Bulwark. Tank: +5 Armor, +1 HP/s, crushing heavy mace slam (1.55×)." },
	HERO_SOREN_NAME = { RU = "Сорен", EN = "Soren" },
	HERO_SOREN_ROLE = { RU = "Дьякон Пепла", EN = "Cinder Deacon" },
	HERO_SOREN_DESC = { RU = "Кадило Пепла. Боевой пиромант: +15% мощи, +15% области и мощный взмах.", EN = "Cinder Censer. Battle pyromancer: +15% Might, +15% Area & heavy cleave." },

	STAGE_01_NAME = { RU = "[01] Проклятая Чаща", EN = "[01] Cursed Thicket" },
	STAGE_01_DESC = { RU = "Мрачный ночной лес, кишащий нетопырями, скелетами-дозорными и оборотнями.", EN = "Dark nocturnal woods swarming with bats, watch-skeletons, and werewolves." },
	STAGE_02_NAME = { RU = "[02] Забытый Скрипторий", EN = "[02] Forgotten Scriptorium" },
	STAGE_02_DESC = { RU = "Древние своды рукописей и свечей. Вдоль нефа сокрыты забытые реликвии.", EN = "Ancient vaulted scriptorium of candles and tomes. Forgotten relics await along the nave." },
	STAGE_03_NAME = { RU = "[03] Катакомбы Оссуария", EN = "[03] Ossuary Catacombs" },
	STAGE_03_DESC = { RU = "Костяные галереи под городом, пронизанные полосами багрового пламени. Высокая добыча.", EN = "Subterranean bone galleries swept by crimson flame wards. Rich gold and soul bounty." },
	STAGE_04_NAME = { RU = "[04] Капелла Пепла", EN = "[04] Chapel of Ash" },
	STAGE_04_DESC = { RU = "Последний рубеж Дозора. Удвоенное золото среди жнецов, серафимов и рыцарей крови.", EN = "Final sanctum of the Vigil. Double Gold amidst reapers, seraphs, and blood knights." },

	SCHOOL_BLOOD = { RU = "Кровь", EN = "Blood" },
	SCHOOL_ASH = { RU = "Пепел", EN = "Ash" },
	SCHOOL_FROST = { RU = "Иней", EN = "Frost" },
	SCHOOL_STORM = { RU = "Гроза", EN = "Storm" },
	SCHOOL_DUSK = { RU = "Сумрак", EN = "Dusk" },
	SCHOOL_DOOM = { RU = "Рок", EN = "Doom" },
	SCHOOL_CRYPT = { RU = "Склеп", EN = "Crypt" },
	SCHOOL_IRON = { RU = "Железо", EN = "Iron" },

	SCHOOL_BLOOD_T2 = { RU = "+15% лечения, +15% урона Кровотечения", EN = "+15% Healing, +15% Bleed damage" },
	SCHOOL_BLOOD_T4 = { RU = "Избыток лечения копит Кровавый Щит (до 30% макс. ОЗ)", EN = "Overhealing builds Blood Shield (up to 30% Max HP)" },
	SCHOOL_BLOOD_T6 = { RU = "При заполнении или пробое щита — алая волна (200% щита)", EN = "On full or broken shield: crimson wave (200% max shield)" },
	SCHOOL_ASH_T2 = { RU = "+25% урона Горения", EN = "+25% Burn damage" },
	SCHOOL_ASH_T4 = { RU = "Гибель горящего врага вызывает взрыв пепла (40% поджога)", EN = "Killing burning foes detonates ash blast (40% burn dmg)" },
	SCHOOL_ASH_T6 = { RU = "Взрывы перекидывают Горение с +10% стакающегося урона (до 5)", EN = "Blasts spread Burn with +10% stacking damage (cap 5)" },
	SCHOOL_FROST_T2 = { RU = "+30% скорости накопления Озноба", EN = "+30% Chill buildup rate" },
	SCHOOL_FROST_T4 = { RU = "Замороженные враги получают ×1.5 урона из всех источников", EN = "Frozen enemies take ×1.5 damage from all sources" },
	SCHOOL_FROST_T6 = { RU = "Гибель замороженного выпускает 6 ледяных игл (+2 Озноба)", EN = "Shattering frozen foes fires 6 ice needles (+2 Chill)" },
	SCHOOL_STORM_T2 = { RU = "+12% скорости атаки всего оружия", EN = "+12% Attack Speed for all weapons" },
	SCHOOL_STORM_T4 = { RU = "Все молнии и разряды перескакивают на +2 цели", EN = "All lightning strikes chain to +2 extra targets" },
	SCHOOL_STORM_T6 = { RU = "Каждое 5-е попадание вызывает молнию с неба", EN = "Every 5th direct hit calls down a free sky bolt" },
	SCHOOL_DUSK_T2 = { RU = "+10% шанса крита, +1 пробитие", EN = "+10% Crit Chance, +1 Pierce" },
	SCHOOL_DUSK_T4 = { RU = "Криты выпускают теневой стилет в ближайшую цель", EN = "Crits launch a shadow stiletto at the nearest foe" },
	SCHOOL_DUSK_T6 = { RU = "После рывка: 100% шанс крита на 2.0 сек", EN = "After Dash: 100% Crit Chance for 2.0s" },
	SCHOOL_DOOM_T2 = { RU = "Враги под Роком или Мором получают +15% урона", EN = "Foes afflicted by Doom or Plague take +15% damage" },
	SCHOOL_DOOM_T4 = { RU = "Казнь обычных врагов ниже 15% ОЗ (боссы: ×1.25 урона)", EN = "Execute regular foes below 15% HP (Bosses: ×1.25 dmg)" },
	SCHOOL_DOOM_T6 = { RU = "Казнь ниже 25% ОЗ со взрывом чумной волны", EN = "Execute below 25% HP with a plague detonation" },
	SCHOOL_CRYPT_T2 = { RU = "+25% длительности и ОЗ призывов и столпов", EN = "+25% Duration & HP for summons and pillars" },
	SCHOOL_CRYPT_T4 = { RU = "Призывы, орбиталы и столпы наследуют 100% крита героя", EN = "Summons, orbitals & pillars inherit 100% hero Crit" },
	SCHOOL_CRYPT_T6 = { RU = "+1 доп. миньон, столп или орбитал ко всем призывам", EN = "+1 extra minion, pillar or orbital to all summons" },
	SCHOOL_IRON_T2 = { RU = "+3 Брони, +25% отбрасывания", EN = "+3 Armor, +25% Knockback" },
	SCHOOL_IRON_T4 = { RU = "При получении удара — кольцо шипов (300% от Брони)", EN = "On taking damage: thorn burst (300% of Armor)" },
	SCHOOL_IRON_T6 = { RU = "Каждая единица Брони даёт +4% базового урона оружия", EN = "Each point of Armor grants +4% base weapon damage" },

	SCHOOL_ACTIVATES_BADGE = { RU = "◆ АКТИВИРУЕТ: {school} ({tier})", EN = "◆ ACTIVATES: {school} ({tier})" },
	SCHOOL_SEALED_COUNT = { RU = "Запечатано Школ: {count} / {max}", EN = "Sealed Schools: {count} / {max}" },
	SCHOOL_SEAL_BTN = { RU = "Запечатать", EN = "Seal" },
	SCHOOL_UNSEAL_BTN = { RU = "Снять печать", EN = "Unseal" },

	RARITY_COMMON = { RU = "ОБЫЧНЫЙ", EN = "COMMON" },
	RARITY_RARE = { RU = "РЕДКИЙ", EN = "RARE" },
	RARITY_EPIC = { RU = "ЭПИЧЕСКИЙ", EN = "EPIC" },
	RARITY_MYTHIC = { RU = "МИФИЧЕСКИЙ", EN = "MYTHIC" },
	RARITY_CURSED = { RU = "ПРОКЛЯТЫЙ", EN = "CURSED" },
	RARITY_ASCENDED = { RU = "★ ВОЗВЫШЕНИЕ ★", EN = "★ ASCENDED ★" },
	RARITY_FUSION = { RU = "★ СЛИЯНИЕ ★", EN = "★ FUSION ★" },

	LEVEL_UP_HEADER = { RU = "УРОВЕНЬ {val}  ·  ВЫБЕРИТЕ ДАР ДОЗОРА", EN = "LEVEL {val}  ·  CHOOSE A VIGIL GIFT" },
	LEVEL_UP_BANISH_MODE = { RU = "ВЫБЕРИТЕ ДАР ДЛЯ ИЗГНАНИЯ", EN = "SELECT A GIFT TO BANISH" },
	CARD_CAT_WEAPON = { RU = "ОРУЖИЕ", EN = "WEAPON" },
	CARD_CAT_RELIC = { RU = "РЕЛИКВИЯ", EN = "RELIC" },
	CARD_CAT_VOW = { RU = "ОБЕТ ДОЗОРА", EN = "VIGIL VOW" },
	CARD_NEW = { RU = "НОВОЕ", EN = "NEW" },
	CARD_LV_STEP = { RU = "LV. {cur} → {next}", EN = "LV. {cur} → {next}" },
	CARD_RISK_PREFIX = { RU = "▲ Риск: ", EN = "▲ Risk: " },
	CARD_GIFT_PREFIX = { RU = "◆ Дар: ", EN = "◆ Gift: " },
	CARD_EVO_PAIR = { RU = "Пара Возвышения: {name}", EN = "Ascension Pair: {name}" },
	BTN_REROLL = { RU = "РЕРОЛЛ ({count})", EN = "REROLL ({count})" },
	BTN_SKIP = { RU = "ПРОПУСК +XP ({count})", EN = "SKIP +XP ({count})" },
	BTN_BANISH = { RU = "ИЗГНАНИЕ ({count})", EN = "BANISH ({count})" },

	PAUSE_TITLE = { RU = "Дозор на паузе", EN = "Vigil Paused" },
	PAUSE_RESUME = { RU = "Продолжить дозор", EN = "Resume Vigil" },
	PAUSE_ATLAS = { RU = "Открыть Атлас [G]", EN = "Open Atlas [G]" },
	PAUSE_SETTINGS = { RU = "Настройки графики и звука", EN = "Graphics & Audio Settings" },
	PAUSE_QUIT = { RU = "Вернуться в Зал Дозора", EN = "Return to Vigil Hall" },
	RUN_VICTORY = { RU = "ПОБЕДА  ·  ДОЗОР ИСПОЛНЕН", EN = "VICTORY  ·  VIGIL FULFILLED" },
	RUN_DEFEAT = { RU = "СТРАЖ ПАЛ ВО ТЬМЕ", EN = "THE WARDEN HAS FALLEN" },
	BANNER_REVIVE = { RU = "✚ ОБЕТ ВОСКРЕШЕНИЯ ИСПОЛНЕН (100% ОЗ) ✚", EN = "✚ REVIVAL VOW FULFILLED (100% HP) ✚" },
	BANNER_WAVE = { RU = "ВОЛНА {wave}", EN = "WAVE {wave}" },
	BANNER_BOSS = { RU = "◆ ПРИБЛИЖАЕТСЯ СТРАЖ: {name} ◆", EN = "◆ WARDEN APPROACHES: {name} ◆" },

	POI_BEACON_CHARGING = { RU = "Зарядка Маяка Дозора: {val}%", EN = "Kindling Vigil Beacon: {val}%" },
	POI_BEACON_LIT = { RU = "Маяк зажжён ({count}/{max}) — выберите Обет Дозора", EN = "Beacon Lit ({count}/{max}) — Choose a Vigil Vow" },
	POI_MERCHANT_PROMPT = { RU = "[E] Странствующий Торговец", EN = "[E] Wandering Merchant" },
	POI_MERCHANT_TITLE = { RU = "ЛАВКА СТРАНСТВУЮЩЕГО ТОРГОВЦА", EN = "WANDERING MERCHANT'S WARES" },
	POI_ALTAR_PROMPT = { RU = "[E] Проклятый Алтарь", EN = "[E] Cursed Altar" },
	POI_ALTAR_TITLE = { RU = "ПРОКЛЯТЫЙ АЛТАРЬ КРОВИ", EN = "CURSED ALTAR OF BLOOD" },
	POI_ALTAR_LEAVE = { RU = "Уйти нетронутым", EN = "Walk Away" },
	POI_CHEST_TITLE = { RU = "РЕЛИКВИЯ СТРАЖА", EN = "WARDEN'S COFFER" },
	POI_CHEST_CLAIM = { RU = "Забрать", EN = "Claim" },

	RELIQ_TITLE = { RU = "АЛТАРЬ РЕЛИКВАРИЕВ", EN = "RELIQUARY ALTAR" },
	RELIQ_SUBTITLE = { RU = "Только косметические облики Стражей  ·  0% влияния на силу в бою", EN = "Strictly cosmetic Warden skins  ·  0% combat stats" },
	RELIQ_ODDS_BTN = { RU = "? Шансы и гарант", EN = "? Odds & Pity" },
	RELIQ_PITY_TEXT = { RU = "До гаранта {rarity}: {count} / {max}", EN = "Guaranteed {rarity}: {count} / {max}" },
	RELIQ_FAST_OPEN = { RU = "Быстрое открытие", EN = "Fast Open" },
	RELIQ_OPEN_1 = { RU = "Открыть ×1", EN = "Open ×1" },
	RELIQ_OPEN_5 = { RU = "Открыть ×5 (-10%)", EN = "Open ×5 (-10%)" },
	RELIQ_DUPLICATE_DUST = { RU = "Дубликат распылён → +{val} Пыли Реликвий", EN = "Duplicate dusted → +{val} Relic Dust" },
	RELIQ_POLICY_NOTICE = { RU = "Случайные платные Реликварии ограничены политикой региона. Доступны бесплатные Урны Пепла и прямой крафт обликов в Мастерской.", EN = "Paid random Reliquaries are restricted in your region. Free Ash Urns and direct skin crafting in the Workshop remain available." },
	WARDROBE_BTN = { RU = "Облики ({count}/{max})", EN = "Skins ({count}/{max})" },
	WARDROBE_EQUIP = { RU = "Экипировать", EN = "Equip" },
	WARDROBE_EQUIPPED = { RU = "Надето", EN = "Equipped" },
	WARDROBE_CRAFT = { RU = "Скрафтить ({val} Пыли)", EN = "Craft ({val} Dust)" },
	WORKSHOP_TAB = { RU = "Мастерская Обликов", EN = "Skin Workshop" },

	HUD_HP = { RU = "Здоровье", EN = "Vitality" },
	HUD_LEVEL = { RU = "Уровень {val}", EN = "Level {val}" },
	HUD_BEACONS = { RU = "Маяки {count}/{max}", EN = "Beacons {count}/{max}" },
	HUD_DASH = { RU = "Рывок", EN = "Dash" },
	HUD_HINT_OBJECTIVE = { RU = "Зажгите 3 Маяка Дозора. Следуйте по каменным тропам к торговцу и алтарям.", EN = "Kindle 3 Vigil Beacons. Follow stone paths to find the merchant and altars." },
	SETTINGS_LANGUAGE = { RU = "Язык Дозора (RU / EN)", EN = "Vigil Language (RU / EN)" },
	SETTINGS_PALETTE_CINDER = { RU = "Пепел", EN = "Cinder" },
	SETTINGS_PALETTE_MOSS = { RU = "Мох", EN = "Moss" },
	SETTINGS_PALETTE_AMBER = { RU = "Янтарь", EN = "Amber" },
	SETTINGS_PALETTE_CRIMSON = { RU = "Багрянец", EN = "Crimson" },

	STATUS_BLEED = { RU = "Кровотечение", EN = "Bleed" },
	STATUS_BURN = { RU = "Горение", EN = "Burn" },
	STATUS_CHILL = { RU = "Озноб", EN = "Chill" },
	STATUS_FREEZE = { RU = "Заморозка", EN = "Freeze" },
	STATUS_SHOCK = { RU = "Оглушение", EN = "Shock" },
	STATUS_DOOM = { RU = "Метка Рока", EN = "Doom" },
	STATUS_PLAGUE = { RU = "Мор", EN = "Plague" },
	STATUS_BRITTLE = { RU = "Хрупкость", EN = "Brittle" },
	COMBAT_EXECUTE = { RU = "КАЗНЬ!", EN = "EXECUTE!" },
	COMBAT_THERMAL_SHATTER = { RU = "ТЕРМИЧЕСКИЙ РАСКОЛ!", EN = "THERMAL SHATTER!" },
}

function LocaleRegistry.GetLanguage(): LangCode return currentLang end
function LocaleRegistry.SetLanguage(lang: LangCode)
	if lang ~= "RU" and lang ~= "EN" then return end
	if currentLang == lang then return end
	currentLang = lang
	for _, cb in pairs(listeners) do task.spawn(cb, currentLang) end
end
function LocaleRegistry.ToggleLanguage(): LangCode
	local nextLang: LangCode = if currentLang == "RU" then "EN" else "RU"
	LocaleRegistry.SetLanguage(nextLang)
	return nextLang
end
function LocaleRegistry.OnLanguageChanged(id: string, cb: (LangCode) -> ()): () -> ()
	listeners[id] = cb
	return function() listeners[id] = nil end
end
function LocaleRegistry.Register(key: string, ru: string, en: string) STRINGS[key] = { RU = ru, EN = en } end
function LocaleRegistry.RegisterBatch(entries: { [string]: { RU: string, EN: string } })
	for k, v in pairs(entries) do STRINGS[k] = v end
end
function LocaleRegistry.Pick(ru: string?, en: string?, lang: LangCode?): string
	local l = lang or currentLang
	if l == "EN" then return en or ru or "" end
	return ru or en or ""
end
function LocaleRegistry.Get(key: string, lang: LangCode?): string
	local entry = STRINGS[key]
	if not entry then return key end
	local l = lang or currentLang
	return entry[l] or entry.RU or entry.EN or key
end
function LocaleRegistry.Format(key: string, params: { [string]: any }?, lang: LangCode?): string
	local text = LocaleRegistry.Get(key, lang)
	if not params then return text end
	local out = string.gsub(text, "{([%w_]+)}", function(token)
		local v = params[token]
		if v ~= nil then return tostring(v) end
		return "{" .. token .. "}"
	end)
	return out
end
function LocaleRegistry.GetAllKeys(): { string }
	local out = {}
	for k in pairs(STRINGS) do table.insert(out, k) end
	table.sort(out)
	return out
end

return LocaleRegistry