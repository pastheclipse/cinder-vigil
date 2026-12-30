--!strict
--!optimize 2
-- POILandmarks3D.luau
-- Stylized 3D World POI Landmarks for "Cinder Vigil":
--   * Vigil Beacons: 14-stud (28-stud diameter) glowing capture boundary circle + 4 gothic corner rune pylons
--     + smooth expanding charge progress disc + clean floating progress bar
--   * Wandering Merchants: Sculpted dark-gothic crimson-and-gold canopy tent, oak counter, potion bottles,
--     gilded coffer, hanging amber lanterns, and warm ground ring
--   * Cursed Altars: 2-tier obsidian ritual dais, twin spiked obelisks, levitating spinning blood-eclipse crystal
--     reacting dynamically to Dormant / Active / Shattered states!
--   * Zero collision/physics cost, zero per-frame allocations, strict frustum culling.

local POILandmarks3D = {}

type BeaconVisual = {
	id: string,
	wx: number,
	wz: number,
	state: string,
	prog: number,
	folder: Folder,
	ringPart: Part,
	ringGui: SurfaceGui,
	outerStroke: UIStroke,
	innerFill: Frame,
	pylonTips: { Part },
	brazierFlame: Part,
	brazierHalo: Part,
	runeBands: { Part },
	beaconLight: PointLight,
	beaconEmbers: ParticleEmitter,
	billboard: BillboardGui,
	titleLbl: TextLabel,
	progBg: Frame,
	progFill: Frame,
	inView: boolean,
}

type MerchantVisual = {
	id: string,
	wx: number,
	wz: number,
	folder: Folder,
	ringGui: SurfaceGui,
	billboard: BillboardGui,
	lanterns: { Part },
	lanternChains: { Part },
	lanternPivots: { Vector3 },
	merchantLight: PointLight,
	inView: boolean,
}

type AltarVisual = {
	id: string,
	wx: number,
	wz: number,
	state: string,
	folder: Folder,
	ringGui: SurfaceGui,
	ringStroke: UIStroke,
	ringFill: Frame,
	crystalA: Part,
	crystalB: Part,
	runeStrips: { Part },
	crimsonCracks: { Part },
	altarLight: PointLight,
	billboard: BillboardGui,
	titleLbl: TextLabel,
	inView: boolean,
}

local rootFolder: Folder? = nil
local arenaOriginX = 0
local beacons: { [string]: BeaconVisual } = {}
local merchants: { [string]: MerchantVisual } = {}
local altars: { [string]: AltarVisual } = {}

local function makeStaticPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	mat: Enum.Material,
	color: Color3,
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
	p.Color = color
	p.Transparency = trans or 0
	if shape then p.Shape = shape end
	p.Parent = parent
	return p
end

local function makeStaticWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	mat: Enum.Material,
	color: Color3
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
	p.Color = color
	p.Parent = parent
	return p
end

local function makeGroundCircle(parent: Instance, name: string, wx: number, wz: number, diameter: number, yPos: number, strokeCol: Color3, strokeThick: number, fillTrans: number): (Part, SurfaceGui, UIStroke, Frame)
	local rp = makeStaticPart(parent, name, Vector3.new(diameter, 0.06, diameter), CFrame.new(wx, yPos, wz), Enum.Material.SmoothPlastic, Color3.new(0, 0, 0), nil, 1)

	local sg = Instance.new("SurfaceGui")
	sg.Name = "CircleGui"
	sg.Adornee = rp
	sg.Face = Enum.NormalId.Top
	sg.LightInfluence = 0
	sg.Brightness = 3.5
	sg.ZOffset = 0.045
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(384, 384)
	sg.Enabled = true
	sg.Parent = rp

	local outer = Instance.new("Frame")
	outer.AnchorPoint = Vector2.new(0.5, 0.5)
	outer.Position = UDim2.fromScale(0.5, 0.5)
	outer.Size = UDim2.fromScale(0.95, 0.95)
	outer.BackgroundTransparency = 1
	outer.BorderSizePixel = 0
	outer.Parent = sg
	local oc = Instance.new("UICorner")
	oc.CornerRadius = UDim.new(1, 0)
	oc.Parent = outer
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = strokeThick
	stroke.Color = strokeCol
	stroke.Transparency = 0.16
	stroke.Parent = outer

	local fill = Instance.new("Frame")
	fill.AnchorPoint = Vector2.new(0.5, 0.5)
	fill.Position = UDim2.fromScale(0.5, 0.5)
	fill.Size = UDim2.fromScale(0.94, 0.94)
	fill.BackgroundColor3 = strokeCol
	fill.BackgroundTransparency = fillTrans
	fill.BorderSizePixel = 0
	fill.Parent = sg
	local fc = Instance.new("UICorner")
	fc.CornerRadius = UDim.new(1, 0)
	fc.Parent = fill

	return rp, sg, stroke, fill
end

