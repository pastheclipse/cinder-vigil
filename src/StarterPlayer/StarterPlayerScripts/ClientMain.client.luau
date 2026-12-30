--!strict
-- ClientMain: Client entry point wiring GraphicsManager, AudioManager, AsciiWorldRenderer,
-- HudController & Cinder Vigil Active Controls

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

-- Hide unused default Roblox Health & Backpack bars so custom Gothic HUD stays spotless on Desktop & Mobile!
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
end)

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local PlayerInput = Remotes:WaitForChild("PlayerInput") :: UnreliableRemoteEvent
local GameEvent = Remotes:WaitForChild("GameEvent") :: RemoteEvent

local GraphicsManager = require(script.Parent:WaitForChild("GraphicsManager"))
local AudioManager = require(script.Parent:WaitForChild("AudioManager"))
local AsciiWorldRenderer = require(script.Parent:WaitForChild("AsciiWorldRenderer"))
local HudController = require(script.Parent:WaitForChild("HudController"))
local SpriteSheetAnimator = require(script.Parent:WaitForChild("Render"):WaitForChild("SpriteSheetAnimator"))
local UIFolder = script.Parent:WaitForChild("UI")
local TitleScreenUI = require(UIFolder:WaitForChild("TitleScreenUI"))
local DistrictLoreCardUI = require(UIFolder:WaitForChild("DistrictLoreCardUI"))
local BossAndDefeatBannerUI = require(UIFolder:WaitForChild("BossAndDefeatBannerUI"))

local inputAccum = 0
local lastAimX, lastAimZ = 1, 0
local lastFocusX, lastFocusZ = 0, 0
local syncedDashCd = 0
local syncedDashMax = 4.0
local syncedSlashCd = 0
local syncedSlashMax = 3.0
local syncedNextStep = 1
local lastCdSyncClock = 0

local function sampleMoveInput(): (number, number)
	local mx, mz = 0, 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then mz -= 1 end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then mz += 1 end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then mx -= 1 end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then mx += 1 end
	local tx, tz = HudController.getTouchMoveVector()
	if math.abs(tx) > 0.05 or math.abs(tz) > 0.05 then mx = tx; mz = tz end
	local mag = math.sqrt(mx * mx + mz * mz)
	if mag > 1 then mx /= mag; mz /= mag end
	return mx, mz
end

local function computeCursorAim(): (number, number)
	local cam = workspace.CurrentCamera
	if not cam then return lastAimX, lastAimZ end
	local mPos = UserInputService:GetMouseLocation()
	local ray = cam:ViewportPointToRay(mPos.X, mPos.Y)
	if math.abs(ray.Direction.Y) > 0.001 then
		local t = (0.2 - ray.Origin.Y) / ray.Direction.Y
		if t > 0 then
			local hitX = ray.Origin.X + ray.Direction.X * t
			local hitZ = ray.Origin.Z + ray.Direction.Z * t
			local dx = hitX - lastFocusX
			local dz = hitZ - lastFocusZ
			local d = math.sqrt(dx * dx + dz * dz)
			if d > 0.25 then return dx / d, dz / d end
		end
	end
	return lastAimX, lastAimZ
end

local function getPredictedSlashCd(): number
	return math.max(0, syncedSlashCd - (os.clock() - lastCdSyncClock))
end

local function getPredictedDashCd(): number
	return math.max(0, syncedDashCd - (os.clock() - lastCdSyncClock))
end

local function performSlash(useCursorAim: boolean)
	if HudController.isInLobby() or HudController.isModalOpen() then return end
	if getPredictedSlashCd() > 0.04 then
		if HudController.pulseCooldown then HudController.pulseCooldown("slash") end
		return
	end
	local ax, az = lastAimX, lastAimZ
	if useCursorAim then ax, az = computeCursorAim() end
	lastAimX, lastAimZ = ax, az
	local step = math.clamp(syncedNextStep, 1, 3)
	syncedSlashCd = syncedSlashMax
	syncedNextStep = (step % 3) + 1
	lastCdSyncClock = os.clock()
	if HudController.notifyLocalCooldown then
		HudController.notifyLocalCooldown("slash", syncedSlashMax, syncedNextStep)
	end
	AudioManager.playSFX("slash" .. tostring(step), if step == 3 then 0.94 elseif step == 2 then 1.04 else 0.98)
	AsciiWorldRenderer.triggerClientSlashPreview(ax, az, step)
	GameEvent:FireServer("HeroAction", { kind = "Slash", aimX = ax, aimZ = az })
end

local function performDash()
	if HudController.isInLobby() or HudController.isModalOpen() then return end
	if getPredictedDashCd() > 0.04 then
		if HudController.pulseCooldown then HudController.pulseCooldown("dash") end
		return
	end
	local mx, mz = sampleMoveInput()
	if math.abs(mx) < 0.08 and math.abs(mz) < 0.08 then mx, mz = lastAimX, lastAimZ end
	syncedDashCd = syncedDashMax
	lastCdSyncClock = os.clock()
	if HudController.notifyLocalCooldown then
		HudController.notifyLocalCooldown("dash", syncedDashMax, nil)
	end
	AudioManager.playSFX("dashWhoosh")
	GameEvent:FireServer("HeroAction", { kind = "Dash", dirX = mx, dirZ = mz })
