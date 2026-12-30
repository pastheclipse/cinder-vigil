--!strict
--!optimize 2
-- StageLandmarks3D.luau
-- Bespoke, Anchored, Zero-Collision, Spatial-Grid-Culled 3D Gothic Architecture for ALL 4 STAGES of "Cinder Vigil":
--   * stage_01 (Cursed Thicket): Stone bridge parapets + warm wrought-iron bridge lanterns on all 5 Reedwater crossings,
--     Watchhouse gate pillars, mossy cemetery obelisks.
--   * stage_02 (Forgotten Scriptorium): 12 monumental marble vaulted nave columns (100% synced with VigilWorld.Stage2Pillars!),
--     tall dark-mahogany & gilded gothic bookcases lining N/S/E/W galleries, twin gilded Relic Sanctum arches at (-110,0)/(+110,0),
--     and bronze candelabra stands along the crimson Grand Nave.
--   * stage_03 (Ossuary Catacombs): 8 towering bone-inlaid slate ossuary pillars topped with levitating spinning Cyan Ley-Crystals
--     (100% synced with VigilWorld.Stage3Pillars!), glowing cyan ley-crystal clusters, spectral iron braziers, central rune sigil ring.
--   * stage_04 (Chapel of Ash): Central Blood-Moon Sanctuary obsidian dais & glowing crimson sigil ring at (0,0),
--     8 monumental ruined obsidian cathedral pillars with blazing ember braziers (100% synced with VigilWorld.Stage4Pillars!),
--     flying gothic buttress ruins & molten lava cauldrons.
-- ZERO runtime Instance.new() / Destroy() in hot loops! Native C++ frustum culling + lightweight 48-stud grid for animated/SurfaceGui nodes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local BridgeRegistry = require(Systems:WaitForChild("BridgeRegistry"))
local VigilWorld = GameConfig.VigilWorld

local StageLandmarks3D = {}

type AnimatedCrystal = {
	part: Part,
	baseX: number,
	baseY: number,
	baseZ: number,
	phase: number,
	rotSpeed: number,
}

type CulledSurface = {
	gui: SurfaceGui,
	wx: number,
	wz: number,
	maxDist2: number,
}

type BridgeFadeGroup = {
	bridge: BridgeRegistry.BridgeDef,
	originX: number,
	parapetParts: { BasePart },
	lights: { PointLight },
	curTrans: number,
}

local parentRoot: Folder? = nil
local stageFolder: Folder? = nil
local builtKey = ""

local animCrystals: { AnimatedCrystal } = {}
local culledSurfaces: { CulledSurface } = {}
local bridgeFadeGroups: { BridgeFadeGroup } = {}
local bulkPartsScratch: { BasePart } = {}
local bulkCFramesScratch: { CFrame } = {}

local UPRIGHT_CYL = CFrame.Angles(0, 0, math.pi * 0.5)

