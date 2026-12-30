--!strict
--!optimize 2
-- WaterfallSystem.luau
-- Stage 4 Overhaul: 5-Layer Animated European Dark-Gothic Waterfall System (60 FPS + Frustum Culling!)
--   * Automatically builds 1-3 scenic cliff/dam/aqueduct waterfalls on stages with water (stage_01, stage_03)
--   * Layer 1: Two-speed parallax micro-ASCII stream (@ & % Q | 8 : .) — 1.0x bright moon-silver center,
--              0.65x deep slate-blue flanking streams, glowing crest lip break (pre-baked 16-frame cache -> 0 GC!)
--   * Layer 2: Churning 7-FPS plunge-pool foam cap (ASCII + feathered foam clouds)
--   * Layer 3: 4 pooled expanding elliptical ripple rings radiating across lake/river surface
--   * Layer 4: Rising water mist + sparkling spray droplets (quality-scaled) + pulsing moon-blue PointLight (#9CD8FF)
--   * Layer 5: Spatial looped rushing-water audio (max <= 15 st., smooth rolloff to 0 at 55 st., respects SFX volume!)
--   * Zero runtime Instance.new() / :Destroy() in step(); strict Frustum + Distance Culling outside screen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local AudioConfig = require(Shared:WaitForChild("AudioConfig"))

local ClientSystemsFolder = script.Parent
local ClientFolder = ClientSystemsFolder and ClientSystemsFolder.Parent
local StarterScripts = ClientFolder and ClientFolder.Parent
local AudioManager = require(StarterScripts:WaitForChild("AudioManager"))

local VigilWorld = GameConfig.VigilWorld

local WaterfallSystem = {}

local STREAM_FRAMES = 16
local FOAM_FRAMES = 8
local RIPPLE_POOL_COUNT = 4
local FLAT_ROT = CFrame.Angles(0, -math.pi * 0.5, 0)
local FACE_VEC = Vector3.new(-0.14, 0.34, 0.86).Unit
local STREAM_GLYPHS = { "@", "&", "%", "Q", "|", "8", ":", "." }

type RippleRing = {
	part: Part,
	gui: SurfaceGui,
	frame: Frame,
	stroke: UIStroke,
	phaseOffset: number,
}

type WaterfallInstance = {
	id: string,
	style: string,
	wx: number,
	wz: number,
	plungeZ: number,
	width: number,
	height: number,
	folder: Folder,
	streamGui: SurfaceGui,
	streamLabel: TextLabel,
	emisGui: SurfaceGui,
	emisLabel: TextLabel,
	foamGui: SurfaceGui,
	foamLabel: TextLabel,
	foamClouds: { Frame },
	ripples: { RippleRing },
	mistEmitter: ParticleEmitter,
	sprayEmitter: ParticleEmitter,
	light: PointLight,
	lightBaseBrightness: number,
	sound: Sound,
	soundBaseVolume: number,
	phase: number,
	inView: boolean,
	lastStreamFrame: number,
	lastFoamFrame: number,
}

local rootFolder: Folder? = nil
local waterfalls: { WaterfallInstance } = {}
local currentStageId = "stage_01"
local animClock = 0

-- Quality-controlled rates (synced via syncFromGraphicsSettings)
local qualityPreset = "High"
local mistBaseRate = 9.0
local sprayBaseRate = 14.0
local particleScale = 1.0
local lightsEnabled = true

-- ============================================================================
-- PRE-BAKED 2-SPEED PARALLAX STREAM & CHURNING FOAM FRAME CACHES (ZERO RUNTIME GC!)
-- ============================================================================
type FrameCache = {
	base: { string },
	emis: { string },
	foam: { string },
}

local styleFrameCache: { [string]: FrameCache } = {}

local function escapeRich(s: string): string
	if not string.find(s, "[&<>]") then
		return s
	end
	s = string.gsub(s, "&", "&amp;")
	s = string.gsub(s, "<", "&lt;")
	s = string.gsub(s, ">", "&gt;")
	return s
end

local function hash2(x: number, y: number, seed: number): number
	local n = math.sin(x * 127.1 + y * 311.7 + seed * 74.7) * 43758.5453123
	return n - math.floor(n)
end

local function gridToRichText(w: number, h: number, chars: { string }, cols: { string }): string
	local lines = table.create(h)
	local parts = {}
	local run = {}
	for y = 1, h do
		table.clear(parts)
		table.clear(run)
		local curHex = ""
		local runLen = 0
		local rowOff = (y - 1) * w
		for x = 1, w do
			local idx = rowOff + x
			local c = chars[idx]
			local hex = if c == " " then "" else cols[idx]
			if hex ~= curHex then
				if runLen > 0 then
					local s = escapeRich(table.concat(run, "", 1, runLen))
					if curHex == "" then
						table.insert(parts, s)
					else
						table.insert(parts, '<font color="')
						table.insert(parts, curHex)
						table.insert(parts, '">')
						table.insert(parts, s)
						table.insert(parts, "</font>")
					end
					runLen = 0
				end
				curHex = hex
			end
			runLen += 1
			run[runLen] = c
		end
		if runLen > 0 then
			local s = escapeRich(table.concat(run, "", 1, runLen))
			if curHex == "" then
				table.insert(parts, s)
			else
				table.insert(parts, '<font color="')
				table.insert(parts, curHex)
				table.insert(parts, '">')
				table.insert(parts, s)
				table.insert(parts, "</font>")
			end
		end
		lines[y] = table.concat(parts)
	end
	return table.concat(lines, "\n")
end

local function getOrBakeFrames(isAqueduct: boolean): FrameCache
	local key = if isAqueduct then "aqueduct" else "forest"
	local cached = styleFrameCache[key]
	if cached then
		return cached
	end

	-- Palette strictly aligned with Stage 4 specification:
	-- Center fast stream (1.0x): #B8E1FF -> #EEF8FF (aqueduct: #94DEEE -> #E8FCFF)
	-- Side slow streams (0.65x): #3D678A -> #6FA3C7 (aqueduct: #2B6278 -> #54ACC4)
	-- Upper lip break & foam:    #EEF8FF / #C8EEFF
	local cFastHi = if isAqueduct then "#E8FCFF" else "#EEF8FF"
	local cFastLo = if isAqueduct then "#94DEEE" else "#B8E1FF"
	local cSlowHi = if isAqueduct then "#54ACC4" else "#6FA3C7"
	local cSlowLo = if isAqueduct then "#2B6278" else "#3D678A"
	local cLip = if isAqueduct then "#D6FAFF" else "#E6F6FF"
	local cRockHi = if isAqueduct then "#728AA4" else "#7E94AE"
	local cRockLo = if isAqueduct then "#344456" else "#3A485C"

	local sw, sh = 26, 26
	local baseFrames = table.create(STREAM_FRAMES)
	local emisFrames = table.create(STREAM_FRAMES)

	for f = 0, STREAM_FRAMES - 1 do
		local bCh = table.create(sw * sh, " ")
		local bCol = table.create(sw * sh, "")
		local eCh = table.create(sw * sh, " ")
		local eCol = table.create(sw * sh, "")

		-- Fast central scroll (1.0x = 2 rows/frame), slow side scroll (0.65x ~= 1.3 rows/frame)
		local fastShift = math.floor(f * 2.0)
		local slowShift = math.floor(f * 1.3)

		for y = 1, sh do
			local vFrac = (y - 1) / (sh - 1) -- 0 = cliff lip, 1 = plunge pool base
			local rowOff = (y - 1) * sw
			for x = 1, sw do
				local idx = rowOff + x
				local distFromCenter = math.abs(x - (sw * 0.5 + 0.5)) / (sw * 0.5)

				-- Tapered organic cliff-edge wet stone notches on outer 2 columns
				local edgeWave = math.sin(y * 0.45 + x * 0.3) * 0.08
				if distFromCenter > 0.88 + edgeWave then
					if distFromCenter < 0.96 then
						bCh[idx] = if (x + y) % 2 == 0 then "#" else "|"
						bCol[idx] = if x < sw * 0.5 then cRockHi else cRockLo
					end
					continue
				end

				-- Upper cliff lip break crest (rows 1..2): bright foaming spillover (=, ~, #)
				if y <= 2 then
					local lipMod = (x + f) % 3
					local ch = if lipMod == 0 then "~" elseif lipMod == 1 then "=" else "#"
					bCh[idx] = ch
					bCol[idx] = cLip
					eCh[idx] = ch
					eCol[idx] = cFastHi
					continue
				end

				-- Plunge splash transition at bottom 2 rows
				if y >= sh - 1 then
					local spMod = (x * 3 + f * 2 + y) % 4
					local ch = if spMod == 0 then "@" elseif spMod == 1 then "~" elseif spMod == 2 then "*" else "%"
					bCh[idx] = ch
					bCol[idx] = if spMod <= 1 then cFastHi else cFastLo
					if spMod == 0 then
						eCh[idx] = ch
						eCol[idx] = cFastHi
					end
					continue
				end

				local isCenterFast = (distFromCenter <= 0.46)
				if isCenterFast then
					-- Central fast 1.0x parallax stream
					local sy = y - fastShift + (x % 3) * 2
					local gi = (sy % #STREAM_GLYPHS)
					if gi < 0 then gi += #STREAM_GLYPHS end
					local g = STREAM_GLYPHS[gi + 1]
					local streak = ((x + math.floor(sy / 2)) % 4 == 0)
					local isBright = streak or (vFrac < 0.18) or (vFrac > 0.80)
					bCh[idx] = g
					bCol[idx] = if isBright then cFastHi else cFastLo
					if streak and (g == "@" or g == "&" or g == "|" or g == "8") then
						eCh[idx] = g
						eCol[idx] = cFastHi
					end
				else
					-- Flanking slower 0.65x parallax streams (deeper slate-blue depth!)
					local sy = y - slowShift + (x % 2) * 3
					local gi = (sy % #STREAM_GLYPHS)
					if gi < 0 then gi += #STREAM_GLYPHS end
					local g = STREAM_GLYPHS[gi + 1]
					local n = hash2(x, sy, 19)
					local isMid = (distFromCenter < 0.70) or (n > 0.52)
					bCh[idx] = if n < 0.14 then ":" else g
					bCol[idx] = if isMid then cSlowHi else cSlowLo
					if n > 0.86 then
						eCh[idx] = ":"
						eCol[idx] = cFastLo
					end
				end
			end
		end

		baseFrames[f + 1] = gridToRichText(sw, sh, bCh, bCol)
		emisFrames[f + 1] = gridToRichText(sw, sh, eCh, eCol)
	end

	-- Pre-bake 8-frame churning plunge-pool foam cap (Layer 2)
	local fw, fh = 28, 10
	local foamFrames = table.create(FOAM_FRAMES)
	local foamGlyphs = { "@", "#", "*", "~", "=", "°", ":", "·" }
	for f = 0, FOAM_FRAMES - 1 do
		local fCh = table.create(fw * fh, " ")
		local fCol = table.create(fw * fh, "")
		for y = 1, fh do
			local ny = (y - fh * 0.55) / (fh * 0.48)
			local rowOff = (y - 1) * fw
			for x = 1, fw do
				local nx = (x - fw * 0.5) / (fw * 0.48)
				local r2 = nx * nx + ny * ny
				local churn = math.sin(x * 0.7 + f * 1.1) * 0.14 + math.cos(y * 1.2 - f * 0.9) * 0.10
				if r2 <= 0.94 + churn then
					local gi = ((x * 5 + y * 3 + f * 3) % #foamGlyphs) + 1
					local g = foamGlyphs[gi]
					fCh[rowOff + x] = g
					if r2 < 0.38 then
						fCol[rowOff + x] = cFastHi
					elseif r2 < 0.72 then
						fCol[rowOff + x] = cFastLo
					else
						fCol[rowOff + x] = cSlowHi
					end
				end
			end
		end
		foamFrames[f + 1] = gridToRichText(fw, fh, fCh, fCol)
	end

	local out: FrameCache = {
		base = baseFrames,
		emis = emisFrames,
		foam = foamFrames,
	}
	styleFrameCache[key] = out
	return out
end

-- ============================================================================
-- STATIC 3D CLIFF / DAM / AQUEDUCT BUILDER HELPERS
-- ============================================================================
local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	mat: Enum.Material,
	col: Color3,
	shape: Enum.PartType?,
	trans: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cf
	p.Material = mat
	p.Color = col
	p.Transparency = trans or 0
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local function buildWaterfall(parent: Folder, def: any, originX: number): WaterfallInstance
	local wx = originX + (def.x :: number)
	local wz = def.z :: number
	local plungeZ = def.plungeZ :: number
	local width = def.width or 14.0
	local height = def.height or 16.0
	local style = tostring(def.style or "CliffCascade")
	local isAqueduct = (style == "Aqueduct")
	local isDam = (style == "GothicDam")

	local f = Instance.new("Folder")
	f.Name = "Waterfall_" .. tostring(def.id)
	f.Parent = parent

	-- Colors with consistent 45-deg top-left lunar rim highlights (#8EA8C6) & wet slate base
	local rockDark = if isAqueduct then Color3.fromRGB(32, 42, 54) else Color3.fromRGB(36, 46, 58)
	local rockMid = if isAqueduct then Color3.fromRGB(54, 68, 84) else Color3.fromRGB(58, 72, 88)
	local rockLunarRim = if isAqueduct then Color3.fromRGB(118, 152, 178) else Color3.fromRGB(134, 158, 186)
	local mossCol = if isAqueduct then Color3.fromRGB(48, 102, 108) else Color3.fromRGB(56, 94, 66)
	local rootCol = Color3.fromRGB(52, 40, 32)
	local foamCol = if isAqueduct then Color3.fromRGB(178, 242, 255) else Color3.fromRGB(204, 234, 255)
	local lightCol = if isAqueduct then Color3.fromRGB(128, 232, 248) else Color3.fromRGB(156, 216, 255) -- #9CD8FF!

	local cliffBackZ = wz - 2.6
	local halfW = width * 0.5

	-- ------------------------------------------------------------------------
	-- 3D COMPOSITION: Multi-tiered rocky cliff / ruined gothic dam / aqueduct
	-- ------------------------------------------------------------------------
	if isAqueduct then
		-- Subterranean ruined gothic stone aqueduct piers + arch pouring into cistern pool!
		makePart(f, "AqueductWallBack", Vector3.new(width + 4.4, height * 0.92, 4.2), CFrame.new(wx, height * 0.46, cliffBackZ - 1.4), Enum.Material.Cobblestone, rockDark)
		makePart(f, "AqueductPierL", Vector3.new(3.4, height * 1.05, 5.0), CFrame.new(wx - halfW - 1.2, height * 0.52, cliffBackZ + 0.4), Enum.Material.Cobblestone, rockLunarRim:Lerp(rockMid, 0.5))
		makePart(f, "AqueductPierR", Vector3.new(3.4, height * 1.05, 5.0), CFrame.new(wx + halfW + 1.2, height * 0.52, cliffBackZ + 0.4), Enum.Material.Cobblestone, rockMid)
		makePart(f, "AqueductArchLintel", Vector3.new(width + 6.4, 2.4, 5.4), CFrame.new(wx, height - 0.6, cliffBackZ + 0.5), Enum.Material.Slate, rockLunarRim)
		makePart(f, "AqueductTrough", Vector3.new(width - 1.4, 0.9, 4.4), CFrame.new(wx, height - 1.9, cliffBackZ + 1.4), Enum.Material.SmoothPlastic, Color3.fromRGB(48, 126, 152))
		-- Subterranean plunge cistern pool (Y = 0.112 -> strictly below bridge/shadow layers!)
		local basin = makePart(f, "AqueductBasin", Vector3.new(width + 5.0, 0.04, 10.5), CFrame.new(wx, 0.112, plungeZ + 1.8), Enum.Material.SmoothPlastic, Color3.fromRGB(18, 44, 62))
		local rim = makePart(f, "BasinCurbL", Vector3.new(1.4, 0.45, 10.8), CFrame.new(wx - halfW - 2.6, 0.24, plungeZ + 1.8), Enum.Material.Cobblestone, rockLunarRim:Lerp(rockMid, 0.6))
		makePart(f, "BasinCurbR", Vector3.new(1.4, 0.45, 10.8), CFrame.new(wx + halfW + 2.6, 0.24, plungeZ + 1.8), Enum.Material.Cobblestone, rockMid)
		local _ = basin; local _ = rim
	elseif isDam then
		-- Ruined gothic stone mill-dam with twin sluice buttresses, cracked parapet & terraced spillway
		makePart(f, "DamCore", Vector3.new(width + 5.0, height * 0.88, 5.2), CFrame.new(wx, height * 0.44, cliffBackZ - 0.8), Enum.Material.Cobblestone, rockDark)
		makePart(f, "DamButtressL", Vector3.new(3.2, height * 0.98, 5.8), CFrame.new(wx - halfW - 1.1, height * 0.49, cliffBackZ + 0.3) * CFrame.Angles(0, 0.08, 0), Enum.Material.Cobblestone, rockLunarRim:Lerp(rockMid, 0.45))
		makePart(f, "DamButtressR", Vector3.new(3.2, height * 0.94, 5.8), CFrame.new(wx + halfW + 1.1, height * 0.47, cliffBackZ + 0.3) * CFrame.Angles(0, -0.08, 0), Enum.Material.Cobblestone, rockMid)
		makePart(f, "DamCrestL", Vector3.new(5.0, 1.4, 5.2), CFrame.new(wx - halfW - 0.4, height - 0.5, cliffBackZ + 0.1), Enum.Material.Slate, rockLunarRim)
		makePart(f, "DamCrestR", Vector3.new(4.6, 1.2, 5.2), CFrame.new(wx + halfW + 0.4, height - 0.7, cliffBackZ + 0.1), Enum.Material.Slate, rockMid)
		makePart(f, "DamSpillwayLip", Vector3.new(width - 1.2, 0.8, 3.4), CFrame.new(wx, height - 1.6, cliffBackZ + 1.6), Enum.Material.Slate, rockLunarRim:Lerp(foamCol, 0.25))
	else
		-- Multi-tiered craggy gothic cliff ledge (lower terrace + upper crag + moonlit slate crown)
		makePart(f, "CliffBaseTier", Vector3.new(width + 6.4, height * 0.52, 6.2), CFrame.new(wx, height * 0.26, cliffBackZ - 0.5), Enum.Material.Slate, rockDark)
		makePart(f, "CliffUpperTier", Vector3.new(width + 3.4, height * 0.90, 4.8), CFrame.new(wx - 0.4, height * 0.45, cliffBackZ - 1.2), Enum.Material.Slate, rockMid)
		makePart(f, "CliffCrownL", Vector3.new(halfW + 1.6, 1.6, 4.6), CFrame.new(wx - halfW * 0.65, height * 0.91, cliffBackZ - 0.9) * CFrame.Angles(0, 0.06, -0.05), Enum.Material.Slate, rockLunarRim)
		makePart(f, "CliffCrownR", Vector3.new(halfW + 1.2, 1.4, 4.4), CFrame.new(wx + halfW * 0.68, height * 0.88, cliffBackZ - 1.0) * CFrame.Angles(0, -0.07, 0.05), Enum.Material.Slate, rockMid)
		makePart(f, "CliffSideLedgeL", Vector3.new(4.2, height * 0.68, 4.2), CFrame.new(wx - halfW - 1.4, height * 0.34, cliffBackZ + 0.8) * CFrame.Angles(0, 0.18, 0), Enum.Material.Slate, rockLunarRim:Lerp(rockMid, 0.45))
		makePart(f, "CliffSideLedgeR", Vector3.new(4.0, height * 0.64, 4.2), CFrame.new(wx + halfW + 1.4, height * 0.32, cliffBackZ + 0.8) * CFrame.Angles(0, -0.18, 0), Enum.Material.Slate, rockDark)
	end

	-- Framing: 4 mossy boulders + olive moss/fern tufts + overhanging roots flanking both sides of cascade!
	local boulderSpecs = {
		{ ox = -halfW - 1.8, oz = 0.8, sx = 3.6, sy = 2.6, sz = 3.2, yaw = 0.32, moon = true },
		{ ox = -halfW - 0.2, oz = 2.5, sx = 2.6, sy = 1.7, sz = 2.4, yaw = -0.25, moon = true },
		{ ox = halfW + 1.8, oz = 0.9, sx = 3.8, sy = 2.8, sz = 3.2, yaw = -0.35, moon = false },
		{ ox = halfW + 0.3, oz = 2.6, sx = 2.5, sy = 1.6, sz = 2.3, yaw = 0.28, moon = false },
	}
	for idx, bs in ipairs(boulderSpecs) do
		local bCol = if bs.moon then rockLunarRim:Lerp(rockMid, 0.55) else rockDark
		makePart(f, "MossBoulder_" .. idx, Vector3.new(bs.sx, bs.sy, bs.sz), CFrame.new(wx + bs.ox, bs.sy * 0.45, wz + bs.oz) * CFrame.Angles(0, bs.yaw, 0), Enum.Material.Slate, bCol)
		-- Moss & fern cap crowning boulder
		makePart(f, "MossCap_" .. idx, Vector3.new(bs.sx * 0.86, 0.34, bs.sz * 0.82), CFrame.new(wx + bs.ox - 0.15, bs.sy * 0.92, wz + bs.oz - 0.1) * CFrame.Angles(0, bs.yaw, 0), Enum.Material.Grass, mossCol)
	end
	if not isAqueduct then
		-- Overhanging gnarled roots draping from upper cliff flanks
		makePart(f, "OverhangRootL", Vector3.new(0.42, 4.6, 0.42), CFrame.new(wx - halfW + 0.2, height * 0.78, wz - 0.6) * CFrame.Angles(0.28, 0.15, 0.34), Enum.Material.Wood, rootCol)
		makePart(f, "OverhangRootR", Vector3.new(0.38, 4.2, 0.38), CFrame.new(wx + halfW - 0.2, height * 0.74, wz - 0.6) * CFrame.Angles(0.24, -0.18, -0.30), Enum.Material.Wood, rootCol)
	end

	-- ------------------------------------------------------------------------
	-- LAYER 1: Two-Speed Parallax Micro-ASCII Cascade (Base + Emissive Crest)
	-- ------------------------------------------------------------------------
	local frames = getOrBakeFrames(isAqueduct)
	local streamPart = makePart(f, "CascadeStream", Vector3.new(width * 0.88, height * 0.94, 0.18), CFrame.lookAt(Vector3.new(wx, height * 0.47, wz + 0.2), Vector3.new(wx, height * 0.47, wz + 0.2) + FACE_VEC), Enum.Material.SmoothPlastic, foamCol, nil, 1)

	local streamGui = Instance.new("SurfaceGui")
	streamGui.Name = "CascadeBaseSurface"
	streamGui.Adornee = streamPart
	streamGui.Face = Enum.NormalId.Front
	streamGui.LightInfluence = 0
	streamGui.Brightness = 1.24
	streamGui.ZOffset = 0.08
	streamGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	streamGui.CanvasSize = Vector2.new(360, 410)
	streamGui.Enabled = false
	streamGui.Parent = streamPart

	local streamLabel = Instance.new("TextLabel")
	streamLabel.Size = UDim2.fromScale(1, 1)
	streamLabel.BackgroundTransparency = 1
	streamLabel.BorderSizePixel = 0
	streamLabel.Font = Enum.Font.Code
	streamLabel.RichText = true
	streamLabel.TextScaled = false
	streamLabel.TextWrapped = false
	streamLabel.TextSize = 16
	streamLabel.LineHeight = 0.82
	streamLabel.TextXAlignment = Enum.TextXAlignment.Center
	streamLabel.TextYAlignment = Enum.TextYAlignment.Center
	streamLabel.TextStrokeTransparency = 0.38
	streamLabel.TextStrokeColor3 = Color3.fromRGB(10, 20, 34)
	streamLabel.Text = frames.base[1]
	streamLabel.Parent = streamGui

	local emisGui = Instance.new("SurfaceGui")
	emisGui.Name = "CascadeEmissiveSurface"
	emisGui.Adornee = streamPart
	emisGui.Face = Enum.NormalId.Front
	emisGui.LightInfluence = 0
	emisGui.Brightness = 2.65
	emisGui.ZOffset = 0.14
	emisGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	emisGui.CanvasSize = Vector2.new(360, 410)
	emisGui.Enabled = false
	emisGui.Parent = streamPart

	local emisLabel = Instance.new("TextLabel")
	emisLabel.Size = UDim2.fromScale(1, 1)
	emisLabel.BackgroundTransparency = 1
	emisLabel.BorderSizePixel = 0
	emisLabel.Font = Enum.Font.Code
	emisLabel.RichText = true
	emisLabel.TextScaled = false
	emisLabel.TextWrapped = false
	emisLabel.TextSize = 16
	emisLabel.LineHeight = 0.82
	emisLabel.TextXAlignment = Enum.TextXAlignment.Center
	emisLabel.TextYAlignment = Enum.TextYAlignment.Center
	emisLabel.TextStrokeTransparency = 0.72
	emisLabel.Text = frames.emis[1]
	emisLabel.Parent = emisGui

	-- ------------------------------------------------------------------------
	-- LAYER 2: Churning Plunge-Pool Foam Cap (Y = 0.140, ZOffset = 0.065 -> strictly below Layer 1.0 bridge deck!)
	-- ------------------------------------------------------------------------
	local foamPart = makePart(f, "PlungeFoamCap", Vector3.new(6.8, 0.04, width * 1.08), CFrame.new(wx, 0.140, plungeZ) * FLAT_ROT, Enum.Material.SmoothPlastic, foamCol, nil, 1)
	local foamGui = Instance.new("SurfaceGui")
	foamGui.Name = "FoamSurface"
	foamGui.Adornee = foamPart
	foamGui.Face = Enum.NormalId.Top
	foamGui.LightInfluence = 0
	foamGui.Brightness = 1.55
	foamGui.ZOffset = 0.065
	foamGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	foamGui.CanvasSize = Vector2.new(280, 128)
	foamGui.Enabled = false
	foamGui.Parent = foamPart

	local foamClouds: { Frame } = {}
	local cloudSpecs = {
		{ x = 0.50, y = 0.52, w = 0.86, h = 0.66, tr = 0.68 },
		{ x = 0.34, y = 0.48, w = 0.48, h = 0.52, tr = 0.60 },
		{ x = 0.66, y = 0.50, w = 0.48, h = 0.52, tr = 0.60 },
	}
	for cIdx, cs in ipairs(cloudSpecs) do
		local cf = Instance.new("Frame")
		cf.Name = "FoamCloud_" .. cIdx
		cf.AnchorPoint = Vector2.new(0.5, 0.5)
		cf.Position = UDim2.fromScale(cs.x, cs.y)
		cf.Size = UDim2.fromScale(cs.w, cs.h)
		cf.BackgroundColor3 = foamCol
		cf.BackgroundTransparency = cs.tr
		cf.BorderSizePixel = 0
		cf.Parent = foamGui
		local cc = Instance.new("UICorner")
		cc.CornerRadius = UDim.new(1, 0)
		cc.Parent = cf
		table.insert(foamClouds, cf)
	end

	local foamLabel = Instance.new("TextLabel")
	foamLabel.Size = UDim2.fromScale(1, 1)
	foamLabel.BackgroundTransparency = 1
	foamLabel.BorderSizePixel = 0
	foamLabel.Font = Enum.Font.Code
	foamLabel.RichText = true
	foamLabel.TextScaled = false
	foamLabel.TextWrapped = false
	foamLabel.TextSize = 14
	foamLabel.LineHeight = 0.82
	foamLabel.TextXAlignment = Enum.TextXAlignment.Center
	foamLabel.TextYAlignment = Enum.TextYAlignment.Center
	foamLabel.TextStrokeTransparency = 0.55
	foamLabel.Text = frames.foam[1]
	foamLabel.Parent = foamGui

	-- ------------------------------------------------------------------------
	-- LAYER 3: 4 Pooled Expanding Semicircular/Elliptical Ripple Rings (Y = 0.128, ZOffset = 0.055)
	-- ------------------------------------------------------------------------
	local ripples: { RippleRing } = {}
	for rIdx = 1, RIPPLE_POOL_COUNT do
		local rp = makePart(f, "PlungeRipple_" .. rIdx, Vector3.new(10.5, 0.03, width * 1.45), CFrame.new(wx, 0.128, plungeZ + 1.4) * FLAT_ROT, Enum.Material.SmoothPlastic, foamCol, nil, 1)
		local rg = Instance.new("SurfaceGui")
		rg.Name = "RippleGui_" .. rIdx
		rg.Adornee = rp
		rg.Face = Enum.NormalId.Top
		rg.LightInfluence = 0
		rg.Brightness = 1.38
		rg.ZOffset = 0.055
		rg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		rg.CanvasSize = Vector2.new(192, 128)
		rg.Enabled = false
		rg.Parent = rp

		local rf = Instance.new("Frame")
		rf.AnchorPoint = Vector2.new(0.5, 0.5)
		rf.Position = UDim2.fromScale(0.5, 0.42)
		rf.Size = UDim2.fromScale(0.35, 0.35)
		rf.BackgroundTransparency = 1
		rf.BorderSizePixel = 0
		rf.Parent = rg
		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(1, 0)
		rc.Parent = rf
		local rs = Instance.new("UIStroke")
		rs.Color = foamCol
		rs.Thickness = 4
		rs.Transparency = 0.45
		rs.Parent = rf

		table.insert(ripples, {
			part = rp,
			gui = rg,
			frame = rf,
			stroke = rs,
			phaseOffset = (rIdx - 1) / RIPPLE_POOL_COUNT,
		})
	end

	-- ------------------------------------------------------------------------
	-- LAYER 4: Rising Water Mist, Sparkling Spray Droplets & Moon-Blue PointLight (#9CD8FF)
	-- ------------------------------------------------------------------------
	local fxAnchor = makePart(f, "PlungeFxAnchor", Vector3.new(width * 0.72, 1.2, 2.2), CFrame.new(wx, 1.4, plungeZ), Enum.Material.SmoothPlastic, foamCol, nil, 1)

	local mistEm = Instance.new("ParticleEmitter")
	mistEm.Name = "WaterfallMist"
	mistEm.Color = ColorSequence.new(foamCol, Color3.fromRGB(232, 248, 255))
	mistEm.LightEmission = 0.35
	mistEm.LightInfluence = 0.25
	mistEm.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.6),
		NumberSequenceKeypoint.new(0.55, 3.2),
		NumberSequenceKeypoint.new(1, 4.4),
	})
	mistEm.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.92),
		NumberSequenceKeypoint.new(0.35, 0.76),
		NumberSequenceKeypoint.new(0.75, 0.86),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	mistEm.Lifetime = NumberRange.new(1.6, 2.8)
	mistEm.Speed = NumberRange.new(1.2, 2.6)
	mistEm.SpreadAngle = Vector2.new(38, 38)
	mistEm.Acceleration = Vector3.new(0.4, 0.9, 0.6)
	mistEm.EmissionDirection = Enum.NormalId.Top
	mistEm.Rate = 0
	mistEm.Enabled = false
	mistEm.Parent = fxAnchor

	local sprayEm = Instance.new("ParticleEmitter")
	sprayEm.Name = "WaterfallSpray"
	sprayEm.Color = ColorSequence.new(Color3.fromRGB(238, 248, 255), lightCol)
	sprayEm.LightEmission = 0.85
	sprayEm.LightInfluence = 0
	sprayEm.Brightness = 2.6
	sprayEm.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(0.65, 0.14),
		NumberSequenceKeypoint.new(1, 0.0),
	})
	sprayEm.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.10),
		NumberSequenceKeypoint.new(0.75, 0.45),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	sprayEm.Lifetime = NumberRange.new(0.55, 1.05)
	sprayEm.Speed = NumberRange.new(4.2, 7.6)
	sprayEm.SpreadAngle = Vector2.new(54, 48)
	sprayEm.Acceleration = Vector3.new(0, -14.0, 2.2)
	sprayEm.EmissionDirection = Enum.NormalId.Top
	sprayEm.Rate = 0
	sprayEm.Enabled = false
	sprayEm.Parent = fxAnchor

	local lightPart = makePart(f, "WaterfallLightAnchor", Vector3.new(0.6, 0.6, 0.6), CFrame.new(wx, 4.8, plungeZ + 0.6), Enum.Material.SmoothPlastic, lightCol, nil, 1)
	local pl = Instance.new("PointLight")
	pl.Name = "WaterfallMoonLight"
	pl.Color = lightCol -- #9CD8FF
	pl.Brightness = 1.2
	pl.Range = 24
	pl.Shadows = false
	pl.Enabled = false
	pl.Parent = lightPart

	-- ------------------------------------------------------------------------
	-- LAYER 5: Spatial Looped Waterfall Audio (max <= 15 st., 0 at >= 55 st., respects SFX volume!)
	-- ------------------------------------------------------------------------
	local ambCfg = if isAqueduct then AudioConfig.Ambient.waterfallAqueduct else AudioConfig.Ambient.waterfall
	local snd = Instance.new("Sound")
	snd.Name = "WaterfallSpatialAudio"
	snd.SoundId = if ambCfg and ambCfg.asset then ambCfg.asset else "rbxassetid://9120552550"
	snd.Looped = true
	snd.Volume = 0
	snd.PlaybackSpeed = if isAqueduct then 0.92 else 1.0
	snd.RollOffMaxDistance = 60
	snd.RollOffMinDistance = 15
	snd.Parent = fxAnchor

	return {
		id = tostring(def.id),
		style = style,
		wx = wx,
		wz = wz,
		plungeZ = plungeZ,
		width = width,
		height = height,
		folder = f,
		streamGui = streamGui,
		streamLabel = streamLabel,
		emisGui = emisGui,
		emisLabel = emisLabel,
		foamGui = foamGui,
		foamLabel = foamLabel,
		foamClouds = foamClouds,
		ripples = ripples,
		mistEmitter = mistEm,
		sprayEmitter = sprayEm,
		light = pl,
		lightBaseBrightness = 1.2,
		sound = snd,
		soundBaseVolume = if ambCfg and ambCfg.volume then ambCfg.volume else 0.26,
		phase = (wx * 0.23 + wz * 0.41) % 6.283,
		inView = false,
		lastStreamFrame = -1,
		lastFoamFrame = -1,
	}