end

local function performJump()
	if HudController.isInLobby() or HudController.isModalOpen() then return end
	GameEvent:FireServer("HeroAction", { kind = "Jump" })
end

local function performInteract()
	if HudController.isInLobby() or HudController.isModalOpen() then return end
	GameEvent:FireServer("HeroAction", { kind = "Interact" })
end

GraphicsManager.init(playerGui)
AudioManager.init()
AsciiWorldRenderer.init(GraphicsManager, AudioManager)
HudController.setHeroPortraitProvider(SpriteSheetAnimator.mountPortrait)
HudController.init({
	playerGui = playerGui, gameEvent = GameEvent, graphicsManager = GraphicsManager,
	audioManager = AudioManager, worldRenderer = AsciiWorldRenderer,
	onTouchAction = function(act: string)
		if act == "Slash" then performSlash(false)
		elseif act == "Dash" then performDash()
		elseif act == "Jump" then performJump()
		elseif act == "Interact" then performInteract() end
	end,
})

AudioManager.playMusic("lobby")
BossAndDefeatBannerUI.init(playerGui, AudioManager)
TitleScreenUI.show(playerGui, AudioManager, "RU")

local moveAction: any = nil
local inputFolder = ReplicatedStorage:FindFirstChild("Input")
if inputFolder then
	local ctx = inputFolder:FindFirstChild("GameplayInputContext")
	if ctx then moveAction = ctx:FindFirstChild("Move") end
end

UserInputService.InputChanged:Connect(function(input, gp)
	if gp then return end
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		if not HudController.isModalOpen() then
			local st = GraphicsManager.getSettings()
			GraphicsManager.applySetting("zoom", math.clamp((st.zoom or 72) - input.Position.Z * 6, 24, 96))
		end
	end
end)

UserInputService.InputBegan:Connect(function(input, gp)
	if not gp and input.KeyCode == Enum.KeyCode.C then GraphicsManager.cycleZoom(); return end
	if not HudController.isInLobby() then
		if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.P then
			if not gp then HudController.handleEscapeOrPause() end
			return
		elseif not gp and input.KeyCode == Enum.KeyCode.G then HudController.toggleAtlas(); return
		elseif not gp and input.KeyCode == Enum.KeyCode.Tab then HudController.toggleGrimoire(); return
		elseif not gp and input.KeyCode == Enum.KeyCode.M then HudController.toggleMute(); return end
		if gp or HudController.isModalOpen() then return end
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then performDash()
		elseif input.KeyCode == Enum.KeyCode.J then performJump()
		elseif input.KeyCode == Enum.KeyCode.E then performInteract()
		elseif input.KeyCode == Enum.KeyCode.Space then performSlash(false)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then performSlash(true) end
	end
end)

local currentBossActive = false
local currentStageId = "stage_01"
local bloodMoonAnnounced = false
local defeatBannerShown = false

StateSync.OnClientEvent:Connect(function(snapshot)
	if snapshot and snapshot.hero then
		local h = snapshot.hero
		syncedDashCd = h.dashCd or 0
		syncedDashMax = math.max(0.5, h.dashMax or 4.0)
		syncedSlashCd = h.slashCd or 0
		syncedSlashMax = math.max(0.5, h.slashMax or 3.0)
		syncedNextStep = h.slashNextStep or 1
		lastCdSyncClock = os.clock()
	end
	AsciiWorldRenderer.onStateSync(snapshot)
	HudController.onStateSync(snapshot)
	if snapshot then
		local bossNow = (snapshot.boss ~= nil)
		if bossNow ~= currentBossActive and not HudController.isInLobby() then
			currentBossActive = bossNow
			AudioManager.playMusic(if bossNow then "boss" else currentStageId)
		end
		if snapshot.boss and snapshot.boss.phase == 2 and not bloodMoonAnnounced and not HudController.isInLobby() then
			bloodMoonAnnounced = true
			BossAndDefeatBannerUI.showBloodMoonRises(HudController.getLang())
		elseif not snapshot.boss and AsciiWorldRenderer.getBloodMoonIntensity() < 0.08 then
			bloodMoonAnnounced = false
		end
	end
end)

