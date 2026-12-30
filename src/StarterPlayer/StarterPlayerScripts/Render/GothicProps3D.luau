--!strict
--!optimize 2
-- GothicProps3D.luau
-- Ultra-Detailed Solid 3D PBR European Dark-Gothic Architecture, Trees, Statues & Landmarks!
-- Replaces noisy transparent ASCII billboards with crisp, solid 3D Gothic models:
--   * Zero green grass bleeding through walls/roofs/trees ("мешанина" completely eliminated!)
--   * Smooth Occlusion Fade (0.52 over 0.15s) on tall roofs & tree canopies when hero walks behind
--   * Native Roblox C++ frustum culling (zero per-frame Instance.new, zero SurfaceGui VRAM thrash, locked 60 FPS!)
--   * Biome-aware palettes for all 4 Districts (Cursed Thicket, Forgotten Scriptorium, Ossuary Catacombs, Chapel of Ash)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BiomePalettes = require(Shared:WaitForChild("BiomePalettes"))

local GothicProps3D = {}

export type FadeEntry = {
	part: BasePart,
	baseTrans: number,
}

export type Prop3D = {
	is3D: boolean,
	kind: string,
	landmarkId: string?,
	wx: number,
	wz: number,
	widthStuds: number,
	heightStuds: number,
	part: Model,
	shadowCore: Part?,
	shadowPart: Part?,
	shadowGui: SurfaceGui?,
	markerGui: BillboardGui?,
	markerLabel: TextLabel?,
	pointLight: PointLight?,
	baseLightBrightness: number,
	lightPhase: number,
	emitter: ParticleEmitter?,
	canOcclude: boolean,
	isAnimated: boolean,
	isWindGrass: boolean,
	isTreeSway: boolean,
	fadeParts: { FadeEntry },
	flameParts: { BasePart },
	spinParts: { { part: BasePart, pivot: CFrame, axis: string, speed: number } },
	curFade: number,
	variant: number,
}

local UPRIGHT_CYL = CFrame.Angles(0, 0, math.pi * 0.5)

local SUPPORTED_KINDS: { [string]: boolean } = {
	guildhall = true,
	crypt = true,
	chapel = true,
	ruin_arch = true,
	gothic_arch = true,
	column_ruin = true,
	cathedral_arch = true,
	pine = true,
	cypress = true,
	tree = true,
	dead_oak = true,
	weeping_willow = true,
	stump_log = true,
	boulder = true,
	cliff = true,
	gravestone = true,
	gothic_cross = true,
	fence = true,
	angel_statue = true,
	warden_statue = true,
	gargoyle_statue = true,
	mill = true,
	stars = true,
	beacon = true,
	hearth = true,
	desk = true,
	stall = true,
	kiln = true,
	watchfire = true,
	road_brazier = true,
	candelabra = true,
	teal_brazier = true,
	memorial_brazier = true,
	bookshelf = true,
	tome_stack = true,
	stained_glass = true,
	ossuary_alcove = true,
	sarcophagus = true,
	charred_pew = true,
}

function GothicProps3D.supports(kind: string): boolean
	return SUPPORTED_KINDS[kind] == true
end

local function hash2(x: number, z: number, seed: number): number
	local n = math.sin(x * 127.1 + z * 311.7 + seed * 74.7) * 43758.5453123
	return n - math.floor(n)
end

local function safeHex(hex: string?, fallback: Color3): Color3
	if type(hex) == "string" and #hex >= 4 then
		local ok, c = pcall(Color3.fromHex, hex)
		if ok and typeof(c) == "Color3" then return c end
	end
	return fallback
end

local function mkPart(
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
	if shape then p.Shape = shape end
	p.Parent = parent
	return p
end

local function mkWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	mat: Enum.Material,
	col: Color3,
	trans: number?
): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Material = mat
	p.Color = col
	p.Transparency = trans or 0
	p.Parent = parent
	return p
end

local function addContactShadow(sf: Instance, wx: number, wz: number, sx: number, sz: number): (Part, SurfaceGui)
	local sp = mkPart(sf, "Prop3DShadow", Vector3.new(sx, 0.04, sz), CFrame.new(wx + sx * 0.10, 0.215, wz + sz * 0.10), Enum.Material.SmoothPlastic, Color3.new(0, 0, 0), nil, 1)
	local sg = Instance.new("SurfaceGui")
	sg.Adornee = sp
	sg.Face = Enum.NormalId.Top
	sg.LightInfluence = 0
	sg.Brightness = 1
	sg.ZOffset = 0.02
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(96, 96)
	sg.Enabled = false
	sg.Parent = sp

	local oval = Instance.new("Frame")
	oval.AnchorPoint = Vector2.new(0.5, 0.5)
	oval.Position = UDim2.fromScale(0.5, 0.5)
	oval.Size = UDim2.fromScale(0.88, 0.88)
	oval.BackgroundColor3 = Color3.fromRGB(6, 10, 14)
	oval.BackgroundTransparency = 0.54
	oval.BorderSizePixel = 0
	oval.Parent = sg
	local oc = Instance.new("UICorner")
	oc.CornerRadius = UDim.new(1, 0)
	oc.Parent = oval
	return sp, sg
end

local function addMarkerBillboard(anchor: BasePart, glyph: string, yOff: number): (BillboardGui, TextLabel)
	local bg = Instance.new("BillboardGui")
	bg.Name = "LandmarkMarker"
	bg.Adornee = anchor
	bg.AlwaysOnTop = true
	bg.LightInfluence = 0
	bg.Size = UDim2.fromOffset(36, 36)
	bg.StudsOffsetWorldSpace = Vector3.new(0, yOff, 0)
	bg.Enabled = false
	bg.Parent = anchor

	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.GothamBold
	tl.TextSize = 22
	tl.TextColor3 = Color3.fromRGB(255, 224, 134)
	tl.TextStrokeTransparency = 0.25
	tl.TextStrokeColor3 = Color3.fromRGB(10, 12, 18)
	tl.Text = glyph
	tl.Parent = bg
	return bg, tl
end

