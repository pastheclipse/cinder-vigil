--!strict
--!optimize 2
-- LootTableDirector.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Systems = Shared:WaitForChild("Systems")

local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local ItemRegistry = require(Config:WaitForChild("ItemRegistry"))
local FusionRegistry = require(Config:WaitForChild("FusionRegistry"))
local VowRegistry = require(Config:WaitForChild("VowRegistry"))
local SchoolSynergies = require(Systems:WaitForChild("SchoolSynergies"))

local LootTableDirector = {}

export type RunLootState = {
	CurrentWave: number, HeroLevel: number,
	Weapons: { { id: string, lv: number, evolved: boolean? } },
	PassiveMap: { [string]: number }, MaxWeaponSlots: number, MaxPassiveSlots: number,
	BanishedIds: { [string]: boolean }, SealedSchools: { string },
	OwnedVows: { [string]: boolean }?,
	LuckPoints: number, LevelsSinceRarePlus: number, ExcludeIds: { [string]: boolean }?, FromBossCoffer: boolean?,
}

export type ChoiceKind = "weapon" | "passive" | "ascended" | "fusion" | "limit_break" | "heal" | "gold"

export type RolledChoice = {
	Id: string, Kind: ChoiceKind,
	Category: string, Rarity: ItemRegistry.RarityTier,
	CurrentLv: number, NextLv: number, MaxLv: number, IsNew: boolean, IsEvolution: boolean, IsFusion: boolean,
	Schools: { string }, UnlockingTiers: { { SchoolId: string, NewTier: number } },
	TitleRU: string, TitleEN: string, DescRU: string, DescEN: string, RiskRU: string?, RiskEN: string?,
	ColorHex: string, IconKey: string, EvoHintRU: string?, EvoHintEN: string?,
	BaseWeaponId: string?, FusionPair: { string }?, LimitBreakStat: string?, LimitBreakTargetId: string?,
}

local PHASE_PROBS = {
	[1] = { Common = 0.75, Rare = 0.25, Epic = 0.00, Mythic = 0.00, Cursed = 0.00 },
	[2] = { Common = 0.40, Rare = 0.35, Epic = 0.20, Mythic = 0.00, Cursed = 0.05 },
	[3] = { Common = 0.20, Rare = 0.25, Epic = 0.25, Mythic = 0.18, Cursed = 0.12 },
}

function LootTableDirector.GetPhaseForWave(wave: number): number
	if wave <= 3 then return 1 elseif wave <= 7 then return 2 else return 3 end
end

function LootTableDirector.ComputePhaseRarityProbs(wave: number, luckPoints: number): { [string]: number }
	local base = PHASE_PROBS[LootTableDirector.GetPhaseForWave(wave)]
	local probs: { [string]: number } = { Common = base.Common, Rare = base.Rare, Epic = base.Epic, Mythic = base.Mythic, Cursed = base.Cursed }
	local luckShift = math.min(0.25, math.floor(math.max(0, luckPoints) / 10) * 0.02)
	local actualShift = math.min(luckShift, math.max(0, probs.Common - 0.05))
	if actualShift > 0 then
		probs.Common -= actualShift
		local openSum, openKeys = 0, {}
		for _, k in ipairs({ "Rare", "Epic", "Mythic" }) do
			if probs[k] > 0 then openSum += probs[k]; table.insert(openKeys, k) end
		end
		if openSum > 0 then
			for _, k in ipairs(openKeys) do probs[k] += actualShift * (probs[k] / openSum) end
		end
	end
	return probs
end

local function buildInventoryStubs(state: RunLootState): ({ SchoolSynergies.InventoryItemStub }, { [string]: number }, { [string]: boolean }, number)
	local stubs: { SchoolSynergies.InventoryItemStub } = {}
	local weaponLvMap: { [string]: number } = {}
	local ownedAll: { [string]: boolean } = {}
	local passiveCount = 0
	for _, ws in ipairs(state.Weapons) do
		weaponLvMap[ws.id] = ws.lv; ownedAll[ws.id] = true
		local def = ItemRegistry.Get(ws.id)
		if def then table.insert(stubs, { Id = def.Id, Category = def.Category, Schools = def.Schools }) end
	end
	for rId, lv in pairs(state.PassiveMap) do
		if lv > 0 then
			passiveCount += 1; ownedAll[rId] = true
			local def = ItemRegistry.Get(rId)
			if def then table.insert(stubs, { Id = def.Id, Category = def.Category, Schools = def.Schools }) end
		end
	end
	return stubs, weaponLvMap, ownedAll, passiveCount
