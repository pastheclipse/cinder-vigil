--!strict
--!optimize 2
-- BossModels3D.luau
-- Monumental articulated 3D PBR Gothic Boss Models (4 distinct archetypes + per-boss tinting/scaling)
-- AND pooled 3D Gothic Breakable Urns / Tomes / Relic Pillars (replacing flat 2D ASCII " (#) " billboards).
-- Zero per-frame Instance allocations; driven via workspace:BulkMoveTo at 60 FPS.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")
local BridgeRegistry = require(Systems:WaitForChild("BridgeRegistry"))

local BossModels3D = {}

type PartOffset = {
	part: BasePart,
	localCF: CFrame,
	group: string, -- "body" | "head" | "weapon" | "leftArm" | "leftLeg" | "rightLeg" | "wingL" | "wingR" | "halo" | "orbit1" | "orbit2" | "orbit3"
	origColor: Color3,
	origMat: Enum.Material,
	isEmissive: boolean,
}

type BossRig = {
	uid: any,
	bossId: string,
	archetype: string,
	model: Model,
	parts: { PartOffset },
	shadowPart: Part,
	sigilPart: Part,
	sigilStroke: UIStroke,
	sigilInner: Frame,
	hoverHeight: number,
	scaleMul: number,
	emissiveBase: Color3,
	flashTimer: number,
	flashColor: Color3,
	phase2Applied: boolean,
	lastX: number,
	lastZ: number,
	walkPhase: number,
	facingAngle: number,
}

type BreakableRig = {
	uid: any,
	kind: string,
	model: Model,
	parts: { { part: BasePart, localCF: CFrame } },
	flamePart: BasePart?,
	baseX: number,
	baseZ: number,
	lift: number,
}

type BossVisualSpec = {
	archetype: "briar_warden" | "archivist_inquisitor" | "ossuary_sovereign" | "eclipse_overlord",
	armor: Color3,
	cloth: Color3,
	trim: Color3,
	emissive: Color3,
	scale: number,
}

local PHASE2_CRIMSON = Color3.fromRGB(255, 42, 68)
local HIDE_CF = CFrame.new(0, -240, 0)
local FLAT_ROT = CFrame.Angles(0, -math.pi * 0.5, 0)

