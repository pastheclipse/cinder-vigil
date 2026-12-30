--!strict
--!optimize 2
-- WorldPOIDirector.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Systems = Shared:WaitForChild("Systems")

local GameConfig = require(Shared:WaitForChild("GameConfig"))
local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local ItemRegistry = require(Config:WaitForChild("ItemRegistry"))
local FusionRegistry = require(Config:WaitForChild("FusionRegistry"))
local VowRegistry = require(Config:WaitForChild("VowRegistry"))
local LootTableDirector = require(Systems:WaitForChild("LootTableDirector"))

local WorldPOIDirector = {}

WorldPOIDirector.MIN_POI_SPACING = 90
WorldPOIDirector.BEACON_RADIUS = 14
WorldPOIDirector.BEACON_HOLD_SEC = 15.0
WorldPOIDirector.BEACON_DECAY_RATE = 0.50
WorldPOIDirector.BEACON_WAVE_INTERVAL = 4.6
WorldPOIDirector.MERCHANT_RESTOCK_SEC = 240
WorldPOIDirector.INTERACT_RADIUS = 13.5
WorldPOIDirector.ALTAR_UNLOCK_WAVE = 4

export type BeaconState = "Dormant" | "Charging" | "Lit" | "Claimed"
export type AltarState = "Dormant" | "Active" | "Shattered"

export type BeaconPOI = { Id: string, Kind: "Beacon", Index: number, X: number, Z: number, State: BeaconState, Progress: number, WaveTimer: number, NameRU: string, NameEN: string, OfferedVows: { VowRegistry.VowDef }? }
export type MerchantSlot = { SlotIndex: number, Kind: "relic" | "heal" | "utility", ItemId: string?, TitleRU: string, TitleEN: string, DescRU: string, DescEN: string, Rarity: string, ColorHex: string, IconKey: string, Price: number, Sold: boolean }
export type MerchantPOI = { Id: string, Kind: "Merchant", X: number, Z: number, NameRU: string, NameEN: string, RestockTimer: number, Stock: { MerchantSlot }, StockWave: number }
export type AltarContract = { ContractId: string, TitleRU: string, TitleEN: string, RiskRU: string, RiskEN: string, GiftRU: string, GiftEN: string, ColorHex: string }
export type CursedAltarPOI = { Id: string, Kind: "CursedAltar", X: number, Z: number, State: AltarState, NameRU: string, NameEN: string, CursedChoices: { ItemRegistry.ItemDef }?, Contracts: { AltarContract }? }
export type WorldPOIState = { Beacons: { BeaconPOI }, Merchants: { MerchantPOI }, Altars: { CursedAltarPOI }, BeaconsLitCount: number, AllPOIs: { any } }

local function dist2D(ax: number, az: number, bx: number, bz: number): number
	local dx, dz = ax - bx, az - bz
	return math.sqrt(dx * dx + dz * dz)
end

local function validateSpacing(placed: { { X: number, Z: number } }, x: number, z: number, minDist: number): boolean
	for _, p in ipairs(placed) do if dist2D(p.X, p.Z, x, z) < minDist then return false end end
	return true
end

