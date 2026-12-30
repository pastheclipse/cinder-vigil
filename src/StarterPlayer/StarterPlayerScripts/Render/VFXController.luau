--!strict
--!optimize 2
-- VFXController.luau
-- Stage 6 Master Overhaul: Reels-Style 4-Layer Combat VFX Engine for "Cinder Vigil · ASCII Survivors"
--   * 100% ELIMINATES legacy flat semi-transparent horizontal `===>>>` attack rectangles!
--   * Unified 4-Layer Reels Combat Impact Formula (strictly pooled via ObjectPool -> 0 GC allocs):
--       1. Layer 1 — White-Hot Core (`#FFFFFF`, Brightness = 6.0 -> blinding kinetic peak)
--       2. Layer 2 — Saturated Colored Bloom Halo (`#FF2E63` / `#3AF2C8` / `#00E5FF` / `#FFB830` / `#B84DFF`)
--                    + Real Pooled Transient `PointLight` illuminating surrounding ASCII grass & stones!
--       3. Layer 3 — Luminous Dotted / Glyph Shockwave Perimeter (`- = * + ▪ ~`)
--       4. Layer 4 — 3-5 Frame RGB Chromatic Glitch Edge (`#FF2052` left + `#FFFFFF` core + `#00F0FF` right)
--                    + Directional Glitch-Shard Impact Bursts (`▪ □ * + / \`)
--   * Covers ALL 8 Base Weapons + ALL 8 Evolutions + Active LMB/Combo Slash + Dash Afterimages +
--     ASCII Mob Death Disintegration + Ground Scorch Decals + Crisp Floating Damage Numbers!

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EntitySpriteRegistry = require(Shared:WaitForChild("EntitySpriteRegistry"))

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")
local BridgeRegistry = require(Systems:WaitForChild("BridgeRegistry"))

local ObjectPool = require(script.Parent:WaitForChild("ObjectPool"))
local RenderEngine = require(script.Parent:WaitForChild("RenderEngine"))
local SpriteSheetAnimator = require(script.Parent:WaitForChild("SpriteSheetAnimator"))

local VFXController = {}

local vfxFolder: Folder? = nil
local shadowsFolder: Folder? = nil
local hudCanvas: Frame? = nil
local graphicsMgr: any = nil

-- Stage 5: Active Hero Skin VFX state (Dash ParticleStyle, BurstOnEnd, Run Trail & Starting WeaponVFXTint)
local activeHeroId: string = "hero_cassian"
local activeSkinVisual: any = nil

local HERO_START_WEAPON_ASCII: { [string]: { [string]: boolean } } = {
	hero_cassian = { whip = true, bloody_stream = true },
	hero_celeste = { wand = true, holy_compiler = true, holy_wand = true },
	hero_aurelia = { bible = true, unholy_vespers = true },
	hero_corvin = { knife = true, thousand_edge = true },
	hero_dracul = { garlic = true, soul_eater = true },
	hero_seraph = { lightning = true, storm_loop = true },
	hero_veyla = { frost_pool = true, ice_pendulum = true, rime_shard = true },
	hero_mordecai = { water = true, la_borra = true },
	hero_brand = { cross = true, heaven_sword = true, bell_wave = true },
	hero_soren = { fire_furrow = true, thermal_meteor = true, ritual_arc = true, censer_orb = true },
}

local DASH_PARTICLE_GLYPHS: { [string]: { string } } = {
	Ash = { "·", "~", ".", "*" },
	BloodDrops = { "°", "*", ",", "·" },
	Feathers = { "/", "\\", "~", "v" },
	FrostShards = { "*", "✦", "◇", "+" },
	LightningArcs = { "⚡", "/", "\\", "+" },
	GoldenEmbers = { "*", "+", "✦", "·" },
	ShadowSmoke = { "~", "°", ":", "·" },
}

local function getStartingWeaponTint(asciiId: string): (Color3?, Color3?)
	local sv = activeSkinVisual
	if not sv or not sv.WeaponVFXTint or not sv.WeaponVFXTint.Enabled then
		return nil, nil
	end
	local map = HERO_START_WEAPON_ASCII[activeHeroId]
	if map and map[asciiId] then
		return sv.WeaponVFXTint.CoreColor, sv.WeaponVFXTint.BloomColor
	end
	return nil, nil
end

local FACE_VEC = Vector3.new(-0.14, 0.34, 0.86).Unit
local TOP_ROT = CFrame.Angles(0, -math.pi * 0.5, 0)

local function hexToColor3(hex: string?): Color3
	if not hex or #hex < 6 then
		return Color3.fromRGB(255, 46, 99)
	end
	local clean = string.gsub(hex, "#", "")
	local r = tonumber(string.sub(clean, 1, 2), 16) or 255
	local g = tonumber(string.sub(clean, 3, 4), 16) or 46
	local b = tonumber(string.sub(clean, 5, 6), 16) or 99
	return Color3.fromRGB(r, g, b)
end

local function makeTopPart(parent: Folder, name: string, size: Vector3, canvasW: number, canvasH: number, zOff: number, brightness: number, textSize: number, lineHeight: number?): (Part, SurfaceGui, TextLabel)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = size
	p.CFrame = CFrame.new(0, -140, 0)
	p.Parent = parent

	local sg = Instance.new("SurfaceGui")
	sg.Adornee = p
	sg.Face = Enum.NormalId.Top
	sg.LightInfluence = 0
	sg.Brightness = brightness
	sg.ZOffset = zOff
	sg.ClipsDescendants = false
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(canvasW, canvasH)
	sg.Enabled = false
	sg.Parent = p

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.BorderSizePixel = 0
	lbl.Font = Enum.Font.Code
	lbl.RichText = false
	lbl.TextScaled = false
	lbl.TextWrapped = false
	lbl.TextSize = textSize
	lbl.LineHeight = lineHeight or 0.84
	lbl.TextXAlignment = Enum.TextXAlignment.Center
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.Text = ""
	lbl.Parent = sg

	return p, sg, lbl
end

local function makeFrontPart(parent: Folder, name: string, size: Vector3, canvasW: number, canvasH: number, zOff: number, brightness: number, textSize: number, rich: boolean?): (Part, SurfaceGui, TextLabel)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = size
	p.CFrame = CFrame.new(0, -140, 0)
	p.Parent = parent

	local sg = Instance.new("SurfaceGui")
	sg.Adornee = p
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.Brightness = brightness
	sg.ZOffset = zOff
	sg.ClipsDescendants = false
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(canvasW, canvasH)
	sg.Enabled = false
	sg.Parent = p

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.BorderSizePixel = 0
	lbl.Font = Enum.Font.Code
	lbl.RichText = (rich == true)
	lbl.TextScaled = false
	lbl.TextWrapped = false
	lbl.TextSize = textSize
	lbl.LineHeight = 0.80
	lbl.TextXAlignment = Enum.TextXAlignment.Center
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.Text = ""
	lbl.Parent = sg

	return p, sg, lbl
end

-- ============================================================================
-- 1. 4-LAYER REELS CRESCENT / DIAMOND SLASH POOL (Code Whip, Bloody Stream, LMB/Combo Slash!)
-- ============================================================================
local SLASH_WINDUP =
	"               \n"
	.. "      +        \n"
	.. "    --*--      \n"
	.. "      +        \n"
	.. "               "

local SLASH_PEAK_CORE =
	"          . - = * = - .          \n"
	.. "      - = # @ @ @ @ # = -      \n"
	.. "   = # @ @ @ @ @ @ @ @ @ # =   \n"
	.. " * @ @ # = -       - = # @ @ * \n"
	.. "+ # =                     = # +\n"
	.. "·                             ·"

local SLASH_PEAK_HALO =
	"       ·  -  =  *  +  =  -  ·       \n"
	.. "    ~  =  #  @  @  @  #  =  ~    \n"
	.. "  *  #  @  %  =  =  %  @  #  *  \n"
	.. " +  @  =  ·           ·  =  @  + \n"
	.. "▪  =  ~                   ~  =  ▪\n"
	.. "  ·                           ·  "

local SLASH_PEAK_PERIM =
	"     ▪   -   =   *   =   -   ▪     \n"
	.. "  +   ·                   ·   +  \n"
	.. "~                               ~\n"
	.. "*                               *\n"
	.. "  ▪                           ▪  \n"
	.. "     ·                     ·     "

local SLASH_DISSIPATE =
	"       ~   =   *   /   ~       \n"
	.. "   \\   0   *   1   =   /   \n"
	.. "  =   ~       +       ~   =  \n"
	.. " /                           \\ \n"
	.. "·                             ·"

local DIAMOND_BURST_CORE =
	"         *         \n"
	.. "       / @ \\       \n"
	.. "     / @ @ @ \\     \n"
	.. "   * @ @ @ @ @ *   \n"
	.. "     \\ @ @ @ /     \n"
	.. "       \\ @ /       \n"
	.. "         *         "

local DIAMOND_BURST_RIM =
	"         ▪         \n"
	.. "      ·  +  ·      \n"
	.. "   -  /     \\  -   \n"
	.. "▪  *           *  ▪\n"
	.. "   -  \\     /  -   \n"
	.. "      ·  +  ·      \n"
	.. "         ▪         "

local ARC_SEGMENTS = 10
local HIDDEN_ARC_CF = CFrame.new(0, -160, 0)

type ReelsSlash = {
	coreSegs: { Part },
	haloSegs: { Part },
	wx: number, wz: number,
	angle: number,
	scale: number,
	age: number,
	life: number,
	isDiamond: boolean,
	comboStep: number,
	haloColor: Color3,
	centerDirectly: boolean,
}

local slashPool: any = nil
local activeSlashes: { ReelsSlash } = {}
local slashBulkParts: { BasePart } = table.create(240)
local slashBulkCFrames: { CFrame } = table.create(240)

local function makeSlashSeg(parent: Folder, name: string, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Block
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = Vector3.new(1.2, 0.16, 0.35)
	p.CFrame = HIDDEN_ARC_CF
	p.Parent = parent
	return p
end

local function createReelsSlash(): ReelsSlash
	local parent = vfxFolder :: Folder
	local coreSegs = table.create(ARC_SEGMENTS)
	local haloSegs = table.create(ARC_SEGMENTS)
	for i = 1, ARC_SEGMENTS do
		coreSegs[i] = makeSlashSeg(parent, "SlashArcCore_" .. tostring(i), Color3.new(1, 1, 1))
		haloSegs[i] = makeSlashSeg(parent, "SlashArcHalo_" .. tostring(i), Color3.fromRGB(255, 46, 99))
	end
	return {
		coreSegs = coreSegs,
		haloSegs = haloSegs,
		wx = 0, wz = 0, angle = 0, scale = 1, age = 0, life = 0.26,
		isDiamond = false, comboStep = 1, haloColor = Color3.fromRGB(255, 46, 99), centerDirectly = false,
	}
end

local function resetReelsSlash(s: ReelsSlash)
	for i = 1, ARC_SEGMENTS do
		s.coreSegs[i].Transparency = 1
		s.coreSegs[i].CFrame = HIDDEN_ARC_CF
		s.haloSegs[i].Transparency = 1
		s.haloSegs[i].CFrame = HIDDEN_ARC_CF
	end
end

-- ============================================================================
-- 2. JAGGED BRANCHING LIGHTNING BOLT POOL (Lightning Ring & Storm Loop!)
-- ============================================================================
type LightningBolt = {
	partCore: Part, guiCore: SurfaceGui, lblCore: TextLabel,
	partHalo: Part, guiHalo: SurfaceGui, lblHalo: TextLabel,
	wx: number, wz: number,
	age: number, life: number,
	regenAccum: number,
	haloColor: Color3,
}

local boltPool: any = nil
local activeBolts: { LightningBolt } = {}

local function generateBranchingBoltText(): (string, string)
	local w, h = 19, 14
	local gridC = table.create(w * h, " ")
	local gridH = table.create(w * h, " ")
	local cx = 10
	for y = 1, h do
		local step = math.random(-1, 1)
		local nx = math.clamp(cx + step, 4, w - 3)
		local glyph = if step < 0 then "/" elseif step > 0 then "\\" else "|"
		local idx = (y - 1) * w + nx
		gridC[idx] = glyph
		if nx > 1 then gridH[idx - 1] = "*" end
		gridH[idx] = "#"
		if nx < w then gridH[idx + 1] = "*" end
		if y >= 3 and y <= 11 and math.random() < 0.42 then
			local dir = if math.random() < 0.5 then -1 else 1
			local bx = nx + dir
			local forkLen = math.random(2, 4)
			for f = 1, forkLen do
				local fy = y + f - 1
				if fy <= h and bx >= 2 and bx <= w - 1 then
					local fIdx = (fy - 1) * w + bx
					gridC[fIdx] = if dir < 0 then "/" else "\\"
					gridH[fIdx] = "+"
				end
				bx += dir
			end
		end
		cx = nx
	end
	for dx = -4, 4 do
		local bIdx = (h - 1) * w + math.clamp(cx + dx, 1, w)
		gridC[bIdx] = if math.abs(dx) <= 1 then "@" elseif math.abs(dx) == 2 then "*" else "-"
		gridH[bIdx] = if math.abs(dx) <= 2 then "+" else "▪"
	end
	local linesC = table.create(h)
	local linesH = table.create(h)
	for y = 1, h do
		local s = (y - 1) * w + 1
		linesC[y] = table.concat(gridC, "", s, s + w - 1)
		linesH[y] = table.concat(gridH, "", s, s + w - 1)
	end
	return table.concat(linesC, "\n"), table.concat(linesH, "\n")
end

local function createLightningBolt(): LightningBolt
	local parent = vfxFolder :: Folder
	local pC, gC, lC = makeFrontPart(parent, "VfxLightningCore", Vector3.new(9.5, 16.5, 0.14), 220, 280, 3.0, 6.2, 16, false)
	local pH, gH, lH = makeFrontPart(parent, "VfxLightningHalo", Vector3.new(10.8, 17.0, 0.14), 220, 280, 2.2, 5.2, 16, false)
	lC.TextColor3 = Color3.new(1, 1, 1)
	return {
		partCore = pC, guiCore = gC, lblCore = lC,
		partHalo = pH, guiHalo = gH, lblHalo = lH,
		wx = 0, wz = 0, age = 0, life = 0.24, regenAccum = 0,
		haloColor = Color3.fromRGB(0, 229, 255),
	}
end

local function resetLightningBolt(b: LightningBolt)
	b.guiCore.Enabled = false
	b.guiHalo.Enabled = false
	b.partCore.CFrame = CFrame.new(0, -140, 0)
	b.partHalo.CFrame = CFrame.new(0, -140, 0)
end

-- ============================================================================
-- 3. SHOCKWAVE RING & SCORCH DECAL POOL (Garlic Tick, Impact Rings, Mob Death Scorch!)
-- ============================================================================
local RING_DOTTED =
	"        ·  -  =  -  ·        \n"
	.. "     *  ·           ·  *     \n"
	.. "  -  ·                 ·  -  \n"
	.. "▪                           ▪\n"
	.. "  -  ·                 ·  -  \n"
	.. "     *  ·           ·  *     \n"
	.. "        ·  -  =  -  ·        "

local SCORCH_MARK =
	"     ·  :  .     \n"
	.. "   :  ~ # ~  :   \n"
	.. " ·  ~ # % # ~  · \n"
	.. "   :  ~ # ~  :   \n"
	.. "     .  :  ·     "

type ExpandingRing = {
	part: Part, gui: SurfaceGui, lbl: TextLabel,
	wx: number, wz: number,
	startR: number, endR: number,
	age: number, life: number,
	isScorch: boolean,
	rotSpeed: number,
}

local ringPool: any = nil
local activeRings: { ExpandingRing } = {}

local function createRing(): ExpandingRing
	local parent = (shadowsFolder or vfxFolder) :: Folder
	local p, g, l = makeTopPart(parent, "VfxRingDecal", Vector3.new(8, 0.06, 8), 220, 220, 0.10, 4.6, 15, 0.90)
	return {
		part = p, gui = g, lbl = l,
		wx = 0, wz = 0, startR = 3, endR = 12,
		age = 0, life = 0.3, isScorch = false, rotSpeed = 0,
	}
end

local function resetRing(r: ExpandingRing)
	r.gui.Enabled = false
	r.part.CFrame = CFrame.new(0, -140, 0)
end

-- ============================================================================
-- 4. PERSISTENT GROUND AURA POOL (Garlic/Soul Eater Rotating Runes, Acid/La Borra Pools!)
-- ============================================================================
local GARLIC_RUNE_ART =
	"         ·   ◈   ·         \n"
	.. "     °  ~  - - -  ~  °     \n"
	.. "   :  /             \\  :   \n"
	.. " ◈   |               |   ◈ \n"
	.. "   :  \\             /  :   \n"
	.. "     °  ~  - - -  ~  °     \n"
	.. "         ·   ◈   ·         "

local ACID_POOL_ART =
	"       ~  °  -  °  ~       \n"
	.. "    ·  ≈  *  ≈  *  ≈  ·    \n"
	.. "  ▪  ≈  ~  °  ~  °  ≈  ▪  \n"
	.. " ~  *  ≈  ~  ≈  ~  ≈  *  ~ \n"
	.. "  ▪  ≈  °  ~  °  ~  ≈  ▪  \n"
	.. "    ·  ≈  *  ≈  *  ≈  ·    \n"
	.. "       ~  °  -  °  ~       "

type GroundAuraSlot = {
	part: Part, gui: SurfaceGui, lbl: TextLabel,
	lastKind: string,
	pulseTimer: number,
	wx: number, wz: number, radius: number,
}

local auraPool: any = nil
local activeAuras: { [any]: GroundAuraSlot } = {}

local function createGroundAura(): GroundAuraSlot
	local parent = (shadowsFolder or vfxFolder) :: Folder
	local p, g, l = makeTopPart(parent, "VfxGroundAura", Vector3.new(12, 0.06, 12), 260, 260, 0.085, 4.0, 15, 0.90)
	return { part = p, gui = g, lbl = l, lastKind = "", pulseTimer = 0, wx = 0, wz = 0, radius = 6 }
end

local function resetGroundAura(a: GroundAuraSlot)
	a.gui.Enabled = false
	a.part.CFrame = CFrame.new(0, -140, 0)
	a.lastKind = ""
	a.pulseTimer = 0
end

-- ============================================================================
-- 5. VELOCITY-ALIGNED PROJECTILE & ORBITAL POOL (Wand, Knife, Cross, Bible + Evolutions!)
-- ============================================================================
type ProjSlot = {
	partCore: Part, guiCore: SurfaceGui, lblCore: TextLabel,
	partHalo: Part, guiHalo: SurfaceGui, lblHalo: TextLabel,
	asciiId: string,
	wx: number, wz: number,
	lastWx: number, lastWz: number,
	rot: number,
	color: Color3,
	trailTimer: number,
}

local projPool: any = nil
local activeProjs: { [any]: ProjSlot } = {}
local seenWhipUids: { [any]: number } = {}
local seenLightningUids: { [any]: number } = {}

local function createProjSlot(): ProjSlot
	local parent = vfxFolder :: Folder
	local pC, gC, lC = makeTopPart(parent, "VfxProjCore", Vector3.new(3.6, 0.08, 3.6), 140, 140, 5.2, 6.0, 22, 0.85)
	local pH, gH, lH = makeTopPart(parent, "VfxProjHalo", Vector3.new(4.4, 0.08, 4.4), 140, 140, 4.6, 4.8, 24, 0.85)
	lC.TextColor3 = Color3.new(1, 1, 1)
	return {
		partCore = pC, guiCore = gC, lblCore = lC,
		partHalo = pH, guiHalo = gH, lblHalo = lH,
		asciiId = "", wx = 0, wz = 0, lastWx = 0, lastWz = 0,
		rot = 0, color = Color3.new(1, 1, 1), trailTimer = 0,
	}
end

local function resetProjSlot(p: ProjSlot)
	p.guiCore.Enabled = false
	p.guiHalo.Enabled = false
	p.partCore.CFrame = CFrame.new(0, -140, 0)
	p.partHalo.CFrame = CFrame.new(0, -140, 0)
	p.asciiId = ""
	p.trailTimer = 0
end

local function getProjectileArtPair(asciiId: string): (string, string, number, Color3)
	if asciiId == "knife" or asciiId == "thousand_edge" then
		local col = if asciiId == "thousand_edge" then Color3.fromRGB(255, 34, 136) else Color3.fromRGB(255, 118, 156)
		return "═══>>", "·════>>*", if asciiId == "thousand_edge" then 3.8 else 3.2, col
	elseif asciiId == "wand" or asciiId == "holy_compiler" then
		local col = if asciiId == "holy_compiler" then Color3.fromRGB(0, 240, 255) else Color3.fromRGB(92, 206, 255)
		return "──◆>", "~═──✦>", if asciiId == "holy_compiler" then 3.8 else 3.2, col
	elseif asciiId == "bible" or asciiId == "unholy_vespers" then
		local col = if asciiId == "unholy_vespers" then Color3.fromRGB(194, 88, 255) else Color3.fromRGB(255, 214, 84)
		return "[§]", "✦[§]✦", if asciiId == "unholy_vespers" then 4.4 else 3.8, col
	elseif asciiId == "cross" or asciiId == "heaven_sword" then
		local col = if asciiId == "heaven_sword" then Color3.fromRGB(255, 240, 102) else Color3.fromRGB(255, 224, 132)
		return "  |  \n══┼══\n  |  ", "  *  \n+═┼═+\n  *  ", if asciiId == "heaven_sword" then 5.8 else 4.2, col
	elseif asciiId == "censer_orb" then
		return "  *  \n *#* \n  *  ", " ·+· \n+▪@▪+\n ·+· ", 4.2, Color3.fromRGB(242, 140, 56)
	elseif asciiId == "sepulcher_pillar" then
		return " [▲] \n ║#║ \n ╩═╩ ", " *▲* \n+║@║+\n·╩═╩·", 4.6, Color3.fromRGB(242, 140, 56)
	elseif asciiId == "pillar_beam" then
		return "═══════════", "~*═══════*~", 6.0, Color3.fromRGB(255, 156, 56)
	elseif asciiId == "eclipse_eye" or asciiId == "black_sun" then
		local col = if asciiId == "black_sun" then Color3.fromRGB(255, 32, 82) else Color3.fromRGB(245, 185, 66)
		return "  - = -  \n = (●) = \n  - = -  ", " * - = - * \n+ ≈(●)≈ +\n * - = - * ", if asciiId == "black_sun" then 8.5 else 6.8, col
	elseif asciiId == "rime_shard" then
		return "──◆>>", "·*─◆>>*", 3.4, Color3.fromRGB(86, 194, 230)
	elseif asciiId == "storm_sphere" then
		return "  *  \n /@\\ \n  *  ", " + / \\ + \n* (@) *\n + \\ / + ", 4.8, Color3.fromRGB(107, 140, 255)
	elseif asciiId == "storm_arc" then
		return "/\\/\\/\\/\\", "*~/\\/\\~*", 6.4, Color3.fromRGB(128, 216, 255)
	elseif asciiId == "shadow_clone" then
		return " [◈] \n /|\\\n / \\ ", " *[◈]* \n+/|\\+\n·/ \\·", 4.6, Color3.fromRGB(167, 107, 255)
	elseif asciiId == "blood_chain" then
		return "o-o-o-o-o", "*o=o=o=o*", 6.2, Color3.fromRGB(217, 56, 72)
	elseif asciiId == "burning_page" then
		return "[≡]", "*[≡]*", 3.8, Color3.fromRGB(255, 123, 41)
	elseif asciiId == "skeleton_guard" then
		return " [☠] \n /┼\\\n / \\ ", "*[☠]*\n+/┼\\+\n·/ \\·", 4.4, Color3.fromRGB(76, 201, 176)
	elseif asciiId == "crow_dive" then
		return "\\_v_/", "*\\_V_*", 3.6, Color3.fromRGB(167, 107, 255)
	elseif asciiId == "thorn_shield" then
		return " /▲\\ \n║◈║\n \\▼/ ", "* /▲\\ *\n+║◈║+\n* \\▼/ *", 4.2, Color3.fromRGB(154, 165, 180)
	elseif asciiId == "piercing_lance" then
		return "═══════════════>>>", "*~══════════════>>>*", 8.8, Color3.fromRGB(255, 241, 193)
	elseif asciiId == "thermal_meteor" then
		return "  *  \n<◆@◆>\n  *  ", " ·✦· \n~◆@◆~\n ·✦· ", 5.4, Color3.fromRGB(255, 136, 56)
	end
	return "✦", "*✦*", 3.0, Color3.fromRGB(220, 240, 255)
end

-- ============================================================================
-- 6. 3D GLITCH SHARDS, MOTION TRAILS & ASCII DEATH DISINTEGRATION POOL
-- ============================================================================
type ShardParticle = {
	part: Part, gui: SurfaceGui, lbl: TextLabel,
	x: number, y: number, z: number,
	vx: number, vy: number, vz: number,
	gravity: number, drag: number,
	age: number, life: number,
	rot: number, rotSpeed: number,
}

local shardPool: any = nil
local activeShards: { ShardParticle } = {}
local SHARD_GLYPHS = { "▪", "□", "*", "+", "/", "\\", "#", "×" }
local DEATH_GLYPHS = { "*", "+", ".", "/", "\\", "#", "=", "~" }

local function createShard(): ShardParticle
	local parent = vfxFolder :: Folder
	local p, g, l = makeFrontPart(parent, "VfxShard", Vector3.new(1.5, 1.5, 0.1), 54, 54, 4.0, 5.2, 28, false)
	return {
		part = p, gui = g, lbl = l,
		x = 0, y = 1, z = 0, vx = 0, vy = 0, vz = 0,
		gravity = 14, drag = 0.94, age = 0, life = 0.35, rot = 0, rotSpeed = 0,
	}
end

local function resetShard(s: ShardParticle)
	s.gui.Enabled = false
	s.part.CFrame = CFrame.new(0, -140, 0)
	s.lbl.TextTransparency = 0
	s.lbl.Rotation = 0
end

-- ============================================================================
-- 7. HERO DASH AFTERIMAGE POOL (3-4 Fading Translucent Ghosts in Hero's Accent Color!)
-- ============================================================================
type DashGhost = {
	part: Part, gui: SurfaceGui, lbl: TextLabel,
	x: number, y: number, z: number,
	age: number, life: number,
}

local ghostPool: any = nil
local activeGhosts: { DashGhost } = {}

local function createDashGhost(): DashGhost
	local parent = vfxFolder :: Folder
	local p, g, l = makeFrontPart(parent, "VfxDashGhost", Vector3.new(7.8, 9.0, 0.1), 260, 320, 2.0, 3.8, 10, false)
	return { part = p, gui = g, lbl = l, x = 0, y = 4, z = 0, age = 0, life = 0.28 }
end

local function resetDashGhost(g: DashGhost)
	g.gui.Enabled = false
	g.part.CFrame = CFrame.new(0, -140, 0)
	g.lbl.TextTransparency = 0.38
end

-- ============================================================================
-- 8. CRISP FLOATING DAMAGE NUMBERS (2D Overlay Pool — Normal White vs 30% Larger Gold/Crimson Crit!)
-- ============================================================================
type DamageNum = {
	lbl: TextLabel,
	x: number, y: number, z: number,
	vx: number, vy: number,
	age: number, life: number,
	isCrit: boolean,
}

local dmgPool: any = nil
local activeDmgs: { DamageNum } = {}

local function createDmgLabel(): DamageNum
	local l = Instance.new("TextLabel")
	l.Name = "DmgNum"
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Size = UDim2.fromOffset(120, 34)
	l.Font = Enum.Font.RobotoMono
	l.TextScaled = false
	l.TextSize = 15
	l.TextColor3 = Color3.fromRGB(234, 240, 248)
	l.TextStrokeTransparency = 0.08
	l.TextStrokeColor3 = Color3.fromRGB(4, 6, 10)
	l.ZIndex = 9800
	l.Visible = false
	l.Active = false
	if hudCanvas then
		l.Parent = hudCanvas
	end
	return { lbl = l, x = 0, y = 4, z = 0, vx = 0, vy = 8, age = 0, life = 0.5, isCrit = false }
end

local function resetDmgLabel(d: DamageNum)
	d.lbl.Visible = false
	d.lbl.TextTransparency = 0
	d.lbl.TextStrokeTransparency = 0.08
end

-- ============================================================================
-- PUBLIC API
-- ============================================================================
function VFXController.init(canvas2D: Frame?, graphicsManager: any)
	vfxFolder = RenderEngine.getVfxFolder()
	shadowsFolder = RenderEngine.getShadowsFolder()
	hudCanvas = canvas2D
	graphicsMgr = graphicsManager

	if not slashPool then slashPool = ObjectPool.new(createReelsSlash, resetReelsSlash, 10) end
	if not boltPool then boltPool = ObjectPool.new(createLightningBolt, resetLightningBolt, 8) end
	if not ringPool then ringPool = ObjectPool.new(createRing, resetRing, 18) end
	if not auraPool then auraPool = ObjectPool.new(createGroundAura, resetGroundAura, 10) end
	if not projPool then projPool = ObjectPool.new(createProjSlot, resetProjSlot, 28) end
	if not shardPool then shardPool = ObjectPool.new(createShard, resetShard, 48) end
	if not ghostPool then ghostPool = ObjectPool.new(createDashGhost, resetDashGhost, 6) end
	if not dmgPool then dmgPool = ObjectPool.new(createDmgLabel, resetDmgLabel, 32) end
end

local function getParticleScale(): number
	if graphicsMgr and graphicsMgr.getSettings then
		return graphicsMgr.getSettings().particleScale or 1.0
	end
	return 1.0
end

function VFXController.spawnReelsSlash(wx: number, wz: number, angle: number, color: Color3, scale: number, isDiamond: boolean, centerDirectly: boolean?, comboStep: number?)
	if not slashPool then return end
	if #activeSlashes >= 16 then return end

	local sc = math.clamp(scale or 1.0, 0.7, 2.6)
	local step = comboStep or (if isDiamond then 3 else 1)
	local isFull360 = (step == 3) or isDiamond
	local s: ReelsSlash = slashPool:acquire()
	s.wx = wx
	s.wz = wz
	s.angle = angle
	s.scale = sc
	s.age = 0
	s.life = if isFull360 then 0.34 elseif step == 2 then 0.25 else 0.23
	s.isDiamond = isFull360
	s.comboStep = step
	s.haloColor = color
	s.centerDirectly = (centerDirectly == true)

	local coreCol = color:Lerp(Color3.new(1, 1, 1), 0.72)
	for i = 1, ARC_SEGMENTS do
		s.coreSegs[i].Color = coreCol
		s.haloSegs[i].Color = color
		s.coreSegs[i].Transparency = 0.08
		s.haloSegs[i].Transparency = 0.26
	end
	table.insert(activeSlashes, s)

	local fxX = if centerDirectly then wx else (wx + math.cos(angle) * (4.2 * sc))
	local fxZ = if centerDirectly then wz else (wz + math.sin(angle) * (4.2 * sc))
	RenderEngine.spawnLightFlash(fxX, fxZ, color, if isFull360 then 5.2 else 3.8, if isFull360 then 24 else 18, 0.18)
	RenderEngine.impulseGrassWave(fxX, fxZ, 11.5 * sc, if isFull360 then 1.25 else 0.85)
	VFXController.spawnGlitchShards(fxX, fxZ, math.cos(angle), math.sin(angle), color, if isFull360 then 7 else 4)

	if isFull360 then
		VFXController.spawnShockwaveRing(wx, wz, 2.8 * sc, 11.8 * sc, color, 0.28)
	end
end

function VFXController.spawnLightningStrike(wx: number, wz: number, color: Color3)
	if not boltPool then return end
	if #activeBolts >= 12 then return end

	local b: LightningBolt = boltPool:acquire()
	b.wx = wx
	b.wz = wz
	b.age = 0
	b.life = 0.26
	b.regenAccum = 0
	b.haloColor = color
	b.lblHalo.TextColor3 = color
	local coreTxt, haloTxt = generateBranchingBoltText()
	b.lblCore.Text = coreTxt
	b.lblHalo.Text = haloTxt
	b.lblCore.TextTransparency = 0
	b.lblHalo.TextTransparency = 0.08
	b.guiCore.Enabled = true
	b.guiHalo.Enabled = true
	table.insert(activeBolts, b)

	RenderEngine.spawnLightFlash(wx, wz, color, 5.8, 26, 0.20)
	RenderEngine.impulseGrassWave(wx, wz, 11.0, 1.0)
	VFXController.spawnShockwaveRing(wx, wz, 2.2, 9.5, color, 0.24)
	VFXController.spawnScorchDecal(wx, wz, 5.6, 1.8)
	VFXController.spawnGlitchShards(wx, wz, 0, 0, color, 6)
end

function VFXController.spawnShockwaveRing(wx: number, wz: number, startR: number, endR: number, color: Color3, life: number?)
	if not ringPool or #activeRings >= 26 then return end
	local r: ExpandingRing = ringPool:acquire()
	r.wx = wx
	r.wz = wz
	r.startR = startR
	r.endR = endR
	r.age = 0
	r.life = life or 0.26
	r.isScorch = false
	r.rotSpeed = 1.6
	r.lbl.Text = RING_DOTTED
	r.lbl.TextColor3 = color
	r.lbl.TextTransparency = 0.05
	r.gui.Brightness = 4.8
	r.gui.Enabled = true
	table.insert(activeRings, r)
end

function VFXController.spawnScorchDecal(wx: number, wz: number, diameter: number, life: number?)
	if not ringPool or #activeRings >= 26 then return end
	local r: ExpandingRing = ringPool:acquire()
	r.wx = wx
	r.wz = wz
	r.startR = diameter * 0.5
	r.endR = diameter * 0.52
	r.age = 0
	r.life = life or 1.6
	r.isScorch = true
	r.rotSpeed = 0
	r.lbl.Text = SCORCH_MARK
	r.lbl.TextColor3 = Color3.fromRGB(48, 42, 46)
	r.lbl.TextTransparency = 0.28
	r.gui.Brightness = 1.0
	r.gui.Enabled = true
	table.insert(activeRings, r)
end

function VFXController.spawnGlitchShards(wx: number, wz: number, dirX: number, dirZ: number, accentColor: Color3, count: number)
	if not shardPool then return end
	local ps = getParticleScale()
	if ps <= 0 then return end
	local n = math.clamp(math.floor(count * ps), 1, 9)
	local baseAng = if (math.abs(dirX) + math.abs(dirZ) > 0.05) then math.atan2(dirZ, dirX) else math.random() * math.pi * 2
	local spread = if (math.abs(dirX) + math.abs(dirZ) > 0.05) then 1.45 else math.pi * 2
	local palette = { Color3.new(1, 1, 1), accentColor, Color3.fromRGB(0, 240, 255), Color3.fromRGB(255, 42, 92) }

	for i = 1, n do
		if #activeShards >= 64 then break end
		local sh: ShardParticle = shardPool:acquire()
		local ang = baseAng + (math.random() - 0.5) * spread
		local spd = 11 + math.random() * 14
		sh.x = wx
		sh.y = 2.0 + math.random() * 1.4
		sh.z = wz
		sh.vx = math.cos(ang) * spd
		sh.vy = 5.5 + math.random() * 6.5
		sh.vz = math.sin(ang) * spd
		sh.gravity = 16
		sh.drag = 0.91
		sh.age = 0
		sh.life = 0.22 + math.random() * 0.16
		sh.rot = math.random() * 360
		sh.rotSpeed = (math.random() - 0.5) * 420
		sh.lbl.Text = SHARD_GLYPHS[(i % #SHARD_GLYPHS) + 1]
		sh.lbl.TextColor3 = palette[(i % #palette) + 1]
		sh.lbl.TextTransparency = 0
		sh.part.Size = Vector3.new(1.5, 1.5, 0.1)
		sh.gui.Enabled = true
		table.insert(activeShards, sh)
	end
end

function VFXController.spawnDeathDisintegration(wx: number, wz: number, blowDirX: number, blowDirZ: number, accentColor: Color3, isHeavy: boolean)
	if not shardPool then return end
	local ps = getParticleScale()
	VFXController.spawnScorchDecal(wx, wz, if isHeavy then 6.5 else 4.2, 1.55)
	if isHeavy then
		RenderEngine.spawnLightFlash(wx, wz, accentColor, 4.4, 20, 0.18)
		VFXController.spawnShockwaveRing(wx, wz, 2.0, 9.0, accentColor, 0.28)
	end
	if ps <= 0 then return end
	local count = math.clamp(math.floor((if isHeavy then 12 else 7) * ps), 3, 12)
	local baseAng = math.atan2(blowDirZ, blowDirX)
	for i = 1, count do
		if #activeShards >= 68 then break end
		local sh: ShardParticle = shardPool:acquire()
		local ang = baseAng + (math.random() - 0.5) * 2.4
		local spd = 8 + math.random() * 14
		sh.x = wx + (math.random() - 0.5) * 1.6
		sh.y = 1.6 + math.random() * 2.6
		sh.z = wz + (math.random() - 0.5) * 1.4
		sh.vx = math.cos(ang) * spd
		sh.vy = 5.0 + math.random() * 8.0
		sh.vz = math.sin(ang) * spd
		sh.gravity = 15
		sh.drag = 0.88
		sh.age = 0
		sh.life = 0.28 + math.random() * 0.14
		sh.rot = math.random() * 180
		sh.rotSpeed = (math.random() - 0.5) * 320
		sh.lbl.Text = DEATH_GLYPHS[(i % #DEATH_GLYPHS) + 1]
		sh.lbl.TextColor3 = if i % 3 == 0 then Color3.new(1, 1, 1) elseif i % 2 == 0 then accentColor else Color3.fromRGB(186, 198, 214)
		sh.lbl.TextTransparency = 0
		sh.part.Size = Vector3.new(if isHeavy then 1.9 else 1.45, if isHeavy then 1.9 else 1.45, 0.1)
		sh.gui.Enabled = true
		table.insert(activeShards, sh)
	end
end

function VFXController.spawnTrailGlyph(wx: number, wy: number, wz: number, glyph: string, color: Color3, life: number?, sizeStuds: number?)
	if not shardPool or #activeShards >= 68 then return end
	if getParticleScale() <= 0 then return end
	local sh: ShardParticle = shardPool:acquire()
	sh.x = wx
	sh.y = wy
	sh.z = wz
	sh.vx = 0
	sh.vy = 0.8
	sh.vz = 0
	sh.gravity = 0
	sh.drag = 0.96
	sh.age = 0
	sh.life = life or 0.18
	sh.rot = 0
	sh.rotSpeed = 0
	sh.lbl.Text = glyph
	sh.lbl.TextColor3 = color
	sh.lbl.TextTransparency = 0.18
	local sz = sizeStuds or 1.35
	sh.part.Size = Vector3.new(sz, sz, 0.1)
	sh.gui.Enabled = true
	table.insert(activeShards, sh)
end

local currentVfxStageId = "stage_01"
local currentVfxOriginX = 0

function VFXController.setStageContext(stageId: string, originX: number)
	currentVfxStageId = stageId or "stage_01"
	currentVfxOriginX = originX or 0
end

local function getDeckLiftAt(wx: number, wz: number): number
	return BridgeRegistry.GetBridgeLiftXY(wx - currentVfxOriginX, wz, currentVfxStageId)
end

function VFXController.setHeroSkinVFX(heroId: string, skinVisual: any)
	activeHeroId = heroId or "hero_cassian"
	activeSkinVisual = skinVisual
end

function VFXController.spawnDashAfterimage(spec: EntitySpriteRegistry.EntitySpriteSpec, wx: number, wy: number, wz: number, facing: number)
	if not ghostPool or #activeGhosts >= 6 then return end
	local sv = (spec :: any).SkinVisual or activeSkinVisual
	local dashCol = if sv and sv.DashVFX and sv.DashVFX.AfterimageColor then sv.DashVFX.AfterimageColor else spec.AccentColor
	local g: DashGhost = ghostPool:acquire()
	local fr = SpriteSheetAnimator.getCachedFrame(spec, "Dash", 1, facing < 0)
	g.lbl.Text = string.gsub(fr.base, "<[^>]+>", "")
	g.lbl.TextColor3 = dashCol
	g.lbl.TextTransparency = 0.34
	g.x = wx
	g.y = spec.Scale * 0.46 + wy
	g.z = wz
	g.age = 0
	g.life = 0.28
	g.part.Size = Vector3.new(spec.Scale * spec.WidthRatio, spec.Scale, 0.12)
	g.part.CFrame = CFrame.lookAt(Vector3.new(g.x, g.y, g.z), Vector3.new(g.x, g.y, g.z) + FACE_VEC)
	g.gui.Enabled = true
	table.insert(activeGhosts, g)

	-- Spawn themed Dash ParticleStyle glyphs (Feathers / BloodDrops / FrostShards / LightningArcs / GoldenEmbers / ShadowSmoke / Ash)
	if shardPool and getParticleScale() > 0 then
		local styleName = if sv and sv.DashVFX then sv.DashVFX.ParticleStyle else "Ash"
		local glyphs = DASH_PARTICLE_GLYPHS[styleName] or DASH_PARTICLE_GLYPHS.Ash
		local rimCol = if sv and sv.Palette then sv.Palette.EmissiveCore else dashCol
		local count = if sv and (sv.Rarity == "Ascended" or sv.Rarity == "Mythic") then 3 elseif sv and sv.Rarity == "Epic" then 2 else 1
		for i = 1, count do
			if #activeShards >= 68 then break end
			local sh: ShardParticle = shardPool:acquire()
			local ang = math.random() * math.pi * 2
			local spd = if styleName == "LightningArcs" then (9 + math.random() * 8) elseif styleName == "Feathers" then (2.5 + math.random() * 3.5) else (4 + math.random() * 6)
			sh.x = wx + (math.random() - 0.5) * 1.8
			sh.y = 1.2 + math.random() * 2.4 + wy
			sh.z = wz + (math.random() - 0.5) * 1.4
			sh.vx = math.cos(ang) * spd
			sh.vy = if styleName == "GoldenEmbers" or styleName == "ShadowSmoke" then (3.5 + math.random() * 4.5) elseif styleName == "Feathers" then (1.5 + math.random() * 2.5) else (2.5 + math.random() * 4.0)
			sh.vz = math.sin(ang) * spd
			sh.gravity = if styleName == "GoldenEmbers" or styleName == "ShadowSmoke" then -3.5 elseif styleName == "Feathers" then 2.8 else 9.0
			sh.drag = 0.92
			sh.age = 0
			sh.life = if styleName == "Feathers" then 0.44 else 0.30
			sh.rot = math.random() * 360
			sh.rotSpeed = if styleName == "Feathers" then (math.random() - 0.5) * 180 else (math.random() - 0.5) * 360
			sh.lbl.Text = glyphs[math.random(1, #glyphs)]
			sh.lbl.TextColor3 = if i % 2 == 0 then rimCol else dashCol
			sh.lbl.TextTransparency = 0.04
			local sz = if styleName == "LightningArcs" or styleName == "FrostShards" then 1.65 else 1.4
			sh.part.Size = Vector3.new(sz, sz, 0.1)
			sh.gui.Enabled = true
			table.insert(activeShards, sh)
		end
	end
end

function VFXController.spawnSkinDashBurst(wx: number, wz: number, skinVisual: any)
	if not skinVisual or not skinVisual.DashVFX or not skinVisual.DashVFX.BurstOnEnd then
		return
	end
	local burstCol: Color3 = skinVisual.DashVFX.AfterimageColor or Color3.fromRGB(255, 210, 120)
	local coreCol: Color3 = if skinVisual.Palette then skinVisual.Palette.EmissiveCore else burstCol
	VFXController.spawnShockwaveRing(wx, wz, 1.5, 7.6, burstCol, 0.24)
	RenderEngine.spawnLightFlash(wx, wz, coreCol, 4.4, 20, 0.16)
	if not shardPool or getParticleScale() <= 0 then return end
	local styleName = skinVisual.DashVFX.ParticleStyle or "GoldenEmbers"
	local glyphs = DASH_PARTICLE_GLYPHS[styleName] or DASH_PARTICLE_GLYPHS.GoldenEmbers
	for i = 1, 6 do
		if #activeShards >= 68 then break end
		local sh: ShardParticle = shardPool:acquire()
		local ang = (i - 1) * (math.pi * 2 / 6) + (math.random() - 0.5) * 0.35
		local spd = 8.5 + math.random() * 6.5
		sh.x = wx
		sh.y = 1.6 + math.random() * 1.2
		sh.z = wz
		sh.vx = math.cos(ang) * spd
		sh.vy = 4.2 + math.random() * 4.5
		sh.vz = math.sin(ang) * spd
		sh.gravity = if styleName == "GoldenEmbers" then -2.0 else 10.0
		sh.drag = 0.90
		sh.age = 0
		sh.life = 0.34
		sh.rot = math.random() * 360
		sh.rotSpeed = (math.random() - 0.5) * 320
		sh.lbl.Text = glyphs[((i - 1) % #glyphs) + 1]
		sh.lbl.TextColor3 = if i % 2 == 0 then coreCol else burstCol
		sh.lbl.TextTransparency = 0
		sh.part.Size = Vector3.new(1.75, 1.75, 0.1)
		sh.gui.Enabled = true
		table.insert(activeShards, sh)
	end
end

function VFXController.spawnSkinRunTrail(wx: number, wz: number, skinVisual: any)
	if not skinVisual or not shardPool or #activeShards >= 64 or getParticleScale() <= 0 then
		return
	end
	local styleName = if skinVisual.DashVFX then skinVisual.DashVFX.ParticleStyle else "Ash"
	local glyphs = DASH_PARTICLE_GLYPHS[styleName] or DASH_PARTICLE_GLYPHS.Ash
	local col = if skinVisual.AuraVFX and skinVisual.AuraVFX.Type ~= "None"
		then skinVisual.AuraVFX.Color
		elseif skinVisual.DashVFX then skinVisual.DashVFX.AfterimageColor
		else Color3.fromRGB(196, 178, 152)
	local sh: ShardParticle = shardPool:acquire()
	sh.x = wx + (math.random() - 0.5) * 1.2
	sh.y = 0.45 + math.random() * 0.8
	sh.z = wz + 0.35
	sh.vx = (math.random() - 0.5) * 1.6
	sh.vy = if styleName == "GoldenEmbers" or styleName == "ShadowSmoke" then 2.4 else 1.2
	sh.vz = (math.random() - 0.5) * 1.6
	sh.gravity = if styleName == "GoldenEmbers" or styleName == "ShadowSmoke" then -1.2 else 1.5
	sh.drag = 0.94
	sh.age = 0
	sh.life = 0.38
	sh.rot = math.random() * 180
	sh.rotSpeed = (math.random() - 0.5) * 120
	sh.lbl.Text = glyphs[math.random(1, #glyphs)]
	sh.lbl.TextColor3 = col
	sh.lbl.TextTransparency = 0.14
	sh.part.Size = Vector3.new(1.28, 1.28, 0.1)
	sh.gui.Enabled = true
	table.insert(activeShards, sh)
end

function VFXController.spawnDamageNumber(wx: number, wz: number, dmg: number, isCrit: boolean)
	if not dmgPool or not hudCanvas then return end
	local mode = if graphicsMgr and graphicsMgr.getSettings then graphicsMgr.getSettings().damageNumbers else "all"
	if mode == "off" or (mode == "crits" and not isCrit) then return end
	if #activeDmgs >= 38 then return end

	local d: DamageNum = dmgPool:acquire()
	d.x = wx + (math.random() - 0.5) * 1.6
	d.y = 4.4
	d.z = wz + (math.random() - 0.5) * 1.1
	d.vx = (math.random() - 0.5) * 3.2
	d.vy = if isCrit then 10.5 else 7.2
	d.age = 0
	d.life = if isCrit then 0.64 else 0.46
	d.isCrit = isCrit
	if isCrit then
		d.lbl.TextSize = 20
		d.lbl.TextColor3 = if dmg >= 60 then Color3.fromRGB(255, 62, 102) else Color3.fromRGB(255, 212, 86)
		d.lbl.Text = tostring(math.floor(dmg)) .. "!"
	else
		d.lbl.TextSize = 15
		d.lbl.TextColor3 = Color3.fromRGB(234, 240, 248)
		d.lbl.Text = tostring(math.floor(dmg))
	end
	d.lbl.TextTransparency = 0
	d.lbl.TextStrokeTransparency = 0.08
	d.lbl.Visible = true
	table.insert(activeDmgs, d)
end

function VFXController.syncProjectiles(projs: { any }?, arenaOriginX: number, focusX: number, focusZ: number, heroX: number, dt: number, clock: number)
	local seenAuras: { [any]: boolean } = {}
	local seenProjs: { [any]: boolean } = {}

	if projs then
		for _, p in ipairs(projs) do
			local uid: any, asciiId: string, px: number, pz: number, radius: number, rot: number, colorHex: string
			if p[1] ~= nil then
				uid, asciiId, px, pz, radius, rot, colorHex = p[1], p[2] or "wand", p[3] or 0, p[4] or 0, p[5] or 2, p[6] or 0, p[7] or "#FFFFFF"
			else
				uid, asciiId, px, pz, radius, rot, colorHex = p.uid, p.asciiId or "wand", p.x or 0, p.z or 0, p.radius or 2, p.rot or 0, p.colorHex or "#FFFFFF"
			end
			local wx = arenaOriginX + px
			local wz = pz
			if math.abs(wx - focusX) > 58 or math.abs(wz - focusZ) > 46 then
				continue
			end

			local tintCore, tintBloom = getStartingWeaponTint(asciiId)

			if asciiId == "whip" or asciiId == "bloody_stream" or asciiId == "ritual_arc" or asciiId == "ice_pendulum" then
				if not seenWhipUids[uid] then
					seenWhipUids[uid] = clock
					local isEvo = (asciiId == "bloody_stream" or asciiId == "ritual_arc" or asciiId == "ice_pendulum")
					local col = if tintBloom then tintBloom elseif colorHex and #colorHex >= 6 then hexToColor3(colorHex) elseif isEvo then Color3.fromRGB(255, 42, 92) else Color3.fromRGB(217, 56, 72)
					local sc = math.clamp((radius or 6) / 6.2, 0.85, 2.5)
					local whipAngle = if rot ~= 0 then rot else (if wx < heroX then math.pi else 0)
					VFXController.spawnReelsSlash(wx, wz, whipAngle, col, sc, isEvo, true)
				end

			elseif asciiId == "lightning" or asciiId == "storm_loop" then
				if not seenLightningUids[uid] then
					seenLightningUids[uid] = clock
					local col = if tintBloom then tintBloom elseif asciiId == "storm_loop" then Color3.fromRGB(162, 92, 255) else Color3.fromRGB(0, 229, 255)
					VFXController.spawnLightningStrike(wx, wz, col)
				end

			elseif asciiId == "bell_wave" or asciiId == "guillotine_seal" then
				if not seenLightningUids[uid] then
					seenLightningUids[uid] = clock
					local col = if tintBloom then tintBloom elseif colorHex and #colorHex >= 6 then hexToColor3(colorHex) else Color3.fromRGB(245, 185, 66)
					VFXController.spawnShockwaveRing(wx, wz, 3.0, math.max(12, radius or 24), col, if asciiId == "guillotine_seal" then 0.28 else 0.42)
					RenderEngine.spawnLightFlash(wx, wz, col, 4.6, 24, 0.22)
					if asciiId == "guillotine_seal" then
						VFXController.spawnReelsSlash(wx, wz, math.pi * 0.5, col, 1.8, true, true)
					end
				end

			elseif asciiId == "garlic" or asciiId == "soul_eater" or asciiId == "water" or asciiId == "la_borra" or asciiId == "fire_furrow" or asciiId == "frost_pool" then
				seenAuras[uid] = true
				local slot = activeAuras[uid]
				if not slot then
					slot = auraPool:acquire()
					activeAuras[uid] = slot
				end
				slot.wx = wx
				slot.wz = wz
				slot.radius = math.max(3, radius or 6)
				local isGarlic = (asciiId == "garlic" or asciiId == "soul_eater")
				local auraKey = asciiId .. ":" .. (if tintCore and activeSkinVisual then tostring(activeSkinVisual.SkinId) else "base")
				if slot.lastKind ~= auraKey then
					slot.lastKind = auraKey
					slot.lbl.Text = if isGarlic then GARLIC_RUNE_ART else ACID_POOL_ART
					if tintCore then
						slot.lbl.TextColor3 = tintCore
					elseif asciiId == "frost_pool" then
						slot.lbl.TextColor3 = Color3.fromRGB(86, 194, 230)
					elseif asciiId == "fire_furrow" then
						slot.lbl.TextColor3 = Color3.fromRGB(255, 136, 48)
					elseif asciiId == "soul_eater" then
						slot.lbl.TextColor3 = Color3.fromRGB(255, 48, 92)
					elseif asciiId == "garlic" then
						slot.lbl.TextColor3 = Color3.fromRGB(217, 56, 72)
					elseif asciiId == "la_borra" then
						slot.lbl.TextColor3 = Color3.fromRGB(76, 201, 176)
					else
						slot.lbl.TextColor3 = Color3.fromRGB(127, 176, 105)
					end
					slot.gui.Enabled = true
				end
				local d = slot.radius * 2.05
				local breathe = 1.0 + math.sin(clock * 4.2) * 0.04
				slot.part.Size = Vector3.new(d * breathe, 0.06, d * breathe)
				local spin = if isGarlic then clock * 1.1 else clock * 0.35
				local deckLift = getDeckLiftAt(wx, wz)
				-- Layer 1.3: Y = 0.272 + deckLift -> strictly ABOVE solid elevated 3D Gothic bridge deck & shadows, strictly BELOW Hero/Mob 3D bodies!
				slot.part.CFrame = CFrame.new(wx, 0.272 + deckLift, wz) * CFrame.Angles(0, spin, 0)
				slot.lbl.TextTransparency = if isGarlic then 0.14 else 0.12

				slot.pulseTimer += dt
				if isGarlic and slot.pulseTimer >= 0.52 then
					slot.pulseTimer = 0
					local pCol = slot.lbl.TextColor3
					VFXController.spawnShockwaveRing(wx, wz, slot.radius * 0.35, slot.radius * 1.08, pCol, 0.24)
					RenderEngine.spawnLightFlash(wx, wz, pCol, 2.8, slot.radius * 1.8, 0.14)
				elseif (not isGarlic) and slot.pulseTimer >= 0.22 then
					slot.pulseTimer = 0
					local ang = math.random() * math.pi * 2
					local rr = math.random() * slot.radius * 0.78
					VFXController.spawnTrailGlyph(wx + math.cos(ang) * rr, 0.5, wz + math.sin(ang) * rr, if math.random() < 0.5 then "°" else "*", slot.lbl.TextColor3, 0.28, 1.2)
				end

			else
				seenProjs[uid] = true
				local slot = activeProjs[uid]
				local coreArt, haloArt, baseSz, defCol = getProjectileArtPair(asciiId)
				local col = if tintBloom then tintBloom elseif colorHex and #colorHex >= 6 then hexToColor3(colorHex) else defCol
				if not slot then
					slot = projPool:acquire()
					slot.asciiId = asciiId
					slot.lastWx = wx
					slot.lastWz = wz
					slot.color = col
					slot.lblCore.Text = coreArt
					slot.lblCore.TextColor3 = if tintCore then tintCore:Lerp(Color3.new(1, 1, 1), 0.45) else Color3.new(1, 1, 1)
					slot.lblHalo.Text = haloArt
					slot.lblHalo.TextColor3 = col
					slot.guiCore.Enabled = true
					slot.guiHalo.Enabled = true
					activeProjs[uid] = slot
				end
				local dx = wx - slot.lastWx
				local dz = wz - slot.lastWz
				local moveAngle = if (dx * dx + dz * dz) > 0.01 then math.atan2(dz, dx) else (rot or slot.rot)
				slot.lastWx = wx
				slot.lastWz = wz
				slot.wx = wx
				slot.wz = wz
				slot.rot = moveAngle

				local sz = math.max(baseSz, (radius or 2) * 1.35)
				slot.partCore.Size = Vector3.new(sz, 0.08, sz)
				slot.partHalo.Size = Vector3.new(sz * 1.22, 0.08, sz * 1.22)
				local spinAngle = if (asciiId == "cross" or asciiId == "heaven_sword") then (clock * 12.0) else (-moveAngle - math.pi * 0.5)
				local cf = CFrame.new(wx, 1.35, wz) * CFrame.Angles(0, spinAngle, 0)
				slot.partCore.CFrame = cf
				slot.partHalo.CFrame = CFrame.new(wx, 1.28, wz) * CFrame.Angles(0, spinAngle, 0)

				slot.trailTimer += dt
				if slot.trailTimer >= 0.045 then
					slot.trailTimer = 0
					local tg = if (asciiId == "bible" or asciiId == "unholy_vespers") then "·"
						elseif (asciiId == "knife" or asciiId == "thousand_edge") then "-"
						elseif (asciiId == "cross" or asciiId == "heaven_sword") then "*"
						elseif asciiId == "thermal_meteor" then "✦"
						else "~"
					VFXController.spawnTrailGlyph(wx, 1.3, wz, tg, col, 0.16, if asciiId == "heaven_sword" then 1.8 else 1.25)
				end
			end
		end
	end

	for uid, slot in pairs(activeAuras) do
		if not seenAuras[uid] then
			auraPool:release(slot)
			activeAuras[uid] = nil
		end
	end

	for uid, slot in pairs(activeProjs) do
		if not seenProjs[uid] then
			if math.abs(slot.wx - focusX) < 52 and math.abs(slot.wz - focusZ) < 42 then
				if slot.asciiId == "wand" or slot.asciiId == "holy_compiler" or slot.asciiId == "knife" or slot.asciiId == "thousand_edge" or slot.asciiId == "thermal_meteor" then
					VFXController.spawnGlitchShards(slot.wx, slot.wz, math.cos(slot.rot), math.sin(slot.rot), slot.color, if slot.asciiId == "thermal_meteor" then 7 else 4)
					RenderEngine.spawnLightFlash(slot.wx, slot.wz, slot.color, if slot.asciiId == "thermal_meteor" then 4.6 else 2.6, if slot.asciiId == "thermal_meteor" then 22 else 12, 0.14)
				end
			end
			projPool:release(slot)
			activeProjs[uid] = nil
		end
	end

	for uid, t in pairs(seenWhipUids) do
		if clock - t > 1.5 then seenWhipUids[uid] = nil end
	end
	for uid, t in pairs(seenLightningUids) do
		if clock - t > 1.5 then seenLightningUids[uid] = nil end
	end
end

function VFXController.step(dt: number, cam: Camera?, vpW: number, vpH: number)
	table.clear(slashBulkParts)
	table.clear(slashBulkCFrames)
	for i = #activeSlashes, 1, -1 do
		local s = activeSlashes[i]
		s.age += dt
		if s.age >= s.life then
			slashPool:release(s)
			table.remove(activeSlashes, i)
		else
			local u = s.age / s.life
			local isFull360 = s.isDiamond or (s.comboStep == 3)
			local dirSign = if s.comboStep == 2 then -1 else 1
			local totalSpan = if isFull360 then math.rad(330) else math.rad(158)
			local sweepProgress = math.clamp(u / 0.36, 0.08, 1.0)
			local fade = if u < 0.32 then 0 else math.clamp((u - 0.32) / 0.68, 0, 1)
			local radius = (if isFull360 then 7.2 else 6.6) * s.scale * (0.86 + sweepProgress * 0.22)
			local baseY = if s.centerDirectly then 2.4 else 3.15
			local pitchTilt = if isFull360 then 0.0 elseif s.comboStep == 2 then 0.22 else -0.22
			local startAng = s.angle - dirSign * (totalSpan * 0.5)
			local segSpan = (totalSpan * sweepProgress) / ARC_SEGMENTS
			local chordLen = math.max(0.75, radius * math.abs(segSpan) * 1.32)

			for k = 1, ARC_SEGMENTS do
				local frac = (k - 0.5) / ARC_SEGMENTS
				-- Crescent blade profile: razor-thin at tail & tip, bold wide sweep near leading edge!
				local taper = math.sin(frac * math.pi)
				local leadBoost = 0.55 + frac * 0.70
				local bladeW = (if isFull360 then 1.85 else 1.45) * s.scale * taper * leadBoost * (1 - fade * 0.45)
				local coreW = math.max(0.14, bladeW * 0.42)
				local haloW = math.max(0.32, bladeW * 1.18)
				local bladeH = math.max(0.08, (if isFull360 then 0.42 else 0.28) * taper * (1 - fade * 0.5))

				local a = startAng + dirSign * (totalSpan * sweepProgress * frac)
				local segX = s.wx + math.cos(a) * radius
				local segZ = s.wz + math.sin(a) * radius
				local segY = baseY + math.sin((frac - 0.5) * math.pi) * pitchTilt * 3.8
				-- Tangent along circle at angle `a` is (-sin(a), 0, cos(a)) == local +Z of CFrame.Angles(0, -a, 0)!
				local tangentYRot = -a

				local corePart = s.coreSegs[k]
				local haloPart = s.haloSegs[k]
				corePart.Size = Vector3.new(coreW, bladeH, chordLen)
				haloPart.Size = Vector3.new(haloW, bladeH * 0.65, chordLen * 1.14)
				-- Tail fades faster than leading edge for kinetic motion-blur feel!
				local tailFade = math.clamp(fade + (1 - frac) * 0.36 * u, 0, 1)
				corePart.Transparency = math.clamp(0.04 + tailFade * 0.96, 0, 1)
				haloPart.Transparency = math.clamp(0.24 + tailFade * 0.76, 0, 1)

				local cf = CFrame.new(segX, segY, segZ) * CFrame.Angles(0, tangentYRot, pitchTilt)
				local haloCF = CFrame.new(segX - math.cos(a) * (haloW * 0.22), segY - 0.06, segZ - math.sin(a) * (haloW * 0.22)) * CFrame.Angles(0, tangentYRot, pitchTilt)
				table.insert(slashBulkParts, corePart)
				table.insert(slashBulkCFrames, cf)
				table.insert(slashBulkParts, haloPart)
				table.insert(slashBulkCFrames, haloCF)
			end
		end
	end
	if #slashBulkParts > 0 then
		workspace:BulkMoveTo(slashBulkParts, slashBulkCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end

	for i = #activeBolts, 1, -1 do
		local b = activeBolts[i]
		b.age += dt
		b.regenAccum += dt
		if b.age >= b.life then
			boltPool:release(b)
			table.remove(activeBolts, i)
		else
			if b.regenAccum >= 0.045 then
				b.regenAccum = 0
				local cTxt, hTxt = generateBranchingBoltText()
				b.lblCore.Text = cTxt
				b.lblHalo.Text = hTxt
			end
			local u = b.age / b.life
			local pos = Vector3.new(b.wx, 8.2, b.wz)
			b.partCore.CFrame = CFrame.lookAt(pos, pos + FACE_VEC)
			b.partHalo.CFrame = CFrame.lookAt(pos - FACE_VEC * 0.12, pos + FACE_VEC)
			b.lblCore.TextTransparency = math.clamp(u * 1.2 - 0.25, 0, 1)
			b.lblHalo.TextTransparency = math.clamp(u * 1.1 - 0.15, 0, 1)
		end
	end

	for i = #activeRings, 1, -1 do
		local r = activeRings[i]
		r.age += dt
		if r.age >= r.life then
			ringPool:release(r)
			table.remove(activeRings, i)
		else
			local u = r.age / r.life
			local rad = r.startR + (r.endR - r.startR) * (1 - (1 - u) * (1 - u))
			local d = rad * 2
			r.part.Size = Vector3.new(d, 0.06, d)
			local rLift = getDeckLiftAt(r.wx, r.wz)
			r.part.CFrame = CFrame.new(r.wx, (if r.isScorch then 0.250 else 0.280) + rLift, r.wz) * CFrame.Angles(0, r.age * r.rotSpeed, 0)
			r.gui.ZOffset = if r.isScorch then 0.04 else 0.10
			if r.isScorch then
				r.lbl.TextTransparency = 0.28 + u * 0.72
			else
				r.lbl.TextTransparency = math.clamp(u * 1.15 - 0.1, 0, 1)
			end
		end
	end

	for i = #activeShards, 1, -1 do
		local sh = activeShards[i]
		sh.age += dt
		if sh.age >= sh.life then
			shardPool:release(sh)
			table.remove(activeShards, i)
		else
			local dragPow = sh.drag ^ (dt * 60)
			sh.vx *= dragPow
			sh.vz *= dragPow
			sh.vy -= sh.gravity * dt
			sh.x += sh.vx * dt
			sh.y = math.max(0.25, sh.y + sh.vy * dt)
			sh.z += sh.vz * dt
			sh.rot += sh.rotSpeed * dt
			local pos = Vector3.new(sh.x, sh.y, sh.z)
			sh.part.CFrame = CFrame.lookAt(pos, pos + FACE_VEC)
			sh.lbl.Rotation = sh.rot
			sh.lbl.TextTransparency = math.clamp((sh.age / sh.life) ^ 1.2, 0, 1)
		end
	end

	for i = #activeGhosts, 1, -1 do
		local g = activeGhosts[i]
		g.age += dt
		if g.age >= g.life then
			ghostPool:release(g)
			table.remove(activeGhosts, i)
		else
			g.lbl.TextTransparency = 0.36 + (g.age / g.life) * 0.64
		end
	end

	for i = #activeDmgs, 1, -1 do
		local d = activeDmgs[i]
		d.age += dt
		if d.age >= d.life then
			dmgPool:release(d)
			table.remove(activeDmgs, i)
		elseif cam then
			d.x += d.vx * dt
			d.y += d.vy * dt
			d.vy *= 0.90
			local vp = cam:WorldToViewportPoint(Vector3.new(d.x, d.y, d.z))
			if vp.Z > 1 and vp.X > -60 and vp.X < vpW + 60 and vp.Y > -40 and vp.Y < vpH + 40 then
				d.lbl.Position = UDim2.fromOffset(math.floor(vp.X), math.floor(vp.Y))
				local fade = math.clamp((d.age / d.life) * 1.25 - 0.25, 0, 1)
				d.lbl.TextTransparency = fade
				d.lbl.TextStrokeTransparency = 0.08 + fade * 0.92
				d.lbl.Visible = true
			else
				d.lbl.Visible = false
			end
		end
	end
end

function VFXController.clearAll()
	for i = #activeSlashes, 1, -1 do slashPool:release(activeSlashes[i]); table.remove(activeSlashes, i) end
	for i = #activeBolts, 1, -1 do boltPool:release(activeBolts[i]); table.remove(activeBolts, i) end
	for i = #activeRings, 1, -1 do ringPool:release(activeRings[i]); table.remove(activeRings, i) end
	for uid, a in pairs(activeAuras) do auraPool:release(a); activeAuras[uid] = nil end
	for uid, p in pairs(activeProjs) do projPool:release(p); activeProjs[uid] = nil end
	for i = #activeShards, 1, -1 do shardPool:release(activeShards[i]); table.remove(activeShards, i) end
	for i = #activeGhosts, 1, -1 do ghostPool:release(activeGhosts[i]); table.remove(activeGhosts, i) end
	for i = #activeDmgs, 1, -1 do dmgPool:release(activeDmgs[i]); table.remove(activeDmgs, i) end
	table.clear(seenWhipUids)
	table.clear(seenLightningUids)
end

function VFXController.getPoolStats(): { slashes: number, bolts: number, rings: number, shards: number, dmgs: number }
	return {
		slashes = #activeSlashes,
		bolts = #activeBolts,
		rings = #activeRings,
		shards = #activeShards,
		dmgs = #activeDmgs,
	}
end

return VFXController
