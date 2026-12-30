--!strict
--!optimize 2
-- AtmosphereController.luau
-- Centralized Stage 2 atmosphere & lighting controller for Cinder Vigil (Option A: Workspace 2.5D Hybrid).
-- Owns:
--   1. Moonlit Gothic Lighting, Atmosphere, ColorCorrectionEffect (AsciiColor), BloomEffect (AsciiBloom, Threshold >= 1.18)
--   2. Hero Lantern Aura (22-stud warm-silver PointLight + borderless 5-ring radial ground illumination)
--   3. Volumetric Moon God Rays (5 pooled 45-deg Beams, Transparency 0.84..0.91 pulse, High only)
--   4. Multi-Layer Water Optics (animated lunar glints, shore foam strips, flickering brazier water reflections)
--   5. Low Ground Mist (pooled drifting mist over water & lowlands) + strictly capped Spores (<= 25) & Embers (<= 15)
--   6. Live Quality Presets (Low / Medium / High) switching on the fly with zero runtime allocations in step().

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Systems = Shared:WaitForChild("Systems")
local AtmospherePalettes = require(Config:WaitForChild("AtmospherePalettes"))
local BridgeRegistry = require(Systems:WaitForChild("BridgeRegistry"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))

local VigilWorld = GameConfig.VigilWorld

local AtmosphereController = {}

export type BrazierPoint = {
	lx: number,
	lz: number,
}

type GodRaySlot = {
	topPart: Part,
	botPart: Part,
	beam: Beam,
	phase: number,
	gridOffX: number,
	gridOffZ: number,
	lastSeqIdx: number,
}

type WaterGlintSlot = {
	part: Part,
	gui: SurfaceGui,
	barA: Frame,
	barB: Frame,
	phase: number,
	speed: number,
	fracX: number,
	laneBias: number,
	inPool: boolean,
}

type ShoreFoamSlot = {
	part: Part,
	gui: SurfaceGui,
	strip: Frame,
	phase: number,
	fracX: number,
	side: number, -- -1 north bank, +1 south bank, 0 moon pool rim
}

type BrazierReflSlot = {
	part: Part,
	gui: SurfaceGui,
	bars: { Frame },
	phase: number,
}

type MistSlot = {
	part: Part,
	gui: SurfaceGui,
	blobs: { Frame },
	phase: number,
	driftSpeed: number,
	offX: number,
	offZ: number,
	riverBias: boolean,
}

local HIDE_CF = CFrame.new(0, -180, 0)
local FLAT_ROT = CFrame.Angles(0, -math.pi * 0.5, 0)
local MOON_POOL_X = VigilWorld.MoonPool.x
local MOON_POOL_Z = VigilWorld.MoonPool.z
local MOON_POOL_RX = VigilWorld.MoonPool.rx
local MOON_POOL_RZ = VigilWorld.MoonPool.rz

local MAX_GOD_RAYS = 5
local MAX_WATER_GLINTS = 16
local MAX_SHORE_FOAM = 12
local MAX_BRAZIER_REFL = 6
local MAX_MIST_SLOTS = 8
local GOD_RAY_SEQ_STEPS = 16

local SPORE_MAX_RATE = 5.0 -- max lifetime 4.8s -> <= 24 simultaneous spores (strictly <= 25)
local EMBER_MAX_RATE = 4.0 -- max lifetime 3.6s -> <= 14.4 simultaneous embers (strictly <= 15)

local rootFolder: Folder? = nil
local graphicsMgr: any = nil

local currentStageId = "stage_01"
local currentQuality: "Low" | "Medium" | "High" = "High"
local userPalette = "cinder"
local userBloomEnabled = true
local userParticleScale = 1.0
local arenaOriginX = 0

local lightSources: { BrazierPoint } = {}
local waterLightCache: { { lx: number, lz: number, wxWater: number, wzWater: number } } = {}

-- Owned world instances
local atmoFieldPart: Part? = nil
local sporeEmitter: ParticleEmitter? = nil
local emberEmitter: ParticleEmitter? = nil
local heroLightPart: Part? = nil
local heroLanternLight: PointLight? = nil
local heroGroundGlowPart: Part? = nil
local heroGroundGlowGui: SurfaceGui? = nil
local heroGroundRings: { Frame } = {}

local godRays: { GodRaySlot } = {}
local godRaySequences: { NumberSequence } = {}
local waterGlints: { WaterGlintSlot } = {}
local shoreFoams: { ShoreFoamSlot } = {}
local brazierRefls: { BrazierReflSlot } = {}
local mistSlots: { MistSlot } = {}

-- Pre-allocated scratch arrays for BulkMoveTo (zero GC churn in step!)
local movePartsScratch: { BasePart } = {}
local moveCFramesScratch: { CFrame } = {}

local animClock = 0
local envAccum = 0
local lastFocusX = 0
local lastFocusZ = 0
local lastHeroX = 0
local lastHeroZ = 0
local initialized = false

-- Blood Moon Shift state (0 = silver gothic moonlight, 1 = full Bloodborne Blood Moon)
local bloodMoonTarget = 0.0
local bloodMoonCurrent = 0.0
local bloodMoonPulseTimer = 0.0
local bloodMoonPulsePeak = 0.90
local bloodMoonApplied = -1.0

local BM_AMBIENT = Color3.fromRGB(98, 38, 52)
local BM_OUTDOOR = Color3.fromRGB(142, 56, 70)
local BM_FOG = Color3.fromRGB(72, 20, 32)
local BM_ATMO_COLOR = Color3.fromRGB(128, 34, 50)
local BM_ATMO_DECAY = Color3.fromRGB(64, 14, 24)
local BM_CC_TINT = Color3.fromRGB(255, 204, 212)
local BM_GOD_RAY = Color3.fromRGB(255, 118, 136)
local BM_MIST = Color3.fromRGB(198, 72, 92)
local BM_WATER_GLINT = Color3.fromRGB(228, 86, 108)
local BM_WATER_BRIGHT = Color3.fromRGB(255, 184, 196)
local BM_LANTERN = Color3.fromRGB(255, 208, 194)
local BM_EMBER_A = Color3.fromRGB(255, 62, 82)
local BM_EMBER_B = Color3.fromRGB(255, 184, 96)