local BOSS_SPECS: { [string]: BossVisualSpec } = {
	-- District Final Bosses & Special Bosses
	boss_ent = { archetype = "briar_warden", armor = Color3.fromRGB(48, 54, 46), cloth = Color3.fromRGB(28, 46, 36), trim = Color3.fromRGB(142, 128, 86), emissive = Color3.fromRGB(98, 244, 152), scale = 1.15 },
	boss_librarian = { archetype = "archivist_inquisitor", armor = Color3.fromRGB(62, 54, 48), cloth = Color3.fromRGB(108, 28, 40), trim = Color3.fromRGB(218, 178, 92), emissive = Color3.fromRGB(255, 206, 84), scale = 1.15 },
	boss_kernel = { archetype = "ossuary_sovereign", armor = Color3.fromRGB(186, 182, 170), cloth = Color3.fromRGB(32, 42, 56), trim = Color3.fromRGB(118, 134, 156), emissive = Color3.fromRGB(88, 224, 255), scale = 1.18 },
	boss_overlord = { archetype = "eclipse_overlord", armor = Color3.fromRGB(34, 28, 36), cloth = Color3.fromRGB(92, 18, 30), trim = Color3.fromRGB(212, 166, 88), emissive = Color3.fromRGB(255, 46, 78), scale = 1.24 },
	donate_chaos_boss = { archetype = "eclipse_overlord", armor = Color3.fromRGB(42, 24, 48), cloth = Color3.fromRGB(112, 20, 56), trim = Color3.fromRGB(238, 184, 88), emissive = Color3.fromRGB(255, 62, 132), scale = 1.14 },

	-- Stage 1 Milestone Bosses (Lv. 10 / 25 / 35 / 40 / 50)
	ms_s1_10 = { archetype = "briar_warden", armor = Color3.fromRGB(54, 62, 58), cloth = Color3.fromRGB(34, 58, 48), trim = Color3.fromRGB(142, 152, 148), emissive = Color3.fromRGB(118, 228, 178), scale = 0.86 },
	ms_s1_25 = { archetype = "briar_warden", armor = Color3.fromRGB(64, 52, 44), cloth = Color3.fromRGB(72, 34, 26), trim = Color3.fromRGB(188, 134, 72), emissive = Color3.fromRGB(255, 162, 68), scale = 0.98 },
	ms_s1_35 = { archetype = "archivist_inquisitor", armor = Color3.fromRGB(48, 62, 74), cloth = Color3.fromRGB(28, 52, 76), trim = Color3.fromRGB(174, 202, 224), emissive = Color3.fromRGB(114, 218, 255), scale = 1.04 },
	ms_s1_40 = { archetype = "briar_warden", armor = Color3.fromRGB(56, 30, 34), cloth = Color3.fromRGB(88, 22, 32), trim = Color3.fromRGB(196, 154, 114), emissive = Color3.fromRGB(255, 68, 92), scale = 1.12 },
	ms_s1_50 = { archetype = "eclipse_overlord", armor = Color3.fromRGB(38, 44, 38), cloth = Color3.fromRGB(78, 18, 28), trim = Color3.fromRGB(204, 168, 92), emissive = Color3.fromRGB(255, 52, 82), scale = 1.22 },

	-- Stage 2 Milestone Bosses
	ms_s2_10 = { archetype = "archivist_inquisitor", armor = Color3.fromRGB(72, 62, 50), cloth = Color3.fromRGB(88, 34, 38), trim = Color3.fromRGB(212, 174, 96), emissive = Color3.fromRGB(255, 208, 112), scale = 0.88 },
	ms_s2_25 = { archetype = "briar_warden", armor = Color3.fromRGB(112, 88, 58), cloth = Color3.fromRGB(74, 26, 34), trim = Color3.fromRGB(224, 184, 102), emissive = Color3.fromRGB(255, 174, 72), scale = 1.00 },
	ms_s2_35 = { archetype = "archivist_inquisitor", armor = Color3.fromRGB(54, 42, 68), cloth = Color3.fromRGB(68, 24, 76), trim = Color3.fromRGB(218, 182, 118), emissive = Color3.fromRGB(204, 114, 255), scale = 1.06 },
	ms_s2_40 = { archetype = "archivist_inquisitor", armor = Color3.fromRGB(52, 26, 34), cloth = Color3.fromRGB(122, 22, 38), trim = Color3.fromRGB(234, 186, 98), emissive = Color3.fromRGB(255, 68, 96), scale = 1.14 },
	ms_s2_50 = { archetype = "eclipse_overlord", armor = Color3.fromRGB(64, 44, 38), cloth = Color3.fromRGB(118, 22, 36), trim = Color3.fromRGB(242, 198, 104), emissive = Color3.fromRGB(255, 86, 82), scale = 1.22 },

	-- Stage 3 Milestone Bosses
	ms_s3_10 = { archetype = "ossuary_sovereign", armor = Color3.fromRGB(178, 174, 162), cloth = Color3.fromRGB(36, 52, 64), trim = Color3.fromRGB(128, 148, 164), emissive = Color3.fromRGB(102, 232, 244), scale = 0.88 },
	ms_s3_25 = { archetype = "ossuary_sovereign", armor = Color3.fromRGB(156, 164, 174), cloth = Color3.fromRGB(28, 44, 72), trim = Color3.fromRGB(142, 182, 212), emissive = Color3.fromRGB(82, 186, 255), scale = 1.00 },
	ms_s3_35 = { archetype = "briar_warden", armor = Color3.fromRGB(134, 138, 146), cloth = Color3.fromRGB(44, 46, 62), trim = Color3.fromRGB(186, 184, 172), emissive = Color3.fromRGB(148, 188, 255), scale = 1.08 },
	ms_s3_40 = { archetype = "ossuary_sovereign", armor = Color3.fromRGB(168, 152, 178), cloth = Color3.fromRGB(54, 26, 72), trim = Color3.fromRGB(194, 152, 228), emissive = Color3.fromRGB(196, 114, 255), scale = 1.14 },
	ms_s3_50 = { archetype = "ossuary_sovereign", armor = Color3.fromRGB(196, 178, 172), cloth = Color3.fromRGB(84, 18, 32), trim = Color3.fromRGB(218, 166, 112), emissive = Color3.fromRGB(255, 58, 96), scale = 1.24 },

	-- Stage 4 Milestone Bosses
	ms_s4_10 = { archetype = "briar_warden", armor = Color3.fromRGB(46, 38, 42), cloth = Color3.fromRGB(82, 28, 24), trim = Color3.fromRGB(184, 112, 74), emissive = Color3.fromRGB(255, 118, 72), scale = 0.90 },
	ms_s4_25 = { archetype = "eclipse_overlord", armor = Color3.fromRGB(52, 34, 38), cloth = Color3.fromRGB(108, 32, 24), trim = Color3.fromRGB(224, 158, 86), emissive = Color3.fromRGB(255, 134, 72), scale = 1.02 },
	ms_s4_35 = { archetype = "ossuary_sovereign", armor = Color3.fromRGB(154, 128, 132), cloth = Color3.fromRGB(98, 18, 34), trim = Color3.fromRGB(212, 154, 96), emissive = Color3.fromRGB(255, 56, 88), scale = 1.08 },
	ms_s4_40 = { archetype = "eclipse_overlord", armor = Color3.fromRGB(36, 24, 48), cloth = Color3.fromRGB(78, 18, 68), trim = Color3.fromRGB(212, 156, 232), emissive = Color3.fromRGB(208, 68, 255), scale = 1.16 },
	ms_s4_50 = { archetype = "eclipse_overlord", armor = Color3.fromRGB(28, 18, 24), cloth = Color3.fromRGB(118, 12, 26), trim = Color3.fromRGB(238, 182, 92), emissive = Color3.fromRGB(255, 34, 62), scale = 1.26 },
}

local rootFolder: Folder? = nil
local breakablesFolder: Folder? = nil
local activeBosses: { [any]: BossRig } = {}
local activeBreakables: { [any]: BreakableRig } = {}
local moveParts: { BasePart } = {}
local moveCFs: { CFrame } = {}

local function getSpec(bossId: string): BossVisualSpec
	return BOSS_SPECS[bossId] or BOSS_SPECS.boss_ent
end

local function makePart(parent: Instance, className: "Part" | "WedgePart", size: Vector3, color: Color3, mat: Enum.Material, tr: number?, shape: Enum.PartType?): BasePart
	local p: BasePart
	if className == "WedgePart" then
		p = Instance.new("WedgePart")
	else
		local bp = Instance.new("Part")
		if shape then bp.Shape = shape end
		p = bp
	end
	p.Size = size
	p.Color = color
	p.Material = mat
	p.Transparency = tr or 0
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = (mat ~= Enum.Material.Neon and (tr or 0) < 0.35)
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = HIDE_CF
	p.Parent = parent
	return p
end

