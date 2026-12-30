--!strict
-- ReliquaryService.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")

local GameConfig = require(Shared:WaitForChild("GameConfig"))
local SkinRegistry = require(Config:WaitForChild("SkinRegistry"))
local ReliquaryConfig = require(Config:WaitForChild("ReliquaryConfig"))
local GameEvent = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GameEvent") :: RemoteEvent

local ReliquaryService = {}
local DataManager: any = nil
local PolicyManager: any = nil
local rng = Random.new()
local activeLocks: { [number]: boolean } = {}
local RARITY_RANK: { [string]: number } = { Common = 1, Rare = 2, Epic = 3, Mythic = 4, Ascended = 5 }

local function rollRarityForReliquary(def: ReliquaryConfig.ReliquaryDef, pity: any): SkinRegistry.SkinRarity
	local forcedMinRank, forcedMinRarity = 0, nil :: SkinRegistry.SkinRarity?
	for _, rule in ipairs(def.PityRules) do
		local cur = (tonumber(pity[rule.CounterField]) or 0) + 1
		pity[rule.CounterField] = cur
		if cur >= rule.MaxCount then
			local rRank = RARITY_RANK[rule.MinRarity] or 1
			if rRank > forcedMinRank then forcedMinRank = rRank; forcedMinRarity = rule.MinRarity :: SkinRegistry.SkinRarity end
		end
	end
	local totalW = 0; for _, o in ipairs(def.Odds) do if o.Weight > 0 then totalW += o.Weight end end
	local roll, acc, picked = rng:NextNumber(0, totalW), 0, "Common" :: SkinRegistry.SkinRarity
	for _, o in ipairs(def.Odds) do if o.Weight > 0 then acc += o.Weight; if roll <= acc then picked = o.Rarity; break end end end
	if forcedMinRarity and (RARITY_RANK[picked] or 1) < forcedMinRank then
		picked = if forcedMinRarity == "Mythic" and rng:NextNumber() < 0.15 then "Ascended" else forcedMinRarity
	end
	local pickedRank = RARITY_RANK[picked] or 1
	for _, rule in ipairs(def.PityRules) do if pickedRank >= (RARITY_RANK[rule.MinRarity] or 1) then pity[rule.CounterField] = 0 end end
	return picked
end