-- Pre-compute 16 feathered NumberSequence steps for God Rays (0.85 <-> 0.91, zero allocations in step)
do
	for i = 1, GOD_RAY_SEQ_STEPS do
		local t = (i - 1) / (GOD_RAY_SEQ_STEPS - 1)
		local mid = 0.85 + t * 0.06 -- strictly 0.85 .. 0.91
		local seq = NumberSequence.new({
			NumberSequenceKeypoint.new(0.00, 1.00),
			NumberSequenceKeypoint.new(0.22, mid),
			NumberSequenceKeypoint.new(0.74, math.min(0.95, mid + 0.025)),
			NumberSequenceKeypoint.new(1.00, 1.00),
		})
		godRaySequences[i] = seq
	end
end

local function makeSilentPart(name: string, size: Vector3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = size
	p.CFrame = HIDE_CF
	p.Parent = parent
	return p
end

local function isNearBridgeX(lx: number, wz: number?): boolean
	-- Generous ±5.6 stud lateral buffer ensures 7.6-stud WaterGlints & 9.4-stud ShoreFoam NEVER poke under bridges!
	if wz ~= nil then
		return BridgeRegistry.IsNearAnyBridgeDeck(lx, wz, currentStageId, 5.6, 2.2)
	end
	for i = 1, #VigilWorld.BridgeXs do
		if math.abs(lx - VigilWorld.BridgeXs[i]) < (VigilWorld.BridgeHalfWidth + 5.8) then
			return true
		end
	end
	return false
end

local function rebuildWaterLightCache()
	table.clear(waterLightCache)
	local pal = AtmospherePalettes.get(currentStageId)
	if not pal.hasWaterOptics then
		return
	end
	for i = 1, #lightSources do
		local b = lightSources[i]
		local rz = VigilWorld.riverZ(b.lx)
		local dRiver = math.abs(b.lz - rz)
		local dPool = math.sqrt((b.lx - MOON_POOL_X) ^ 2 + (b.lz - MOON_POOL_Z) ^ 2)
		if dRiver <= 24 and not isNearBridgeX(b.lx) then
			local biasZ = if b.lz < rz then -2.6 else 2.6
			table.insert(waterLightCache, {
				lx = b.lx,
				lz = b.lz,
				wxWater = arenaOriginX + b.lx,
				wzWater = rz + biasZ,
			})
		elseif dPool <= 22 then
			local dx = b.lx - MOON_POOL_X
			local dz = b.lz - MOON_POOL_Z
			local mag = math.max(0.01, math.sqrt(dx * dx + dz * dz))
			table.insert(waterLightCache, {
				lx = b.lx,
				lz = b.lz,
				wxWater = arenaOriginX + MOON_POOL_X + (dx / mag) * math.min(5.2, mag * 0.45),
				wzWater = MOON_POOL_Z + (dz / mag) * math.min(2.8, mag * 0.45),
			})
		end
	end
end

local function getOrCreateAtmosphere(): Atmosphere
	local existing = Lighting:FindFirstChildOfClass("Atmosphere")
	if existing then
		return existing
	end
	local a = Instance.new("Atmosphere")
	a.Name = "Atmosphere"
	a.Parent = Lighting
	return a
end

local function getOrCreateBloom(): BloomEffect
	local existing = Lighting:FindFirstChild("AsciiBloom")
	if existing and existing:IsA("BloomEffect") then
		return existing
	end
	local b = Instance.new("BloomEffect")
	b.Name = "AsciiBloom"
	b.Parent = Lighting
	return b
end

local function getOrCreateColorCorrection(): ColorCorrectionEffect
	local existing = Lighting:FindFirstChild("AsciiColor")
	if existing and existing:IsA("ColorCorrectionEffect") then
		return existing
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "AsciiColor"
	cc.Parent = Lighting
	return cc
end

local function applyLightingAndPostFX()
	local pal = AtmospherePalettes.get(currentStageId)
	local preset = AtmospherePalettes.getPreset(currentQuality)
	local bm = math.clamp(bloodMoonCurrent, 0, 1)
	bloodMoonApplied = bm

	-- Core Lighting: keep scene bright and readable across ALL presets (including Low!), blending cleanly into Blood Moon
	Lighting.GlobalShadows = preset.globalShadows
	Lighting.ClockTime = pal.clockTime
	Lighting.GeographicLatitude = pal.geographicLatitude
	Lighting.Brightness = pal.brightness + bm * 0.12
	Lighting.ExposureCompensation = pal.exposureCompensation + bm * 0.04
	Lighting.EnvironmentDiffuseScale = pal.envDiffuseScale
	Lighting.EnvironmentSpecularScale = pal.envSpecularScale
	Lighting.Ambient = pal.ambient:Lerp(BM_AMBIENT, bm * 0.76)
	Lighting.OutdoorAmbient = pal.outdoorAmbient:Lerp(BM_OUTDOOR, bm * 0.72)
	Lighting.FogColor = pal.fogColor:Lerp(BM_FOG, bm * 0.80)
	Lighting.FogStart = pal.fogStart
	Lighting.FogEnd = pal.fogEnd

	-- Atmosphere haze (scaled smoothly by quality preset, disabled on Low for max FPS)
	local atmo = getOrCreateAtmosphere()
	atmo.Density = (pal.atmoDensity + bm * 0.045) * preset.atmosphereDensityMul
	atmo.Offset = pal.atmoOffset
	atmo.Color = pal.atmoColor:Lerp(BM_ATMO_COLOR, bm * 0.76)
	atmo.Decay = pal.atmoDecay:Lerp(BM_ATMO_DECAY, bm * 0.78)
	atmo.Glare = (pal.atmoGlare + bm * 0.24) * preset.atmosphereGlareMul
	atmo.Haze = (pal.atmoHaze + bm * 0.35) * preset.atmosphereHazeMul

	-- BloomEffect: Threshold strictly >= 1.18 so UI text, damage numbers & grass stay razor-sharp
	local bloom = getOrCreateBloom()
	local allowBloom = userBloomEnabled and preset.bloomEnabled
	bloom.Enabled = allowBloom
	bloom.Threshold = math.max(AtmospherePalettes.BLOOM_THRESHOLD, pal.bloomThreshold)
	if currentQuality == "Medium" then
		bloom.Intensity = pal.bloomIntensityMed + bm * 0.12
		bloom.Size = preset.bloomSize
	else
		bloom.Intensity = pal.bloomIntensityHigh + bm * 0.18
		bloom.Size = pal.bloomSize
	end

	-- Keep legacy Studio effects disabled so nothing fights AsciiBloom / GodRays
	local defBloom = Lighting:FindFirstChild("Bloom")
	if defBloom and defBloom:IsA("BloomEffect") then
		defBloom.Enabled = false
	end
	local sunRays = Lighting:FindFirstChild("SunRays")
	if sunRays and sunRays:IsA("SunRaysEffect") then
		sunRays.Enabled = false
	end

	-- ColorCorrectionEffect: always bright and crisp across Low / Medium / High
	local cc = getOrCreateColorCorrection()
	cc.Enabled = true
	cc.Brightness = pal.ccBrightness
	local baseTint = pal.ccTintColor
	local baseContrast = pal.ccContrast
	local baseSat = pal.ccSaturation
	if userPalette == "matrix" then
		baseTint = Color3.fromRGB(218, 255, 228)
		baseContrast = 0.16
		baseSat = 0.12
	elseif userPalette == "amber" then
		baseTint = Color3.fromRGB(255, 236, 206)
		baseContrast = 0.15
		baseSat = 0.10
	elseif userPalette == "crimson" then
		baseTint = Color3.fromRGB(255, 224, 230)
		baseContrast = 0.17
		baseSat = 0.12
	end
	cc.TintColor = baseTint:Lerp(BM_CC_TINT, bm * 0.80)
	cc.Contrast = baseContrast + bm * 0.06
	cc.Saturation = baseSat + bm * 0.15

	-- Hero Lantern Aura palette sync
	if heroLanternLight then
		heroLanternLight.Color = pal.heroLanternColor:Lerp(BM_LANTERN, bm * 0.48)
		heroLanternLight.Range = pal.heroLanternRange
		heroLanternLight.Brightness = pal.heroLanternBrightness + bm * 0.14
		heroLanternLight.Enabled = true
	end
	for i = 1, #heroGroundRings do
		heroGroundRings[i].BackgroundColor3 = pal.heroGroundGlowColor:Lerp(BM_LANTERN, bm * 0.42)
	end

	-- Volumetric God Rays color & toggle (High only)
	local rayColSeq = ColorSequence.new(pal.godRayColor:Lerp(BM_GOD_RAY, bm * 0.82))
	for i = 1, #godRays do
		local gr = godRays[i]
		gr.beam.Color = rayColSeq
		if not preset.godRaysEnabled then
			gr.beam.Enabled = false
		end
	end

	-- Water Optics colors & preset toggles
	local activeGlints = if pal.hasWaterOptics then preset.waterGlintCount else 0
	for i = 1, #waterGlints do
		local wg = waterGlints[i]
		wg.barA.BackgroundColor3 = pal.waterGlintColor:Lerp(BM_WATER_GLINT, bm * 0.72)
		wg.barB.BackgroundColor3 = pal.waterGlintBrightColor:Lerp(BM_WATER_BRIGHT, bm * 0.68)
		if i > activeGlints then
			wg.gui.Enabled = false
			wg.part.CFrame = HIDE_CF
		end
	end

	local activeFoams = if pal.hasWaterOptics then preset.waterFoamCount else 0
	for i = 1, #shoreFoams do
		local sf = shoreFoams[i]
		sf.strip.BackgroundColor3 = pal.waterFoamColor:Lerp(BM_WATER_BRIGHT, bm * 0.42)
		if i > activeFoams then
			sf.gui.Enabled = false
			sf.part.CFrame = HIDE_CF
		end
	end

	local allowRefl = pal.hasWaterOptics and preset.waterReflectionsEnabled
	for i = 1, #brazierRefls do
		local br = brazierRefls[i]
		for j = 1, #br.bars do
			br.bars[j].BackgroundColor3 = pal.waterReflectionColor
		end
		if not allowRefl then
			br.gui.Enabled = false
			br.part.CFrame = HIDE_CF
		end
	end

	-- Low Ground Mist colors & preset cap
	for i = 1, #mistSlots do
		local ms = mistSlots[i]
		for j = 1, #ms.blobs do
			ms.blobs[j].BackgroundColor3 = pal.mistColor:Lerp(BM_MIST, bm * 0.74)
		end
		if i > preset.mistCount then
			ms.gui.Enabled = false
			ms.part.CFrame = HIDE_CF
		end
	end

	-- Atmospheric Particles (strict caps: spores <= 25, embers <= 15 on screen; userParticleScale already reflects preset 1.0/0.5/0.15)
	local effMul = math.clamp(userParticleScale, 0, 1)
	if sporeEmitter then
		sporeEmitter.Color = ColorSequence.new(pal.sporePrimary:Lerp(BM_EMBER_A, bm * 0.78), pal.sporeSecondary:Lerp(BM_EMBER_B, bm * 0.70))
		local rate = math.min(SPORE_MAX_RATE, pal.sporeRateHigh * effMul)
		sporeEmitter.Rate = rate
		sporeEmitter.Enabled = rate > 0.05
	end
	if emberEmitter then
		emberEmitter.Color = ColorSequence.new(pal.emberPrimary:Lerp(BM_EMBER_A, bm * 0.85), pal.emberSecondary:Lerp(BM_EMBER_B, bm * 0.75))
		local rate = math.min(EMBER_MAX_RATE + bm * 5.2, (pal.emberRateHigh + bm * 4.8) * effMul)
		emberEmitter.Rate = rate
		emberEmitter.Enabled = rate > 0.05
	end
end

local function buildHeroLantern(parent: Folder)
	local lp = makeSilentPart("HeroLanternCarrier", Vector3.new(1, 1, 1), parent)
	lp.CFrame = CFrame.new(-1.6, 6.4, 3.6)

	local pl = Instance.new("PointLight")
	pl.Name = "HeroLanternLight"
	pl.Color = Color3.fromRGB(232, 238, 250)
	pl.Range = 22
	pl.Brightness = 1.85
	pl.Shadows = false
	pl.Enabled = true
	pl.Parent = lp

	-- Soft borderless radial ground illumination (Layer 1.3: Y=0.245, ZOffset=0.03 -> sits over Y=0.22 bridge deck & 0.25 ASCII deck, below shadows 0.29 & ground skills 0.33!)
	local gp = makeSilentPart("HeroLanternGroundAura", Vector3.new(44, 0.06, 44), parent)
	gp.CFrame = CFrame.new(0, 0.245, 0) * FLAT_ROT

	local sg = Instance.new("SurfaceGui")
	sg.Name = "HeroLanternSurface"
	sg.Adornee = gp
	sg.Face = Enum.NormalId.Top
	sg.LightInfluence = 0
	sg.Brightness = 1.22
	sg.ZOffset = 0.03
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(160, 160)
	sg.Parent = gp

	table.clear(heroGroundRings)
	-- 10 ultra-soft concentric feathered discs: each step is only ~1.8% alpha, completely eliminating visible ring edges!
	local ringSpecs = {
		{ scale = 0.98, tr = 0.982 },
		{ scale = 0.90, tr = 0.980 },
		{ scale = 0.82, tr = 0.978 },
		{ scale = 0.74, tr = 0.976 },
		{ scale = 0.65, tr = 0.974 },
		{ scale = 0.56, tr = 0.972 },
		{ scale = 0.47, tr = 0.970 },
		{ scale = 0.38, tr = 0.968 },
		{ scale = 0.29, tr = 0.966 },
		{ scale = 0.20, tr = 0.964 },
	}
	for idx, rs in ipairs(ringSpecs) do
		local rf = Instance.new("Frame")
		rf.Name = "HaloRing_" .. tostring(idx)
		rf.AnchorPoint = Vector2.new(0.5, 0.5)
		rf.Position = UDim2.fromScale(0.5, 0.5)
		rf.Size = UDim2.fromScale(rs.scale, rs.scale)
		rf.BackgroundColor3 = Color3.fromRGB(218, 232, 248)
		rf.BackgroundTransparency = rs.tr
		rf.BorderSizePixel = 0
		rf.Parent = sg
		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(1, 0)
		rc.Parent = rf
		table.insert(heroGroundRings, rf)
	end

	heroLightPart = lp
	heroLanternLight = pl
	heroGroundGlowPart = gp
	heroGroundGlowGui = sg
end

local function buildParticleField(parent: Folder)
	local p = makeSilentPart("AtmosphericField", Vector3.new(96, 9, 74), parent)
	p.CFrame = CFrame.new(0, 6.5, 0)

	-- Luminous blue spores / fireflies (strictly <= 25 simultaneously on screen)
	local spores = Instance.new("ParticleEmitter")
	spores.Name = "LuminousSpores"
	spores.LightEmission = 1
	spores.LightInfluence = 0
	spores.Brightness = 3.2
	spores.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.0),
		NumberSequenceKeypoint.new(0.25, 0.20),
		NumberSequenceKeypoint.new(0.75, 0.16),
		NumberSequenceKeypoint.new(1, 0.0),
	})
	spores.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.20, 0.15),
		NumberSequenceKeypoint.new(0.80, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	spores.Lifetime = NumberRange.new(3.2, 4.8)
	spores.Speed = NumberRange.new(0.5, 1.5)
	spores.SpreadAngle = Vector2.new(180, 180)
	spores.Acceleration = Vector3.new(0.30, 0.14, -0.20)
	spores.Drag = 0.55
	spores.Rate = 4.6
	spores.Parent = p

	-- Warm drifting ash sparks (strictly <= 15 simultaneously on screen)
	local embers = Instance.new("ParticleEmitter")
	embers.Name = "DriftingEmbers"
	embers.LightEmission = 1
	embers.LightInfluence = 0
	embers.Brightness = 3.8
	embers.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.0),
		NumberSequenceKeypoint.new(0.20, 0.18),
		NumberSequenceKeypoint.new(0.80, 0.12),
		NumberSequenceKeypoint.new(1, 0.0),
	})
	embers.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.08),
		NumberSequenceKeypoint.new(0.85, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	embers.Lifetime = NumberRange.new(2.2, 3.6)
	embers.Speed = NumberRange.new(0.9, 2.2)
	embers.SpreadAngle = Vector2.new(60, 60)
	embers.EmissionDirection = Enum.NormalId.Top
	embers.Acceleration = Vector3.new(0.75, -0.35, 0.25)
	embers.Rate = 2.8
	embers.Parent = p

	atmoFieldPart = p
	sporeEmitter = spores
	emberEmitter = embers
end

local function buildGodRays(parent: Folder)
	table.clear(godRays)
	local rayLayouts = {
		{ ox = -24, oz = -16, phase = 0.0 },
		{ ox = 6, oz = -18, phase = 1.3 },
		{ ox = 28, oz = -4, phase = 2.6 },
		{ ox = -14, oz = 16, phase = 3.9 },
		{ ox = 18, oz = 18, phase = 5.1 },
	}
	for i = 1, MAX_GOD_RAYS do
		local lay = rayLayouts[i]
		local topP = makeSilentPart("MoonRayTop_" .. tostring(i), Vector3.new(0.5, 0.5, 0.5), parent)
		local botP = makeSilentPart("MoonRayBot_" .. tostring(i), Vector3.new(0.5, 0.5, 0.5), parent)
		local att0 = Instance.new("Attachment")
		att0.Parent = topP
		local att1 = Instance.new("Attachment")
		att1.Parent = botP

		local beam = Instance.new("Beam")
		beam.Name = "MoonGodRay_" .. tostring(i)
		beam.Attachment0 = att0
		beam.Attachment1 = att1
		beam.FaceCamera = true
		beam.LightEmission = 0.48
		beam.LightInfluence = 0
		beam.Width0 = 4.4
		beam.Width1 = 8.8
		beam.Segments = 1
		beam.Transparency = godRaySequences[8]
		beam.Color = ColorSequence.new(AtmospherePalettes.MOON_RIM_COLOR)
		beam.Enabled = false
		beam.Parent = topP

		table.insert(godRays, {
			topPart = topP,
			botPart = botP,
			beam = beam,
			phase = lay.phase,
			gridOffX = lay.ox,
			gridOffZ = lay.oz,
			lastSeqIdx = 8,
		})
	end
end

local function buildWaterOptics(parent: Folder)
	table.clear(waterGlints)
	table.clear(shoreFoams)
	table.clear(brazierRefls)

	-- Layer 2: Animated horizontal lunar glints & caustics (12 river + 4 Moon Pool)
	-- Note: FLAT_ROT (-90 deg Y) maps Part.Size.Z -> World East-West (X) and Part.Size.X -> World North-South (Z)!
	for i = 1, MAX_WATER_GLINTS do
		local inPool = (i > 12)
		local p = makeSilentPart("WaterGlint_" .. tostring(i), Vector3.new(1.25, 0.04, if inPool then 5.2 else 7.6), parent)
		local sg = Instance.new("SurfaceGui")
		sg.Adornee = p
		sg.Face = Enum.NormalId.Top
		sg.LightInfluence = 0
		sg.Brightness = 1.24
		sg.ZOffset = 0.045
		sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		sg.CanvasSize = Vector2.new(96, 20)
		sg.Enabled = false
		sg.Parent = p

		local barA = Instance.new("Frame")
		barA.AnchorPoint = Vector2.new(0.5, 0.5)
		barA.Position = UDim2.fromScale(0.50, 0.34)
		barA.Size = UDim2.fromScale(0.92, 0.26)
		barA.BackgroundColor3 = Color3.fromRGB(126, 178, 217)
		barA.BackgroundTransparency = 0.42
		barA.BorderSizePixel = 0
		barA.Parent = sg
		local cA = Instance.new("UICorner")
		cA.CornerRadius = UDim.new(1, 0)
		cA.Parent = barA
		local gA = Instance.new("UIGradient")
		gA.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, 0.15),
			NumberSequenceKeypoint.new(0.75, 0.15),
			NumberSequenceKeypoint.new(1, 1),
		})
		gA.Parent = barA

		local barB = Instance.new("Frame")
		barB.AnchorPoint = Vector2.new(0.5, 0.5)
		barB.Position = UDim2.fromScale(0.54, 0.72)
		barB.Size = UDim2.fromScale(0.64, 0.20)
		barB.BackgroundColor3 = Color3.fromRGB(196, 227, 250)
		barB.BackgroundTransparency = 0.36
		barB.BorderSizePixel = 0
		barB.Parent = sg
		local cB = Instance.new("UICorner")
		cB.CornerRadius = UDim.new(1, 0)
		cB.Parent = barB
		local gB = Instance.new("UIGradient")
		gB.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.30, 0.0),
			NumberSequenceKeypoint.new(0.70, 0.0),
			NumberSequenceKeypoint.new(1, 1),
		})
		gB.Parent = barB

		local frac = if inPool then ((i - 13) / 4) else ((i - 1) / 12)
		table.insert(waterGlints, {
			part = p,
			gui = sg,
			barA = barA,
			barB = barB,
			phase = i * 1.17,
			speed = 1.25 + (i % 4) * 0.22,
			fracX = frac,
			laneBias = ((i % 3) - 1) * 2.4,
			inPool = inPool,
		})
	end

	-- Layer 3A: Thin horizontal shoreline foam / ripple strips along banks & Moon Pool rim
	for i = 1, MAX_SHORE_FOAM do
		local side = if i <= 5 then -1 elseif i <= 10 then 1 else 0
		local p = makeSilentPart("ShoreFoam_" .. tostring(i), Vector3.new(0.85, 0.04, if side == 0 then 6.4 else 9.4), parent)
		local sg = Instance.new("SurfaceGui")
		sg.Adornee = p
		sg.Face = Enum.NormalId.Top
		sg.LightInfluence = 0
		sg.Brightness = 1.14
		sg.ZOffset = 0.050
		sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		sg.CanvasSize = Vector2.new(96, 12)
		sg.Enabled = false
		sg.Parent = p

		local strip = Instance.new("Frame")
		strip.AnchorPoint = Vector2.new(0.5, 0.5)
		strip.Position = UDim2.fromScale(0.5, 0.5)
		strip.Size = UDim2.fromScale(0.96, 0.34)
		strip.BackgroundColor3 = Color3.fromRGB(186, 222, 248)
		strip.BackgroundTransparency = 0.52
		strip.BorderSizePixel = 0
		strip.Parent = sg
		local sc = Instance.new("UICorner")
		sc.CornerRadius = UDim.new(1, 0)
		sc.Parent = strip
		local fg = Instance.new("UIGradient")
		fg.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.18, 0.10),
			NumberSequenceKeypoint.new(0.82, 0.10),
			NumberSequenceKeypoint.new(1, 1),
		})
		fg.Parent = strip

		local frac = if side == -1 then ((i - 1) / 5) elseif side == 1 then ((i - 6) / 5) else ((i - 11) / 2)
		table.insert(shoreFoams, {
			part = p,
			gui = sg,
			strip = strip,
			phase = i * 1.43,
			fracX = frac,
			side = side,
		})
	end

	-- Layer 3B: Flickering warm amber reflections from nearby lit braziers on water
	for i = 1, MAX_BRAZIER_REFL do
		local p = makeSilentPart("BrazierWaterRefl_" .. tostring(i), Vector3.new(4.8, 0.04, 6.2), parent)
		local sg = Instance.new("SurfaceGui")
		sg.Adornee = p
		sg.Face = Enum.NormalId.Top
		sg.LightInfluence = 0
		sg.Brightness = 1.32
		sg.ZOffset = 0.055
		sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		sg.CanvasSize = Vector2.new(72, 56)
		sg.Enabled = false
		sg.Parent = p

		local bars: { Frame } = {}
		local barLayouts = {
			{ y = 0.22, w = 0.88, h = 0.14, tr = 0.58 },
			{ y = 0.44, w = 0.70, h = 0.13, tr = 0.62 },
			{ y = 0.66, w = 0.52, h = 0.12, tr = 0.68 },
			{ y = 0.84, w = 0.36, h = 0.10, tr = 0.74 },
		}
		for bIdx, bl in ipairs(barLayouts) do
			local bf = Instance.new("Frame")
			bf.Name = "ReflBar_" .. tostring(bIdx)
			bf.AnchorPoint = Vector2.new(0.5, 0.5)
			bf.Position = UDim2.fromScale(0.5, bl.y)
			bf.Size = UDim2.fromScale(bl.w, bl.h)
			bf.BackgroundColor3 = Color3.fromRGB(255, 174, 86)
			bf.BackgroundTransparency = bl.tr
			bf.BorderSizePixel = 0
			bf.Parent = sg
			local bc = Instance.new("UICorner")
			bc.CornerRadius = UDim.new(1, 0)
			bc.Parent = bf
			local bg = Instance.new("UIGradient")
			bg.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.25, 0.0),
				NumberSequenceKeypoint.new(0.75, 0.0),
				NumberSequenceKeypoint.new(1, 1),
			})
			bg.Parent = bf
			table.insert(bars, bf)
		end

		table.insert(brazierRefls, {
			part = p,
			gui = sg,
			bars = bars,
			phase = i * 1.91,
		})
	end
