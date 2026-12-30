--!strict
-- ReliquaryConfig.luau
local ReliquaryConfig = {}

export type ReliquaryId = "AshUrn" | "GildedReliquary" | "EclipseSarcophagus"
export type OddsEntry = { Rarity: "Common" | "Rare" | "Epic" | "Mythic" | "Ascended", Weight: number }
export type PityRule = { CounterField: string, MaxCount: number, MinRarity: "Rare" | "Epic" | "Mythic", LabelRU: string, LabelEN: string }
export type ReliquaryDef = { Id: ReliquaryId, Order: number, IsFree: boolean, IsPaidRandom: boolean, Currency: "Gold" | "Crystals", Price1: number, Price5: number, KeyField: ("AshUrn" | "Eclipse")?, ColorHex: string, IconKey: string, TitleRU: string, TitleEN: string, SubtitleRU: string, SubtitleEN: string, Odds: { OddsEntry }, PityRules: { PityRule } }

ReliquaryConfig.SPINNER_TOTAL_CARDS = 45
ReliquaryConfig.SPINNER_WIN_INDEX = 38
ReliquaryConfig.SPINNER_SEAL_SEC = 0.45
ReliquaryConfig.SPINNER_DURATION_SEC = 4.60
ReliquaryConfig.SPINNER_FAST_DURATION_SEC = 0.30
ReliquaryConfig.Order = { "AshUrn", "GildedReliquary", "EclipseSarcophagus" } :: { ReliquaryId }

ReliquaryConfig.Reliquaries = {
	AshUrn = {
		Id = "AshUrn", Order = 1, IsFree = true, IsPaidRandom = false, Currency = "Gold", Price1 = 1500, Price5 = 6750, KeyField = "AshUrn", ColorHex = "#9AA5B4", IconKey = "chest",
		TitleRU = "Урна Пепла", TitleEN = "Ash Urn", SubtitleRU = "Бесплатный реликварий за Золото (1 500 G) или Ключ Урны.", SubtitleEN = "Free Reliquary opened with Gold (1,500 G) or an Ash Urn Key.",
		Odds = { { Rarity = "Common", Weight = 65.0 }, { Rarity = "Rare", Weight = 26.0 }, { Rarity = "Epic", Weight = 7.5 }, { Rarity = "Mythic", Weight = 1.4 }, { Rarity = "Ascended", Weight = 0.1 } },
		PityRules = { { CounterField = "AshUrnRare", MaxCount = 10, MinRarity = "Rare", LabelRU = "Редкий+", LabelEN = "Rare+" }, { CounterField = "AshUrnEpic", MaxCount = 40, MinRarity = "Epic", LabelRU = "Эпический+", LabelEN = "Epic+" } },
	},
	GildedReliquary = {
		Id = "GildedReliquary", Order = 2, IsFree = false, IsPaidRandom = true, Currency = "Crystals", Price1 = 80, Price5 = 360, KeyField = nil, ColorHex = "#F5B942", IconKey = "crown",
		TitleRU = "Позолоченный Реликварий", TitleEN = "Gilded Reliquary", SubtitleRU = "Без Обычных обликов. Повышенный шанс Эпических и Мифических скинов.", SubtitleEN = "Zero Common skins. High chance for Epic & Mythic Warden cosmetics.",
		Odds = { { Rarity = "Common", Weight = 0.0 }, { Rarity = "Rare", Weight = 52.0 }, { Rarity = "Epic", Weight = 34.0 }, { Rarity = "Mythic", Weight = 12.0 }, { Rarity = "Ascended", Weight = 2.0 } },
		PityRules = { { CounterField = "GildedEpic", MaxCount = 10, MinRarity = "Epic", LabelRU = "Эпический+", LabelEN = "Epic+" }, { CounterField = "GildedMythic", MaxCount = 25, MinRarity = "Mythic", LabelRU = "Мифический+", LabelEN = "Mythic+" } },
	},
	EclipseSarcophagus = {
		Id = "EclipseSarcophagus", Order = 3, IsFree = false, IsPaidRandom = true, Currency = "Crystals", Price1 = 180, Price5 = 810, KeyField = "Eclipse", ColorHex = "#B56BFF", IconKey = "crystal",
		TitleRU = "Саркофаг Затмения", TitleEN = "Eclipse Sarcophagus", SubtitleRU = "Только Эпические, Мифические и Возвышенные облики. Открывается за 180 ❖ или Ключ Затмения.", SubtitleEN = "Strictly Epic, Mythic & Ascended skins. Open with 180 ❖ or an Eclipse Key.",
		Odds = { { Rarity = "Common", Weight = 0.0 }, { Rarity = "Rare", Weight = 0.0 }, { Rarity = "Epic", Weight = 68.0 }, { Rarity = "Mythic", Weight = 26.0 }, { Rarity = "Ascended", Weight = 6.0 } },
		PityRules = { { CounterField = "EclipseMythic", MaxCount = 25, MinRarity = "Mythic", LabelRU = "Мифический+", LabelEN = "Mythic+" } },
	},
} :: { [string]: ReliquaryDef }

function ReliquaryConfig.Get(id: string?): ReliquaryDef? if not id then return nil end; return ReliquaryConfig.Reliquaries[id] end
return ReliquaryConfig