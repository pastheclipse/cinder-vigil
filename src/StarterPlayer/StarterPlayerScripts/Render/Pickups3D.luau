--!strict
--!optimize 2
-- Pickups3D.luau
-- Pooled 3D Gothic World Pickups for "Cinder Vigil" (ZERO Instance.new / Destroy in hot loops,
-- single-pass workspace:BulkMoveTo per frame, strict frustum culling, 3D curved magnetism arcs):
--   * xp1..xp4: Faceted 3D rotating Soul Crystals (distinct shapes, metallic filigree collars, tier glow)
--   * gold: Spinning embossed 3D gilded Florin coin
--   * crystal: 3-spire spinning Amethyst Soul Crystal cluster
--   * chicken: 3D Gothic Ruby Elixir Flask (glass ampoule, neon crimson core, silver collar, cork)
--   * magnet: Spinning 3D Runic Lodestone with dual tilted orbiting neon rings
--   * nuke: Radiant 3D Sunburst Dawn Reliquary with intersecting light cross-halos
--   * floor_passive: Carved gothic relic pedestal + levitating golden diamond + sky-beam
--   * chest: Real generated 3D Gothic Reliquary Chest (from ReplicatedStorage.Assets.Pickups.GothicReliquaryChest)
--            with sculpted fallback, animated breathing lid, tall golden sky-beam & pulsing ground rune ring!

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RenderFolder = script.Parent
local ObjectPool = require(RenderFolder:WaitForChild("ObjectPool"))

local Pickups3D = {}

local VFXControllerRef: any = nil
local pickupsFolder: Folder? = nil

type PartSpec = {
	part: BasePart,
	localCF: CFrame,
	baseSize: Vector3,
	role: string?, -- "spin" | "ringA" | "ringB" | "beam" | "halo" | "lid" | "base"
}

type PickupVisual = {
	kind: string,
	model: Model,
	parts: { PartSpec },
	color: Color3,
	baseY: number,
	spinSpeed: number,
	bobAmp: number,
	inWorld: boolean,
}

type ActivePickup = {
	uid: any,
	kind: string,
	wx: number,
	wz: number,
	visual: PickupVisual?,
	trailTimer: number,
	phase: number,
}

type MagnetFlight = {
	visual: PickupVisual,
	kind: string,
	startX: number,
	startZ: number,
	popX: number,
	popZ: number,
	color: Color3,
	age: number,
	life: number,
	trailAccum: number,
	spinOff: number,
}

local CULL_X = 56
local CULL_Z = 44
local BEACON_CULL_X = 88
local BEACON_CULL_Z = 72
local HIDDEN_CF = CFrame.new(0, -180, 0)

local pools: { [string]: any } = {}
local activeMap: { [any]: ActivePickup } = {}
local activeFlights: { MagnetFlight } = {}

-- Reusable BulkMoveTo scratch buffers (zero GC per frame)
local bulkParts: { BasePart } = table.create(320)
local bulkCFrames: { CFrame } = table.create(320)

local KIND_COLORS: { [string]: Color3 } = {
	xp1 = Color3.fromRGB(76, 224, 255),
	xp2 = Color3.fromRGB(76, 242, 152),
	xp3 = Color3.fromRGB(255, 68, 128),
	xp4 = Color3.fromRGB(255, 212, 92),
	gold = Color3.fromRGB(255, 212, 76),
	crystal = Color3.fromRGB(186, 108, 255),
	chicken = Color3.fromRGB(255, 72, 98),
	magnet = Color3.fromRGB(168, 126, 255),
	nuke = Color3.fromRGB(255, 236, 156),
	floor_passive = Color3.fromRGB(245, 198, 92),
	chest = Color3.fromRGB(255, 206, 84),
}

local function normalizeKind(kind: string?): string
	if not kind or kind == "" then return "xp1" end
	if KIND_COLORS[kind] then return kind end
	return "xp1"
end

local function ensureFolder(): Folder
	if pickupsFolder and pickupsFolder.Parent then
		return pickupsFolder
	end
	local aw = workspace:FindFirstChild("AsciiWorld")
	if not aw then
		aw = Instance.new("Folder")
		aw.Name = "AsciiWorld"
		aw.Parent = workspace
	end
	local f = aw:FindFirstChild("Pickups3D")
	if not f then
		f = Instance.new("Folder")
		f.Name = "Pickups3D"
		f.Parent = aw
	end
	pickupsFolder = f :: Folder
	return pickupsFolder :: Folder
end