end

local function buildGroundMist(parent: Folder)
	table.clear(mistSlots)
	local layouts = {
		{ ox = -26, oz = 0, river = true, speed = 1.4 },
		{ ox = 2, oz = 16, river = true, speed = 1.1 },
		{ ox = 28, oz = 0, river = true, speed = 1.5 },
		{ ox = -8, oz = 0, river = true, speed = 1.2 },
		{ ox = -30, oz = -22, river = false, speed = 0.9 },
		{ ox = 26, oz = -20, river = false, speed = 1.0 },
		{ ox = -24, oz = 24, river = false, speed = 1.1 },
		{ ox = 24, oz = 24, river = false, speed = 0.85 },
	}
	for i = 1, MAX_MIST_SLOTS do
		local lay = layouts[i]
		local p = makeSilentPart("LowGroundMist_" .. tostring(i), Vector3.new(13, 0.06, 26), parent)
		local sg = Instance.new("SurfaceGui")
		sg.Adornee = p
		sg.Face = Enum.NormalId.Top
		sg.LightInfluence = 0
		sg.Brightness = 1.04
		sg.ZOffset = 0.040
		sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		sg.CanvasSize = Vector2.new(128, 72)
		sg.Enabled = false
		sg.Parent = p

		local blobs: { Frame } = {}
		local blobSpecs = {
			{ x = 0.50, y = 0.50, w = 0.96, h = 0.86, tr = 0.965 },
			{ x = 0.42, y = 0.48, w = 0.74, h = 0.68, tr = 0.962 },
			{ x = 0.60, y = 0.54, w = 0.68, h = 0.62, tr = 0.962 },
			{ x = 0.50, y = 0.50, w = 0.50, h = 0.46, tr = 0.960 },
		}
		for bIdx, bs in ipairs(blobSpecs) do
			local bf = Instance.new("Frame")
			bf.Name = "MistBlob_" .. tostring(bIdx)
			bf.AnchorPoint = Vector2.new(0.5, 0.5)
			bf.Position = UDim2.fromScale(bs.x, bs.y)
			bf.Size = UDim2.fromScale(bs.w, bs.h)
			bf.BackgroundColor3 = Color3.fromRGB(142, 182, 214)
			bf.BackgroundTransparency = bs.tr
			bf.BorderSizePixel = 0
			bf.Parent = sg
			local bc = Instance.new("UICorner")
			bc.CornerRadius = UDim.new(1, 0)
			bc.Parent = bf
			local mg = Instance.new("UIGradient")
			mg.Rotation = (bIdx * 37) % 180
			mg.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0.0, 1.0),
				NumberSequenceKeypoint.new(0.30, 0.05),
				NumberSequenceKeypoint.new(0.70, 0.05),
				NumberSequenceKeypoint.new(1.0, 1.0),
			})
			mg.Parent = bf
			table.insert(blobs, bf)
		end

		table.insert(mistSlots, {
			part = p,
			gui = sg,
			blobs = blobs,
			phase = i * 0.97,
			driftSpeed = lay.speed,
			offX = lay.ox,
			offZ = lay.oz,
			riverBias = lay.river,
		})
	end