local function createBeaconVisual(parent: Folder, id: string, wx: number, wz: number): BeaconVisual
	local f = Instance.new("Folder")
	f.Name = "POI_Beacon_" .. id
	f.Parent = parent

	-- Exact 14-stud radius (28-stud diameter) capture circle!
	local ringPart, ringGui, outerStroke, innerFill = makeGroundCircle(
		f, "CaptureCircle", wx, wz, 28.4, 0.12, Color3.fromRGB(238, 184, 92), 7, 0.92
	)
	innerFill.Size = UDim2.fromScale(0.14, 0.14)

	-- 4 Gothic Corner Boundary Pylons at radius 13.8 studs + Carved Central Watchfire Pedestal (Dormant -> Charging -> Lit!)
	local pylonTips: { Part } = {}
	local stoneCol = Color3.fromRGB(64, 70, 82)
	local stoneLunar = Color3.fromRGB(118, 134, 156)
	local ironDark = Color3.fromRGB(40, 44, 54)
	local tipCol = Color3.fromRGB(238, 184, 92)
	for k = 0, 3 do
		local ang = k * (math.pi * 0.5) + math.pi * 0.25
		local px = wx + math.cos(ang) * 13.8
		local pz = wz + math.sin(ang) * 13.8
		makeStaticPart(f, "PylonBase_" .. k, Vector3.new(1.5, 0.7, 1.5), CFrame.new(px, 0.35, pz) * CFrame.Angles(0, ang, 0), Enum.Material.Cobblestone, stoneCol)
		makeStaticPart(f, "PylonShaft_" .. k, Vector3.new(0.9, 2.4, 0.9), CFrame.new(px, 1.8, pz) * CFrame.Angles(0, ang, 0), Enum.Material.Cobblestone, if k == 2 then stoneLunar else stoneCol)
		local tip = makeStaticPart(f, "PylonTip_" .. k, Vector3.new(0.65, 0.75, 0.65), CFrame.new(px, 3.25, pz) * CFrame.Angles(0, ang + 0.785, 0), Enum.Material.Neon, tipCol)
		table.insert(pylonTips, tip)
	end

	-- Carved Gothic Stone Watchfire Beacon Pedestal (changes live across Dormant -> Charging -> Lit!)
	makeStaticPart(f, "BeaconDais", Vector3.new(5.6, 0.55, 5.6), CFrame.new(wx, 0.28, wz), Enum.Material.Cobblestone, stoneCol)
	makeStaticPart(f, "BeaconPlinth", Vector3.new(3.2, 2.6, 3.2), CFrame.new(wx, 1.85, wz), Enum.Material.Cobblestone, stoneLunar:Lerp(stoneCol, 0.55))
	makeStaticPart(f, "BeaconBowl", Vector3.new(0.95, 3.6, 3.6), CFrame.new(wx, 3.55, wz) * CFrame.Angles(0, 0, math.pi * 0.5), Enum.Material.Metal, ironDark, Enum.PartType.Cylinder)
	local runeBands: { Part } = {}
	for _, off in ipairs({ { 0, 1.65 }, { 0, -1.65 }, { 1.65, 0 }, { -1.65, 0 } }) do
		local isX = (off[1] ~= 0)
		local band = makeStaticPart(
			f,
			"BeaconRune",
			if isX then Vector3.new(0.18, 1.6, 0.55) else Vector3.new(0.55, 1.6, 0.18),
			CFrame.new(wx + off[1], 1.85, wz + off[2]),
			Enum.Material.Neon,
			Color3.fromRGB(82, 74, 64)
		)
		table.insert(runeBands, band)
	end
	local brazierFlame = makeStaticPart(f, "BeaconFlameCore", Vector3.new(1.5, 2.0, 1.5), CFrame.new(wx, 4.75, wz), Enum.Material.Neon, Color3.fromRGB(255, 196, 86), Enum.PartType.Ball, 0.88)
	local brazierHalo = makeStaticPart(f, "BeaconFlameHalo", Vector3.new(2.2, 2.6, 2.2), CFrame.new(wx, 4.95, wz), Enum.Material.Neon, Color3.fromRGB(255, 134, 48), Enum.PartType.Ball, 0.94)
	local beaconLight = Instance.new("PointLight")
	beaconLight.Name = "BeaconFireLight"
	beaconLight.Color = Color3.fromRGB(255, 186, 88)
	beaconLight.Range = 28
	beaconLight.Brightness = 0
	beaconLight.Shadows = false
	beaconLight.Enabled = false
	beaconLight.Parent = brazierFlame

	local beaconEmbers = Instance.new("ParticleEmitter")
	beaconEmbers.Name = "BeaconEmbers"
	beaconEmbers.Color = ColorSequence.new(Color3.fromRGB(255, 224, 132), Color3.fromRGB(255, 128, 48))
	beaconEmbers.LightEmission = 1
	beaconEmbers.LightInfluence = 0
	beaconEmbers.Brightness = 3.6
	beaconEmbers.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.28), NumberSequenceKeypoint.new(1, 0) })
	beaconEmbers.Lifetime = NumberRange.new(0.9, 1.8)
	beaconEmbers.Speed = NumberRange.new(2.8, 5.8)
	beaconEmbers.SpreadAngle = Vector2.new(32, 32)
	beaconEmbers.EmissionDirection = Enum.NormalId.Top
	beaconEmbers.Rate = 0
	beaconEmbers.Enabled = false
	beaconEmbers.Parent = brazierFlame

	-- Floating status & progress bar above the beacon
	local anchor = makeStaticPart(f, "LabelAnchor", Vector3.new(0.4, 0.4, 0.4), CFrame.new(wx, 9.6, wz), Enum.Material.SmoothPlastic, stoneCol, nil, 1)
	local bb = Instance.new("BillboardGui")
	bb.Name = "BeaconHUD"
	bb.Adornee = anchor
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Size = UDim2.fromOffset(170, 42)
	bb.Enabled = true
	bb.Parent = anchor

	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.new(1, 0, 0, 20)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.GothamBold
	tl.TextSize = 13
	tl.TextColor3 = Color3.fromRGB(248, 214, 138)
	tl.TextStrokeTransparency = 0.20
	tl.Text = "◈ МАЯК ДОЗОРА (15с)"
	tl.Parent = bb

	local pBg = Instance.new("Frame")
	pBg.AnchorPoint = Vector2.new(0.5, 0)
	pBg.Position = UDim2.new(0.5, 0, 0, 23)
	pBg.Size = UDim2.fromOffset(118, 9)
	pBg.BackgroundColor3 = Color3.fromRGB(16, 18, 26)
	pBg.BorderSizePixel = 0
	pBg.Visible = false
	pBg.Parent = bb
	local ps = Instance.new("UIStroke")
	ps.Color = Color3.fromRGB(242, 198, 118)
	ps.Thickness = 1.5
	ps.Parent = pBg

	local pFill = Instance.new("Frame")
	pFill.Size = UDim2.fromScale(0, 1)
	pFill.BackgroundColor3 = Color3.fromRGB(255, 196, 82)
	pFill.BorderSizePixel = 0
	pFill.Parent = pBg

	return {
		id = id,
		wx = wx,
		wz = wz,
		state = "Dormant",
		prog = 0,
		folder = f,
		ringPart = ringPart,
		ringGui = ringGui,
		outerStroke = outerStroke,
		innerFill = innerFill,
		pylonTips = pylonTips,
		brazierFlame = brazierFlame,
		brazierHalo = brazierHalo,
		runeBands = runeBands,
		beaconLight = beaconLight,
		beaconEmbers = beaconEmbers,
		billboard = bb,
		titleLbl = tl,
		progBg = pBg,
		progFill = pFill,
		inView = true,
	}
