--!strict
-- AudioManager.luau
-- Modern Roblox Audio API (AudioPlayer -> Wire -> AudioDeviceOutput) sound engine
-- with smooth BGM crossfading, 14-channel pooled SFX cooldown throttling,
-- escalating Vampire-Survivors XP gem combo pitch, and pcall Sound fallback.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local AudioConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AudioConfig"))

local AudioManager = {}

type AudioChannel = {
	instance: Instance,
	isModern: boolean,
	lastAsset: string,
	baseVolume: number,
	fadeVol: number,
	targetVol: number,
}

local SFX_POOL_SIZE = 14
local CROSSFADE_SPEED = 1.8

local initialized = false
local deviceOutput: Instance? = nil
local audioFolder: Folder? = nil

local bgmChannels: { AudioChannel } = {}
local activeBgmSlot = 1
local currentTrackKey: string? = nil

local sfxPool: { AudioChannel } = {}
local sfxRoundRobin = 1
local lastSfxPlayTime: { [string]: number } = {}

local musicVolume = 1.0
local sfxVolume = 1.0

local xpCombo = 0
local lastXpTime = 0

local fadeConn: RBXScriptConnection? = nil

local FIXED_PITCH_SFX: { [string]: boolean } = {
	uiClick = true,
	levelUp = true,
	chestJackpot = true,
	evolution = true,
	bossAlert = true,
	bellToll = true,
	victory = true,
}

local function setChannelAsset(chan: AudioChannel, assetStr: string)
	if chan.lastAsset == assetStr then
		return
	end
	chan.lastAsset = assetStr
	pcall(function()
		if chan.isModern then
			-- Modern AudioPlayer uses .Asset (NEVER .AssetId!)
			(chan.instance :: AudioPlayer).Asset = assetStr
		else
			(chan.instance :: Sound).SoundId = assetStr
		end
	end)
end

local function setChannelLooping(chan: AudioChannel, looped: boolean)
	pcall(function()
		if chan.isModern then
			(chan.instance :: AudioPlayer).Looping = looped
		else
			(chan.instance :: Sound).Looped = looped
		end
	end)
end

local function setChannelVolume(chan: AudioChannel, vol: number)
	local clamped = math.clamp(vol, 0, 2)
	pcall(function()
		if chan.isModern then
			(chan.instance :: AudioPlayer).Volume = clamped
		else
			(chan.instance :: Sound).Volume = clamped
		end
	end)
end

local function setChannelSpeed(chan: AudioChannel, speed: number)
	local clamped = math.clamp(speed, 0.2, 4.0)
	pcall(function()
		if chan.isModern then
			(chan.instance :: AudioPlayer).PlaybackSpeed = clamped
		else
			(chan.instance :: Sound).PlaybackSpeed = clamped
		end
	end)
end

local function isChannelPlaying(chan: AudioChannel): boolean
	local ok, playing = pcall(function()
		if chan.isModern then
			return (chan.instance :: AudioPlayer).IsPlaying
		else
			return (chan.instance :: Sound).IsPlaying
		end
	end)
	return ok and playing == true
end

local function playChannelFromStart(chan: AudioChannel)
	pcall(function()
		if chan.isModern then
			local ap = chan.instance :: AudioPlayer
			ap.TimePosition = 0
			ap:Play()
		else
			local snd = chan.instance :: Sound
			snd.TimePosition = 0
			snd:Play()
		end
	end)
end

local function stopChannel(chan: AudioChannel)
	pcall(function()
		if chan.isModern then
			(chan.instance :: AudioPlayer):Stop()
		else
			(chan.instance :: Sound):Stop()
		end
	end)
end

local function createWiredPlayer(name: string, parent: Instance, looped: boolean): AudioChannel
	local ok, modernChan = pcall(function(): AudioChannel
		if not deviceOutput then
			local existingOut = SoundService:FindFirstChild("AsciiAudioOutput")
			if existingOut and existingOut:IsA("AudioDeviceOutput") then
				deviceOutput = existingOut
			else
				local newOut = Instance.new("AudioDeviceOutput")
				newOut.Name = "AsciiAudioOutput"
				newOut.Parent = SoundService
				deviceOutput = newOut
			end
		end

		local player = Instance.new("AudioPlayer")
		player.Name = name
		player.AutoLoad = true
		player.Looping = looped
		player.Volume = 0
		player.PlaybackSpeed = 1.0
		player.Parent = parent

		local wire = Instance.new("Wire")
		wire.Name = "OutputWire"
		wire.SourceInstance = player
		wire.TargetInstance = deviceOutput
		wire.Parent = player

		return {
			instance = player,
			isModern = true,
			lastAsset = "",
			baseVolume = 0.25,
			fadeVol = 0,
			targetVol = 0,
		}
	end)

	if ok and modernChan then
		return modernChan
	end

	-- Clean fallback to Sound if AudioPlayer is unavailable in an edge environment
	local fallbackSound = Instance.new("Sound")
	fallbackSound.Name = name
	fallbackSound.Looped = looped
	fallbackSound.Volume = 0
	fallbackSound.PlaybackSpeed = 1.0
	fallbackSound.Parent = parent

	return {
		instance = fallbackSound,
		isModern = false,
		lastAsset = "",
		baseVolume = 0.25,
		fadeVol = 0,
		targetVol = 0,
	}
end

