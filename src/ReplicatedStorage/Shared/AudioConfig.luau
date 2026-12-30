--!strict
-- Verified free Roblox Creator Store audio assets for CINDER VIGIL (European Dark Gothic OST & Visceral Combat SFX)
local AudioConfig = {}

local STAGE_01_TRACK = {
	asset = "rbxassetid://9044407196", -- APM: Back to the Shadows (Victorian Dark Gothic Strings & Cimbalom)
	volume = 0.30,
	playbackSpeed = 1.0,
	looped = true,
}
local STAGE_02_TRACK = {
	asset = "rbxassetid://9043585893", -- APM: Night Search (b) (Abbey Road Moody Dark Orchestral Tension)
	volume = 0.28,
	playbackSpeed = 1.0,
	looped = true,
}
local STAGE_03_TRACK = {
	asset = "rbxassetid://73256241787367", -- Heart of the Dungeon (Medieval Dark Catacomb Ambient)
	volume = 0.32,
	playbackSpeed = 1.0,
	looped = true,
}
local STAGE_04_TRACK = {
	asset = "rbxassetid://1848159364", -- APM: Darkness On The Edge Of Time (Apocalyptic Cathedral Orchestra)
	volume = 0.32,
	playbackSpeed = 0.98,
	looped = true,
}

AudioConfig.Music = {
	lobby = {
		asset = "rbxassetid://9043586313", -- APM: The Missing (b) (Abbey Road Dark Strings & Solo Cello)
		volume = 0.28,
		playbackSpeed = 1.0,
		looped = true,
	},
	-- Canonical Stage IDs (stage_01..stage_04) + legacy aliases so stage music always transitions cleanly!
	stage_01 = STAGE_01_TRACK,
	forest = STAGE_01_TRACK,
	stage_02 = STAGE_02_TRACK,
	library = STAGE_02_TRACK,
	stage_03 = STAGE_03_TRACK,
	mainframe = STAGE_03_TRACK,
	stage_04 = STAGE_04_TRACK,
	chapel = STAGE_04_TRACK,
	boss = {
		asset = "rbxassetid://1838626031", -- APM: Hell Ride (Intense Gothic Orchestral Boss Battle)
		volume = 0.35,
		playbackSpeed = 1.0,
		looped = true,
	},
	gameover = {
		asset = "rbxassetid://9044559513", -- APM: In Commemoration of a Fallen Lover (Elegiac Strings)
		volume = 0.28,
		playbackSpeed = 1.0,
		looped = false,
	},
}

AudioConfig.SFX = {
	xpPickup = { asset = "rbxassetid://93529351909119", volume = 0.20, cooldown = 0.045 },
	goldPickup = { asset = "rbxassetid://98668934757781", volume = 0.26, cooldown = 0.06 },
	laserZap = { asset = "rbxassetid://5859316293", volume = 0.22, cooldown = 0.07 },
	-- Visceral 3-hit melee combo & steel impacts (verified Creator Store / ProSoundEffects!)
	slash = { asset = "rbxassetid://136133613173391", volume = 0.34, cooldown = 0.085 },
	slash1 = { asset = "rbxassetid://124971777918932", volume = 0.38, cooldown = 0.14 },
	slash2 = { asset = "rbxassetid://136133613173391", volume = 0.40, cooldown = 0.14 },
	slash3 = { asset = "rbxassetid://81493763132371", volume = 0.48, cooldown = 0.18 },
	hitImpact = { asset = "rbxassetid://128332032570037", volume = 0.30, cooldown = 0.085 },
	critImpact = { asset = "rbxassetid://9113225734", volume = 0.44, cooldown = 0.12 },
	dashWhoosh = { asset = "rbxassetid://122522591098602", volume = 0.38, cooldown = 0.14 },
	bellToll = { asset = "rbxassetid://120413506077245", volume = 0.46, cooldown = 0.40 },
	explosion = { asset = "rbxassetid://89770340622391", volume = 0.30, cooldown = 0.09 },
	nuke = { asset = "rbxassetid://126821188393898", volume = 0.50, cooldown = 0.25 },
	lightning = { asset = "rbxassetid://100345690168189", volume = 0.32, cooldown = 0.12 },
	levelUp = { asset = "rbxassetid://72113358333237", volume = 0.45, cooldown = 0.15 },
	chestJackpot = { asset = "rbxassetid://125668431395078", volume = 0.48, cooldown = 0.20 },
	evolution = { asset = "rbxassetid://76947328391909", volume = 0.52, cooldown = 0.25 },
	uiClick = { asset = "rbxassetid://88442833509532", volume = 0.28, cooldown = 0.04 },
	playerHit = { asset = "rbxassetid://130302145957521", volume = 0.40, cooldown = 0.15 },
	bossAlert = { asset = "rbxassetid://77402059079473", volume = 0.48, cooldown = 0.50 },
	heal = { asset = "rbxassetid://79679432766240", volume = 0.38, cooldown = 0.15 },
	spellcast = { asset = "rbxassetid://73645228612113", volume = 0.26, cooldown = 0.10 },
	victory = { asset = "rbxassetid://124020670395643", volume = 0.48, cooldown = 0.30 },
}

AudioConfig.Ambient = {
	waterfall = { asset = "rbxassetid://9120552550", volume = 0.28, looped = true },
	waterfallAqueduct = { asset = "rbxassetid://9120552671", volume = 0.24, looped = true },
}

return AudioConfig