function WorldPOIDirector.CreateArenaPOIs(bounds: { minX: number, maxX: number, minZ: number, maxZ: number }?): WorldPOIState
	local b = bounds or { minX = -240, maxX = 240, minZ = -240, maxZ = 240 }
	local minX, maxX, minZ, maxZ = b.minX + 24, b.maxX - 24, b.minZ + 24, b.maxZ - 24
	local placed: { { X: number, Z: number } } = {}

	local function clampAndPlace(candidates: { { number } }, fallbackX: number, fallbackZ: number): (number, number)
		for _, pt in ipairs(candidates) do
			local cx, cz = math.clamp(pt[1], minX, maxX), math.clamp(pt[2], minZ, maxZ)
			if validateSpacing(placed, cx, cz, WorldPOIDirector.MIN_POI_SPACING) then table.insert(placed, { X = cx, Z = cz }); return cx, cz end
		end
		for r = 95, 200, 18 do
			for a = 0, 11 do
				local ang = a * (math.pi * 2 / 12)
				local cx, cz = math.clamp(math.floor(math.cos(ang) * r), minX, maxX), math.clamp(math.floor(math.sin(ang) * r), minZ, maxZ)
				if validateSpacing(placed, cx, cz, WorldPOIDirector.MIN_POI_SPACING) then table.insert(placed, { X = cx, Z = cz }); return cx, cz end
			end
		end
		local fx, fz = math.clamp(fallbackX, minX, maxX), math.clamp(fallbackZ, minZ, maxZ)
		table.insert(placed, { X = fx, Z = fz }); return fx, fz
	end

	local beacons: { BeaconPOI } = {}
	local wfList = GameConfig.VigilWorld and GameConfig.VigilWorld.Watchfires
	if wfList and #wfList > 0 then
		local zMin, zMax = b.minZ + 12, b.maxZ - 12
		for idx, wf in ipairs(wfList) do
			local bx = math.clamp(wf.x, minX, maxX)
			local bz = math.clamp(wf.z, zMin, zMax)
			table.insert(placed, { X = bx, Z = bz })
			table.insert(beacons, {
				Id = wf.id,
				Kind = "Beacon",
				Index = wf.index or idx,
				X = bx,
				Z = bz,
				State = "Dormant",
				Progress = 0,
				WaveTimer = 2.0,
				NameRU = wf.nameRU or "Маяк Дозора",
				NameEN = wf.nameEN or "Vigil Beacon",
			})
		end
	else
		local bx1, bz1 = clampAndPlace({ { -76, -12 }, { -110, -24 } }, -76, -12)
		local bx2, bz2 = clampAndPlace({ { 68, 2 }, { 88, -12 } }, 68, 2)
		local bx3, bz3 = clampAndPlace({ { 14, 62 }, { 14, 96 } }, 14, 62)
		beacons = {
			{ Id = "fire_grove", Kind = "Beacon", Index = 1, X = bx1, Z = bz1, State = "Dormant", Progress = 0, WaveTimer = 2.0, NameRU = "Лесной Маяк", NameEN = "Grove Beacon" },
			{ Id = "fire_market", Kind = "Beacon", Index = 2, X = bx2, Z = bz2, State = "Dormant", Progress = 0, WaveTimer = 2.0, NameRU = "Рыночный Маяк", NameEN = "Market Beacon" },
			{ Id = "fire_kiln", Kind = "Beacon", Index = 3, X = bx3, Z = bz3, State = "Dormant", Progress = 0, WaveTimer = 2.0, NameRU = "Маяк у Печей", NameEN = "Kiln Beacon" },
		}
	end

	local mx1, mz1 = clampAndPlace({ { 16, -98 }, { 42, -96 } }, 16, -98)
	local mx2, mz2 = clampAndPlace({ { 112, 98 }, { 132, 88 } }, 112, 98)
	local merchants: { MerchantPOI } = {
		{ Id = "poi_merchant_1", Kind = "Merchant", X = mx1, Z = mz1, NameRU = "Странствующий Торговец", NameEN = "Wandering Merchant", RestockTimer = WorldPOIDirector.MERCHANT_RESTOCK_SEC, Stock = {}, StockWave = 0 },
		{ Id = "poi_merchant_2", Kind = "Merchant", X = mx2, Z = mz2, NameRU = "Торговец Переправы", NameEN = "Crossing Peddler", RestockTimer = WorldPOIDirector.MERCHANT_RESTOCK_SEC, Stock = {}, StockWave = 0 },
	}

	local ax1, az1 = clampAndPlace({ { -124, 96 }, { -146, 84 } }, -124, 96)
	local ax2, az2 = clampAndPlace({ { 148, -76 }, { 168, -42 } }, 148, -76)
	local altars: { CursedAltarPOI } = {
		{ Id = "poi_altar_1", Kind = "CursedAltar", X = ax1, Z = az1, State = "Dormant", NameRU = "Проклятый Алтарь Крови", NameEN = "Cursed Blood Altar" },
		{ Id = "poi_altar_2", Kind = "CursedAltar", X = ax2, Z = az2, State = "Dormant", NameRU = "Проклятый Алтарь Затмения", NameEN = "Cursed Eclipse Altar" },
	}

	local all: { any } = {}
	for _, x in ipairs(beacons) do table.insert(all, x) end
	for _, x in ipairs(merchants) do table.insert(all, x) end
	for _, x in ipairs(altars) do table.insert(all, x) end
	return { Beacons = beacons, Merchants = merchants, Altars = altars, BeaconsLitCount = 0, AllPOIs = all }