GameEvent.OnClientEvent:Connect(function(action, payload)
	payload = payload or {}
	if action == "ProfileUpdated" then HudController.onProfileUpdated(payload)
	elseif action == "RunStarted" then
		currentStageId = payload.stageId or "stage_01"
		currentBossActive = false
		bloodMoonAnnounced = false
		defeatBannerShown = false
		syncedDashCd = 0; syncedSlashCd = 0; syncedNextStep = 1; lastCdSyncClock = os.clock()
		AsciiWorldRenderer.setPreviewHero(payload.heroId or "hero_cassian", payload.skinId)
		AsciiWorldRenderer.setArenaOrigin(payload.arenaOriginX or 0, currentStageId, payload.arenaBounds)
		HudController.onRunStarted(payload)
		AudioManager.playMusic(currentStageId)
		DistrictLoreCardUI.show(playerGui, currentStageId, HudController.getLang(), AudioManager)
	elseif action == "BloodMoonPulse" then
		AsciiWorldRenderer.triggerBloodMoonPulse(payload.duration or 18, payload.intensity or 0.92)
		BossAndDefeatBannerUI.showBloodMoonRises(HudController.getLang())
	elseif action == "BossAnnouncement" then
		BossAndDefeatBannerUI.showBossArrival(payload.nameRU, payload.nameEN, payload.milestoneLv, payload.isBloodMoon, HudController.getLang())
		GraphicsManager.triggerShake(0.85)
		GraphicsManager.triggerGlitch(0.24, if payload.isBloodMoon then "#FF3858" else "#E5C07B")
	elseif action == "BossDefeated" then
		BossAndDefeatBannerUI.showBossDefeated(payload.nameRU, payload.nameEN, payload.milestoneLv, HudController.getLang())
		GraphicsManager.triggerShake(0.75)
		GraphicsManager.triggerGlitch(0.22, "#F2CA72")
	elseif action == "WaveBanner" then
		HudController.onWaveBanner(payload)
		if payload.sfx then AudioManager.playSFX(payload.sfx) end
		GraphicsManager.triggerGlitch(0.22, payload.colorHex)
		GraphicsManager.triggerShake(0.55)
	elseif action == "CombatFX" then
		AsciiWorldRenderer.onCombatFX(payload)
		if payload.sfx == "playerHit" then
			AsciiWorldRenderer.onHeroDamaged()
			GraphicsManager.triggerShake(0.9)
			GraphicsManager.triggerGlitch(0.16, "#C65648")
		elseif payload.sfx == "nuke" then
			GraphicsManager.triggerShake(1.6)
			GraphicsManager.triggerGlitch(0.28, "#FFEE44")
		elseif payload.sfx == "xpPickup" then AudioManager.playXpGem() end
	elseif action == "LevelUpChoices" then
		HudController.onLevelUpChoices(payload)
		AudioManager.playSFX("levelUp")
	elseif action == "OpenPOIModal" then
		HudController.onOpenPOIModal(payload)
		AudioManager.playSFX(if payload.kind == "Coffer" then "chestJackpot" else "levelUp")
	elseif action == "ReliquaryResult" then
		HudController.onReliquaryResult(payload)
	elseif action == "LeaderboardData" then
		if HudController.onLeaderboardData then HudController.onLeaderboardData(payload) end
	elseif action == "ChestJackpot" then
		HudController.onChestJackpot(payload)
		AudioManager.playSFX(if payload.hasEvolution then "evolution" else "chestJackpot")
		GraphicsManager.triggerGlitch(0.20, "#FFD700")
	elseif action == "OpenAtlas" then HudController.openAtlas(payload.stationId)
	elseif action == "RunEnded" then
		if payload.finalized then
			AudioManager.playMusic(if payload.victory then "lobby" else "gameover")
			if payload.victory then AudioManager.playSFX("victory") end
		end
		if (not payload.victory) and (not defeatBannerShown) then
			defeatBannerShown = true
			AudioManager.playMusic("gameover")
			BossAndDefeatBannerUI.showDefeat(HudController.getLang(), function()
				HudController.onRunEnded(payload)
			end)
		else
			HudController.onRunEnded(payload)
		end
	elseif action == "Toast" then HudController.showToast(payload.msgRU, payload.msgEN, payload.colorHex) end
end)

RunService.RenderStepped:Connect(function(dt)
	local inLobby = HudController.isInLobby()
	local fx, fz = AsciiWorldRenderer.renderStep(dt)
	lastFocusX, lastFocusZ = fx, fz
	GraphicsManager.updateCamera(dt, fx, fz, inLobby)
	BossAndDefeatBannerUI.updateBloodMoon(if inLobby then 0 else AsciiWorldRenderer.getBloodMoonIntensity(), dt)
	if not inLobby then
		if HudController.tickCooldowns then
			HudController.tickCooldowns(dt)
		end
		inputAccum += dt
		if inputAccum >= 0.04 then
			inputAccum = 0
			local mx, mz = sampleMoveInput()
			if moveAction and math.abs(mx) < 0.05 and math.abs(mz) < 0.05 then
				local ok, state = pcall(function() return moveAction:GetState() end)
				if ok and typeof(state) == "Vector2" and (math.abs(state.X) > 0.05 or math.abs(state.Y) > 0.05) then mx, mz = state.X, -state.Y end
			end
			if math.abs(mx) > 0.1 or math.abs(mz) > 0.1 then
				lastAimX, lastAimZ = mx, mz
				AsciiWorldRenderer.setClientAim(lastAimX, lastAimZ)
			end
			PlayerInput:FireServer(mx, mz, lastAimX, lastAimZ)
		end
	end
end)

GameEvent:FireServer("RequestProfile", {})
print("[CINDER VIGIL] ClientMain initialized.")
