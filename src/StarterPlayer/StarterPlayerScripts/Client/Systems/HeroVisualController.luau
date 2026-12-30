--!strict
--!optimize 2
-- HeroVisualController.luau
-- Stage 5 Overhaul: 5-Layer Real Gothic Skin Visual Engine (ZERO lazy recolors!)
--   * Applies SkinVisualSpec synchronously onto any Hero3DActor (live combat AND 3D ViewportFrame Fitting Room!)
--   * Layer 1: Sculpted 3D Headgear (Hood, WideHat, IronMask, CrownSpikes, Horns, HaloEclipse, Veil, PlagueMask)
--   * Layer 2: Sculpted 3D CloakStyle (Standard, Tattered, HighCollar, LongScarf, WingedAsh, LayeredRobe) + armor seams
--   * Layer 3: Animated 3D BackAccessory (IronHalo, SunHalo, FloatingTome, ShadowWings, EclipseRing, CinderSpikes, BloodCrown, FrostCrystals)
--   * Layer 4: 3D WeaponShape ornaments + WeaponVFXTint on weapon neon/trails
--   * Layer 5: SkinAuraController (underfoot rotating aura ring at calibrated Y=0.258, ZOffset=0.056 + idle floating ParticleEmitters)
--   * All 3D skin attachments move via HeroModel3D's single BulkMoveTo pass (0 runtime allocations, 60 FPS!).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local SkinRegistry = require(Config:WaitForChild("SkinRegistry"))

local HeroVisualController = {}

local UPRIGHT_CYL = CFrame.Angles(0, 0, math.pi * 0.5)
local HIDE_CF = CFrame.new(0, -160, 0)

-- Color safety clamps prevent ANY skin Neon/Fabric part from blowing out into blinding #FFFFFF under Bloom + Lantern!
local function safeNeonColor(c: Color3): Color3
	local h, s, v = c:ToHSV()
	-- If near-white (very low saturation), tint gently into crisp cool-silver or warm-champagne below Bloom blowout!
	if s < 0.16 and v > 0.80 then
		return Color3.fromRGB(186, 206, 224)
	end
	return Color3.fromHSV(h, math.max(s, 0.28), math.min(v, 0.78))
end

local function safeFabricColor(c: Color3): Color3
	local h, s, v = c:ToHSV()
	-- Rich desaturated dark gothic cloth/leather (V <= 0.42 prevents washed-out pastel pink/salmon under bright moonlight!)
	return Color3.fromHSV(h, math.min(s, 0.68), math.min(v, 0.42))
end

local function safeMetalColor(c: Color3): Color3
	local h, s, v = c:ToHSV()
	return Color3.fromHSV(h, math.min(s, 0.52), math.clamp(v, 0.24, 0.64))
end

export type SkinPartBind = {
	part: BasePart,
	anchor: "Head" | "Chest" | "HandR" | "Root",
	localCF: CFrame,
	animKind: string?, -- nil | "SpinZ" | "OrbitTome" | "WingL" | "WingR" | "Scarf" | "CrownBob" | "WeaponOrbit" | "CrystalOrbit"
	animIdx: number?,
}

export type SkinVisualState = {
	skinId: string,
	spec: SkinRegistry.SkinVisualSpec?,
	parts: { SkinPartBind },
	auraRingPart: Part?,
	auraRingGui: SurfaceGui?,
	emitters: { ParticleEmitter },
}

local AURA_RING_GLYPHS: { [string]: string } = {
	RunicRing = "      ·   ◈   ·      \n   *   - = -   *   \n ·  /           \\  · \n◈  |             |  ◈\n ·  \\           /  · \n   *   - = -   *   \n      ·   ◈   ·      ",
	CinderFlames = "      ^   *   ^      \n   *   ~ # ~   *   \n ^  (           )  ^ \n*  #             #  *\n ^  (           )  ^ \n   *   ~ # ~   *   \n      ^   *   ^      ",
	BloodMist = "      ~   °   ~      \n   °   ≈   ≈   °   \n ~  (           )  ~ \n°  ≈             ≈  °\n ~  (           )  ~ \n   °   ≈   ≈   °   \n      ~   °   ~      ",
	EclipseCorona = "      ✦   ◉   ✦      \n   -   = = =   -   \n ✦  /           \\  ✦ \n◉  |             |  ◉\n ✦  \\           /  ✦ \n   -   = = =   -   \n      ✦   ◉   ✦      ",
	StormArcs = "      ⚡   *   ⚡      \n   /   ~   ~   \\   \n *  |           |  * \n~  ⚡             ⚡  ~\n *  |           |  * \n   \\   ~   ~   /   \n      ⚡   *   ⚡      ",
}

local function makeSkinPart(
	parent: Instance,
	name: string,
	size: Vector3,
	mat: Enum.Material,
	col: Color3,
	shape: Enum.PartType?,
	trans: number?
): Part
	local p = Instance.new("Part")
	p.Name = "Skin_" .. name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.Material = mat
	p.Color = col
	p.Transparency = trans or 0
	p.CFrame = HIDE_CF
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local function makeSkinWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	mat: Enum.Material,
	col: Color3,
	trans: number?
): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = "Skin_" .. name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Material = mat
	p.Color = col
	p.Transparency = trans or 0
	p.CFrame = HIDE_CF
	p.Parent = parent
	return p
end

local function clearState(actor: any)
	if actor.skinFolder then
		actor.skinFolder:ClearAllChildren()
	end
	if actor.skinState and actor.skinState.auraRingPart then
		actor.skinState.auraRingPart:Destroy()
	end
	actor.skinState = nil
end