local function makePart(
	parent: Instance,
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = HIDDEN_CF
	p.Parent = parent
	return p
end

local function addSpec(specs: { PartSpec }, part: BasePart, localCF: CFrame, role: string?)
	table.insert(specs, {
		part = part,
		localCF = localCF,
		baseSize = part.Size,
		role = role or "spin",
	})
end

-- Crisp hollow SurfaceGui ground ring (NEVER a solid neon pancake!)
local function makeGroundRing(parent: Instance, diameter: number, color: Color3, strokeThickness: number?): Part
	local p = makePart(parent, "GroundHalo", Enum.PartType.Block, Vector3.new(diameter, 0.05, diameter), color, Enum.Material.SmoothPlastic, 1)
	local sg = Instance.new("SurfaceGui")
	sg.Adornee = p
	sg.Face = Enum.NormalId.Top
	sg.LightInfluence = 0
	sg.Brightness = 2.6
	sg.ZOffset = 2
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(96, 96)
	sg.Parent = p

	local fr = Instance.new("Frame")
	fr.AnchorPoint = Vector2.new(0.5, 0.5)
	fr.Position = UDim2.fromScale(0.5, 0.5)
	fr.Size = UDim2.fromScale(0.84, 0.84)
	fr.BackgroundColor3 = color
	fr.BackgroundTransparency = 0.91
	fr.BorderSizePixel = 0
	fr.Parent = sg
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = fr
	local st = Instance.new("UIStroke")
	st.Color = color
	st.Thickness = strokeThickness or 5
	st.Transparency = 0.14
	st.Parent = fr
	return p
end

-- Helper: faceted gothic crystal jewel built from sharp pointed twin pyramids + metallic filigree collar + hollow ground ring
local function buildXpCrystal(kind: string, parent: Folder): PickupVisual
	local m = Instance.new("Model")
	m.Name = "Pickup3D_" .. kind
	m.Parent = parent

	local specs: { PartSpec } = {}
	local col = KIND_COLORS[kind] or KIND_COLORS.xp1
	local coreCol = col:Lerp(Color3.new(1, 1, 1), 0.32)
	local rimMetal = if kind == "xp4" then Color3.fromRGB(238, 198, 96)
		elseif kind == "xp3" then Color3.fromRGB(214, 174, 108)
		elseif kind == "xp2" then Color3.fromRGB(168, 192, 186)
		else Color3.fromRGB(142, 168, 196)

	local scale = if kind == "xp4" then 1.42 elseif kind == "xp3" then 1.20 elseif kind == "xp2" then 1.02 else 0.84
	local w = 0.62 * scale

	-- Sharp 3D octahedron-style faceted diamond (rotated cube tilted onto vertex!)
	local outerGem = makePart(m, "CrystalOuter", Enum.PartType.Block, Vector3.new(w, w, w), col, Enum.Material.Glass, 0.24)
	addSpec(specs, outerGem, CFrame.Angles(math.rad(45), math.rad(45), math.rad(35.26)), "spin")

	-- Inner luminous core shard
	local innerCore = makePart(m, "CrystalCore", Enum.PartType.Block, Vector3.new(w * 0.62, w * 1.48, w * 0.62), coreCol, Enum.Material.Neon, 0.06)
	addSpec(specs, innerCore, CFrame.Angles(0, math.rad(45), 0), "spin")

	-- Sculpted gothic dark-metal collar band
	local collar = makePart(m, "Collar", Enum.PartType.Block, Vector3.new(w * 1.18, 0.16 * scale, w * 1.18), rimMetal, Enum.Material.Metal, 0)
	addSpec(specs, collar, CFrame.Angles(0, math.rad(45), 0), "spin")

	if kind == "xp2" then
		local twin = makePart(m, "TwinShard", Enum.PartType.Block, Vector3.new(w * 0.44, w * 1.15, w * 0.44), col, Enum.Material.Neon, 0.14)
		addSpec(specs, twin, CFrame.new(w * 0.72, -0.10, 0) * CFrame.Angles(0, math.rad(30), math.rad(-24)), "spin")
	elseif kind == "xp3" or kind == "xp4" then
		-- Hollow orbiting gothic diamond frame (2 intersecting slender bars — never a solid disc!)
		local barA = makePart(m, "OrbitBarA", Enum.PartType.Block, Vector3.new(w * 2.4, 0.10, 0.10), coreCol, Enum.Material.Neon, 0.16)
		addSpec(specs, barA, CFrame.Angles(math.rad(25), 0, math.rad(45)), "ringA")
		local barB = makePart(m, "OrbitBarB", Enum.PartType.Block, Vector3.new(0.10, 0.10, w * 2.4), col, Enum.Material.Neon, 0.16)
		addSpec(specs, barB, CFrame.Angles(math.rad(-25), 0, math.rad(-45)), "ringA")
		if kind == "xp4" then
			local beam = makePart(m, "GrandBeam", Enum.PartType.Cylinder, Vector3.new(8.0, 0.24, 0.24), col, Enum.Material.Neon, 0.84)
			addSpec(specs, beam, CFrame.new(0, 4.0, 0) * CFrame.Angles(0, 0, math.rad(90)), "beam")
		end
	end

	local groundHalo = makeGroundRing(m, 2.2 * scale, col, 4)
	addSpec(specs, groundHalo, CFrame.new(0, 0.08, 0), "halo")

	return {
		kind = kind,
		model = m,
		parts = specs,
		color = col,
		baseY = 1.45 * math.max(0.95, scale * 0.85),
		spinSpeed = if kind == "xp4" then 2.6 elseif kind == "xp3" then 2.3 else 2.0,
		bobAmp = 0.26,
		inWorld = false,
	}
end

local function buildGoldCoin(parent: Folder): PickupVisual
	local m = Instance.new("Model")
	m.Name = "Pickup3D_gold"
	m.Parent = parent
	local specs: { PartSpec } = {}
	local goldCol = KIND_COLORS.gold

	local rim = makePart(m, "CoinRim", Enum.PartType.Cylinder, Vector3.new(0.24, 1.55, 1.55), Color3.fromRGB(232, 178, 52), Enum.Material.Metal, 0)
	addSpec(specs, rim, CFrame.new(0, 0, 0), "spin")

	local crest = makePart(m, "CoinCrest", Enum.PartType.Block, Vector3.new(0.30, 0.62, 0.62), Color3.fromRGB(255, 240, 152), Enum.Material.Neon, 0.12)
	addSpec(specs, crest, CFrame.Angles(math.rad(45), 0, 0), "spin")

	local halo = makeGroundRing(m, 2.1, goldCol, 4)
	addSpec(specs, halo, CFrame.new(0, 0.08, 0), "halo")

	return {
		kind = "gold",
		model = m,
		parts = specs,
		color = goldCol,
		baseY = 1.35,
		spinSpeed = 3.2,
		bobAmp = 0.25,
		inWorld = false,
	}
end

local function buildSoulCrystalCluster(parent: Folder): PickupVisual
	local m = Instance.new("Model")
	m.Name = "Pickup3D_crystal"
	m.Parent = parent
	local specs: { PartSpec } = {}
	local col = KIND_COLORS.crystal
	local hi = Color3.fromRGB(232, 192, 255)

	local base = makePart(m, "ObsidianBase", Enum.PartType.Cylinder, Vector3.new(0.36, 1.6, 1.6), Color3.fromRGB(42, 34, 54), Enum.Material.Slate, 0)
	addSpec(specs, base, CFrame.new(0, -0.75, 0) * CFrame.Angles(0, 0, math.rad(90)), "spin")

	local spireMain = makePart(m, "SpireMain", Enum.PartType.Block, Vector3.new(0.58, 2.15, 0.58), hi, Enum.Material.Neon, 0.08)
	addSpec(specs, spireMain, CFrame.new(0, 0.15, 0) * CFrame.Angles(0, math.rad(45), 0), "spin")

	local spireL = makePart(m, "SpireL", Enum.PartType.Block, Vector3.new(0.42, 1.55, 0.42), col, Enum.Material.Neon, 0.12)
	addSpec(specs, spireL, CFrame.new(-0.55, -0.15, 0.20) * CFrame.Angles(math.rad(14), math.rad(25), math.rad(22)), "spin")

	local spireR = makePart(m, "SpireR", Enum.PartType.Block, Vector3.new(0.40, 1.42, 0.40), col, Enum.Material.Neon, 0.12)
	addSpec(specs, spireR, CFrame.new(0.52, -0.22, -0.22) * CFrame.Angles(math.rad(-16), math.rad(60), math.rad(-24)), "spin")

	local beam = makePart(m, "CrystalBeam", Enum.PartType.Cylinder, Vector3.new(8.5, 0.22, 0.22), col, Enum.Material.Neon, 0.84)
	addSpec(specs, beam, CFrame.new(0, 4.2, 0) * CFrame.Angles(0, 0, math.rad(90)), "beam")

	local halo = makeGroundRing(m, 2.8, col, 5)
	addSpec(specs, halo, CFrame.new(0, 0.08, 0), "halo")

	return {
		kind = "crystal",
		model = m,
		parts = specs,
		color = col,
		baseY = 1.65,
		spinSpeed = 2.0,
		bobAmp = 0.30,
		inWorld = false,
	}
end

local function buildRubyElixirFlask(parent: Folder): PickupVisual
	local m = Instance.new("Model")
	m.Name = "Pickup3D_chicken"
	m.Parent = parent
	local specs: { PartSpec } = {}
	local col = KIND_COLORS.chicken

	local bulb = makePart(m, "ElixirCore", Enum.PartType.Ball, Vector3.new(1.28, 1.28, 1.28), Color3.fromRGB(255, 52, 86), Enum.Material.Neon, 0.04)
	addSpec(specs, bulb, CFrame.new(0, -0.15, 0), "spin")

	local glass = makePart(m, "FlaskGlass", Enum.PartType.Ball, Vector3.new(1.56, 1.56, 1.56), Color3.fromRGB(255, 224, 232), Enum.Material.Glass, 0.74)
	addSpec(specs, glass, CFrame.new(0, -0.15, 0), "spin")

	local neck = makePart(m, "FlaskNeck", Enum.PartType.Cylinder, Vector3.new(0.65, 0.54, 0.54), Color3.fromRGB(196, 204, 218), Enum.Material.Metal, 0)
	addSpec(specs, neck, CFrame.new(0, 0.82, 0) * CFrame.Angles(0, 0, math.rad(90)), "spin")

	local cork = makePart(m, "Cork", Enum.PartType.Cylinder, Vector3.new(0.32, 0.42, 0.42), Color3.fromRGB(142, 96, 58), Enum.Material.Wood, 0)
	addSpec(specs, cork, CFrame.new(0, 1.24, 0) * CFrame.Angles(0, 0, math.rad(90)), "spin")

	local halo = makeGroundRing(m, 2.5, col, 4)
	addSpec(specs, halo, CFrame.new(0, 0.08, 0), "halo")

	return {
		kind = "chicken",
		model = m,
		parts = specs,
		color = col,
		baseY = 1.55,
		spinSpeed = 1.8,
		bobAmp = 0.30,
		inWorld = false,
	}
end

local function buildLodestoneMagnet(parent: Folder): PickupVisual
	local m = Instance.new("Model")
	m.Name = "Pickup3D_magnet"
	m.Parent = parent
	local specs: { PartSpec } = {}
	local col = KIND_COLORS.magnet

	local core = makePart(m, "Core", Enum.PartType.Ball, Vector3.new(0.95, 0.95, 0.95), Color3.fromRGB(238, 222, 255), Enum.Material.Neon, 0)
	addSpec(specs, core, CFrame.new(0, 0, 0), "spin")

	-- Hollow orbiting 4-bar runic gyroscope frame (zero solid disc!)
	local barA1 = makePart(m, "GyroA1", Enum.PartType.Block, Vector3.new(2.2, 0.14, 0.14), col, Enum.Material.Neon, 0.12)
	addSpec(specs, barA1, CFrame.new(0, 0, 0), "ringA")
	local barA2 = makePart(m, "GyroA2", Enum.PartType.Block, Vector3.new(0.14, 2.2, 0.14), col, Enum.Material.Neon, 0.12)
	addSpec(specs, barA2, CFrame.new(0, 0, 0), "ringA")
	local barB1 = makePart(m, "GyroB1", Enum.PartType.Block, Vector3.new(1.9, 0.14, 0.14), Color3.fromRGB(88, 236, 255), Enum.Material.Neon, 0.16)
	addSpec(specs, barB1, CFrame.new(0, 0, 0), "ringB")
	local barB2 = makePart(m, "GyroB2", Enum.PartType.Block, Vector3.new(0.14, 0.14, 1.9), Color3.fromRGB(88, 236, 255), Enum.Material.Neon, 0.16)
	addSpec(specs, barB2, CFrame.new(0, 0, 0), "ringB")

	local halo = makeGroundRing(m, 2.7, col, 5)
	addSpec(specs, halo, CFrame.new(0, 0.08, 0), "halo")

	return {
		kind = "magnet",
		model = m,
		parts = specs,
		color = col,
		baseY = 1.75,
		spinSpeed = 2.6,
		bobAmp = 0.32,
		inWorld = false,
	}
end

local function buildSunburstNuke(parent: Folder): PickupVisual
	local m = Instance.new("Model")
	m.Name = "Pickup3D_nuke"
	m.Parent = parent
	local specs: { PartSpec } = {}
	local col = KIND_COLORS.nuke

	local orb = makePart(m, "SunOrb", Enum.PartType.Ball, Vector3.new(1.15, 1.15, 1.15), Color3.fromRGB(255, 250, 224), Enum.Material.Neon, 0)
	addSpec(specs, orb, CFrame.new(0, 0, 0), "spin")

	local rayX = makePart(m, "RayX", Enum.PartType.Block, Vector3.new(2.7, 0.20, 0.20), col, Enum.Material.Neon, 0.1)
	addSpec(specs, rayX, CFrame.new(0, 0, 0), "spin")

	local rayY = makePart(m, "RayY", Enum.PartType.Block, Vector3.new(0.20, 2.7, 0.20), col, Enum.Material.Neon, 0.1)
	addSpec(specs, rayY, CFrame.new(0, 0, 0), "spin")

	local rayZ = makePart(m, "RayZ", Enum.PartType.Block, Vector3.new(0.20, 0.20, 2.7), Color3.fromRGB(255, 174, 72), Enum.Material.Neon, 0.1)
	addSpec(specs, rayZ, CFrame.new(0, 0, 0), "spin")

	local beam = makePart(m, "DawnBeam", Enum.PartType.Cylinder, Vector3.new(10.0, 0.26, 0.26), col, Enum.Material.Neon, 0.84)
	addSpec(specs, beam, CFrame.new(0, 5.0, 0) * CFrame.Angles(0, 0, math.rad(90)), "beam")

	local halo = makeGroundRing(m, 3.2, col, 5)
	addSpec(specs, halo, CFrame.new(0, 0.08, 0), "halo")

	return {
		kind = "nuke",
		model = m,
		parts = specs,
		color = col,
		baseY = 1.95,
		spinSpeed = 2.8,
		bobAmp = 0.34,
		inWorld = false,
	}
end

local function buildFloorRelicPedestal(parent: Folder): PickupVisual
	local m = Instance.new("Model")
	m.Name = "Pickup3D_floor_passive"
	m.Parent = parent
	local specs: { PartSpec } = {}
	local col = KIND_COLORS.floor_passive

	local plinth = makePart(m, "Plinth", Enum.PartType.Cylinder, Vector3.new(1.5, 2.4, 2.4), Color3.fromRGB(64, 68, 78), Enum.Material.Cobblestone, 0)
	addSpec(specs, plinth, CFrame.new(0, 0.75, 0) * CFrame.Angles(0, 0, math.rad(90)), "base")

	local gem = makePart(m, "RelicGem", Enum.PartType.Block, Vector3.new(0.92, 1.55, 0.92), col, Enum.Material.Neon, 0.08)
	addSpec(specs, gem, CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(25), math.rad(45), 0), "spin")

	local barA = makePart(m, "RelicFrameA", Enum.PartType.Block, Vector3.new(2.2, 0.12, 0.12), Color3.fromRGB(255, 242, 186), Enum.Material.Neon, 0.18)
	addSpec(specs, barA, CFrame.Angles(math.rad(25), 0, math.rad(45)), "ringA")

	local beam = makePart(m, "RelicBeam", Enum.PartType.Cylinder, Vector3.new(18.0, 0.38, 0.38), col, Enum.Material.Neon, 0.88)
	addSpec(specs, beam, CFrame.new(0, 9.0, 0) * CFrame.Angles(0, 0, math.rad(90)), "beam")

	local halo = makeGroundRing(m, 4.4, col, 6)
	addSpec(specs, halo, CFrame.new(0, 0.09, 0), "halo")

	return {
		kind = "floor_passive",
		model = m,
		parts = specs,
		color = col,
		baseY = 2.85,
		spinSpeed = 1.6,
		bobAmp = 0.36,
		inWorld = false,
	}