local function buildBossRig(uid: any, bossId: string): BossRig
	local spec = getSpec(bossId)
	local s = spec.scale
	local model = Instance.new("Model")
	model.Name = "Boss3D_" .. bossId .. "_" .. tostring(uid)
	model.Parent = rootFolder

	local parts: { PartOffset } = {}
	local function add(className: "Part" | "WedgePart", size: Vector3, cf: CFrame, col: Color3, mat: Enum.Material, group: string, isEmis: boolean?, shape: Enum.PartType?, tr: number?)
		local p = makePart(model, className, size * s, col, mat, tr, shape)
		local scaledPos = cf.Position * s
		local scaledCF = CFrame.new(scaledPos) * (cf - cf.Position)
		table.insert(parts, {
			part = p,
			localCF = scaledCF,
			group = group,
			origColor = col,
			origMat = mat,
			isEmissive = isEmis == true,
		})
		return p
	end

	local armCol = spec.armor
	local darkMetal = armCol:Lerp(Color3.fromRGB(16, 18, 24), 0.45)
	local clothCol = spec.cloth
	local trimCol = spec.trim
	local emisCol = spec.emissive
	local hoverH = 0.0

	if spec.archetype == "briar_warden" then
		-- Towering Armored Briar Executioner / Horned Forest Knight
		add("Part", Vector3.new(1.05, 3.0, 1.05), CFrame.new(-0.92, 1.5, 0), darkMetal, Enum.Material.Metal, "leftLeg")
		add("Part", Vector3.new(1.05, 3.0, 1.05), CFrame.new(0.92, 1.5, 0), darkMetal, Enum.Material.Metal, "rightLeg")
		add("Part", Vector3.new(1.22, 0.72, 1.48), CFrame.new(-0.92, 0.36, -0.18), armCol, Enum.Material.Metal, "leftLeg")
		add("Part", Vector3.new(1.22, 0.72, 1.48), CFrame.new(0.92, 0.36, -0.18), armCol, Enum.Material.Metal, "rightLeg")

		-- Heavy armored torso & runic core slit
		add("Part", Vector3.new(3.15, 3.45, 2.05), CFrame.new(0, 4.75, 0), armCol, Enum.Material.Metal, "body")
		add("Part", Vector3.new(3.32, 0.42, 2.18), CFrame.new(0, 3.25, 0), trimCol, Enum.Material.Metal, "body")
		add("Part", Vector3.new(0.45, 2.05, 2.16), CFrame.new(0, 4.95, 0), emisCol, Enum.Material.Neon, "body", true)
		-- Spiked massive pauldrons
		add("Part", Vector3.new(1.65, 1.35, 2.15), CFrame.new(-2.12, 6.02, 0) * CFrame.Angles(0, 0, math.rad(16)), darkMetal, Enum.Material.Metal, "body")
		add("Part", Vector3.new(1.65, 1.35, 2.15), CFrame.new(2.12, 6.02, 0) * CFrame.Angles(0, 0, math.rad(-16)), darkMetal, Enum.Material.Metal, "body")
		add("WedgePart", Vector3.new(0.55, 1.45, 0.75), CFrame.new(-2.65, 6.85, 0) * CFrame.Angles(0, 0, math.rad(28)), trimCol, Enum.Material.Metal, "body")
		add("WedgePart", Vector3.new(0.55, 1.45, 0.75), CFrame.new(2.65, 6.85, 0) * CFrame.Angles(0, 0, math.rad(-28)), trimCol, Enum.Material.Metal, "body")
		-- Flowing 3-tail dark gothic cape
		add("WedgePart", Vector3.new(2.6, 4.4, 0.65), CFrame.new(0, 3.7, 1.32) * CFrame.Angles(math.rad(-14), 0, 0), clothCol, Enum.Material.Fabric, "body")
		add("WedgePart", Vector3.new(1.15, 3.8, 0.55), CFrame.new(-1.25, 3.3, 1.24) * CFrame.Angles(math.rad(-18), 0, math.rad(10)), clothCol, Enum.Material.Fabric, "body")
		add("WedgePart", Vector3.new(1.15, 3.8, 0.55), CFrame.new(1.25, 3.3, 1.24) * CFrame.Angles(math.rad(-18), 0, math.rad(-10)), clothCol, Enum.Material.Fabric, "body")

		-- Horned Antler Executioner Helm + Blazing Eyes
		add("Part", Vector3.new(1.68, 1.85, 1.68), CFrame.new(0, 7.38, -0.05), darkMetal, Enum.Material.Metal, "head")
		add("Part", Vector3.new(1.18, 0.30, 0.25), CFrame.new(0, 7.45, -0.84), emisCol, Enum.Material.Neon, "head", true)
		add("WedgePart", Vector3.new(0.36, 2.35, 0.42), CFrame.new(-1.12, 8.85, 0.08) * CFrame.Angles(math.rad(-10), 0, math.rad(24)), trimCol, Enum.Material.Wood, "head")
		add("WedgePart", Vector3.new(0.36, 2.35, 0.42), CFrame.new(1.12, 8.85, 0.08) * CFrame.Angles(math.rad(-10), 0, math.rad(-24)), trimCol, Enum.Material.Wood, "head")
		add("WedgePart", Vector3.new(0.24, 1.15, 0.28), CFrame.new(-1.68, 9.45, -0.08) * CFrame.Angles(0, 0, math.rad(48)), trimCol, Enum.Material.Wood, "head")
		add("WedgePart", Vector3.new(0.24, 1.15, 0.28), CFrame.new(1.68, 9.45, -0.08) * CFrame.Angles(0, 0, math.rad(-48)), trimCol, Enum.Material.Wood, "head")

		-- Left armored arm
		add("Part", Vector3.new(0.95, 2.85, 0.95), CFrame.new(-2.22, 4.35, -0.15) * CFrame.Angles(math.rad(-12), 0, math.rad(8)), armCol, Enum.Material.Metal, "leftArm")
		-- Right arm + Colossal Briar Great-Cleaver
		add("Part", Vector3.new(0.98, 2.85, 0.98), CFrame.new(2.25, 4.55, -0.32) * CFrame.Angles(math.rad(-26), 0, math.rad(-8)), armCol, Enum.Material.Metal, "weapon")
		add("Part", Vector3.new(0.34, 7.6, 0.34), CFrame.new(2.45, 5.2, -1.65) * CFrame.Angles(math.rad(-22), 0, 0), darkMetal, Enum.Material.Metal, "weapon")
		add("WedgePart", Vector3.new(0.24, 3.6, 1.78), CFrame.new(2.45, 8.15, -2.95) * CFrame.Angles(math.rad(-22), 0, 0), armCol:Lerp(Color3.fromRGB(165, 172, 182), 0.35), Enum.Material.Metal, "weapon")
		add("Part", Vector3.new(0.14, 3.2, 0.16), CFrame.new(2.45, 8.05, -3.72) * CFrame.Angles(math.rad(-22), 0, 0), emisCol, Enum.Material.Neon, "weapon", true)

	elseif spec.archetype == "archivist_inquisitor" then
		-- Hovering Cathedral High-Inquisitor with Spinning Solar Halo & Orbiting Grimoires
		hoverH = 1.35
		add("Part", Vector3.new(2.85, 4.95, 2.25), CFrame.new(0, 3.25, 0), clothCol, Enum.Material.Fabric, "body")
		add("WedgePart", Vector3.new(3.15, 2.6, 1.45), CFrame.new(0, 1.55, 0.85) * CFrame.Angles(math.rad(-14), 0, 0), clothCol, Enum.Material.Fabric, "body")
		add("Part", Vector3.new(0.68, 4.55, 2.34), CFrame.new(0, 3.45, 0), trimCol, Enum.Material.Metal, "body")
		add("Part", Vector3.new(3.25, 0.72, 2.35), CFrame.new(0, 5.65, 0), armCol, Enum.Material.Metal, "body")

		-- Hooded Head + Towering Gilded Cathedral Mitre Crown
		add("Part", Vector3.new(1.52, 1.65, 1.52), CFrame.new(0, 6.75, -0.06), Color3.fromRGB(16, 14, 20), Enum.Material.Fabric, "head")
		add("Part", Vector3.new(0.88, 0.26, 0.22), CFrame.new(0, 6.82, -0.78), emisCol, Enum.Material.Neon, "head", true)
		add("WedgePart", Vector3.new(1.38, 2.25, 1.32), CFrame.new(0, 8.45, -0.02), trimCol, Enum.Material.Metal, "head")
		add("Part", Vector3.new(0.24, 1.35, 0.24), CFrame.new(0, 9.75, -0.02), emisCol, Enum.Material.Neon, "head", true)

		-- Spinning Solar Astrolabe Halo behind shoulders
		for i = 1, 8 do
			local ang = (math.pi * 2 / 8) * i
			add("Part", Vector3.new(0.32, 1.25, 0.18), CFrame.new(math.cos(ang) * 2.55, 6.95 + math.sin(ang) * 2.55, 1.35) * CFrame.Angles(0, 0, ang - math.pi * 0.5), trimCol, Enum.Material.Metal, "halo")
		end
		add("Part", Vector3.new(0.22, 4.4, 0.18), CFrame.new(0, 6.95, 1.35), emisCol, Enum.Material.Neon, "halo", true)
		add("Part", Vector3.new(4.4, 0.22, 0.18), CFrame.new(0, 6.95, 1.35), emisCol, Enum.Material.Neon, "halo", true)

		-- Left arm + Towering Gilded Cathedral Crozier
		add("Part", Vector3.new(0.82, 2.55, 0.82), CFrame.new(-1.95, 4.45, -0.35) * CFrame.Angles(math.rad(-20), 0, math.rad(12)), clothCol, Enum.Material.Fabric, "leftArm")
		add("Part", Vector3.new(0.85, 2.55, 0.85), CFrame.new(1.95, 4.55, -0.45) * CFrame.Angles(math.rad(-28), 0, math.rad(-10)), clothCol, Enum.Material.Fabric, "weapon")
		add("Part", Vector3.new(0.26, 8.2, 0.26), CFrame.new(2.22, 5.2, -1.42) * CFrame.Angles(math.rad(-14), 0, 0), trimCol, Enum.Material.Metal, "weapon")
		add("Part", Vector3.new(1.45, 1.45, 0.35), CFrame.new(2.22, 9.25, -2.35) * CFrame.Angles(math.rad(-14), 0, math.rad(45)), trimCol, Enum.Material.Metal, "weapon")
		add("Part", Vector3.new(0.75, 0.75, 0.45), CFrame.new(2.22, 9.25, -2.35), emisCol, Enum.Material.Neon, "weapon", true, Enum.PartType.Ball)

		-- 3 Orbiting Chained Forbidden Grimoires
		for oi = 1, 3 do
			local grp = "orbit" .. tostring(oi)
			add("Part", Vector3.new(1.05, 1.38, 0.32), CFrame.new(0, 4.8, 0), clothCol, Enum.Material.Leather, grp)
			add("Part", Vector3.new(0.72, 0.96, 0.38), CFrame.new(0, 4.8, 0), emisCol, Enum.Material.Neon, grp, true)
		end

	elseif spec.archetype == "ossuary_sovereign" then
		-- Colossal Skeletal Bone-Lord / Lich Titan with Bone Great-Scythe
		hoverH = 0.45
		add("Part", Vector3.new(0.78, 3.1, 0.78), CFrame.new(-0.88, 1.55, 0), armCol, Enum.Material.SmoothPlastic, "leftLeg")
		add("Part", Vector3.new(0.78, 3.1, 0.78), CFrame.new(0.88, 1.55, 0), armCol, Enum.Material.SmoothPlastic, "rightLeg")
		add("Part", Vector3.new(2.25, 0.95, 1.55), CFrame.new(0, 3.25, 0), armCol, Enum.Material.SmoothPlastic, "body")
		-- Spine & Blazing Spectral Core inside Ribcage
		add("Part", Vector3.new(0.82, 3.35, 0.82), CFrame.new(0, 5.05, 0.25), armCol, Enum.Material.SmoothPlastic, "body")
		add("Part", Vector3.new(1.38, 1.85, 1.15), CFrame.new(0, 5.15, -0.05), emisCol, Enum.Material.Neon, "body", true, Enum.PartType.Ball)
		for ri = 0, 2 do
			local ry = 4.35 + ri * 0.72
			add("Part", Vector3.new(2.85 - ri * 0.14, 0.32, 1.82), CFrame.new(0, ry, -0.05), armCol, Enum.Material.SmoothPlastic, "body")
		end
		-- Twin Shoulder Skull-Cages & Shroud
		add("Part", Vector3.new(1.45, 1.45, 1.55), CFrame.new(-2.15, 6.35, 0), darkMetal, Enum.Material.Metal, "body")
		add("Part", Vector3.new(1.45, 1.45, 1.55), CFrame.new(2.15, 6.35, 0), darkMetal, Enum.Material.Metal, "body")
		add("Part", Vector3.new(0.65, 0.65, 0.65), CFrame.new(-2.15, 6.55, -0.35), emisCol, Enum.Material.Neon, "body", true, Enum.PartType.Ball)
		add("Part", Vector3.new(0.65, 0.65, 0.65), CFrame.new(2.15, 6.55, -0.35), emisCol, Enum.Material.Neon, "body", true, Enum.PartType.Ball)
		add("WedgePart", Vector3.new(2.65, 4.95, 0.65), CFrame.new(0, 3.65, 1.25) * CFrame.Angles(math.rad(-12), 0, 0), clothCol, Enum.Material.Fabric, "body")

		-- Crowned Lich Skull
		add("Part", Vector3.new(1.58, 1.72, 1.62), CFrame.new(0, 7.65, -0.10), armCol, Enum.Material.SmoothPlastic, "head")
		add("Part", Vector3.new(0.36, 0.34, 0.28), CFrame.new(-0.36, 7.75, -0.86), emisCol, Enum.Material.Neon, "head", true)
		add("Part", Vector3.new(0.36, 0.34, 0.28), CFrame.new(0.36, 7.75, -0.86), emisCol, Enum.Material.Neon, "head", true)
		for ci = -2, 2 do
			add("WedgePart", Vector3.new(0.24, 1.25 + (2 - math.abs(ci)) * 0.28, 0.26), CFrame.new(ci * 0.34, 8.95, -0.10), trimCol, Enum.Material.Metal, "head")
		end

		-- Arms & Colossal Runed Bone Great-Scythe
		add("Part", Vector3.new(0.75, 2.95, 0.75), CFrame.new(-2.15, 4.45, -0.25) * CFrame.Angles(math.rad(-14), 0, math.rad(10)), armCol, Enum.Material.SmoothPlastic, "leftArm")
		add("Part", Vector3.new(0.78, 2.95, 0.78), CFrame.new(2.15, 4.65, -0.35) * CFrame.Angles(math.rad(-25), 0, math.rad(-10)), armCol, Enum.Material.SmoothPlastic, "weapon")
		add("Part", Vector3.new(0.28, 8.8, 0.28), CFrame.new(2.42, 5.45, -1.55) * CFrame.Angles(math.rad(-18), 0, 0), darkMetal, Enum.Material.Metal, "weapon")
		add("WedgePart", Vector3.new(0.22, 1.25, 4.55), CFrame.new(2.42, 9.25, -4.15) * CFrame.Angles(math.rad(-8), 0, 0), armCol, Enum.Material.SmoothPlastic, "weapon")
		add("Part", Vector3.new(0.14, 0.22, 4.35), CFrame.new(2.42, 8.65, -4.15) * CFrame.Angles(math.rad(-8), 0, 0), emisCol, Enum.Material.Neon, "weapon", true)

	else
		-- eclipse_overlord: Winged Fallen Blood-Seraph / Obsidian Archlord with 6 Sculpted Wings + Eclipse Corona
		hoverH = 1.65
		add("Part", Vector3.new(0.95, 3.15, 0.95), CFrame.new(-0.82, 1.75, 0.15) * CFrame.Angles(math.rad(10), 0, 0), darkMetal, Enum.Material.Metal, "leftLeg")
		add("Part", Vector3.new(0.95, 3.15, 0.95), CFrame.new(0.82, 1.75, 0.15) * CFrame.Angles(math.rad(10), 0, 0), darkMetal, Enum.Material.Metal, "rightLeg")
		add("Part", Vector3.new(3.05, 3.65, 1.95), CFrame.new(0, 4.95, 0), armCol, Enum.Material.Metal, "body")
		add("Part", Vector3.new(0.55, 2.35, 2.08), CFrame.new(0, 5.15, 0), emisCol, Enum.Material.Neon, "body", true)
		add("WedgePart", Vector3.new(2.75, 4.5, 0.72), CFrame.new(0, 3.45, 1.25) * CFrame.Angles(math.rad(-14), 0, 0), clothCol, Enum.Material.Fabric, "body")
		add("Part", Vector3.new(1.55, 1.25, 1.95), CFrame.new(-2.05, 6.25, 0) * CFrame.Angles(0, 0, math.rad(18)), trimCol, Enum.Material.Metal, "body")
		add("Part", Vector3.new(1.55, 1.25, 1.95), CFrame.new(2.05, 6.25, 0) * CFrame.Angles(0, 0, math.rad(-18)), trimCol, Enum.Material.Metal, "body")

		-- Horned Obsidian Helm + Blazing Visor
		add("Part", Vector3.new(1.58, 1.78, 1.58), CFrame.new(0, 7.62, -0.04), darkMetal, Enum.Material.Metal, "head")
		add("Part", Vector3.new(1.12, 0.30, 0.24), CFrame.new(0, 7.68, -0.80), emisCol, Enum.Material.Neon, "head", true)
		add("WedgePart", Vector3.new(0.32, 2.15, 0.36), CFrame.new(-0.98, 9.05, 0.04) * CFrame.Angles(0, 0, math.rad(18)), trimCol, Enum.Material.Metal, "head")
		add("WedgePart", Vector3.new(0.32, 2.15, 0.36), CFrame.new(0.98, 9.05, 0.04) * CFrame.Angles(0, 0, math.rad(-18)), trimCol, Enum.Material.Metal, "head")

		-- Rotating Black-Gold Eclipse Corona behind head
		for i = 1, 10 do
			local ang = (math.pi * 2 / 10) * i
			add("Part", Vector3.new(0.28, 0.92, 0.16), CFrame.new(math.cos(ang) * 2.85, 7.65 + math.sin(ang) * 2.85, 1.45) * CFrame.Angles(0, 0, ang - math.pi * 0.5), if i % 2 == 0 then emisCol else trimCol, if i % 2 == 0 then Enum.Material.Neon else Enum.Material.Metal, "halo", i % 2 == 0)
		end

		-- 6 Colossal Sculpted Obsidian & Crimson Wings (3 left, 3 right)
		local wingSpecs = {
			{ y = 6.95, len = 5.4, h = 1.45, angZ = 22 },
			{ y = 5.65, len = 4.6, h = 1.25, angZ = 4 },
			{ y = 4.45, len = 3.7, h = 1.05, angZ = -16 },
		}
		for _, ws in ipairs(wingSpecs) do
			add("WedgePart", Vector3.new(ws.len, ws.h, 0.26), CFrame.new(-ws.len * 0.5 - 1.15, ws.y, 1.28) * CFrame.Angles(0, math.rad(-16), math.rad(ws.angZ)), darkMetal, Enum.Material.Metal, "wingL")
			add("Part", Vector3.new(ws.len * 0.84, 0.16, 0.16), CFrame.new(-ws.len * 0.5 - 1.15, ws.y + ws.h * 0.34, 1.24) * CFrame.Angles(0, math.rad(-16), math.rad(ws.angZ)), emisCol, Enum.Material.Neon, "wingL", true)
			add("WedgePart", Vector3.new(ws.len, ws.h, 0.26), CFrame.new(ws.len * 0.5 + 1.15, ws.y, 1.28) * CFrame.Angles(0, math.rad(16), math.rad(-ws.angZ)), darkMetal, Enum.Material.Metal, "wingR")
			add("Part", Vector3.new(ws.len * 0.84, 0.16, 0.16), CFrame.new(ws.len * 0.5 + 1.15, ws.y + ws.h * 0.34, 1.24) * CFrame.Angles(0, math.rad(16), math.rad(-ws.angZ)), emisCol, Enum.Material.Neon, "wingR", true)
		end

		-- Left arm + Colossal Blazing Eclipse Greatsword
		add("Part", Vector3.new(0.88, 2.85, 0.88), CFrame.new(-2.12, 4.55, -0.25) * CFrame.Angles(math.rad(-14), 0, math.rad(12)), armCol, Enum.Material.Metal, "leftArm")
		add("Part", Vector3.new(0.92, 2.85, 0.92), CFrame.new(2.15, 4.75, -0.35) * CFrame.Angles(math.rad(-28), 0, math.rad(-10)), armCol, Enum.Material.Metal, "weapon")
		add("Part", Vector3.new(2.25, 0.36, 0.42), CFrame.new(2.45, 5.15, -1.65) * CFrame.Angles(math.rad(-20), 0, 0), trimCol, Enum.Material.Metal, "weapon")
		add("WedgePart", Vector3.new(0.26, 6.85, 1.18), CFrame.new(2.45, 8.65, -2.85) * CFrame.Angles(math.rad(-20), 0, 0), darkMetal, Enum.Material.Metal, "weapon")
		add("Part", Vector3.new(0.16, 6.45, 0.28), CFrame.new(2.45, 8.65, -3.15) * CFrame.Angles(math.rad(-20), 0, 0), emisCol, Enum.Material.Neon, "weapon", true)
	end

	-- Ground Contact Shadow
	local sh = makePart(model, "Part", Vector3.new(6.8 * s, 0.06, 5.2 * s), Color3.fromRGB(6, 7, 10), Enum.Material.SmoothPlastic, 0.42, Enum.PartType.Cylinder)
	sh.CastShadow = false

	-- Glowing Rotating Underfoot Boss Sigil Ring
	local sigPart = makePart(model, "Part", Vector3.new(10.5 * s, 0.05, 10.5 * s), emisCol, Enum.Material.SmoothPlastic, 1)
	sigPart.CastShadow = false
	local sg = Instance.new("SurfaceGui")
	sg.Adornee = sigPart
	sg.Face = Enum.NormalId.Top
	sg.LightInfluence = 0
	sg.Brightness = 1.65
	sg.ZOffset = 0.09
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(160, 160)
	sg.Parent = sigPart

	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(0.88, 0.88)
	ring.BackgroundColor3 = emisCol
	ring.BackgroundTransparency = 0.90
	ring.BorderSizePixel = 0
	ring.Parent = sg
	local rc = Instance.new("UICorner")
	rc.CornerRadius = UDim.new(1, 0)
	rc.Parent = ring
	local rs = Instance.new("UIStroke")
	rs.Color = emisCol
	rs.Thickness = 5
	rs.Transparency = 0.16
	rs.Parent = ring

	local inner = Instance.new("Frame")
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	inner.Position = UDim2.fromScale(0.5, 0.5)
	inner.Size = UDim2.fromScale(0.64, 0.64)
	inner.BackgroundTransparency = 1
	inner.BorderSizePixel = 0
	inner.Rotation = 45
	inner.Parent = sg
	local is = Instance.new("UIStroke")
	is.Color = emisCol
	is.Thickness = 2.5
	is.Transparency = 0.35
	is.Parent = inner

	return {
		uid = uid,
		bossId = bossId,
		archetype = spec.archetype,
		model = model,
		parts = parts,
		shadowPart = sh,
		sigilPart = sigPart,
		sigilStroke = rs,
		sigilInner = inner,
		hoverHeight = hoverH * s,
		scaleMul = s,
		emissiveBase = emisCol,
		flashTimer = 0,
		flashColor = Color3.new(1, 1, 1),
		phase2Applied = false,
		lastX = 0,
		lastZ = 0,
		walkPhase = 0,
		facingAngle = 0,
	}