-- ============================================================================
-- 1. HEADGEAR BUILDERS (Anchored to Head CFrame — sculpted cleanly ABOVE/BEHIND head, ZERO face/torso occlusion!)
-- ============================================================================
local function buildHeadgear(folder: Folder, binds: { SkinPartBind }, preset: string, pal: any, sc: number)
	if preset == "None" then return end
	local dark = safeFabricColor(pal.CloakShadow)
	local mid = safeFabricColor(pal.CloakMid)
	local light = safeFabricColor(pal.CloakLight)
	local acc = safeMetalColor(pal.ArmorAccent)
	local core = safeNeonColor(pal.EmissiveCore)
	local rim = safeNeonColor(pal.EmissiveRim)

	local function add(name: string, sz: Vector3, mat: Enum.Material, col: Color3, cf: CFrame, shape: Enum.PartType?, tr: number?)
		local p = makeSkinPart(folder, name, sz * sc, mat, col, shape, tr)
		table.insert(binds, { part = p, anchor = "Head", localCF = cf })
	end
	local function addW(name: string, sz: Vector3, mat: Enum.Material, col: Color3, cf: CFrame, tr: number?)
		local p = makeSkinWedge(folder, name, sz * sc, mat, col, tr)
		table.insert(binds, { part = p, anchor = "Head", localCF = cf })
	end

	if preset == "Hood" then
		add("HoodTop", Vector3.new(1.48, 0.24, 1.56), Enum.Material.Fabric, dark, CFrame.new(0, 0.78 * sc, 0.14 * sc) * CFrame.Angles(-0.18, 0, 0))
		addW("HoodPeak", Vector3.new(0.86, 0.44, 0.96), Enum.Material.Fabric, dark:Lerp(mid, 0.35), CFrame.new(0, 0.96 * sc, 0.62 * sc) * CFrame.Angles(-0.36, math.pi, 0))
		add("HoodTrim", Vector3.new(1.50, 0.07, 0.09), Enum.Material.Neon, rim, CFrame.new(0, 0.72 * sc, -0.66 * sc), nil, 0.26)
	elseif preset == "WideHat" then
		-- Sculpted Bloodborne Hunter's Tricorn / Conical Witch-Hunter Hat (deep charcoal-leather crown, swept brim, antique bronze buckle — ZERO blocky pink cubes!)
		local hatDark = dark:Lerp(Color3.fromRGB(22, 20, 26), 0.45)
		local hatCrownCol = mid:Lerp(hatDark, 0.52)
		add("HatBrim", Vector3.new(0.09, 2.68, 2.68), Enum.Material.Leather, hatDark, CFrame.new(0, 0.72 * sc, 0.06 * sc) * CFrame.Angles(-0.14, 0, 0) * UPRIGHT_CYL, Enum.PartType.Cylinder)
		add("HatBrimRim", Vector3.new(0.11, 2.74, 2.74), Enum.Material.Metal, acc:Lerp(hatDark, 0.55), CFrame.new(0, 0.70 * sc, 0.06 * sc) * CFrame.Angles(-0.14, 0, 0) * UPRIGHT_CYL, Enum.PartType.Cylinder)
		add("HatCrownBase", Vector3.new(0.76, 1.38, 1.38), Enum.Material.Leather, hatCrownCol, CFrame.new(0, 1.08 * sc, 0.08 * sc) * CFrame.Angles(-0.16, 0, 0) * UPRIGHT_CYL, Enum.PartType.Cylinder)
		add("HatCrownUpper", Vector3.new(0.62, 0.96, 0.96), Enum.Material.Leather, hatDark, CFrame.new(0, 1.56 * sc, 0.16 * sc) * CFrame.Angles(-0.24, 0, 0) * UPRIGHT_CYL, Enum.PartType.Cylinder)
		addW("HatTipPeak", Vector3.new(0.56, 0.64, 0.66), Enum.Material.Leather, hatDark, CFrame.new(0, 1.98 * sc, 0.28 * sc) * CFrame.Angles(-0.28, math.pi, 0))
		add("HatBand", Vector3.new(0.15, 1.44, 1.44), Enum.Material.Metal, acc, CFrame.new(0, 0.84 * sc, 0.07 * sc) * CFrame.Angles(-0.16, 0, 0) * UPRIGHT_CYL, Enum.PartType.Cylinder)
		add("HatBuckleFrame", Vector3.new(0.28, 0.22, 0.09), Enum.Material.Metal, acc, CFrame.new(0, 0.84 * sc, -0.70 * sc))
		add("HatBuckle", Vector3.new(0.16, 0.14, 0.10), Enum.Material.Neon, rim, CFrame.new(0, 0.84 * sc, -0.72 * sc), nil, 0.24)
	elseif preset == "IronMask" then
		-- Forged sculpted gothic half-visor (crisp dark-ivory SmoothPlastic, never Neon blowout!)
		add("MaskFace", Vector3.new(1.12, 0.92, 0.18), Enum.Material.SmoothPlastic, light, CFrame.new(0, 0.06 * sc, -0.74 * sc))
		add("MaskBrow", Vector3.new(1.20, 0.16, 0.22), Enum.Material.Metal, acc, CFrame.new(0, 0.48 * sc, -0.72 * sc))
		add("MaskCrack", Vector3.new(0.06, 0.72, 0.06), Enum.Material.Neon, rim, CFrame.new(0.14 * sc, 0.06 * sc, -0.84 * sc) * CFrame.Angles(0, 0, 0.18), nil, 0.18)
		add("MaskEyeL", Vector3.new(0.24, 0.09, 0.08), Enum.Material.Neon, rim, CFrame.new(-0.24 * sc, 0.16 * sc, -0.84 * sc) * CFrame.Angles(0, 0, -0.14), nil, 0.12)
		add("MaskEyeR", Vector3.new(0.24, 0.09, 0.08), Enum.Material.Neon, rim, CFrame.new(0.24 * sc, 0.16 * sc, -0.84 * sc) * CFrame.Angles(0, 0, 0.14), nil, 0.12)
	elseif preset == "CrownSpikes" then
		add("CrownBand", Vector3.new(0.18, 1.56, 1.56), Enum.Material.Metal, acc, CFrame.new(0, 0.82 * sc, 0) * UPRIGHT_CYL, Enum.PartType.Cylinder)
		for k = 0, 4 do
			local a = (k / 5) * math.pi * 2 - math.pi * 0.5
			local h = if k == 0 then 0.92 else 0.62
			local cx = math.cos(a) * 0.70 * sc
			local cz = math.sin(a) * 0.70 * sc
			add("CrownSpike_" .. k, Vector3.new(0.14, h, 0.14), Enum.Material.Metal, acc, CFrame.new(cx, (0.90 + h * 0.42) * sc, cz) * CFrame.Angles(0, -a, 0))
		end
		add("CrownGem", Vector3.new(0.20, 0.26, 0.12), Enum.Material.Neon, rim, CFrame.new(0, 0.88 * sc, -0.80 * sc), nil, 0.16)
	elseif preset == "Horns" then
		add("HornCirclet", Vector3.new(0.16, 1.52, 1.52), Enum.Material.Metal, acc, CFrame.new(0, 0.74 * sc, 0) * UPRIGHT_CYL, Enum.PartType.Cylinder)
		for _, side in ipairs({ -1, 1 }) do
			add("HornBase" .. side, Vector3.new(0.24, 0.86, 0.24), Enum.Material.Metal, dark, CFrame.new(side * 0.66 * sc, 1.02 * sc, -0.06 * sc) * CFrame.Angles(-0.24, 0, side * -0.48))
			add("HornTip" .. side, Vector3.new(0.15, 0.92, 0.15), Enum.Material.Metal, acc, CFrame.new(side * 1.04 * sc, 1.54 * sc, 0.16 * sc) * CFrame.Angles(-0.10, 0, side * -0.18))
			add("HornTipGlow" .. side, Vector3.new(0.10, 0.28, 0.10), Enum.Material.Neon, rim, CFrame.new(side * 1.14 * sc, 1.94 * sc, 0.22 * sc) * CFrame.Angles(-0.10, 0, side * -0.18), nil, 0.22)
		end
	elseif preset == "HaloEclipse" then
		add("EclipseBand", Vector3.new(0.16, 1.58, 1.58), Enum.Material.Metal, dark, CFrame.new(0, 0.78 * sc, 0) * UPRIGHT_CYL, Enum.PartType.Cylinder)
		add("EclipseCrest", Vector3.new(0.76, 0.16, 0.10), Enum.Material.Metal, acc, CFrame.new(0, 0.98 * sc, -0.78 * sc))
		add("EclipseGem", Vector3.new(0.18, 0.18, 0.10), Enum.Material.Neon, rim, CFrame.new(0, 0.98 * sc, -0.84 * sc), nil, 0.16)
		add("EclipseRayL", Vector3.new(0.10, 0.64, 0.10), Enum.Material.Metal, acc, CFrame.new(-0.46 * sc, 1.22 * sc, -0.66 * sc) * CFrame.Angles(0, 0, 0.34))
		add("EclipseRayR", Vector3.new(0.10, 0.64, 0.10), Enum.Material.Metal, acc, CFrame.new(0.46 * sc, 1.22 * sc, -0.66 * sc) * CFrame.Angles(0, 0, -0.34))
	elseif preset == "Veil" then
		-- Sculpted Lunar Crescent Diadem cleanly ON TOP of head + sheer non-Neon trailing fabric veil strictly BEHIND head!
		local diademCol = dark:Lerp(acc, 0.72)
		local veilCol = dark:Lerp(mid, 0.45)
		add("MoonBand", Vector3.new(0.14, 1.48, 1.48), Enum.Material.SmoothPlastic, diademCol, CFrame.new(0, 0.78 * sc, 0.04 * sc) * UPRIGHT_CYL, Enum.PartType.Cylinder)
		add("MoonCrescentC", Vector3.new(0.44, 0.14, 0.10), Enum.Material.SmoothPlastic, diademCol, CFrame.new(0, 0.98 * sc, -0.66 * sc))
		add("MoonCrescentL", Vector3.new(0.11, 0.56, 0.10), Enum.Material.SmoothPlastic, diademCol, CFrame.new(-0.30 * sc, 1.22 * sc, -0.62 * sc) * CFrame.Angles(0, 0, 0.40))
		add("MoonCrescentR", Vector3.new(0.11, 0.56, 0.10), Enum.Material.SmoothPlastic, diademCol, CFrame.new(0.30 * sc, 1.22 * sc, -0.62 * sc) * CFrame.Angles(0, 0, -0.40))
		add("MoonGem", Vector3.new(0.14, 0.20, 0.10), Enum.Material.Neon, rim, CFrame.new(0, 1.02 * sc, -0.74 * sc), nil, 0.34)
		-- Translucent rear fabric veil (Fabric, NEVER Neon, strictly behind head Z=+0.92!)
		add("LunarVeilBack", Vector3.new(1.36, 1.85, 0.08), Enum.Material.Fabric, veilCol, CFrame.new(0, -0.05 * sc, 0.92 * sc) * CFrame.Angles(0.22, 0, 0), nil, 0.62)
	elseif preset == "PlagueMask" then
		-- Sculpted gothic beaked apothecary mask + crisp small alchemy lenses
		add("BeakHood", Vector3.new(1.42, 1.22, 1.38), Enum.Material.Leather, dark, CFrame.new(0, 0.24 * sc, 0.12 * sc))
		add("BeakBridge", Vector3.new(0.46, 0.44, 0.92), Enum.Material.Metal, acc, CFrame.new(0, -0.02 * sc, -0.96 * sc) * CFrame.Angles(0.24, 0, 0))
		add("BeakTip", Vector3.new(0.28, 0.28, 0.74), Enum.Material.Metal, light, CFrame.new(0, -0.22 * sc, -1.48 * sc) * CFrame.Angles(0.34, 0, 0))
		add("LensL", Vector3.new(0.24, 0.24, 0.12), Enum.Material.Neon, rim, CFrame.new(-0.30 * sc, 0.18 * sc, -0.76 * sc), Enum.PartType.Ball, 0.14)
		add("LensR", Vector3.new(0.24, 0.24, 0.12), Enum.Material.Neon, rim, CFrame.new(0.30 * sc, 0.18 * sc, -0.76 * sc), Enum.PartType.Ball, 0.14)
	end