end

local function isSchoolSealed(schools: { string }, sealedSet: { [string]: boolean }): boolean
	for _, sId in ipairs(schools) do if sealedSet[sId] then return true end end
	return false
end

local function makeChoiceFromItem(def: ItemRegistry.ItemDef, curLv: number, schoolCounts: { [string]: number }, alreadyOwned: boolean): RolledChoice
	local nextLv = curLv + 1
	local kind: ChoiceKind = "passive"
	local descRU, descEN = def.DescRU, def.DescEN
	local evoHintRU: string? = nil
	local evoHintEN: string? = nil

	if def.Category == "Weapon" then
		kind = "weapon"
		local wDef = WeaponConfig.Weapons[def.Id]
		if wDef and wDef.levels and wDef.levels[nextLv] then
			descRU = wDef.levels[nextLv].descRU or descRU
			descEN = wDef.levels[nextLv].descEN or descEN
		end
		if def.EvolutionPairId then
			local pairDef = ItemRegistry.Get(def.EvolutionPairId)
			if pairDef then evoHintRU = "Возвышение: " .. pairDef.TitleRU; evoHintEN = "Ascension: " .. pairDef.TitleEN end
		end
	elseif def.Category == "Ascended" then kind = "ascended"; nextLv = 1
	elseif def.Category == "Fusion" then kind = "fusion"; nextLv = 1
	else
		kind = "passive"
		if def.EvolutionPairId then
			local wPair = ItemRegistry.Get(def.EvolutionPairId)
			if wPair then evoHintRU = "Пара Возвышения: " .. wPair.TitleRU; evoHintEN = "Ascension Pair: " .. wPair.TitleEN end
		end
	end

	local unlocking = SchoolSynergies.PreviewUnlockThresholds(schoolCounts, { Id = def.Id, Category = def.Category, Schools = def.Schools }, alreadyOwned)
	local fDef = if def.Category == "Fusion" then FusionRegistry.Get(def.Id) else nil

	return {
		Id = def.Id, Kind = kind, Category = def.Category, Rarity = def.Rarity,
		CurrentLv = curLv, NextLv = nextLv, MaxLv = def.MaxLevel, IsNew = (curLv == 0),
		IsEvolution = (def.Category == "Ascended"), IsFusion = (def.Category == "Fusion"),
		Schools = def.Schools, UnlockingTiers = unlocking,
		TitleRU = def.TitleRU, TitleEN = def.TitleEN, DescRU = descRU, DescEN = descEN,
		RiskRU = def.RiskRU, RiskEN = def.RiskEN, ColorHex = def.ColorHex, IconKey = def.IconKey,
		EvoHintRU = evoHintRU, EvoHintEN = evoHintEN, BaseWeaponId = def.BaseWeaponId,
		FusionPair = if fDef then { fDef.WeaponA, fDef.WeaponB } else nil,
	}
end