end

local function clearOwnedInstances()
	if atmoFieldPart then atmoFieldPart:Destroy(); atmoFieldPart = nil end
	sporeEmitter = nil
	emberEmitter = nil
	if heroLightPart then heroLightPart:Destroy(); heroLightPart = nil end
	heroLanternLight = nil
	if heroGroundGlowPart then heroGroundGlowPart:Destroy(); heroGroundGlowPart = nil end
	heroGroundGlowGui = nil
	table.clear(heroGroundRings)

	for i = 1, #godRays do
		godRays[i].topPart:Destroy()
		godRays[i].botPart:Destroy()
	end
	table.clear(godRays)

	for i = 1, #waterGlints do
		waterGlints[i].part:Destroy()
	end
	table.clear(waterGlints)

	for i = 1, #shoreFoams do
		shoreFoams[i].part:Destroy()
	end
	table.clear(shoreFoams)

	for i = 1, #brazierRefls do
		brazierRefls[i].part:Destroy()
	end
	table.clear(brazierRefls)

	for i = 1, #mistSlots do
		mistSlots[i].part:Destroy()
	end
	table.clear(mistSlots)
end

function AtmosphereController.init(parentFolder: Folder, graphicsManager: any)
	clearOwnedInstances()
	rootFolder = parentFolder
	graphicsMgr = graphicsManager

	-- Sync initial flags from GraphicsManager if already initialized
	if graphicsMgr and graphicsMgr.getSettings then
		local st = graphicsMgr.getSettings()
		if st then
			currentQuality = AtmospherePalettes.normalizeQuality(st.quality)
			userPalette = st.palette or "cinder"
			userBloomEnabled = (st.bloom ~= false)
			userParticleScale = if type(st.particleScale) == "number" then st.particleScale else 1.0
		end
	end

	buildHeroLantern(parentFolder)
	buildParticleField(parentFolder)
	buildGodRays(parentFolder)
	buildWaterOptics(parentFolder)
	buildGroundMist(parentFolder)

	initialized = true
	applyLightingAndPostFX()