end

-- ============================================================================
-- 2. CLOAK STYLE & ARMOR TRIM BUILDERS (Anchored to Chest CFrame — ZERO torso-blocking slabs!)
-- ============================================================================
local function buildCloakStyle(folder: Folder, binds: { SkinPartBind }, style: string, rarity: string, pal: any, sc: number)
	local dark = safeFabricColor(pal.CloakShadow)
	local mid = safeFabricColor(pal.CloakMid)
	local light = safeFabricColor(pal.CloakLight)
	local acc = safeMetalColor(pal.ArmorAccent)
	local core = safeNeonColor(pal.EmissiveCore)
	local rim = safeNeonColor(pal.EmissiveRim)

	local function add(name: string, sz: Vector3, mat: Enum.Material, col: Color3, cf: CFrame, animKind: string?, animIdx: number?, tr: number?)
		local p = makeSkinPart(folder, name, sz * sc, mat, col, nil, tr)
		table.insert(binds, { part = p, anchor = "Chest", localCF = cf, animKind = animKind, animIdx = animIdx })
	end
	local function addW(name: string, sz: Vector3, mat: Enum.Material, col: Color3, cf: CFrame, animKind: string?, animIdx: number?, tr: number?)
		local p = makeSkinWedge(folder, name, sz * sc, mat, col, tr)
		table.insert(binds, { part = p, anchor = "Chest", localCF = cf, animKind = animKind, animIdx = animIdx })
	end

	-- Sleek crafted gothic collar gorget clasp + outer shoulder pauldrons (positioned outside R15 torso so PBR chest armor stays 100% crisp!)
	add("ClaspMedal", Vector3.new(0.34, 0.34, 0.09), Enum.Material.Metal, acc, CFrame.new(0, 0.86 * sc, -0.88 * sc) * CFrame.Angles(0, 0, math.pi * 0.25))
	add("ShoulderTrimL", Vector3.new(0.72, 0.18, 0.98), Enum.Material.Metal, acc, CFrame.new(-1.66 * sc, 1.02 * sc, 0.04 * sc) * CFrame.Angles(0, 0, 0.20))
	add("ShoulderTrimR", Vector3.new(0.72, 0.18, 0.98), Enum.Material.Metal, acc, CFrame.new(1.66 * sc, 1.02 * sc, 0.04 * sc) * CFrame.Angles(0, 0, -0.20))

	if style == "Tattered" then
		-- Sleek tapered 3-banner gothic hunter's cape using WedgePart swallow-tails (rich dark obsidian-cloth, ZERO bright pink slabs!)
		local clothDeep = dark:Lerp(Color3.fromRGB(22, 18, 24), 0.38)
		local clothSub = mid:Lerp(clothDeep, 0.48)
		add("MantleYoke", Vector3.new(2.05, 0.62, 0.14), Enum.Material.Fabric, clothDeep, CFrame.new(0, 0.72 * sc, 0.96 * sc) * CFrame.Angles(0.18, 0, 0))
		addW("TatterCenterL", Vector3.new(0.10, 2.85, 0.66), Enum.Material.Fabric, clothDeep, CFrame.new(-0.33 * sc, -0.82 * sc, 1.08 * sc) * CFrame.Angles(0.26, -math.pi * 0.5, math.pi), "Scarf", 1)
		addW("TatterCenterR", Vector3.new(0.10, 2.85, 0.66), Enum.Material.Fabric, clothDeep, CFrame.new(0.33 * sc, -0.82 * sc, 1.08 * sc) * CFrame.Angles(0.26, math.pi * 0.5, math.pi), "Scarf", 1)
		addW("TatterLeft", Vector3.new(0.09, 2.45, 0.52), Enum.Material.Fabric, clothSub, CFrame.new(-0.76 * sc, -0.68 * sc, 1.02 * sc) * CFrame.Angles(0.30, -math.pi * 0.5 + 0.16, math.pi - 0.12), "Scarf", 2)
		addW("TatterRight", Vector3.new(0.09, 2.45, 0.52), Enum.Material.Fabric, clothSub, CFrame.new(0.76 * sc, -0.68 * sc, 1.02 * sc) * CFrame.Angles(0.30, math.pi * 0.5 - 0.16, math.pi + 0.12), "Scarf", 3)
		add("TatterHemTrim", Vector3.new(0.26, 0.14, 0.12), Enum.Material.Metal, acc, CFrame.new(0, -1.96 * sc, 1.38 * sc) * CFrame.Angles(0.26, 0, math.pi * 0.25), "Scarf", 1)
	elseif style == "HighCollar" then
		-- Sculpted velvet royal gothic collar strictly behind neck + sweeping dark cape (ZERO Neon walls!)
		add("CollarBack", Vector3.new(2.05, 1.38, 0.16), Enum.Material.Fabric, dark, CFrame.new(0, 1.36 * sc, 0.92 * sc) * CFrame.Angles(-0.24, 0, 0))
		add("CollarLining", Vector3.new(1.86, 1.22, 0.08), Enum.Material.Fabric, safeFabricColor(pal.EmissiveRim), CFrame.new(0, 1.35 * sc, 0.82 * sc) * CFrame.Angles(-0.24, 0, 0))
		add("CollarRim", Vector3.new(2.08, 0.10, 0.18), Enum.Material.Metal, acc, CFrame.new(0, 2.02 * sc, 1.08 * sc) * CFrame.Angles(-0.24, 0, 0))
		add("RoyalCape", Vector3.new(2.25, 3.65, 0.14), Enum.Material.Fabric, dark, CFrame.new(0, -1.02 * sc, 1.06 * sc) * CFrame.Angles(0.26, 0, 0), "Scarf", 1)
		add("RoyalCapeTrim", Vector3.new(2.28, 0.16, 0.15), Enum.Material.Neon, rim, CFrame.new(0, -2.74 * sc, 1.54 * sc) * CFrame.Angles(0.26, 0, 0), "Scarf", 1, 0.26)
	elseif style == "LongScarf" then
		-- Sculpted rear fluttering streamer scarves (Fabric with thin Neon trim edge!)
		add("ScarfTailA", Vector3.new(0.62, 3.45, 0.10), Enum.Material.Fabric, mid, CFrame.new(-0.46 * sc, -0.84 * sc, 1.08 * sc) * CFrame.Angles(0.38, 0, -0.10), "Scarf", 1)
		add("ScarfTailB", Vector3.new(0.48, 3.05, 0.10), Enum.Material.Fabric, dark, CFrame.new(0.40 * sc, -0.74 * sc, 1.16 * sc) * CFrame.Angles(0.44, 0, 0.12), "Scarf", 2)
		add("ScarfTipGlow", Vector3.new(0.48, 0.18, 0.11), Enum.Material.Neon, rim, CFrame.new(0.40 * sc, -2.14 * sc, 1.82 * sc) * CFrame.Angles(0.44, 0, 0.12), "Scarf", 2, 0.24)
	elseif style == "WingedAsh" then
		-- Spiked dark-steel shoulder pauldrons with crisp molten filigree seams + rear dark ash cloak (ZERO torso-blocking boxes!)
		add("PauldronSpikeL", Vector3.new(0.32, 1.18, 0.32), Enum.Material.Metal, dark, CFrame.new(-1.86 * sc, 1.38 * sc, 0.08 * sc) * CFrame.Angles(0, 0, 0.46))
		add("PauldronSpikeR", Vector3.new(0.32, 1.18, 0.32), Enum.Material.Metal, dark, CFrame.new(1.86 * sc, 1.38 * sc, 0.08 * sc) * CFrame.Angles(0, 0, -0.46))
		add("PauldronSeamL", Vector3.new(0.10, 0.88, 0.10), Enum.Material.Neon, rim, CFrame.new(-1.90 * sc, 1.42 * sc, -0.06 * sc) * CFrame.Angles(0, 0, 0.46), nil, nil, 0.22)
		add("PauldronSeamR", Vector3.new(0.10, 0.88, 0.10), Enum.Material.Neon, rim, CFrame.new(1.90 * sc, 1.42 * sc, -0.06 * sc) * CFrame.Angles(0, 0, -0.46), nil, nil, 0.22)
		add("AshMantle", Vector3.new(1.92, 3.25, 0.12), Enum.Material.Fabric, dark, CFrame.new(0, -0.94 * sc, 1.06 * sc) * CFrame.Angles(0.28, 0, 0), "Scarf", 1)
		add("AshHemGlow", Vector3.new(1.96, 0.18, 0.14), Enum.Material.Neon, core, CFrame.new(0, -2.46 * sc, 1.50 * sc) * CFrame.Angles(0.28, 0, 0), "Scarf", 1, 0.24)
	elseif style == "LayeredRobe" then
		-- Ceremonial cathedral shoulder filigree + rear draped alabaster/colored mantle (NO giant Neon chest stoles!)
		add("EpauletFiligreeL", Vector3.new(0.46, 0.12, 0.72), Enum.Material.Neon, rim, CFrame.new(-1.72 * sc, 1.14 * sc, 0.04 * sc) * CFrame.Angles(0, 0, 0.18), nil, nil, 0.28)
		add("EpauletFiligreeR", Vector3.new(0.46, 0.12, 0.72), Enum.Material.Neon, rim, CFrame.new(1.72 * sc, 1.14 * sc, 0.04 * sc) * CFrame.Angles(0, 0, -0.18), nil, nil, 0.28)
		add("RobeBack", Vector3.new(1.95, 3.45, 0.12), Enum.Material.Fabric, light, CFrame.new(0, -0.96 * sc, 1.06 * sc) * CFrame.Angles(0.24, 0, 0), "Scarf", 1)
		add("RobeTrimBand", Vector3.new(2.00, 0.22, 0.14), Enum.Material.Metal, acc, CFrame.new(0, -2.52 * sc, 1.46 * sc) * CFrame.Angles(0.24, 0, 0), "Scarf", 1)
		add("RobeFlameHem", Vector3.new(1.96, 0.12, 0.15), Enum.Material.Neon, rim, CFrame.new(0, -2.68 * sc, 1.50 * sc) * CFrame.Angles(0.24, 0, 0), "Scarf", 1, 0.26)
	end

	-- Crisp tiny collar gem for Mythic/Ascended (replaces huge white chest plate!)
	if rarity == "Mythic" or rarity == "Ascended" then
		add("CollarGem", Vector3.new(0.18, 0.22, 0.10), Enum.Material.Neon, rim, CFrame.new(0, 0.86 * sc, -0.95 * sc), nil, nil, 0.16)
	end