end

function WorldPOIDirector.BuildMerchantStock(merchant: MerchantPOI, hero: any, currentWave: number): { MerchantSlot }
	local mult = 1.0 + 0.12 * math.max(1, currentWave)
	local function price(base: number): number return math.max(25, math.floor((base * mult) / 5 + 0.5) * 5) end
	local stock: { MerchantSlot } = {}
	local usedIds: { [string]: boolean } = {}
	local passiveMap = hero.passiveMap or {}
	local vowBlocked = VowRegistry.GetBlockedDropIds(hero.vows)

	local pairCandidate: ItemRegistry.ItemDef? = nil
	for _, ws in ipairs(hero.weapons or {}) do
		local wDef = WeaponConfig.Weapons[ws.id]
		if wDef and wDef.catalystPassiveId and not vowBlocked[wDef.catalystPassiveId] and (passiveMap[wDef.catalystPassiveId] or 0) == 0 then
			local rDef = ItemRegistry.Get(wDef.catalystPassiveId)
			if rDef then pairCandidate = rDef; break end
		end
	end
	if not pairCandidate then
		local rarePool = {}
		for _, rDef in ipairs(ItemRegistry.GetAllByCategory("Relic")) do
			if not vowBlocked[rDef.Id] and rDef.Rarity == "Rare" and (passiveMap[rDef.Id] or 0) < rDef.MaxLevel then table.insert(rarePool, rDef) end
		end
		if #rarePool > 0 then pairCandidate = rarePool[math.random(1, #rarePool)] end
	end
	if pairCandidate then
		usedIds[pairCandidate.Id] = true
		table.insert(stock, { SlotIndex = 1, Kind = "relic", ItemId = pairCandidate.Id, TitleRU = pairCandidate.TitleRU, TitleEN = pairCandidate.TitleEN, DescRU = pairCandidate.DescRU, DescEN = pairCandidate.DescEN, Rarity = pairCandidate.Rarity, ColorHex = pairCandidate.ColorHex, IconKey = pairCandidate.IconKey, Price = price(110), Sold = false })
	end

	local midPool: { ItemRegistry.ItemDef } = {}
	for _, rDef in ipairs(ItemRegistry.GetAllByCategory("Relic")) do
		if not usedIds[rDef.Id] and not vowBlocked[rDef.Id] and (rDef.Rarity == "Rare" or rDef.Rarity == "Epic") and (passiveMap[rDef.Id] or 0) < rDef.MaxLevel then table.insert(midPool, rDef) end
	end
	if #midPool < 2 then
		for _, rDef in ipairs(ItemRegistry.GetAllByCategory("Relic")) do
			if not usedIds[rDef.Id] and not vowBlocked[rDef.Id] and rDef.Rarity == "Common" and (passiveMap[rDef.Id] or 0) < rDef.MaxLevel then table.insert(midPool, rDef) end
		end
	end
	for slotIdx = 2, 3 do
		if #midPool > 0 then
			local pickIdx = math.random(1, #midPool)
			local rDef = midPool[pickIdx]; table.remove(midPool, pickIdx); usedIds[rDef.Id] = true
			local baseP = if rDef.Rarity == "Epic" then 165 elseif rDef.Rarity == "Rare" then 125 else 85
			table.insert(stock, { SlotIndex = slotIdx, Kind = "relic", ItemId = rDef.Id, TitleRU = rDef.TitleRU, TitleEN = rDef.TitleEN, DescRU = rDef.DescRU, DescEN = rDef.DescEN, Rarity = rDef.Rarity, ColorHex = rDef.ColorHex, IconKey = rDef.IconKey, Price = price(baseP), Sold = false })
		end
	end

	table.insert(stock, { SlotIndex = 4, Kind = "heal", ItemId = "merchant_blood_vial", TitleRU = "Склянка Крови", TitleEN = "Blood Vial", DescRU = "Мгновенно восстанавливает 50% макс. здоровья (1 за цикл).", DescEN = "Instantly restores 50% Max Vitality (1 per restock).", Rarity = "Rare", ColorHex = "#D93848", IconKey = "health", Price = price(75), Sold = false })
	table.insert(stock, { SlotIndex = 5, Kind = "utility", ItemId = "merchant_vigil_kit", TitleRU = "Набор Дозора", TitleEN = "Vigil Kit", DescRU = "Дарует +1 Реролл и +1 Изгнание на текущий забег.", DescEN = "Grants +1 Reroll and +1 Banish for the current run.", Rarity = "Epic", ColorHex = "#E5C07B", IconKey = "reroll", Price = price(95), Sold = false })

	merchant.Stock = stock; merchant.StockWave = currentWave
	return stock
end

function WorldPOIDirector.PrepareAltarOffers(altar: CursedAltarPOI)
	if not altar.CursedChoices then
		local cPool: { ItemRegistry.ItemDef } = {}
		for _, cId in ipairs(ItemRegistry.CursedIds) do local def = ItemRegistry.Get(cId); if def then table.insert(cPool, def) end end
		local picked: { ItemRegistry.ItemDef } = {}
		while #picked < 2 and #cPool > 0 do local idx = math.random(1, #cPool); table.insert(picked, cPool[idx]); table.remove(cPool, idx) end
		altar.CursedChoices = picked
	end
	if not altar.Contracts then
		altar.Contracts = {
			{ ContractId = "contract_hp_for_mythic", TitleRU = "Клятва Плоти", TitleEN = "Pact of Flesh", RiskRU = "Навсегда отдаёте 25% макс. ОЗ (не ниже 25 ОЗ).", RiskEN = "Permanently sacrifice 25% Max HP (floor 25 HP).", GiftRU = "Мгновенно получаете случайную Мифическую реликвию!", GiftEN = "Instantly receive a random Mythic Relic!", ColorHex = "#FF3B5C" },
			{ ContractId = "contract_foes_for_levels", TitleRU = "Клятва Безумия", TitleEN = "Pact of Frenzy", RiskRU = "Враги на арене получают +20% здоровья.", RiskEN = "Arena enemies gain +20% Max Health.", GiftRU = "+2 уровня к двум случайным реликвиям (или +300 G).", GiftEN = "+2 levels to two random Relics (or +300 G).", ColorHex = "#D93848" },
		}
	end
end

function WorldPOIDirector.Step(poiState: WorldPOIState, heroes: { any }, currentWave: number, dt: number, callbacks: { OnSpawnPressureWave: (beacon: BeaconPOI) -> (), OnBeaconLit: (beacon: BeaconPOI, activatorHero: any) -> (), OnMerchantRestocked: (merchant: MerchantPOI) -> (), OnAltarAwakened: (altar: CursedAltarPOI) -> () })
	if currentWave >= WorldPOIDirector.ALTAR_UNLOCK_WAVE then
		for _, altar in ipairs(poiState.Altars) do
			if altar.State == "Dormant" then altar.State = "Active"; WorldPOIDirector.PrepareAltarOffers(altar); callbacks.OnAltarAwakened(altar) end
		end
	end
	for _, merchant in ipairs(poiState.Merchants) do
		merchant.RestockTimer -= dt
		if merchant.RestockTimer <= 0 then merchant.RestockTimer = WorldPOIDirector.MERCHANT_RESTOCK_SEC; merchant.Stock = {}; callbacks.OnMerchantRestocked(merchant) end
	end
	local rSq = WorldPOIDirector.BEACON_RADIUS * WorldPOIDirector.BEACON_RADIUS
	local chargeRate = 1.0 / WorldPOIDirector.BEACON_HOLD_SEC
	local decayRate = chargeRate * WorldPOIDirector.BEACON_DECAY_RATE
	for _, b in ipairs(poiState.Beacons) do
		if b.State == "Lit" or b.State == "Claimed" then continue end
		local insideHero: any = nil
		for _, hero in ipairs(heroes) do
			if hero.alive and not hero.awaitingLevelUp and not hero.awaitingPOI and not hero.awaitingRevive then
				local dx, dz = hero.x - b.X, hero.z - b.Z
				if dx * dx + dz * dz <= rSq then insideHero = hero; break end
			end
		end
		if insideHero then
			b.State = "Charging"
			b.Progress = math.min(1.0, b.Progress + chargeRate * dt)
			b.WaveTimer -= dt
			if b.WaveTimer <= 0 then b.WaveTimer = WorldPOIDirector.BEACON_WAVE_INTERVAL; callbacks.OnSpawnPressureWave(b) end
			if b.Progress >= 1.0 then
				b.Progress = 1.0; b.State = "Lit"; poiState.BeaconsLitCount += 1
				b.OfferedVows = VowRegistry.RollThree(insideHero.vows, insideHero.passiveMap)
				callbacks.OnBeaconLit(b, insideHero)
			end
		elseif b.State == "Charging" then
			b.Progress = math.max(0, b.Progress - decayRate * dt)
			if b.Progress <= 0 then b.State = "Dormant"; b.WaveTimer = 2.0 end
		end
	end
end

export type CofferRewardResult = { PriorityKind: "Fusion" | "Ascended" | "Treasure", Items: { any }, BonusGold: number, RarityHex: string }

function WorldPOIDirector.RollBossCofferRewards(hero: any, currentWave: number, stageGoldMult: number, doubleChestRank: number): CofferRewardResult
	local lootState: LootTableDirector.RunLootState = {
		CurrentWave = currentWave, HeroLevel = hero.lv or 1, Weapons = hero.weapons or {}, PassiveMap = hero.passiveMap or {},
		MaxWeaponSlots = hero.maxWeaponSlots or 6, MaxPassiveSlots = GameConfig.MaxPassiveSlots, BanishedIds = hero.banished or {},
		SealedSchools = {}, OwnedVows = hero.vows, LuckPoints = math.floor(math.max(0, ((hero.stats and hero.stats.luck or 1.0) - 1.0) * 100)), LevelsSinceRarePlus = 0, FromBossCoffer = true,
	}
	local gold = math.floor(math.random(150, 400) * (hero.stats and hero.stats.greed or 1.0) * (stageGoldMult or 1.0))
	if doubleChestRank > 0 and math.random() < (doubleChestRank * 0.20) then gold *= 2 end

	local readyFusions = FusionRegistry.GetReadyFusions(hero.weapons or {}, currentWave)
	if #readyFusions > 0 then
		local f = readyFusions[1]
		return { PriorityKind = "Fusion", Items = { { Id = f.Id, Kind = "fusion", NextLv = 1, Rarity = "Fusion", TitleRU = f.TitleRU, TitleEN = f.TitleEN, DescRU = f.DescRU, DescEN = f.DescEN, ColorHex = f.ColorHex, IconKey = f.IconKey, IsFusion = true, IsEvolution = false, FusionPair = { f.WeaponA, f.WeaponB } } }, BonusGold = gold, RarityHex = "#FFF1C1" }
	end

	local readyAsc = LootTableDirector.GetReadyAscensions(lootState)
	if #readyAsc > 0 then
		local a = readyAsc[1]
		return { PriorityKind = "Ascended", Items = { { Id = a.Id, Kind = "ascended", NextLv = 1, Rarity = "Ascended", TitleRU = a.TitleRU, TitleEN = a.TitleEN, DescRU = a.DescRU, DescEN = a.DescEN, ColorHex = a.ColorHex, IconKey = a.IconKey, IsFusion = false, IsEvolution = true, BaseWeaponId = a.BaseWeaponId } }, BonusGold = gold, RarityHex = "#E5C07B" }
	end

	local roll = math.random()
	local itemCount = if roll < 0.15 then 3 elseif roll < 0.50 then 2 else 1
	local outItems, pickedSet, highestHex = {}, {}, "#4BA3FF"
	local vowBlocked = VowRegistry.GetBlockedDropIds(hero.vows)
	local epicMythicPool: { { def: ItemRegistry.ItemDef, nextLv: number } } = {}
	local passiveCount = 0; for _, lv in pairs(hero.passiveMap or {}) do if lv > 0 then passiveCount += 1 end end
	for _, rDef in ipairs(ItemRegistry.GetAllByCategory("Relic")) do
		if not vowBlocked[rDef.Id] and (rDef.Rarity == "Epic" or rDef.Rarity == "Mythic") then
			local curLv = (hero.passiveMap and hero.passiveMap[rDef.Id]) or 0
			if curLv < rDef.MaxLevel and (curLv > 0 or passiveCount < GameConfig.MaxPassiveSlots) then table.insert(epicMythicPool, { def = rDef, nextLv = curLv + 1 }) end
		end
	end
	if #epicMythicPool > 0 then
		local pick = epicMythicPool[math.random(1, #epicMythicPool)]; pickedSet[pick.def.Id] = true
		highestHex = if pick.def.Rarity == "Mythic" then "#F5B942" else "#B56BFF"
		table.insert(outItems, { Id = pick.def.Id, Kind = "passive", NextLv = pick.nextLv, Rarity = pick.def.Rarity, TitleRU = pick.def.TitleRU, TitleEN = pick.def.TitleEN, DescRU = pick.def.DescRU, DescEN = pick.def.DescEN, ColorHex = pick.def.ColorHex, IconKey = pick.def.IconKey, IsFusion = false, IsEvolution = false })
	end
	local upgPool = {}
	for _, ws in ipairs(hero.weapons or {}) do
		local wDef = WeaponConfig.Weapons[ws.id]
		if not ws.evolved and wDef and ws.lv < (wDef.maxLevel or 8) and not pickedSet[ws.id] then local iDef = ItemRegistry.Get(ws.id); if iDef then table.insert(upgPool, { def = iDef, kind = "weapon", nextLv = ws.lv + 1 }) end end
	end
	for _, p in ipairs(hero.passives or {}) do
		local pDef = WeaponConfig.Passives[p.id]
		if pDef and p.lv < (pDef.maxLevel or 5) and not pickedSet[p.id] then local iDef = ItemRegistry.Get(p.id); if iDef then table.insert(upgPool, { def = iDef, kind = "passive", nextLv = p.lv + 1 }) end end
	end
	while #outItems < itemCount and #upgPool > 0 do
		local idx = math.random(1, #upgPool); local p = upgPool[idx]; table.remove(upgPool, idx); pickedSet[p.def.Id] = true
		table.insert(outItems, { Id = p.def.Id, Kind = p.kind, NextLv = p.nextLv, Rarity = p.def.Rarity, TitleRU = p.def.TitleRU, TitleEN = p.def.TitleEN, DescRU = p.def.DescRU, DescEN = p.def.DescEN, ColorHex = p.def.ColorHex, IconKey = p.def.IconKey, IsFusion = false, IsEvolution = false })
	end
	return { PriorityKind = "Treasure", Items = outItems, BonusGold = gold, RarityHex = highestHex }
end

function WorldPOIDirector.BuildSnapshot(poiState: WorldPOIState): any
	local beaconsSnap, merchantsSnap, altarsSnap = {}, {}, {}
	for _, b in ipairs(poiState.Beacons) do table.insert(beaconsSnap, { id = b.Id, idx = b.Index, x = b.X, z = b.Z, state = b.State, prog = math.floor(b.Progress * 100) / 100, nameRU = b.NameRU, nameEN = b.NameEN }) end
	for _, m in ipairs(poiState.Merchants) do table.insert(merchantsSnap, { id = m.Id, x = m.X, z = m.Z, restock = math.floor(m.RestockTimer), nameRU = m.NameRU, nameEN = m.NameEN }) end
	for _, a in ipairs(poiState.Altars) do table.insert(altarsSnap, { id = a.Id, x = a.X, z = a.Z, state = a.State, nameRU = a.NameRU, nameEN = a.NameEN }) end
	return { beacons = beaconsSnap, merchants = merchantsSnap, altars = altarsSnap, beaconsLit = poiState.BeaconsLitCount }
end

return WorldPOIDirector