end

local function findGeneratedChestTemplate(): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	if not assets then return nil end
	local pickups = assets:FindFirstChild("Pickups")
	if not pickups then return nil end
	return pickups:FindFirstChild("GothicReliquaryChest")
end

local function buildReliquaryChest(parent: Folder): PickupVisual
	local m = Instance.new("Model")
	m.Name = "Pickup3D_chest"
	m.Parent = parent
	local specs: { PartSpec } = {}
	local col = KIND_COLORS.chest

	local template = findGeneratedChestTemplate()
	local usedTemplate = false
	if template then
		local ok, cloned = pcall(function()
			return template:Clone()
		end)
		if ok and cloned then
			-- Normalize template geometry relative to bottom-center origin (scaled to ~3.4 studs wide)
			local meshParts: { BasePart } = {}
			if cloned:IsA("BasePart") then
				table.insert(meshParts, cloned)
			else
				for _, d in ipairs(cloned:GetDescendants()) do
					if d:IsA("BasePart") then
						table.insert(meshParts, d)
					elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") then
						d:Destroy()
					end
				end
			end
			if #meshParts > 0 then
				-- Compute bounding box of template
				local minV = Vector3.new(math.huge, math.huge, math.huge)
				local maxV = Vector3.new(-math.huge, -math.huge, -math.huge)
				for _, bp in ipairs(meshParts) do
					local p = bp.Position
					local hs = bp.Size * 0.5
					minV = Vector3.new(math.min(minV.X, p.X - hs.X), math.min(minV.Y, p.Y - hs.Y), math.min(minV.Z, p.Z - hs.Z))
					maxV = Vector3.new(math.max(maxV.X, p.X + hs.X), math.max(maxV.Y, p.Y + hs.Y), math.max(maxV.Z, p.Z + hs.Z))
				end
				local sz = maxV - minV
				local maxDim = math.max(0.1, sz.X, sz.Y, sz.Z)
				local targetDim = 3.8
				local scaleFactor = targetDim / maxDim
				local bottomCenter = Vector3.new((minV.X + maxV.X) * 0.5, minV.Y, (minV.Z + maxV.Z) * 0.5)

				for _, bp in ipairs(meshParts) do
					bp.Anchored = true
					bp.CanCollide = false
					bp.CanQuery = false
					bp.CanTouch = false
					bp.CastShadow = false
					local relPos = (bp.Position - bottomCenter) * scaleFactor
					local rotOnly = bp.CFrame - bp.CFrame.Position
					bp.Size = bp.Size * scaleFactor
					bp.CFrame = HIDDEN_CF
					bp.Parent = m
					local lname = string.lower(bp.Name)
					local role = if string.find(lname, "lid", 1, true) then "lid" else "base"
					addSpec(specs, bp, CFrame.new(relPos) * rotOnly, role)
				end
				usedTemplate = true
			end
			cloned:Destroy()
		end
	end

	if not usedTemplate then
		-- High-detail sculpted 3D gothic ironbound reliquary chest fallback
		local woodCol = Color3.fromRGB(64, 42, 32)
		local ironCol = Color3.fromRGB(46, 52, 64)
		local goldTrim = Color3.fromRGB(234, 184, 68)

		local body = makePart(m, "ChestBase", Enum.PartType.Block, Vector3.new(3.4, 1.75, 2.2), woodCol, Enum.Material.WoodPlanks, 0)
		addSpec(specs, body, CFrame.new(0, 0.90, 0), "base")

		local bandL = makePart(m, "BandL", Enum.PartType.Block, Vector3.new(0.28, 1.85, 2.34), ironCol, Enum.Material.Metal, 0)
		addSpec(specs, bandL, CFrame.new(-1.15, 0.92, 0), "base")

		local bandR = makePart(m, "BandR", Enum.PartType.Block, Vector3.new(0.28, 1.85, 2.34), ironCol, Enum.Material.Metal, 0)
		addSpec(specs, bandR, CFrame.new(1.15, 0.92, 0), "base")

		local clasp = makePart(m, "GoldClasp", Enum.PartType.Block, Vector3.new(0.68, 0.85, 0.24), goldTrim, Enum.Material.Metal, 0)
		addSpec(specs, clasp, CFrame.new(0, 1.48, 1.15), "base")

		local lockJewel = makePart(m, "LockJewel", Enum.PartType.Block, Vector3.new(0.36, 0.42, 0.30), Color3.fromRGB(255, 232, 132), Enum.Material.Neon, 0)
		addSpec(specs, lockJewel, CFrame.new(0, 1.48, 1.20), "base")

		-- Arched vaulted lid (rotates/breathes gently!)
		local lid = makePart(m, "ChestLid", Enum.PartType.Cylinder, Vector3.new(3.52, 2.18, 2.18), woodCol, Enum.Material.WoodPlanks, 0)
		addSpec(specs, lid, CFrame.new(0, 1.85, 0), "lid")

		local lidTrim = makePart(m, "LidCrown", Enum.PartType.Block, Vector3.new(3.60, 0.22, 0.34), goldTrim, Enum.Material.Metal, 0)
		addSpec(specs, lidTrim, CFrame.new(0, 2.86, 0), "lid")
	end

	-- Delicate radiant golden seam + ethereal cathedral sunbeam + crisp hollow ground rune ring!
	local innerGlow = makePart(m, "InnerRadiance", Enum.PartType.Block, Vector3.new(2.2, 0.22, 1.3), Color3.fromRGB(255, 238, 152), Enum.Material.Neon, 0.24)
	addSpec(specs, innerGlow, CFrame.new(0, 1.42, 0), "base")

	local skyBeam = makePart(m, "SkyBeam", Enum.PartType.Cylinder, Vector3.new(22.0, 0.65, 0.65), col, Enum.Material.Neon, 0.88)
	addSpec(specs, skyBeam, CFrame.new(0, 11.5, 0) * CFrame.Angles(0, 0, math.rad(90)), "beam")

	local skyBeamCore = makePart(m, "SkyBeamCore", Enum.PartType.Cylinder, Vector3.new(20.0, 0.18, 0.18), Color3.fromRGB(255, 250, 210), Enum.Material.Neon, 0.72)
	addSpec(specs, skyBeamCore, CFrame.new(0, 10.5, 0) * CFrame.Angles(0, 0, math.rad(90)), "beam")

	local groundRing = makeGroundRing(m, 6.2, col, 6)
	addSpec(specs, groundRing, CFrame.new(0, 0.10, 0), "halo")

	return {
		kind = "chest",
		model = m,
		parts = specs,
		color = col,
		baseY = 0.0,
		spinSpeed = 0.55,
		bobAmp = 0.0,
		inWorld = false,
	}