end

-- ============================================================================
-- 3. ANIMATED 3D BACK ACCESSORIES (Sleek Gothic Filigree behind back Z >= +1.30, ZERO whiteout blobs!)
-- ============================================================================
local function buildBackAccessory(folder: Folder, binds: { SkinPartBind }, backType: string, pal: any, sc: number)
	if backType == "None" then return end
	local dark = safeFabricColor(pal.CloakShadow)
	local acc = safeMetalColor(pal.ArmorAccent)
	local core = safeNeonColor(pal.EmissiveCore)
	local rim = safeNeonColor(pal.EmissiveRim)

	local function add(name: string, sz: Vector3, mat: Enum.Material, col: Color3, cf: CFrame, animKind: string?, animIdx: number?, anchor: ("Head" | "Chest")?, tr: number?)
		local p = makeSkinPart(folder, name, sz * sc, mat, col, nil, tr)
		table.insert(binds, { part = p, anchor = anchor or "Chest", localCF = cf, animKind = animKind, animIdx = animIdx })
	end

	if backType == "IronHalo" or backType == "SunHalo" then
		local isSun = (backType == "SunHalo")
		local spokes = if isSun then 10 else 8
		local ringR = if isSun then 2.30 else 2.02
		for k = 1, spokes do
			local a = (k / spokes) * math.pi * 2
			local rayLen = if isSun and (k % 2 == 0) then 1.15 else 0.78
			local cf = CFrame.new(math.cos(a) * ringR * sc, (1.62 + math.sin(a) * ringR) * sc, 1.38 * sc) * CFrame.Angles(0, 0, a - math.pi * 0.5)
			add("HaloRay_" .. k, Vector3.new(0.14, rayLen, 0.12), Enum.Material.Metal, acc, cf, "SpinZ", k)
		end
		for k = 1, 8 do
			local a = (k / 8) * math.pi * 2
			local cf = CFrame.new(math.cos(a) * (ringR * 0.78) * sc, (1.62 + math.sin(a) * (ringR * 0.78)) * sc, 1.36 * sc) * CFrame.Angles(0, 0, a)
			add("HaloRim_" .. k, Vector3.new(0.12, 1.24, 0.12), Enum.Material.Neon, if isSun then rim else core, cf, "SpinZ", k, nil, 0.24)
		end
	elseif backType == "FloatingTome" then
		-- 3 dark-iron/leather bound grimoires with subtle azure-silver glowing page spines orbiting cleanly behind shoulders!
		for k = 1, 3 do
			add("FloatTomeCover_" .. k, Vector3.new(0.62, 0.84, 0.18), Enum.Material.Metal, dark, CFrame.identity, "OrbitTome", k)
			add("FloatTomeClasp_" .. k, Vector3.new(0.66, 0.14, 0.20), Enum.Material.Metal, acc, CFrame.identity, "OrbitTome", k)
			add("FloatTomeGlow_" .. k, Vector3.new(0.16, 0.72, 0.22), Enum.Material.Neon, rim, CFrame.identity, "OrbitTome", k, nil, 0.24)
		end
	elseif backType == "ShadowWings" then
		-- Sculpted obsidian-iron wing frames with slender luminous inner feather edges!
		for tier = 1, 4 do
			local wLen = 3.35 - tier * 0.40
			local yOff = 1.48 - tier * 0.58
			add("ShadowWingL_" .. tier, Vector3.new(wLen, 0.34 - tier * 0.03, 0.12), Enum.Material.SmoothPlastic, dark, CFrame.new(-2.22 * sc, yOff * sc, 1.28 * sc), "WingL", tier, nil, 0.16)
			add("ShadowWingR_" .. tier, Vector3.new(wLen, 0.34 - tier * 0.03, 0.12), Enum.Material.SmoothPlastic, dark, CFrame.new(2.22 * sc, yOff * sc, 1.28 * sc), "WingR", tier, nil, 0.16)
			if tier <= 2 then
				add("ShadowEdgeL_" .. tier, Vector3.new(wLen * 0.92, 0.10, 0.14), Enum.Material.Neon, rim, CFrame.new(-2.22 * sc, (yOff + 0.12) * sc, 1.28 * sc), "WingL", tier, nil, 0.26)
				add("ShadowEdgeR_" .. tier, Vector3.new(wLen * 0.92, 0.10, 0.14), Enum.Material.Neon, rim, CFrame.new(2.22 * sc, (yOff + 0.12) * sc, 1.28 * sc), "WingR", tier, nil, 0.26)
			end
		end
	elseif backType == "CinderSpikes" then
		-- Forged obsidian-and-ember ash wing plumes (crisp metallic spine + glowing ember edge!)
		for tier = 1, 4 do
			local wLen = 3.45 - tier * 0.38
			local yOff = 1.62 - tier * 0.56
			add("AshSpineL_" .. tier, Vector3.new(wLen, 0.28, 0.14), Enum.Material.Metal, dark, CFrame.new(-2.26 * sc, yOff * sc, 1.28 * sc), "WingL", tier)
			add("AshSpineR_" .. tier, Vector3.new(wLen, 0.28, 0.14), Enum.Material.Metal, dark, CFrame.new(2.26 * sc, yOff * sc, 1.28 * sc), "WingR", tier)
			add("AshPlumeL_" .. tier, Vector3.new(wLen * 0.94, 0.12, 0.16), Enum.Material.Neon, rim, CFrame.new(-2.26 * sc, (yOff + 0.12) * sc, 1.28 * sc), "WingL", tier, nil, 0.20)
			add("AshPlumeR_" .. tier, Vector3.new(wLen * 0.94, 0.12, 0.16), Enum.Material.Neon, rim, CFrame.new(2.26 * sc, (yOff + 0.12) * sc, 1.28 * sc), "WingR", tier, nil, 0.20)
		end
	elseif backType == "EclipseRing" then
		-- Rotating Black-and-Gold Eclipse Ring + Dark Glyph Wings
		local ringR = 2.60
		for k = 1, 10 do
			local a = (k / 10) * math.pi * 2
			local cf = CFrame.new(math.cos(a) * ringR * sc, (1.52 + math.sin(a) * ringR) * sc, 1.44 * sc) * CFrame.Angles(0, 0, a)
			add("EclipseRingSeg_" .. k, Vector3.new(0.24, 1.48, 0.18), Enum.Material.SmoothPlastic, dark, cf, "SpinZ", k)
			local rimCf = CFrame.new(math.cos(a) * (ringR + 0.20) * sc, (1.52 + math.sin(a) * (ringR + 0.20)) * sc, 1.44 * sc) * CFrame.Angles(0, 0, a)
			add("EclipseGoldRim_" .. k, Vector3.new(0.10, 1.52, 0.10), Enum.Material.Neon, core, rimCf, "SpinZ", k, nil, 0.24)
		end
		for tier = 1, 3 do
			local wLen = 3.25 - tier * 0.42
			local yOff = 1.52 - tier * 0.68
			add("GlyphWingBaseL_" .. tier, Vector3.new(wLen, 0.30, 0.12), Enum.Material.Metal, dark, CFrame.new(-2.42 * sc, yOff * sc, 1.32 * sc), "WingL", tier)
			add("GlyphWingBaseR_" .. tier, Vector3.new(wLen, 0.30, 0.12), Enum.Material.Metal, dark, CFrame.new(2.42 * sc, yOff * sc, 1.32 * sc), "WingR", tier)
			add("GlyphWingL_" .. tier, Vector3.new(wLen * 0.90, 0.10, 0.14), Enum.Material.Neon, rim, CFrame.new(-2.42 * sc, (yOff + 0.12) * sc, 1.32 * sc), "WingL", tier, nil, 0.24)
			add("GlyphWingR_" .. tier, Vector3.new(wLen * 0.90, 0.10, 0.14), Enum.Material.Neon, rim, CFrame.new(2.42 * sc, (yOff + 0.12) * sc, 1.32 * sc), "WingR", tier, nil, 0.24)
		end
	elseif backType == "BloodCrown" then
		-- Levitating Crimson-Gold Vampire Crown floating cleanly above Head + dark soaring shadow ribs!
		for k = 1, 6 do
			add("LevCrownSpire_" .. k, Vector3.new(0.16, if k % 2 == 0 then 0.88 else 0.60, 0.16), if k % 2 == 0 then Enum.Material.Neon else Enum.Material.Metal, if k % 2 == 0 then rim else acc, CFrame.identity, "CrownBob", k, "Head", if k % 2 == 0 then 0.20 else 0)
		end
		for tier = 1, 3 do
			local wLen = 3.15 - tier * 0.35
			local yOff = 1.25 - tier * 0.62
			add("BloodWingL_" .. tier, Vector3.new(wLen, 0.38, 0.14), Enum.Material.Fabric, dark, CFrame.new(-2.15 * sc, yOff * sc, 1.26 * sc), "WingL", tier)
			add("BloodWingR_" .. tier, Vector3.new(wLen, 0.38, 0.14), Enum.Material.Fabric, dark, CFrame.new(2.15 * sc, yOff * sc, 1.26 * sc), "WingR", tier)
		end
	elseif backType == "FrostCrystals" then
		for k = 1, 5 do
			add("FrostShardFrame_" .. k, Vector3.new(0.28, 1.18, 0.28), Enum.Material.Glass, acc, CFrame.identity, "CrystalOrbit", k, nil, 0.25)
			add("FrostShard_" .. k, Vector3.new(0.14, 0.96, 0.14), Enum.Material.Neon, rim, CFrame.identity, "CrystalOrbit", k, nil, 0.24)
		end
	elseif backType == "GlacialAegis" then
		-- Veyla Ascended: 6-pointed translucent crystal snowflake-aegis rotating behind back!
		local ringR = 2.45
		for k = 1, 6 do
			local a = (k / 6) * math.pi * 2
			local cf = CFrame.new(math.cos(a) * (ringR * 0.52) * sc, (1.58 + math.sin(a) * (ringR * 0.52)) * sc, 1.40 * sc) * CFrame.Angles(0, 0, a - math.pi * 0.5)
			add("GlacialSpoke_" .. k, Vector3.new(0.22, ringR * 0.96, 0.12), Enum.Material.Glass, acc, cf, "SpinZ", k, nil, 0.22)
			local tipCf = CFrame.new(math.cos(a) * ringR * sc, (1.58 + math.sin(a) * ringR) * sc, 1.42 * sc) * CFrame.Angles(0, 0, a - math.pi * 0.5)
			add("GlacialTip_" .. k, Vector3.new(0.32, 0.58, 0.14), Enum.Material.Neon, rim, tipCf, "SpinZ", k, nil, 0.26)
		end
		add("GlacialCoreRing", Vector3.new(0.16, 1.45, 1.45), Enum.Material.Metal, acc, CFrame.new(0, 1.58 * sc, 1.38 * sc) * CFrame.Angles(0, math.pi * 0.5, 0), nil, nil, nil, 0)
	elseif backType == "PlagueCenserRings" then
		-- Mordecai Ascended: Twin bronze alchemical plague thuribles on chains flanking his back + floating emerald spore halo!
		for _, side in ipairs({ -1, 1 }) do
			local bx = side * 2.18 * sc
			add("CenserArm_" .. side, Vector3.new(1.55, 0.14, 0.14), Enum.Material.Metal, dark, CFrame.new(side * 1.38 * sc, 1.52 * sc, 1.34 * sc) * CFrame.Angles(0, 0, side * 0.22))
			add("CenserChain_" .. side, Vector3.new(0.10, 1.25, 0.10), Enum.Material.Metal, acc, CFrame.new(bx, 1.02 * sc, 1.36 * sc))
			add("CenserCage_" .. side, Vector3.new(0.76, 0.88, 0.76), Enum.Material.Metal, dark, CFrame.new(bx, 0.24 * sc, 1.36 * sc))
			add("CenserGlow_" .. side, Vector3.new(0.46, 0.54, 0.46), Enum.Material.Neon, rim, CFrame.new(bx, 0.24 * sc, 1.36 * sc), nil, nil, nil, 0.22)
		end
		for k = 1, 5 do
			add("PlagueOrb_" .. k, Vector3.new(0.24, 0.24, 0.24), Enum.Material.Neon, core, CFrame.identity, "CrystalOrbit", k, nil, 0.26)
		end
	elseif backType == "BriarFortressHalo" then
		-- Brand Ascended: Monumental cathedral iron-and-ivory gothic arch-bastion with 5 vertical spear-spires!
		local spireX = { -2.2, -1.15, 0, 1.15, 2.2 }
		local spireH = { 1.65, 2.35, 3.05, 2.35, 1.65 }
		add("BastionCrossbar", Vector3.new(4.95, 0.28, 0.18), Enum.Material.Metal, dark, CFrame.new(0, 0.92 * sc, 1.36 * sc))
		add("BastionTrim", Vector3.new(4.65, 0.12, 0.22), Enum.Material.Metal, acc, CFrame.new(0, 0.92 * sc, 1.38 * sc))
		for k = 1, 5 do
			local sx = spireX[k] * sc
			local sh = spireH[k]
			add("BastionSpire_" .. k, Vector3.new(0.24, sh, 0.16), Enum.Material.Metal, if k == 3 then acc else dark, CFrame.new(sx, (0.95 + sh * 0.46) * sc, 1.36 * sc))
			add("BastionEdge_" .. k, Vector3.new(0.10, sh * 0.78, 0.18), Enum.Material.Neon, rim, CFrame.new(sx, (1.02 + sh * 0.48) * sc, 1.38 * sc), nil, nil, nil, 0.24)
		end
	elseif backType == "ThroneFlames" then
		-- Soren Ascended: Semicircular iron cathedral brazier rack with 5 blazing ember chalices behind shoulders!
		for k = 1, 5 do
			local ang = math.rad(-68 + (k - 1) * 34)
			local rx = math.sin(ang) * 2.55 * sc
			local ry = (0.72 + math.cos(ang) * 2.15) * sc
			add("BrazierArm_" .. k, Vector3.new(0.16, 1.45, 0.14), Enum.Material.Metal, dark, CFrame.new(rx * 0.56, (0.55 + (ry - 0.55) * 0.55), 1.34 * sc) * CFrame.Angles(0, 0, -ang))
			add("BrazierCup_" .. k, Vector3.new(0.56, 0.34, 0.56), Enum.Material.Metal, acc, CFrame.new(rx, ry, 1.38 * sc))
			add("BrazierFire_" .. k, Vector3.new(0.32, 0.78, 0.32), Enum.Material.Neon, if k == 3 then core else rim, CFrame.new(rx, ry + 0.52 * sc, 1.38 * sc), "WeaponOrbit", k, nil, 0.22)
		end
	end
