--!strict
--!optimize 2
-- HeroModel3D.luau
-- High-Fidelity Animated R15 Gothic Avatar + 3D Class Weapon & Trail Renderer for "Cinder Vigil":
--   * Clones real PBR-textured 15-part R15 Gothic Avatars from ReplicatedStorage.Assets.Heroes.<heroId>
--   * Drives exact 14-joint Forward Kinematics directly from each avatar's baked R15 RigAttachments
--     (ZERO Humanoid physics lag, ZERO per-frame Instance.new(), SINGLE workspace:BulkMoveTo per frame!)
--   * Supports ALL 10 Vigil Warden Heroes + 50 Skins (recoloring weapon neon, weapon trail, Vigil Ring,
--     Highlight rim & aura while preserving rich PBR avatar textures!)
--   * Distinct 3-Hit Combo Melee Skeletal Animations (Attack1 cross cleave, Attack2 reverse backhand,
--     Attack3 full 360-deg whirlwind spin lunge!) + Run stride, Dash sprint crouch, Idle breathing, Hit & Death
--   * Real Roblox Trail attached to every hero's 3D Class Weapon that ignites during attacks & dashes
--   * Graceful stylized fallback if an avatar template is not yet loaded

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local EntitySpriteRegistry = require(Shared:WaitForChild("EntitySpriteRegistry"))
local HeroVisualController = require(script.Parent.Parent:WaitForChild("Client"):WaitForChild("Systems"):WaitForChild("HeroVisualController"))

local HeroModel3D = {}

export type HeroPalette = {
	coatDark: Color3,
	coatMid: Color3,
	trimBright: Color3,
	accent: Color3,
	secondary: Color3,
	outline: Color3,
	lining: Color3,
	metalDark: Color3,
}

type PartEntry = {
	part: BasePart,
	role: string, -- "coatDark" | "coatMid" | "trimBright" | "accent" | "secondary" | "lining" | "metalDark" | "avatar" | "fixed"
	baseTrans: number,
}

type RigJoint = {
	parentName: string,
	childName: string,
	attName: string,
	parentPart: BasePart,
	childPart: BasePart,
	parentJointCF: CFrame,
	childInvCF: CFrame,
}

type R15RigData = {
	parts: { [string]: BasePart },
	joints: { [string]: RigJoint },
	restLowerTorsoCF: CFrame,
	rightGripCF: CFrame,
	leftGripCF: CFrame,
	targetHeight: number,
}

export type Hero3DActor = {
	spec: EntitySpriteRegistry.EntitySpriteSpec,
	palette: HeroPalette,
	builtHeroId: string,
	builtSkinId: string,
	scaleMult: number,
	model: Model,
	rigFolder: Folder,
	weaponFolder: Folder,
	skinFolder: Folder,
	shadowsFolder: Instance,
	worldRoot: WorldRoot,
	inViewport: boolean,
	skinState: any,
	highlight: Highlight,
	anchorPart: Part,
	shadowPart: Part,
	shadowGui: SurfaceGui,
	shadowOuter: Frame,
	ringPart: Part,
	ringGui: SurfaceGui,
	ringStroke: UIStroke,
	ringInner: Frame,
	aimArrowL: Part,
	aimArrowR: Part,
	shieldRingPart: Part,
	shieldRingGui: SurfaceGui,
	shieldStroke: UIStroke,
	hpGui: BillboardGui?,
	hpBg: Frame?,
	hpFill: Frame?,
	tagLabel: TextLabel?,
	-- Active R15 rig (nil when using fallback mannequin)
	r15: R15RigData?,
	-- Fallback mannequin parts (only populated if avatar asset missing)
	fbParts: { [string]: BasePart },
	-- Bespoke 3D Weapon & Trail handles
	weaponParts: { [string]: BasePart },
	weaponTrail: Trail?,
	weaponTrail2: Trail?,
	allEntries: { PartEntry },
	moveParts: { BasePart },
	moveCFrames: { CFrame },
	-- Runtime state
	curAnim: string,
	animTime: number,
	facing: number,
	curYaw: number,
	aimYaw: number,
	flashTimer: number,
	flashColor: Color3,
	hitstopTimer: number,
	kbX: number,
	kbZ: number,
	squashX: number,
	squashY: number,
	lastAlpha: number,
	showShield: boolean,
	visible: boolean,
}

local HIDE_CF = CFrame.new(0, -160, 0)

-- Standard 14 R15 kinematic joints in topological order (parent before child)
local R15_JOINT_DEFS: { { string } } = {
	{ "Waist", "LowerTorso", "UpperTorso", "WaistRigAttachment" },
	{ "Neck", "UpperTorso", "Head", "NeckRigAttachment" },
	{ "LeftShoulder", "UpperTorso", "LeftUpperArm", "LeftShoulderRigAttachment" },
	{ "LeftElbow", "LeftUpperArm", "LeftLowerArm", "LeftElbowRigAttachment" },
	{ "LeftWrist", "LeftLowerArm", "LeftHand", "LeftWristRigAttachment" },
	{ "RightShoulder", "UpperTorso", "RightUpperArm", "RightShoulderRigAttachment" },
	{ "RightElbow", "RightUpperArm", "RightLowerArm", "RightElbowRigAttachment" },
	{ "RightWrist", "RightLowerArm", "RightHand", "RightWristRigAttachment" },
	{ "LeftHip", "LowerTorso", "LeftUpperLeg", "LeftHipRigAttachment" },
	{ "LeftKnee", "LeftUpperLeg", "LeftLowerLeg", "LeftKneeRigAttachment" },
	{ "LeftAnkle", "LeftLowerLeg", "LeftFoot", "LeftAnkleRigAttachment" },
	{ "RightHip", "LowerTorso", "RightUpperLeg", "RightHipRigAttachment" },
	{ "RightKnee", "RightUpperLeg", "RightLowerLeg", "RightKneeRigAttachment" },
	{ "RightAnkle", "RightLowerLeg", "RightFoot", "RightAnkleRigAttachment" },
}

local function safeHex(hex: string?, fallback: Color3): Color3
	if type(hex) == "string" and #hex >= 4 then
		local ok, c = pcall(Color3.fromHex, hex)
		if ok and typeof(c) == "Color3" then
			return c
		end
	end
	return fallback
end

local function clampBloomSafe(c: Color3, maxV: number, minSatIfBright: number?): Color3
	local h, s, v = c:ToHSV()
	if minSatIfBright and s < 0.14 and v > 0.78 then
		return Color3.fromRGB(184, 202, 220)
	end
	return Color3.fromHSV(h, if minSatIfBright then math.max(s, minSatIfBright) else s, math.min(v, maxV))
end

local function derivePalette(spec: EntitySpriteRegistry.EntitySpriteSpec): HeroPalette
	local acc = clampBloomSafe(spec.AccentColor or safeHex(spec.AccentHex, Color3.fromRGB(58, 242, 200)), 0.82, 0.28)
	local sec = clampBloomSafe(safeHex(spec.SecondaryHex, Color3.fromRGB(205, 220, 236)), 0.80, 0.20)
	local rawBright = clampBloomSafe(safeHex(spec.BodyBrightHex, Color3.fromRGB(196, 206, 222)), 0.72)
	local rawMid = clampBloomSafe(safeHex(spec.BodyMidHex, Color3.fromRGB(140, 152, 174)), 0.68)
	local rawDark = safeHex(spec.BodyDarkHex, Color3.fromRGB(58, 66, 84))

	return {
		coatDark = rawDark:Lerp(Color3.fromRGB(26, 30, 42), 0.35),
		coatMid = rawMid:Lerp(Color3.fromRGB(92, 104, 126), 0.30),
		trimBright = rawBright:Lerp(Color3.fromRGB(198, 208, 222), 0.25),
		accent = acc,
		secondary = sec,
		outline = clampBloomSafe(acc:Lerp(Color3.fromRGB(190, 205, 225), 0.22), 0.76),
		lining = acc:Lerp(Color3.fromRGB(58, 22, 34), 0.35),
		metalDark = Color3.fromRGB(68, 76, 92):Lerp(rawMid, 0.30),
	}
end

local function colorForRole(pal: HeroPalette, role: string): Color3?
	if role == "coatDark" then return pal.coatDark
	elseif role == "coatMid" then return pal.coatMid
	elseif role == "trimBright" then return pal.trimBright
	elseif role == "accent" then return pal.accent
	elseif role == "secondary" then return pal.secondary
	elseif role == "lining" then return pal.lining
	elseif role == "metalDark" then return pal.metalDark
	end
	return nil
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	material: Enum.Material,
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
	p.Material = material
	p.Color = color
	p.Transparency = trans or 0
	if shape then p.Shape = shape end
	p.CFrame = HIDE_CF
	p.Parent = parent
	return p
end

local function makeWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	material: Enum.Material,
	color: Color3,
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
	p.Material = material
	p.Color = color
	p.Transparency = trans or 0
	p.CFrame = HIDE_CF
	p.Parent = parent
	return p
end

local function registerEntry(entries: { PartEntry }, part: BasePart, role: string, baseTrans: number?)
	table.insert(entries, {
		part = part,
		role = role,
		baseTrans = baseTrans or part.Transparency,
	})
end

local function attachWeaponTrail(part: BasePart, p0: Vector3, p1: Vector3, pal: HeroPalette): Trail
	local a0 = Instance.new("Attachment")
	a0.Name = "TrailStart"
	a0.Position = p0
	a0.Parent = part

	local a1 = Instance.new("Attachment")
	a1.Name = "TrailTip"
	a1.Position = p1
	a1.Parent = part

	local tr = Instance.new("Trail")
	tr.Name = "WeaponTrail"
	tr.Attachment0 = a0
	tr.Attachment1 = a1
	tr.FaceCamera = true
	tr.LightEmission = 0.58
	tr.LightInfluence = 0.15
	tr.Brightness = 1.25
	tr.Lifetime = 0.13
	tr.MinLength = 0.06
	tr.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, pal.secondary:Lerp(pal.accent, 0.35)),
		ColorSequenceKeypoint.new(0.45, pal.accent),
		ColorSequenceKeypoint.new(1, pal.coatDark:Lerp(pal.accent, 0.45)),
	})
	tr.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.44),
		NumberSequenceKeypoint.new(0.50, 0.72),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	tr.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.92),
		NumberSequenceKeypoint.new(0.55, 0.42),
		NumberSequenceKeypoint.new(1, 0.0),
	})
	tr.Enabled = false
	tr.Parent = part
	return tr
end