end

local function createVisual(kind: string): PickupVisual
	local parent = ensureFolder()
	if kind == "xp1" or kind == "xp2" or kind == "xp3" or kind == "xp4" then
		return buildXpCrystal(kind, parent)
	elseif kind == "gold" then
		return buildGoldCoin(parent)
	elseif kind == "crystal" then
		return buildSoulCrystalCluster(parent)
	elseif kind == "chicken" then
		return buildRubyElixirFlask(parent)
	elseif kind == "magnet" then
		return buildLodestoneMagnet(parent)
	elseif kind == "nuke" then
		return buildSunburstNuke(parent)
	elseif kind == "floor_passive" then
		return buildFloorRelicPedestal(parent)
	elseif kind == "chest" then
		return buildReliquaryChest(parent)
	end
	return buildXpCrystal("xp1", parent)
end

local function resetVisual(v: PickupVisual)
	v.inWorld = false
	for _, spec in ipairs(v.parts) do
		spec.part.CFrame = HIDDEN_CF
		spec.part.Size = spec.baseSize
	end
end

local function getPool(kind: string): any
	local k = normalizeKind(kind)
	local p = pools[k]
	if not p then
		local prewarm = if k == "xp1" then 18 elseif k == "xp2" then 8 elseif k == "gold" then 8 elseif k == "chest" then 2 else 2
		p = ObjectPool.new(function()
			return createVisual(k)
		end, resetVisual, prewarm)
		pools[k] = p
	end
	return p