end

-- ============================================================================
-- 4. 3D WEAPON SHAPE ORNAMENTS (Anchored to Right Hand — crisp jewel finials, ZERO marshmallow glow!)
-- ============================================================================
local function buildWeaponOrnament(folder: Folder, binds: { SkinPartBind }, shape: string, pal: any, wpnTint: any, sc: number)
	if shape == "Standard" then return end
	local core = safeNeonColor(if wpnTint and wpnTint.Enabled then wpnTint.CoreColor else pal.EmissiveCore)
	local bloom = safeNeonColor(if wpnTint and wpnTint.Enabled then wpnTint.BloomColor else pal.EmissiveRim)
	local acc = safeMetalColor(pal.ArmorAccent)

	local function add(name: string, sz: Vector3, mat: Enum.Material, col: Color3, cf: CFrame, animKind: string?, animIdx: number?, tr: number?)
		local p = makeSkinPart(folder, name, sz * sc, mat, col, nil, tr)
		table.insert(binds, { part = p, anchor = "HandR", localCF = cf, animKind = animKind, animIdx = animIdx })
	end

	if shape == "Runed" or shape == "Crystalline" then
		add("WpnCrystal", Vector3.new(0.26, 0.56, 0.26), Enum.Material.Neon, bloom, CFrame.new(0, 1.55 * sc, -0.30 * sc) * CFrame.Angles(0.45, 0.78, 0.45), "WeaponOrbit", 1, 0.22)
	elseif shape == "Spiked" then
		add("WpnSpikeL", Vector3.new(0.14, 0.76, 0.14), Enum.Material.Metal, acc, CFrame.new(-0.48 * sc, 1.02 * sc, -0.10 * sc) * CFrame.Angles(0, 0, 0.65))
		add("WpnSpikeR", Vector3.new(0.14, 0.76, 0.14), Enum.Material.Metal, acc, CFrame.new(0.48 * sc, 1.02 * sc, -0.10 * sc) * CFrame.Angles(0, 0, -0.65))
		add("WpnSpikeGlow", Vector3.new(0.20, 0.20, 0.20), Enum.Material.Neon, bloom, CFrame.new(0, 1.04 * sc, -0.16 * sc), nil, nil, 0.20)
	elseif shape == "Blazing" then
		add("WpnFlameCore", Vector3.new(0.22, 1.20, 0.22), Enum.Material.Neon, bloom, CFrame.new(0, 2.05 * sc, -0.30 * sc), "WeaponOrbit", 1, 0.22)
		add("WpnFlameHalo", Vector3.new(0.32, 0.72, 0.32), Enum.Material.Neon, core, CFrame.new(0, 1.45 * sc, -0.22 * sc), "WeaponOrbit", 2, 0.32)
	elseif shape == "Eclipse" then
		add("WpnEclipseA", Vector3.new(0.12, 0.96, 0.12), Enum.Material.Neon, bloom, CFrame.new(0, 1.65 * sc, -0.26 * sc), "WeaponOrbit", 1, 0.22)
		add("WpnEclipseB", Vector3.new(0.12, 0.96, 0.12), Enum.Material.Neon, core, CFrame.new(0, 1.65 * sc, -0.26 * sc), "WeaponOrbit", 2, 0.26)
	end
