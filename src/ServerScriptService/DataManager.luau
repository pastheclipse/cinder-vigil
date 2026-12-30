--!strict
-- DataManager.luau
-- SchemaVersion = 2 Player Profiles, safe DataStore:UpdateAsync persistence (ZERO blind SetAsync!),
-- automatic v1 -> v2 migration, 90-second autosave loop, BindToClose flush, 50-entry receipt ring buffer,
-- daily login Ash Urn key streak, Sealed Schools (max 2), Skins & Reliquary Pity counters.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local UpgradeAndShopConfig = require(Shared:WaitForChild("UpgradeAndShopConfig"))
local SchoolConfig = require(Config:WaitForChild("SchoolConfig"))
local SkinRegistry = require(Config:WaitForChild("SkinRegistry"))
local UrnProgressService = require(script.Parent:WaitForChild("UrnProgressService"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GameEvent = Remotes:WaitForChild("GameEvent") :: RemoteEvent

local DataManager = {}

export type PityCounters = {
	AshUrnRare: number,
	AshUrnEpic: number,
	GildedEpic: number,
	GildedMythic: number,
	EclipseMythic: number,
}

export type DailyState = {
	LoginStreak: number,
	LastLoginDay: number,
	DailyBossUrnClaimed: boolean,
	WeeklyEclipseKeyClaimed: boolean,
}

export type PlayerProfileV2 = {
	SchemaVersion: number,
	Gold: number,
	Crystals: number,
	RelicDust: number,
	UrnCharge: number,
	Keys: { AshUrn: number, Eclipse: number },
	DailyTrials: any,
	UnlockedHeroes: { [string]: boolean },
	SelectedHero: string,
	UnlockedStages: { [string]: boolean },
	UnlockedSkins: { [string]: boolean },
	EquippedSkins: { [string]: string },
	SealedSchools: { string },
	PityCounters: PityCounters,
	DailyState: DailyState,
	DiscoveredItems: { [string]: boolean },
	ProcessedReceiptIds: { string },
	Stats: {
		TotalKills: number,
		BestTimeSec: number,
		RunsCompleted: number,
		TotalGoldEarned: number,
		EvolutionsDone: number,
	},
	StagesCleared: { [string]: boolean },
	GoldUpgrades: { [string]: number },
	CrystalUpgrades: { [string]: number },
	OwnedPasses: { [string]: boolean },
	ClaimedAchievements: { [string]: boolean },
	EarnedBadges: { [string]: boolean },
	MaxWave: number,
	OnboardingDone: boolean,
	PolicyRestricted: boolean,
	GraphicsQuality: string,
}

local SCHEMA_VERSION = 2
local MAX_RECEIPT_RING = 50
local AUTOSAVE_INTERVAL_SEC = 90
local WRITE_COOLDOWN_SEC = 6.5

local PROFILE_STORE_NAME = "AsciiSurvivors_Profiles_v1"
local LEADERBOARD_STORE_NAME = "AsciiSurvivors_Kills_v1"

local HERO_V1_TO_V2: { [string]: string } = {
	antonio = "hero_cassian",
	imelda = "hero_celeste",
	pasqualina = "hero_aurelia",
	gennaro = "hero_corvin",
	dracul = "hero_dracul",
	architect = "hero_seraph",
}

local STAGE_V1_TO_V2: { [string]: string } = {
	forest = "stage_01",
	library = "stage_02",
	mainframe = "stage_03",
	chapel = "stage_04",
}

local PASS_V1_TO_V2: { [string]: string } = {
	pass_architect = "pass_seraph",
}

local profileStore: GlobalDataStore? = nil
local leaderboardStore: OrderedDataStore? = nil

local profiles: { [number]: PlayerProfileV2 } = {}
local dirtyFlags: { [number]: boolean } = {}
local lastWriteClock: { [number]: number } = {}
local savingNow: { [number]: boolean } = {}
local deferredScheduled: { [number]: boolean } = {}
local dataStoreAvailable = true
local warnedStudioApi = false
local autosaveStarted = false

local function getUtcDayIndex(): number
	return math.floor(os.time() / 86400)
end

local function normalizeGraphicsQuality(raw: any): string
	if type(raw) == "string" then
		local q = string.lower(raw)
		if q == "low" then
			return "Low"
		elseif q == "medium" or q == "med" then
			return "Medium"
		end
	end
	return "High"
end

local function handleDataStoreError(err: any)
	local msg = tostring(err)
	if string.find(msg, "StudioAccessToApisNotAllowed", 1, true)
		or string.find(msg, "API access is not enabled", 1, true)
		or string.find(msg, "Cannot write to DataStore from studio", 1, true)
	then
		dataStoreAvailable = false
		if not warnedStudioApi then
			warnedStudioApi = true
			warn("[DataManager] Доступ к DataStore в Studio отключён — сохранения работают в памяти сессии. Чтобы включить: Game Settings -> Security -> Enable Studio Access to API Services.")
		end
	end
end

local function createDefaultProfileV2(): PlayerProfileV2
	return {
		SchemaVersion = SCHEMA_VERSION,
		Gold = 250,
		Crystals = 40,
		RelicDust = 0,
		UrnCharge = 0,
		Keys = { AshUrn = 1, Eclipse = 0 },
		DailyTrials = UrnProgressService.NormalizeDailyTrials(nil),
		UnlockedHeroes = { hero_cassian = true },
		SelectedHero = "hero_cassian",
		UnlockedStages = { stage_01 = true },
		UnlockedSkins = {},
		EquippedSkins = {},
		SealedSchools = {},
		PityCounters = {
			AshUrnRare = 0,
			AshUrnEpic = 0,
			GildedEpic = 0,
			GildedMythic = 0,
			EclipseMythic = 0,
		},
		DailyState = {
			LoginStreak = 1,
			LastLoginDay = getUtcDayIndex(),
			DailyBossUrnClaimed = false,
			WeeklyEclipseKeyClaimed = false,
		},
		DiscoveredItems = {},
		ProcessedReceiptIds = {},
		Stats = {
			TotalKills = 0,
			BestTimeSec = 0,
			RunsCompleted = 0,
			TotalGoldEarned = 0,
			EvolutionsDone = 0,
		},
		StagesCleared = {},
		GoldUpgrades = {},
		CrystalUpgrades = {},
		OwnedPasses = {},
		ClaimedAchievements = {},
		EarnedBadges = {},
		MaxWave = 1,
		OnboardingDone = false,
		PolicyRestricted = false,
		GraphicsQuality = "High",
	}
end

function DataManager.migrateProfile(raw: any): PlayerProfileV2
	local def = createDefaultProfileV2()
	if type(raw) ~= "table" then
		return def
	end

	local out: PlayerProfileV2 = createDefaultProfileV2()
	local isV1 = (tonumber(raw.SchemaVersion) or 1) < SCHEMA_VERSION

	out.Gold = math.max(0, math.floor(tonumber(raw.Gold or raw.gold) or def.Gold))
	out.Crystals = math.max(0, math.floor(tonumber(raw.Crystals or raw.crystals) or def.Crystals))
	out.RelicDust = math.max(0, math.floor(tonumber(raw.RelicDust) or 0))
	out.UrnCharge = math.clamp(math.floor(tonumber(raw.UrnCharge or raw.urnCharge) or 0), 0, 99)
	out.DailyTrials = UrnProgressService.NormalizeDailyTrials(raw.DailyTrials or raw.dailyTrials)

	if type(raw.Keys) == "table" then
		out.Keys.AshUrn = math.max(0, math.floor(tonumber(raw.Keys.AshUrn) or 0))
		out.Keys.Eclipse = math.max(0, math.floor(tonumber(raw.Keys.Eclipse) or 0))
	elseif isV1 then
		out.Keys.AshUrn = 1
		out.Keys.Eclipse = 0
	end

	local rawHeroes = raw.UnlockedHeroes or raw.unlockedHeroes
	if type(rawHeroes) == "table" then
		for k, v in pairs(rawHeroes) do
			if v == true then
				local mapped = HERO_V1_TO_V2[k] or k
				if GameConfig.Heroes[mapped] then
					out.UnlockedHeroes[mapped] = true
				end
			end
		end
	end
	out.UnlockedHeroes.hero_cassian = true

	local rawSel = raw.SelectedHero or raw.selectedHero
	if type(rawSel) == "string" then
		local mappedSel = HERO_V1_TO_V2[rawSel] or rawSel
		if out.UnlockedHeroes[mappedSel] then
			out.SelectedHero = mappedSel
		end
	end

	local rawStages = raw.UnlockedStages or raw.unlockedStages
	if type(rawStages) == "table" then
		for k, v in pairs(rawStages) do
			if v == true then
				local mapped = STAGE_V1_TO_V2[k] or k
				if GameConfig.Stages[mapped] then
					out.UnlockedStages[mapped] = true
				end
			end
		end
	end
	out.UnlockedStages.stage_01 = true

	local rawCleared = raw.StagesCleared or raw.stagesCleared
	if type(rawCleared) == "table" then
		for k, v in pairs(rawCleared) do
			if v == true then
				local mapped = STAGE_V1_TO_V2[k] or k
				out.StagesCleared[mapped] = true
			end
		end
	end

	if type(raw.UnlockedSkins) == "table" then
		for k, v in pairs(raw.UnlockedSkins) do
			if type(k) == "string" and v == true then
				out.UnlockedSkins[k] = true
			end
		end
	end
	if type(raw.EquippedSkins) == "table" then
		for hId, skinId in pairs(raw.EquippedSkins) do
			if type(hId) == "string" and type(skinId) == "string" and skinId ~= "" and skinId ~= "default" then
				local mappedHero = HERO_V1_TO_V2[hId] or hId
				local sk = SkinRegistry.Get(skinId)
				if sk and sk.HeroId == mappedHero and out.UnlockedSkins[skinId] == true then
					out.EquippedSkins[mappedHero] = skinId
				end
			end
		end
	end

	if type(raw.SealedSchools) == "table" then
		local seen: { [string]: boolean } = {}
		for _, sId in ipairs(raw.SealedSchools) do
			if type(sId) == "string" and SchoolConfig.IsValid(sId) and not seen[sId] then
				seen[sId] = true
				table.insert(out.SealedSchools, sId)
				if #out.SealedSchools >= SchoolConfig.MaxSealedSchools then
					break
				end
			end
		end
	end

	if type(raw.PityCounters) == "table" then
		out.PityCounters.AshUrnRare = math.max(0, math.floor(tonumber(raw.PityCounters.AshUrnRare) or 0))
		out.PityCounters.AshUrnEpic = math.max(0, math.floor(tonumber(raw.PityCounters.AshUrnEpic) or 0))
		out.PityCounters.GildedEpic = math.max(0, math.floor(tonumber(raw.PityCounters.GildedEpic) or 0))
		out.PityCounters.GildedMythic = math.max(0, math.floor(tonumber(raw.PityCounters.GildedMythic) or 0))
		out.PityCounters.EclipseMythic = math.max(0, math.floor(tonumber(raw.PityCounters.EclipseMythic) or 0))
	end

	if type(raw.DailyState) == "table" then
		out.DailyState.LoginStreak = math.max(1, math.floor(tonumber(raw.DailyState.LoginStreak) or 1))
		out.DailyState.LastLoginDay = math.floor(tonumber(raw.DailyState.LastLoginDay) or getUtcDayIndex())
		out.DailyState.DailyBossUrnClaimed = raw.DailyState.DailyBossUrnClaimed == true
		out.DailyState.WeeklyEclipseKeyClaimed = raw.DailyState.WeeklyEclipseKeyClaimed == true
	end

	if type(raw.DiscoveredItems) == "table" then
		for k, v in pairs(raw.DiscoveredItems) do
			if type(k) == "string" and v == true then
				out.DiscoveredItems[k] = true
			end
		end
	end

	if type(raw.ProcessedReceiptIds) == "table" then
		for _, pid in ipairs(raw.ProcessedReceiptIds) do
			if type(pid) == "string" then
				table.insert(out.ProcessedReceiptIds, pid)
			end
		end
	elseif type(raw.processedReceipts) == "table" then
		for pid, ok in pairs(raw.processedReceipts) do
			if ok == true then
				table.insert(out.ProcessedReceiptIds, tostring(pid))
			end
		end
	end
	while #out.ProcessedReceiptIds > MAX_RECEIPT_RING do
		table.remove(out.ProcessedReceiptIds, 1)
	end

	if type(raw.Stats) == "table" then
		out.Stats.TotalKills = math.max(0, math.floor(tonumber(raw.Stats.TotalKills) or 0))
		out.Stats.BestTimeSec = math.max(0, math.floor(tonumber(raw.Stats.BestTimeSec) or 0))
		out.Stats.RunsCompleted = math.max(0, math.floor(tonumber(raw.Stats.RunsCompleted) or 0))
		out.Stats.TotalGoldEarned = math.max(0, math.floor(tonumber(raw.Stats.TotalGoldEarned) or 0))
		out.Stats.EvolutionsDone = math.max(0, math.floor(tonumber(raw.Stats.EvolutionsDone) or 0))
	else
		out.Stats.TotalKills = math.max(0, math.floor(tonumber(raw.totalKills) or 0))
		out.Stats.BestTimeSec = math.max(0, math.floor(tonumber(raw.bestTime) or 0))
		out.Stats.RunsCompleted = 0
		out.Stats.TotalGoldEarned = math.max(0, math.floor(tonumber(raw.totalGoldEarned) or 0))
		out.Stats.EvolutionsDone = math.max(0, math.floor(tonumber(raw.evolutionsDone) or 0))
	end

	local rawGU = raw.GoldUpgrades or raw.goldUpgrades
	if type(rawGU) == "table" then
		for k, v in pairs(rawGU) do
			if type(k) == "string" and type(v) == "number" then
				out.GoldUpgrades[k] = math.max(0, math.floor(v))
			end
		end
	end
	local rawCU = raw.CrystalUpgrades or raw.crystalUpgrades
	if type(rawCU) == "table" then
		for k, v in pairs(rawCU) do
			if type(k) == "string" and type(v) == "number" then
				out.CrystalUpgrades[k] = math.max(0, math.floor(v))
			end
		end
	end
	local rawPasses = raw.OwnedPasses or raw.ownedPasses
	if type(rawPasses) == "table" then
		for k, v in pairs(rawPasses) do
			if v == true then
				local mappedPass = PASS_V1_TO_V2[k] or k
				out.OwnedPasses[mappedPass] = true
			end
		end
	end
	local rawAch = raw.ClaimedAchievements or raw.claimedAchievements
	if type(rawAch) == "table" then
		for k, v in pairs(rawAch) do
			if type(k) == "string" and v == true then
				out.ClaimedAchievements[k] = true
			end
		end
	end

	local rawBadges = raw.EarnedBadges or raw.earnedBadges
	if type(rawBadges) == "table" then
		for k, v in pairs(rawBadges) do
			if type(k) == "string" and v == true then
				out.EarnedBadges[k] = true
			end
		end
	end
	out.MaxWave = math.max(1, math.floor(tonumber(raw.MaxWave or raw.maxWave) or 1))
	out.OnboardingDone = (raw.OnboardingDone == true or raw.onboardingDone == true or (out.Stats.TotalKills >= 120))

	out.PolicyRestricted = (raw.PolicyRestricted == true or raw.policyRestricted == true)
	out.GraphicsQuality = normalizeGraphicsQuality(raw.GraphicsQuality or raw.graphicsQuality)
	out.SchemaVersion = SCHEMA_VERSION
	return out
end

local function updateDailyLogin(prof: PlayerProfileV2): boolean
	local today = getUtcDayIndex()
	local lastDay = prof.DailyState.LastLoginDay or today
	if today <= lastDay then
		return false
	end
	if today == lastDay + 1 then
		prof.DailyState.LoginStreak += 1
	else
		prof.DailyState.LoginStreak = 1
	end
	prof.DailyState.LastLoginDay = today
	prof.DailyState.DailyBossUrnClaimed = false
	if math.floor(today / 7) ~= math.floor(lastDay / 7) then
		prof.DailyState.WeeklyEclipseKeyClaimed = false
	end
	if prof.DailyState.LoginStreak % 3 == 0 then
		prof.Keys.AshUrn += 1
	end
	return true
end

local function ensureLeaderstats(player: Player, prof: PlayerProfileV2)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then
		ls = Instance.new("Folder")
		ls.Name = "leaderstats"
		ls.Parent = player
	end
	local function setInt(name: string, val: number)
		local obj = ls:FindFirstChild(name)
		if not obj then
			obj = Instance.new("IntValue")
			obj.Name = name
			obj.Parent = ls
		end
		(obj :: IntValue).Value = math.floor(val)
	end
	setInt("Kills", prof.Stats.TotalKills)
	setInt("BestTime", prof.Stats.BestTimeSec)
	setInt("Gold", prof.Gold)
end

local function buildClientPayload(prof: PlayerProfileV2): any
	return {
		SchemaVersion = prof.SchemaVersion,
		Gold = math.floor(prof.Gold),
		Crystals = math.floor(prof.Crystals),
		RelicDust = math.floor(prof.RelicDust),
		UrnCharge = math.clamp(math.floor(tonumber(prof.UrnCharge) or 0), 0, 99),
		Keys = { AshUrn = prof.Keys.AshUrn, Eclipse = prof.Keys.Eclipse },
		DailyTrials = prof.DailyTrials,
		UnlockedHeroes = prof.UnlockedHeroes,
		SelectedHero = prof.SelectedHero,
		UnlockedStages = prof.UnlockedStages,
		UnlockedSkins = prof.UnlockedSkins,
		EquippedSkins = prof.EquippedSkins,
		SealedSchools = prof.SealedSchools,
		PityCounters = prof.PityCounters,
		DailyState = prof.DailyState,
		DiscoveredItems = prof.DiscoveredItems,
		Stats = prof.Stats,
		PolicyRestricted = prof.PolicyRestricted == true,
		GraphicsQuality = normalizeGraphicsQuality(prof.GraphicsQuality),

		gold = math.floor(prof.Gold),
		crystals = math.floor(prof.Crystals),
		relicDust = math.floor(prof.RelicDust),
		totalKills = math.floor(prof.Stats.TotalKills),
		bestTime = math.floor(prof.Stats.BestTimeSec),
		totalGoldEarned = math.floor(prof.Stats.TotalGoldEarned),
		evolutionsDone = math.floor(prof.Stats.EvolutionsDone),
		stagesCleared = prof.StagesCleared,
		unlockedHeroes = prof.UnlockedHeroes,
		unlockedStages = prof.UnlockedStages,
		goldUpgrades = prof.GoldUpgrades,
		crystalUpgrades = prof.CrystalUpgrades,
		ownedPasses = prof.OwnedPasses,
		claimedAchievements = prof.ClaimedAchievements,
		earnedBadges = prof.EarnedBadges or {},
		maxWave = math.max(1, math.floor(prof.MaxWave or 1)),
		onboardingDone = prof.OnboardingDone == true,
		policyRestricted = prof.PolicyRestricted == true,
		graphicsQuality = normalizeGraphicsQuality(prof.GraphicsQuality),
	}
end

function DataManager.hasProcessedReceipt(prof: PlayerProfileV2, purchaseId: string): boolean
	for i = 1, #prof.ProcessedReceiptIds do
		if prof.ProcessedReceiptIds[i] == purchaseId then
			return true
		end
	end
	return false
end

function DataManager.recordProcessedReceipt(prof: PlayerProfileV2, purchaseId: string)
	if DataManager.hasProcessedReceipt(prof, purchaseId) then
		return
	end
	table.insert(prof.ProcessedReceiptIds, purchaseId)
	while #prof.ProcessedReceiptIds > MAX_RECEIPT_RING do
		table.remove(prof.ProcessedReceiptIds, 1)
	end
end

function DataManager.init()
	local ok1, ds = pcall(function() return DataStoreService:GetDataStore(PROFILE_STORE_NAME) end)
	if ok1 then profileStore = ds end
	local ok2, ods = pcall(function() return DataStoreService:GetOrderedDataStore(LEADERBOARD_STORE_NAME) end)
	if ok2 then leaderboardStore = ods end

	if not autosaveStarted then
		autosaveStarted = true
		task.spawn(function()
			while true do
				task.wait(AUTOSAVE_INTERVAL_SEC)
				for _, plr in ipairs(Players:GetPlayers()) do
					if dirtyFlags[plr.UserId] then
						DataManager.saveProfile(plr)
					end
				end
			end
		end)
	end
end

function DataManager.loadProfile(player: Player): PlayerProfileV2
	local userId = player.UserId
	if profiles[userId] then return profiles[userId] end
	local loaded: any = nil
	if profileStore and dataStoreAvailable then
		local key = "User_" .. tostring(userId)
		local ok, data = pcall(function() return profileStore:GetAsync(key) end)
		if ok and type(data) == "table" then loaded = data
		elseif not ok then handleDataStoreError(data) end
	end
	local wasMigrated = (type(loaded) == "table" and (tonumber(loaded.SchemaVersion) or 1) < SCHEMA_VERSION)
	local prof = DataManager.migrateProfile(loaded)
	local dailyChanged = updateDailyLogin(prof)
	local trialsChanged = UrnProgressService.EnsureDailyTrials(prof)
	profiles[userId] = prof
	dirtyFlags[userId] = wasMigrated or dailyChanged or trialsChanged
	ensureLeaderstats(player, prof)
	return prof
end

function DataManager.getProfile(player: Player): PlayerProfileV2
	local prof = profiles[player.UserId]
	if not prof then prof = DataManager.loadProfile(player) end
	return prof
end

function DataManager.markDirty(player: Player)
	dirtyFlags[player.UserId] = true
	local prof = profiles[player.UserId]
	if prof then ensureLeaderstats(player, prof) end
end

function DataManager.syncProfileToClient(player: Player)
	local prof = DataManager.getProfile(player)
	ensureLeaderstats(player, prof)
	GameEvent:FireClient(player, "ProfileUpdated", buildClientPayload(prof))
end

function DataManager.sendToast(player: Player, msgRU: string, msgEN: string, colorHex: string?)
	GameEvent:FireClient(player, "Toast", { msgRU = msgRU, msgEN = msgEN, colorHex = colorHex or "#E5C07B" })
end

local function writeUserIdNow(userId: number, waitForCooldown: boolean, forceImmediate: boolean?): boolean
	local prof = profiles[userId]
	if not prof then return false end
	if not dataStoreAvailable then
		dirtyFlags[userId] = false
		return true
	end
	if (not forceImmediate) and (not dirtyFlags[userId]) then return true end
	if savingNow[userId] then
		if waitForCooldown or forceImmediate then
			local waited = 0
			while savingNow[userId] and waited < 5.0 do task.wait(0.1); waited += 0.1 end
		else
			return true
		end
	end
	local now = os.clock()
	local elapsed = now - (lastWriteClock[userId] or -999)
	if (not forceImmediate) and elapsed < WRITE_COOLDOWN_SEC then
		local remain = WRITE_COOLDOWN_SEC - elapsed
		if waitForCooldown then
			task.wait(math.min(remain + 0.1, 6.6))
			if not dirtyFlags[userId] or not profiles[userId] then return true end
		else
			if not deferredScheduled[userId] then
				deferredScheduled[userId] = true
				task.delay(remain + 0.15, function()
					deferredScheduled[userId] = nil
					writeUserIdNow(userId, false, false)
				end)
			end
			return true
		end
	end
	savingNow[userId] = true
	dirtyFlags[userId] = false
	lastWriteClock[userId] = os.clock()
	local writeSucceeded = true

	if profileStore and dataStoreAvailable then
		local key = "User_" .. tostring(userId)
		local ok, err = pcall(function()
			profileStore:UpdateAsync(key, function(oldData)
				-- Preserve ProcessedReceiptIds union on rare rapid server-hop so purchases stay 100% idempotent
				if type(oldData) == "table" and type(oldData.ProcessedReceiptIds) == "table" then
					for _, pid in ipairs(oldData.ProcessedReceiptIds) do
						if type(pid) == "string" then
							DataManager.recordProcessedReceipt(prof, pid)
						end
					end
				end
				return prof, { userId }
			end)
		end)
		if not ok then
			writeSucceeded = false
			dirtyFlags[userId] = true
			handleDataStoreError(err)
			if not dataStoreAvailable then
				writeSucceeded = true
				dirtyFlags[userId] = false
			end
		end
	end
	if leaderboardStore and dataStoreAvailable and prof.Stats.TotalKills >= 0 then
		local ok, err = pcall(function()
			leaderboardStore:UpdateAsync(tostring(userId), function(oldScore)
				local cur = math.floor(prof.Stats.TotalKills)
				if type(oldScore) == "number" and oldScore > cur then return oldScore end
				return cur
			end)
		end)
		if not ok then handleDataStoreError(err) end
	end

	savingNow[userId] = nil
	return writeSucceeded
end

function DataManager.saveProfile(player: Player): boolean
	return writeUserIdNow(player.UserId, false, false)
end

function DataManager.saveProfileImmediate(player: Player): boolean
	dirtyFlags[player.UserId] = true
	return writeUserIdNow(player.UserId, true, true)
end

function DataManager.onPlayerRemoving(player: Player)
	local userId = player.UserId
	writeUserIdNow(userId, true, true)
	profiles[userId] = nil
	dirtyFlags[userId] = nil
	lastWriteClock[userId] = nil
	deferredScheduled[userId] = nil
end

function DataManager.saveAll()
	if not dataStoreAvailable then return end
	local pending = 0
	for userId in pairs(profiles) do
		if dirtyFlags[userId] then
			pending += 1
			task.spawn(function()
				pcall(writeUserIdNow, userId, true, true)
				pending -= 1
			end)
		end
	end
	-- Bounded wait inside Roblox's 30s BindToClose budget
	local deadline = os.clock() + 24.0
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end

function DataManager.handleLobbyAction(player: Player, action: string, payload: any): boolean
	local prof = DataManager.getProfile(player)
	payload = payload or {}

	if action == "SetSelectedHero" then
		local heroId = GameConfig.resolveHeroId(payload.heroId)
		if prof.UnlockedHeroes[heroId] then
			prof.SelectedHero = heroId
			DataManager.markDirty(player)
			DataManager.syncProfileToClient(player)
		end
		return true

	elseif action == "ToggleSealedSchool" then
		local schoolId = payload.schoolId
		if type(schoolId) ~= "string" or not SchoolConfig.IsValid(schoolId) then return true end
		local idx: number? = nil
		for i, s in ipairs(prof.SealedSchools) do
			if s == schoolId then idx = i; break end
		end
		if idx then
			table.remove(prof.SealedSchools, idx)
			DataManager.sendToast(player, "Печать снята со Школы.", "School unsealed.", "#4CC9B0")
		else
			if #prof.SealedSchools >= SchoolConfig.MaxSealedSchools then
				DataManager.sendToast(player, "Можно запечатать не более " .. tostring(SchoolConfig.MaxSealedSchools) .. " Школ!", "You can seal at most " .. tostring(SchoolConfig.MaxSealedSchools) .. " Schools!", "#E05A5A")
				return true
			end
			table.insert(prof.SealedSchools, schoolId)
			DataManager.sendToast(player, "Школа запечатана для будущих забегов.", "School sealed for future runs.", "#E5C07B")
		end
		DataManager.markDirty(player)
		DataManager.syncProfileToClient(player)
		return true

	elseif action == "BuyGoldUpgrade" then
		local id = payload.upgradeId
		local cfg = UpgradeAndShopConfig.GoldUpgrades[id]
		if not cfg then return true end
		local curRank = math.floor(tonumber(prof.GoldUpgrades[id]) or 0)
		if curRank >= cfg.maxRank then DataManager.sendToast(player, "Уже максимальный ранг!", "Already at max rank!", "#E5C07B"); return true end
		local totalRanks = UpgradeAndShopConfig.countTotalGoldRanks(prof.GoldUpgrades)
		local cost = UpgradeAndShopConfig.getGoldUpgradeCost(id, curRank, totalRanks)
		if prof.Gold < cost then DataManager.sendToast(player, "Недостаточно золота!", "Not enough Gold!", "#E05A5A"); return true end
		prof.Gold -= cost
		prof.GoldUpgrades[id] = curRank + 1
		DataManager.markDirty(player)
		DataManager.syncProfileToClient(player)
		DataManager.sendToast(player, "Улучшено: " .. cfg.titleRU, "Upgraded: " .. cfg.titleEN, "#4CC9B0")
		return true

	elseif action == "RefundGoldUpgrades" then
		local refund = UpgradeAndShopConfig.calcTotalGoldSpent(prof.GoldUpgrades)
		if refund <= 0 then DataManager.sendToast(player, "Нечего возвращать.", "Nothing to refund.", "#E5C07B"); return true end
		prof.Gold += refund
		prof.GoldUpgrades = {}
		DataManager.markDirty(player)
		DataManager.syncProfileToClient(player)
		DataManager.sendToast(player, "Сброшено! Возвращено +" .. tostring(refund) .. " G (100%)", "Refunded +" .. tostring(refund) .. " G (100%)", "#E5C07B")
		return true

	elseif action == "BuyCrystalUpgrade" then
		local id = payload.upgradeId
		local cfg = UpgradeAndShopConfig.CrystalUpgrades[id]
		if not cfg then return true end
		local curRank = math.floor(tonumber(prof.CrystalUpgrades[id]) or 0)
		if curRank >= cfg.maxRank then DataManager.sendToast(player, "Уже максимальный ранг!", "Already at max rank!", "#E5C07B"); return true end
		local cost = UpgradeAndShopConfig.getCrystalUpgradeCost(id, curRank)
		if prof.Crystals < cost then DataManager.sendToast(player, "Недостаточно кристаллов ❖!", "Not enough Crystals ❖!", "#E05A5A"); return true end
		prof.Crystals -= cost
		prof.CrystalUpgrades[id] = curRank + 1
		DataManager.markDirty(player)
		DataManager.syncProfileToClient(player)
		DataManager.sendToast(player, "Возвышение: " .. cfg.titleRU, "Ascended: " .. cfg.titleEN, "#B56BFF")
		return true

	elseif action == "UnlockHero" then
		local heroId = GameConfig.resolveHeroId(payload.heroId)
		local hero = GameConfig.Heroes[heroId]
		if not hero or prof.UnlockedHeroes[heroId] then return true end
		if hero.unlockType == "gold" then
			local cost = hero.cost or 0
			if prof.Gold < cost then DataManager.sendToast(player, "Недостаточно золота!", "Not enough Gold!", "#E05A5A"); return true end
			prof.Gold -= cost
			prof.UnlockedHeroes[heroId] = true
			prof.SelectedHero = heroId
			DataManager.markDirty(player)
			DataManager.syncProfileToClient(player)
			DataManager.sendToast(player, "Страж открыт: " .. hero.titleRU, "Warden unlocked: " .. hero.titleEN, "#4CC9B0")
		elseif hero.unlockType == "vip_or_crystal" or hero.unlockType == "pass_or_crystal" then
			if hero.passId and prof.OwnedPasses[hero.passId] then
				prof.UnlockedHeroes[heroId] = true
				prof.SelectedHero = heroId
				DataManager.markDirty(player)
				DataManager.syncProfileToClient(player)
				DataManager.sendToast(player, "Страж открыт по пропуску!", "Warden unlocked via Pass!", "#4CC9B0")
			else
				local cCost = hero.crystalCost or 120
				if prof.Crystals < cCost then DataManager.sendToast(player, "Нужно " .. tostring(cCost) .. " ❖ или пропуск!", "Requires " .. tostring(cCost) .. " ❖ or Pass!", "#E05A5A"); return true end
				prof.Crystals -= cCost
				prof.UnlockedHeroes[heroId] = true
				prof.SelectedHero = heroId
				DataManager.markDirty(player)
				DataManager.syncProfileToClient(player)
				DataManager.sendToast(player, "Страж открыт: " .. hero.titleRU, "Warden unlocked: " .. hero.titleEN, "#B56BFF")
			end
		end
		return true

	elseif action == "UnlockStage" then
		local stageId = GameConfig.resolveStageId(payload.stageId)
		local stage = GameConfig.Stages[stageId]
		if not stage or prof.UnlockedStages[stageId] then return true end
		local cost = stage.unlockGold or 0
		if prof.Gold < cost then DataManager.sendToast(player, "Недостаточно золота!", "Not enough Gold!", "#E05A5A"); return true end
		prof.Gold -= cost
		prof.UnlockedStages[stageId] = true
		DataManager.markDirty(player)
		DataManager.syncProfileToClient(player)
		DataManager.sendToast(player, "Округ открыт: " .. stage.titleRU, "District unlocked: " .. stage.titleEN, "#4BA3FF")
		return true

	elseif action == "CompleteOnboarding" then
		if not prof.OnboardingDone then
			prof.OnboardingDone = true
			DataManager.markDirty(player)
			DataManager.syncProfileToClient(player)
		end
		return true

	elseif action == "SetGraphicsQuality" then
		local q = normalizeGraphicsQuality(payload.quality)
		if prof.GraphicsQuality ~= q then
			prof.GraphicsQuality = q
			DataManager.markDirty(player)
			DataManager.syncProfileToClient(player)
		end
		return true

	elseif action == "ClaimDailyTrial" then
		local trialId = tostring(payload.trialId or "")
		local okClaim, info = UrnProgressService.ClaimTrial(prof, trialId)
		if not okClaim then
			DataManager.sendToast(player, "Испытание ещё не завершено или уже получено.", "Trial not completed or already claimed.", "#E5C07B")
			return true
		end
		DataManager.markDirty(player)
		DataManager.saveProfile(player)
		DataManager.syncProfileToClient(player)
		local keyMsgRU = if info.keysGained > 0 then (" · +" .. tostring(info.keysGained) .. " Ключ Урны!") else ""
		local keyMsgEN = if info.keysGained > 0 then (" · +" .. tostring(info.keysGained) .. " Ash Key!") else ""
		DataManager.sendToast(player, string.format("Испытание выполнено: +%d G · +%d Пепла%s", info.gold, info.urnAdded, keyMsgRU), string.format("Trial claimed: +%d G · +%d Urn Ash%s", info.gold, info.urnAdded, keyMsgEN), "#E5C07B")
		return true

	elseif action == "ClaimDailyTrialsBonus" then
		local okBonus, info = UrnProgressService.ClaimAllTrialsBonus(prof)
		if not okBonus then
			DataManager.sendToast(player, "Выполните все 3 Испытания Дозора, чтобы забрать награду.", "Complete all 3 Watch Trials to claim the bonus.", "#E5C07B")
			return true
		end
		DataManager.markDirty(player)
		DataManager.saveProfile(player)
		DataManager.syncProfileToClient(player)
		DataManager.sendToast(player, string.format("Бонус Дозора: +%d Ключ Урны · +%d ❖!", info.keysGained, info.crystals), string.format("Watch Bonus: +%d Ash Key · +%d ❖!", info.keysGained, info.crystals), "#F5B942")
		return true

	elseif action == "ClaimAchievement" then
		local achId = payload.achId
		local ach = UpgradeAndShopConfig.Achievements[achId]
		if not ach or prof.ClaimedAchievements[achId] then return true end
		local prog = UpgradeAndShopConfig.getAchievementProgress(achId, buildClientPayload(prof))
		if not prog.isComplete then DataManager.sendToast(player, "Условие ещё не выполнено!", "Not completed yet!", "#E5C07B"); return true end
		prof.ClaimedAchievements[achId] = true
		prof.Gold += (ach.rewardGold or 0)
		prof.Stats.TotalGoldEarned += (ach.rewardGold or 0)
		prof.Crystals += (ach.rewardCrystals or 0)
		if ach.rewardUrnKey and ach.rewardUrnKey > 0 then prof.Keys.AshUrn += ach.rewardUrnKey end
		DataManager.markDirty(player)
		DataManager.syncProfileToClient(player)
		DataManager.sendToast(player, "Награда: +" .. tostring(ach.rewardGold) .. " G / +" .. tostring(ach.rewardCrystals) .. " ❖!", "Claimed: +" .. tostring(ach.rewardGold) .. " G / +" .. tostring(ach.rewardCrystals) .. " ❖!", "#E5C07B")
		return true
	end

	return false
end

return DataManager