local function stepBgmCrossfade(dt: number)
	local step = math.clamp(dt, 0.001, 0.1) * CROSSFADE_SPEED
	for idx = 1, #bgmChannels do
		local chan = bgmChannels[idx]
		local desired = if idx == activeBgmSlot and currentTrackKey ~= nil
			then (chan.baseVolume * musicVolume)
			else 0
		chan.targetVol = desired

		if math.abs(chan.fadeVol - desired) > 0.002 then
			if chan.fadeVol < desired then
				chan.fadeVol = math.min(desired, chan.fadeVol + step * math.max(0.25, desired))
			else
				chan.fadeVol = math.max(0, chan.fadeVol - step * 0.45)
			end
			setChannelVolume(chan, chan.fadeVol)
			if chan.fadeVol <= 0.001 and desired == 0 and isChannelPlaying(chan) then
				stopChannel(chan)
			end
		end
	end
end

function AudioManager.init()
	if initialized then
		return
	end
	initialized = true

	local existingFolder = SoundService:FindFirstChild("AsciiAudioChannels")
	if existingFolder and existingFolder:IsA("Folder") then
		existingFolder:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "AsciiAudioChannels"
	folder.Parent = SoundService
	audioFolder = folder

	bgmChannels[1] = createWiredPlayer("BGM_DeckA", folder, true)
	bgmChannels[2] = createWiredPlayer("BGM_DeckB", folder, true)

	for i = 1, SFX_POOL_SIZE do
		sfxPool[i] = createWiredPlayer("SFX_Channel_" .. tostring(i), folder, false)
	end

	if fadeConn then
		fadeConn:Disconnect()
	end
	fadeConn = RunService.Heartbeat:Connect(stepBgmCrossfade)
end

function AudioManager.playMusic(trackKey: string?)
	if not initialized then
		AudioManager.init()
	end

	if not trackKey or trackKey == "" or trackKey == "stop" or trackKey == "none" then
		currentTrackKey = nil
		return
	end

	local trackCfg = AudioConfig.Music[trackKey]
	if not trackCfg then
		return
	end

	if currentTrackKey == trackKey then
		local curChan = bgmChannels[activeBgmSlot]
		if curChan and isChannelPlaying(curChan) then
			curChan.baseVolume = trackCfg.volume or 0.28
			return
		end
	end

	currentTrackKey = trackKey
	activeBgmSlot = if activeBgmSlot == 1 then 2 else 1
	local nextChan = bgmChannels[activeBgmSlot]
	if not nextChan then
		return
	end

	nextChan.baseVolume = trackCfg.volume or 0.28
	nextChan.fadeVol = 0
	setChannelAsset(nextChan, trackCfg.asset)
	setChannelLooping(nextChan, trackCfg.looped ~= false)
	setChannelSpeed(nextChan, trackCfg.playbackSpeed or 1.0)
	setChannelVolume(nextChan, 0)
	playChannelFromStart(nextChan)
end

local function acquireSfxChannel(assetStr: string): AudioChannel?
	-- First prefer an idle channel that already has this exact asset loaded
	for i = 1, #sfxPool do
		local chan = sfxPool[i]
		if chan.lastAsset == assetStr and not isChannelPlaying(chan) then
			return chan
		end
	end
	-- Next prefer any idle channel
	for i = 1, #sfxPool do
		local chan = sfxPool[i]
		if not isChannelPlaying(chan) then
			return chan
		end
	end
	-- Otherwise steal round-robin channel
	local stolen = sfxPool[sfxRoundRobin]
	sfxRoundRobin = (sfxRoundRobin % #sfxPool) + 1
	return stolen
end

function AudioManager.playSFX(sfxKey: string, pitchOverride: number?)
	if not initialized then
		AudioManager.init()
	end
	if sfxVolume <= 0.001 then
		return
	end

	local cfg = AudioConfig.SFX[sfxKey]
	if not cfg then
		return
	end

	local now = os.clock()
	local prev = lastSfxPlayTime[sfxKey]
	local cooldown = cfg.cooldown or 0.05
	if prev and (now - prev) < cooldown then
		return
	end
	lastSfxPlayTime[sfxKey] = now

	local chan = acquireSfxChannel(cfg.asset)
	if not chan then
		return
	end

	local pitch = pitchOverride
	if not pitch then
		if FIXED_PITCH_SFX[sfxKey] then
			pitch = 1.0
		else
			pitch = 0.96 + math.random() * 0.08
		end
	end

	setChannelAsset(chan, cfg.asset)
	setChannelLooping(chan, false)
	setChannelVolume(chan, (cfg.volume or 0.25) * sfxVolume)
	setChannelSpeed(chan, pitch)
	playChannelFromStart(chan)
end

function AudioManager.playXpGem()
	local now = os.clock()
	if (now - lastXpTime) <= 0.45 then
		xpCombo = math.min(20, xpCombo + 1)
	else
		xpCombo = 0
	end
	lastXpTime = now

	local pitch = 0.95 + math.min(16, xpCombo) * 0.05
	AudioManager.playSFX("xpPickup", pitch)
end

function AudioManager.setMusicVolume(v: number)
	musicVolume = math.clamp(v or 1.0, 0, 1.5)
	local curChan = bgmChannels[activeBgmSlot]
	if curChan and currentTrackKey ~= nil then
		curChan.fadeVol = curChan.baseVolume * musicVolume
		setChannelVolume(curChan, curChan.fadeVol)
	end
end

function AudioManager.setSfxVolume(v: number)
	sfxVolume = math.clamp(v or 1.0, 0, 1.5)
end

function AudioManager.getVolumes(): { music: number, sfx: number }
	return {
		music = musicVolume,
		sfx = sfxVolume,
	}
end

return AudioManager