end

local function createMerchantVisual(parent: Folder, id: string, wx: number, wz: number): MerchantVisual
	local f = Instance.new("Folder")
	f.Name = "POI_Merchant_" .. id
	f.Parent = parent

	-- Subtle warm interact circle (13.5-stud radius)
	local _, ringGui, stroke, _ = makeGroundCircle(
		f, "MerchantCircle", wx, wz, 24.0, 0.11, Color3.fromRGB(229, 192, 123), 5, 0.94
	)
	stroke.Transparency = 0.45

	local woodDark = Color3.fromRGB(64, 44, 32)
	local woodMid = Color3.fromRGB(98, 68, 46)
	local fabricRed = Color3.fromRGB(132, 34, 46)
	local fabricGold = Color3.fromRGB(214, 172, 92)
	local ironDark = Color3.fromRGB(52, 58, 68)
	local lanternCol = Color3.fromRGB(255, 206, 112)

	-- Ground timber deck & woven carpet
	makeStaticPart(f, "Deck", Vector3.new(11.6, 0.24, 8.8), CFrame.new(wx, 0.12, wz), Enum.Material.WoodPlanks, woodDark)
	makeStaticPart(f, "Rug", Vector3.new(9.2, 0.28, 6.2), CFrame.new(wx, 0.15, wz + 0.4), Enum.Material.Fabric, fabricRed)

	-- 4 Corner Timber Posts
	for _, off in ipairs({ { -4.8, -3.4 }, { 4.8, -3.4 }, { -4.8, 3.4 }, { 4.8, 3.4 } }) do
		makeStaticPart(f, "Post", Vector3.new(0.65, 6.4, 0.65), CFrame.new(wx + off[1], 3.2, wz + off[2]), Enum.Material.Wood, woodDark)
	end

	-- Pitched Crimson-and-Gold Gothic Canopy Roof
	makeStaticWedge(f, "RoofFront", Vector3.new(11.4, 2.8, 4.4), CFrame.new(wx, 7.6, wz + 2.2) * CFrame.Angles(0, math.pi, 0), Enum.Material.Fabric, fabricRed)
	makeStaticWedge(f, "RoofBack", Vector3.new(11.4, 2.8, 4.4), CFrame.new(wx, 7.6, wz - 2.2), Enum.Material.Fabric, fabricRed)
	makeStaticPart(f, "RoofRidge", Vector3.new(11.8, 0.48, 0.62), CFrame.new(wx, 9.05, wz), Enum.Material.Metal, fabricGold)
	makeStaticPart(f, "RoofTrimF", Vector3.new(11.6, 0.42, 0.35), CFrame.new(wx, 6.25, wz + 4.35), Enum.Material.Neon, fabricGold)
	makeStaticPart(f, "RoofStripeL", Vector3.new(1.4, 2.9, 8.6), CFrame.new(wx - 2.6, 7.55, wz), Enum.Material.Fabric, fabricGold)
	makeStaticPart(f, "RoofStripeR", Vector3.new(1.4, 2.9, 8.6), CFrame.new(wx + 2.6, 7.55, wz), Enum.Material.Fabric, fabricGold)

	-- Oak Merchant Counter + Gilded Coffer + Glowing Potion Vials
	makeStaticPart(f, "Counter", Vector3.new(8.2, 2.3, 2.2), CFrame.new(wx, 1.25, wz - 1.2), Enum.Material.Wood, woodMid)
	makeStaticPart(f, "CounterTop", Vector3.new(8.6, 0.32, 2.5), CFrame.new(wx, 2.50, wz - 1.2), Enum.Material.WoodPlanks, woodDark)
	makeStaticPart(f, "Coffer", Vector3.new(2.2, 1.35, 1.4), CFrame.new(wx - 2.2, 3.30, wz - 1.2), Enum.Material.Metal, fabricGold)
	makeStaticPart(f, "CofferBand", Vector3.new(2.3, 0.30, 1.5), CFrame.new(wx - 2.2, 3.45, wz - 1.2), Enum.Material.Neon, lanternCol)
	makeStaticPart(f, "PotionRed", Vector3.new(0.95, 0.55, 0.55), CFrame.new(wx + 1.2, 3.12, wz - 1.1) * CFrame.Angles(0, 0, math.pi * 0.5), Enum.Material.Neon, Color3.fromRGB(255, 62, 92), Enum.PartType.Cylinder)
	makeStaticPart(f, "PotionTeal", Vector3.new(0.85, 0.52, 0.52), CFrame.new(wx + 2.2, 3.08, wz - 1.3) * CFrame.Angles(0, 0, math.pi * 0.5), Enum.Material.Neon, Color3.fromRGB(76, 224, 198), Enum.PartType.Cylinder)
	makeStaticPart(f, "PotionGold", Vector3.new(0.82, 0.50, 0.50), CFrame.new(wx + 3.1, 3.06, wz - 1.0) * CFrame.Angles(0, 0, math.pi * 0.5), Enum.Material.Neon, Color3.fromRGB(255, 206, 86), Enum.PartType.Cylinder)

	-- Side Wagon Crate & Wheel accent
	makeStaticPart(f, "Crate", Vector3.new(2.1, 1.9, 2.1), CFrame.new(wx + 4.0, 1.05, wz + 1.6), Enum.Material.Wood, woodMid)
	makeStaticPart(f, "Wheel", Vector3.new(0.35, 2.4, 2.4), CFrame.new(wx - 5.3, 1.25, wz - 0.8), Enum.Material.Metal, ironDark, Enum.PartType.Cylinder)

	-- Twin Hanging Glowing Lanterns with Pendulum Sway Pivot & Warm Canopy Light
	local lanterns: { Part } = {}
	local lanternChains: { Part } = {}
	local lanternPivots: { Vector3 } = {}
	for _, lx in ipairs({ -4.5, 4.5 }) do
		local pivot = Vector3.new(wx + lx, 6.25, wz + 3.6)
		table.insert(lanternPivots, pivot)
		local chain = makeStaticPart(f, "LanternChain", Vector3.new(0.14, 1.2, 0.14), CFrame.new(wx + lx, 5.65, wz + 3.6), Enum.Material.Metal, ironDark)
		local orb = makeStaticPart(f, "LanternOrb", Vector3.new(0.95, 1.15, 0.95), CFrame.new(wx + lx, 4.78, wz + 3.6), Enum.Material.Neon, lanternCol, Enum.PartType.Ball)
		table.insert(lanternChains, chain)
		table.insert(lanterns, orb)
	end
	local merchantLight = Instance.new("PointLight")
	merchantLight.Name = "MerchantLanternLight"
	merchantLight.Color = Color3.fromRGB(255, 188, 96)
	merchantLight.Range = 24
	merchantLight.Brightness = 2.0
	merchantLight.Shadows = false
	merchantLight.Enabled = true
	merchantLight.Parent = lanterns[1]

	-- Floating Label
	local anchor = makeStaticPart(f, "LabelAnchor", Vector3.new(0.4, 0.4, 0.4), CFrame.new(wx, 11.2, wz), Enum.Material.SmoothPlastic, woodDark, nil, 1)
	local bb = Instance.new("BillboardGui")
	bb.Name = "MerchantHUD"
	bb.Adornee = anchor
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Size = UDim2.fromOffset(172, 28)
	bb.Enabled = true
	bb.Parent = anchor

	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.GothamBold
	tl.TextSize = 13
	tl.TextColor3 = Color3.fromRGB(108, 232, 206)
	tl.TextStrokeTransparency = 0.20
	tl.Text = "[ E ]  ТОРГОВЕЦ  ◈"
	tl.Parent = bb

	return {
		id = id,
		wx = wx,
		wz = wz,
		folder = f,
		ringGui = ringGui,
		billboard = bb,
		lanterns = lanterns,
		lanternChains = lanternChains,
		lanternPivots = lanternPivots,
		merchantLight = merchantLight,
		inView = true,
	}