end

-- ============================================================================
-- 5. SKIN AURA CONTROLLER (Underfoot Aura Ring + Idle Floating ParticleEmitters)
-- ============================================================================
local function buildSkinAura(actor: any, folder: Folder, spec: SkinRegistry.SkinVisualSpec, binds: { SkinPartBind }): (Part?, SurfaceGui?, { ParticleEmitter })
	local aura = spec.AuraVFX
	local emitters: { ParticleEmitter } = {}
	if aura.Type == "None" and not aura.IdleFloatingParticles then
		return nil, nil, emitters
	end

	local auraRingPart: Part? = nil
	local auraRingGui: SurfaceGui? = nil
	local glyphArt = AURA_RING_GLYPHS[aura.Type]
	if actor.inViewport and aura.Type ~= "None" then
		-- ViewportFrame cannot display SurfaceGui/ParticleEmitter: build real 3D rotating Neon rune ring!
		local sc = actor.scaleMult or 1.0
		local segs = 8
		for i = 1, segs do
			local p = makeSkinPart(folder, "VpAuraSeg" .. tostring(i), Vector3.new(0.18 * sc, 0.08 * sc, 1.48 * sc), Enum.Material.Neon, if i % 2 == 0 then spec.Palette.EmissiveCore else aura.Color, nil, 0.14)
			table.insert(binds, { part = p, anchor = "Chest", localCF = CFrame.identity, animKind = "GroundSpin", animIdx = i })
		end
		if spec.Rarity == "Ascended" or spec.Rarity == "Mythic" then
			for i = 1, 4 do
				local p = makeSkinPart(folder, "VpAuraNode" .. tostring(i), Vector3.new(0.28 * sc, 0.28 * sc, 0.28 * sc), Enum.Material.Neon, spec.Palette.EmissiveCore, nil, 0.06)
				table.insert(binds, { part = p, anchor = "Chest", localCF = CFrame.identity, animKind = "GroundNode", animIdx = i })
			end
		end
	elseif glyphArt and actor.shadowsFolder then
		local p = makeSkinPart(actor.shadowsFolder, "AuraRing", Vector3.new(9.2 * actor.scaleMult, 0.04, 9.2 * actor.scaleMult), Enum.Material.SmoothPlastic, aura.Color, nil, 1)
		local sg = Instance.new("SurfaceGui")
		sg.Name = "SkinAuraSurface"
		sg.Adornee = p
		sg.Face = Enum.NormalId.Top
		sg.LightInfluence = 0
		sg.Brightness = 3.2
		-- Calibrated Stage 3/5 depth stack: Y=0.258, ZOffset=0.056 (y_eff = 0.298) -> above BridgeDeck (0.250) & shadow (0.290), below Hero legs!
		sg.ZOffset = 0.056
		sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		sg.CanvasSize = Vector2.new(220, 220)
		sg.Enabled = (actor.visible == true)
		sg.Parent = p

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.BorderSizePixel = 0
		lbl.Font = Enum.Font.Code
		lbl.TextScaled = false
		lbl.TextWrapped = false
		lbl.TextSize = 16
		lbl.LineHeight = 0.88
		lbl.TextColor3 = aura.Color
		lbl.TextTransparency = 0.16
		lbl.TextStrokeTransparency = 0.45
		lbl.TextStrokeColor3 = Color3.fromRGB(6, 8, 14)
		lbl.Text = glyphArt
		lbl.Parent = sg

		auraRingPart = p
		auraRingGui = sg
	end

	-- Idle floating ParticleEmitter anchored on hero anchorPart (disabled automatically when invisible or in ViewportFrame!)
	if aura.IdleFloatingParticles and actor.anchorPart then
		local em = Instance.new("ParticleEmitter")
		em.Name = "SkinAuraEmitter"
		em.Color = ColorSequence.new(spec.Palette.EmissiveCore, aura.Color)
		em.LightEmission = 0.9
		em.LightInfluence = 0
		em.Brightness = 3.4
		if aura.Type == "BloodMist" then
			em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.65), NumberSequenceKeypoint.new(0.6, 1.35), NumberSequenceKeypoint.new(1, 0.2) })
			em.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.78), NumberSequenceKeypoint.new(0.4, 0.56), NumberSequenceKeypoint.new(1, 1) })
			em.Speed = NumberRange.new(0.8, 1.9)
			em.Lifetime = NumberRange.new(1.1, 1.9)
			em.Rate = 8
		elseif aura.Type == "StormArcs" then
			em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.34), NumberSequenceKeypoint.new(0.5, 0.18), NumberSequenceKeypoint.new(1, 0) })
			em.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.0), NumberSequenceKeypoint.new(0.7, 0.25), NumberSequenceKeypoint.new(1, 1) })
			em.Speed = NumberRange.new(3.5, 6.8)
			em.Lifetime = NumberRange.new(0.32, 0.65)
			em.Rate = 12
		else
			em.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.26), NumberSequenceKeypoint.new(0.65, 0.16), NumberSequenceKeypoint.new(1, 0) })
			em.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(0.75, 0.42), NumberSequenceKeypoint.new(1, 1) })
			em.Speed = NumberRange.new(1.4, 3.2)
			em.Lifetime = NumberRange.new(0.9, 1.6)
			em.Rate = if spec.Rarity == "Ascended" then 11 elseif spec.Rarity == "Mythic" then 8 else 5
		end
		em.SpreadAngle = Vector2.new(60, 60)
		em.Acceleration = Vector3.new(0, 1.6, 0)
		em.EmissionDirection = Enum.NormalId.Top
		em.Enabled = (actor.visible == true) and (not actor.inViewport)
		em.Parent = actor.anchorPart
		table.insert(emitters, em)
	end

	return auraRingPart, auraRingGui, emitters