local function pickSkinOfRarity(rarity: SkinRegistry.SkinRarity): SkinRegistry.SkinDef
	local pool = SkinRegistry.GetByRarity(rarity)
	if #pool == 0 then pool = SkinRegistry.GetByRarity("Rare") end
	return pool[rng:NextInteger(1, #pool)]
end

local function buildSpinnerStrip(def: ReliquaryConfig.ReliquaryDef, winningSkin: SkinRegistry.SkinDef): { any }
	local total, winIdx = ReliquaryConfig.SPINNER_TOTAL_CARDS, ReliquaryConfig.SPINNER_WIN_INDEX
	local strip = table.create(total)
	local validRarities: { SkinRegistry.SkinRarity } = {}
	for _, o in ipairs(def.Odds) do if o.Weight > 0 then table.insert(validRarities, o.Rarity) end end
	local function packCard(sk: SkinRegistry.SkinDef)
		return { skinId = sk.Id, heroId = sk.HeroId, rarity = sk.Rarity, titleRU = sk.TitleRU, titleEN = sk.TitleEN, accentHex = sk.AccentHex }
	end
	for i = 1, total do
		if i == winIdx then strip[i] = packCard(winningSkin)
		elseif i == winIdx - 1 or i == winIdx + 1 then
			local tease: SkinRegistry.SkinRarity = if rng:NextNumber() < 0.45 then "Mythic" elseif rng:NextNumber() < 0.85 then "Epic" else "Ascended"
			strip[i] = packCard(pickSkinOfRarity(tease))
		else
			strip[i] = packCard(pickSkinOfRarity(validRarities[rng:NextInteger(1, #validRarities)]))
		end
	end
	return strip
end

function ReliquaryService.ExecuteOpen(prof: any, policyRestricted: boolean, reliquaryId: string, count: number, useKey: boolean): (boolean, any)
	local def = ReliquaryConfig.Get(reliquaryId)
	if not def then return false, "INVALID_RELIQUARY" end
	local openCount = if count == 5 then 5 else 1
	if def.IsPaidRandom and policyRestricted and not useKey then return false, "POLICY_RESTRICTED" end
	if useKey then
		if not def.KeyField then return false, "NO_KEY_FOR_RELIQUARY" end
		local haveKeys = (prof.Keys and prof.Keys[def.KeyField]) or 0
		if haveKeys < openCount then return false, "NOT_ENOUGH_KEYS" end
		prof.Keys[def.KeyField] = haveKeys - openCount
	else
		local cost = if openCount == 5 then def.Price5 else def.Price1
		if def.Currency == "Gold" then
			if (prof.Gold or 0) < cost then return false, "NOT_ENOUGH_GOLD" end
			prof.Gold -= cost
		else
			if (prof.Crystals or 0) < cost then return false, "NOT_ENOUGH_CRYSTALS" end
			prof.Crystals -= cost
		end
	end

	local results, totalDust, bestRank, bestSkin = {}, 0, 0, nil :: SkinRegistry.SkinDef?
	for _ = 1, openCount do
		local rar = rollRarityForReliquary(def, prof.PityCounters)
		local sk = pickSkinOfRarity(rar)
		local isDup = (prof.UnlockedSkins[sk.Id] == true)
		local dustGained = 0
		if isDup then dustGained = sk.DuplicateDustRefund; prof.RelicDust = (prof.RelicDust or 0) + dustGained; totalDust += dustGained
		else prof.UnlockedSkins[sk.Id] = true end
		local rk = RARITY_RANK[sk.Rarity] or 1
		if rk >= bestRank then bestRank = rk; bestSkin = sk end
		table.insert(results, { skinId = sk.Id, heroId = sk.HeroId, rarity = sk.Rarity, titleRU = sk.TitleRU, titleEN = sk.TitleEN, accentHex = sk.AccentHex, isDuplicate = isDup, dustGained = dustGained })
	end
	local strip = if openCount == 1 and bestSkin then buildSpinnerStrip(def, bestSkin) else nil
	return true, {
		ok = true,
		reliquaryId = def.Id,
		count = openCount,
		useKey = useKey,
		results = results,
		totalDust = totalDust,
		relicDust = math.floor(tonumber(prof.RelicDust) or 0),
		gold = math.floor(tonumber(prof.Gold) or 0),
		crystals = math.floor(tonumber(prof.Crystals) or 0),
		keys = { AshUrn = (prof.Keys and prof.Keys.AshUrn) or 0, Eclipse = (prof.Keys and prof.Keys.Eclipse) or 0 },
		winIndex = ReliquaryConfig.SPINNER_WIN_INDEX,
		strip = strip,
		pityCounters = prof.PityCounters,
	}
end

function ReliquaryService.HandleAction(player: Player, payload: any)
	if not DataManager or type(payload) ~= "table" then return end
	local userId = player.UserId
	if activeLocks[userId] then return end
	activeLocks[userId] = true
	local ok, err = pcall(function()
		local act = tostring(payload.action or "")
		local prof = DataManager.getProfile(player)
		if act == "Open" then
			local rId = tostring(payload.reliquaryId or "")
			local count = if tonumber(payload.count) == 5 then 5 else 1
			local useKey = (payload.useKey == true)
			local restricted = if PolicyManager then PolicyManager.IsPaidRandomRestricted(player) else (prof.PolicyRestricted == true)
			prof.PolicyRestricted = restricted
			local success, res = ReliquaryService.ExecuteOpen(prof, restricted, rId, count, useKey)
			if not success then
				if res == "POLICY_RESTRICTED" then DataManager.sendToast(player, "Платные случайные реликварии ограничены в вашем регионе. Используйте Урну Пепла или Мастерскую!", "Paid random Reliquaries are restricted in your region. Use Ash Urns or the Workshop!", "#F28C38")
				elseif res == "NOT_ENOUGH_GOLD" then DataManager.sendToast(player, "Недостаточно золота!", "Not enough Gold!", "#E05A5A")
				elseif res == "NOT_ENOUGH_CRYSTALS" then DataManager.sendToast(player, "Недостаточно кристаллов ❖!", "Not enough Abyss Crystals ❖!", "#E05A5A")
				elseif res == "NOT_ENOUGH_KEYS" then DataManager.sendToast(player, "Недостаточно ключей!", "Not enough Keys!", "#E05A5A") end
				GameEvent:FireClient(player, "ReliquaryResult", { ok = false, reason = tostring(res), reliquaryId = rId })
				return
			end
			DataManager.markDirty(player); DataManager.syncProfileToClient(player)
			GameEvent:FireClient(player, "ReliquaryResult", res)
			task.spawn(DataManager.saveProfile, player)
		elseif act == "CraftSkin" then
			local skinId = tostring(payload.skinId or ""); local sk = SkinRegistry.Get(skinId); if not sk then return end
			if prof.UnlockedSkins[skinId] then DataManager.sendToast(player, "Этот облик уже в вашей коллекции!", "You already own this skin!", "#4CC9B0"); return end
			if (prof.RelicDust or 0) < sk.CraftDustCost then DataManager.sendToast(player, "Недостаточно Пыли Реликвий!", "Not enough Relic Dust!", "#E05A5A"); return end
			prof.RelicDust -= sk.CraftDustCost; prof.UnlockedSkins[skinId] = true; prof.EquippedSkins[sk.HeroId] = skinId
			DataManager.markDirty(player); DataManager.syncProfileToClient(player)
			task.spawn(DataManager.saveProfile, player)
			DataManager.sendToast(player, "Скрафчен облик: " .. sk.TitleRU, "Crafted skin: " .. sk.TitleEN, sk.AccentHex)
		elseif act == "EquipSkin" then
			local heroId = GameConfig.resolveHeroId(payload.heroId); local skinId = tostring(payload.skinId or "")
			if skinId == "" or skinId == "default" then
				prof.EquippedSkins[heroId] = nil; DataManager.markDirty(player); DataManager.syncProfileToClient(player)
				task.spawn(DataManager.saveProfile, player)
				DataManager.sendToast(player, "Возвращён базовый облик Стража.", "Equipped default Warden appearance.", "#9AA5B4"); return
			end
			local sk = SkinRegistry.Get(skinId)
			if not sk or sk.HeroId ~= heroId or not prof.UnlockedSkins[skinId] then DataManager.sendToast(player, "Этот облик ещё не открыт.", "Skin not unlocked yet.", "#E05A5A"); return end
			prof.EquippedSkins[heroId] = skinId; DataManager.markDirty(player); DataManager.syncProfileToClient(player)
			task.spawn(DataManager.saveProfile, player)
			DataManager.sendToast(player, "Надет облик: " .. sk.TitleRU, "Equipped skin: " .. sk.TitleEN, sk.AccentHex)
		end
	end)
	activeLocks[userId] = nil
	if not ok then warn("[ReliquaryService] Error: " .. tostring(err)) end
end

function ReliquaryService.Init(dataMgr: any, policyMgr: any) DataManager = dataMgr; PolicyManager = policyMgr end
return ReliquaryService