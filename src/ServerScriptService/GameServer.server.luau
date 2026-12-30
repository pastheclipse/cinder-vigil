--!strict
-- GameServer: Server entry point wiring DataManager, SimulationEngine, MonetizationService & Remotes

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

Players.CharacterAutoLoads = false

local DataManager = require(ServerScriptService:WaitForChild("DataManager"))
local SimulationEngine = require(ServerScriptService:WaitForChild("SimulationEngine"))
local MonetizationService = require(ServerScriptService:WaitForChild("MonetizationService"))
local PolicyManager = require(ServerScriptService:WaitForChild("PolicyManager"))
local ReliquaryService = require(ServerScriptService:WaitForChild("ReliquaryService"))
local LeaderboardService = require(ServerScriptService:WaitForChild("LeaderboardService"))
local BadgeManager = require(ServerScriptService:WaitForChild("BadgeManager"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local GameEvent = Remotes:WaitForChild("GameEvent") :: RemoteEvent
local PlayerInput = Remotes:WaitForChild("PlayerInput") :: UnreliableRemoteEvent

-- Pre-release anti-flood token-bucket rate limiter per player (blocks remote spam exploits!)
local rateBuckets: { [number]: { tokens: number, lastRefill: number } } = {}
local lastStartRunAt: { [number]: number } = {}
local RATE_MAX_TOKENS = 36
local RATE_REFILL_PER_SEC = 28

local function consumeRateToken(userId: number): boolean
	local now = os.clock()
	local b = rateBuckets[userId]
	if not b then
		b = { tokens = RATE_MAX_TOKENS - 1, lastRefill = now }
		rateBuckets[userId] = b
		return true
	end
	local dt = math.max(0, now - b.lastRefill)
	b.lastRefill = now
	b.tokens = math.min(RATE_MAX_TOKENS, b.tokens + dt * RATE_REFILL_PER_SEC)
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

DataManager.init()
LeaderboardService.init()
BadgeManager.init(DataManager)
SimulationEngine.init(DataManager)
MonetizationService.init(DataManager, SimulationEngine)
ReliquaryService.Init(DataManager, PolicyManager)

local function handlePlayerJoined(player: Player)
	DataManager.loadProfile(player)
	local pLoaded = DataManager.getProfile(player)
	if pLoaded and pLoaded.Stats then
		LeaderboardService.recordPlayerStats(player, pLoaded.Stats.BestTimeSec or 0, pLoaded.Stats.TotalKills or 0, pLoaded.MaxWave or 1)
	end
	DataManager.syncProfileToClient(player)
	task.spawn(function()
		MonetizationService.checkPlayerPolicies(player)
	end)
	pcall(function()
		if player.Presence ~= Enum.PlayerPresence.Connected then
			player:GetPropertyChangedSignal("Presence"):Once(function()
				if player.Parent then
					DataManager.syncProfileToClient(player)
				end
			end)
		end
	end)
end

Players.PlayerAdded:Connect(handlePlayerJoined)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(handlePlayerJoined, p)
end

Players.PlayerRemoving:Connect(function(player)
	rateBuckets[player.UserId] = nil
	lastStartRunAt[player.UserId] = nil
	PolicyManager.OnPlayerRemoving(player)
	SimulationEngine.onPlayerRemoving(player)
	DataManager.onPlayerRemoving(player)
end)

PlayerInput.OnServerEvent:Connect(function(player, moveX, moveZ, aimX, aimZ)
	SimulationEngine.onPlayerInput(player, moveX, moveZ, aimX, aimZ)
end)

GameEvent.OnServerEvent:Connect(function(player, action, payload)
	if type(action) ~= "string" or #action > 48 then
		return
	end
	if not consumeRateToken(player.UserId) then
		return
	end
	payload = if type(payload) == "table" then payload else {}

	if action == "RequestProfile" then
		DataManager.syncProfileToClient(player)
	elseif action == "StartRun" then
		local now = os.clock()
		if now - (lastStartRunAt[player.UserId] or 0) < 0.6 then return end
		lastStartRunAt[player.UserId] = now
		SimulationEngine.startRun(player, payload)
	elseif action == "EndRun" then
		SimulationEngine.endRun(player, payload.evacuate == true)
	elseif action == "SelectLevelUp" then
		SimulationEngine.onSelectLevelUp(player, tonumber(payload.index) or 1)
	elseif action == "LevelUpUtility" then
		SimulationEngine.onLevelUpUtility(player, tostring(payload.kind or ""), tonumber(payload.banishIndex))
	elseif action == "UseRevive" then
		SimulationEngine.onUseRevive(player, tostring(payload.source or "free"), false)
	elseif action == "HeroAction" then
		SimulationEngine.onHeroAction(player, tostring(payload.kind or ""), payload)
	elseif action == "POIAction" then
		SimulationEngine.onPOIAction(player, payload)
	elseif action == "ReliquaryAction" then
		ReliquaryService.HandleAction(player, payload)
	elseif action == "GetLeaderboard" then
		local kind = tostring(payload.kind or "time")
		task.spawn(function()
			local rows = LeaderboardService.getBoard(kind)
			if player.Parent then
				GameEvent:FireClient(player, "LeaderboardData", { kind = kind, rows = rows })
			end
		end)
	elseif action == "DonatePurchase" then
		MonetizationService.handleDonatePurchase(player, tostring(payload.skuId or ""), payload.useCrystals == true)
	else
		DataManager.handleLobbyAction(player, action, payload)
	end
end)

RunService.Heartbeat:Connect(function(dt)
	SimulationEngine.step(dt)
end)

game:BindToClose(function()
	DataManager.saveAll()
end)

print("[CINDER VIGIL] GameServer initialized.")