end

-- ============================================================================
-- PUBLIC API
-- ============================================================================
function HeroVisualController.ApplySkin(actor: any, skinVisual: SkinRegistry.SkinVisualSpec?)
	if not actor or not actor.skinFolder then
		return
	end
	local targetSkinId = if skinVisual then skinVisual.SkinId else "default"
	if actor.skinState and actor.skinState.skinId == targetSkinId then
		return
	end

	-- Clean previous skin parts, ring & emitters with zero leaks!
	if actor.anchorPart then
		for _, ch in ipairs(actor.anchorPart:GetChildren()) do
			if ch.Name == "SkinAuraEmitter" then
				ch:Destroy()
			end
		end
	end
	clearState(actor)

	local binds: { SkinPartBind } = {}
	local auraRingPart: Part? = nil
	local auraRingGui: SurfaceGui? = nil
	local emitters: { ParticleEmitter } = {}

	if skinVisual then
		local folder = actor.skinFolder :: Folder
		local sc = actor.scaleMult or 1.0
		local sil = skinVisual.SilhouettePreset
		buildHeadgear(folder, binds, sil.Headgear, skinVisual.Palette, sc)
		buildCloakStyle(folder, binds, sil.CloakStyle, skinVisual.Rarity, skinVisual.Palette, sc)
		buildBackAccessory(folder, binds, sil.BackAccessory, skinVisual.Palette, sc)
		buildWeaponOrnament(folder, binds, sil.WeaponShape, skinVisual.Palette, skinVisual.WeaponVFXTint, sc)
		auraRingPart, auraRingGui, emitters = buildSkinAura(actor, folder, skinVisual, binds)
	end

	actor.skinState = {
		skinId = targetSkinId,
		spec = skinVisual,
		parts = binds,
		auraRingPart = auraRingPart,
		auraRingGui = auraRingGui,
		emitters = emitters,
	}
