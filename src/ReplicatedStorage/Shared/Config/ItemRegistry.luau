--!strict
-- ItemRegistry.luau
-- Unified Dark-Gothic ItemDef Registry for "Cinder Vigil" (24 Weapons + 24 Ascensions + 24 Relics + 4 Fusions + 18 Vows = 94 Entities)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local LocaleRegistry = require(Config:WaitForChild("LocaleRegistry"))

local ItemRegistry = {}

export type RarityTier = "Common" | "Rare" | "Epic" | "Mythic" | "Cursed" | "Ascended" | "Fusion"
export type ItemCategory = "Weapon" | "Relic" | "Ascended" | "Fusion" | "Vow"

export type ItemDef = {
	Id: string, Category: ItemCategory, Rarity: RarityTier, Schools: { string },
	UnlockWave: number, MaxLevel: number, BaseWeight: number,
	EvolutionPairId: string?, AscendedId: string?, BaseWeaponId: string?,
	IconKey: string, NameKey: string, DescKey: string, RiskKey: string?,
	TitleRU: string, TitleEN: string, DescRU: string, DescEN: string,
	RiskRU: string?, RiskEN: string?, ColorHex: string, Bonuses: { [string]: number }?,
}

export type RarityMeta = {
	Id: RarityTier, ColorHex: string, Color3: Color3, AccentHex: string, LabelRU: string, LabelEN: string, Order: number,
}

ItemRegistry.RarityMeta = {
	Common = { Id = "Common", ColorHex = "#9AA5B4", Color3 = Color3.fromRGB(154, 165, 180), AccentHex = "#C2CCD8", LabelRU = "ОБЫЧНЫЙ", LabelEN = "COMMON", Order = 1 },
	Rare = { Id = "Rare", ColorHex = "#4BA3FF", Color3 = Color3.fromRGB(75, 163, 255), AccentHex = "#9ED0FF", LabelRU = "РЕДКИЙ", LabelEN = "RARE", Order = 2 },
	Epic = { Id = "Epic", ColorHex = "#B56BFF", Color3 = Color3.fromRGB(181, 107, 255), AccentHex = "#DFBFFF", LabelRU = "ЭПИЧЕСКИЙ", LabelEN = "EPIC", Order = 3 },
	Mythic = { Id = "Mythic", ColorHex = "#F5B942", Color3 = Color3.fromRGB(245, 185, 66), AccentHex = "#FFE49E", LabelRU = "МИФИЧЕСКИЙ", LabelEN = "MYTHIC", Order = 4 },
	Cursed = { Id = "Cursed", ColorHex = "#FF3B5C", Color3 = Color3.fromRGB(255, 59, 92), AccentHex = "#FF8FA2", LabelRU = "ПРОКЛЯТЫЙ", LabelEN = "CURSED", Order = 5 },
	Ascended = { Id = "Ascended", ColorHex = "#E5C07B", Color3 = Color3.fromRGB(229, 192, 123), AccentHex = "#FFF1C1", LabelRU = "★ ВОЗВЫШЕНИЕ ★", LabelEN = "★ ASCENDED ★", Order = 6 },
	Fusion = { Id = "Fusion", ColorHex = "#FFF1C1", Color3 = Color3.fromRGB(255, 241, 193), AccentHex = "#E5C07B", LabelRU = "★ СЛИЯНИЕ ★", LabelEN = "★ FUSION ★", Order = 7 },
} :: { [RarityTier]: RarityMeta }

local function defaultUnlockWave(rarity: RarityTier): number
	if rarity == "Common" then return 1 elseif rarity == "Rare" then return 3 elseif rarity == "Epic" then return 5
	elseif rarity == "Mythic" then return 8 elseif rarity == "Cursed" then return 7 elseif rarity == "Ascended" then return 5
	elseif rarity == "Fusion" then return 7 end
	return 1
end

local function defaultBaseWeight(rarity: RarityTier): number
	if rarity == "Common" then return 100 elseif rarity == "Rare" then return 85 elseif rarity == "Epic" then return 70
	elseif rarity == "Mythic" then return 55 elseif rarity == "Cursed" then return 60 end
	return 50
end

ItemRegistry.Items = {} :: { [string]: ItemDef }
ItemRegistry.WeaponIds = {} :: { string }
ItemRegistry.AscendedIds = {} :: { string }
ItemRegistry.RelicIds = {} :: { string }
ItemRegistry.FusionIds = {} :: { string }
ItemRegistry.VowIds = {} :: { string }
ItemRegistry.CursedIds = {} :: { string }