end

local function createAltarVisual(parent: Folder, id: string, wx: number, wz: number): AltarVisual
	local f = Instance.new("Folder")
	f.Name = "POI_Altar_" .. id
	f.Parent = parent

	local dormantCol = Color3.fromRGB(132, 108, 158)
	local _, ringGui, ringStroke, ringFill = makeGroundCircle(
		f, "AltarCircle", wx, wz, 24.0, 0.12, dormantCol, 6, 0.93
	)

	local obsDark = Color3.fromRGB(30, 26, 38)
	local obsMid = Color3.fromRGB(54, 46, 66)

	-- 2-Tier Obsidian Ritual Dais + Carved Altar Slab + Crimson Ritual Cracks
	makeStaticPart(f, "DaisLower", Vector3.new(9.8, 0.55, 9.8), CFrame.new(wx, 0.28, wz), Enum.Material.Slate, obsDark)
	makeStaticPart(f, "DaisUpper", Vector3.new(7.0, 0.60, 7.0), CFrame.new(wx, 0.85, wz), Enum.Material.Slate, obsMid)
	makeStaticPart(f, "AltarBase", Vector3.new(4.2, 2.20, 2.4), CFrame.new(wx, 2.25, wz), Enum.Material.Slate, obsDark)
	makeStaticPart(f, "AltarTop", Vector3.new(4.9, 0.45, 2.9), CFrame.new(wx, 3.55, wz), Enum.Material.Metal, obsMid)

	local crimsonCracks: { Part } = {}
	local crackSpecs = {
		{ ox = -2.4, oy = 0.58, oz = 2.4, sx = 0.22, sy = 0.08, sz = 3.8, yaw = 0.72 },
		{ ox = 2.4, oy = 0.58, oz = 2.4, sx = 0.22, sy = 0.08, sz = 3.8, yaw = -0.72 },
		{ ox = -2.2, oy = 0.58, oz = -2.2, sx = 0.22, sy = 0.08, sz = 3.4, yaw = -0.78 },
		{ ox = 2.2, oy = 0.58, oz = -2.2, sx = 0.22, sy = 0.08, sz = 3.4, yaw = 0.78 },
		{ ox = -0.9, oy = 2.25, oz = 1.24, sx = 0.16, sy = 1.85, sz = 0.12, yaw = 0.15 },
		{ ox = 0.9, oy = 2.25, oz = 1.24, sx = 0.16, sy = 1.85, sz = 0.12, yaw = -0.15 },
	}
	for idx, cs in ipairs(crackSpecs) do
		local ck = makeStaticPart(
			f,
			"AltarCrimsonCrack_" .. idx,
			Vector3.new(cs.sx, cs.sy, cs.sz),
			CFrame.new(wx + cs.ox, cs.oy, wz + cs.oz) * CFrame.Angles(0, cs.yaw, 0),
			Enum.Material.Neon,
			Color3.fromRGB(118, 42, 66)
		)
		table.insert(crimsonCracks, ck)
	end

	local altarLight = Instance.new("PointLight")
	altarLight.Name = "AltarCrimsonLight"
	altarLight.Color = Color3.fromRGB(255, 58, 92)
	altarLight.Range = 22
	altarLight.Brightness = 0.8
	altarLight.Shadows = false
	altarLight.Enabled = true
	altarLight.Parent = crimsonCracks[1]

	-- Twin Flanking Spiked Obsidian Obelisks with Neon Ritual Runes
	local runeStrips: { Part } = {}
	for _, side in ipairs({ -1, 1 }) do
		local ox = wx + side * 4.4
		local oz = wz - 1.8
		makeStaticPart(f, "ObeliskBase", Vector3.new(1.8, 1.0, 1.8), CFrame.new(ox, 0.95, oz), Enum.Material.SmoothPlastic, obsDark)
		makeStaticPart(f, "ObeliskShaft", Vector3.new(1.3, 6.2, 1.3), CFrame.new(ox, 4.5, oz), Enum.Material.SmoothPlastic, obsDark)
		makeStaticWedge(f, "ObeliskTip", Vector3.new(1.2, 2.1, 1.2), CFrame.new(ox, 8.6, oz) * CFrame.Angles(0, if side > 0 then 0 else math.pi, 0), Enum.Material.SmoothPlastic, obsMid)
		local strip = makeStaticPart(f, "ObeliskRune", Vector3.new(0.32, 4.8, 1.42), CFrame.new(ox, 4.5, oz), Enum.Material.Neon, dormantCol)
		table.insert(runeStrips, strip)
	end

	-- Levitating Spinning Blood-Eclipse Crystal (2 intersecting prisms)
	local crystalA = makeStaticPart(f, "CrystalA", Vector3.new(1.55, 2.85, 1.55), CFrame.new(wx, 6.2, wz) * CFrame.Angles(0.45, 0, 0.45), Enum.Material.Neon, dormantCol)
	local crystalB = makeStaticPart(f, "CrystalB", Vector3.new(1.15, 2.20, 1.15), CFrame.new(wx, 6.2, wz) * CFrame.Angles(-0.45, 0.785, -0.45), Enum.Material.Neon, Color3.fromRGB(255, 210, 224))

	-- Floating Label
	local anchor = makeStaticPart(f, "LabelAnchor", Vector3.new(0.4, 0.4, 0.4), CFrame.new(wx, 11.4, wz), Enum.Material.SmoothPlastic, obsDark, nil, 1)
	local bb = Instance.new("BillboardGui")
	bb.Name = "AltarHUD"
	bb.Adornee = anchor
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Size = UDim2.fromOffset(186, 28)
	bb.Enabled = true
	bb.Parent = anchor

	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.GothamBold
	tl.TextSize = 13
	tl.TextColor3 = Color3.fromRGB(182, 158, 208)
	tl.TextStrokeTransparency = 0.20
	tl.Text = "▲ АЛТАРЬ (ВОЛНА 4+)"
	tl.Parent = bb

	return {
		id = id,
		wx = wx,
		wz = wz,
		state = "Dormant",
		folder = f,
		ringGui = ringGui,
		ringStroke = ringStroke,
		ringFill = ringFill,
		crystalA = crystalA,
		crystalB = crystalB,
		runeStrips = runeStrips,
		crimsonCracks = crimsonCracks,
		altarLight = altarLight,
		billboard = bb,
		titleLbl = tl,
		inView = true,
	}