end

local function buildBreakableRig(uid: any, kind: string): BreakableRig
	local model = Instance.new("Model")
	model.Name = "Break3D_" .. kind .. "_" .. tostring(uid)
	model.Parent = breakablesFolder

	local parts: { { part: BasePart, localCF: CFrame } } = {}
	local flamePart: BasePart? = nil
	local function addB(cls: "Part" | "WedgePart", sz: Vector3, cf: CFrame, col: Color3, mat: Enum.Material, shape: Enum.PartType?)
		local p = makePart(model, cls, sz, col, mat, 0, shape)
		table.insert(parts, { part = p, localCF = cf })
		return p
	end

	if kind == "bookshelf" then
		-- Gilded Gothic Reliquary Tome Pedestal
		addB("Part", Vector3.new(2.2, 0.42, 1.6), CFrame.new(0, 0.21, 0), Color3.fromRGB(54, 42, 34), Enum.Material.WoodPlanks)
		addB("Part", Vector3.new(1.75, 2.35, 1.15), CFrame.new(0, 1.55, 0), Color3.fromRGB(72, 46, 32), Enum.Material.WoodPlanks)
		addB("Part", Vector3.new(1.92, 0.24, 1.32), CFrame.new(0, 2.80, 0), Color3.fromRGB(198, 162, 86), Enum.Material.Metal)
		addB("Part", Vector3.new(0.42, 0.72, 0.78), CFrame.new(-0.46, 1.65, -0.25), Color3.fromRGB(132, 36, 46), Enum.Material.Leather)
		addB("Part", Vector3.new(0.42, 0.68, 0.78), CFrame.new(0.05, 1.62, -0.25), Color3.fromRGB(48, 86, 118), Enum.Material.Leather)
		flamePart = addB("Part", Vector3.new(0.36, 0.52, 0.36), CFrame.new(0, 3.22, 0), Color3.fromRGB(255, 206, 98), Enum.Material.Neon, Enum.PartType.Ball)
	elseif kind == "pillar" then
		-- Cracked Gothic Relic Urn / Bone Obelisk
		addB("Part", Vector3.new(2.1, 0.55, 2.1), CFrame.new(0, 0.28, 0), Color3.fromRGB(68, 72, 82), Enum.Material.Slate)
		addB("Part", Vector3.new(1.35, 2.65, 1.35), CFrame.new(0, 1.85, 0), Color3.fromRGB(98, 102, 114), Enum.Material.Slate)
		addB("Part", Vector3.new(1.68, 0.35, 1.68), CFrame.new(0, 3.28, 0), Color3.fromRGB(168, 164, 152), Enum.Material.Slate)
		flamePart = addB("Part", Vector3.new(0.62, 0.62, 0.62), CFrame.new(0, 3.85, 0) * CFrame.Angles(0, math.rad(45), math.rad(45)), Color3.fromRGB(118, 224, 255), Enum.Material.Neon)
	else
		-- "torch" (Default): Sculpted Forged-Iron Gothic Fire-Urn / Brazier
		addB("Part", Vector3.new(1.85, 0.42, 1.85), CFrame.new(0, 0.21, 0), Color3.fromRGB(58, 62, 72), Enum.Material.Slate)
		addB("Part", Vector3.new(0.62, 1.85, 0.62), CFrame.new(0, 1.25, 0), Color3.fromRGB(44, 48, 56), Enum.Material.Metal)
		addB("Part", Vector3.new(1.68, 0.62, 1.68), CFrame.new(0, 2.38, 0), Color3.fromRGB(54, 56, 64), Enum.Material.Metal)
		addB("Part", Vector3.new(1.84, 0.22, 1.84), CFrame.new(0, 2.68, 0), Color3.fromRGB(172, 134, 72), Enum.Material.Metal)
		flamePart = addB("Part", Vector3.new(0.95, 1.05, 0.95), CFrame.new(0, 3.05, 0), Color3.fromRGB(255, 174, 68), Enum.Material.Neon, Enum.PartType.Ball)
	end

	return {
		uid = uid,
		kind = kind,
		model = model,
		parts = parts,
		flamePart = flamePart,
		baseX = 0,
		baseZ = 0,
		lift = 0,
	}