end

local function applyWaterfallQuality(wf: WaterfallInstance)
	if not wf.inView then
		wf.mistEmitter.Enabled = false
		wf.mistEmitter.Rate = 0
		wf.sprayEmitter.Enabled = false
		wf.sprayEmitter.Rate = 0
		wf.light.Enabled = false
		return
	end
	local mistRate = if qualityPreset == "Low" then 0 else math.floor(mistBaseRate * particleScale + 0.5)
	local sprayRate = math.max(if qualityPreset == "Low" then 2 else 4, math.floor(sprayBaseRate * particleScale + 0.5))
	wf.mistEmitter.Rate = mistRate
	wf.mistEmitter.Enabled = (mistRate > 0)
	wf.sprayEmitter.Rate = sprayRate
	wf.sprayEmitter.Enabled = (sprayRate > 0)
	wf.light.Enabled = lightsEnabled
end

-- ============================================================================
-- PUBLIC API
-- ============================================================================
function WaterfallSystem.init(parentFolder: Folder)
	if rootFolder and rootFolder.Parent then
		rootFolder:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = "WaterfallSystem3D"
	f.Parent = parentFolder
	rootFolder = f
end

function WaterfallSystem.clear()
	for i = 1, #waterfalls do
		local wf = waterfalls[i]
		if wf.sound and wf.sound.IsPlaying then
			wf.sound:Stop()
		end
		if wf.folder and wf.folder.Parent then
			wf.folder:Destroy()
		end
	end
	table.clear(waterfalls)