end

function AtmosphereController.applyBiome(stageId: string, originX: number?, braziers: { BrazierPoint }?)
	currentStageId = stageId or "stage_01"
	bloodMoonTarget = 0.0
	bloodMoonCurrent = 0.0
	bloodMoonPulseTimer = 0.0
	bloodMoonApplied = -1.0
	if originX ~= nil then
		arenaOriginX = originX
	end
	if braziers then
		lightSources = braziers
		rebuildWaterLightCache()
	end
	applyLightingAndPostFX()
	-- Immediately snap spatial atmosphere layers on stage transition
	envAccum = 1.0
	if initialized then
		AtmosphereController.step(0.016, lastFocusX, lastFocusZ, lastHeroX, lastHeroZ)
	end
end

function AtmosphereController.setBloodMoon(intensity: number)
	bloodMoonTarget = math.clamp(intensity or 0, 0, 1)
end

function AtmosphereController.triggerBloodMoonPulse(durationSec: number, intensity: number?)
	bloodMoonPulseTimer = math.max(bloodMoonPulseTimer, math.max(0.5, durationSec or 16))
	bloodMoonPulsePeak = math.clamp(intensity or 0.90, 0.2, 1.0)
end

function AtmosphereController.getBloodMoonIntensity(): number
	return bloodMoonCurrent