function GothicProps3D.create(
	propsFolder: Folder,
	shadowsFolder: Folder,
	kind: string,
	wx: number,
	wz: number,
	stageId: string,
	variant: number?,
	landmarkId: string?,
	extraColor: string?,
	markerGlyph: string?
): Prop3D
	local pal = BiomePalettes.get(stageId)
	local v = variant or 1
	local hSeed = hash2(wx, wz, v * 17 + 3)
	local sc = 0.90 + hash2(wx, wz, 41) * 0.22
	local yawJit = (hash2(wx, wz, 73) - 0.5) * 0.36

	-- Calibrated dark-gothic PBR palette derived from current biome
	local stoneDark = safeHex(pal.masonryRamp[1], Color3.fromRGB(48, 56, 70))
	local stoneMid = safeHex(pal.masonryRamp[2], Color3.fromRGB(70, 82, 100))
	local stoneLight = safeHex(pal.masonryRamp[3], Color3.fromRGB(98, 114, 136))
	local stoneRim = safeHex(pal.masonryRamp[4], Color3.fromRGB(142, 160, 186))
	local roofDark = safeHex(pal.roofDarkHex, Color3.fromRGB(28, 36, 48))
	local roofMid = safeHex(pal.roofMidHex, Color3.fromRGB(46, 58, 76))
	local roofRim = safeHex(pal.roofHatchHex, Color3.fromRGB(196, 214, 232))
	local woodDark = safeHex(pal.woodRamp[1], Color3.fromRGB(56, 38, 28))
	local woodMid = safeHex(pal.woodRamp[2], Color3.fromRGB(82, 58, 42))
	local woodLight = safeHex(pal.woodRamp[3], Color3.fromRGB(112, 82, 58))
	local ironDark = Color3.fromRGB(36, 42, 52)
	local brassCol = Color3.fromRGB(178, 144, 78)
	local winGlow = safeHex(pal.windowGlowHex, Color3.fromRGB(246, 184, 96))
	local fireCore = safeHex(pal.brazierCoreHex, Color3.fromRGB(255, 234, 168))
	local fireHalo = safeHex(pal.brazierHaloHex, Color3.fromRGB(255, 148, 52))
	local pineDark = safeHex(pal.cypressRamp[1], Color3.fromRGB(20, 44, 34))
	local pineMid = safeHex(pal.cypressRamp[2], Color3.fromRGB(30, 62, 46))
	local pineHi = safeHex(pal.cypressRamp[3], Color3.fromRGB(44, 84, 62))
	local pineRim = safeHex(pal.treeRamp[4], Color3.fromRGB(68, 118, 96))
	local mossCol = Color3.fromRGB(46, 84, 58)

	local model = Instance.new("Model")
	model.Name = "Prop3D_" .. kind
	model.Parent = propsFolder

	local fadeParts: { FadeEntry } = {}
	local flameParts: { BasePart } = {}
	local spinParts: { { part: BasePart, pivot: CFrame, axis: string, speed: number } } = {}
	local anchorPart: BasePart? = nil
	local pointLight: PointLight? = nil
	local emitter: ParticleEmitter? = nil
	local baseLightBrightness = 0
	local widthStuds = 10
	local heightStuds = 12
	local canOcclude = false
	local shW, shD = 8, 6

	local function addP(name: string, sz: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, shape: Enum.PartType?, tr: number?, fade: boolean?): Part
		local p = mkPart(model, name, sz, cf, mat, col, shape, tr)
		if not anchorPart then anchorPart = p end
		if fade then table.insert(fadeParts, { part = p, baseTrans = tr or 0 }) end
		return p
	end
	local function addW(name: string, sz: Vector3, cf: CFrame, mat: Enum.Material, col: Color3, tr: number?, fade: boolean?): WedgePart
		local p = mkWedge(model, name, sz, cf, mat, col, tr)
		if not anchorPart then anchorPart = p end
		if fade then table.insert(fadeParts, { part = p, baseTrans = tr or 0 }) end
		return p
	end
	local function attachFireLight(host: BasePart, br: number, range: number, col: Color3)
		local pl = Instance.new("PointLight")
		pl.Color = col
		pl.Brightness = br
		pl.Range = range
		pl.Shadows = false
		pl.Enabled = false
		pl.Parent = host
		pointLight = pl
		baseLightBrightness = br
		local em = Instance.new("ParticleEmitter")
		em.Color = ColorSequence.new(fireCore, fireHalo)
		em.LightEmission = 0.85
		em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
		em.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
		em.Speed = NumberRange.new(2.2, 4.4)
		em.Lifetime = NumberRange.new(0.55, 1.05)
		em.SpreadAngle = Vector2.new(26, 26)
		em.Rate = 4
		em.Enabled = false
		em.Parent = host
		emitter = em
	end

	local rootCF = CFrame.new(wx, 0, wz)

	-- ========================================================================
	-- 1. WATCHHOUSE / GUILDHALL (Monumental Solid 3D Gothic Hall with Belfry & Bell!)
	-- ========================================================================
	if kind == "guildhall" then
		widthStuds, heightStuds, canOcclude = 30, 22, true
		shW, shD = 32, 18
		-- Dressed cobblestone foundation plinth + broad stone entry steps
		addP("Plinth", Vector3.new(29.0, 1.4, 15.0), rootCF * CFrame.new(0, 0.7, 0), Enum.Material.Cobblestone, stoneDark)
		addP("Steps1", Vector3.new(9.6, 0.55, 3.2), rootCF * CFrame.new(0, 0.28, 8.6), Enum.Material.Slate, stoneMid)
		addP("Steps2", Vector3.new(7.4, 0.95, 2.0), rootCF * CFrame.new(0, 0.48, 7.7), Enum.Material.Slate, stoneLight)
		-- Main Stone & Dark-Timber Walls
		addP("MainWall", Vector3.new(27.0, 9.4, 13.6), rootCF * CFrame.new(0, 6.1, 0), Enum.Material.Slate, stoneMid)
		addP("WallCornice", Vector3.new(28.2, 0.65, 14.6), rootCF * CFrame.new(0, 10.75, 0), Enum.Material.Cobblestone, stoneRim)
		addP("WallBaseTrim", Vector3.new(27.8, 0.75, 14.2), rootCF * CFrame.new(0, 1.75, 0), Enum.Material.Cobblestone, stoneLight)
		-- 8 Sculpted Gothic Stone Wall Buttresses framing facade
		for _, bx in ipairs({ -13.4, -7.2, 7.2, 13.4 }) do
			for _, bz in ipairs({ -6.8, 6.8 }) do
				addP("Buttress", Vector3.new(1.55, 9.8, 1.45), rootCF * CFrame.new(bx, 6.2, bz), Enum.Material.Cobblestone, if bx < 0 then stoneLight else stoneDark)
				addW("ButtressCap", Vector3.new(1.55, 1.25, 1.45), rootCF * CFrame.new(bx, 11.6, bz) * CFrame.Angles(0, if bz > 0 then 0 else math.pi, 0), Enum.Material.Slate, stoneRim)
			end
		end
		-- Recessed Arched Oak Double Entrance Door + Iron Strap Hinges + Lantern Arch
		addP("DoorFrame", Vector3.new(5.6, 6.6, 0.9), rootCF * CFrame.new(0, 4.7, 6.75), Enum.Material.Cobblestone, stoneLight)
		addP("DoorOak", Vector3.new(4.4, 5.8, 0.6), rootCF * CFrame.new(0, 4.3, 7.0), Enum.Material.WoodPlanks, woodDark)
		addP("DoorBand1", Vector3.new(4.45, 0.28, 0.68), rootCF * CFrame.new(0, 3.0, 7.02), Enum.Material.Metal, ironDark)
		addP("DoorBand2", Vector3.new(4.45, 0.28, 0.68), rootCF * CFrame.new(0, 5.4, 7.02), Enum.Material.Metal, ironDark)
		addP("DoorSeam", Vector3.new(0.22, 5.8, 0.68), rootCF * CFrame.new(0, 4.3, 7.02), Enum.Material.Metal, ironDark)
		-- 6 Warm Amber Glowing Gothic Lancet Windows with Dark Iron Mullions (Front + Sides!)
		for _, wxOff in ipairs({ -10.2, -4.4, 4.4, 10.2 }) do
			addP("WinFrame", Vector3.new(2.35, 4.5, 0.55), rootCF * CFrame.new(wxOff, 6.3, 6.82), Enum.Material.Cobblestone, stoneDark)
			local wg = addP("WinGlow", Vector3.new(1.72, 3.8, 0.28), rootCF * CFrame.new(wxOff, 6.3, 7.02), Enum.Material.Neon, winGlow, nil, 0.14)
			addP("WinMullV", Vector3.new(0.18, 3.85, 0.36), rootCF * CFrame.new(wxOff, 6.3, 7.08), Enum.Material.Metal, ironDark)
			addP("WinMullH", Vector3.new(1.76, 0.18, 0.36), rootCF * CFrame.new(wxOff, 6.6, 7.08), Enum.Material.Metal, ironDark)
			if wxOff == -4.4 then attachFireLight(wg, 1.8, 24, pal.windowLightColor) end
		end
		-- Steep Gabled Dark-Slate Twin-Slope Gothic Roof (fades smoothly if hero walks behind!)
		addW("RoofSlopeS", Vector3.new(29.8, 7.8, 7.8), rootCF * CFrame.new(0, 14.9, 3.9) * CFrame.Angles(0, math.pi, 0), Enum.Material.Slate, roofMid, 0, true)
		addW("RoofSlopeN", Vector3.new(29.8, 7.8, 7.8), rootCF * CFrame.new(0, 14.9, -3.9), Enum.Material.Slate, roofDark, 0, true)
		addP("RoofRidge", Vector3.new(30.4, 0.65, 0.72), rootCF * CFrame.new(0, 18.85, 0), Enum.Material.Metal, roofRim, nil, 0, true)
		-- Gable End Dormer + Twin Wrought-Iron Roof Finials
		addW("DormerS", Vector3.new(6.8, 4.2, 4.6), rootCF * CFrame.new(0, 13.4, 5.2) * CFrame.Angles(0, math.pi, 0), Enum.Material.Slate, roofMid, 0, true)
		for _, fx in ipairs({ -14.6, 14.6 }) do
			addP("FinialPost", Vector3.new(0.32, 2.8, 0.32), rootCF * CFrame.new(fx, 19.8, 0), Enum.Material.Metal, ironDark, nil, 0, true)
			addP("FinialCross", Vector3.new(1.15, 0.24, 0.24), rootCF * CFrame.new(fx, 20.6, 0), Enum.Material.Metal, brassCol, nil, 0, true)
		end
		-- Central Open Gothic Belfry Turret + Hanging Bronze Watch Bell!
		addP("BelfryBase", Vector3.new(6.4, 2.2, 6.4), rootCF * CFrame.new(0, 18.2, 0), Enum.Material.Cobblestone, stoneMid, nil, 0, true)
		for _, px in ipairs({ -2.4, 2.4 }) do
			for _, pz in ipairs({ -2.4, 2.4 }) do
				addP("BelfryPillar", Vector3.new(0.85, 4.6, 0.85), rootCF * CFrame.new(px, 21.5, pz), Enum.Material.Slate, stoneLight, nil, 0, true)
			end
		end
		addP("WatchBell", Vector3.new(2.2, 2.0, 2.0), rootCF * CFrame.new(0, 21.5, 0) * UPRIGHT_CYL, Enum.Material.Metal, brassCol, Enum.PartType.Cylinder, 0, true)
		addP("BellBeam", Vector3.new(5.6, 0.55, 0.65), rootCF * CFrame.new(0, 23.0, 0), Enum.Material.Wood, woodDark, nil, 0, true)
		addW("SpireS", Vector3.new(6.8, 4.4, 3.4), rootCF * CFrame.new(0, 25.8, 1.7) * CFrame.Angles(0, math.pi, 0), Enum.Material.Slate, roofMid, 0, true)
		addW("SpireN", Vector3.new(6.8, 4.4, 3.4), rootCF * CFrame.new(0, 25.8, -1.7), Enum.Material.Slate, roofDark, 0, true)
		addP("SpireTip", Vector3.new(0.32, 2.4, 0.32), rootCF * CFrame.new(0, 28.8, 0), Enum.Material.Metal, brassCol, nil, 0, true)

	-- ========================================================================
	-- 2. GOTHIC CHAPEL / CRYPT MAUSOLEUM (3 Distinct Solid 3D Variants!)
	-- ========================================================================
	elseif kind == "crypt" or kind == "chapel" then
		widthStuds, heightStuds, canOcclude = 14, 15, true
		shW, shD = 15, 11
		local cf = rootCF * CFrame.Angles(0, yawJit * 0.25, 0)
		addP("CryptPlinth", Vector3.new(13.6, 1.1, 10.6), cf * CFrame.new(0, 0.55, 0), Enum.Material.Cobblestone, stoneDark)
		addP("CryptStep", Vector3.new(5.6, 0.5, 2.0), cf * CFrame.new(0, 0.25, 5.8), Enum.Material.Slate, stoneMid)
		addP("CryptWall", Vector3.new(11.8, 7.2, 9.0), cf * CFrame.new(0, 4.7, 0), Enum.Material.Slate, stoneMid)
		addP("CryptCornice", Vector3.new(12.6, 0.55, 9.8), cf * CFrame.new(0, 8.4, 0), Enum.Material.Cobblestone, stoneRim)
		-- Steep Gabled Slate Roof
		addW("CryptRoofS", Vector3.new(12.8, 5.2, 5.0), cf * CFrame.new(0, 11.2, 2.5) * CFrame.Angles(0, math.pi, 0), Enum.Material.Slate, roofMid, 0, true)
		addW("CryptRoofN", Vector3.new(12.8, 5.2, 5.0), cf * CFrame.new(0, 11.2, -2.5), Enum.Material.Slate, roofDark, 0, true)
		addP("CryptRidge", Vector3.new(13.0, 0.42, 0.48), cf * CFrame.new(0, 13.85, 0), Enum.Material.Metal, roofRim, nil, 0, true)
		-- Twin Flanking Gothic Corner Spire Turrets (matching classic cathedral mausoleum silhouette!)
		for _, sx in ipairs({ -5.8, 5.8 }) do
			addP("Turret", Vector3.new(1.85, 11.2, 1.85), cf * CFrame.new(sx, 6.2, 4.2), Enum.Material.Cobblestone, if sx < 0 then stoneLight else stoneDark, nil, 0, true)
			addW("TurretCapA", Vector3.new(2.05, 2.6, 1.02), cf * CFrame.new(sx, 13.0, 4.71) * CFrame.Angles(0, math.pi, 0), Enum.Material.Slate, roofMid, 0, true)
			addW("TurretCapB", Vector3.new(2.05, 2.6, 1.02), cf * CFrame.new(sx, 13.0, 3.69), Enum.Material.Slate, roofDark, 0, true)
			addP("TurretSpire", Vector3.new(0.22, 1.5, 0.22), cf * CFrame.new(sx, 14.9, 4.2), Enum.Material.Metal, ironDark, nil, 0, true)
		end
		-- Recessed Arched Crypt Gate with Warm Amber Stained-Glass Lantern Glow
		addP("GateArch", Vector3.new(4.4, 5.4, 0.7), cf * CFrame.new(0, 3.8, 4.55), Enum.Material.Cobblestone, stoneLight)
		addP("GateGlow", Vector3.new(3.2, 4.4, 0.28), cf * CFrame.new(0, 3.5, 4.78), Enum.Material.Neon, winGlow, nil, 0.24)
		for gx = -1.1, 1.1, 0.55 do
			addP("GateBar", Vector3.new(0.14, 4.45, 0.36), cf * CFrame.new(gx, 3.5, 4.86), Enum.Material.Metal, ironDark)
		end
		addP("GateCrossH", Vector3.new(3.25, 0.16, 0.36), cf * CFrame.new(0, 4.3, 4.86), Enum.Material.Metal, ironDark)
		-- Central Roof Iron Cross
		addP("CrossV", Vector3.new(0.24, 2.2, 0.24), cf * CFrame.new(0, 14.9, 0), Enum.Material.Metal, brassCol, nil, 0, true)
		addP("CrossH", Vector3.new(1.15, 0.22, 0.22), cf * CFrame.new(0, 15.3, 0), Enum.Material.Metal, brassCol, nil, 0, true)

	-- ========================================================================
	-- 3. POINTED GOTHIC RUIN ARCH / CATHEDRAL ARCH (Walk-Through, Zero Mess!)
	-- ========================================================================
	elseif kind == "ruin_arch" or kind == "gothic_arch" or kind == "column_ruin" or kind == "cathedral_arch" then
		local isCathedral = (kind == "cathedral_arch")
		local span = if isCathedral then 5.6 else 4.6
		local colH = if isCathedral then 10.6 else 8.4
		widthStuds, heightStuds, canOcclude = span * 2 + 4, colH + 4, true
		shW, shD = span * 2 + 3, 5
		local cf = rootCF * CFrame.Angles(0, yawJit * 0.25, 0)
		for _, side in ipairs({ -1, 1 }) do
			local sx = side * span
			local colCol = if side < 0 then stoneLight else stoneMid
			addP("ArchPlinth", Vector3.new(2.9, 1.3, 2.9), cf * CFrame.new(sx, 0.65, 0), Enum.Material.Cobblestone, stoneDark)
			addP("ArchCol", Vector3.new(2.05, colH, 2.05), cf * CFrame.new(sx, 1.3 + colH * 0.5, 0), Enum.Material.Slate, colCol)
			addP("ArchCap", Vector3.new(2.75, 0.75, 2.75), cf * CFrame.new(sx, 1.3 + colH, 0), Enum.Material.Cobblestone, stoneRim)
			if isCathedral then
				addP("EmberVein", Vector3.new(0.24, colH * 0.65, 2.15), cf * CFrame.new(sx, 4.6, 0), Enum.Material.Neon, fireHalo, nil, 0.28)
			end
		end
		if kind ~= "column_ruin" then
			-- Pointed Gothic Archway Crown + Keystone
			local archY = 1.6 + colH
			addW("ArchSpandrelL", Vector3.new(2.15, 2.8, span), cf * CFrame.new(-span * 0.5, archY + 1.1, 0) * CFrame.Angles(0, math.pi * 0.5, 0), Enum.Material.Cobblestone, stoneLight, 0, true)
			addW("ArchSpandrelR", Vector3.new(2.15, 2.8, span), cf * CFrame.new(span * 0.5, archY + 1.1, 0) * CFrame.Angles(0, -math.pi * 0.5, 0), Enum.Material.Cobblestone, stoneMid, 0, true)
			addP("ArchKeystone", Vector3.new(1.4, 1.85, 2.35), cf * CFrame.new(0, archY + 2.1, 0), Enum.Material.Slate, stoneRim, nil, 0, true)
			if v == 1 then
				addP("ArchMoss", Vector3.new(2.4, 0.35, 2.2), cf * CFrame.new(-span * 0.55, archY + 1.5, 0), Enum.Material.Grass, mossCol, nil, 0, true)
			end
		end

	-- ========================================================================
	-- 4. SOLID 3D GOTHIC TREES (Pines, Cypress, Broadleaf, Dead Oaks, Weeping Willows!)
	-- ========================================================================
	elseif kind == "pine" or kind == "cypress" or kind == "tree" then
		local isCypress = (kind == "cypress")
		local isBroad = (kind == "tree")
		widthStuds, heightStuds, canOcclude = if isCypress then 8 else 12, if isCypress then 18 else 16, true
		shW, shD = if isCypress then 7.5 else 11.5, if isCypress then 6.5 else 9.5
		local cf = rootCF * CFrame.Angles(0, hSeed * math.pi * 2, 0)
		local trunkH = (if isCypress then 5.2 else 4.8) * sc
		local trunkR = (if isCypress then 0.95 else 1.35) * sc
		-- Gnarled Bark Trunk + Root Buttresses
		addP("Trunk", Vector3.new(trunkH, trunkR, trunkR), cf * CFrame.new(0, trunkH * 0.5, 0) * UPRIGHT_CYL, Enum.Material.Wood, woodDark, Enum.PartType.Cylinder)
		for rk = 0, 2 do
			local ra = (rk / 3) * math.pi * 2
			addW("Root", Vector3.new(0.65 * sc, 1.15 * sc, 1.65 * sc), cf * CFrame.Angles(0, ra, 0) * CFrame.new(0, 0.55 * sc, trunkR * 0.75), Enum.Material.Wood, woodDark)
		end
		if isBroad then
			-- Sculpted Gothic Broadleaf Oak/Yew Canopy (Clustered Dark-Emerald Faceted Crown!)
			local crownCols = { pineDark, pineMid, pineHi, pineRim }
			local blobs = {
				{ 0, 7.6, 0, 7.2, 4.4, 7.2, 1 },
				{ -2.4, 8.8, -1.6, 5.2, 3.6, 5.2, 3 },
				{ 2.5, 8.2, 1.5, 5.0, 3.4, 5.0, 2 },
				{ -0.6, 10.6, -0.8, 4.6, 3.2, 4.6, 4 },
				{ 1.4, 9.6, -1.8, 4.0, 2.8, 4.0, 3 },
			}
			for _, bl in ipairs(blobs) do
				addP("Crown", Vector3.new(bl[4] * sc, bl[5] * sc, bl[6] * sc), cf * CFrame.new(bl[1] * sc, bl[2] * sc, bl[3] * sc) * CFrame.Angles(0, bl[7] * 0.65, 0), Enum.Material.Grass, crownCols[bl[7]], nil, 0, true)
			end
		else
			-- Layered Conical / Octagonal Dark-Gothic Spruce & Funeral Cypress Bough Tiers!
			local tiers = if isCypress then 5 else 4
			local baseW = (if isCypress then 4.8 else 7.6) * sc
			local baseY = trunkH * 0.78
			local stepH = (if isCypress then 2.8 else 2.55) * sc
			for t = 1, tiers do
				local frac = (t - 1) / tiers
				local w = baseW * (1.0 - frac * 0.68)
				local th = stepH * (1.18 - frac * 0.14)
				local ty = baseY + (t - 1) * (stepH * 0.86) + th * 0.5
				local col = if t == 1 then pineDark elseif t == 2 then pineMid elseif t == 3 then pineHi else pineRim
				-- Dual crossed octagonal slabs + tapered bough skirt for rich silhouette from isometric camera!
				addP("BoughA_" .. t, Vector3.new(w, th * 0.62, w), cf * CFrame.new(0, ty, 0) * CFrame.Angles(0, t * 0.42, 0), Enum.Material.Grass, col, nil, 0, true)
				addP("BoughB_" .. t, Vector3.new(w * 0.88, th * 0.58, w * 0.88), cf * CFrame.new(0, ty + th * 0.20, 0) * CFrame.Angles(0, t * 0.42 + math.pi * 0.25, 0), Enum.Material.Grass, col:Lerp(pineRim, 0.22), nil, 0, true)
			end
			local spireY = baseY + tiers * (stepH * 0.86) + 1.2 * sc
			addW("SpireTipA", Vector3.new(1.5 * sc, 2.8 * sc, 0.75 * sc), cf * CFrame.new(0, spireY, 0.37 * sc) * CFrame.Angles(0, math.pi, 0), Enum.Material.Grass, pineRim, 0, true)
			addW("SpireTipB", Vector3.new(1.5 * sc, 2.8 * sc, 0.75 * sc), cf * CFrame.new(0, spireY, -0.37 * sc), Enum.Material.Grass, pineHi, 0, true)
		end

	elseif kind == "dead_oak" then
		widthStuds, heightStuds, canOcclude = 11, 14, true
		shW, shD = 10, 8
		local cf = rootCF * CFrame.Angles(0, hSeed * math.pi * 2, 0)
		local oakDark = Color3.fromRGB(40, 36, 38)
		local oakMid = Color3.fromRGB(58, 52, 54)
		local oakRim = Color3.fromRGB(82, 76, 80)
		addP("OakTrunk", Vector3.new(6.8 * sc, 1.85 * sc, 1.85 * sc), cf * CFrame.new(0, 3.2 * sc, 0) * CFrame.Angles(0.08, 0, math.pi * 0.5 + 0.06), Enum.Material.Wood, oakDark, Enum.PartType.Cylinder)
		for k = 1, 4 do
			local a = (k / 4) * math.pi * 2 + 0.35
			local bCF = cf * CFrame.new(0, (5.4 + (k % 2) * 1.1) * sc, 0) * CFrame.Angles(0, a, 0) * CFrame.Angles(0.58 + (k % 3) * 0.14, 0, 0)
			addP("BranchA_" .. k, Vector3.new(0.65 * sc, 4.4 * sc, 0.65 * sc), bCF * CFrame.new(0, 2.0 * sc, 0), Enum.Material.Wood, if k % 2 == 0 then oakMid else oakDark, nil, 0, true)
			addP("BranchB_" .. k, Vector3.new(0.38 * sc, 3.1 * sc, 0.38 * sc), bCF * CFrame.new(0, 4.2 * sc, 0) * CFrame.Angles(0.45, 0.4, 0.25) * CFrame.new(0, 1.3 * sc, 0), Enum.Material.Wood, oakRim, nil, 0, true)
		end

	elseif kind == "weeping_willow" then
		widthStuds, heightStuds, canOcclude = 13, 14, true
		shW, shD = 12, 10
		local cf = rootCF * CFrame.Angles(0, hSeed * math.pi * 2, 0)
		addP("WillowTrunk", Vector3.new(6.2 * sc, 1.7 * sc, 1.7 * sc), cf * CFrame.new(0, 2.9 * sc, 0) * CFrame.Angles(0.14, 0, math.pi * 0.5 + 0.10), Enum.Material.Wood, woodDark, Enum.PartType.Cylinder)
		local willowLeaf = Color3.fromRGB(58, 86, 66)
		local willowLight = Color3.fromRGB(84, 118, 88)
		addP("WillowCrown", Vector3.new(8.2 * sc, 3.4 * sc, 8.2 * sc), cf * CFrame.new(0, 7.2 * sc, 0.4 * sc), Enum.Material.Grass, willowLeaf, nil, 0, true)
		addP("WillowCap", Vector3.new(6.2 * sc, 2.4 * sc, 6.2 * sc), cf * CFrame.new(-0.6 * sc, 8.8 * sc, 0.2 * sc), Enum.Material.Grass, willowLight, nil, 0, true)
		-- 6 Draped Weeping Willow Vines hanging gracefully toward water
		for k = 1, 6 do
			local a = (k / 6) * math.pi * 2
			local r = 3.6 * sc
			addP("WillowDrape_" .. k, Vector3.new(1.15 * sc, 5.2 * sc, 0.45 * sc), cf * CFrame.new(math.cos(a) * r, 4.4 * sc, math.sin(a) * r) * CFrame.Angles(0, -a, 0), Enum.Material.Grass, if k % 2 == 0 then willowLight else willowLeaf, nil, 0.12, true)
		end

	elseif kind == "stump_log" then
		widthStuds, heightStuds = 6, 3
		shW, shD = 5.5, 4.0
		local cf = rootCF * CFrame.Angles(0, hSeed * math.pi * 2, 0)
		if v == 2 then
			addP("FallenLog", Vector3.new(5.6 * sc, 1.45 * sc, 1.45 * sc), cf * CFrame.new(0, 0.72 * sc, 0), Enum.Material.Wood, woodDark, Enum.PartType.Cylinder)
			addP("LogMoss", Vector3.new(3.2 * sc, 0.35, 1.15 * sc), cf * CFrame.new(0, 1.42 * sc, 0), Enum.Material.Grass, mossCol)
		else
			addP("StumpBody", Vector3.new(1.7 * sc, 2.1 * sc, 2.1 * sc), cf * CFrame.new(0, 0.85 * sc, 0) * UPRIGHT_CYL, Enum.Material.Wood, woodDark, Enum.PartType.Cylinder)
			addP("StumpTop", Vector3.new(0.14, 1.85 * sc, 1.85 * sc), cf * CFrame.new(0, 1.72 * sc, 0) * UPRIGHT_CYL, Enum.Material.WoodPlanks, woodLight, Enum.PartType.Cylinder)
		end

	-- ========================================================================
	-- 5. SCULPTED ROCKS, CLIFFS, GRAVESTONES, FENCES & GOTHIC STATUES
	-- ========================================================================
	elseif kind == "boulder" or kind == "cliff" then
		local isCliff = (kind == "cliff")
		local m = if isCliff then 1.85 else 1.0
		widthStuds, heightStuds, canOcclude = 8 * m, 7 * m, isCliff
		shW, shD = 8 * m, 6 * m
		local cf = rootCF * CFrame.Angles(0, hSeed * math.pi * 2, 0)
		addP("RockCore", Vector3.new(4.8 * m * sc, 3.2 * m * sc, 4.0 * m * sc), cf * CFrame.new(0, 1.5 * m * sc, 0) * CFrame.Angles(0.08, 0.25, -0.06), Enum.Material.Rock, stoneDark, nil, 0, isCliff)
		addW("RockPeakA", Vector3.new(3.8 * m * sc, 3.4 * m * sc, 3.4 * m * sc), cf * CFrame.new(-0.9 * m * sc, 2.5 * m * sc, -0.4 * m * sc) * CFrame.Angles(0, 0.55, 0), Enum.Material.Slate, stoneLight, 0, isCliff)
		addW("RockPeakB", Vector3.new(3.2 * m * sc, 2.4 * m * sc, 3.0 * m * sc), cf * CFrame.new(1.5 * m * sc, 1.6 * m * sc, 0.8 * m * sc) * CFrame.Angles(0, -1.1, 0), Enum.Material.Rock, stoneMid, 0, isCliff)
		addP("RockMoss", Vector3.new(2.8 * m * sc, 0.35 * m, 2.2 * m * sc), cf * CFrame.new(-0.5 * m * sc, 3.2 * m * sc, -0.2 * m * sc), Enum.Material.Grass, mossCol, nil, 0, isCliff)

	elseif kind == "gravestone" or kind == "gothic_cross" then
		widthStuds, heightStuds = 4, 5
		shW, shD = 3.8, 2.6
		local tilt = (hSeed - 0.5) * 0.24
		local cf = rootCF * CFrame.Angles(0, (hSeed - 0.5) * 0.45, tilt)
		addP("GraveBase", Vector3.new(2.6, 0.65, 1.4), cf * CFrame.new(0, 0.32, 0), Enum.Material.Cobblestone, stoneDark)
		if kind == "gothic_cross" or v == 2 then
			addP("CrossStem", Vector3.new(0.68, 4.0, 0.52), cf * CFrame.new(0, 2.4, 0), Enum.Material.Slate, stoneLight)
			addP("CrossArms", Vector3.new(2.35, 0.62, 0.50), cf * CFrame.new(0, 3.25, 0), Enum.Material.Slate, stoneRim)
			addP("CrossRing", Vector3.new(0.32, 1.25, 1.25), cf * CFrame.new(0, 3.25, 0) * CFrame.Angles(0, math.pi * 0.5, 0), Enum.Material.Cobblestone, stoneMid, Enum.PartType.Cylinder)
		else
			addP("Slab", Vector3.new(2.05, 2.8, 0.55), cf * CFrame.new(0, 1.9, 0), Enum.Material.Slate, stoneMid)
			addW("SlabTopL", Vector3.new(0.55, 0.85, 1.02), cf * CFrame.new(-0.51, 3.72, 0) * CFrame.Angles(0, math.pi * 0.5, 0), Enum.Material.Slate, stoneRim)
			addW("SlabTopR", Vector3.new(0.55, 0.85, 1.02), cf * CFrame.new(0.51, 3.72, 0) * CFrame.Angles(0, -math.pi * 0.5, 0), Enum.Material.Slate, stoneLight)
		end

	elseif kind == "fence" then
		widthStuds, heightStuds = 14, 4.5
		shW, shD = 14, 2.6
		addP("Curb", Vector3.new(14.0, 0.72, 0.92), rootCF * CFrame.new(0, 0.36, 0), Enum.Material.Cobblestone, stoneMid)
		for _, px in ipairs({ -6.8, 6.8 }) do
			addP("StonePier", Vector3.new(1.35, 4.2, 1.35), rootCF * CFrame.new(px, 2.1, 0), Enum.Material.Cobblestone, stoneLight)
			addW("PierCap", Vector3.new(1.5, 0.7, 1.5), rootCF * CFrame.new(px, 4.55, 0), Enum.Material.Slate, stoneRim)
		end
		addP("RailTop", Vector3.new(12.8, 0.18, 0.20), rootCF * CFrame.new(0, 3.25, 0), Enum.Material.Metal, ironDark)
		addP("RailBot", Vector3.new(12.8, 0.18, 0.20), rootCF * CFrame.new(0, 1.25, 0), Enum.Material.Metal, ironDark)
		for px = -5.4, 5.4, 1.8 do
			if v == 2 and math.abs(px) < 1.2 then continue end
			addP("Picket", Vector3.new(0.18, 3.1, 0.18), rootCF * CFrame.new(px, 2.25, 0), Enum.Material.Metal, ironDark)
			addW("Spear", Vector3.new(0.22, 0.52, 0.22), rootCF * CFrame.new(px, 4.02, 0), Enum.Material.Metal, stoneRim)
		end

	elseif kind == "angel_statue" or kind == "warden_statue" or kind == "gargoyle_statue" then
		widthStuds, heightStuds, canOcclude = 7, 11, true
		shW, shD = 7, 5.5
		local cf = rootCF * CFrame.Angles(0, yawJit * 0.25, 0)
		addP("PedBase", Vector3.new(4.6, 1.1, 4.6), cf * CFrame.new(0, 0.55, 0), Enum.Material.Cobblestone, stoneDark)
		addP("PedShaft", Vector3.new(3.2, 2.6, 3.2), cf * CFrame.new(0, 2.4, 0), Enum.Material.Slate, stoneMid)
		addP("PedCap", Vector3.new(3.8, 0.55, 3.8), cf * CFrame.new(0, 3.95, 0), Enum.Material.Cobblestone, stoneRim)
		if kind == "gargoyle_statue" then
			addP("GargBody", Vector3.new(2.1, 2.2, 2.4), cf * CFrame.new(0, 5.3, 0.2) * CFrame.Angles(0.24, 0, 0), Enum.Material.Slate, stoneMid)
			addP("GargHead", Vector3.new(1.3, 1.2, 1.4), cf * CFrame.new(0, 6.6, 0.8), Enum.Material.Slate, stoneLight)
			addW("GargWingL", Vector3.new(0.28, 2.8, 2.4), cf * CFrame.new(-1.8, 6.6, -0.4) * CFrame.Angles(0.25, 0.35, -0.55), Enum.Material.Slate, stoneLight, 0, true)
			addW("GargWingR", Vector3.new(0.28, 2.8, 2.4), cf * CFrame.new(1.8, 6.6, -0.4) * CFrame.Angles(0.25, -0.35, 0.55), Enum.Material.Slate, stoneDark, 0, true)
		else
			addP("FigRobe", Vector3.new(2.2, 4.6, 1.8), cf * CFrame.new(0, 6.5, 0), Enum.Material.Slate, stoneLight)
			addP("FigHead", Vector3.new(1.25, 1.35, 1.25), cf * CFrame.new(0, 9.45, 0), Enum.Material.Slate, stoneRim, Enum.PartType.Ball)
			if kind == "angel_statue" then
				addW("AngelWingL", Vector3.new(0.32, 4.2, 2.4), cf * CFrame.new(-1.9, 8.2, -0.5) * CFrame.Angles(0.16, 0.28, -0.42), Enum.Material.Slate, stoneRim, 0, true)
				addW("AngelWingR", Vector3.new(0.32, 4.2, 2.4), cf * CFrame.new(1.9, 8.2, -0.5) * CFrame.Angles(0.16, -0.28, 0.42), Enum.Material.Slate, stoneMid, 0, true)
			else
				addP("WardenSword", Vector3.new(0.32, 4.8, 0.18), cf * CFrame.new(0, 6.4, 1.05), Enum.Material.Metal, ironDark)
				addP("WardenGuard", Vector3.new(1.5, 0.28, 0.28), cf * CFrame.new(0, 8.0, 1.05), Enum.Material.Metal, brassCol)
			end
		end

	-- ========================================================================
	-- 6. INTERACTIVE VIGIL LANDMARKS & BIOME STRUCTURES
	-- ========================================================================
	elseif kind == "mill" then
		widthStuds, heightStuds, canOcclude = 14, 14, true
		shW, shD = 15, 11
		addP("MillPlinth", Vector3.new(12.2, 1.2, 9.8), rootCF * CFrame.new(0, 0.6, 0), Enum.Material.Cobblestone, stoneDark)
		addP("MillBody", Vector3.new(10.6, 7.2, 8.4), rootCF * CFrame.new(0, 4.8, 0), Enum.Material.WoodPlanks, woodMid)
		addP("MillWin", Vector3.new(1.8, 2.4, 0.35), rootCF * CFrame.new(0, 5.2, 4.25), Enum.Material.Neon, winGlow, nil, 0.18)
		addW("MillRoofS", Vector3.new(11.8, 4.8, 4.8), rootCF * CFrame.new(0, 10.8, 2.4) * CFrame.Angles(0, math.pi, 0), Enum.Material.Slate, roofMid, 0, true)
		addW("MillRoofN", Vector3.new(11.8, 4.8, 4.8), rootCF * CFrame.new(0, 10.8, -2.4), Enum.Material.Slate, roofDark, 0, true)
		-- Rotating Timber Waterwheel on Right Flank!
		local hubCF = rootCF * CFrame.new(6.2, 3.8, 0)
		addP("WheelAxle", Vector3.new(2.2, 0.85, 0.85), hubCF, Enum.Material.Metal, ironDark, Enum.PartType.Cylinder)
		for sp = 0, 2 do
			local ang = (sp / 3) * math.pi
			local spoke = addP("WheelSpoke_" .. sp, Vector3.new(0.45, 7.6, 0.45), hubCF * CFrame.Angles(ang, 0, 0), Enum.Material.Wood, woodLight)
			table.insert(spinParts, { part = spoke, pivot = hubCF * CFrame.Angles(ang, 0, 0), axis = "X", speed = 1.15 })
		end

	elseif kind == "stars" then
		widthStuds, heightStuds, canOcclude = 12, 13, true
		shW, shD = 12, 11
		addP("ObsDais", Vector3.new(1.2, 11.4, 11.4), rootCF * CFrame.new(0, 0.6, 0) * UPRIGHT_CYL, Enum.Material.Cobblestone, stoneDark, Enum.PartType.Cylinder)
		addP("ObsStep", Vector3.new(0.9, 8.6, 8.6), rootCF * CFrame.new(0, 1.4, 0) * UPRIGHT_CYL, Enum.Material.Slate, stoneMid, Enum.PartType.Cylinder)
		addP("ObsStand", Vector3.new(4.2, 2.2, 2.2), rootCF * CFrame.new(0, 3.6, 0) * UPRIGHT_CYL, Enum.Material.Slate, stoneLight, Enum.PartType.Cylinder)
		local orbCF = rootCF * CFrame.new(0, 8.4, 0)
		local core = addP("StarCore", Vector3.new(1.6, 1.6, 1.6), orbCF, Enum.Material.Neon, Color3.fromRGB(168, 224, 255), Enum.PartType.Ball, 0.14)
		attachFireLight(core, 1.6, 22, Color3.fromRGB(152, 214, 255))
		for rk = 1, 3 do
			local rTilt = CFrame.Angles(rk * 0.55, rk * 0.85, 0)
			local barA = addP("ArmRingA_" .. rk, Vector3.new(5.4 - rk * 0.5, 0.24, 0.24), orbCF * rTilt, Enum.Material.Metal, brassCol)
			local barB = addP("ArmRingB_" .. rk, Vector3.new(0.24, 5.4 - rk * 0.5, 0.24), orbCF * rTilt, Enum.Material.Metal, brassCol)
			table.insert(spinParts, { part = barA, pivot = orbCF * rTilt, axis = "Y", speed = 0.7 + rk * 0.35 })
			table.insert(spinParts, { part = barB, pivot = orbCF * rTilt, axis = "Y", speed = 0.7 + rk * 0.35 })
		end

	elseif kind == "beacon" then
		widthStuds, heightStuds, canOcclude = 10, 19, true
		shW, shD = 11, 10
		addP("BcnBase", Vector3.new(8.6, 2.0, 8.6), rootCF * CFrame.new(0, 1.0, 0), Enum.Material.Cobblestone, stoneDark)
		addP("BcnTower", Vector3.new(6.2, 12.6, 6.2), rootCF * CFrame.new(0, 8.3, 0), Enum.Material.Slate, stoneMid, nil, 0, true)
		addP("BcnCrown", Vector3.new(7.4, 1.2, 7.4), rootCF * CFrame.new(0, 15.0, 0), Enum.Material.Cobblestone, stoneRim, nil, 0, true)
		local bFlame = addP("BcnFlame", Vector3.new(2.6, 3.2, 2.6), rootCF * CFrame.new(0, 17.2, 0), Enum.Material.Neon, fireCore, Enum.PartType.Ball, 0.14)
		table.insert(flameParts, bFlame)
		attachFireLight(bFlame, pal.brazierLightBrightness * 1.1, pal.brazierLightRange, pal.brazierLightColor)

	elseif kind == "hearth" then
		widthStuds, heightStuds = 8, 8
		shW, shD = 8, 6.5
		addP("HearthBase", Vector3.new(6.8, 0.9, 5.4), rootCF * CFrame.new(0, 0.45, 0), Enum.Material.Cobblestone, stoneDark)
		addP("HearthBack", Vector3.new(6.2, 5.6, 1.4), rootCF * CFrame.new(0, 3.4, -1.8), Enum.Material.Cobblestone, stoneMid)
		addP("HearthSideL", Vector3.new(1.2, 5.2, 4.2), rootCF * CFrame.new(-2.5, 3.2, -0.3), Enum.Material.Slate, stoneLight)
		addP("HearthSideR", Vector3.new(1.2, 5.2, 4.2), rootCF * CFrame.new(2.5, 3.2, -0.3), Enum.Material.Slate, stoneDark)
		addW("HearthRoof", Vector3.new(7.0, 2.4, 5.2), rootCF * CFrame.new(0, 7.2, -0.2) * CFrame.Angles(0, math.pi, 0), Enum.Material.Slate, roofMid)
		local hFlame = addP("HearthFlame", Vector3.new(2.0, 1.8, 1.8), rootCF * CFrame.new(0, 1.8, 0.2), Enum.Material.Neon, fireHalo, Enum.PartType.Ball, 0.16)
		table.insert(flameParts, hFlame)
		attachFireLight(hFlame, pal.brazierLightBrightness, pal.brazierLightRange, pal.brazierLightColor)

	elseif kind == "desk" then
		widthStuds, heightStuds = 6, 4
		shW, shD = 6.5, 4.5
		addP("DeskRug", Vector3.new(6.4, 0.14, 4.6), rootCF * CFrame.new(0, 0.07, 0), Enum.Material.Cobblestone, stoneMid)
		addP("DeskTop", Vector3.new(4.8, 0.36, 2.8), rootCF * CFrame.new(0, 2.55, 0), Enum.Material.WoodPlanks, woodMid)
		for _, lx in ipairs({ -2.0, 2.0 }) do
			for _, lz in ipairs({ -1.1, 1.1 }) do
				addP("DeskLeg", Vector3.new(0.42, 2.4, 0.42), rootCF * CFrame.new(lx, 1.25, lz), Enum.Material.Wood, woodDark)
			end
		end
		addP("MapParchment", Vector3.new(2.9, 0.08, 1.8), rootCF * CFrame.new(-0.3, 2.78, 0) * CFrame.Angles(0, 0.08, 0), Enum.Material.SmoothPlastic, Color3.fromRGB(204, 186, 146))
		local lamp = addP("DeskLantern", Vector3.new(0.55, 0.78, 0.55), rootCF * CFrame.new(1.6, 3.12, -0.5), Enum.Material.Neon, winGlow, nil, 0.12)
		attachFireLight(lamp, 1.4, 16, pal.windowLightColor)

	elseif kind == "stall" then
		widthStuds, heightStuds, canOcclude = 9, 7, true
		shW, shD = 9.5, 6.5
		local fabricCol = if extraColor == "crimson" then Color3.fromRGB(116, 30, 42)
			elseif extraColor == "ochre" then Color3.fromRGB(142, 102, 42)
			else Color3.fromRGB(48, 62, 82)
		addP("Counter", Vector3.new(7.4, 2.2, 2.8), rootCF * CFrame.new(0, 1.1, 1.2), Enum.Material.WoodPlanks, woodMid)
		for _, sx in ipairs({ -3.6, 3.6 }) do
			for _, sz in ipairs({ -2.0, 2.2 }) do
				addP("Post", Vector3.new(0.42, 5.4, 0.42), rootCF * CFrame.new(sx, 2.7, sz), Enum.Material.Wood, woodDark)
			end
		end
		addW("Awning", Vector3.new(8.2, 1.75, 5.2), rootCF * CFrame.new(0, 5.9, 0.1) * CFrame.Angles(0, math.pi, 0), Enum.Material.Fabric, fabricCol, 0, true)
		addP("AwningValance", Vector3.new(8.25, 0.55, 0.25), rootCF * CFrame.new(0, 5.05, 2.65), Enum.Material.Fabric, fabricCol:Lerp(brassCol, 0.35), nil, 0, true)
		addP("Crate", Vector3.new(1.4, 1.2, 1.4), rootCF * CFrame.new(-2.0, 2.8, 1.0), Enum.Material.Wood, woodLight)

	elseif kind == "kiln" then
		widthStuds, heightStuds, canOcclude = 8, 9, true
		shW, shD = 8.5, 7.5
		addP("KilnBase", Vector3.new(6.8, 4.4, 6.4), rootCF * CFrame.new(0, 2.2, 0), Enum.Material.Cobblestone, stoneDark)
		addP("KilnDome", Vector3.new(5.4, 2.2, 5.2), rootCF * CFrame.new(0, 5.2, 0), Enum.Material.Cobblestone, stoneMid, nil, 0, true)
		addP("KilnChimney", Vector3.new(2.2, 4.0, 2.2), rootCF * CFrame.new(0, 7.8, -0.4), Enum.Material.Slate, stoneDark, nil, 0, true)
		local ember = addP("KilnFirebox", Vector3.new(2.8, 2.4, 0.5), rootCF * CFrame.new(0, 1.6, 3.15), Enum.Material.Neon, fireHalo, nil, 0.14)
		table.insert(flameParts, ember)
		attachFireLight(ember, 1.8, 20, pal.brazierLightColor)

	elseif kind == "candelabra" then
		-- Tall Sculpted 3-Branched Wrought-Iron Cathedral Candelabrum (Stage 2 Scriptorium Signature!)
		widthStuds, heightStuds = 4.2, 7.6
		shW, shD = 4.0, 3.4
		addP("CandBase", Vector3.new(0.75, 2.3, 2.3), rootCF * CFrame.new(0, 0.38, 0) * UPRIGHT_CYL, Enum.Material.Metal, ironDark, Enum.PartType.Cylinder)
		addP("CandStem", Vector3.new(4.8, 0.36, 0.36), rootCF * CFrame.new(0, 2.9, 0) * UPRIGHT_CYL, Enum.Material.Metal, brassCol:Lerp(ironDark, 0.45), Enum.PartType.Cylinder)
		addP("CandCross", Vector3.new(3.2, 0.24, 0.24), rootCF * CFrame.new(0, 5.1, 0), Enum.Material.Metal, brassCol)
		for _, cx in ipairs({ -1.45, 0, 1.45 }) do
			local cy = if cx == 0 then 5.95 else 5.55
			addP("CandCup", Vector3.new(0.28, 0.62, 0.62), rootCF * CFrame.new(cx, cy - 0.32, 0) * UPRIGHT_CYL, Enum.Material.Metal, brassCol, Enum.PartType.Cylinder)
			addP("WaxTaper", Vector3.new(0.88, 0.28, 0.28), rootCF * CFrame.new(cx, cy + 0.22, 0) * UPRIGHT_CYL, Enum.Material.SmoothPlastic, Color3.fromRGB(224, 212, 186), Enum.PartType.Cylinder)
			local fl = addP("TaperFlame", Vector3.new(0.38, 0.56, 0.38), rootCF * CFrame.new(cx, cy + 0.88, 0), Enum.Material.Neon, fireCore, Enum.PartType.Ball, 0.10)
			table.insert(flameParts, fl)
			if cx == 0 then
				attachFireLight(fl, pal.brazierLightBrightness * 0.86, pal.brazierLightRange, pal.brazierLightColor)
			end
		end

	elseif kind == "watchfire" or kind == "road_brazier" or kind == "teal_brazier" or kind == "memorial_brazier" then
		local isMemorial = (kind == "memorial_brazier")
		local isBig = (kind == "watchfire" or isMemorial)
		local isTeal = (kind == "teal_brazier")
		local fCore = if isTeal then Color3.fromRGB(196, 250, 255) elseif isMemorial then Color3.fromRGB(255, 224, 152) else fireCore
		local fHalo = if isTeal then Color3.fromRGB(64, 198, 224) elseif isMemorial then Color3.fromRGB(255, 78, 56) else fireHalo
		local lCol = if isTeal then Color3.fromRGB(92, 214, 240) else pal.brazierLightColor
		local m = if isMemorial then 1.55 elseif isBig then 1.35 else 0.92
		widthStuds, heightStuds = 4 * m, 6 * m
		shW, shD = 4.2 * m, 3.6 * m
		addP("BrzBase", Vector3.new(1.0 * m, 2.6 * m, 2.6 * m), rootCF * CFrame.new(0, 0.5 * m, 0) * UPRIGHT_CYL, Enum.Material.Cobblestone, stoneDark, Enum.PartType.Cylinder)
		addP("BrzStem", Vector3.new(3.0 * m, 0.72 * m, 0.72 * m), rootCF * CFrame.new(0, 2.2 * m, 0) * UPRIGHT_CYL, Enum.Material.Metal, ironDark, Enum.PartType.Cylinder)
		addP("BrzBowl", Vector3.new(0.68 * m, 2.25 * m, 2.25 * m), rootCF * CFrame.new(0, 3.9 * m, 0) * UPRIGHT_CYL, Enum.Material.Metal, brassCol:Lerp(ironDark, 0.45), Enum.PartType.Cylinder)
		if isMemorial then
			-- 4 Gothic iron ribs clasping the roaring cathedral cauldron
			for r = 0, 3 do
				local a = r * math.pi * 0.5 + math.pi * 0.25
				addW("BowlRib", Vector3.new(0.28 * m, 1.35 * m, 0.55 * m), rootCF * CFrame.Angles(0, a, 0) * CFrame.new(0, 4.15 * m, 1.15 * m), Enum.Material.Metal, ironDark)
			end
		end
		local fl = addP("BrzFlame", Vector3.new(1.22 * m, 1.58 * m, 1.22 * m), rootCF * CFrame.new(0, 4.82 * m, 0), Enum.Material.Neon, fHalo, Enum.PartType.Ball, 0.16)
		local flC = addP("BrzCore", Vector3.new(0.68 * m, 0.92 * m, 0.68 * m), rootCF * CFrame.new(0, 4.90 * m, 0), Enum.Material.Neon, fCore, Enum.PartType.Ball, 0.10)
		table.insert(flameParts, fl)
		table.insert(flameParts, flC)
		attachFireLight(fl, if isBig then pal.brazierLightBrightness else pal.brazierLightBrightness * 0.78, pal.brazierLightRange, lCol)

	elseif kind == "bookshelf" or kind == "tome_stack" or kind == "stained_glass" or kind == "ossuary_alcove" or kind == "sarcophagus" or kind == "charred_pew" then
		widthStuds, heightStuds, canOcclude = 8.6, 10.5, (kind == "bookshelf" or kind == "stained_glass" or kind == "ossuary_alcove")
		shW, shD = 8.8, 5.0
		if kind == "bookshelf" then
			-- Vaulted Carved Mahogany Scriptorium Bookcase with Pilasters, Individual Leather Volumes & Candle!
			local mahogDark = Color3.fromRGB(48, 28, 22)
			local mahogMid = Color3.fromRGB(72, 42, 30)
			addP("ShelfPlinth", Vector3.new(9.2, 0.85, 2.8), rootCF * CFrame.new(0, 0.42, 0), Enum.Material.WoodPlanks, mahogDark)
			addP("ShelfBack", Vector3.new(8.6, 9.6, 0.65), rootCF * CFrame.new(0, 5.4, -0.85), Enum.Material.Wood, mahogDark, nil, 0, true)
			for _, px in ipairs({ -4.15, 0, 4.15 }) do
				addP("Pilaster", Vector3.new(0.75, 9.8, 2.45), rootCF * CFrame.new(px, 5.4, 0), Enum.Material.Wood, mahogMid, nil, 0, true)
				addP("PilTrim", Vector3.new(0.84, 0.32, 2.58), rootCF * CFrame.new(px, 9.8, 0), Enum.Material.Metal, brassCol, nil, 0, true)
			end
			addP("ShelfCornice", Vector3.new(9.5, 0.72, 2.85), rootCF * CFrame.new(0, 10.45, 0), Enum.Material.Wood, mahogMid, nil, 0, true)
			addW("CorniceL", Vector3.new(2.6, 1.45, 4.5), rootCF * CFrame.new(-2.25, 11.45, 0) * CFrame.Angles(0, math.pi * 0.5, 0), Enum.Material.Wood, mahogDark, 0, true)
			addW("CorniceR", Vector3.new(2.6, 1.45, 4.5), rootCF * CFrame.new(2.25, 11.45, 0) * CFrame.Angles(0, -math.pi * 0.5, 0), Enum.Material.Wood, mahogDark, 0, true)
			local volCols = { Color3.fromRGB(134, 32, 44), Color3.fromRGB(44, 68, 108), Color3.fromRGB(158, 120, 52), Color3.fromRGB(58, 86, 62) }
			for row = 1, 3 do
				local sy = 1.4 + (row - 1) * 2.85
				addP("ShelfBoard_" .. row, Vector3.new(8.4, 0.24, 2.2), rootCF * CFrame.new(0, sy - 0.12, 0), Enum.Material.WoodPlanks, mahogMid)
				for _, side in ipairs({ -2.1, 2.1 }) do
					local cIdx = ((row + (if side > 0 then 2 else 0) + v) % #volCols) + 1
					addP("VolBlockA", Vector3.new(1.55, 1.75, 1.45), rootCF * CFrame.new(side - 0.85, sy + 0.88, 0.22), Enum.Material.Leather, volCols[cIdx])
					addP("VolBlockB", Vector3.new(1.45, 1.52, 1.40), rootCF * CFrame.new(side + 0.82, sy + 0.76, 0.24), Enum.Material.Leather, volCols[(cIdx % #volCols) + 1])
					addP("GoldSpine", Vector3.new(0.24, 1.68, 1.50), rootCF * CFrame.new(side - 0.10, sy + 0.86, 0.26), Enum.Material.Metal, brassCol)
				end
			end
		elseif kind == "tome_stack" then
			-- Carved Oak Lectern with Open Illuminated Folio + Bound Chronicler Stacks
			addP("LectPlinth", Vector3.new(3.2, 0.52, 2.8), rootCF * CFrame.new(0, 0.26, 0), Enum.Material.Cobblestone, stoneDark)
			addP("LectShaft", Vector3.new(1.55, 2.95, 1.45), rootCF * CFrame.new(0, 1.85, 0), Enum.Material.Wood, woodDark)
			addP("LectDesk", Vector3.new(2.85, 0.32, 2.05), rootCF * CFrame.new(0, 3.42, 0) * CFrame.Angles(0.32, 0, 0), Enum.Material.WoodPlanks, woodMid)
			addP("FolioPages", Vector3.new(2.35, 0.22, 1.55), rootCF * CFrame.new(0, 3.64, 0.05) * CFrame.Angles(0.32, 0, 0), Enum.Material.SmoothPlastic, Color3.fromRGB(222, 206, 172))
			addP("FolioRibbon", Vector3.new(0.20, 0.26, 1.68), rootCF * CFrame.new(0, 3.66, 0.10) * CFrame.Angles(0.32, 0, 0), Enum.Material.Fabric, Color3.fromRGB(168, 28, 42))
			addP("SideStackA", Vector3.new(1.35, 0.42, 1.05), rootCF * CFrame.new(1.95, 0.45, 0.45) * CFrame.Angles(0, 0.28, 0), Enum.Material.Leather, Color3.fromRGB(122, 34, 46))
			addP("SideStackB", Vector3.new(1.22, 0.38, 0.96), rootCF * CFrame.new(1.92, 0.85, 0.42) * CFrame.Angles(0, -0.18, 0), Enum.Material.Leather, Color3.fromRGB(54, 78, 114))
		elseif kind == "stained_glass" then
			-- Pointed Gothic Cathedral Stained-Glass Lancet Arch with Rose Medallion & Stone Mullions!
			addP("GlassBase", Vector3.new(7.8, 1.4, 2.0), rootCF * CFrame.new(0, 0.7, 0), Enum.Material.Cobblestone, stoneDark)
			addP("GlassColL", Vector3.new(1.25, 9.6, 1.65), rootCF * CFrame.new(-3.15, 6.0, 0), Enum.Material.Slate, stoneMid, nil, 0, true)
			addP("GlassColR", Vector3.new(1.25, 9.6, 1.65), rootCF * CFrame.new(3.15, 6.0, 0), Enum.Material.Slate, stoneMid, nil, 0, true)
			addW("GlassHoodL", Vector3.new(1.75, 2.8, 3.8), rootCF * CFrame.new(-1.85, 11.9, 0) * CFrame.Angles(0, math.pi * 0.5, 0), Enum.Material.Slate, stoneRim, 0, true)
			addW("GlassHoodR", Vector3.new(1.75, 2.8, 3.8), rootCF * CFrame.new(1.85, 11.9, 0) * CFrame.Angles(0, -math.pi * 0.5, 0), Enum.Material.Slate, stoneLight, 0, true)
			local paneCol = if v == 2 then Color3.fromRGB(236, 142, 86) else winGlow
			addP("GlassMain", Vector3.new(5.1, 9.2, 0.36), rootCF * CFrame.new(0, 6.1, 0), Enum.Material.Neon, paneCol, nil, 0.22, true)
			addP("GlassRose", Vector3.new(0.46, 2.4, 2.4), rootCF * CFrame.new(0, 9.2, 0) * CFrame.Angles(0, math.pi * 0.5, 0), Enum.Material.Neon, Color3.fromRGB(244, 88, 108), Enum.PartType.Cylinder, 0.16, true)
			addP("MullionV", Vector3.new(0.28, 9.2, 0.62), rootCF * CFrame.new(0, 6.1, 0), Enum.Material.Metal, ironDark, nil, 0, true)
			addP("MullionH", Vector3.new(5.2, 0.28, 0.62), rootCF * CFrame.new(0, 5.8, 0), Enum.Material.Metal, ironDark, nil, 0, true)
		elseif kind == "ossuary_alcove" then
			-- Vaulted Subterranean Bone-Crypt Niche with Skull Medallions & Glowing Turquoise Soul-Tapers!
			addP("OssPlinth", Vector3.new(9.2, 1.1, 3.2), rootCF * CFrame.new(0, 0.55, 0), Enum.Material.Cobblestone, stoneDark)
			addP("OssBack", Vector3.new(8.6, 8.8, 1.2), rootCF * CFrame.new(0, 5.2, -0.85), Enum.Material.Cobblestone, stoneDark, nil, 0, true)
			addP("OssSideL", Vector3.new(1.35, 8.8, 2.8), rootCF * CFrame.new(-3.65, 5.2, 0), Enum.Material.Slate, stoneMid, nil, 0, true)
			addP("OssSideR", Vector3.new(1.35, 8.8, 2.8), rootCF * CFrame.new(3.65, 5.2, 0), Enum.Material.Slate, stoneMid, nil, 0, true)
			addW("OssHoodL", Vector3.new(3.0, 2.4, 4.4), rootCF * CFrame.new(-2.15, 10.6, 0) * CFrame.Angles(0, math.pi * 0.5, 0), Enum.Material.Slate, stoneRim, 0, true)
			addW("OssHoodR", Vector3.new(3.0, 2.4, 4.4), rootCF * CFrame.new(2.15, 10.6, 0) * CFrame.Angles(0, -math.pi * 0.5, 0), Enum.Material.Slate, stoneLight, 0, true)
			local boneIvory = Color3.fromRGB(186, 192, 198)
			for row = 0, 2 do
				local ry = 2.3 + row * 2.25
				addP("BoneShelf", Vector3.new(6.1, 0.32, 1.65), rootCF * CFrame.new(0, ry - 0.55, 0.15), Enum.Material.Slate, stoneMid)
				for sk = -2, 2 do
					addP("Skull_" .. row .. "_" .. sk, Vector3.new(0.82, 0.88, 0.78), rootCF * CFrame.new(sk * 1.15, ry + 0.08, 0.35), Enum.Material.SmoothPlastic, boneIvory, Enum.PartType.Ball)
				end
			end
			local soulCol = Color3.fromRGB(92, 232, 255)
			addP("SoulCandleL", Vector3.new(0.45, 0.68, 0.45), rootCF * CFrame.new(-3.65, 1.65, 1.45), Enum.Material.Neon, soulCol, Enum.PartType.Ball, 0.14)
			addP("SoulCandleR", Vector3.new(0.45, 0.68, 0.45), rootCF * CFrame.new(3.65, 1.65, 1.45), Enum.Material.Neon, soulCol, Enum.PartType.Ball, 0.14)
		elseif kind == "sarcophagus" then
			-- Stepped Limestone Catacomb Sarcophagus with Gabled Effigy Lid & Glowing Cyan Seal Seam!
			addP("SarcStep", Vector3.new(7.4, 0.55, 4.2), rootCF * CFrame.new(0, 0.28, 0), Enum.Material.Cobblestone, stoneDark)
			addP("SarcBox", Vector3.new(6.4, 2.0, 3.2), rootCF * CFrame.new(0, 1.52, 0), Enum.Material.Slate, stoneMid)
			addP("SarcSeam", Vector3.new(6.52, 0.16, 3.32), rootCF * CFrame.new(0, 2.52, 0), Enum.Material.Neon, Color3.fromRGB(82, 218, 248), nil, 0.18)
			addP("SarcLid", Vector3.new(6.8, 0.52, 3.55), rootCF * CFrame.new(0, 2.84, 0), Enum.Material.Slate, stoneRim)
			addP("EffigyV", Vector3.new(3.6, 0.26, 0.55), rootCF * CFrame.new(0, 3.20, 0), Enum.Material.Cobblestone, stoneLight)
			addP("EffigyH", Vector3.new(0.55, 0.26, 1.95), rootCF * CFrame.new(-0.95, 3.20, 0), Enum.Material.Cobblestone, stoneLight)
		else
			-- charred_pew: Sculpted Dark-Charred Gothic Cathedral Bench with Trefoil Ends & Smoldering Ember Edge!
			local charWood = Color3.fromRGB(36, 28, 28)
			local charLight = Color3.fromRGB(58, 42, 38)
			addP("PewSeat", Vector3.new(6.6, 0.38, 1.85), rootCF * CFrame.new(0, 1.48, 0), Enum.Material.WoodPlanks, charWood)
			addP("PewBack", Vector3.new(6.6, 1.75, 0.34), rootCF * CFrame.new(0, 2.42, -0.78) * CFrame.Angles(-0.12, 0, 0), Enum.Material.WoodPlanks, charLight)
			addP("PewKneeler", Vector3.new(6.2, 0.24, 0.72), rootCF * CFrame.new(0, 0.42, 0.92), Enum.Material.Wood, charWood)
			for _, ex in ipairs({ -3.28, 3.28 }) do
				addP("PewEnd", Vector3.new(0.38, 3.4, 2.05), rootCF * CFrame.new(ex, 1.7, 0), Enum.Material.Wood, charLight)
				addW("PewFinial", Vector3.new(0.42, 0.85, 0.95), rootCF * CFrame.new(ex, 3.72, -0.52), Enum.Material.Wood, charWood)
			end
			addP("PewEmber", Vector3.new(1.85, 0.14, 0.28), rootCF * CFrame.new(1.45, 3.22, -0.86), Enum.Material.Neon, Color3.fromRGB(255, 108, 48), nil, 0.18)
		end
	end

	local anchor = anchorPart or mkPart(model, "Anchor", Vector3.new(1, 1, 1), rootCF, Enum.Material.SmoothPlastic, stoneMid, nil, 1)
	model.PrimaryPart = anchor

	local shadowPart, shadowGui = addContactShadow(shadowsFolder, wx, wz, shW, shD)
	local markerGui: BillboardGui? = nil
	local markerLabel: TextLabel? = nil
	if markerGlyph and markerGlyph ~= "" then
		markerGui, markerLabel = addMarkerBillboard(anchor, markerGlyph, heightStuds * 0.62 + 3.0)
	end

	return {
		is3D = true,
		kind = kind,
		landmarkId = landmarkId,
		wx = wx,
		wz = wz,
		widthStuds = widthStuds,
		heightStuds = heightStuds,
		part = model,
		shadowCore = nil,
		shadowPart = shadowPart,
		shadowGui = shadowGui,
		markerGui = markerGui,
		markerLabel = markerLabel,
		pointLight = pointLight,
		baseLightBrightness = baseLightBrightness,
		lightPhase = hSeed * math.pi * 2,
		emitter = emitter,
		canOcclude = canOcclude,
		isAnimated = (#spinParts > 0 or #flameParts > 0),
		isWindGrass = false,
		isTreeSway = false,
		fadeParts = fadeParts,
		flameParts = flameParts,
		spinParts = spinParts,
		curFade = 0,
		variant = v,
	}
end

function GothicProps3D.setFlameVisible(pr: Prop3D, vis: boolean)
	if not pr.flameParts then return end
	for i = 1, #pr.flameParts do
		local fp = pr.flameParts[i]
		local wantTr = if vis then 0.16 else 1.0
		if fp.Transparency ~= wantTr then
			fp.Transparency = wantTr
		end
	end
end

function GothicProps3D.stepProp(pr: Prop3D, dt: number, animClock: number, heroX: number, heroZ: number)
	-- 1. Smooth Occlusion Fade (0.52 over ~0.15s whenever hero walks behind tall 3D roofs/tree crowns!)
	if pr.canOcclude and #pr.fadeParts > 0 then
		local coversHero = (pr.wz > heroZ + 0.5)
			and (pr.wz - heroZ < pr.heightStuds * 0.92)
			and (math.abs(pr.wx - heroX) < pr.widthStuds * 0.50)
		local targetFade = if coversHero then 0.56 else 0.0
		local cur = pr.curFade
		if math.abs(targetFade - cur) > 0.008 then
			local nxt = cur + (targetFade - cur) * math.min(1.0, dt * 16.0)
			pr.curFade = nxt
			for i = 1, #pr.fadeParts do
				local fe = pr.fadeParts[i]
				fe.part.Transparency = math.clamp(fe.baseTrans + nxt * (1 - fe.baseTrans), 0, 0.85)
			end
		elseif cur ~= targetFade then
			pr.curFade = targetFade
			for i = 1, #pr.fadeParts do
				local fe = pr.fadeParts[i]
				fe.part.Transparency = math.clamp(fe.baseTrans + targetFade * (1 - fe.baseTrans), 0, 0.85)
			end
		end
	end

	-- 2. Animated Rotating 3D Landmarks (Mill Waterwheel, Observatory Armillary Rings!)
	if #pr.spinParts > 0 then
		for i = 1, #pr.spinParts do
			local sp = pr.spinParts[i]
			local ang = animClock * sp.speed
			if sp.axis == "X" then
				sp.part.CFrame = sp.pivot * CFrame.Angles(ang, 0, 0)
			else
				sp.part.CFrame = sp.pivot * CFrame.Angles(0, ang, 0)
			end
		end
	end
end

return GothicProps3D