local function pickWeighted(pool: { { def: ItemRegistry.ItemDef, weight: number, curLv: number } }): number?
	if #pool == 0 then return nil end
	local total = 0
	for i = 1, #pool do total += pool[i].weight end
	if total <= 0 then return math.random(1, #pool) end
	local roll, acc = math.random() * total, 0
	for i = 1, #pool do acc += pool[i].weight; if roll <= acc then return i end end
	return #pool
end

local function buildLimitBreakChoices(state: RunLootState, count: number): { RolledChoice }
	local out: { RolledChoice } = {}
	local statOptions = {
		{ stat = "might", ru = "+6% базового урона", en = "+6% Base Damage", hex = "#FF3B5C" },
		{ stat = "area", ru = "+4% области атак", en = "+4% Attack Area", hex = "#B56BFF" },
		{ stat = "critMult", ru = "+5% критического урона", en = "+5% Critical Damage", hex = "#F5B942" },
		{ stat = "cooldown", ru = "-3% перезарядки оружия", en = "-3% Weapon Cooldown", hex = "#6B8CFF" },
	}
	local targetWeapons = {}
	for _, ws in ipairs(state.Weapons) do local d = ItemRegistry.Get(ws.id); if d then table.insert(targetWeapons, d) end end
	local lbCount = math.max(1, count - 1)
	for i = 1, lbCount do
		local st = statOptions[((i - 1) % #statOptions) + 1]
		local wTarget = if #targetWeapons > 0 then targetWeapons[math.random(1, #targetWeapons)] else nil
		table.insert(out, {
			Id = "lb_" .. st.stat .. "_" .. tostring(i), Kind = "limit_break", Category = "Ascended", Rarity = "Mythic",
			CurrentLv = 1, NextLv = 2, MaxLv = 99, IsNew = false, IsEvolution = false, IsFusion = false,
			Schools = if wTarget then wTarget.Schools else {}, UnlockingTiers = {},
			TitleRU = "Сверхпредел: " .. (if wTarget then wTarget.TitleRU else "Закалка"),
			TitleEN = "Limit Break: " .. (if wTarget then wTarget.TitleEN else "Tempering"),
			DescRU = "Вечная закалка арсенала: " .. st.ru .. ".", DescEN = "Eternal tempering: " .. st.en .. ".",
			ColorHex = st.hex, IconKey = if wTarget then wTarget.IconKey else "star_evo",
			LimitBreakStat = st.stat, LimitBreakTargetId = if wTarget then wTarget.Id else nil,
		})
	end
	if math.random() < 0.5 then
		table.insert(out, { Id = "util_heal_35", Kind = "heal", Category = "Relic", Rarity = "Rare", CurrentLv = 0, NextLv = 1, MaxLv = 1, IsNew = false, IsEvolution = false, IsFusion = false, Schools = { "Blood" }, UnlockingTiers = {}, TitleRU = "Склянка Крови (+35% ОЗ)", TitleEN = "Blood Vial (+35% HP)", DescRU = "Мгновенно восстанавливает 35% максимального здоровья.", DescEN = "Instantly restores 35% of your maximum vitality.", ColorHex = "#4CC9B0", IconKey = "health" })
	else
		table.insert(out, { Id = "util_gold_250", Kind = "gold", Category = "Relic", Rarity = "Rare", CurrentLv = 0, NextLv = 1, MaxLv = 1, IsNew = false, IsEvolution = false, IsFusion = false, Schools = {}, UnlockingTiers = {}, TitleRU = "Кошель Дозора (+250 G)", TitleEN = "Vigil Purse (+250 G)", DescRU = "Немедленно добавляет +250 Золота в казну забега.", DescEN = "Immediately grants +250 Gold to your run treasury.", ColorHex = "#F5B942", IconKey = "gold" })
	end
	return out
end

function LootTableDirector.GetReadyAscensions(state: RunLootState): { ItemRegistry.ItemDef }
	local out: { ItemRegistry.ItemDef } = {}
	if state.CurrentWave < 5 then return out end
	for _, ws in ipairs(state.Weapons) do
		if not ws.evolved then
			local wDef = WeaponConfig.Weapons[ws.id]
			if wDef and ws.lv >= (wDef.maxLevel or 8) and wDef.catalystPassiveId and wDef.evoId and (state.PassiveMap[wDef.catalystPassiveId] or 0) >= 1 then
				local ascDef = ItemRegistry.Get(wDef.evoId)
				if ascDef then table.insert(out, ascDef) end
			end
		end
	end
	return out
end

function LootTableDirector.RollLevelUpChoices(state: RunLootState, count: number?): ({ RolledChoice }, { [string]: number }, boolean)
	local targetCount = count or 4
	local stubs, weaponLvMap, ownedAll, passiveCount = buildInventoryStubs(state)
	local schoolCounts = SchoolSynergies.ComputeCounts(stubs)
	local probs = LootTableDirector.ComputePhaseRarityProbs(state.CurrentWave, state.LuckPoints)

	local sealedSet: { [string]: boolean } = {}
	for _, sId in ipairs(state.SealedSchools or {}) do sealedSet[sId] = true end
	local vowBlocked = VowRegistry.GetBlockedDropIds(state.OwnedVows)
	local excludeIds = state.ExcludeIds or {}
	local chosen: { RolledChoice } = {}
	local chosenIds: { [string]: boolean } = {}
	local hasRarePlus = false

	local readyFusions = FusionRegistry.GetReadyFusions(state.Weapons, state.CurrentWave)
	local readyAscensions = LootTableDirector.GetReadyAscensions(state)
	local specialChance = if state.FromBossCoffer then 1.0 else 0.45

	if #readyFusions > 0 and math.random() <= specialChance then
		local fDef = readyFusions[math.random(1, #readyFusions)]
		local itemDef = ItemRegistry.Get(fDef.Id)
		if itemDef then table.insert(chosen, makeChoiceFromItem(itemDef, 0, schoolCounts, false)); chosenIds[itemDef.Id] = true; hasRarePlus = true end
	elseif #readyAscensions > 0 and math.random() <= specialChance then
		local ascDef = readyAscensions[math.random(1, #readyAscensions)]
		table.insert(chosen, makeChoiceFromItem(ascDef, 0, schoolCounts, false)); chosenIds[ascDef.Id] = true; hasRarePlus = true
	end

	local function buildPool(ignoreExclude: boolean, filterKind: string?, onlyRarePlus: boolean?): { { def: ItemRegistry.ItemDef, weight: number, curLv: number } }
		local pool: { { def: ItemRegistry.ItemDef, weight: number, curLv: number } } = {}
		local weaponSlotsFull = (#state.Weapons >= state.MaxWeaponSlots)
		local passiveSlotsFull = (passiveCount >= state.MaxPassiveSlots)
		for _, def in pairs(ItemRegistry.Items) do
			if def.Category ~= "Weapon" and def.Category ~= "Relic" then continue end
			if filterKind and def.Category ~= filterKind then continue end
			if chosenIds[def.Id] then continue end
			if not ignoreExclude and excludeIds[def.Id] then continue end
			if def.UnlockWave > state.CurrentWave then continue end
			if state.BanishedIds[def.Id] or vowBlocked[def.Id] then continue end
			if onlyRarePlus and not (def.Rarity == "Rare" or def.Rarity == "Epic" or def.Rarity == "Mythic") then continue end
			local curLv, isOwned = 0, false
			if def.Category == "Weapon" then
				curLv = weaponLvMap[def.Id] or 0; isOwned = (curLv > 0)
				if not isOwned and weaponSlotsFull then continue end
			else
				curLv = state.PassiveMap[def.Id] or 0; isOwned = (curLv > 0)
				if not isOwned and passiveSlotsFull then continue end
			end
			if curLv >= def.MaxLevel then continue end
			if not isOwned and isSchoolSealed(def.Schools, sealedSet) then continue end
			local phaseProb = probs[def.Rarity] or 0
			if phaseProb <= 0 then continue end
			local ownedMult = if isOwned then 1.4 else 1.0
			local schoolMagnet = 1.0
			for _, sId in ipairs(def.Schools) do if (schoolCounts[sId] or 0) >= 2 then schoolMagnet = 1.35; break end end
			local evoPairMult = 1.0
			if state.CurrentWave >= 4 and def.Category == "Relic" and def.EvolutionPairId and (weaponLvMap[def.EvolutionPairId] or 0) > 0 then evoPairMult = 1.5 end
			local finalWeight = def.BaseWeight * phaseProb * ownedMult * schoolMagnet * evoPairMult
			if finalWeight > 0 then table.insert(pool, { def = def, weight = finalWeight, curLv = curLv }) end
		end
		return pool
	end

	local function pullOne(filterKind: string?, onlyRarePlus: boolean?): boolean
		local pool = buildPool(false, filterKind, onlyRarePlus)
		if #pool == 0 and next(excludeIds) ~= nil then pool = buildPool(true, filterKind, onlyRarePlus) end
		local idx = pickWeighted(pool)
		if not idx then return false end
		local entry = pool[idx]
		table.insert(chosen, makeChoiceFromItem(entry.def, entry.curLv, schoolCounts, ownedAll[entry.def.Id] == true))
		chosenIds[entry.def.Id] = true
		if entry.def.Rarity == "Rare" or entry.def.Rarity == "Epic" or entry.def.Rarity == "Mythic" then hasRarePlus = true end
		return true
	end

	if state.HeroLevel <= 5 and #state.Weapons < 2 then
		local weaponSlotsNeeded = 2
		for _, c in ipairs(chosen) do if c.Category == "Weapon" then weaponSlotsNeeded -= 1 end end
		for _ = 1, weaponSlotsNeeded do if #chosen >= targetCount then break end; pullOne("Weapon", false) end
	end

	if not hasRarePlus and (state.LevelsSinceRarePlus or 0) >= 3 and #chosen < targetCount then
		pullOne(nil, true)
	end

	while #chosen < targetCount do
		if not pullOne(nil, false) then break end
	end

	if #chosen == 0 then
		return buildLimitBreakChoices(state, targetCount), schoolCounts, true
	end
	return chosen, schoolCounts, hasRarePlus
end

return LootTableDirector