end

function HeroVisualController.SetVisible(actor: any, vis: boolean, pushHide: ((BasePart, CFrame) -> ())?)
	local st: SkinVisualState? = actor and actor.skinState
	if not st then return end
	if st.auraRingGui then
		st.auraRingGui.Enabled = vis
	end
	for i = 1, #st.emitters do
		st.emitters[i].Enabled = vis and (not actor.inViewport)
	end
	if not vis and pushHide then
		for i = 1, #st.parts do
			pushHide(st.parts[i].part, HIDE_CF)
		end
		if st.auraRingPart then
			pushHide(st.auraRingPart, HIDE_CF)
		end
	end
end

function HeroVisualController.StepAttachments(
	actor: any,
	push: (BasePart, CFrame) -> (),
	headCF: CFrame,
	chestCF: CFrame,
	handCF_R: CFrame,
	wx: number,
	wz: number,
	clock: number,
	isMoving: boolean,
	isDashing: boolean,
	groundLiftY: number?
)
	local st: SkinVisualState? = actor and actor.skinState
	if not st then return end

	local sc = actor.scaleMult or 1.0
	local binds = st.parts
	local spinAngle = clock * 1.15
	local wingBeat = math.sin(clock * (if isDashing then 12.0 elseif isMoving then 6.5 else 3.2)) * (if isDashing then 0.28 else 0.16)
	local scarfWave = math.sin(clock * (if isDashing then 14.0 elseif isMoving then 8.5 else 2.6)) * (if isDashing then 0.35 elseif isMoving then 0.22 else 0.08)

	for i = 1, #binds do
		local b = binds[i]
		local baseCF = if b.anchor == "Head" then headCF
			elseif b.anchor == "HandR" then handCF_R
			else chestCF

		local ak = b.animKind
		if not ak then
			push(b.part, baseCF * b.localCF)
		elseif ak == "SpinZ" then
			-- Rotate halo / eclipse ring smoothly behind shoulders (0, 1.56*sc, 1.40*sc)
			local centerCF = chestCF * CFrame.new(0, 1.56 * sc, 1.40 * sc) * CFrame.Angles(0, 0, spinAngle)
			local rel = CFrame.new(0, -1.56 * sc, -1.40 * sc) * b.localCF
			push(b.part, centerCF * rel)
		elseif ak == "OrbitTome" then
			local idx = b.animIdx or 1
			local a = clock * 1.25 + (idx - 1) * (math.pi * 2 / 3)
			local ox = math.cos(a) * 2.55 * sc
			local oy = (1.18 + math.sin(clock * 2.2 + idx) * 0.30) * sc
			local oz = (1.52 + math.sin(a) * 0.45) * sc
			push(b.part, chestCF * CFrame.new(ox, oy, oz) * CFrame.Angles(0.16, a, 0.10))
		elseif ak == "WingL" then
			local tier = b.animIdx or 1
			local spread = 0.26 + (tier - 1) * 0.12
			push(b.part, chestCF * b.localCF * CFrame.Angles(0.06, 0.22 + wingBeat, -spread - wingBeat * 0.45))
		elseif ak == "WingR" then
			local tier = b.animIdx or 1
			local spread = 0.26 + (tier - 1) * 0.12
			push(b.part, chestCF * b.localCF * CFrame.Angles(0.06, -0.22 - wingBeat, spread + wingBeat * 0.45))
		elseif ak == "Scarf" then
			local idx = b.animIdx or 1
			local phaseOff = math.sin(clock * (if isMoving then 9.0 else 2.8) + idx * 1.2) * (if isDashing then 0.34 elseif isMoving then 0.20 else 0.06)
			local extraBack = if isDashing then 0.42 elseif isMoving then 0.22 else 0.0
			push(b.part, chestCF * b.localCF * CFrame.Angles(extraBack + phaseOff, 0, scarfWave * 0.4))
		elseif ak == "CrownBob" then
			local idx = b.animIdx or 1
			local a = clock * 1.65 + (idx - 1) * (math.pi * 2 / 6)
			local bob = math.sin(clock * 3.2) * 0.18 * sc
			local ox = math.cos(a) * 0.92 * sc
			local oz = math.sin(a) * 0.92 * sc
			push(b.part, headCF * CFrame.new(ox, (1.58 * sc) + bob, oz) * CFrame.Angles(0, -a, 0))
		elseif ak == "CrystalOrbit" then
			local idx = b.animIdx or 1
			local ang = -0.95 + (idx - 1) * 0.475
			local bob = math.sin(clock * 2.8 + idx * 1.1) * 0.28 * sc
			local ox = math.sin(ang) * 2.35 * sc
			local oy = (1.35 + math.cos(ang) * 0.85) * sc + bob
			local oz = (1.18 + math.abs(ang) * 0.25) * sc
			push(b.part, chestCF * CFrame.new(ox, oy, oz) * CFrame.Angles(0.2, clock * 1.4 + idx, ang * 0.5))
		elseif ak == "WeaponOrbit" then
			local idx = b.animIdx or 1
			local a = clock * 4.2 + idx * math.pi
			push(b.part, handCF_R * b.localCF * CFrame.Angles(a * 0.4, a, 0.35))
		elseif ak == "GroundSpin" then
			local idx = b.animIdx or 1
			local a = clock * 0.92 + (idx - 1) * (math.pi * 2 / 8)
			local rad = 3.25 * sc
			push(b.part, CFrame.new(wx + math.cos(a) * rad, 0.24, wz + math.sin(a) * rad) * CFrame.Angles(0, -a, 0))
		elseif ak == "GroundNode" then
			local idx = b.animIdx or 1
			local a = -clock * 1.35 + (idx - 1) * (math.pi * 0.5)
			local rad = 3.75 * sc
			local bobY = 0.52 + math.sin(clock * 3.4 + idx) * 0.22
			push(b.part, CFrame.new(wx + math.cos(a) * rad, bobY, wz + math.sin(a) * rad) * CFrame.Angles(clock * 1.8, a, 0.6))
		else
			push(b.part, baseCF * b.localCF)
		end
	end

	-- Position rotating underfoot Skin Aura Ring at calibrated Layer 1.3 (Y=0.258 + bridgeLift!)
	if st.auraRingPart then
		local gLift = groundLiftY or 0
		local auraSpin = if st.spec and st.spec.AuraVFX.Type == "EclipseCorona" then -clock * 0.95 else clock * 0.72
		push(st.auraRingPart, CFrame.new(wx, 0.258 + gLift, wz) * CFrame.Angles(0, auraSpin, 0))
	end
end

function HeroVisualController.Destroy(actor: any)
	if actor and actor.anchorPart then
		for _, ch in ipairs(actor.anchorPart:GetChildren()) do
			if ch.Name == "SkinAuraEmitter" then ch:Destroy() end
		end
	end
	clearState(actor)
end

return HeroVisualController