end

function POILandmarks3D.init(parentFolder: Folder)
	if rootFolder and rootFolder.Parent then
		rootFolder:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = "POILandmarks3D"
	f.Parent = parentFolder
	rootFolder = f
end

function POILandmarks3D.clear()
	for _, b in pairs(beacons) do
		if b.folder and b.folder.Parent then b.folder:Destroy() end
	end
	table.clear(beacons)
	for _, m in pairs(merchants) do
		if m.folder and m.folder.Parent then m.folder:Destroy() end
	end
	table.clear(merchants)
	for _, a in pairs(altars) do
		if a.folder and a.folder.Parent then a.folder:Destroy() end
	end
	table.clear(altars)
end

function POILandmarks3D.setArenaOrigin(originX: number)
	if arenaOriginX ~= originX then
		arenaOriginX = originX
		POILandmarks3D.clear()
	end
end

function POILandmarks3D.sync(poi: any, originX: number)
	if not rootFolder or not poi then
		return
	end
	if arenaOriginX ~= originX then
		arenaOriginX = originX
		POILandmarks3D.clear()
	end

	-- 1. Beacons (14-stud capture circles)
	for _, b in ipairs(poi.beacons or {}) do
		local id = tostring(b.id)
		local wx = originX + (b.x or 0)
		local wz = b.z or 0
		local vis = beacons[id]
		if vis and (math.abs(vis.wx - wx) > 0.5 or math.abs(vis.wz - wz) > 0.5) then
			if vis.folder and vis.folder.Parent then vis.folder:Destroy() end
			vis = nil
		end
		if not vis then
			vis = createBeaconVisual(rootFolder, id, wx, wz)
			beacons[id] = vis
		end
		local st = tostring(b.state or "Dormant")
		local prog = math.clamp(tonumber(b.prog) or 0, 0, 1)
		vis.state = st
		vis.prog = prog

		if st == "Lit" or st == "Claimed" then
			local litCol = Color3.fromRGB(108, 232, 186)
			vis.outerStroke.Color = litCol
			vis.outerStroke.Transparency = 0.36
			vis.innerFill.BackgroundColor3 = litCol
			vis.innerFill.BackgroundTransparency = 0.93
			vis.innerFill.Size = UDim2.fromScale(0.94, 0.94)
			for _, tip in ipairs(vis.pylonTips) do tip.Color = litCol end
			for _, band in ipairs(vis.runeBands) do band.Color = litCol end
			vis.brazierFlame.Color = Color3.fromRGB(172, 255, 222)
			vis.brazierFlame.Transparency = 0.04
			vis.brazierFlame.Size = Vector3.new(2.1, 2.9, 2.1)
			vis.brazierHalo.Color = litCol
			vis.brazierHalo.Transparency = 0.52
			vis.brazierHalo.Size = Vector3.new(3.1, 3.8, 3.1)
			vis.beaconLight.Color = litCol
			vis.beaconLight.Brightness = 2.6
			vis.beaconLight.Enabled = vis.inView
			vis.beaconEmbers.Color = ColorSequence.new(Color3.fromRGB(186, 255, 232), litCol)
			vis.beaconEmbers.Rate = 10
			vis.beaconEmbers.Enabled = vis.inView
			vis.billboard.Enabled = false
		elseif st == "Charging" then
			local chCol = Color3.fromRGB(255, 204, 88)
			vis.outerStroke.Color = chCol
			vis.outerStroke.Transparency = 0.04
			vis.innerFill.BackgroundColor3 = chCol
			vis.innerFill.BackgroundTransparency = 0.80
			local s = 0.14 + prog * 0.80
			vis.innerFill.Size = UDim2.fromScale(s, s)
			for _, tip in ipairs(vis.pylonTips) do tip.Color = Color3.fromRGB(255, 232, 148) end
			for _, band in ipairs(vis.runeBands) do band.Color = chCol end
			local fSc = 0.55 + prog * 0.85
			vis.brazierFlame.Color = Color3.fromRGB(255, 224, 128)
			vis.brazierFlame.Transparency = math.clamp(0.45 - prog * 0.42, 0.02, 0.45)
			vis.brazierFlame.Size = Vector3.new(1.5 * fSc, 2.1 * fSc, 1.5 * fSc)
			vis.brazierHalo.Color = Color3.fromRGB(255, 134, 48)
			vis.brazierHalo.Transparency = math.clamp(0.75 - prog * 0.28, 0.42, 0.75)
			vis.brazierHalo.Size = Vector3.new(2.3 * fSc, 2.9 * fSc, 2.3 * fSc)
			vis.beaconLight.Color = Color3.fromRGB(255, 184, 78)
			vis.beaconLight.Brightness = 0.9 + prog * 1.9
			vis.beaconLight.Enabled = vis.inView
			vis.beaconEmbers.Color = ColorSequence.new(Color3.fromRGB(255, 226, 134), Color3.fromRGB(255, 126, 48))
			vis.beaconEmbers.Rate = math.floor(5 + prog * 11)
			vis.beaconEmbers.Enabled = vis.inView
			vis.billboard.Enabled = vis.inView
			vis.progBg.Visible = true
			vis.progFill.Size = UDim2.fromScale(prog, 1)
			vis.titleLbl.Text = string.format("🔥 МАЯК: %d%%", math.floor(prog * 100 + 0.5))
			vis.titleLbl.TextColor3 = Color3.fromRGB(255, 232, 138)
		else
			local dormCol = Color3.fromRGB(238, 184, 92)
			vis.outerStroke.Color = dormCol
			vis.outerStroke.Transparency = 0.22
			vis.innerFill.BackgroundColor3 = dormCol
			vis.innerFill.BackgroundTransparency = 0.93
			vis.innerFill.Size = UDim2.fromScale(0.14, 0.14)
			for _, tip in ipairs(vis.pylonTips) do tip.Color = dormCol end
			for _, band in ipairs(vis.runeBands) do band.Color = Color3.fromRGB(76, 70, 62) end
			vis.brazierFlame.Transparency = 0.92
			vis.brazierHalo.Transparency = 0.96
			vis.beaconLight.Brightness = 0
			vis.beaconLight.Enabled = false
			vis.beaconEmbers.Rate = 0
			vis.beaconEmbers.Enabled = false
			vis.billboard.Enabled = vis.inView
			vis.progBg.Visible = false
			vis.titleLbl.Text = "◈ МАЯК ДОЗОРА (15с)"
			vis.titleLbl.TextColor3 = Color3.fromRGB(242, 206, 138)
		end
	end

	-- 2. Wandering Merchants
	for _, m in ipairs(poi.merchants or {}) do
		local id = tostring(m.id)
		local wx = originX + (m.x or 0)
		local wz = m.z or 0
		local vis = merchants[id]
		if vis and (math.abs(vis.wx - wx) > 0.5 or math.abs(vis.wz - wz) > 0.5) then
			if vis.folder and vis.folder.Parent then vis.folder:Destroy() end
			vis = nil
		end
		if not vis then
			merchants[id] = createMerchantVisual(rootFolder, id, wx, wz)
		end
	end

	-- 3. Cursed Altars
	for _, a in ipairs(poi.altars or {}) do
		local id = tostring(a.id)
		local wx = originX + (a.x or 0)
		local wz = a.z or 0
		local vis = altars[id]
		if vis and (math.abs(vis.wx - wx) > 0.5 or math.abs(vis.wz - wz) > 0.5) then
			if vis.folder and vis.folder.Parent then vis.folder:Destroy() end
			vis = nil
		end
		if not vis then
			vis = createAltarVisual(rootFolder, id, wx, wz)
			altars[id] = vis
		end
		local st = tostring(a.state or "Dormant")
		if vis.state ~= st then
			vis.state = st
			if st == "Active" then
				local actCol = Color3.fromRGB(255, 56, 92)
				vis.ringStroke.Color = actCol
				vis.ringStroke.Transparency = 0.10
				vis.ringFill.BackgroundColor3 = actCol
				vis.ringFill.BackgroundTransparency = 0.88
				vis.crystalA.Transparency = 0
				vis.crystalB.Transparency = 0
				vis.crystalA.Color = actCol
				for _, strip in ipairs(vis.runeStrips) do strip.Color = actCol end
				for _, ck in ipairs(vis.crimsonCracks) do ck.Color = actCol; ck.Transparency = 0.0 end
				vis.altarLight.Color = actCol
				vis.altarLight.Brightness = 2.4
				vis.altarLight.Enabled = vis.inView
				vis.titleLbl.Text = "[ E ]  ПРОКЛЯТЫЙ АЛТАРЬ  ▲"
				vis.titleLbl.TextColor3 = Color3.fromRGB(255, 86, 118)
				vis.billboard.Enabled = vis.inView
			elseif st == "Shattered" then
				local deadCol = Color3.fromRGB(64, 68, 78)
				vis.ringStroke.Color = deadCol
				vis.ringStroke.Transparency = 0.72
				vis.ringFill.BackgroundTransparency = 0.98
				vis.crystalA.Transparency = 1
				vis.crystalB.Transparency = 1
				for _, strip in ipairs(vis.runeStrips) do strip.Color = deadCol end
				for _, ck in ipairs(vis.crimsonCracks) do ck.Color = deadCol; ck.Transparency = 0.45 end
				vis.altarLight.Enabled = false
				vis.billboard.Enabled = false
			else
				local dormCol = Color3.fromRGB(132, 108, 158)
				vis.ringStroke.Color = dormCol
				vis.ringStroke.Transparency = 0.36
				vis.ringFill.BackgroundColor3 = dormCol
				vis.ringFill.BackgroundTransparency = 0.94
				vis.crystalA.Transparency = 0.15
				vis.crystalB.Transparency = 0.25
				vis.crystalA.Color = dormCol
				for _, strip in ipairs(vis.runeStrips) do strip.Color = dormCol end
				for _, ck in ipairs(vis.crimsonCracks) do ck.Color = Color3.fromRGB(118, 42, 66); ck.Transparency = 0.12 end
				vis.altarLight.Color = Color3.fromRGB(186, 58, 92)
				vis.altarLight.Brightness = 0.85
				vis.altarLight.Enabled = vis.inView
				vis.titleLbl.Text = "▲ АЛТАРЬ (ВОЛНА 4+)"
				vis.titleLbl.TextColor3 = Color3.fromRGB(182, 158, 208)
				vis.billboard.Enabled = vis.inView
			end
		end
	end