end

function BossModels3D.init(actorsFolder: Folder)
	if rootFolder then rootFolder:Destroy() end
	if breakablesFolder then breakablesFolder:Destroy() end
	table.clear(activeBosses)
	table.clear(activeBreakables)

	local rf = Instance.new("Folder")
	rf.Name = "BossModels3D"
	rf.Parent = actorsFolder
	rootFolder = rf

	local bf = Instance.new("Folder")
	bf.Name = "Breakables3D"
	bf.Parent = actorsFolder
	breakablesFolder = bf
end

function BossModels3D.triggerFlash(uid: any, duration: number, col: Color3?)
	local rig = activeBosses[uid]
	if not rig then return end
	rig.flashTimer = math.max(rig.flashTimer, duration or 0.09)
	rig.flashColor = col or Color3.new(1, 1, 1)
end

function BossModels3D.releaseBoss(uid: any)
	local rig = activeBosses[uid]
	if rig then
		rig.model:Destroy()
		activeBosses[uid] = nil
	end
end

function BossModels3D.clearAll()
	for uid, rig in pairs(activeBosses) do
		rig.model:Destroy()
		activeBosses[uid] = nil
	end
	for uid, br in pairs(activeBreakables) do
		br.model:Destroy()
		activeBreakables[uid] = nil
	end