local function registerItem(def: ItemDef)
	ItemRegistry.Items[def.Id] = def
	if def.Category == "Weapon" then table.insert(ItemRegistry.WeaponIds, def.Id)
	elseif def.Category == "Ascended" then table.insert(ItemRegistry.AscendedIds, def.Id)
	elseif def.Category == "Relic" then table.insert(ItemRegistry.RelicIds, def.Id)
	elseif def.Category == "Fusion" then table.insert(ItemRegistry.FusionIds, def.Id)
	elseif def.Category == "Vow" then table.insert(ItemRegistry.VowIds, def.Id) end
	if def.Rarity == "Cursed" then table.insert(ItemRegistry.CursedIds, def.Id) end

	-- Auto-register RU/EN localization keys into LocaleRegistry
	LocaleRegistry.Register(def.NameKey, def.TitleRU, def.TitleEN)
	LocaleRegistry.Register(def.DescKey, def.DescRU, def.DescEN)
	if def.RiskKey and def.RiskRU and def.RiskEN then
		LocaleRegistry.Register(def.RiskKey, def.RiskRU, def.RiskEN)
	end
end

for _, wId in ipairs(WeaponConfig.WeaponOrder) do
	local w = WeaponConfig.Weapons[wId]
	if w then
		local rarity = (w.rarity or "Common") :: RarityTier
		registerItem({
			Id = w.id, Category = "Weapon", Rarity = rarity, Schools = w.schools or { "Iron" },
			UnlockWave = w.unlockWave or defaultUnlockWave(rarity),
			MaxLevel = w.maxLevel or 8, BaseWeight = defaultBaseWeight(rarity),
			EvolutionPairId = w.catalystPassiveId, AscendedId = w.evoId,
			IconKey = w.id, NameKey = "item_" .. w.id .. "_name", DescKey = "item_" .. w.id .. "_desc",
			RiskKey = if w.riskRU then "item_" .. w.id .. "_risk" else nil,
			TitleRU = w.titleRU, TitleEN = w.titleEN, DescRU = w.descRU, DescEN = w.descEN,
			RiskRU = w.riskRU, RiskEN = w.riskEN,
			ColorHex = w.colorHex or ItemRegistry.RarityMeta[rarity].ColorHex,
		})
	end
end

for _, aId in ipairs(WeaponConfig.EvolutionOrder) do
	local a = WeaponConfig.Evolutions[aId]
	if a then
		registerItem({
			Id = a.id, Category = "Ascended", Rarity = "Ascended", Schools = a.schools or { "Iron" },
			UnlockWave = 5, MaxLevel = 1, BaseWeight = 100,
			EvolutionPairId = a.catalystPassiveId, BaseWeaponId = a.baseWeaponId,
			IconKey = a.id, NameKey = "item_" .. a.id .. "_name", DescKey = "item_" .. a.id .. "_desc",
			TitleRU = a.titleRU, TitleEN = a.titleEN, DescRU = a.descRU, DescEN = a.descEN,
			ColorHex = a.colorHex or "#E5C07B",
		})
	end
end

for _, rId in ipairs(WeaponConfig.PassiveOrder) do
	local r = WeaponConfig.Passives[rId]
	if r then
		local rarity = (r.rarity or "Common") :: RarityTier
		registerItem({
			Id = r.id, Category = "Relic", Rarity = rarity, Schools = r.schools or { "Iron" },
			UnlockWave = r.unlockWave or defaultUnlockWave(rarity),
			MaxLevel = r.maxLevel or 5, BaseWeight = defaultBaseWeight(rarity),
			EvolutionPairId = r.evoWeaponId,
			IconKey = r.id, NameKey = "item_" .. r.id .. "_name", DescKey = "item_" .. r.id .. "_desc",
			RiskKey = if r.riskRU then "item_" .. r.id .. "_risk" else nil,
			TitleRU = r.titleRU, TitleEN = r.titleEN, DescRU = r.descRU, DescEN = r.descEN,
			RiskRU = r.riskRU, RiskEN = r.riskEN,
			ColorHex = r.colorHex or ItemRegistry.RarityMeta[rarity].ColorHex, Bonuses = r.bonuses,
		})
	end
end

function ItemRegistry.Get(id: string?): ItemDef?
	if not id then return nil end
	local resolved = WeaponConfig.resolveId(id)
	return ItemRegistry.Items[resolved] or ItemRegistry.Items[id]
end

function ItemRegistry.GetRarityMeta(rarity: RarityTier?): RarityMeta
	return ItemRegistry.RarityMeta[rarity or "Common"] or ItemRegistry.RarityMeta.Common
end

function ItemRegistry.GetAllByCategory(cat: ItemCategory): { ItemDef }
	local out: { ItemDef } = {}
	for _, def in pairs(ItemRegistry.Items) do
		if def.Category == cat then table.insert(out, def) end
	end
	table.sort(out, function(a, b)
		local oa, ob = ItemRegistry.GetRarityMeta(a.Rarity).Order, ItemRegistry.GetRarityMeta(b.Rarity).Order
		if oa ~= ob then return oa < ob end
		return a.Id < b.Id
	end)
	return out
end

function ItemRegistry.RegisterExternal(def: ItemDef)
	if not ItemRegistry.Items[def.Id] then registerItem(def) end
end

function ItemRegistry.GetTotalCount(): number
	local n = 0
	for _ in pairs(ItemRegistry.Items) do n += 1 end
	return n
end

return ItemRegistry