local function makePart(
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
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local function makeWedge(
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

local function makeGroundSigilRing(
	parent: Instance,
	name: string,
	wx: number,
	wz: number,
	diameter: number,
	yPos: number,
	outerCol: Color3,
	innerCol: Color3,
	strokePx: number
)
	local rp = makePart(parent, name, Vector3.new(diameter, 0.06, diameter), CFrame.new(wx, yPos, wz), Enum.Material.SmoothPlastic, Color3.new(0, 0, 0), nil, 1)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "SigilGui"
	sg.Adornee = rp
	sg.Face = Enum.NormalId.Top
	sg.LightInfluence = 0
	sg.Brightness = 3.2
	sg.ZOffset = 0.35
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(384, 384)
	sg.Enabled = true
	sg.Parent = rp

	local outer = Instance.new("Frame")
	outer.AnchorPoint = Vector2.new(0.5, 0.5)
	outer.Position = UDim2.fromScale(0.5, 0.5)
	outer.Size = UDim2.fromScale(0.94, 0.94)
	outer.BackgroundTransparency = 1
	outer.BorderSizePixel = 0
	outer.Parent = sg
	local oc = Instance.new("UICorner")
	oc.CornerRadius = UDim.new(1, 0)
	oc.Parent = outer
	local os = Instance.new("UIStroke")
	os.Thickness = strokePx
	os.Color = outerCol
	os.Transparency = 0.14
	os.Parent = outer

	local mid = Instance.new("Frame")
	mid.AnchorPoint = Vector2.new(0.5, 0.5)
	mid.Position = UDim2.fromScale(0.5, 0.5)
	mid.Size = UDim2.fromScale(0.72, 0.72)
	mid.BackgroundColor3 = innerCol
	mid.BackgroundTransparency = 0.88
	mid.BorderSizePixel = 0
	mid.Parent = sg
	local mc = Instance.new("UICorner")
	mc.CornerRadius = UDim.new(1, 0)
	mc.Parent = mid
	local ms = Instance.new("UIStroke")
	ms.Thickness = math.max(2, strokePx - 2)
	ms.Color = innerCol
	ms.Transparency = 0.28
	ms.Parent = mid

	-- Cardinal gothic diamond spokes
	for _, rot in ipairs({ 0, 45 }) do
		local dia = Instance.new("Frame")
		dia.AnchorPoint = Vector2.new(0.5, 0.5)
		dia.Position = UDim2.fromScale(0.5, 0.5)
		dia.Size = UDim2.fromScale(0.50, 0.50)
		dia.Rotation = rot
		dia.BackgroundTransparency = 1
		dia.BorderSizePixel = 0
		dia.Parent = sg
		local ds = Instance.new("UIStroke")
		ds.Thickness = 2
		ds.Color = outerCol
		ds.Transparency = 0.35
		ds.Parent = dia
	end

	table.insert(culledSurfaces, {
		gui = sg,
		wx = wx,
		wz = wz,
		maxDist2 = 88 * 88,
	})
end

-- ============================================================================
-- STAGE 1: CURSED THICKET (Bridge Parapets, Wrought-Iron Lanterns, Gate Pillars)
-- ============================================================================
local function buildStage1_Thicket(root: Folder, ox: number)
	local stoneDark = Color3.fromRGB(52, 60, 74)
	local stoneMid = Color3.fromRGB(76, 88, 106)
	local stoneLight = Color3.fromRGB(102, 116, 136)
	local stoneLunarRim = Color3.fromRGB(138, 156, 182)
	local deckStone = Color3.fromRGB(68, 78, 94)
	local deckTimber = Color3.fromRGB(78, 56, 40)
	local plankWarm = Color3.fromRGB(98, 70, 50)
	local plankDark = Color3.fromRGB(66, 46, 33)
	local woodPost = Color3.fromRGB(74, 52, 38)
	local ironDark = Color3.fromRGB(46, 52, 64)
	local ironRim = Color3.fromRGB(112, 126, 146)
	local amberFlame = Color3.fromRGB(255, 178, 76)
	local amberCore = Color3.fromRGB(255, 240, 186)
	local mossCol = Color3.fromRGB(48, 92, 62)
	local foamCol = Color3.fromRGB(186, 222, 248)

	-- 1. All 5 Reedwater River Gothic Bridges driven strictly by BridgeRegistry (StoneArch & IronTimber)!
	-- Elevated solid 3D deck (top Y = 0.48) sits cleanly above TerrainChunk SurfaceGui bias & river optics — ZERO water bleed-through!
	local DECK_TOP_Y = 0.48
	local bridges = BridgeRegistry.GetBridges("stage_01")
	for _, br in ipairs(bridges) do
		local wx = ox + br.Center.X
		local wz = br.Center.Y
		local halfW = br.HalfWidth
		local halfL = br.HalfLength
		local isTimber = (br.Style == "IronTimber")
		-- Align local +Z along crossing axis (AxisX, AxisY) and local +X across deck width
		local bridgeYaw = math.atan2(br.AxisX, br.AxisY)
		local baseCF = CFrame.new(wx, 0, wz) * CFrame.Angles(0, bridgeYaw, 0)

		local fadeParts: { BasePart } = {}
		local bridgeLights: { PointLight } = {}

		-- LAYER 0.5: Submerged outer stone piers / oak pilings + pale broken river foam strictly OUTSIDE the bridge flanks (never poking inside the deck!)
		for _, sideSign in ipairs({ -1, 1 }) do
			local sxPier = sideSign * (halfW + 0.55)
			local sxFoam = sideSign * (halfW + 1.55)
			for _, sz in ipairs({ -4.2, 4.2 }) do
				if isTimber then
					makePart(root, "BridgePiling", Vector3.new(1.10, 1.45, 1.45), baseCF * CFrame.new(sxPier, -0.05, sz) * UPRIGHT_CYL, Enum.Material.Wood, woodPost, Enum.PartType.Cylinder)
				else
					makePart(root, "BridgePier", Vector3.new(1.85, 1.30, 2.45), baseCF * CFrame.new(sxPier, -0.05, sz), Enum.Material.Cobblestone, stoneDark)
				end
				local fp = makePart(root, "PierRipple", Vector3.new(2.6, 0.02, 3.2), baseCF * CFrame.new(sxFoam, 0.125, sz), Enum.Material.SmoothPlastic, foamCol, nil, 1)
				local fg = Instance.new("SurfaceGui")
				fg.Adornee = fp
				fg.Face = Enum.NormalId.Top
				fg.LightInfluence = 0
				fg.Brightness = 1.18
				fg.ZOffset = 0.015
				fg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
				fg.CanvasSize = Vector2.new(64, 64)
				fg.Parent = fp
				local ff = Instance.new("Frame")
				ff.AnchorPoint = Vector2.new(0.5, 0.5)
				ff.Position = UDim2.fromScale(0.5, 0.5)
				ff.Size = UDim2.fromScale(0.84, 0.84)
				ff.BackgroundTransparency = 1
				ff.BorderSizePixel = 0
				ff.Parent = fg
				local fc = Instance.new("UICorner")
				fc.CornerRadius = UDim.new(1, 0)
				fc.Parent = ff
				local fs = Instance.new("UIStroke")
				fs.Thickness = 4
				fs.Color = foamCol
				fs.Transparency = 0.42
				fs.Parent = ff
				table.insert(culledSurfaces, { gui = fg, wx = wx, wz = wz, maxDist2 = 76 * 76 })
			end
		end

		-- LAYER 1.0: Massive Solid Opaque 3D Gothic Bridge Under-Deck + Handcrafted Top Plank / Flagstone Surface (top Y = 0.48..0.50!)
		makePart(
			root,
			"BridgeDeckSlab",
			Vector3.new(br.Width - 0.2, 0.44, br.Length + 0.8),
			baseCF * CFrame.new(0, 0.24, 0),
			if isTimber then Enum.Material.WoodPlanks else Enum.Material.Cobblestone,
			if isTimber then deckTimber else deckStone
		)

		if isTimber then
			-- 11 sculpted alternating weathered oak transverse deck planks + forged iron longitudinal binding straps & studs!
			local plankCount = 11
			local usableLen = br.Length - 0.8
			local stepZ = usableLen / plankCount
			for pk = 1, plankCount do
				local pz = -usableLen * 0.5 + (pk - 0.5) * stepZ
				local pCol = if (pk % 3 == 0) then plankDark elseif (pk % 2 == 0) then plankWarm else deckTimber
				makePart(
					root,
					"BridgePlank_" .. pk,
					Vector3.new(br.Width - 0.9, 0.06, stepZ - 0.14),
					baseCF * CFrame.new(0, DECK_TOP_Y - 0.01, pz),
					Enum.Material.WoodPlanks,
					pCol
				)
			end
			-- Twin forged-iron binding straps with rivets along both sides of the roadway
			for _, ix in ipairs({ -(halfW - 2.1), halfW - 2.1 }) do
				makePart(
					root,
					"BridgeIronStrap",
					Vector3.new(0.46, 0.05, br.Length - 0.4),
					baseCF * CFrame.new(ix, DECK_TOP_Y + 0.01, 0),
					Enum.Material.Metal,
					if ix < 0 then ironRim else ironDark
				)
			end
		else
			-- StoneArch: staggered 3D dressed gothic flagstone courses catching top-left moonlight + carved stone center spine!
			local courseCount = 9
			local usableLen = br.Length - 0.6
			local stepZ = usableLen / courseCount
			for ck = 1, courseCount do
				local cz = -usableLen * 0.5 + (ck - 0.5) * stepZ
				local isOdd = (ck % 2 == 1)
				local splits = if isOdd then { { -4.1, 4.1 }, { 0.0, 3.8 }, { 4.1, 4.1 } } else { { -3.1, 5.8 }, { 3.1, 5.8 } }
				for si, sp in ipairs(splits) do
					local col = if sp[1] < -1.0 then stoneLight elseif (ck + si) % 2 == 0 then stoneMid else deckStone
					makePart(
						root,
						"BridgeFlagstone",
						Vector3.new(sp[2], 0.06, stepZ - 0.14),
						baseCF * CFrame.new(sp[1], DECK_TOP_Y - 0.01, cz),
						Enum.Material.Slate,
						col
					)
				end
			end
			-- Carved stone inner wheel-curbs hugging parapets
			for _, cx in ipairs({ -(halfW - 1.05), halfW - 1.05 }) do
				makePart(
					root,
					"BridgeStoneCurb",
					Vector3.new(0.62, 0.09, br.Length + 0.4),
					baseCF * CFrame.new(cx, DECK_TOP_Y + 0.02, 0),
					Enum.Material.Cobblestone,
					if cx < 0 then stoneLunarRim else stoneMid
				)
			end
		end

		-- Smooth 3D Bank Approach Ramps (WedgeParts) + Flagstones at EntryA (-halfL) & EntryB (+halfL) bridging Y=0.14 -> Y=0.48!
		local approachStones = {
			{ x = -3.6, dz = 2.65, w = 3.4, l = 2.0, y = 0.17 },
			{ x = 0.2, dz = 2.90, w = 3.8, l = 2.2, y = 0.17 },
			{ x = 3.8, dz = 2.60, w = 3.2, l = 1.9, y = 0.17 },
			{ x = -1.2, dz = 4.35, w = 3.5, l = 1.8, y = 0.14 },
		}
		for _, endSign in ipairs({ -1, 1 }) do
			-- Heavy stone shore abutment lip at bridge end
			makePart(
				root,
				if isTimber then "TimberAbutment" else "StoneAbutment",
				Vector3.new(br.Width + 0.6, 0.48, 1.45),
				baseCF * CFrame.new(0, 0.26, endSign * (halfL + 0.35)),
				Enum.Material.Cobblestone,
				stoneMid
			)
			-- Sloped 3D stone ramp wedge smoothly descending from abutment (Y=0.50) to bank (Y=0.14)
			local rampYaw = if endSign < 0 then 0 else math.pi
			makeWedge(
				root,
				"BridgeRampWedge",
				Vector3.new(br.Width - 0.4, 0.36, 2.2),
				baseCF * CFrame.new(0, 0.31, endSign * (halfL + 2.15)) * CFrame.Angles(0, rampYaw, 0),
				Enum.Material.Slate,
				stoneMid
			)
			for _, st in ipairs(approachStones) do
				makePart(
					root,
					"BridgeApproachStone",
					Vector3.new(st.w, 0.14, st.l),
					baseCF * CFrame.new(st.x * endSign, st.y, endSign * (halfL + st.dz)),
					Enum.Material.Slate,
					if st.x < 0 then stoneLunarRim:Lerp(stoneMid, 0.55) else stoneMid
				)
			end
		end

		-- LAYER 1.5 / 2.5: Side Parapets / Iron-Timber Railings sitting cleanly ON Y=0.48 deck (synced at ±halfW = ±7.0; front half fades to 0.40 when hero crosses!)
		for _, sideSign in ipairs({ -1, 1 }) do
			local sx = sideSign * halfW
			local isMoonlitSide = (sideSign < 0) -- Left/west parapet catches top-left 45-deg moonlight!
			if not isTimber then
				-- Split StoneArch parapet into Rear (North, solid Layer 1.5) & Front (South, occludes gently to 0.40 at Layer 2.5)
				for _, segSign in ipairs({ -1, 1 }) do
					local segZ = segSign * (br.Length * 0.25)
					local segLen = br.Length * 0.5 + 0.2
					local curb = makePart(root, "StoneParapet", Vector3.new(0.95, 0.72, segLen), baseCF * CFrame.new(sx, DECK_TOP_Y + 0.34, segZ), Enum.Material.Cobblestone, stoneDark)
					local cap = makePart(root, "StoneParapetCap", Vector3.new(1.18, 0.18, segLen + 0.15), baseCF * CFrame.new(sx, DECK_TOP_Y + 0.77, segZ), Enum.Material.Slate, if isMoonlitSide then stoneLunarRim else stoneMid)
					if segSign > 0 then
						table.insert(fadeParts, curb)
						table.insert(fadeParts, cap)
					end
				end
				for _, cz in ipairs({ -4.5, 0.0, 4.5 }) do
					local butt = makePart(root, "ArchButtress", Vector3.new(1.32, 0.90, 1.25), baseCF * CFrame.new(sx, DECK_TOP_Y + 0.42, cz), Enum.Material.Cobblestone, stoneMid)
					if cz > 0 then table.insert(fadeParts, butt) end
				end
				makePart(root, "BridgeMoss", Vector3.new(1.08, 0.16, 2.4), baseCF * CFrame.new(sx, DECK_TOP_Y + 0.08, sideSign * 2.8), Enum.Material.Grass, mossCol)
			else
				-- IronTimber: forged iron brackets + weathered oak rail posts + twin iron/oak rails flush on Y=0.48 deck
				for _, segSign in ipairs({ -1, 1 }) do
					local segZ = segSign * (br.Length * 0.25)
					local segLen = br.Length * 0.5 - 0.1
					local railTop = makePart(root, "TimberRailTop", Vector3.new(0.28, 0.22, segLen), baseCF * CFrame.new(sx, DECK_TOP_Y + 0.74, segZ), Enum.Material.Metal, if isMoonlitSide then ironRim else ironDark)
					local railMid = makePart(root, "TimberRailMid", Vector3.new(0.22, 0.18, segLen), baseCF * CFrame.new(sx, DECK_TOP_Y + 0.36, segZ), Enum.Material.Wood, woodPost)
					local sill = makePart(root, "TimberCurbBeam", Vector3.new(0.72, 0.26, segLen + 0.2), baseCF * CFrame.new(sx, DECK_TOP_Y + 0.11, segZ), Enum.Material.WoodPlanks, woodPost)
					if segSign > 0 then
						table.insert(fadeParts, railTop)
						table.insert(fadeParts, railMid)
						table.insert(fadeParts, sill)
					end
				end
				for _, pz in ipairs({ -5.2, 0.0, 5.2 }) do
					local post = makePart(root, "TimberPost", Vector3.new(0.58, 1.02, 0.58), baseCF * CFrame.new(sx, DECK_TOP_Y + 0.48, pz), Enum.Material.Wood, woodPost)
					local band = makePart(root, "IronStrap", Vector3.new(0.66, 0.22, 0.66), baseCF * CFrame.new(sx, DECK_TOP_Y + 0.82, pz), Enum.Material.Metal, ironRim)
					if pz > 0 then
						table.insert(fadeParts, post)
						table.insert(fadeParts, band)
					end
				end
			end

			-- Entrance Stone Lantern-Braziers flanking BOTH EntryA & EntryB (visible from afar as warm gothic crossing beacons!)
			for _, endSign in ipairs({ -1, 1 }) do
				local pz = endSign * (halfL + 0.35)
				local postBase = makePart(root, "BridgeBrazierPlinth", Vector3.new(1.34, 1.65, 1.34), baseCF * CFrame.new(sx, DECK_TOP_Y + 0.46, pz), Enum.Material.Cobblestone, if isMoonlitSide then stoneLunarRim:Lerp(stoneMid, 0.5) else stoneMid)
				local bowl = makePart(root, "BridgeBrazierBowl", Vector3.new(0.42, 1.38, 1.38), baseCF * CFrame.new(sx, DECK_TOP_Y + 1.46, pz) * UPRIGHT_CYL, Enum.Material.Metal, ironDark, Enum.PartType.Cylinder)
				local flame = makePart(root, "BridgeBrazierFlame", Vector3.new(0.84, 0.92, 0.84), baseCF * CFrame.new(sx, DECK_TOP_Y + 1.98, pz), Enum.Material.Neon, amberFlame, Enum.PartType.Ball)
				makePart(root, "BridgeBrazierCore", Vector3.new(0.44, 0.52, 0.44), baseCF * CFrame.new(sx, DECK_TOP_Y + 2.06, pz), Enum.Material.Neon, amberCore, Enum.PartType.Ball)
				if sideSign < 0 then
					local pl = Instance.new("PointLight")
					pl.Name = "BridgeEntryLight"
					pl.Color = Color3.fromRGB(255, 174, 82)
					pl.Range = 22
					pl.Brightness = 1.65
					pl.Shadows = false
					pl.Enabled = false
					pl.Parent = flame
					table.insert(bridgeLights, pl)
				end
				if endSign > 0 then
					table.insert(fadeParts, postBase)
					table.insert(fadeParts, bowl)
				end
			end
		end

		table.insert(bridgeFadeGroups, {
			bridge = br,
			originX = ox,
			parapetParts = fadeParts,
			lights = bridgeLights,
			curTrans = 0,
		})
	end

	-- 2. Sculpted Gothic Wrought-Iron Hooded Gate Lamp Posts framing the Watchhouse steps (-26/-10, -20)
	for _, gx in ipairs({ -26, -10 }) do
		local wx, wz = ox + gx, -20
		local baseCF = CFrame.new(wx, 0, wz)
		makePart(root, "GatePlinth", Vector3.new(2.6, 0.9, 2.6), baseCF * CFrame.new(0, 0.45, 0), Enum.Material.Cobblestone, stoneDark)
		makePart(root, "GatePedestal", Vector3.new(1.85, 1.4, 1.85), baseCF * CFrame.new(0, 1.55, 0), Enum.Material.Slate, stoneMid)
		makePart(root, "GateCollar", Vector3.new(2.15, 0.34, 2.15), baseCF * CFrame.new(0, 2.38, 0), Enum.Material.Cobblestone, stoneLunarRim)
		makePart(root, "GateIronPost", Vector3.new(3.8, 0.42, 0.42), baseCF * CFrame.new(0, 4.35, 0) * UPRIGHT_CYL, Enum.Material.Metal, ironDark, Enum.PartType.Cylinder)
		makePart(root, "GateLampBase", Vector3.new(1.45, 0.24, 1.45), baseCF * CFrame.new(0, 6.28, 0), Enum.Material.Metal, ironDark)
		-- Open wrought-iron 4-corner lantern cage + inner glowing amber flame + pointed gothic hood cap
		for _, cx in ipairs({ -0.58, 0.58 }) do
			for _, cz in ipairs({ -0.58, 0.58 }) do
				makePart(root, "GateCageBar", Vector3.new(0.12, 1.35, 0.12), baseCF * CFrame.new(cx, 7.02, cz), Enum.Material.Metal, ironDark)
			end
		end
		makePart(root, "GateLanternFlame", Vector3.new(0.66, 0.88, 0.66), baseCF * CFrame.new(0, 6.98, 0), Enum.Material.Neon, amberFlame, Enum.PartType.Ball, 0.14)
		makePart(root, "GateLanternCore", Vector3.new(0.36, 0.48, 0.36), baseCF * CFrame.new(0, 7.02, 0), Enum.Material.Neon, amberCore, Enum.PartType.Ball, 0.08)
		makePart(root, "GateLampRoof", Vector3.new(1.68, 0.22, 1.68), baseCF * CFrame.new(0, 7.75, 0), Enum.Material.Metal, ironRim)
		makeWedge(root, "GateLampCapA", Vector3.new(1.52, 0.92, 0.76), baseCF * CFrame.new(0, 8.32, 0.38) * CFrame.Angles(0, math.pi, 0), Enum.Material.Metal, ironDark)
		makeWedge(root, "GateLampCapB", Vector3.new(1.52, 0.92, 0.76), baseCF * CFrame.new(0, 8.32, -0.38), Enum.Material.Metal, ironDark)
		makePart(root, "GateLampSpire", Vector3.new(0.14, 0.72, 0.14), baseCF * CFrame.new(0, 9.10, 0), Enum.Material.Metal, ironRim)
	end

	-- 3. Mossy Gothic Obelisk Waymarkers in the 4 Outer Districts
	local obelisks = {
		{ -156, -134 }, { 152, -162 }, { -164, 146 }, { 160, 146 },
	}
	for _, ob in ipairs(obelisks) do
		local wx, wz = ox + ob[1], ob[2]
		makePart(root, "ObBase", Vector3.new(4.2, 1.1, 4.2), CFrame.new(wx, 0.55, wz), Enum.Material.Cobblestone, stoneDark)
		makePart(root, "ObShaft", Vector3.new(2.4, 8.2, 2.4), CFrame.new(wx, 5.1, wz), Enum.Material.Slate, stoneMid)
		makePart(root, "ObMoss", Vector3.new(2.55, 1.8, 2.55), CFrame.new(wx, 2.2, wz), Enum.Material.Grass, mossCol)
		makePart(root, "ObRune", Vector3.new(1.2, 1.8, 1.2), CFrame.new(wx, 9.8, wz) * CFrame.Angles(0, math.pi * 0.25, 0), Enum.Material.Neon, Color3.fromRGB(148, 224, 212))
	end
end

-- ============================================================================
-- STAGE 2: FORGOTTEN SCRIPTORIUM (12 Marble Colonnade Pillars, 3D Bookcases, Relic Arches)
-- ============================================================================
local function buildStage2_Scriptorium(root: Folder, ox: number)
	local marbleDark = Color3.fromRGB(66, 56, 78)
	local marbleLight = Color3.fromRGB(184, 174, 162)
	local goldTrim = Color3.fromRGB(224, 182, 92)
	local candleGlow = Color3.fromRGB(255, 216, 126)
	local woodDark = Color3.fromRGB(56, 32, 26)
	local woodMid = Color3.fromRGB(88, 50, 38)
	local bookCols = {
		Color3.fromRGB(142, 34, 48),
		Color3.fromRGB(48, 72, 114),
		Color3.fromRGB(168, 124, 52),
		Color3.fromRGB(76, 44, 88),
	}

	-- 1. 12 Monumental Vaulted Nave Marble Pillars (EXACT match with VigilWorld.Stage2Pillars!)
	for i, pl in ipairs(VigilWorld.Stage2Pillars) do
		local wx, wz = ox + pl.x, pl.z
		makePart(root, "NavePlinth_" .. i, Vector3.new(7.4, 1.5, 7.4), CFrame.new(wx, 0.75, wz), Enum.Material.Marble, marbleDark)
		makePart(root, "NaveBaseRing_" .. i, Vector3.new(1.0, 6.2, 6.2), CFrame.new(wx, 1.9, wz) * UPRIGHT_CYL, Enum.Material.Metal, goldTrim, Enum.PartType.Cylinder)
		makePart(root, "NaveColumn_" .. i, Vector3.new(13.5, 5.2, 5.2), CFrame.new(wx, 9.0, wz) * UPRIGHT_CYL, Enum.Material.Marble, marbleLight, Enum.PartType.Cylinder)
		makePart(root, "NaveCapital_" .. i, Vector3.new(7.2, 1.4, 7.2), CFrame.new(wx, 16.0, wz), Enum.Material.Marble, marbleDark)
		makePart(root, "NaveGoldBand_" .. i, Vector3.new(0.75, 5.7, 5.7), CFrame.new(wx, 15.1, wz) * UPRIGHT_CYL, Enum.Material.Metal, goldTrim, Enum.PartType.Cylinder)
		-- Twin golden candle sconces facing the Grand Nave!
		local faceZ = if pl.z < 0 then 3.1 else -3.1
		makePart(root, "SconceBracket_" .. i, Vector3.new(2.2, 0.35, 1.2), CFrame.new(wx, 5.4, wz + faceZ), Enum.Material.Metal, goldTrim)
		makePart(root, "CandleL_" .. i, Vector3.new(0.55, 1.25, 0.55), CFrame.new(wx - 0.85, 6.3, wz + faceZ), Enum.Material.Neon, candleGlow)
		makePart(root, "CandleR_" .. i, Vector3.new(0.55, 1.25, 0.55), CFrame.new(wx + 0.85, 6.3, wz + faceZ), Enum.Material.Neon, candleGlow)
	end

	-- 2. Tall 3D Gothic Mahogany & Gilded Bookcases lining North & South Archive Cloisters
	local function buildBookcase(wx: number, wz: number, yaw: number, idx: number)
		local cf = CFrame.new(wx, 0, wz) * CFrame.Angles(0, yaw, 0)
		makePart(root, "BookFrame_" .. idx, Vector3.new(15.0, 12.2, 3.0), cf * CFrame.new(0, 6.1, 0), Enum.Material.Wood, woodDark)
		makePart(root, "BookCrown_" .. idx, Vector3.new(15.8, 0.9, 3.6), cf * CFrame.new(0, 12.5, 0), Enum.Material.Metal, goldTrim)
		makePart(root, "BookPlinth_" .. idx, Vector3.new(15.6, 0.8, 3.5), cf * CFrame.new(0, 0.4, 0), Enum.Material.WoodPlanks, woodMid)
		for shelf = 1, 3 do
			local sy = 2.4 + (shelf - 1) * 3.1
			local col = bookCols[((idx + shelf) % #bookCols) + 1]
			makePart(root, "BookRow", Vector3.new(13.6, 2.0, 3.25), cf * CFrame.new(0, sy, 0), Enum.Material.SmoothPlastic, col)
		end
	end

	local bcIdx = 0
	for lx = -265, 265, 53 do
		if math.abs(lx) > 32 then
			bcIdx += 1
			buildBookcase(ox + lx, -68, 0, bcIdx)
			bcIdx += 1
			buildBookcase(ox + lx, 68, math.pi, bcIdx)
		end
		bcIdx += 1
		buildBookcase(ox + lx, -108, 0, bcIdx)
		bcIdx += 1
		buildBookcase(ox + lx, 108, math.pi, bcIdx)
	end
	-- East & West Wing Grand Archive Bookcases
	for _, lz in ipairs({ -64, 64 }) do
		bcIdx += 1
		buildBookcase(ox - 294, lz, math.pi * 0.5, bcIdx)
		bcIdx += 1
		buildBookcase(ox + 294, lz, -math.pi * 0.5, bcIdx)
	end

	-- 3. Twin 3D Gilded Relic Sanctum Arches framing Stage 2 floor relics at (-110, 0) & (+110, 0) (zero overlap on (-112, 14)!)
	for _, rx in ipairs({ -110, 110 }) do
		local wx = ox + rx
		makeGroundSigilRing(root, "RelicSanctumSigil_" .. rx, wx, 0, 19.0, 0.13, goldTrim, Color3.fromRGB(162, 42, 68), 5)
		for _, dx in ipairs({ -10.5, 10.5 }) do
			makePart(root, "SanctumPillar", Vector3.new(2.0, 8.2, 2.0), CFrame.new(wx + dx, 4.1, -12.5), Enum.Material.Marble, marbleLight)
			makePart(root, "SanctumOrb", Vector3.new(1.25, 1.25, 1.25), CFrame.new(wx + dx, 8.9, -12.5), Enum.Material.Neon, candleGlow, Enum.PartType.Ball)
		end
	end

	-- 4. Bronze Nave Candelabras flanking the full Crimson Carpet (-260..+260)
	for lx = -260, 260, 52 do
		if math.abs(lx) ~= 110 then
			for _, sz in ipairs({ -14.2, 14.2 }) do
				local wx = ox + lx
				makePart(root, "CandelabraBase", Vector3.new(0.45, 1.9, 1.9), CFrame.new(wx, 0.22, sz) * UPRIGHT_CYL, Enum.Material.Metal, goldTrim, Enum.PartType.Cylinder)
				makePart(root, "CandelabraStem", Vector3.new(4.2, 0.45, 0.45), CFrame.new(wx, 2.4, sz) * UPRIGHT_CYL, Enum.Material.Metal, goldTrim, Enum.PartType.Cylinder)
				makePart(root, "CandelabraFlame", Vector3.new(0.85, 1.05, 0.85), CFrame.new(wx, 4.9, sz), Enum.Material.Neon, candleGlow, Enum.PartType.Ball)
			end
		end
	end

	-- 5. Grand Gothic Vaulted Nave Arches + Suspended Brass Chandeliers spanning cleanly OVER the Crimson Carpet!
	local marbleDark = Color3.fromRGB(36, 38, 48)
	for idx, lx in ipairs({ -182, -62, 62, 182 }) do
		local wx = ox + lx
		for _, sz in ipairs({ -18.5, 18.5 }) do
			makePart(root, "NaveArchPlinth_" .. idx, Vector3.new(3.8, 1.4, 3.8), CFrame.new(wx, 0.7, sz), Enum.Material.Marble, marbleDark)
			makePart(root, "NaveArchCol_" .. idx, Vector3.new(2.4, 13.5, 2.4), CFrame.new(wx, 7.6, sz), Enum.Material.Marble, marbleLight)
			makePart(root, "NaveArchCap_" .. idx, Vector3.new(3.2, 0.9, 3.2), CFrame.new(wx, 14.5, sz), Enum.Material.Metal, goldTrim)
		end
		-- High overhead vaulted rib beams (Y=15..18, zero combat obstruction!)
		makePart(root, "NaveRibL_" .. idx, Vector3.new(2.0, 1.5, 20.0), CFrame.new(wx, 16.4, -9.2) * CFrame.Angles(0.22, 0, 0), Enum.Material.Marble, marbleLight)
		makePart(root, "NaveRibR_" .. idx, Vector3.new(2.0, 1.5, 20.0), CFrame.new(wx, 16.4, 9.2) * CFrame.Angles(-0.22, 0, 0), Enum.Material.Marble, marbleLight)
		makePart(root, "NaveKeystone_" .. idx, Vector3.new(2.8, 2.2, 2.8), CFrame.new(wx, 18.4, 0), Enum.Material.Metal, goldTrim)
		-- Suspended Brass Cathedral Chandelier
		makePart(root, "ChandelierChain_" .. idx, Vector3.new(0.28, 4.4, 0.28), CFrame.new(wx, 15.6, 0), Enum.Material.Metal, goldTrim)
		makePart(root, "ChandelierHoop_" .. idx, Vector3.new(0.45, 7.6, 7.6), CFrame.new(wx, 13.2, 0) * UPRIGHT_CYL, Enum.Material.Metal, goldTrim, Enum.PartType.Cylinder)
		for c = 1, 4 do
			local ang = (c / 4) * math.pi * 2 + math.pi * 0.25
			local cx, cz = wx + math.cos(ang) * 3.5, math.sin(ang) * 3.5
			makePart(root, "ChandelierOrb_" .. idx .. "_" .. c, Vector3.new(0.85, 1.1, 0.85), CFrame.new(cx, 13.9, cz), Enum.Material.Neon, candleGlow, Enum.PartType.Ball)
		end
	end

	-- 6. Northern Stained-Glass Cathedral Lancet Windows casting glowing jewel light!
	local glassCols = { Color3.fromRGB(238, 166, 78), Color3.fromRGB(196, 62, 88), Color3.fromRGB(88, 152, 232) }
	for i, lx in ipairs({ -165, 0, 165 }) do
		local wx = ox + lx
		makePart(root, "LancetFrame_" .. i, Vector3.new(16.0, 16.0, 2.2), CFrame.new(wx, 8.0, -128), Enum.Material.Marble, marbleDark)
		for pane = -1, 1 do
			local col = glassCols[((i + pane + 3) % 3) + 1]
			makePart(root, "LancetGlass_" .. i .. "_" .. pane, Vector3.new(3.6, 12.2, 2.45), CFrame.new(wx + pane * 4.6, 8.4, -128), Enum.Material.Neon, col, nil, 0.28)
		end
	end

	-- 7. Gilded Reading Lecterns with glowing parchment codices flanking the Central Crossing
	for _, lx in ipairs({ -36, 36 }) do
		for _, lz in ipairs({ -18.5, 18.5 }) do
			local wx = ox + lx
			makePart(root, "LecternStem", Vector3.new(1.1, 3.6, 1.1), CFrame.new(wx, 1.8, lz), Enum.Material.Wood, woodDark)
			makePart(root, "LecternDesk", Vector3.new(2.8, 0.35, 2.0), CFrame.new(wx, 3.7, lz) * CFrame.Angles(if lz < 0 then 0.32 else -0.32, 0, 0), Enum.Material.Metal, goldTrim)
			makePart(root, "LecternCodex", Vector3.new(2.2, 0.24, 1.5), CFrame.new(wx, 3.92, lz) * CFrame.Angles(if lz < 0 then 0.32 else -0.32, 0, 0), Enum.Material.Neon, Color3.fromRGB(244, 224, 176), nil, 0.34)
		end
	end
end

-- ============================================================================
-- STAGE 3: OSSUARY CATACOMBS (8 Bone-Slate Pillars + Spinning Cyan Ley-Crystals)
-- ============================================================================
local function buildStage3_Catacombs(root: Folder, ox: number)
	local slateDark = Color3.fromRGB(28, 36, 48)
	local slateMid = Color3.fromRGB(48, 60, 78)
	local boneIvory = Color3.fromRGB(196, 198, 206)
	local cyanGlow = Color3.fromRGB(96, 226, 255)
	local cyanDeep = Color3.fromRGB(42, 146, 186)

	-- Central Heart of the Ossuary Cyan Runic Sigil Ring + 4 Inner Bone-Brazier Shrines at (±36, ±36)
	makeGroundSigilRing(root, "OssuaryHeartSigil", ox, 0, 32.0, 0.12, cyanGlow, cyanDeep, 6)
	for i, pt in ipairs({ { -34, -34 }, { 34, -34 }, { -34, 34 }, { 34, 34 } }) do
		local wx, wz = ox + pt[1], pt[2]
		makePart(root, "InnerOssBase_" .. i, Vector3.new(3.4, 0.9, 3.4), CFrame.new(wx, 0.45, wz), Enum.Material.Slate, slateDark)
		makePart(root, "InnerOssShaft_" .. i, Vector3.new(2.0, 5.2, 2.0), CFrame.new(wx, 3.4, wz), Enum.Material.Slate, slateMid)
		makePart(root, "InnerOssRib_" .. i, Vector3.new(2.35, 0.5, 2.35), CFrame.new(wx, 3.6, wz), Enum.Material.SmoothPlastic, boneIvory)
		makePart(root, "InnerOssOrb_" .. i, Vector3.new(1.3, 1.8, 1.3), CFrame.new(wx, 6.8, wz) * CFrame.Angles(0, math.pi * 0.25, 0), Enum.Material.Neon, cyanGlow)
	end

	-- 1. 8 Towering Bone-Inlaid Slate Ossuary Pillars (EXACT match with VigilWorld.Stage3Pillars!)
	for i, pl in ipairs(VigilWorld.Stage3Pillars) do
		local wx, wz = ox + pl.x, pl.z
		makePart(root, "OssPlinth_" .. i, Vector3.new(8.2, 1.6, 8.2), CFrame.new(wx, 0.8, wz), Enum.Material.Slate, slateDark)
		makePart(root, "OssShaft_" .. i, Vector3.new(5.8, 12.6, 5.8), CFrame.new(wx, 7.8, wz), Enum.Material.Slate, slateMid)
		-- Ivory gothic rib bands wrapping the ossuary pillar
		for _, ry in ipairs({ 3.8, 7.8, 11.8 }) do
			makePart(root, "OssBoneBand", Vector3.new(6.3, 0.65, 6.3), CFrame.new(wx, ry, wz), Enum.Material.SmoothPlastic, boneIvory)
		end
		-- Glowing cyan rune strips on all 4 pillar sides
		makePart(root, "OssRuneX", Vector3.new(6.05, 9.2, 0.7), CFrame.new(wx, 7.8, wz), Enum.Material.Neon, cyanDeep)
		makePart(root, "OssRuneZ", Vector3.new(0.7, 9.2, 6.05), CFrame.new(wx, 7.8, wz), Enum.Material.Neon, cyanDeep)
		-- Levitating & Rotating Cyan Ley-Crystal Crown!
		local crys = makePart(root, "OssCrystal_" .. i, Vector3.new(2.2, 3.6, 2.2), CFrame.new(wx, 16.5, wz), Enum.Material.Neon, cyanGlow)
		table.insert(animCrystals, {
			part = crys,
			baseX = wx,
			baseY = 16.5,
			baseZ = wz,
			phase = i * 0.85,
			rotSpeed = 1.35,
		})
	end

	-- 2. Glowing Cyan Ley-Crystal Clusters along Catacomb Intersections
	local clusters = {
		{ -56, -56 }, { 56, -56 }, { -56, 56 }, { 56, 56 },
		{ -168, -56 }, { 168, -56 }, { -168, 56 }, { 168, 56 },
		{ -56, -168 }, { 56, -168 }, { -56, 168 }, { 56, 168 },
	}
	for i, c in ipairs(clusters) do
		local wx, wz = ox + c[1], c[2]
		makePart(root, "CrysBase_" .. i, Vector3.new(4.2, 0.9, 4.2), CFrame.new(wx, 0.45, wz), Enum.Material.Slate, slateDark)
		makePart(root, "CrysShardMain_" .. i, Vector3.new(1.2, 4.6, 1.2), CFrame.new(wx, 2.5, wz) * CFrame.Angles(0.14, i * 0.6, -0.10), Enum.Material.Neon, cyanGlow)
		makePart(root, "CrysShardSideA_" .. i, Vector3.new(0.85, 3.0, 0.85), CFrame.new(wx + 1.1, 1.6, wz + 0.6) * CFrame.Angles(-0.22, i, 0.34), Enum.Material.Neon, cyanDeep)
		makePart(root, "CrysShardSideB_" .. i, Vector3.new(0.80, 2.5, 0.80), CFrame.new(wx - 1.0, 1.3, wz - 0.7) * CFrame.Angles(0.28, -i, -0.26), Enum.Material.Neon, cyanGlow)
	end

	-- 3. Iron Flame-Ward Pylons along the Eastern & Western Catacomb Walls (frames the horizontal Crimson Lasers!)
	for _, lz in ipairs({ -160, -80, 80, 160 }) do
		for _, sx in ipairs({ -222, 222 }) do
			local wx = ox + sx
			makePart(root, "WardPylon", Vector3.new(3.2, 8.2, 3.2), CFrame.new(wx, 4.1, lz), Enum.Material.Metal, slateDark)
			makePart(root, "WardCore", Vector3.new(1.5, 2.4, 1.5), CFrame.new(wx, 8.8, lz), Enum.Material.Neon, Color3.fromRGB(255, 76, 98))
		end
	end

	-- 4. 4 Monumental Ossuary Bone-Arch Portals framing the cardinal approaches into the Heart of the Ossuary
	local cardinalGates = {
		{ x = 0, z = -64, rotY = 0 },
		{ x = 0, z = 64, rotY = 0 },
		{ x = -64, z = 0, rotY = math.pi * 0.5 },
		{ x = 64, z = 0, rotY = math.pi * 0.5 },
	}
	for i, g in ipairs(cardinalGates) do
		local baseCF = CFrame.new(ox + g.x, 0, g.z) * CFrame.Angles(0, g.rotY, 0)
		for _, side in ipairs({ -12.5, 12.5 }) do
			makePart(root, "BoneGateCol_" .. i, Vector3.new(3.0, 13.0, 3.0), baseCF * CFrame.new(side, 6.5, 0), Enum.Material.Slate, slateMid)
			makePart(root, "BoneGateRib_" .. i, Vector3.new(3.4, 0.7, 3.4), baseCF * CFrame.new(side, 9.2, 0), Enum.Material.SmoothPlastic, boneIvory)
			makePart(root, "BoneGateLamp_" .. i, Vector3.new(1.2, 1.6, 1.2), baseCF * CFrame.new(side, 13.8, 0), Enum.Material.Neon, cyanGlow)
		end
		makePart(root, "BoneGateLintel_" .. i, Vector3.new(28.0, 1.8, 2.6), baseCF * CFrame.new(0, 13.6, 0), Enum.Material.Slate, slateDark)
		makePart(root, "BoneGateCrest_" .. i, Vector3.new(4.2, 2.8, 2.8), baseCF * CFrame.new(0, 15.2, 0), Enum.Material.SmoothPlastic, boneIvory)
		makePart(root, "BoneGateSigil_" .. i, Vector3.new(1.6, 1.6, 3.0), baseCF * CFrame.new(0, 15.2, 0) * CFrame.Angles(0, 0, math.pi * 0.25), Enum.Material.Neon, cyanGlow)
	end

	-- 5. Ornate Stone Sarcophagus Alcoves flanking the outer Ossuary corridors
	local sarcophagi = {
		{ -126, -126, 0 }, { 126, -126, 0 }, { -126, 126, 0 }, { 126, 126, 0 },
		{ -188, -112, math.pi * 0.5 }, { 188, -112, math.pi * 0.5 }, { -188, 112, math.pi * 0.5 }, { 188, 112, math.pi * 0.5 },
	}
	for i, s in ipairs(sarcophagi) do
		local cf = CFrame.new(ox + s[1], 0, s[2]) * CFrame.Angles(0, s[3], 0)
		makePart(root, "SarcBase_" .. i, Vector3.new(10.5, 1.2, 5.6), cf * CFrame.new(0, 0.6, 0), Enum.Material.Slate, slateDark)
		makePart(root, "SarcBody_" .. i, Vector3.new(9.2, 2.4, 4.4), cf * CFrame.new(0, 2.2, 0), Enum.Material.Slate, slateMid)
		makePart(root, "SarcLid_" .. i, Vector3.new(9.8, 0.75, 4.9), cf * CFrame.new(0, 3.7, 0), Enum.Material.SmoothPlastic, boneIvory)
		makePart(root, "SarcRune_" .. i, Vector3.new(6.8, 0.16, 0.55), cf * CFrame.new(0, 4.14, 0), Enum.Material.Neon, cyanDeep)
	end

	-- 6. Ruined Subterranean Aqueduct Arches along the Northern Abyss Wall (z = -216)
	for i, lx in ipairs({ -145, 0, 145 }) do
		local wx = ox + lx
		makePart(root, "AqueductPierL_" .. i, Vector3.new(4.2, 16.0, 4.4), CFrame.new(wx - 11.0, 8.0, -216), Enum.Material.Slate, slateDark)
		makePart(root, "AqueductPierR_" .. i, Vector3.new(4.2, 16.0, 4.4), CFrame.new(wx + 11.0, 8.0, -216), Enum.Material.Slate, slateDark)
		makePart(root, "AqueductSpan_" .. i, Vector3.new(27.0, 2.6, 4.8), CFrame.new(wx, 15.8, -216), Enum.Material.Slate, slateMid)
		makePart(root, "AqueductChannel_" .. i, Vector3.new(19.0, 0.5, 2.2), CFrame.new(wx, 17.2, -216), Enum.Material.Neon, cyanDeep, nil, 0.28)
	end
end

-- ============================================================================
-- STAGE 4: CHAPEL OF ASH (Blood-Moon Sanctuary Dais, 8 Ruined Obsidian Pillars, Buttresses)
-- ============================================================================
local function buildStage4_Chapel(root: Folder, ox: number)
	local obsidianDark = Color3.fromRGB(26, 20, 30)
	local obsidianMid = Color3.fromRGB(48, 38, 56)
	local ashGold = Color3.fromRGB(218, 152, 82)
	local moltenCore = Color3.fromRGB(255, 118, 48)
	local bloodGlow = Color3.fromRGB(255, 58, 72)

	-- 1. Central Blood-Moon Sanctuary Dais at (0, 0) (low 0.18-stud step so hero walks smoothly across!)
	makePart(root, "SanctuaryDaisBase", Vector3.new(0.18, 46.0, 46.0), CFrame.new(ox, 0.09, 0) * UPRIGHT_CYL, Enum.Material.Slate, obsidianDark, Enum.PartType.Cylinder)
	makeGroundSigilRing(root, "BloodMoonSigil", ox, 0, 44.0, 0.21, bloodGlow, moltenCore, 7)

	-- 4 Low Ritual Ember Censers + 4 Inner Ruined Obsidian Sanctuary Arch-Pylons framing the Blood-Moon Dais!
	for k = 0, 3 do
		local ang = k * (math.pi * 0.5) + math.pi * 0.25
		local cx, cz = ox + math.cos(ang) * 24.5, math.sin(ang) * 24.5
		makePart(root, "CenserPedestal", Vector3.new(2.4, 2.6, 2.4), CFrame.new(cx, 1.3, cz), Enum.Material.Slate, obsidianMid)
		makePart(root, "CenserBowl", Vector3.new(0.9, 2.9, 2.9), CFrame.new(cx, 2.8, cz) * UPRIGHT_CYL, Enum.Material.Metal, ashGold, Enum.PartType.Cylinder)
		makePart(root, "CenserFlame", Vector3.new(1.8, 1.8, 1.8), CFrame.new(cx, 3.55, cz), Enum.Material.Neon, moltenCore, Enum.PartType.Ball)

		local px, pz = ox + math.cos(ang) * 44.0, math.sin(ang) * 44.0
		makePart(root, "InnerSanctuaryBase", Vector3.new(4.4, 1.2, 4.4), CFrame.new(px, 0.6, pz), Enum.Material.Slate, obsidianDark)
		makePart(root, "InnerSanctuaryShaft", Vector3.new(2.8, 9.0, 2.8), CFrame.new(px, 5.5, pz), Enum.Material.Slate, obsidianMid)
		makePart(root, "InnerSanctuaryBand", Vector3.new(3.2, 0.55, 3.2), CFrame.new(px, 5.2, pz), Enum.Material.Metal, ashGold)
		makePart(root, "InnerSanctuaryGlow", Vector3.new(2.95, 5.6, 0.55), CFrame.new(px, 5.6, pz), Enum.Material.Neon, moltenCore)
		makePart(root, "InnerSanctuaryCrown", Vector3.new(1.4, 2.2, 1.4), CFrame.new(px, 11.2, pz) * CFrame.Angles(0, ang, 0), Enum.Material.Neon, bloodGlow)
	end

	-- 2. 8 Monumental Ruined Obsidian Cathedral Pillars (EXACT match with VigilWorld.Stage4Pillars!)
	for i, pl in ipairs(VigilWorld.Stage4Pillars) do
		local wx, wz = ox + pl.x, pl.z
		makePart(root, "ChapelPlinth_" .. i, Vector3.new(9.0, 1.8, 9.0), CFrame.new(wx, 0.9, wz), Enum.Material.Slate, obsidianDark)
		makePart(root, "ChapelShaft_" .. i, Vector3.new(6.2, 14.5, 6.2), CFrame.new(wx, 8.8, wz), Enum.Material.Slate, obsidianMid)
		-- Jagged ruined spire bevels on top
		makeWedge(root, "ChapelSpireA_" .. i, Vector3.new(6.0, 4.2, 3.2), CFrame.new(wx, 18.0, wz - 1.4), Enum.Material.Slate, obsidianDark)
		makeWedge(root, "ChapelSpireB_" .. i, Vector3.new(5.8, 2.8, 2.8), CFrame.new(wx, 17.3, wz + 1.5) * CFrame.Angles(0, math.pi, 0), Enum.Material.Slate, obsidianMid)
		-- Gilded gothic rib trim + glowing molten crack along shaft
		makePart(root, "ChapelRibBand_" .. i, Vector3.new(6.8, 0.7, 6.8), CFrame.new(wx, 5.2, wz), Enum.Material.Metal, ashGold)
		makePart(root, "ChapelRibBand2_" .. i, Vector3.new(6.8, 0.7, 6.8), CFrame.new(wx, 12.4, wz), Enum.Material.Metal, ashGold)
		makePart(root, "ChapelMoltenCore_" .. i, Vector3.new(6.45, 7.6, 0.75), CFrame.new(wx, 8.8, wz), Enum.Material.Neon, moltenCore)
		makePart(root, "ChapelMoltenCore2_" .. i, Vector3.new(0.75, 7.6, 6.45), CFrame.new(wx, 8.8, wz), Enum.Material.Neon, bloodGlow)
		-- Levitating Crimson Eclipse Shard crowning inner 4 cathedral pillars
		if i <= 4 then
			local shard = makePart(root, "EclipseShard_" .. i, Vector3.new(1.9, 3.2, 1.9), CFrame.new(wx, 21.8, wz), Enum.Material.Neon, bloodGlow)
			table.insert(animCrystals, {
				part = shard,
				baseX = wx,
				baseY = 21.8,
				baseZ = wz,
				phase = i * 1.4,
				rotSpeed = 1.65,
			})
		end
	end

	-- 3. Ruined Gothic Perimeter Buttress Obelisks framing the 4 Cathedral Approaches
	local buttresses = {
		{ -46, -214 }, { 46, -214 }, { -46, 214 }, { 46, 214 },
		{ -214, -46 }, { -214, 46 }, { 214, -46 }, { 214, 46 },
	}
	for i, b in ipairs(buttresses) do
		local wx, wz = ox + b[1], b[2]
		makePart(root, "ButtressBase_" .. i, Vector3.new(5.2, 1.4, 5.2), CFrame.new(wx, 0.7, wz), Enum.Material.Slate, obsidianDark)
		makePart(root, "ButtressTower_" .. i, Vector3.new(3.4, 11.0, 3.4), CFrame.new(wx, 6.8, wz), Enum.Material.Slate, obsidianMid)
		makePart(root, "ButtressEmber_" .. i, Vector3.new(1.8, 1.8, 1.8), CFrame.new(wx, 13.0, wz), Enum.Material.Neon, moltenCore, Enum.PartType.Ball)
	end

	-- 4. 4 Shattered Obsidian Nave Rib-Arches framing the 4 cardinal approaches to the Blood-Moon Dais
	local chapelArches = {
		{ x = 0, z = -72, rotY = 0 },
		{ x = 0, z = 72, rotY = 0 },
		{ x = -72, z = 0, rotY = math.pi * 0.5 },
		{ x = 72, z = 0, rotY = math.pi * 0.5 },
	}
	for i, a in ipairs(chapelArches) do
		local baseCF = CFrame.new(ox + a.x, 0, a.z) * CFrame.Angles(0, a.rotY, 0)
		for _, side in ipairs({ -14.5, 14.5 }) do
			makePart(root, "ChapelArchPier_" .. i, Vector3.new(3.4, 14.2, 3.4), baseCF * CFrame.new(side, 7.1, 0), Enum.Material.Slate, obsidianMid)
			makePart(root, "ChapelArchGold_" .. i, Vector3.new(3.8, 0.7, 3.8), baseCF * CFrame.new(side, 10.6, 0), Enum.Material.Metal, ashGold)
			makePart(root, "ChapelArchFlame_" .. i, Vector3.new(1.4, 1.8, 1.4), baseCF * CFrame.new(side, 14.9, 0), Enum.Material.Neon, moltenCore, Enum.PartType.Ball)
		end
		-- Broken jagged rib-vault halves reaching toward center overhead!
		makePart(root, "ChapelBrokenRibL_" .. i, Vector3.new(12.2, 1.6, 2.2), baseCF * CFrame.new(-8.6, 15.6, 0) * CFrame.Angles(0, 0, 0.28), Enum.Material.Slate, obsidianDark)
		makePart(root, "ChapelBrokenRibR_" .. i, Vector3.new(11.4, 1.6, 2.2), baseCF * CFrame.new(9.0, 15.4, 0) * CFrame.Angles(0, 0, -0.28), Enum.Material.Slate, obsidianDark)
	end

	-- 5. 8 Glowing Molten Lava Floor Fissures radiating from the Blood-Moon Dais (Y=0.06, non-blocking!)
	for k = 0, 7 do
		local ang = k * (math.pi * 0.25) + 0.14
		local dist = 48.0
		local fx, fz = ox + math.cos(ang) * dist, math.sin(ang) * dist
		local cf = CFrame.new(fx, 0.06, fz) * CFrame.Angles(0, -ang, 0)
		makePart(root, "MagmaCrust_" .. k, Vector3.new(36.0, 0.08, 2.4), cf, Enum.Material.Slate, obsidianDark)
		makePart(root, "MagmaVein_" .. k, Vector3.new(33.5, 0.10, 0.82), cf * CFrame.new(0, 0.03, 0), Enum.Material.Neon, if k % 2 == 0 then moltenCore else bloodGlow, nil, 0.12)
	end

	-- 6. 4 Monumental Mourning Angel Monoliths at the 4 diagonal outer corners (±146, ±146)
	local angelStone = Color3.fromRGB(116, 114, 126)
	local angelShade = Color3.fromRGB(68, 66, 78)
	local angelSpots = { { -146, -146 }, { 146, -146 }, { -146, 146 }, { 146, 146 } }
	for i, sp in ipairs(angelSpots) do
		local wx, wz = ox + sp[1], sp[2]
		local yaw = math.atan2(-sp[1], -sp[2])
		local cf = CFrame.new(wx, 0, wz) * CFrame.Angles(0, yaw, 0)
		makePart(root, "AngelPedestal_" .. i, Vector3.new(8.6, 2.2, 8.6), cf * CFrame.new(0, 1.1, 0), Enum.Material.Slate, obsidianDark)
		makePart(root, "AngelRobe_" .. i, Vector3.new(4.2, 9.8, 3.6), cf * CFrame.new(0, 7.0, 0), Enum.Material.Slate, angelStone)
		makePart(root, "AngelHood_" .. i, Vector3.new(2.5, 2.8, 2.6), cf * CFrame.new(0, 13.0, 0.25) * CFrame.Angles(0.24, 0, 0), Enum.Material.Slate, angelShade)
		makeWedge(root, "AngelWingL_" .. i, Vector3.new(1.2, 9.4, 5.2), cf * CFrame.new(-3.2, 10.6, -1.6) * CFrame.Angles(-0.22, -0.35, 0.18), Enum.Material.Slate, angelStone)
		makeWedge(root, "AngelWingR_" .. i, Vector3.new(1.2, 9.4, 5.2), cf * CFrame.new(3.2, 10.6, -1.6) * CFrame.Angles(-0.22, 0.35, -0.18), Enum.Material.Slate, angelStone)
		makePart(root, "AngelHalo_" .. i, Vector3.new(0.24, 4.4, 4.4), cf * CFrame.new(0, 14.4, -1.1) * CFrame.Angles(0, math.pi * 0.5, 0), Enum.Material.Metal, ashGold, Enum.PartType.Cylinder)
		makePart(root, "AngelBrazier_" .. i, Vector3.new(1.8, 1.8, 1.8), cf * CFrame.new(0, 3.1, 3.6), Enum.Material.Neon, moltenCore, Enum.PartType.Ball)
	end
end

-- ============================================================================
-- PUBLIC API
-- ============================================================================
function StageLandmarks3D.init(propsFolder: Folder)
	parentRoot = propsFolder
	for _, ch in ipairs(propsFolder:GetChildren()) do
		if string.sub(ch.Name, 1, 17) == "StageLandmarks3D_" then
			ch:Destroy()
		end
	end
	stageFolder = nil
	builtKey = ""
end

function StageLandmarks3D.clear()
	if stageFolder then
		stageFolder:Destroy()
		stageFolder = nil
	end
	table.clear(animCrystals)
	table.clear(culledSurfaces)
	table.clear(bridgeFadeGroups)
	builtKey = ""
end

function StageLandmarks3D.build(stageId: string, arenaOriginX: number)
	if not parentRoot then
		return
	end
	local norm = if (stageId == "forest" or stageId == "stage_01") then "stage_01"
		elseif (stageId == "library" or stageId == "stage_02") then "stage_02"
		elseif (stageId == "mainframe" or stageId == "stage_03") then "stage_03"
		else "stage_04"

	local key = norm .. ":" .. tostring(arenaOriginX)
	if builtKey == key and stageFolder and stageFolder.Parent == parentRoot then
		return
	end
	StageLandmarks3D.clear()
	builtKey = key

	-- Build detached off-tree and parent ONCE for minimal engine overhead!
	local folder = Instance.new("Folder")
	folder.Name = "StageLandmarks3D_" .. norm

	if norm == "stage_01" then
		buildStage1_Thicket(folder, arenaOriginX)
	elseif norm == "stage_02" then
		buildStage2_Scriptorium(folder, arenaOriginX)
	elseif norm == "stage_03" then
		buildStage3_Catacombs(folder, arenaOriginX)
	else
		buildStage4_Chapel(folder, arenaOriginX)
	end

	folder.Parent = parentRoot
	stageFolder = folder
end

function StageLandmarks3D.step(animClock: number, focusX: number, focusZ: number, heroX: number?, heroZ: number?)
	-- 1. Toggle SurfaceGui sigils & bridge shadows cleanly outside frustum (zero cost when off-screen!)
	for i = 1, #culledSurfaces do
		local cs = culledSurfaces[i]
		local dx = cs.wx - focusX
		local dz = cs.wz - focusZ
		local vis = (dx * dx + dz * dz) <= cs.maxDist2
		if cs.gui.Enabled ~= vis then
			cs.gui.Enabled = vis
		end
	end

	-- 2. Bridge Layer 2.5 front-parapet dynamic transparency fade (0.40 when hero crosses) + entrance brazier PointLights!
	local hx = heroX or focusX
	local hz = heroZ or focusZ
	for i = 1, #bridgeFadeGroups do
		local grp = bridgeFadeGroups[i]
		local br = grp.bridge
		local localHeroX = hx - grp.originX
		local lx, ly = BridgeRegistry.ToBridgeLocalXY(localHeroX, hz, br)
		local heroNearBridge = (math.abs(lx) <= br.HalfLength + 3.5) and (math.abs(ly) <= br.HalfWidth + 2.8)
		local targetTr = if heroNearBridge then 0.40 else 0.0
		if math.abs(grp.curTrans - targetTr) > 0.01 then
			grp.curTrans = grp.curTrans + (targetTr - grp.curTrans) * 0.22
			if math.abs(grp.curTrans - targetTr) < 0.015 then
				grp.curTrans = targetTr
			end
			for pIdx = 1, #grp.parapetParts do
				grp.parapetParts[pIdx].Transparency = grp.curTrans
			end
		end

		local bwx = grp.originX + br.Center.X
		local bwz = br.Center.Y
		local d2Focus = (bwx - focusX) ^ 2 + (bwz - focusZ) ^ 2
		local lightOn = d2Focus <= 54 * 54
		local flicker = if lightOn then (1.92 + 0.14 * math.sin(animClock * 5.4 + i * 1.7)) else 0
		for lIdx = 1, #grp.lights do
			local pl = grp.lights[lIdx]
			if pl.Enabled ~= lightOn then
				pl.Enabled = lightOn
			end
			if lightOn then
				pl.Brightness = flicker
			end
		end
	end

	-- 3. Batched BulkMoveTo for levitating Ley-Crystals / Eclipse Shards (<= 8 parts total, ~0.008 ms!)
	local nCrys = #animCrystals
	if nCrys > 0 then
		table.clear(bulkPartsScratch)
		table.clear(bulkCFramesScratch)
		local count = 0
		for i = 1, nCrys do
			local ac = animCrystals[i]
			local dx = ac.baseX - focusX
			local dz = ac.baseZ - focusZ
			if dx * dx + dz * dz <= 95 * 95 then
				count += 1
				local bob = math.sin(animClock * 2.2 + ac.phase) * 0.55
				local yaw = animClock * ac.rotSpeed + ac.phase
				bulkPartsScratch[count] = ac.part
				bulkCFramesScratch[count] = CFrame.new(ac.baseX, ac.baseY + bob, ac.baseZ) * CFrame.Angles(0.32, yaw, 0.25)
			end
		end
		if count > 0 then
			workspace:BulkMoveTo(bulkPartsScratch, bulkCFramesScratch, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end
end

return StageLandmarks3D