end

function BossModels3D.beginFrame()
	table.clear(moveParts)
	table.clear(moveCFs)
end

local function pushCF(p: BasePart, cf: CFrame)
	local n = #moveParts + 1
	moveParts[n] = p
	moveCFs[n] = cf
end

function BossModels3D.stepBoss(uid: any, bossId: string, wx: number, wz: number, facing: number, hpRatio: number, windup: number, stageId: string, arenaOriginX: number, dt: number, animClock: number)
	if not rootFolder then return end
	local rig = activeBosses[uid]
	if not rig or rig.bossId ~= bossId then
		if rig then rig.model:Destroy() end
		rig = buildBossRig(uid, bossId)
		rig.lastX = wx
		rig.lastZ = wz
		activeBosses[uid] = rig
	end

	local dx = wx - rig.lastX
	local dz = wz - rig.lastZ
	local moved = math.sqrt(dx * dx + dz * dz)
	rig.lastX = wx
	rig.lastZ = wz
	if moved > 0.01 then
		rig.walkPhase += math.min(0.6, moved * 0.45)
	end

	-- Face toward the 2.5D south-tilted camera (+Z) so blazing eyes, armored chests & colossal weapons stay in full view!
	local targetYaw = if facing >= 0 then math.pi * 0.72 else -math.pi * 0.72
	rig.facingAngle += (targetYaw - rig.facingAngle) * math.min(1, dt * 10)

	local isPhase2 = (hpRatio <= 50)
	local isWindup = (windup == 1)
	local flashing = rig.flashTimer > 0
	if rig.flashTimer > 0 then
		rig.flashTimer = math.max(0, rig.flashTimer - dt)
	end

	local bridgeLift = BridgeRegistry.GetBridgeLiftXY(wx - arenaOriginX, wz, stageId)
	local hoverBob = if rig.hoverHeight > 0.1 then (rig.hoverHeight + math.sin(animClock * 2.6 + rig.scaleMul) * 0.42) else math.abs(math.sin(rig.walkPhase)) * 0.24
	local rootCF = CFrame.new(wx, 0.22 + bridgeLift + hoverBob, wz) * CFrame.Angles(0, rig.facingAngle, math.sin(rig.walkPhase) * 0.045)

	-- Ground shadow & rotating underfoot Boss Sigil
	pushCF(rig.shadowPart, CFrame.new(wx, 0.26 + bridgeLift, wz) * CFrame.Angles(0, 0, math.pi * 0.5))
	pushCF(rig.sigilPart, CFrame.new(wx, 0.28 + bridgeLift, wz) * CFrame.Angles(0, animClock * (if isPhase2 then 1.35 else 0.55), 0) * FLAT_ROT)

	local sigCol = if isWindup then Color3.fromRGB(255, 224, 128) elseif isPhase2 then PHASE2_CRIMSON else rig.emissiveBase
	if rig.sigilStroke.Color ~= sigCol then
		rig.sigilStroke.Color = sigCol
		local innerS = rig.sigilInner:FindFirstChildOfClass("UIStroke")
		if innerS then innerS.Color = sigCol end
	end

	-- Articulated sub-group offsets
	local stride = math.sin(rig.walkPhase) * 0.42
	local windupSwing = if isWindup then (math.rad(-72) + math.sin(animClock * 18) * 0.14) else (math.sin(animClock * 2.2) * 0.10 - stride * 0.35)
	local wingFlap = math.sin(animClock * (if isPhase2 then 4.6 else 2.8)) * 0.26
	local haloSpin = CFrame.new(0, 7.2 * rig.scaleMul, 1.35 * rig.scaleMul) * CFrame.Angles(0, 0, animClock * (if isPhase2 then 2.4 else 1.1)) * CFrame.new(0, -7.2 * rig.scaleMul, -1.35 * rig.scaleMul)

	for i = 1, #rig.parts do
		local po = rig.parts[i]
		local gCF = rootCF
		local g = po.group
		if g == "leftLeg" then
			gCF = rootCF * CFrame.new(0, 0, stride * 0.55) * CFrame.Angles(stride * 0.45, 0, 0)
		elseif g == "rightLeg" then
			gCF = rootCF * CFrame.new(0, 0, -stride * 0.55) * CFrame.Angles(-stride * 0.45, 0, 0)
		elseif g == "weapon" then
			local pivotY = 5.4 * rig.scaleMul
			gCF = rootCF * CFrame.new(0, pivotY, 0) * CFrame.Angles(windupSwing, 0, 0) * CFrame.new(0, -pivotY, 0)
		elseif g == "leftArm" then
			local pivotY = 5.2 * rig.scaleMul
			gCF = rootCF * CFrame.new(0, pivotY, 0) * CFrame.Angles(-stride * 0.35, 0, 0) * CFrame.new(0, -pivotY, 0)
		elseif g == "wingL" then
			gCF = rootCF * CFrame.Angles(0, wingFlap, wingFlap * 0.35)
		elseif g == "wingR" then
			gCF = rootCF * CFrame.Angles(0, -wingFlap, -wingFlap * 0.35)
		elseif g == "halo" then
			gCF = rootCF * haloSpin
		elseif g == "orbit1" or g == "orbit2" or g == "orbit3" then
			local idx = if g == "orbit1" then 1 elseif g == "orbit2" then 2 else 3
			local oAng = animClock * 1.9 + idx * (math.pi * 2 / 3)
			local r = 3.8 * rig.scaleMul
			gCF = CFrame.new(wx + math.cos(oAng) * r, 0.3 + bridgeLift + hoverBob + math.sin(animClock * 3.1 + idx) * 0.45, wz + math.sin(oAng) * r) * CFrame.Angles(0, -oAng, 0)
		end

		pushCF(po.part, gCF * po.localCF)

		-- Hit flash or Phase-2 Blood Moon emissive flare
		if flashing then
			po.part.Color = rig.flashColor
		elseif po.isEmissive then
			po.part.Color = if isWindup then Color3.fromRGB(255, 242, 184) elseif isPhase2 then PHASE2_CRIMSON else po.origColor
		elseif po.part.Color ~= po.origColor then
			po.part.Color = po.origColor
		end
	end