end

function AtmosphereController.setLightSources(braziers: { BrazierPoint })
	lightSources = braziers or {}
	rebuildWaterLightCache()
end

function AtmosphereController.setQuality(quality: string)
	local norm = AtmospherePalettes.normalizeQuality(quality)
	currentQuality = norm
	applyLightingAndPostFX()
	envAccum = 1.0
end

function AtmosphereController.getQuality(): "Low" | "Medium" | "High"
	return currentQuality
end

function AtmosphereController.syncFromGraphicsSettings(st: any)
	if type(st) ~= "table" then
		return
	end
	currentQuality = AtmospherePalettes.normalizeQuality(st.quality)
	userPalette = if type(st.palette) == "string" then st.palette else "cinder"
	userBloomEnabled = (st.bloom ~= false)
	userParticleScale = if type(st.particleScale) == "number" then math.clamp(st.particleScale, 0, 1) else 1.0
	applyLightingAndPostFX()
	envAccum = 1.0
end

function AtmosphereController.step(dt: number, focusX: number, focusZ: number, heroX: number, heroZ: number)
	if not initialized then
		return
	end
	local safeDt = math.clamp(dt or 0.016, 0.001, 0.15)
	animClock += safeDt
	lastFocusX = focusX
	lastFocusZ = focusZ
	lastHeroX = heroX
	lastHeroZ = heroZ

	if bloodMoonPulseTimer > 0 then
		bloodMoonPulseTimer = math.max(0, bloodMoonPulseTimer - safeDt)
	end
	local desiredBM = math.max(bloodMoonTarget, if bloodMoonPulseTimer > 0 then bloodMoonPulsePeak else 0.0)
	if math.abs(desiredBM - bloodMoonCurrent) > 0.002 then
		bloodMoonCurrent += (desiredBM - bloodMoonCurrent) * math.min(1, safeDt * 1.35)
		if math.abs(desiredBM - bloodMoonCurrent) <= 0.004 then
			bloodMoonCurrent = desiredBM
		end
	end
	if math.abs(bloodMoonCurrent - bloodMoonApplied) >= 0.015 or (bloodMoonCurrent == desiredBM and bloodMoonApplied ~= desiredBM) then
		applyLightingAndPostFX()
	end

	table.clear(movePartsScratch)
	table.clear(moveCFramesScratch)
	local moveCount = 0

	local function pushMove(part: BasePart, cf: CFrame)
		moveCount += 1
		movePartsScratch[moveCount] = part
		moveCFramesScratch[moveCount] = cf
	end

	-- 1. Hero Lantern Aura & Atmospheric Particle Field (60 FPS smooth tracking; lifted gently when crossing elevated 3D bridges!)
	local heroBridgeLift = BridgeRegistry.GetBridgeLiftXY(heroX - arenaOriginX, heroZ, currentStageId)
	if heroLightPart then
		pushMove(heroLightPart, CFrame.new(heroX - 2.4, 12.2 + heroBridgeLift, heroZ + 5.2))
	end
	if heroGroundGlowPart then
		pushMove(heroGroundGlowPart, CFrame.new(heroX, 0.245 + heroBridgeLift, heroZ) * FLAT_ROT)
	end
	if atmoFieldPart then
		pushMove(atmoFieldPart, CFrame.new(focusX, 6.5, focusZ))
	end

	-- Subtle breathing on Hero Lantern light (zero allocation)
	if heroLanternLight then
		local pal = AtmospherePalettes.get(currentStageId)
		heroLanternLight.Brightness = pal.heroLanternBrightness * (0.97 + 0.03 * math.sin(animClock * 2.4))
	end

	-- Throttle spatial atmosphere elements (God Rays, Water Optics, Ground Mist) to ~30 Hz (0.033s)
	envAccum += safeDt
	if envAccum >= 0.033 then
		envAccum = 0
		local pal = AtmospherePalettes.get(currentStageId)
		local preset = AtmospherePalettes.getPreset(currentQuality)
		local localFocusX = focusX - arenaOriginX

		-- 2. Volumetric Moon God Rays (High only, 45-deg top-left shafts anchored to world cells)
		if preset.godRaysEnabled then
			local cellX = math.floor(focusX / 52) * 52
			local cellZ = math.floor(focusZ / 48) * 48
			for i = 1, #godRays do
				local gr = godRays[i]
				local wx = cellX + gr.gridOffX + math.sin(animClock * 0.18 + gr.phase) * 1.4
				local wz = cellZ + gr.gridOffZ + math.cos(animClock * 0.15 + gr.phase) * 1.0
				-- Keep rays cleanly within visible clearing around camera
				local dx = wx - focusX
				local dz = wz - focusZ
				if dx > 42 then wx -= 52 elseif dx < -42 then wx += 52 end
				if dz > 36 then wz -= 48 elseif dz < -36 then wz += 48 end

				-- Top-left 45 deg moon vector (-0.707, -0.707) -> beam descends toward (+X, +Z)
				pushMove(gr.topPart, CFrame.new(wx - 20, 32, wz - 20))
				pushMove(gr.botPart, CFrame.new(wx + 2, 0.1, wz + 2))
				if not gr.beam.Enabled then
					gr.beam.Enabled = true
				end
				local pulse01 = math.sin(animClock * 0.55 + gr.phase) * 0.5 + 0.5
				local seqIdx = math.clamp(math.floor(pulse01 * (GOD_RAY_SEQ_STEPS - 1) + 0.5) + 1, 1, GOD_RAY_SEQ_STEPS)
				if seqIdx ~= gr.lastSeqIdx then
					gr.lastSeqIdx = seqIdx
					gr.beam.Transparency = godRaySequences[seqIdx]
				end
			end
		end

		-- 3. Multi-Layer Water Optics (Reedwater River + Moon Pool)
		if pal.hasWaterOptics then
			-- 3A. Animated Lunar Glints & Caustics
			local glintCap = preset.waterGlintCount
			if glintCap > 0 then
				local spanMinX = localFocusX - 48
				local spanW = 96
				for i = 1, glintCap do
					local wg = waterGlints[i]
					local lx: number
					local wz: number
					local visible = true
					if wg.inPool then
						local ang = wg.fracX * math.pi * 2 + animClock * 0.12
						lx = MOON_POOL_X + math.cos(ang) * 5.2 + math.sin(animClock * wg.speed + wg.phase) * 1.2
						wz = MOON_POOL_Z + math.sin(ang) * 2.6
						if math.abs(arenaOriginX + lx - focusX) > 58 or math.abs(wz - focusZ) > 46 then
							visible = false
						end
					else
						local scroll = ((wg.fracX + animClock * 0.012) % 1.0)
						lx = spanMinX + scroll * spanW
						local rz = VigilWorld.riverZ(lx)
						wz = rz + wg.laneBias + math.sin(animClock * wg.speed + wg.phase) * 0.55
						if isNearBridgeX(lx) or math.abs(wz - focusZ) > 46 then
							visible = false
						end
					end

					if visible then
						pushMove(wg.part, CFrame.new(arenaOriginX + lx, 0.115, wz) * FLAT_ROT)
						if not wg.gui.Enabled then wg.gui.Enabled = true end
						local shimmer = math.sin(animClock * wg.speed * 1.6 + wg.phase) * 0.5 + 0.5
						wg.barA.BackgroundTransparency = 0.36 + shimmer * 0.36
						wg.barB.BackgroundTransparency = 0.28 + (1.0 - shimmer) * 0.44
					else
						if wg.gui.Enabled then
							wg.gui.Enabled = false
							pushMove(wg.part, HIDE_CF)
						end
					end
				end
			end

			-- 3B. Shoreline Foam & Ripple Strips
			local foamCap = preset.waterFoamCount
			if foamCap > 0 then
				local spanMinX = localFocusX - 46
				local spanW = 92
				for i = 1, foamCap do
					local sf = shoreFoams[i]
					local lx: number
					local wz: number
					local visible = true
					if sf.side == 0 then
						local poolSide = if sf.fracX < 0.5 then -1 else 1
						lx = MOON_POOL_X + math.sin(animClock * 0.45 + sf.phase) * 2.2
						wz = MOON_POOL_Z + poolSide * (MOON_POOL_RZ - 0.35 + math.sin(animClock * 1.3 + sf.phase) * 0.20)
						if math.abs(arenaOriginX + lx - focusX) > 56 or math.abs(wz - focusZ) > 44 then
							visible = false
						end
					else
						lx = spanMinX + (sf.fracX + 0.10) * spanW
						local rz = VigilWorld.riverZ(lx)
						local lap = math.sin(animClock * 1.45 + sf.phase) * 0.24
						wz = rz + sf.side * (6.75 + lap)
						if isNearBridgeX(lx) or math.abs(wz - focusZ) > 46 then
							visible = false
						end
					end

					if visible then
						pushMove(sf.part, CFrame.new(arenaOriginX + lx, 0.118, wz) * FLAT_ROT)
						if not sf.gui.Enabled then sf.gui.Enabled = true end
						local breath = math.sin(animClock * 1.45 + sf.phase) * 0.5 + 0.5
						sf.strip.BackgroundTransparency = 0.46 + breath * 0.28
					else
						if sf.gui.Enabled then
							sf.gui.Enabled = false
							pushMove(sf.part, HIDE_CF)
						end
					end
				end
			end

			-- 3C. Warm Flickering Brazier Reflections on Water (High only)
			if preset.waterReflectionsEnabled then
				local used = 0
				for i = 1, #waterLightCache do
					if used >= MAX_BRAZIER_REFL then
						break
					end
					local wl = waterLightCache[i]
					if math.abs(wl.wxWater - focusX) <= 56 and math.abs(wl.wzWater - focusZ) <= 44 then
						used += 1
						local slot = brazierRefls[used]
						local jitterX = math.sin(animClock * 4.8 + slot.phase) * 0.32
						pushMove(slot.part, CFrame.new(wl.wxWater + jitterX, 0.120, wl.wzWater) * FLAT_ROT)
						if not slot.gui.Enabled then slot.gui.Enabled = true end
						local fl = math.sin(animClock * 6.4 + slot.phase) * 0.5 + 0.5
						for bIdx = 1, #slot.bars do
							slot.bars[bIdx].BackgroundTransparency = 0.52 + bIdx * 0.06 + fl * 0.14
						end
					end
				end
				for i = used + 1, MAX_BRAZIER_REFL do
					local slot = brazierRefls[i]
					if slot.gui.Enabled then
						slot.gui.Enabled = false
						pushMove(slot.part, HIDE_CF)
					end
				end
			end
		end

		-- 4. Low Ground Mist (High: 8, Medium: 4, Low: 0)
		local mistCap = preset.mistCount
		if mistCap > 0 then
			for i = 1, mistCap do
				local ms = mistSlots[i]
				local driftX = ((animClock * ms.driftSpeed + ms.phase * 14) % 96) - 48
				local wx: number
				local wz: number
				if ms.riverBias and pal.hasWaterOptics then
					local lx = localFocusX + driftX
					wx = arenaOriginX + lx
					wz = VigilWorld.riverZ(lx) + math.sin(animClock * 0.35 + ms.phase) * 3.8
				else
					wx = focusX + ((ms.offX + animClock * ms.driftSpeed * 1.4 + 48) % 96) - 48
					wz = focusZ + ms.offZ + math.sin(animClock * 0.28 + ms.phase) * 3.0
				end
				pushMove(ms.part, CFrame.new(wx, 0.180, wz) * FLAT_ROT)
				if not ms.gui.Enabled then ms.gui.Enabled = true end
				local pulse = math.sin(animClock * 0.65 + ms.phase) * 0.012
				for bIdx = 1, #ms.blobs do
					ms.blobs[bIdx].BackgroundTransparency = math.clamp(0.958 + pulse + (bIdx - 1) * 0.004, 0.94, 0.985)
				end
			end
		end
	end

	if moveCount > 0 then
		-- Truncate any stale tail entries beyond moveCount? No, table.clear was called above, so #movePartsScratch == moveCount!
		workspace:BulkMoveTo(movePartsScratch, moveCFramesScratch, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function AtmosphereController.cleanup()
	clearOwnedInstances()
	initialized = false
end

function AtmosphereController.getDiagnostics(): { [string]: any }
	local preset = AtmospherePalettes.getPreset(currentQuality)
	local bloom = Lighting:FindFirstChild("AsciiBloom")
	local cc = Lighting:FindFirstChild("AsciiColor")
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	local activeRays = 0
	for i = 1, #godRays do
		if godRays[i].beam.Enabled then activeRays += 1 end
	end
	local activeGlints = 0
	for i = 1, #waterGlints do
		if waterGlints[i].gui.Enabled then activeGlints += 1 end
	end
	local activeMist = 0
	for i = 1, #mistSlots do
		if mistSlots[i].gui.Enabled then activeMist += 1 end
	end
	return {
		stageId = currentStageId,
		quality = currentQuality,
		globalShadows = Lighting.GlobalShadows,
		lightingBrightness = Lighting.Brightness,
		exposureCompensation = Lighting.ExposureCompensation,
		bloomEnabled = if bloom and bloom:IsA("BloomEffect") then bloom.Enabled else false,
		bloomThreshold = if bloom and bloom:IsA("BloomEffect") then bloom.Threshold else 0,
		bloomIntensity = if bloom and bloom:IsA("BloomEffect") then bloom.Intensity else 0,
		ccBrightness = if cc and cc:IsA("ColorCorrectionEffect") then cc.Brightness else 0,
		atmoDensity = if atmo then atmo.Density else 0,
		godRaysEnabled = preset.godRaysEnabled,
		activeGodRays = activeRays,
		activeWaterGlints = activeGlints,
		activeMist = activeMist,
		sporeRate = if sporeEmitter then sporeEmitter.Rate else 0,
		emberRate = if emberEmitter then emberEmitter.Rate else 0,
		heroLanternRange = if heroLanternLight then heroLanternLight.Range else 0,
	}
end

return AtmosphereController