end

function WaterfallSystem.build(stageId: string, arenaOriginX: number)
	WaterfallSystem.clear()
	currentStageId = stageId
	local rf = rootFolder
	if not rf then
		return
	end

	local defs = VigilWorld.getWaterfalls(stageId)
	if not defs or #defs == 0 then
		return
	end

	for i = 1, #defs do
		local wf = buildWaterfall(rf, defs[i], arenaOriginX)
		table.insert(waterfalls, wf)
	end
end

function WaterfallSystem.syncFromGraphicsSettings(settings: any)
	if not settings then
		return
	end
	qualityPreset = tostring(settings.preset or "High")
	particleScale = tonumber(settings.particleScale) or (if qualityPreset == "High" then 1.0 elseif qualityPreset == "Medium" then 0.5 else 0.2)
	lightsEnabled = (settings.dynamicLights ~= false)
	for i = 1, #waterfalls do
		applyWaterfallQuality(waterfalls[i])
	end
end

function WaterfallSystem.step(dt: number, focusX: number, focusZ: number, heroX: number, heroZ: number)
	if #waterfalls == 0 then
		return
	end

	animClock += math.min(dt, 0.1)

	local streamFrameIdx = (math.floor(animClock * 11.0) % STREAM_FRAMES) + 1
	local foamFrameIdx = (math.floor(animClock * 7.0) % FOAM_FRAMES) + 1
	local sfxVol = 1.0
	if AudioManager and AudioManager.getVolumes then
		sfxVol = AudioManager.getVolumes().sfx or 1.0
	end

	local cam = workspace.CurrentCamera
	local vpW = if cam then cam.ViewportSize.X else 1920
	local vpH = if cam then cam.ViewportSize.Y else 1080
	local hasValidVp = (vpW > 100 and vpH > 100)

	for i = 1, #waterfalls do
		local wf = waterfalls[i]

		-- 1. Strict Frustum + Bounding Distance Culling (0 animation/GPU cost outside view!)
		local dxF = math.abs(wf.wx - focusX)
		local dzF = math.abs(wf.plungeZ - focusZ)
		local inRange = (dxF <= 78 and dzF <= 64)
		local inView = inRange
		if inRange and cam and hasValidVp then
			local sp, inFront = cam:WorldToViewportPoint(Vector3.new(wf.wx, wf.height * 0.42, wf.plungeZ))
			if (not inFront) or sp.X < -240 or sp.X > vpW + 240 or sp.Y < -240 or sp.Y > vpH + 240 then
				inView = false
			end
		end

		if wf.inView ~= inView then
			wf.inView = inView
			wf.streamGui.Enabled = inView
			wf.emisGui.Enabled = inView
			wf.foamGui.Enabled = inView
			for rIdx = 1, #wf.ripples do
				wf.ripples[rIdx].gui.Enabled = inView
			end
			applyWaterfallQuality(wf)
		end

		if inView then
			local isAqueduct = (wf.style == "Aqueduct")
			local frames = getOrBakeFrames(isAqueduct)

			-- Layer 1: 2-speed parallax stream (11 FPS text swap from pre-baked cache -> 0 allocations!)
			local sf = ((streamFrameIdx + i * 3 - 1) % STREAM_FRAMES) + 1
			if wf.lastStreamFrame ~= sf then
				wf.lastStreamFrame = sf
				wf.streamLabel.Text = frames.base[sf]
				wf.emisLabel.Text = frames.emis[sf]
			end

			-- Layer 2: 7 FPS churning foam cap + organic breathing clouds
			local ff = ((foamFrameIdx + i * 2 - 1) % FOAM_FRAMES) + 1
			if wf.lastFoamFrame ~= ff then
				wf.lastFoamFrame = ff
				wf.foamLabel.Text = frames.foam[ff]
			end
			for cIdx = 1, #wf.foamClouds do
				local pulse = math.sin(animClock * 5.2 + wf.phase + cIdx * 1.9) * 0.08
				wf.foamClouds[cIdx].BackgroundTransparency = math.clamp(0.62 + pulse, 0.48, 0.78)
			end

			-- Layer 3: 4 pooled expanding elliptical ripple rings radiating outward across water surface
			for rIdx = 1, #wf.ripples do
				local rip = wf.ripples[rIdx]
				local t = (animClock * 0.48 + rip.phaseOffset + wf.phase * 0.1) % 1.0
				local easeOut = 1.0 - (1.0 - t) * (1.0 - t)
				local sx = 0.24 + easeOut * 0.72
				local sy = 0.22 + easeOut * 0.68
				rip.frame.Size = UDim2.fromScale(sx, sy)
				rip.frame.Position = UDim2.fromScale(0.5, 0.34 + easeOut * 0.16)
				rip.stroke.Transparency = math.clamp(0.26 + easeOut * 0.74, 0.24, 1.0)
			end

			-- Layer 4: Soft moon-blue PointLight gentle ±8% pulse
			if wf.light.Enabled then
				wf.light.Brightness = wf.lightBaseBrightness * (1.0 + math.sin(animClock * 2.8 + wf.phase) * 0.08)
			end
		end

		-- Layer 5: Spatial distance-attenuated waterfall audio (max <= 15 st., smooth fade to 0 at 55 st.)
		local dxH = heroX - wf.wx
		local dzH = heroZ - wf.plungeZ
		local distSq = dxH * dxH + dzH * dzH
		if sfxVol <= 0.001 or distSq >= 55 * 55 then
			if wf.sound.Volume > 0.001 then
				wf.sound.Volume = 0
			end
			if wf.sound.IsPlaying then
				wf.sound:Pause()
			end
		else
			local dist = math.sqrt(distSq)
			local atten: number
			if dist <= 15.0 then
				atten = 1.0
			else
				local u = math.clamp((dist - 15.0) / 40.0, 0, 1)
				-- Smooth cosine-like ease to 0 at 55 studs
				atten = (1.0 - u) * (1.0 - u)
			end
			local targetVol = math.clamp(wf.soundBaseVolume * atten * sfxVol, 0, 0.85)
			wf.sound.Volume = targetVol
			if targetVol > 0.004 and not wf.sound.IsPlaying then
				pcall(function()
					wf.sound:Play()
				end)
			end
		end
	end
end

function WaterfallSystem.getCount(): number
	return #waterfalls
end

function WaterfallSystem.getActiveVisibleCount(): number
	local n = 0
	for i = 1, #waterfalls do
		if waterfalls[i].inView then
			n += 1
		end
	end
	return n
end

function WaterfallSystem.getDebugStates(): { any }
	local out = {}
	for i = 1, #waterfalls do
		local wf = waterfalls[i]
		table.insert(out, {
			id = wf.id,
			style = wf.style,
			inView = wf.inView,
			lightEnabled = wf.light.Enabled,
			mistEnabled = wf.mistEmitter.Enabled,
			sprayEnabled = wf.sprayEmitter.Enabled,
			soundVol = wf.sound.Volume,
			ripples = #wf.ripples,
		})
	end
	return out
end

return WaterfallSystem