end

function Pickups3D.init(vfxController: any?)
	VFXControllerRef = vfxController
	ensureFolder()
	-- Pre-warm the hottest pools up front (zero hitch during Wave 1)
	getPool("xp1")
	getPool("xp2")
	getPool("xp3")
	getPool("gold")
	getPool("chest")
end

-- Call after GothicReliquaryChest is inserted into ReplicatedStorage.Assets.Pickups to rebuild cached chest pool
function Pickups3D.refreshChestTemplate()
	local oldPool = pools["chest"]
	if oldPool then
		-- Destroy hidden cached pool entries safely (only called in Edit/Init, never in hot loop)
		for uid, rec in pairs(activeMap) do
			if rec.kind == "chest" and rec.visual then
				rec.visual.model:Destroy()
				rec.visual = nil
			end
		end
		local folder = ensureFolder()
		for _, ch in ipairs(folder:GetChildren()) do
			if ch.Name == "Pickup3D_chest" then
				ch:Destroy()
			end
		end
		pools["chest"] = nil
	end
	getPool("chest")
end

local function queueVisualTransform(
	v: PickupVisual,
	wx: number,
	wy: number,
	wz: number,
	clock: number,
	phase: number,
	scaleMult: number?
)
	local sc = scaleMult or 1.0
	local isChest = (v.kind == "chest")
	local isPedestal = (v.kind == "floor_passive")
	local spinAng = clock * v.spinSpeed + phase
	local bob = if v.bobAmp > 0 then math.sin(clock * 4.2 + phase) * v.bobAmp else 0
	local spinCF = CFrame.new(wx, wy + bob, wz) * CFrame.Angles(0, spinAng, 0)
	local groundCF = CFrame.new(wx, 0, wz) * CFrame.Angles(0, if isChest then math.sin(clock * 0.7 + phase) * 0.08 else 0, 0)
	local haloSpin = CFrame.new(wx, 0, wz) * CFrame.Angles(0, clock * 1.15 + phase, 0)
	local lidLift = if isChest then math.max(0, math.sin(clock * 3.0 + phase)) * 0.16 else 0

	for _, spec in ipairs(v.parts) do
		local role = spec.role
		local worldCF: CFrame
		if role == "halo" then
			local pulse = 1.0 + math.sin(clock * 4.8 + phase) * 0.08
			spec.part.Size = Vector3.new(spec.baseSize.X * pulse * sc, spec.baseSize.Y, spec.baseSize.Z * pulse * sc)
			worldCF = haloSpin * spec.localCF
		elseif role == "beam" then
			local bPulse = 1.0 + math.sin(clock * 3.6 + phase) * 0.12
			spec.part.Size = Vector3.new(spec.baseSize.X, spec.baseSize.Y * bPulse, spec.baseSize.Z * bPulse)
			worldCF = CFrame.new(wx, 0, wz) * spec.localCF
		elseif role == "base" then
			worldCF = groundCF * spec.localCF
		elseif role == "lid" then
			worldCF = groundCF * CFrame.new(0, lidLift, 0) * CFrame.Angles(-lidLift * 0.9, 0, 0) * spec.localCF
		elseif role == "ringA" then
			local rCF = CFrame.new(wx, wy + bob, wz) * CFrame.Angles(clock * 2.2 + phase, clock * 3.4, 0)
			worldCF = rCF * spec.localCF
		elseif role == "ringB" then
			local rCF = CFrame.new(wx, wy + bob, wz) * CFrame.Angles(-clock * 2.6, clock * 2.8 + phase, clock * 1.5)
			worldCF = rCF * spec.localCF
		else
			if sc ~= 1.0 then
				spec.part.Size = spec.baseSize * sc
			elseif isPedestal then
				spec.part.Size = spec.baseSize
			end
			worldCF = spinCF * spec.localCF
		end
		table.insert(bulkParts, spec.part)
		table.insert(bulkCFrames, worldCF)
	end