end

function POILandmarks3D.step(clock: number, focusX: number, focusZ: number)
	if not rootFolder then return end

	for _, b in pairs(beacons) do
		local inView = (math.abs(b.wx - focusX) <= 84 and math.abs(b.wz - focusZ) <= 68)
		if b.inView ~= inView then
			b.inView = inView
			b.ringGui.Enabled = inView
			b.billboard.Enabled = inView and (b.state ~= "Lit" and b.state ~= "Claimed")
			local hasFire = (b.state == "Charging" or b.state == "Lit" or b.state == "Claimed")
			b.beaconLight.Enabled = inView and hasFire
			b.beaconEmbers.Enabled = inView and hasFire
		end
		if inView then
			if b.state == "Charging" then
				b.outerStroke.Transparency = 0.04 + math.abs(math.sin(clock * 6.0)) * 0.22
				local pulse = math.sin(clock * 8.0 + b.wx) * 0.18
				b.brazierFlame.CFrame = CFrame.new(b.wx, 4.75 + pulse * 0.6, b.wz)
				b.brazierHalo.CFrame = CFrame.new(b.wx, 4.95 - pulse * 0.4, b.wz)
			elseif b.state == "Lit" or b.state == "Claimed" then
				local pulse = math.sin(clock * 5.4 + b.wx) * 0.14
				b.brazierFlame.CFrame = CFrame.new(b.wx, 4.90 + pulse, b.wz)
				b.brazierHalo.CFrame = CFrame.new(b.wx, 5.10 - pulse * 0.6, b.wz)
			end
		end
	end

	for _, m in pairs(merchants) do
		local inView = (math.abs(m.wx - focusX) <= 84 and math.abs(m.wz - focusZ) <= 68)
		if m.inView ~= inView then
			m.inView = inView
			m.ringGui.Enabled = inView
			m.billboard.Enabled = inView
			m.merchantLight.Enabled = inView
		end
		if inView then
			-- Gentle warm swaying hanging lanterns on the Merchant Cart/Tent!
			for idx = 1, #m.lanterns do
				local pivot = m.lanternPivots[idx]
				local swing = math.sin(clock * 1.85 + idx * 1.4 + m.wx * 0.05) * 0.16
				local swingCF = CFrame.new(pivot) * CFrame.Angles(0, 0, swing)
				m.lanternChains[idx].CFrame = swingCF * CFrame.new(0, -0.60, 0)
				m.lanterns[idx].CFrame = swingCF * CFrame.new(0, -1.48, 0)
			end
			m.merchantLight.Brightness = 1.9 + math.sin(clock * 4.2 + m.wx) * 0.18
		end
	end

	for _, a in pairs(altars) do
		local inView = (math.abs(a.wx - focusX) <= 84 and math.abs(a.wz - focusZ) <= 68)
		if a.inView ~= inView then
			a.inView = inView
			a.ringGui.Enabled = inView
			a.billboard.Enabled = inView and (a.state ~= "Shattered")
			a.altarLight.Enabled = inView and (a.state ~= "Shattered")
		end
		if inView and a.state ~= "Shattered" then
			local spd = if a.state == "Active" then 1.8 else 0.55
			local bob = math.sin(clock * (spd * 1.6)) * (if a.state == "Active" then 0.55 else 0.22)
			local basePos = CFrame.new(a.wx, 6.2 + bob, a.wz)
			a.crystalA.CFrame = basePos * CFrame.Angles(0.45, clock * spd, 0.45)
			a.crystalB.CFrame = basePos * CFrame.Angles(-0.45, -clock * spd * 1.35, -0.45)
			if a.state == "Active" then
				a.altarLight.Brightness = 2.1 + math.sin(clock * 5.0 + a.wx) * 0.45
			end
		end
	end
end

function POILandmarks3D.getCounts(): (number, number, number)
	local bc, mc, ac = 0, 0, 0
	for _ in pairs(beacons) do bc += 1 end
	for _ in pairs(merchants) do mc += 1 end
	for _ in pairs(altars) do ac += 1 end
	return bc, mc, ac
end

return POILandmarks3D