end

function BossModels3D.syncBreakables(breakablesSnap: { any }?, arenaOriginX: number, focusX: number, focusZ: number, stageId: string, animClock: number)
	if not breakablesFolder then return end
	local seen: { [any]: boolean } = {}
	if breakablesSnap then
		for _, br in ipairs(breakablesSnap) do
			local uid = br[1] or br.uid
			local kind = tostring(br[2] or br.asciiId or "torch")
			local lx = tonumber(br[3] or br.x) or 0
			local lz = tonumber(br[4] or br.z) or 0
			local wx = arenaOriginX + lx
			if math.abs(wx - focusX) <= 68 and math.abs(lz - focusZ) <= 56 then
				seen[uid] = true
				local rig = activeBreakables[uid]
				if not rig or rig.kind ~= kind then
					if rig then rig.model:Destroy() end
					rig = buildBreakableRig(uid, kind)
					rig.baseX = wx
					rig.baseZ = lz
					rig.lift = BridgeRegistry.GetBridgeLiftXY(lx, lz, stageId)
					activeBreakables[uid] = rig
				end
				local baseCF = CFrame.new(wx, 0.22 + rig.lift, lz)
				for i = 1, #rig.parts do
					local entry = rig.parts[i]
					if entry.part == rig.flamePart then
						local bob = math.sin(animClock * 5.2 + lx) * 0.10
						pushCF(entry.part, baseCF * entry.localCF * CFrame.new(0, bob, 0) * CFrame.Angles(0, animClock * 2.2, 0))
					else
						pushCF(entry.part, baseCF * entry.localCF)
					end
				end
			end
		end
	end
	for uid, rig in pairs(activeBreakables) do
		if not seen[uid] then
			rig.model:Destroy()
			activeBreakables[uid] = nil
		end
	end
end

function BossModels3D.commitFrame()
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveCFs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return BossModels3D