end

local function readPickup(pk: any): (any, string, number, number)
	if pk[1] ~= nil then
		return pk[1], pk[2] or "xp1", pk[3] or 0, pk[4] or 0
	end
	return pk.uid, pk.kind or "xp1", pk.x or 0, pk.z or 0
end

function Pickups3D.syncAndStep(
	pickups: { any }?,
	arenaOriginX: number,
	focusX: number,
	focusZ: number,
	heroX: number,
	heroZ: number,
	dt: number,
	clock: number
)
	table.clear(bulkParts)
	table.clear(bulkCFrames)

	local seen: { [any]: boolean } = {}
	if pickups then
		for _, pk in ipairs(pickups) do
			local uid, rawKind, px, pz = readPickup(pk)
			local kind = normalizeKind(rawKind)
			seen[uid] = true
			local wx = arenaOriginX + px
			local wz = pz

			local rec = activeMap[uid]
			if not rec then
				rec = {
					uid = uid,
					kind = kind,
					wx = wx,
					wz = wz,
					visual = nil,
					trailTimer = 0,
					phase = (px * 0.37 + pz * 0.53) % (math.pi * 2),
				}
				activeMap[uid] = rec
			else
				local moveD2 = (wx - rec.wx) * (wx - rec.wx) + (wz - rec.wz) * (wz - rec.wz)
				rec.wx = wx
				rec.wz = wz
				if rec.kind ~= kind then
					if rec.visual then
						getPool(rec.kind):release(rec.visual)
						rec.visual = nil
					end
					rec.kind = kind
				end
				if moveD2 > 0.18 and VFXControllerRef then
					rec.trailTimer += dt
					if rec.trailTimer >= 0.055 then
						rec.trailTimer = 0
						VFXControllerRef.spawnTrailGlyph(wx, 1.35, wz, "·", KIND_COLORS[kind] or KIND_COLORS.xp1, 0.16, 1.05)
					end
				end
			end

			local isBeacon = (kind == "chest" or kind == "floor_passive")
			local cx = if isBeacon then BEACON_CULL_X else CULL_X
			local cz = if isBeacon then BEACON_CULL_Z else CULL_Z
			local inFrustum = (math.abs(wx - focusX) <= cx) and (math.abs(wz - focusZ) <= cz)

			if inFrustum then
				if not rec.visual then
					local v: PickupVisual = getPool(kind):acquire()
					v.inWorld = true
					rec.visual = v
				end
				local v = rec.visual :: PickupVisual
				queueVisualTransform(v, wx, v.baseY, wz, clock, rec.phase, 1.0)
			elseif rec.visual then
				getPool(rec.kind):release(rec.visual)
				rec.visual = nil
			end
		end
	end

	-- Disappeared pickups -> either release immediately or launch curved 3D magnetism flight into hero!
	for uid, rec in pairs(activeMap) do
		if not seen[uid] then
			local v = rec.visual
			if v then
				local dx = rec.wx - heroX
				local dz = rec.wz - heroZ
				local d2 = dx * dx + dz * dz
				local allowFlight = (rec.kind ~= "chest" and rec.kind ~= "floor_passive")
				if allowFlight and d2 <= 26 * 26 and #activeFlights < 28 then
					local d = math.max(0.5, math.sqrt(d2))
					local perpX = -dz / d
					local perpZ = dx / d
					local curveSign = if (math.floor(rec.wx * 13) % 2 == 0) then 1 else -1
					table.insert(activeFlights, {
						visual = v,
						kind = rec.kind,
						startX = rec.wx,
						startZ = rec.wz,
						popX = rec.wx + (dx / d) * 2.5 + perpX * (3.4 * curveSign),
						popZ = rec.wz + (dz / d) * 2.5 + perpZ * (3.4 * curveSign),
						color = v.color,
						age = 0,
						life = 0.24,
						trailAccum = 0,
						spinOff = rec.phase,
					})
				else
					getPool(rec.kind):release(v)
				end
				rec.visual = nil
			end
			activeMap[uid] = nil
		end
	end

	-- Step curved 3D Magnetism flights
	for i = #activeFlights, 1, -1 do
		local fl = activeFlights[i]
		fl.age += dt
		if fl.age >= fl.life then
			if VFXControllerRef then
				VFXControllerRef.spawnTrailGlyph(heroX, 3.0, heroZ, "✦", fl.color, 0.16, 1.75)
			end
			getPool(fl.kind):release(fl.visual)
			table.remove(activeFlights, i)
		else
			local t = fl.age / fl.life
			local ease = t * t
			local inv = 1 - ease
			local bx = inv * inv * fl.startX + 2 * inv * ease * fl.popX + ease * ease * heroX
			local bz = inv * inv * fl.startZ + 2 * inv * ease * fl.popZ + ease * ease * heroZ
			local by = 1.45 + math.sin(t * math.pi) * 2.2 + ease * 1.4
			fl.trailAccum += dt
			if fl.trailAccum >= 0.04 and VFXControllerRef then
				fl.trailAccum = 0
				VFXControllerRef.spawnTrailGlyph(bx, by, bz, "·", fl.color, 0.14, 1.05)
			end
			local sc = math.max(0.32, 1.0 - t * 0.58)
			queueVisualTransform(fl.visual, bx, by, bz, clock * 2.2, fl.spinOff, sc)
		end
	end

	-- Single ultra-fast engine CFrame commit for ALL visible 3D pickups & flying gems!
	if #bulkParts > 0 then
		workspace:BulkMoveTo(bulkParts, bulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function Pickups3D.clearAll()
	for uid, rec in pairs(activeMap) do
		if rec.visual then
			getPool(rec.kind):release(rec.visual)
			rec.visual = nil
		end
		activeMap[uid] = nil
	end
	for i = #activeFlights, 1, -1 do
		local fl = activeFlights[i]
		getPool(fl.kind):release(fl.visual)
		table.remove(activeFlights, i)
	end
end

function Pickups3D.getStats(): { [string]: any }
	local tracked, visible = 0, 0
	for _, rec in pairs(activeMap) do
		tracked += 1
		if rec.visual then visible += 1 end
	end
	return {
		tracked = tracked,
		visible3D = visible,
		magnetFlights = #activeFlights,
	}
end

return Pickups3D