local function findAvatarTemplate(heroId: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	if not assets then return nil end
	local heroes = assets:FindFirstChild("Heroes")
	if not heroes then return nil end
	local tpl = heroes:FindFirstChild(heroId)
	if tpl and tpl:IsA("Model") then
		return tpl
	end
	return nil
end

local function buildR15FromTemplate(actor: Hero3DActor, template: Model): R15RigData?
	local partsMap: { [string]: BasePart } = {}
	for _, ch in ipairs(template:GetChildren()) do
		if ch:IsA("BasePart") then
			local clone = ch:Clone()
			clone.Anchored = true
			clone.CanCollide = false
			clone.CanQuery = false
			clone.CanTouch = false
			clone.CastShadow = false
			clone.Parent = actor.rigFolder
			partsMap[clone.Name] = clone
			registerEntry(actor.allEntries, clone, "avatar", clone.Transparency)
		end
	end

	local lt = partsMap["LowerTorso"]
	if not lt then
		return nil
	end

	local joints: { [string]: RigJoint } = {}
	for _, def in ipairs(R15_JOINT_DEFS) do
		local jName, pName, cName, attName = def[1], def[2], def[3], def[4]
		local pPart = partsMap[pName]
		local cPart = partsMap[cName]
		if pPart and cPart then
			local cAtt = cPart:FindFirstChild(attName)
			local childAttCF = if cAtt and cAtt:IsA("Attachment") then cAtt.CFrame else CFrame.identity
			-- Exact pivot math from aligned rest CFrames (handles nested Bone rigs cleanly!)
			local pivotRestCF = cPart.CFrame * childAttCF
			local parentJointCF = pPart.CFrame:Inverse() * pivotRestCF
			joints[jName] = {
				parentName = pName,
				childName = cName,
				attName = attName,
				parentPart = pPart,
				childPart = cPart,
				parentJointCF = parentJointCF,
				childInvCF = childAttCF:Inverse(),
			}
		end
	end

	local rHand = partsMap["RightHand"]
	local lHand = partsMap["LeftHand"]
	local rGrip = rHand and rHand:FindFirstChild("RightGripAttachment")
	local lGrip = lHand and lHand:FindFirstChild("LeftGripAttachment")

	local restLTCF = lt.CFrame
	local targetH = tonumber(template:GetAttribute("TargetHeight")) or 7.4

	-- Move parts offscreen until first step
	for _, p in pairs(partsMap) do
		p.CFrame = HIDE_CF
	end

	return {
		parts = partsMap,
		joints = joints,
		restLowerTorsoCF = restLTCF,
		rightGripCF = if rGrip and rGrip:IsA("Attachment") then rGrip.CFrame else CFrame.new(0, -0.22, -0.10),
		leftGripCF = if lGrip and lGrip:IsA("Attachment") then lGrip.CFrame else CFrame.new(0, -0.22, -0.10),
		targetHeight = targetH,
	}
end

local function buildFallbackMannequin(actor: Hero3DActor)
	local rf = actor.rigFolder
	local pal = actor.palette
	local fb = actor.fbParts
	local entries = actor.allEntries
	local function addFB(key: string, size: Vector3, mat: Enum.Material, role: string, shape: Enum.PartType?): Part
		local col = colorForRole(pal, role) or pal.coatDark
		local p = makePart(rf, "FB_" .. key, size, mat, col, shape, 0)
		fb[key] = p
		registerEntry(entries, p, role, 0)
		return p
	end

	addFB("bootL", Vector3.new(0.68, 0.56, 1.05), Enum.Material.Metal, "metalDark")
	addFB("bootR", Vector3.new(0.68, 0.56, 1.05), Enum.Material.Metal, "metalDark")
	addFB("legL", Vector3.new(0.56, 2.05, 0.62), Enum.Material.SmoothPlastic, "coatDark")
	addFB("legR", Vector3.new(0.56, 2.05, 0.62), Enum.Material.SmoothPlastic, "coatDark")
	addFB("torso", Vector3.new(1.88, 2.30, 1.15), Enum.Material.SmoothPlastic, "coatDark")
	addFB("chestRune", Vector3.new(0.28, 1.25, 1.24), Enum.Material.Neon, "accent")
	addFB("pauldronL", Vector3.new(1.05, 0.72, 1.24), Enum.Material.Metal, "trimBright")
	addFB("pauldronR", Vector3.new(1.05, 0.72, 1.24), Enum.Material.Metal, "trimBright")
	addFB("cloak", Vector3.new(2.35, 3.60, 0.24), Enum.Material.Fabric, "coatMid")
	addFB("armL", Vector3.new(0.54, 1.95, 0.54), Enum.Material.SmoothPlastic, "coatMid")
	addFB("armR", Vector3.new(0.54, 1.95, 0.54), Enum.Material.SmoothPlastic, "coatMid")
	addFB("head", Vector3.new(1.24, 1.24, 1.24), Enum.Material.SmoothPlastic, "trimBright", Enum.PartType.Ball)
	addFB("eyeL", Vector3.new(0.22, 0.14, 0.16), Enum.Material.Neon, "secondary")
	addFB("eyeR", Vector3.new(0.22, 0.14, 0.16), Enum.Material.Neon, "secondary")
end

local function buildClassWeapons(actor: Hero3DActor, heroId: string)
	local wf = actor.weaponFolder
	local pal = actor.palette
	local wp = actor.weaponParts
	local entries = actor.allEntries
	actor.weaponTrail = nil
	actor.weaponTrail2 = nil

	local function addP(key: string, size: Vector3, mat: Enum.Material, role: string, shape: Enum.PartType?, trans: number?): Part
		local col = colorForRole(pal, role) or pal.accent
		local p = makePart(wf, "Wpn_" .. key, size, mat, col, shape, trans)
		wp[key] = p
		registerEntry(entries, p, role, trans)
		return p
	end
	local function addW(key: string, size: Vector3, mat: Enum.Material, role: string, trans: number?): WedgePart
		local col = colorForRole(pal, role) or pal.accent
		local p = makeWedge(wf, "Wpn_" .. key, size, mat, col, trans)
		wp[key] = p
		registerEntry(entries, p, role, trans)
		return p
	end

	if heroId == "hero_cassian" then
		-- Sculpted Bloodborne Saw-Cleaver & Forged-Iron Chain-Barb (blackened steel, curved WedgePart hook, razor-thin ember fuller!)
		addP("wpnPommel", Vector3.new(0.32, 0.32, 0.32), Enum.Material.Metal, "trimBright", Enum.PartType.Ball)
		addP("wpnHandle", Vector3.new(1.55, 0.20, 0.20), Enum.Material.Fabric, "coatDark", Enum.PartType.Cylinder)
		addP("wpnHinge", Vector3.new(0.34, 0.42, 0.42), Enum.Material.Metal, "trimBright", Enum.PartType.Cylinder)
		addP("wpnGuard", Vector3.new(0.24, 0.22, 0.78), Enum.Material.Metal, "coatDark")
		addP("wpnSpine", Vector3.new(0.14, 2.35, 0.44), Enum.Material.Metal, "coatDark")
		addW("wpnBeak", Vector3.new(0.14, 1.18, 0.78), Enum.Material.Metal, "metalDark")
		addW("wpnBackBevel", Vector3.new(0.13, 0.92, 0.44), Enum.Material.Metal, "trimBright")
		addW("wpnTooth1", Vector3.new(0.11, 0.28, 0.24), Enum.Material.Metal, "trimBright")
		addW("wpnTooth2", Vector3.new(0.11, 0.28, 0.24), Enum.Material.Metal, "trimBright")
		addW("wpnTooth3", Vector3.new(0.11, 0.28, 0.24), Enum.Material.Metal, "trimBright")
		local edge = addP("wpnEdge", Vector3.new(0.08, 2.45, 0.11), Enum.Material.Neon, "accent", nil, 0.22)
		addP("chain1", Vector3.new(0.11, 0.56, 0.11), Enum.Material.Metal, "metalDark")
		addP("chain2", Vector3.new(0.11, 0.54, 0.11), Enum.Material.Metal, "trimBright")
		addP("chain3", Vector3.new(0.10, 0.52, 0.10), Enum.Material.Metal, "metalDark")
		addW("chainBarb", Vector3.new(0.14, 0.62, 0.26), Enum.Material.Metal, "trimBright")
		addP("chainEmber", Vector3.new(0.09, 0.36, 0.09), Enum.Material.Neon, "secondary", nil, 0.24)
		actor.weaponTrail = attachWeaponTrail(edge, Vector3.new(0, 0.15, 0), Vector3.new(0, 1.45, 0), pal)

	elseif heroId == "hero_celeste" then
		-- Archivist Cathedral Astrolabe Staff + Leather-Bound Open Grimoire
		addP("staffShaft", Vector3.new(5.2, 0.17, 0.17), Enum.Material.Metal, "metalDark", Enum.PartType.Cylinder)
		addP("staffCollar", Vector3.new(0.38, 0.32, 0.32), Enum.Material.Metal, "trimBright", Enum.PartType.Cylinder)
		addP("staffButt", Vector3.new(0.36, 0.24, 0.24), Enum.Material.Metal, "trimBright", Enum.PartType.Cylinder)
		addW("staffCrescentL", Vector3.new(0.12, 1.18, 0.32), Enum.Material.Metal, "trimBright")
		addW("staffCrescentR", Vector3.new(0.12, 1.18, 0.32), Enum.Material.Metal, "trimBright")
		local orb = addP("staffOrb", Vector3.new(0.42, 0.68, 0.42), Enum.Material.Neon, "secondary", nil, 0.20)
		addP("staffRing", Vector3.new(0.08, 0.94, 0.94), Enum.Material.Metal, "trimBright", Enum.PartType.Cylinder)
		addP("bookSpine", Vector3.new(0.20, 0.18, 1.06), Enum.Material.Fabric, "coatDark")
		addP("coverL", Vector3.new(0.76, 0.07, 1.04), Enum.Material.Fabric, "coatDark")
		addP("coverR", Vector3.new(0.76, 0.07, 1.04), Enum.Material.Fabric, "coatDark")
		addP("pageL", Vector3.new(0.68, 0.08, 0.94), Enum.Material.SmoothPlastic, "trimBright")
		addP("pageR", Vector3.new(0.68, 0.08, 0.94), Enum.Material.SmoothPlastic, "trimBright")
		addP("bookRune", Vector3.new(0.24, 0.24, 0.24), Enum.Material.Neon, "accent", nil, 0.22)
		actor.weaponTrail = attachWeaponTrail(orb, Vector3.new(0, -0.45, 0), Vector3.new(0, 0.62, 0), pal)

	elseif heroId == "hero_aurelia" then
		-- Solstice Gothic Sun-Reliquary Crozier + 3 Orbiting Reliquary Runes
		addP("astShaft", Vector3.new(5.3, 0.18, 0.18), Enum.Material.Wood, "coatDark", Enum.PartType.Cylinder)
		addP("astCollar", Vector3.new(0.44, 0.34, 0.34), Enum.Material.Metal, "trimBright", Enum.PartType.Cylinder)
		addW("astRayTop", Vector3.new(0.12, 0.88, 0.24), Enum.Material.Metal, "trimBright")
		addW("astRayBot", Vector3.new(0.12, 0.56, 0.22), Enum.Material.Metal, "trimBright")
		addW("astRayL", Vector3.new(0.12, 0.72, 0.22), Enum.Material.Metal, "trimBright")
		addW("astRayR", Vector3.new(0.12, 0.72, 0.22), Enum.Material.Metal, "trimBright")
		addP("astFrame", Vector3.new(0.76, 0.76, 0.14), Enum.Material.Metal, "metalDark")
		local core = addP("astCore", Vector3.new(0.38, 0.38, 0.38), Enum.Material.Neon, "secondary", Enum.PartType.Ball, 0.18)
		for k = 1, 3 do
			addP("runeFrame" .. tostring(k), Vector3.new(0.34, 0.34, 0.10), Enum.Material.Metal, "trimBright")
			addP("rune" .. tostring(k), Vector3.new(0.20, 0.20, 0.14), Enum.Material.Neon, "accent", nil, 0.22)
		end
		actor.weaponTrail = attachWeaponTrail(core, Vector3.new(0, -0.45, 0), Vector3.new(0, 0.70, 0), pal)

	elseif heroId == "hero_corvin" then
		-- Twin Razor-Tapered Blued-Steel Dusk Stilettos
		addP("rPommel", Vector3.new(0.24, 0.24, 0.24), Enum.Material.Metal, "trimBright", Enum.PartType.Ball)
		addP("rHilt", Vector3.new(0.92, 0.16, 0.16), Enum.Material.Fabric, "coatDark", Enum.PartType.Cylinder)
		addP("rGuard", Vector3.new(0.18, 0.14, 0.82), Enum.Material.Metal, "trimBright")
		addP("rBladeBase", Vector3.new(0.10, 1.55, 0.32), Enum.Material.Metal, "metalDark")
		addW("rBladeTip", Vector3.new(0.10, 1.38, 0.32), Enum.Material.Metal, "trimBright")
		local rEdge = addP("rEdge", Vector3.new(0.06, 2.35, 0.08), Enum.Material.Neon, "accent", nil, 0.22)
		addP("lPommel", Vector3.new(0.22, 0.22, 0.22), Enum.Material.Metal, "trimBright", Enum.PartType.Ball)
		addP("lHilt", Vector3.new(0.84, 0.16, 0.16), Enum.Material.Fabric, "coatDark", Enum.PartType.Cylinder)
		addP("lGuard", Vector3.new(0.18, 0.14, 0.72), Enum.Material.Metal, "trimBright")
		addP("lBladeBase", Vector3.new(0.10, 1.30, 0.28), Enum.Material.Metal, "metalDark")
		addW("lBladeTip", Vector3.new(0.10, 1.18, 0.28), Enum.Material.Metal, "trimBright")
		local lEdge = addP("lEdge", Vector3.new(0.06, 1.98, 0.08), Enum.Material.Neon, "accent", nil, 0.22)
		actor.weaponTrail = attachWeaponTrail(rEdge, Vector3.new(0, 0.05, 0), Vector3.new(0, 1.25, 0), pal)
		actor.weaponTrail2 = attachWeaponTrail(lEdge, Vector3.new(0, 0.05, 0), Vector3.new(0, 1.10, 0), pal)

	elseif heroId == "hero_veyla" then
		-- Frost Crown Glacial Halberd-Scepter + Orbiting Icicle Wedges
		addP("iceShaft", Vector3.new(5.2, 0.17, 0.17), Enum.Material.Metal, "metalDark", Enum.PartType.Cylinder)
		addP("iceCollar", Vector3.new(0.42, 0.34, 0.34), Enum.Material.Metal, "trimBright", Enum.PartType.Cylinder)
		addW("iceProngL", Vector3.new(0.14, 1.02, 0.30), Enum.Material.Metal, "trimBright")
		addW("iceProngR", Vector3.new(0.14, 1.02, 0.30), Enum.Material.Metal, "trimBright")
		local spire = addW("iceSpireA", Vector3.new(0.28, 1.55, 0.42), Enum.Material.Glass, "secondary", 0.22)
		addW("iceSpireB", Vector3.new(0.28, 1.55, 0.42), Enum.Material.Glass, "secondary", 0.22)
		addP("iceCore", Vector3.new(0.16, 1.10, 0.16), Enum.Material.Neon, "accent", nil, 0.22)
		for k = 1, 2 do
			addW("shard" .. tostring(k), Vector3.new(0.18, 0.88, 0.22), Enum.Material.Glass, "secondary", 0.24)
			addP("shardCore" .. tostring(k), Vector3.new(0.10, 0.56, 0.10), Enum.Material.Neon, "accent", nil, 0.26)
		end
		actor.weaponTrail = attachWeaponTrail(spire, Vector3.new(0, -0.35, 0), Vector3.new(0, 0.78, 0), pal)

	elseif heroId == "hero_mordecai" then
		-- Plague Bellringer Apothecary Crozier + Ribbed Iron Thurible Cage + Alchemy Flask
		addP("plagueShaft", Vector3.new(5.0, 0.20, 0.20), Enum.Material.Wood, "coatDark", Enum.PartType.Cylinder)
		addP("plagueBand", Vector3.new(0.32, 0.28, 0.28), Enum.Material.Metal, "trimBright", Enum.PartType.Cylinder)
		addW("plagueHookA", Vector3.new(0.18, 0.85, 0.55), Enum.Material.Metal, "metalDark")
		addP("plagueHookB", Vector3.new(0.18, 0.18, 0.92), Enum.Material.Metal, "metalDark")
		addP("bellChain", Vector3.new(0.08, 0.65, 0.08), Enum.Material.Metal, "trimBright")
		addW("bellCap", Vector3.new(0.68, 0.46, 0.68), Enum.Material.Metal, "trimBright")
		addP("bellRingTop", Vector3.new(0.14, 0.76, 0.76), Enum.Material.Metal, "metalDark", Enum.PartType.Cylinder)
		addP("bellRingBot", Vector3.new(0.14, 0.68, 0.68), Enum.Material.Metal, "metalDark", Enum.PartType.Cylinder)
		addP("bellRibA", Vector3.new(0.74, 0.64, 0.12), Enum.Material.Metal, "metalDark")
		addP("bellRibB", Vector3.new(0.12, 0.64, 0.74), Enum.Material.Metal, "metalDark")
		local bellCore = addP("bellCore", Vector3.new(0.44, 0.46, 0.44), Enum.Material.Neon, "accent", Enum.PartType.Ball, 0.18)
		addP("vialNeck", Vector3.new(0.28, 0.24, 0.24), Enum.Material.Metal, "trimBright", Enum.PartType.Cylinder)
		addP("vialBand", Vector3.new(0.12, 0.72, 0.72), Enum.Material.Metal, "metalDark", Enum.PartType.Cylinder)
		addP("vialGlass", Vector3.new(0.66, 0.72, 0.66), Enum.Material.Glass, "secondary", Enum.PartType.Ball, 0.44)
		addP("vialCore", Vector3.new(0.42, 0.44, 0.42), Enum.Material.Neon, "accent", Enum.PartType.Ball, 0.18)
		actor.weaponTrail = attachWeaponTrail(bellCore, Vector3.new(0, -0.38, 0), Vector3.new(0, 0.52, 0), pal)

	elseif heroId == "hero_brand" then
		-- Iron Penitent 4-Flanged Gothic War-Mace + Tapered Kite Tower Shield
		addP("macePommel", Vector3.new(0.32, 0.32, 0.32), Enum.Material.Metal, "trimBright", Enum.PartType.Ball)
		addP("maceShaft", Vector3.new(3.55, 0.20, 0.20), Enum.Material.Metal, "metalDark", Enum.PartType.Cylinder)
		addP("maceCollar", Vector3.new(0.36, 0.34, 0.34), Enum.Material.Metal, "trimBright", Enum.PartType.Cylinder)
		local maceCore = addP("maceCore", Vector3.new(0.54, 1.18, 0.54), Enum.Material.Metal, "metalDark")
		addW("maceFlange1", Vector3.new(0.14, 1.12, 0.46), Enum.Material.Metal, "trimBright")
		addW("maceFlange2", Vector3.new(0.14, 1.12, 0.46), Enum.Material.Metal, "trimBright")
		addW("maceFlange3", Vector3.new(0.14, 1.12, 0.46), Enum.Material.Metal, "trimBright")
		addW("maceFlange4", Vector3.new(0.14, 1.12, 0.46), Enum.Material.Metal, "trimBright")
		addW("maceSpire", Vector3.new(0.24, 0.62, 0.24), Enum.Material.Metal, "trimBright")
		addP("maceGlow", Vector3.new(0.64, 0.24, 0.64), Enum.Material.Neon, "accent", nil, 0.22)
		addP("shieldBody", Vector3.new(0.24, 2.25, 2.02), Enum.Material.Metal, "metalDark")
		addW("shieldTipA", Vector3.new(0.24, 1.32, 1.01), Enum.Material.Metal, "metalDark")
		addW("shieldTipB", Vector3.new(0.24, 1.32, 1.01), Enum.Material.Metal, "metalDark")
		addP("shieldRimTop", Vector3.new(0.30, 0.18, 2.12), Enum.Material.Metal, "trimBright")
		addP("shieldRimL", Vector3.new(0.30, 2.28, 0.16), Enum.Material.Metal, "trimBright")
		addP("shieldRimR", Vector3.new(0.30, 2.28, 0.16), Enum.Material.Metal, "trimBright")
		addP("shieldBoss", Vector3.new(0.36, 0.56, 0.56), Enum.Material.Metal, "trimBright", Enum.PartType.Ball)
		addP("shieldCrossV", Vector3.new(0.32, 2.38, 0.16), Enum.Material.Neon, "accent", nil, 0.22)
		addP("shieldCrossH", Vector3.new(0.32, 0.16, 1.32), Enum.Material.Neon, "accent", nil, 0.22)
		actor.weaponTrail = attachWeaponTrail(maceCore, Vector3.new(0, -0.45, 0), Vector3.new(0, 0.80, 0), pal)

	elseif heroId == "hero_soren" then
		-- Cinder Deacon Pierced Cathedral Iron Brazier-Flail
		addP("censerPommel", Vector3.new(0.28, 0.28, 0.28), Enum.Material.Metal, "trimBright", Enum.PartType.Ball)
		addP("censerRod", Vector3.new(2.65, 0.18, 0.18), Enum.Material.Metal, "metalDark", Enum.PartType.Cylinder)
		addP("censerHook", Vector3.new(0.22, 0.34, 0.34), Enum.Material.Metal, "trimBright", Enum.PartType.Cylinder)
		addP("censerChain1", Vector3.new(0.10, 0.62, 0.10), Enum.Material.Metal, "trimBright")
		addP("censerChain2", Vector3.new(0.10, 0.62, 0.10), Enum.Material.Metal, "metalDark")
		addP("censerBowl", Vector3.new(0.34, 0.88, 0.88), Enum.Material.Metal, "metalDark", Enum.PartType.Cylinder)
		addP("censerRim", Vector3.new(0.14, 0.96, 0.96), Enum.Material.Metal, "trimBright", Enum.PartType.Cylinder)
		addP("censerRibA", Vector3.new(0.90, 0.72, 0.12), Enum.Material.Metal, "trimBright")
		addP("censerRibB", Vector3.new(0.12, 0.72, 0.90), Enum.Material.Metal, "trimBright")
		addW("censerCrown", Vector3.new(0.56, 0.56, 0.56), Enum.Material.Metal, "trimBright")
		local flame = addP("censerFlame", Vector3.new(0.54, 0.62, 0.54), Enum.Material.Neon, "accent", Enum.PartType.Ball, 0.18)
		addP("censerCore", Vector3.new(0.32, 0.38, 0.32), Enum.Material.Neon, "secondary", Enum.PartType.Ball, 0.14)
		actor.weaponTrail = attachWeaponTrail(flame, Vector3.new(0, -0.45, 0), Vector3.new(0, 0.68, 0), pal)

	elseif heroId == "hero_dracul" then
		-- Lord Dracul Aristocratic Forged Dark-Damask Greatsaber
		addP("saberPommel", Vector3.new(0.32, 0.32, 0.32), Enum.Material.Neon, "accent", Enum.PartType.Ball, 0.18)
		addP("saberHilt", Vector3.new(1.32, 0.19, 0.19), Enum.Material.Fabric, "coatDark", Enum.PartType.Cylinder)
		addP("saberGuardC", Vector3.new(0.28, 0.24, 0.56), Enum.Material.Metal, "trimBright")
		addW("saberWingL", Vector3.new(0.16, 0.42, 0.76), Enum.Material.Metal, "trimBright")
		addW("saberWingR", Vector3.new(0.16, 0.42, 0.76), Enum.Material.Metal, "trimBright")
		local blade = addP("saberBlade", Vector3.new(0.11, 3.05, 0.44), Enum.Material.Metal, "metalDark")
		addW("saberTip", Vector3.new(0.11, 1.38, 0.44), Enum.Material.Metal, "trimBright")
		addP("saberEdge", Vector3.new(0.06, 3.45, 0.10), Enum.Material.Neon, "accent", nil, 0.22)
		addP("saberFuller", Vector3.new(0.14, 2.70, 0.08), Enum.Material.Neon, "secondary", nil, 0.24)
		actor.weaponTrail = attachWeaponTrail(blade, Vector3.new(0, 0.20, 0), Vector3.new(0, 1.65, 0), pal)

	else
		-- hero_seraph: Forged Storm Scepter + Gothic Diamond Halo + 6 Sculpted Tapered Feather-Blade Wings!
		addP("scepShaft", Vector3.new(4.7, 0.18, 0.18), Enum.Material.Metal, "metalDark", Enum.PartType.Cylinder)
		addP("scepCollar", Vector3.new(0.38, 0.34, 0.34), Enum.Material.Metal, "trimBright", Enum.PartType.Cylinder)
		addW("scepHornL", Vector3.new(0.12, 0.96, 0.30), Enum.Material.Metal, "trimBright")
		addW("scepHornR", Vector3.new(0.12, 0.96, 0.30), Enum.Material.Metal, "trimBright")
		local orb = addP("scepOrb", Vector3.new(0.46, 0.46, 0.46), Enum.Material.Neon, "secondary", Enum.PartType.Ball, 0.18)
		addP("haloBar1", Vector3.new(1.48, 0.09, 0.11), Enum.Material.Metal, "trimBright")
		addP("haloBar2", Vector3.new(1.48, 0.09, 0.11), Enum.Material.Metal, "trimBright")
		addP("haloBar3", Vector3.new(0.11, 0.09, 1.48), Enum.Material.Metal, "trimBright")
		addP("haloBar4", Vector3.new(0.11, 0.09, 1.48), Enum.Material.Metal, "trimBright")
		addW("wingL1", Vector3.new(0.13, 0.46, 3.10), Enum.Material.Metal, "metalDark")
		addW("wingR1", Vector3.new(0.13, 0.46, 3.10), Enum.Material.Metal, "metalDark")
		addW("wingEdgeL1", Vector3.new(0.08, 0.14, 2.95), Enum.Material.Neon, "accent", 0.24)
		addW("wingEdgeR1", Vector3.new(0.08, 0.14, 2.95), Enum.Material.Neon, "accent", 0.24)
		addW("wingL2", Vector3.new(0.12, 0.40, 2.55), Enum.Material.Metal, "trimBright")
		addW("wingR2", Vector3.new(0.12, 0.40, 2.55), Enum.Material.Metal, "trimBright")
		addW("wingL3", Vector3.new(0.11, 0.34, 1.95), Enum.Material.Metal, "metalDark")
		addW("wingR3", Vector3.new(0.11, 0.34, 1.95), Enum.Material.Metal, "metalDark")
		actor.weaponTrail = attachWeaponTrail(orb, Vector3.new(0, -0.42, 0), Vector3.new(0, 0.65, 0), pal)
	end
end

local function rebuildHeroVisuals(actor: Hero3DActor, heroId: string)
	actor.rigFolder:ClearAllChildren()
	actor.weaponFolder:ClearAllChildren()
	table.clear(actor.allEntries)
	table.clear(actor.fbParts)
	table.clear(actor.weaponParts)
	actor.r15 = nil

	local tpl = findAvatarTemplate(heroId)
	if tpl then
		actor.r15 = buildR15FromTemplate(actor, tpl)
	end
	if not actor.r15 then
		buildFallbackMannequin(actor)
	end
	buildClassWeapons(actor, heroId)
	actor.builtHeroId = heroId
end

local function applyPaletteToActor(actor: Hero3DActor)
	local pal = actor.palette
	local sv = (actor.spec :: any).SkinVisual
	local wpnTint = if sv and sv.WeaponVFXTint and sv.WeaponVFXTint.Enabled then sv.WeaponVFXTint else nil
	local emRim = clampBloomSafe(if sv and sv.Palette then sv.Palette.EmissiveRim else pal.outline, 0.78, 0.24)
	local emCore = clampBloomSafe(if sv and sv.Palette then sv.Palette.EmissiveCore else pal.accent, 0.80, 0.24)

	for _, ent in ipairs(actor.allEntries) do
		if ent.role ~= "avatar" and ent.role ~= "fixed" then
			local c = colorForRole(pal, ent.role)
			if wpnTint and ent.part:IsDescendantOf(actor.weaponFolder) then
				if ent.role == "accent" then
					c = clampBloomSafe(wpnTint.CoreColor, 0.80, 0.26)
				elseif ent.role == "secondary" then
					c = clampBloomSafe(wpnTint.BloomColor, 0.80, 0.26)
				end
			end
			if c then
				ent.part.Color = c
			end
		end
	end
	-- Subtle crisp gothic Highlight rim (FillTransparency = 0.98 keeps 100% of PBR R15 textures rich with ZERO whiteout!)
	actor.highlight.OutlineColor = emRim
	actor.highlight.FillColor = emCore
	actor.highlight.FillTransparency = if actor.r15 then 0.98 else 0.88
	actor.highlight.OutlineTransparency = 0.34
	actor.ringStroke.Color = emCore
	actor.ringInner.BackgroundColor3 = emCore
	actor.aimArrowL.Color = if wpnTint then wpnTint.BloomColor else pal.secondary
	actor.aimArrowR.Color = if wpnTint then wpnTint.BloomColor else pal.secondary

	local trailC0 = if wpnTint then wpnTint.BloomColor else pal.secondary
	local trailC1 = if wpnTint then wpnTint.CoreColor else pal.accent
	local trailSeq = ColorSequence.new({
		ColorSequenceKeypoint.new(0, trailC0),
		ColorSequenceKeypoint.new(0.45, trailC1),
		ColorSequenceKeypoint.new(1, emCore),
	})
	if actor.weaponTrail then actor.weaponTrail.Color = trailSeq end
	if actor.weaponTrail2 then actor.weaponTrail2.Color = trailSeq end
end

function HeroModel3D.createActor(
	actorsFolder: Instance,
	shadowsFolder: Instance,
	spec: EntitySpriteRegistry.EntitySpriteSpec,
	withHpBar: boolean,
	inViewport: boolean?
): Hero3DActor
	local pal = derivePalette(spec)
	local isVp = (inViewport == true)
	local worldRoot: WorldRoot = if actorsFolder:IsA("WorldRoot")
		then (actorsFolder :: any) :: WorldRoot
		else ((actorsFolder:FindFirstAncestorWhichIsA("WorldRoot") :: WorldRoot?) or workspace)

	local model = Instance.new("Model")
	model.Name = "Hero3D_" .. spec.id
	model.Parent = actorsFolder

	local rigFolder = Instance.new("Folder")
	rigFolder.Name = "RigParts"
	rigFolder.Parent = model

	local weaponFolder = Instance.new("Folder")
	weaponFolder.Name = "WeaponParts"
	weaponFolder.Parent = model

	local skinFolder = Instance.new("Folder")
	skinFolder.Name = "SkinParts"
	skinFolder.Parent = model

	local anchorPart = makePart(model, "Anchor", Vector3.new(1, 1, 1), Enum.Material.SmoothPlastic, Color3.new(1, 1, 1), nil, 1)
	model.PrimaryPart = anchorPart

	-- Subtle crisp outline so hero stays razor-readable against dark terrain & trees without washing out PBR textures
	local hl = Instance.new("Highlight")
	hl.Name = "HeroRimHighlight"
	hl.Adornee = model
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.FillColor = pal.accent
	hl.FillTransparency = 0.96
	hl.OutlineColor = pal.outline
	hl.OutlineTransparency = 0.08
	hl.Enabled = false
	hl.Parent = model

	-- Ground Contact Shadow
	local shadowPart = makePart(shadowsFolder, "Hero3DShadow", Vector3.new(5.8, 0.05, 5.8), Enum.Material.SmoothPlastic, Color3.new(0, 0, 0), nil, 1)
	local shGui = Instance.new("SurfaceGui")
	shGui.Adornee = shadowPart
	shGui.Face = Enum.NormalId.Top
	shGui.LightInfluence = 0
	shGui.Brightness = 1
	shGui.ZOffset = 0.05
	shGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	shGui.CanvasSize = Vector2.new(96, 96)
	shGui.Enabled = false
	shGui.Parent = shadowPart

	local shOuter = Instance.new("Frame")
	shOuter.AnchorPoint = Vector2.new(0.5, 0.5)
	shOuter.Position = UDim2.fromScale(0.5, 0.5)
	shOuter.Size = UDim2.fromScale(0.84, 0.84)
	shOuter.BackgroundColor3 = Color3.fromRGB(3, 5, 9)
	shOuter.BackgroundTransparency = 0.36
	shOuter.BorderSizePixel = 0
	shOuter.Parent = shGui
	local shCorner = Instance.new("UICorner")
	shCorner.CornerRadius = UDim.new(1, 0)
	shCorner.Parent = shOuter

	-- Underfoot Luminous Vector Vigil Ring
	local ringPart = makePart(shadowsFolder, "Hero3DVigilRing", Vector3.new(7.4, 0.05, 7.4), Enum.Material.SmoothPlastic, Color3.new(0, 0, 0), nil, 1)
	local ringGui = Instance.new("SurfaceGui")
	ringGui.Adornee = ringPart
	ringGui.Face = Enum.NormalId.Top
	ringGui.LightInfluence = 0
	ringGui.Brightness = 2.4
	ringGui.ZOffset = 0.06
	ringGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	ringGui.CanvasSize = Vector2.new(128, 128)
	ringGui.Enabled = false
	ringGui.Parent = ringPart

	local ringFrame = Instance.new("Frame")
	ringFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	ringFrame.Position = UDim2.fromScale(0.5, 0.5)
	ringFrame.Size = UDim2.fromScale(0.88, 0.88)
	ringFrame.BackgroundColor3 = pal.accent
	ringFrame.BackgroundTransparency = 0.92
	ringFrame.BorderSizePixel = 0
	ringFrame.Parent = ringGui
	local ringCorner = Instance.new("UICorner")
	ringCorner.CornerRadius = UDim.new(1, 0)
	ringCorner.Parent = ringFrame
	local ringStroke = Instance.new("UIStroke")
	ringStroke.Thickness = 5
	ringStroke.Color = pal.accent
	ringStroke.Transparency = 0.14
	ringStroke.Parent = ringFrame

	local ringInner = Instance.new("Frame")
	ringInner.AnchorPoint = Vector2.new(0.5, 0.5)
	ringInner.Position = UDim2.fromScale(0.5, 0.5)
	ringInner.Size = UDim2.fromScale(0.56, 0.56)
	ringInner.BackgroundColor3 = pal.accent
	ringInner.BackgroundTransparency = 0.88
	ringInner.BorderSizePixel = 0
	ringInner.Parent = ringGui
	local ringInnerCorner = Instance.new("UICorner")
	ringInnerCorner.CornerRadius = UDim.new(1, 0)
	ringInnerCorner.Parent = ringInner

	-- Directional 3D Aim Chevron
	local aimArrowL = makePart(shadowsFolder, "HeroAimL", Vector3.new(0.24, 0.08, 1.32), Enum.Material.Neon, pal.secondary, nil, 0.06)
	local aimArrowR = makePart(shadowsFolder, "HeroAimR", Vector3.new(0.24, 0.08, 1.32), Enum.Material.Neon, pal.secondary, nil, 0.06)

	-- Shield / Blood Shield Aura Ring
	local shieldRingPart = makePart(shadowsFolder, "Hero3DShieldRing", Vector3.new(8.8, 0.05, 8.8), Enum.Material.SmoothPlastic, Color3.new(0, 0, 0), nil, 1)
	local shieldRingGui = Instance.new("SurfaceGui")
	shieldRingGui.Adornee = shieldRingPart
	shieldRingGui.Face = Enum.NormalId.Top
	shieldRingGui.LightInfluence = 0
	shieldRingGui.Brightness = 3.2
	shieldRingGui.ZOffset = 0.10
	shieldRingGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	shieldRingGui.CanvasSize = Vector2.new(128, 128)
	shieldRingGui.Enabled = false
	shieldRingGui.Parent = shieldRingPart

	local shRingFrame = Instance.new("Frame")
	shRingFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	shRingFrame.Position = UDim2.fromScale(0.5, 0.5)
	shRingFrame.Size = UDim2.fromScale(0.90, 0.90)
	shRingFrame.BackgroundColor3 = Color3.fromRGB(82, 232, 255)
	shRingFrame.BackgroundTransparency = 0.88
	shRingFrame.BorderSizePixel = 0
	shRingFrame.Parent = shieldRingGui
	local shRingCorner = Instance.new("UICorner")
	shRingCorner.CornerRadius = UDim.new(1, 0)
	shRingCorner.Parent = shRingFrame
	local shieldStroke = Instance.new("UIStroke")
	shieldStroke.Thickness = 7
	shieldStroke.Color = Color3.fromRGB(112, 240, 255)
	shieldStroke.Transparency = 0.08
	shieldStroke.Parent = shRingFrame

	-- Overhead Compact HP & Co-op Name Billboard
	local hpGui: BillboardGui? = nil
	local hpBg: Frame? = nil
	local hpFill: Frame? = nil
	local tagLabel: TextLabel? = nil
	if withHpBar then
		local bg = Instance.new("BillboardGui")
		bg.Name = "HeroOverheadHUD"
		bg.Adornee = anchorPart
		bg.AlwaysOnTop = true
		bg.LightInfluence = 0
		bg.Size = UDim2.fromOffset(92, 34)
		bg.StudsOffsetWorldSpace = Vector3.new(0, 9.6, 0)
		bg.Enabled = false
		bg.Parent = anchorPart

		local tl = Instance.new("TextLabel")
		tl.Name = "TagLabel"
		tl.Size = UDim2.new(1, 0, 0, 16)
		tl.Position = UDim2.fromOffset(0, 0)
		tl.BackgroundTransparency = 1
		tl.Font = Enum.Font.GothamBold
		tl.TextSize = 13
		tl.TextColor3 = Color3.fromRGB(240, 234, 224)
		tl.TextStrokeTransparency = 0.25
		tl.Text = ""
		tl.Visible = false
		tl.Parent = bg

		local barBg = Instance.new("Frame")
		barBg.Name = "HpBg"
		barBg.AnchorPoint = Vector2.new(0.5, 0)
		barBg.Position = UDim2.new(0.5, 0, 0, 20)
		barBg.Size = UDim2.fromOffset(66, 8)
		barBg.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
		barBg.BorderSizePixel = 0
		barBg.Visible = false
		barBg.Parent = bg
		local barStroke = Instance.new("UIStroke")
		barStroke.Color = Color3.fromRGB(190, 168, 128)
		barStroke.Thickness = 1
		barStroke.Transparency = 0.35
		barStroke.Parent = barBg

		local barFill = Instance.new("Frame")
		barFill.Name = "HpFill"
		barFill.Size = UDim2.fromScale(1, 1)
		barFill.BackgroundColor3 = Color3.fromRGB(224, 178, 102)
		barFill.BorderSizePixel = 0
		barFill.Parent = barBg

		hpGui = bg; hpBg = barBg; hpFill = barFill; tagLabel = tl
	end

	local actor: Hero3DActor = {
		spec = spec,
		palette = pal,
		builtHeroId = "",
		builtSkinId = "",
		scaleMult = 1.0,
		model = model,
		rigFolder = rigFolder,
		weaponFolder = weaponFolder,
		skinFolder = skinFolder,
		shadowsFolder = shadowsFolder,
		worldRoot = worldRoot,
		inViewport = isVp,
		skinState = nil,
		highlight = hl,
		anchorPart = anchorPart,
		shadowPart = shadowPart,
		shadowGui = shGui,
		shadowOuter = shOuter,
		ringPart = ringPart,
		ringGui = ringGui,
		ringStroke = ringStroke,
		ringInner = ringInner,
		aimArrowL = aimArrowL,
		aimArrowR = aimArrowR,
		shieldRingPart = shieldRingPart,
		shieldRingGui = shieldRingGui,
		shieldStroke = shieldStroke,
		hpGui = hpGui,
		hpBg = hpBg,
		hpFill = hpFill,
		tagLabel = tagLabel,
		r15 = nil,
		fbParts = {},
		weaponParts = {},
		weaponTrail = nil,
		weaponTrail2 = nil,
		allEntries = {},
		moveParts = table.create(72),
		moveCFrames = table.create(72),
		curAnim = "Idle",
		animTime = 0,
		facing = 1,
		curYaw = math.atan2(-0.46, -0.88),
		aimYaw = math.atan2(-0.46, -0.88),
		flashTimer = 0,
		flashColor = Color3.new(1, 1, 1),
		hitstopTimer = 0,
		kbX = 0,
		kbZ = 0,
		squashX = 1,
		squashY = 1,
		lastAlpha = 0,
		showShield = false,
		visible = false,
	}

	rebuildHeroVisuals(actor, spec.id)
	local initSkinId = (spec :: any).SkinId or "default"
	actor.builtSkinId = initSkinId
	HeroVisualController.ApplySkin(actor, (spec :: any).SkinVisual)
	applyPaletteToActor(actor)
	return actor
end

function HeroModel3D.setSpec(actor: Hero3DActor, newSpec: EntitySpriteRegistry.EntitySpriteSpec, scaleMult: number?)
	local sc = scaleMult or 1.0
	local heroChanged = (actor.builtHeroId ~= newSpec.id)
	local targetSkinId = (newSpec :: any).SkinId or "default"
	local skinChanged = (actor.builtSkinId ~= targetSkinId)
	local paletteChanged = heroChanged
		or skinChanged
		or (actor.spec.AccentHex ~= newSpec.AccentHex)
		or (actor.spec.BodyBrightHex ~= newSpec.BodyBrightHex)
		or (actor.spec.BodyDarkHex ~= newSpec.BodyDarkHex)
		or (actor.spec.SecondaryHex ~= newSpec.SecondaryHex)

	actor.spec = newSpec
	actor.scaleMult = sc
	if paletteChanged then
		actor.palette = derivePalette(newSpec)
		if heroChanged then
			rebuildHeroVisuals(actor, newSpec.id)
		end
		if heroChanged or skinChanged then
			actor.builtSkinId = targetSkinId
			HeroVisualController.ApplySkin(actor, (newSpec :: any).SkinVisual)
			HeroVisualController.SetVisible(actor, actor.visible, nil)
		end
		applyPaletteToActor(actor)
	end
end

function HeroModel3D.triggerFlash(actor: Hero3DActor, duration: number?, color: Color3?)
	actor.flashTimer = duration or 0.085
	actor.flashColor = color or Color3.new(1, 1, 1)
	actor.squashX = 1.12
	actor.squashY = 0.90
end

function HeroModel3D.setHpAndTag(
	actor: Hero3DActor,
	showHp: boolean,
	hpRatio: number,
	hpColor: Color3?,
	showShield: boolean,
	tagText: string?,
	tagColor: Color3?,
	hasBloodShield: boolean?
)
	local anyShield = showShield or (hasBloodShield == true)
	actor.showShield = anyShield
	if actor.shieldRingGui.Enabled ~= (anyShield and actor.visible) then
		actor.shieldRingGui.Enabled = (anyShield and actor.visible)
	end
	if anyShield then
		local ringCol = if showShield then Color3.fromRGB(112, 240, 255) else Color3.fromRGB(255, 68, 118)
		if actor.shieldStroke.Color ~= ringCol then
			actor.shieldStroke.Color = ringCol
			local shFrame = actor.shieldStroke.Parent
			if shFrame and shFrame:IsA("Frame") then
				shFrame.BackgroundColor3 = ringCol
			end
		end
	end
	if not actor.hpGui then return end
	local hasTag = (tagText ~= nil and tagText ~= "")
	local needHud = actor.visible and (showHp or hasTag)
	if actor.hpGui.Enabled ~= needHud then
		actor.hpGui.Enabled = needHud
	end
	if not needHud then return end
	if actor.hpBg and actor.hpFill then
		actor.hpBg.Visible = showHp
		if showHp then
			actor.hpFill.Size = UDim2.fromScale(math.clamp(hpRatio, 0, 1), 1)
			if hpColor then actor.hpFill.BackgroundColor3 = hpColor end
		end
	end
	if actor.tagLabel then
		actor.tagLabel.Visible = hasTag
		if hasTag then
			if actor.tagLabel.Text ~= tagText then actor.tagLabel.Text = tagText :: string end
			if tagColor then actor.tagLabel.TextColor3 = tagColor end
		end
	end
end

function HeroModel3D.setVisible(actor: Hero3DActor, vis: boolean)
	if actor.visible == vis then return end
	actor.visible = vis
	actor.highlight.Enabled = vis and (not actor.inViewport)
	actor.shadowGui.Enabled = vis and (not actor.inViewport)
	actor.ringGui.Enabled = vis and (not actor.inViewport)
	actor.shieldRingGui.Enabled = vis and actor.showShield and (not actor.inViewport)
	if not vis then
		if actor.hpGui then actor.hpGui.Enabled = false end
		if actor.weaponTrail then actor.weaponTrail.Enabled = false end
		if actor.weaponTrail2 then actor.weaponTrail2.Enabled = false end
		local mp = actor.moveParts
		local mc = actor.moveCFrames
		table.clear(mp); table.clear(mc)
		local idx = 0
		for i = 1, #actor.allEntries do
			idx += 1; mp[idx] = actor.allEntries[i].part; mc[idx] = HIDE_CF
		end
		idx += 1; mp[idx] = actor.anchorPart; mc[idx] = HIDE_CF
		idx += 1; mp[idx] = actor.shadowPart; mc[idx] = HIDE_CF
		idx += 1; mp[idx] = actor.ringPart; mc[idx] = HIDE_CF
		idx += 1; mp[idx] = actor.aimArrowL; mc[idx] = HIDE_CF
		idx += 1; mp[idx] = actor.aimArrowR; mc[idx] = HIDE_CF
		idx += 1; mp[idx] = actor.shieldRingPart; mc[idx] = HIDE_CF
		HeroVisualController.SetVisible(actor, false, function(p: BasePart, cf: CFrame)
			idx += 1; mp[idx] = p; mc[idx] = cf
		end)
		actor.worldRoot:BulkMoveTo(mp, mc, Enum.BulkMoveMode.FireCFrameChanged)
	else
		HeroVisualController.SetVisible(actor, true, nil)
	end
end

function HeroModel3D.resetForPool(actor: Hero3DActor)
	actor.curAnim = "Idle"
	actor.animTime = 0
	actor.flashTimer = 0
	actor.hitstopTimer = 0
	actor.kbX = 0; actor.kbZ = 0
	actor.squashX = 1; actor.squashY = 1
	actor.showShield = false
	actor.lastAlpha = 0
	if actor.hpGui then actor.hpGui.Enabled = false end
	if actor.hpBg then actor.hpBg.Visible = false end
	if actor.tagLabel then actor.tagLabel.Visible = false end
	HeroModel3D.setVisible(actor, false)
end

function HeroModel3D.destroy(actor: Hero3DActor)
	HeroVisualController.Destroy(actor)
	if actor.model and actor.model.Parent then actor.model:Destroy() end
	if actor.shadowPart and actor.shadowPart.Parent then actor.shadowPart:Destroy() end
	if actor.ringPart and actor.ringPart.Parent then actor.ringPart:Destroy() end
	if actor.aimArrowL and actor.aimArrowL.Parent then actor.aimArrowL:Destroy() end
	if actor.aimArrowR and actor.aimArrowR.Parent then actor.aimArrowR:Destroy() end
	if actor.shieldRingPart and actor.shieldRingPart.Parent then actor.shieldRingPart:Destroy() end
end

local function lerpAngle(cur: number, target: number, alpha: number): number
	local diff = ((target - cur + math.pi) % (math.pi * 2)) - math.pi
	return cur + diff * math.clamp(alpha, 0, 1)
end

-- Reusable joint rotation table (zero allocations per frame!)
local jointRots: { [string]: CFrame } = {}
local solvedCF: { [string]: CFrame } = {}

function HeroModel3D.step(
	actor: Hero3DActor,
	dt: number,
	wx: number,
	wz: number,
	jumpY: number,
	animName: string,
	facing: number,
	clock: number,
	alphaOverride: number?,
	aimX: number?,
	aimZ: number?,
	vx: number?,
	vz: number?,
	groundLiftY: number?
)
	local wasHidden = not actor.visible
	if wasHidden then
		HeroModel3D.setVisible(actor, true)
	end

	local safeDt = math.clamp(dt, 0.0005, 0.1)
	if actor.curAnim ~= animName then
		actor.curAnim = animName
		actor.animTime = 0
	else
		actor.animTime += safeDt
	end
	actor.facing = if facing < 0 then -1 else 1

	local isAttack1 = (animName == "Attack1" or animName == "Attack")
	local isAttack2 = (animName == "Attack2")
	local isAttack3 = (animName == "Attack3")
	local isAttacking = isAttack1 or isAttack2 or isAttack3
	local isDashing = (animName == "Dash")
	local isDead = (animName == "Death")

	-- Compute smooth 360-degree facing yaw (local -Z points forward along (dx, 0, dz))
	local moveMagSq = (vx or 0) * (vx or 0) + (vz or 0) * (vz or 0)
	local hasAim = (aimX ~= nil and aimZ ~= nil and (aimX * aimX + aimZ * aimZ) > 0.01)

	if hasAim then
		local targetAimYaw = math.atan2(-(aimX :: number), -(aimZ :: number))
		actor.aimYaw = if wasHidden then targetAimYaw else lerpAngle(actor.aimYaw, targetAimYaw, 1 - math.exp(-24 * safeDt))
	end

	local targetBodyYaw = actor.curYaw
	if isAttacking and hasAim then
		targetBodyYaw = actor.aimYaw
	elseif moveMagSq > 0.45 then
		targetBodyYaw = math.atan2(-(vx :: number), -(vz :: number))
	elseif hasAim then
		targetBodyYaw = actor.aimYaw
	else
		targetBodyYaw = if actor.facing >= 0 then math.atan2(-0.46, -0.88) else math.atan2(0.46, -0.88)
		actor.aimYaw = targetBodyYaw
	end
	actor.curYaw = if wasHidden then targetBodyYaw else lerpAngle(actor.curYaw, targetBodyYaw, 1 - math.exp(-16 * safeDt))

	-- Compute full skeletal pose signals for all 14 R15 joints!
	-- Note on R15 shoulder Z axis: +Z brings Left arm DOWN toward torso, -Z brings Right arm DOWN toward torso!
	local bobY = 0
	local rootPitch = 0
	local extraRootYaw = 0
	local waistPitch, waistYaw, waistRoll = 0, 0, 0
	local neckPitch, neckYaw = 0, 0
	local lShX, lShY, lShZ = 0.16, 0, 0.42
	local lElbX = 0.34
	local rShX, rShY, rShZ = 0.36, -0.10, -0.34
	local rElbX = 0.48
	local lHipX, lKneeX, lAnkX = 0, 0, 0
	local rHipX, rKneeX, rAnkX = 0, 0, 0
	local wpnExtraYaw, wpnExtraPitch = 0, 0

	local isSeraph = (actor.builtHeroId == "hero_seraph")

	if animName == "Run" then
		local ph = clock * 13.0
		local s = math.sin(ph)
		local c = math.cos(ph)
		bobY = math.abs(c) * 0.28
		rootPitch = -0.14
		waistPitch = -0.10
		waistYaw = -s * 0.20
		neckPitch = 0.14
		lHipX = s * 0.72
		rHipX = -s * 0.72
		lKneeX = -math.max(0, -c) * 0.92 - 0.08
		rKneeX = -math.max(0, c) * 0.92 - 0.08
		lAnkX = -lKneeX * 0.35
		rAnkX = -rKneeX * 0.35
		lShX = -s * 0.62 + 0.16
		lElbX = 0.52 + math.max(0, -s) * 0.30
		rShX = s * 0.42 + 0.34
		rElbX = 0.48 + math.max(0, s) * 0.26
		lShZ = 0.38; rShZ = -0.34
	elseif isDashing then
		bobY = 0.22
		rootPitch = -0.36
		waistPitch = -0.20
		neckPitch = 0.34
		lHipX = 0.78; lKneeX = -0.75
		rHipX = -0.68; rKneeX = -0.42
		lShX = -0.72; lElbX = 0.55; lShZ = 0.28
		rShX = -0.48; rElbX = 0.42; rShZ = -0.24
		wpnExtraPitch = -0.40
	elseif isAttack1 then
		-- Combo Hit 1: Explosive Right-to-Left Diagonal Cleave!
		local t = math.clamp(actor.animTime / 0.22, 0, 1)
		local sw = if t < 0.20 then (t / 0.20) * -0.22 else (-0.22 + ((t - 0.20) / 0.80) * 1.22)
		local peak = math.sin(math.clamp(t, 0, 1) * math.pi)
		bobY = 0.14 * peak
		rootPitch = -0.16 * peak
		waistYaw = -0.65 + sw * 1.35
		waistPitch = -0.16 - 0.10 * peak
		neckYaw = -waistYaw * 0.55
		rShX = 1.25 - sw * 0.48
		rShY = -0.68 + sw * 1.55
		rShZ = -0.18 + sw * 0.42
		rElbX = 0.62 - peak * 0.44
		lShX = -0.30 - peak * 0.28; lElbX = 0.55; lShZ = 0.32
		lHipX = 0.36 * peak; rHipX = -0.30 * peak; lKneeX = -0.28 * peak
		wpnExtraYaw = -0.55 + sw * 1.25
		wpnExtraPitch = -0.28 - 0.45 * peak
	elseif isAttack2 then
		-- Combo Hit 2: Reverse Left-to-Right Backhand Cleave!
		local t = math.clamp(actor.animTime / 0.23, 0, 1)
		local sw = if t < 0.18 then (t / 0.18) * -0.18 else (-0.18 + ((t - 0.18) / 0.82) * 1.18)
		local peak = math.sin(math.clamp(t, 0, 1) * math.pi)
		bobY = 0.16 * peak
		rootPitch = -0.18 * peak
		waistYaw = 0.70 - sw * 1.44
		waistPitch = -0.14 - 0.10 * peak
		neckYaw = -waistYaw * 0.50
		rShX = 0.88 + sw * 0.48
		rShY = 0.85 - sw * 1.65
		rShZ = 0.22 - sw * 0.52
		rElbX = 0.56 - peak * 0.42
		lShX = 0.42 * peak; lElbX = 0.52; lShZ = 0.24
		lHipX = -0.32 * peak; rHipX = 0.38 * peak; rKneeX = -0.30 * peak
		wpnExtraYaw = 0.65 - sw * 1.45
		wpnExtraPitch = -0.22 - 0.40 * peak
	elseif isAttack3 then
		-- Combo Hit 3: Full 360-Degree Whirlwind Finisher Spin Lunge!
		local t = math.clamp(actor.animTime / 0.34, 0, 1)
		local easeSpin = 1 - (1 - t) * (1 - t) * (1 - t)
		local peak = math.sin(t * math.pi)
		extraRootYaw = easeSpin * math.pi * 2
		bobY = 0.38 * peak
		rootPitch = -0.22 * peak
		waistYaw = 0.42 * peak
		waistPitch = -0.18 * peak
		rShX = 1.32; rShY = 0.28; rShZ = 0.25
		rElbX = 0.18
		lShX = 0.75; lShZ = -0.22; lElbX = 0.35
		lHipX = 0.42 * peak; rHipX = -0.42 * peak; lKneeX = -0.36 * peak; rKneeX = -0.36 * peak
		wpnExtraPitch = -0.58
		wpnExtraYaw = 0.45
	elseif animName == "Hit" then
		rootPitch = 0.22
		waistPitch = 0.20
		lShX = -0.30; rShX = -0.30; lShZ = 0.32; rShZ = -0.32
		bobY = -0.12
	elseif isDead then
		local t = math.clamp(actor.animTime / 0.45, 0, 1)
		rootPitch = -1.48 * t
		bobY = -3.1 * t
		lShX = 0.4 * t; rShX = 0.4 * t; lShZ = 0.25; rShZ = -0.25
	else
		-- Heroic Relaxed Gothic Combat Stance (arms naturally lowered, weapon held ready forward!)
		local br = math.sin(clock * 2.6)
		bobY = br * 0.08
		waistPitch = br * 0.03
		neckPitch = -br * 0.02
		lShX = 0.18 + br * 0.04; lShZ = 0.44 - br * 0.03; lElbX = 0.36
		rShX = 0.38 - br * 0.04; rShZ = -0.34 + br * 0.03; rElbX = 0.52
	end

	if isSeraph and not isDead then
		lHipX = -0.22 + math.sin(clock * 3.0) * 0.08
		rHipX = -0.34 + math.cos(clock * 3.0) * 0.08
		lKneeX = -0.24; rKneeX = -0.32
	end

	local hoverY = if isSeraph and not isDead then (1.15 + math.sin(clock * 3.2) * 0.30) else 0
	local deckLift = groundLiftY or 0
	local totalLift = math.max(0, jumpY + hoverY)
	local sc = actor.scaleMult

	local mp = actor.moveParts
	local mc = actor.moveCFrames
	table.clear(mp); table.clear(mc)
	local n = 0
	local function push(p: BasePart, cf: CFrame)
		n += 1; mp[n] = p; mc[n] = cf
	end

	local rootBaseCF = CFrame.new(wx, deckLift + totalLift + bobY, wz) * CFrame.Angles(0, actor.curYaw + extraRootYaw, 0)
	local handCF_R: CFrame
	local handCF_L: CFrame
	local chestCF: CFrame
	local headCF: CFrame

	local r15 = actor.r15
	if r15 then
		-- Populate 14 joint local rotations
		jointRots.Waist = CFrame.Angles(waistPitch, waistYaw, waistRoll)
		jointRots.Neck = CFrame.Angles(neckPitch, neckYaw, 0)
		jointRots.LeftShoulder = CFrame.Angles(lShX, lShY, lShZ)
		jointRots.LeftElbow = CFrame.Angles(lElbX, 0, 0)
		jointRots.LeftWrist = CFrame.identity
		jointRots.RightShoulder = CFrame.Angles(rShX, rShY, rShZ)
		jointRots.RightElbow = CFrame.Angles(rElbX, 0, 0)
		jointRots.RightWrist = CFrame.Angles(wpnExtraPitch * 0.35, wpnExtraYaw * 0.35, 0)
		jointRots.LeftHip = CFrame.Angles(lHipX, 0, 0)
		jointRots.LeftKnee = CFrame.Angles(lKneeX, 0, 0)
		jointRots.LeftAnkle = CFrame.Angles(lAnkX, 0, 0)
		jointRots.RightHip = CFrame.Angles(rHipX, 0, 0)
		jointRots.RightKnee = CFrame.Angles(rKneeX, 0, 0)
		jointRots.RightAnkle = CFrame.Angles(rAnkX, 0, 0)

		-- Solve Forward Kinematics root -> leaves!
		local ltCF = rootBaseCF * r15.restLowerTorsoCF * CFrame.Angles(rootPitch, 0, 0)
		solvedCF.LowerTorso = ltCF
		push(r15.parts.LowerTorso, ltCF)

		for _, def in ipairs(R15_JOINT_DEFS) do
			local jName = def[1]
			local j = r15.joints[jName]
			if j then
				local pCF = solvedCF[j.parentName]
				if pCF then
					local cCF = pCF * j.parentJointCF * (jointRots[jName] or CFrame.identity) * j.childInvCF
					solvedCF[j.childName] = cCF
					push(j.childPart, cCF)
				end
			end
		end

		chestCF = solvedCF.UpperTorso or ltCF
		headCF = solvedCF.Head or (chestCF * CFrame.new(0, 1.8, 0))
		handCF_R = (solvedCF.RightHand or chestCF) * r15.rightGripCF * CFrame.Angles(wpnExtraPitch, wpnExtraYaw, 0)
		handCF_L = (solvedCF.LeftHand or chestCF) * r15.leftGripCF
	else
		-- Clean Fallback Mannequin Pose
		local fb = actor.fbParts
		local bodyCF = rootBaseCF * CFrame.new(0, 2.85 * sc, 0) * CFrame.Angles(rootPitch, 0, 0)
		chestCF = bodyCF * CFrame.new(0, 1.45 * sc, 0) * CFrame.Angles(waistPitch, waistYaw, 0)
		headCF = chestCF * CFrame.new(0, 2.15 * sc, 0) * CFrame.Angles(neckPitch, neckYaw, 0)
		local legL = bodyCF * CFrame.new(-0.58 * sc, -0.25 * sc, 0) * CFrame.Angles(lHipX, 0, 0)
		local legR = bodyCF * CFrame.new(0.58 * sc, -0.25 * sc, 0) * CFrame.Angles(rHipX, 0, 0)
		local armL = chestCF * CFrame.new(-1.35 * sc, 0.72 * sc, 0) * CFrame.Angles(lShX, lShY, -lShZ)
		local armR = chestCF * CFrame.new(1.35 * sc, 0.72 * sc, 0) * CFrame.Angles(rShX, rShY, -rShZ)
		push(fb.legL, legL * CFrame.new(0, -1.0 * sc, 0))
		push(fb.legR, legR * CFrame.new(0, -1.0 * sc, 0))
		push(fb.bootL, legL * CFrame.new(0, -2.1 * sc, -0.2 * sc))
		push(fb.bootR, legR * CFrame.new(0, -2.1 * sc, -0.2 * sc))
		push(fb.torso, chestCF)
		push(fb.chestRune, chestCF * CFrame.new(0, 0.1 * sc, -0.05 * sc))
		push(fb.pauldronL, chestCF * CFrame.new(-1.42 * sc, 1.05 * sc, 0))
		push(fb.pauldronR, chestCF * CFrame.new(1.42 * sc, 1.05 * sc, 0))
		push(fb.cloak, chestCF * CFrame.new(0, -0.65 * sc, 0.85 * sc) * CFrame.Angles(-0.22, 0, 0))
		push(fb.armL, armL * CFrame.new(0, -0.95 * sc, 0))
		push(fb.armR, armR * CFrame.new(0, -0.95 * sc, 0))
		push(fb.head, headCF)
		push(fb.eyeL, headCF * CFrame.new(-0.28 * sc, 0.12 * sc, -0.62 * sc))
		push(fb.eyeR, headCF * CFrame.new(0.28 * sc, 0.12 * sc, -0.62 * sc))
		handCF_L = armL * CFrame.new(0, -1.95 * sc, -0.20 * sc)
		handCF_R = armR * CFrame.new(0, -1.95 * sc, -0.25 * sc) * CFrame.Angles(wpnExtraPitch, wpnExtraYaw, 0)
	end

	-- Position Bespoke 3D Class Weapon(s) + Back Ornaments
	local wp = actor.weaponParts
	local hid = actor.builtHeroId
	if hid == "hero_cassian" then
		-- Sculpted Bloodborne Saw-Cleaver held cleanly forward + taut forged chain-barb trailing smoothly!
		local wCF = handCF_R * CFrame.Angles(-1.02, 0, -0.08)
		push(wp.wpnPommel, wCF * CFrame.new(0, -0.45, 0))
		push(wp.wpnHandle, wCF * CFrame.new(0, 0.32, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.wpnGuard, wCF * CFrame.new(0, 1.08, -0.14))
		push(wp.wpnHinge, wCF * CFrame.new(0, 1.18, 0.06))
		push(wp.wpnSpine, wCF * CFrame.new(0, 2.34, -0.06))
		push(wp.wpnBeak, wCF * CFrame.new(0, 3.85, -0.22) * CFrame.Angles(0.14, 0, 0))
		push(wp.wpnBackBevel, wCF * CFrame.new(0, 3.96, 0.06) * CFrame.Angles(0, math.pi, 0))
		push(wp.wpnTooth1, wCF * CFrame.new(0, 1.72, -0.34) * CFrame.Angles(math.pi, 0, 0))
		push(wp.wpnTooth2, wCF * CFrame.new(0, 2.32, -0.34) * CFrame.Angles(math.pi, 0, 0))
		push(wp.wpnTooth3, wCF * CFrame.new(0, 2.92, -0.34) * CFrame.Angles(math.pi, 0, 0))
		push(wp.wpnEdge, wCF * CFrame.new(0, 2.48, -0.32))
		local sw = math.sin(clock * 6.5) * 0.14
		local c1 = wCF * CFrame.new(0, -0.58, 0.06) * CFrame.Angles(2.85 + sw, 0, sw * 0.5)
		push(wp.chain1, c1 * CFrame.new(0, 0.26, 0))
		local c2 = c1 * CFrame.new(0, 0.52, 0) * CFrame.Angles(0.16 - sw * 0.6, 0, -sw * 0.4)
		push(wp.chain2, c2 * CFrame.new(0, 0.25, 0))
		local c3 = c2 * CFrame.new(0, 0.50, 0) * CFrame.Angles(0.12 + sw * 0.4, 0, 0)
		push(wp.chain3, c3 * CFrame.new(0, 0.24, 0))
		push(wp.chainBarb, c3 * CFrame.new(0, 0.72, 0))
		push(wp.chainEmber, c3 * CFrame.new(0, 0.66, -0.06))

	elseif hid == "hero_celeste" then
		local stCF = CFrame.new(handCF_R.Position) * CFrame.Angles(0, actor.curYaw + extraRootYaw, 0) * CFrame.Angles(-0.20 + wpnExtraPitch * 0.7, wpnExtraYaw * 0.7, -0.12)
		push(wp.staffShaft, stCF * CFrame.new(0, 1.35, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.staffCollar, stCF * CFrame.new(0, 3.72, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.staffButt, stCF * CFrame.new(0, -1.15, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		local top = stCF * CFrame.new(0, 4.32, 0) * CFrame.Angles(0, clock * 1.8, 0)
		push(wp.staffOrb, top * CFrame.Angles(0.35, math.rad(45), 0.35))
		push(wp.staffRing, top * CFrame.Angles(0, math.pi * 0.5, 0))
		push(wp.staffCrescentL, top * CFrame.new(-0.42, 0.04, 0) * CFrame.Angles(0, math.pi * 0.5, -0.24))
		push(wp.staffCrescentR, top * CFrame.new(0.42, 0.04, 0) * CFrame.Angles(0, -math.pi * 0.5, 0.24))
		local bCF = handCF_L * CFrame.new(-0.52, 0.92 + math.sin(clock * 3.8) * 0.18, -0.66) * CFrame.Angles(0.40, 0.32 + math.sin(clock * 1.8) * 0.16, 0)
		push(wp.bookSpine, bCF)
		push(wp.coverL, bCF * CFrame.new(-0.42, 0.06, 0) * CFrame.Angles(0, 0, -0.26))
		push(wp.coverR, bCF * CFrame.new(0.42, 0.06, 0) * CFrame.Angles(0, 0, 0.26))
		push(wp.pageL, bCF * CFrame.new(-0.40, 0.13, 0) * CFrame.Angles(0, 0, -0.26))
		push(wp.pageR, bCF * CFrame.new(0.40, 0.13, 0) * CFrame.Angles(0, 0, 0.26))
		push(wp.bookRune, bCF * CFrame.new(0, 0.40, 0) * CFrame.Angles(0.4, clock * 2.6, 0.4))

	elseif hid == "hero_aurelia" then
		local stCF = CFrame.new(handCF_R.Position) * CFrame.Angles(0, actor.curYaw + extraRootYaw, 0) * CFrame.Angles(-0.18 + wpnExtraPitch * 0.7, wpnExtraYaw * 0.7, -0.10)
		push(wp.astShaft, stCF * CFrame.new(0, 1.38, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.astCollar, stCF * CFrame.new(0, 3.82, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		local top = stCF * CFrame.new(0, 4.48, 0) * CFrame.Angles(0, clock * 1.4, 0)
		push(wp.astFrame, top * CFrame.Angles(0, 0, math.rad(45)))
		push(wp.astCore, top)
		push(wp.astRayTop, top * CFrame.new(0, 0.82, 0))
		push(wp.astRayBot, top * CFrame.new(0, -0.68, 0) * CFrame.Angles(math.pi, 0, 0))
		push(wp.astRayL, top * CFrame.new(-0.74, 0, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.astRayR, top * CFrame.new(0.74, 0, 0) * CFrame.Angles(0, 0, -math.pi * 0.5))
		for k = 1, 3 do
			local a = clock * 2.0 + (k - 1) * (math.pi * 2 / 3)
			local rCF = chestCF * CFrame.new(math.cos(a) * 2.25, 0.88 + math.sin(a) * 0.96, 1.15) * CFrame.Angles(0, 0, a + 0.78)
			push(wp["runeFrame" .. tostring(k)], rCF)
			push(wp["rune" .. tostring(k)], rCF)
		end

	elseif hid == "hero_corvin" then
		local rCF = handCF_R * CFrame.Angles(-0.82, 0, -0.06)
		push(wp.rPommel, rCF * CFrame.new(0, -0.36, 0))
		push(wp.rHilt, rCF * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.rGuard, rCF * CFrame.new(0, 0.60, 0))
		push(wp.rBladeBase, rCF * CFrame.new(0, 1.42, 0))
		push(wp.rBladeTip, rCF * CFrame.new(0, 2.86, 0))
		push(wp.rEdge, rCF * CFrame.new(0, 1.92, -0.14))
		local lCF = handCF_L * CFrame.Angles(-0.76 + wpnExtraPitch * 0.5, -wpnExtraYaw * 0.5, 0.10)
		push(wp.lPommel, lCF * CFrame.new(0, -0.32, 0))
		push(wp.lHilt, lCF * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.lGuard, lCF * CFrame.new(0, 0.55, 0))
		push(wp.lBladeBase, lCF * CFrame.new(0, 1.24, 0))
		push(wp.lBladeTip, lCF * CFrame.new(0, 2.46, 0))
		push(wp.lEdge, lCF * CFrame.new(0, 1.66, -0.12))

	elseif hid == "hero_veyla" then
		local stCF = CFrame.new(handCF_R.Position) * CFrame.Angles(0, actor.curYaw + extraRootYaw, 0) * CFrame.Angles(-0.20 + wpnExtraPitch * 0.7, wpnExtraYaw * 0.7, -0.12)
		push(wp.iceShaft, stCF * CFrame.new(0, 1.38, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.iceCollar, stCF * CFrame.new(0, 3.82, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		local top = stCF * CFrame.new(0, 4.55, 0) * CFrame.Angles(0, clock * 1.6, 0)
		push(wp.iceSpireA, top * CFrame.new(0, 0.18, 0))
		push(wp.iceSpireB, top * CFrame.new(0, 0.18, 0) * CFrame.Angles(0, math.pi, 0))
		push(wp.iceCore, top * CFrame.new(0, 0.08, 0) * CFrame.Angles(0, math.rad(45), 0))
		push(wp.iceProngL, top * CFrame.new(-0.42, -0.22, 0) * CFrame.Angles(0, math.pi * 0.5, 0.28))
		push(wp.iceProngR, top * CFrame.new(0.42, -0.22, 0) * CFrame.Angles(0, -math.pi * 0.5, -0.28))
		for k = 1, 2 do
			local a = clock * 2.4 + (k - 1) * math.pi
			local sCF = chestCF * CFrame.new(math.cos(a) * 2.15, 0.78 + math.sin(a * 1.5) * 0.42, 0.95) * CFrame.Angles(0.20, a, 0.28)
			push(wp["shard" .. tostring(k)], sCF)
			push(wp["shardCore" .. tostring(k)], sCF)
		end

	elseif hid == "hero_mordecai" then
		local stCF = CFrame.new(handCF_R.Position) * CFrame.Angles(0, actor.curYaw + extraRootYaw, 0) * CFrame.Angles(-0.22 + wpnExtraPitch * 0.7, wpnExtraYaw * 0.7, -0.10)
		push(wp.plagueShaft, stCF * CFrame.new(0, 1.15, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.plagueBand, stCF * CFrame.new(0, 3.45, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		local tip = stCF * CFrame.new(0, 3.82, -0.35)
		push(wp.plagueHookA, stCF * CFrame.new(0, 3.92, -0.16))
		push(wp.plagueHookB, tip * CFrame.new(0, 0.25, -0.34))
		local sway = math.sin(clock * 4.4) * 0.22
		local bellCF = tip * CFrame.new(0, -0.12, -0.78) * CFrame.Angles(sway, 0, sway * 0.5)
		push(wp.bellChain, bellCF * CFrame.new(0, -0.30, 0))
		local cageCF = bellCF * CFrame.new(0, -0.96, 0)
		push(wp.bellCap, cageCF * CFrame.new(0, 0.42, 0) * CFrame.Angles(0, math.rad(45), 0))
		push(wp.bellRingTop, cageCF * CFrame.new(0, 0.26, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.bellRingBot, cageCF * CFrame.new(0, -0.30, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.bellRibA, cageCF)
		push(wp.bellRibB, cageCF)
		push(wp.bellCore, cageCF)
		local vCF = handCF_L * CFrame.new(0, -0.14, -0.32)
		push(wp.vialNeck, vCF * CFrame.new(0, 0.40, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.vialBand, vCF * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.vialGlass, vCF)
		push(wp.vialCore, vCF)

	elseif hid == "hero_brand" then
		local mCF = handCF_R * CFrame.Angles(-0.98, 0, -0.08)
		push(wp.macePommel, mCF * CFrame.new(0, -0.82, 0))
		push(wp.maceShaft, mCF * CFrame.new(0, 0.95, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.maceCollar, mCF * CFrame.new(0, 2.22, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		local headCF2 = mCF * CFrame.new(0, 2.95, 0)
		push(wp.maceCore, headCF2)
		push(wp.maceFlange1, headCF2 * CFrame.new(0, 0, -0.32))
		push(wp.maceFlange2, headCF2 * CFrame.new(0, 0, 0.32) * CFrame.Angles(0, math.pi, 0))
		push(wp.maceFlange3, headCF2 * CFrame.new(-0.32, 0, 0) * CFrame.Angles(0, math.pi * 0.5, 0))
		push(wp.maceFlange4, headCF2 * CFrame.new(0.32, 0, 0) * CFrame.Angles(0, -math.pi * 0.5, 0))
		push(wp.maceSpire, headCF2 * CFrame.new(0, 0.88, 0) * CFrame.Angles(0, math.rad(45), 0))
		push(wp.maceGlow, headCF2 * CFrame.Angles(0, math.rad(45), 0))
		local shCF = handCF_L * CFrame.new(-0.34, 0.48, -0.26) * CFrame.Angles(0, 0.36, 0.08)
		push(wp.shieldBody, shCF)
		push(wp.shieldTipA, shCF * CFrame.new(0, -1.78, 0.505) * CFrame.Angles(math.pi, 0, 0))
		push(wp.shieldTipB, shCF * CFrame.new(0, -1.78, -0.505) * CFrame.Angles(math.pi, math.pi, 0))
		push(wp.shieldRimTop, shCF * CFrame.new(0, 1.14, 0))
		push(wp.shieldRimL, shCF * CFrame.new(0, 0, -1.02))
		push(wp.shieldRimR, shCF * CFrame.new(0, 0, 1.02))
		push(wp.shieldBoss, shCF * CFrame.new(-0.08, 0.14, 0))
		push(wp.shieldCrossV, shCF * CFrame.new(-0.04, -0.24, 0))
		push(wp.shieldCrossH, shCF * CFrame.new(-0.04, 0.28, 0))

	elseif hid == "hero_soren" then
		local rCF = handCF_R * CFrame.Angles(-0.88, 0, -0.08)
		push(wp.censerPommel, rCF * CFrame.new(0, -0.62, 0))
		push(wp.censerRod, rCF * CFrame.new(0, 0.72, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.censerHook, rCF * CFrame.new(0, 2.08, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		local sw = math.sin(clock * 5.2) * 0.26
		local c1 = rCF * CFrame.new(0, 2.18, -0.18) * CFrame.Angles(0.45 + sw, 0, sw * 0.45)
		push(wp.censerChain1, c1 * CFrame.new(0, 0.30, 0))
		local c2 = c1 * CFrame.new(0, 0.60, 0) * CFrame.Angles(0.18 - sw * 0.4, 0, -sw * 0.3)
		push(wp.censerChain2, c2 * CFrame.new(0, 0.30, 0))
		local bowlCF = c2 * CFrame.new(0, 0.96, 0)
		push(wp.censerBowl, bowlCF * CFrame.new(0, -0.24, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.censerRim, bowlCF * CFrame.new(0, 0.32, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.censerRibA, bowlCF * CFrame.new(0, 0.06, 0))
		push(wp.censerRibB, bowlCF * CFrame.new(0, 0.06, 0))
		push(wp.censerCrown, bowlCF * CFrame.new(0, 0.62, 0) * CFrame.Angles(0, math.rad(45), 0))
		push(wp.censerFlame, bowlCF * CFrame.new(0, 0.08, 0))
		push(wp.censerCore, bowlCF * CFrame.new(0, 0.08, 0))

	elseif hid == "hero_dracul" then
		local sCF = handCF_R * CFrame.Angles(-0.56, 0, -0.08)
		push(wp.saberPommel, sCF * CFrame.new(0, -0.52, 0))
		push(wp.saberHilt, sCF * CFrame.new(0, 0.16, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.saberGuardC, sCF * CFrame.new(0, 0.86, 0))
		push(wp.saberWingL, sCF * CFrame.new(0, 1.02, -0.52) * CFrame.Angles(0.32, 0, 0))
		push(wp.saberWingR, sCF * CFrame.new(0, 1.02, 0.52) * CFrame.Angles(-0.32, math.pi, 0))
		push(wp.saberBlade, sCF * CFrame.new(0, 2.48, 0))
		push(wp.saberTip, sCF * CFrame.new(0, 4.68, 0))
		push(wp.saberEdge, sCF * CFrame.new(0, 2.66, -0.22))
		push(wp.saberFuller, sCF * CFrame.new(0, 2.38, 0))

	else
		local scCF = CFrame.new(handCF_R.Position) * CFrame.Angles(0, actor.curYaw + extraRootYaw, 0) * CFrame.Angles(-0.22 + wpnExtraPitch * 0.7, wpnExtraYaw * 0.7, -0.12)
		push(wp.scepShaft, scCF * CFrame.new(0, 1.22, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		push(wp.scepCollar, scCF * CFrame.new(0, 3.45, 0) * CFrame.Angles(0, 0, math.pi * 0.5))
		local orbCF = scCF * CFrame.new(0, 3.96, 0) * CFrame.Angles(0, clock * 1.9, 0)
		push(wp.scepOrb, orbCF)
		push(wp.scepHornL, orbCF * CFrame.new(-0.44, 0.14, 0) * CFrame.Angles(0, math.pi * 0.5, -0.24))
		push(wp.scepHornR, orbCF * CFrame.new(0.44, 0.14, 0) * CFrame.Angles(0, -math.pi * 0.5, 0.24))
		local hCF = headCF * CFrame.new(0, 1.38, 0.25) * CFrame.Angles(-0.22, clock * 1.1, 0)
		push(wp.haloBar1, hCF * CFrame.new(0, 0, -0.74))
		push(wp.haloBar2, hCF * CFrame.new(0, 0, 0.74))
		push(wp.haloBar3, hCF * CFrame.new(-0.74, 0, 0))
		push(wp.haloBar4, hCF * CFrame.new(0.74, 0, 0))
		local beat = math.sin(clock * 4.0) * 0.14
		local l1CF = chestCF * CFrame.new(-2.22, 1.62, 1.00) * CFrame.Angles(0.08, 0.18 + beat, -0.42) * CFrame.Angles(0, -math.pi * 0.5, 0)
		local r1CF = chestCF * CFrame.new(2.22, 1.62, 1.00) * CFrame.Angles(0.08, -0.18 - beat, 0.42) * CFrame.Angles(0, math.pi * 0.5, 0)
		push(wp.wingL1, l1CF)
		push(wp.wingR1, r1CF)
		push(wp.wingEdgeL1, l1CF * CFrame.new(0, -0.22, 0.02))
		push(wp.wingEdgeR1, r1CF * CFrame.new(0, -0.22, 0.02))
		push(wp.wingL2, chestCF * CFrame.new(-2.02, 0.72, 1.10) * CFrame.Angles(0.06, 0.20 + beat * 0.8, -0.16) * CFrame.Angles(0, -math.pi * 0.5, 0))
		push(wp.wingR2, chestCF * CFrame.new(2.02, 0.72, 1.10) * CFrame.Angles(0.06, -0.20 - beat * 0.8, 0.16) * CFrame.Angles(0, math.pi * 0.5, 0))
		push(wp.wingL3, chestCF * CFrame.new(-1.62, -0.16, 1.18) * CFrame.Angles(0.04, 0.22 + beat * 0.6, 0.12) * CFrame.Angles(0, -math.pi * 0.5, 0))
		push(wp.wingR3, chestCF * CFrame.new(1.62, -0.16, 1.18) * CFrame.Angles(0.04, -0.22 - beat * 0.6, -0.12) * CFrame.Angles(0, math.pi * 0.5, 0))
	end

	-- Position Stage 5 Skin 3D Silhouette Attachments & Underfoot Aura Ring!
	HeroVisualController.StepAttachments(
		actor,
		push,
		headCF,
		chestCF,
		handCF_R,
		wx,
		wz,
		clock,
		animName == "Run",
		isDashing,
		deckLift
	)

	-- Enable blazing weapon Trails ONLY during attacks & dashes (maximum impact, zero clutter when idle!)
	local wantTrail = actor.visible and (not actor.inViewport) and (isAttacking or isDashing)
	if actor.weaponTrail and actor.weaponTrail.Enabled ~= wantTrail then
		actor.weaponTrail.Enabled = wantTrail
	end
	if actor.weaponTrail2 and actor.weaponTrail2.Enabled ~= wantTrail then
		actor.weaponTrail2.Enabled = wantTrail
	end

	-- Overhead Anchor, Contact Shadow, Underfoot Vigil Ring, Aim Chevron & Shield Ring (lifted cleanly onto elevated 3D bridges!)
	push(actor.anchorPart, CFrame.new(wx, deckLift + totalLift, wz))

	if actor.inViewport then
		push(actor.shadowPart, HIDE_CF)
		push(actor.ringPart, HIDE_CF)
		push(actor.aimArrowL, HIDE_CF)
		push(actor.aimArrowR, HIDE_CF)
		push(actor.shieldRingPart, HIDE_CF)
	else
		local liftShrink = math.clamp(1.0 - totalLift * 0.10, 0.48, 1.0)
		push(actor.shadowPart, CFrame.new(wx, 0.255 + deckLift, wz))
		actor.shadowOuter.Size = UDim2.fromScale(0.84 * liftShrink, 0.84 * liftShrink)
		actor.shadowOuter.BackgroundTransparency = math.clamp(0.36 + totalLift * 0.10, 0.34, 0.78)

		push(actor.ringPart, CFrame.new(wx, 0.260 + deckLift, wz) * CFrame.Angles(0, clock * 0.55, 0))

		local aimRoot = CFrame.new(wx, 0.285 + deckLift, wz) * CFrame.Angles(0, actor.aimYaw, 0) * CFrame.new(0, 0, -4.15 * sc)
		push(actor.aimArrowL, aimRoot * CFrame.new(-0.42 * sc, 0, 0.40 * sc) * CFrame.Angles(0, -0.68, 0))
		push(actor.aimArrowR, aimRoot * CFrame.new(0.42 * sc, 0, 0.40 * sc) * CFrame.Angles(0, 0.68, 0))

		if actor.showShield then
			push(actor.shieldRingPart, CFrame.new(wx, 0.280 + deckLift + math.sin(clock * 5.0) * 0.04, wz) * CFrame.Angles(0, -clock * 1.1, 0))
		else
			push(actor.shieldRingPart, HIDE_CF)
		end
	end

	-- Single ultra-fast C++ batch commit for ALL R15 limbs + weapon + skin attachments + ground rings!
	actor.worldRoot:BulkMoveTo(mp, mc, Enum.BulkMoveMode.FireCFrameChanged)

	-- Crisp Highlight Hit-Flash & Dash Rim Boost (preserves PBR shading when idle/running!)
	local baseFill = if actor.r15 then 0.98 else 0.88
	if actor.flashTimer > 0 then
		actor.flashTimer = math.max(0, actor.flashTimer - safeDt)
		if actor.flashTimer > 0 then
			actor.highlight.FillColor = actor.flashColor
			actor.highlight.FillTransparency = 0.28
			actor.highlight.OutlineColor = Color3.new(1, 1, 1)
			actor.highlight.OutlineTransparency = 0.0
		else
			actor.highlight.FillColor = actor.palette.accent
			actor.highlight.FillTransparency = baseFill
			actor.highlight.OutlineColor = actor.palette.outline
			actor.highlight.OutlineTransparency = 0.34
		end
	elseif isDashing or isAttack3 then
		actor.highlight.FillColor = if isAttack3 then Color3.fromRGB(255, 58, 92) else actor.palette.secondary
		actor.highlight.FillTransparency = 0.72
		actor.highlight.OutlineColor = actor.palette.outline
		actor.highlight.OutlineTransparency = 0.14
	else
		if actor.highlight.FillTransparency < baseFill - 0.05 then
			actor.highlight.FillColor = actor.palette.accent
			actor.highlight.FillTransparency = baseFill
			actor.highlight.OutlineColor = actor.palette.outline
			actor.highlight.OutlineTransparency = 0.34
		end
	end

	-- Invulnerability blink transparency
	local tr = alphaOverride or 0
	if math.abs(tr - actor.lastAlpha) > 0.02 then
		actor.lastAlpha = tr
		for i = 1, #actor.allEntries do
			local ent = actor.allEntries[i]
			ent.part.Transparency = math.clamp(ent.baseTrans + tr * (1 - ent.baseTrans), 0, 0.92)
		end
	end
end

return HeroModel3D
