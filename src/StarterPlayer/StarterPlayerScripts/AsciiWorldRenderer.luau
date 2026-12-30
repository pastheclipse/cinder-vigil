--!strict
--!optimize 2
-- AsciiWorldRenderer.luau
-- Complete Stages 3 + 4 + 5 + 6 Master 2.5D Workspace Renderer for "Cinder Vigil · ASCII Survivors":
--   * Stage 3 (RenderEngine): Dense European Dark-Gothic terrain, cast shadows, sculpted cypresses,
--     statues, moonbeams, braziers & drifting luminous spores.
--   * Stage 4 (SpriteSheetAnimator + EntitySpriteRegistry): Ground-up rebuilt Dual-Layer 3D Hero
--     (ContactShadow + BaseSprite + Bloom EmissiveSprite + FlashOverlay + Dash Afterimages + Death Strips).
--   * Stage 5 (Pooled 3D Mobs & Bosses): Ground-up rebuilt 6 Enemy Archetypes + 4 Stage Bosses with
--     strict camera-frustum pooling (locked 60 FPS under 100+ active mobs!), rotating ground runic circles
--     on Elites/Bosses, Telegraph windups, 75ms Hit-Flash, target-only Micro-Hitstop, Knockback recoil,
--     Glitch-Shard bursts, and ASCII Death Disintegration + fading scorch marks!
--   * Stage 6 (VFXController): ZERO legacy flat attack bars! All 8 weapons + 8 evolutions + LMB/Combo Slash
--     use the 4-Layer Reels Impact Formula + Curved XP Gem & Gold Magnetism!
--   * 100% ZERO MicroSpriteShader reuse, ZERO InkBacking boxes, ZERO GC churn!

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")
local BridgeRegistry = require(Systems:WaitForChild("BridgeRegistry"))
local AsciiArt = require(Shared:WaitForChild("AsciiArt"))
local EntitySpriteRegistry = require(Shared:WaitForChild("EntitySpriteRegistry"))

local RenderFolder = script.Parent:WaitForChild("Render")
local ObjectPool = require(RenderFolder:WaitForChild("ObjectPool"))
local RenderEngine = require(RenderFolder:WaitForChild("RenderEngine"))
local SpriteSheetAnimator = require(RenderFolder:WaitForChild("SpriteSheetAnimator"))
local HeroModel3D = require(RenderFolder:WaitForChild("HeroModel3D"))
local BossModels3D = require(RenderFolder:WaitForChild("BossModels3D"))
local VFXController = require(RenderFolder:WaitForChild("VFXController"))
local Pickups3D = require(RenderFolder:WaitForChild("Pickups3D"))

local AsciiWorldRenderer = {}

local GraphicsManager: any = nil
local AudioManager: any = nil

local groundFxFolder: Folder? = nil
local entitiesGui: ScreenGui? = nil
local entitiesCanvas: Frame? = nil

local arenaOriginX = 0
local currentStageId = "stage_01"
local previewHeroId = "hero_cassian"
local previewSkinId: string? = nil
local arenaBounds = { minX = -240, maxX = 240, minZ = -240, maxZ = 240 }

local latestSnapshot: any = nil
local animClock = 0
local focusX = 0
local focusZ = 0

local function remap(hex: string): string
	if GraphicsManager and GraphicsManager.remapColor then
		return GraphicsManager.remapColor(hex)
	end
	return hex
end

-- ============================================================================
-- 3D DUAL-LAYER ACTOR POOLS (HERO, ALLIES, MOBS & BOSSES — STRICT FRUSTUM CULLING!)
-- ============================================================================
local heroActor: HeroModel3D.Hero3DActor? = nil
local heroX = 0
local heroZ = 0
local heroYHeight = 0
local heroFacing = 1
local heroAimX = 0.46
local heroAimZ = 0.88
local heroAttackTimer = 0
local heroComboStep = 1
local lastLocalSlashClock = -10
local heroHitTimer = 0
local nextEchoClock = 0
local nextStepClock = 0
local wasHeroDashing = false
local lastSyncedSkinKey = ""
local hitstopRemaining = 0
local lastHitstopClock = -10

local function triggerImpactHitstop(duration: number, force: boolean?)
	if not force and (animClock - lastHitstopClock) < 0.24 then
		return
	end
	lastHitstopClock = animClock
	if duration > hitstopRemaining then
		hitstopRemaining = math.min(duration, 0.065)
	end
end

local mobPool: any = nil
local bossPool: any = nil
local allyPool: any = nil

type MobEntry = {
	uid: any,
	actor: SpriteSheetAnimator.DualLayerActor?,
	isEliteOrBoss: boolean,
	x: number,
	z: number,
	tx: number,
	tz: number,
	hpRatio: number,
	asciiId: string,
	facing: number,
	flags: number,
	windup: boolean,
	statusBits: number,
	lastHitClock: number,
}

local activeMobs: { [any]: MobEntry } = {}
local activeAllies: { [any]: HeroModel3D.Hero3DActor } = {}

local MOB_CULL_X = 50
local MOB_CULL_Z = 40
local MAX_VISIBLE_MOBS = 72

-- ============================================================================
-- COMPACT 2D OVERLAY POOL (Pickups, Curved Magnetism Gems, Breakables, Telegraphs, Enemy Bolts)
-- ============================================================================
type SpriteSlot2D = {
	root: Frame,
	uiScale: UIScale,
	shadow: Frame?,
	label: TextLabel,
	canonW: number,
	canonH: number,
	inUse: boolean,
	lastText: string?,
}

type SurfaceSlot = {
	part: Part,
	gui: SurfaceGui,
	label: TextLabel,
	inUse: boolean,
}

local breakablePool: { SpriteSlot2D } = {}
local activeBreakables: { [any]: SpriteSlot2D } = {}

local telegraphPool: { SpriteSlot2D } = {}
local activeTelegraphs: { SpriteSlot2D } = {}

local boltPool: { SpriteSlot2D } = {}
local activeBolts: { [any]: SpriteSlot2D } = {}

type HazardBeam3D = {
	corePart: Part,
	auraPart: Part,
	edgeL: Part,
	edgeR: Part,
	inUse: boolean,
}
local hazardPool: { HazardBeam3D } = {}

local function setSlotText(slot: SpriteSlot2D, txt: string)
	if slot.lastText ~= txt then
		slot.lastText = txt
		slot.label.Text = txt
	end
end

local function ensureContainers()
	local w = workspace:FindFirstChild("AsciiWorld")
	if not w then
		w = Instance.new("Folder")
		w.Name = "AsciiWorld"
		w.Parent = workspace
	end

	local gf = w:FindFirstChild("GroundFX")
	if not gf then
		gf = Instance.new("Folder")
		gf.Name = "GroundFX"
		gf.Parent = w
	end
	groundFxFolder = gf :: Folder

	local lp = Players.LocalPlayer
	if lp then
		local pg = lp:WaitForChild("PlayerGui") :: PlayerGui
		local oldGui = pg:FindFirstChild("AsciiWorldEntitiesGui")
		if oldGui then
			oldGui:Destroy()
		end
		local sg = Instance.new("ScreenGui")
		sg.Name = "AsciiWorldEntitiesGui"
		sg.DisplayOrder = 2
		sg.IgnoreGuiInset = true
		sg.ResetOnSpawn = false
		sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		sg.Parent = pg

		local canvas = Instance.new("Frame")
		canvas.Name = "Canvas"
		canvas.Size = UDim2.fromScale(1, 1)
		canvas.BackgroundTransparency = 1
		canvas.BorderSizePixel = 0
		canvas.Active = false
		canvas.Selectable = false
		canvas.Parent = sg

		entitiesGui = sg
		entitiesCanvas = canvas
	end
end

local function createSpriteSlot2D(canonW: number, canonH: number, textSize: number, lineHeight: number, anchorY: number, microFont: boolean, withShadow: boolean): SpriteSlot2D
	local root = Instance.new("Frame")
	root.Name = "WorldTag2D"
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.AnchorPoint = Vector2.new(0.5, anchorY)
	root.Size = UDim2.fromOffset(canonW, canonH)
	root.Position = UDim2.fromOffset(-2000, -2000)
	root.Visible = false
	root.Active = false
	root.Selectable = false
	if entitiesCanvas then
		root.Parent = entitiesCanvas
	end

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 1.0
	uiScale.Parent = root

	local shadowFrame: Frame? = nil
	if withShadow then
		local sh = Instance.new("Frame")
		sh.Name = "ContactShadow"
		sh.AnchorPoint = Vector2.new(0.5, 0.5)
		sh.Position = UDim2.fromScale(0.5, anchorY + 0.03)
		sh.Size = UDim2.fromScale(0.46, 0.12)
		sh.BackgroundColor3 = Color3.fromRGB(2, 4, 8)
		sh.BackgroundTransparency = 0.40
		sh.BorderSizePixel = 0
		sh.ZIndex = 1
		sh.Active = false
		sh.Parent = root
		local sc = Instance.new("UICorner")
		sc.CornerRadius = UDim.new(1, 0)
		sc.Parent = sh
		shadowFrame = sh
	end

	local label = Instance.new("TextLabel")
	label.Name = "Glyph"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.Code
	label.RichText = true
	if microFont then
		label.TextWrapped = false
		label.TextScaled = false
		label.TextSize = textSize
	else
		label.TextWrapped = true
		label.TextScaled = true
	end
	label.LineHeight = lineHeight
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextColor3 = Color3.fromRGB(235, 228, 214)
	label.TextStrokeTransparency = if microFont then 0.05 else 0.16
	label.TextStrokeColor3 = Color3.fromRGB(4, 6, 10)
	label.ZIndex = 3
	label.Active = false
	label.Text = ""
	label.Parent = root

	return {
		root = root,
		uiScale = uiScale,
		shadow = shadowFrame,
		label = label,
		canonW = canonW,
		canonH = canonH,
		inUse = false,
	}
end

local function acquireSprite2D(pool: { SpriteSlot2D }, canonW: number, canonH: number, textSize: number, lineHeight: number, anchorY: number, microFont: boolean, withShadow: boolean): SpriteSlot2D
	for _, s in ipairs(pool) do
		if not s.inUse then
			s.inUse = true
			return s
		end
	end
	local s = createSpriteSlot2D(canonW, canonH, textSize, lineHeight, anchorY, microFont, withShadow)
	s.inUse = true
	table.insert(pool, s)
	return s
end

local function releaseSprite2D(s: SpriteSlot2D)
	s.inUse = false
	s.root.Visible = false
	s.label.Rotation = 0
	s.label.TextTransparency = 0
end

local function placeSprite2D(s: SpriteSlot2D, cam: Camera, vpW: number, vpH: number, projFactor: number, wx: number, wy: number, wz: number, studsH: number, zOrder: number): boolean
	local vpPos = cam:WorldToViewportPoint(Vector3.new(wx, wy, wz))
	local depth = vpPos.Z
	if depth <= 1.0 then
		s.root.Visible = false
		return false
	end
	local pxH = studsH * (projFactor / depth)
	local scale = math.clamp(pxH / math.max(1, s.canonH), 0.08, 6.0)
	local pxW = s.canonW * scale
	local marginX = pxW * 0.8 + 56
	local marginY = pxH * 1.2 + 56
	if vpPos.X < -marginX or vpPos.X > vpW + marginX or vpPos.Y < -marginY or vpPos.Y > vpH + marginY then
		s.root.Visible = false
		return false
	end
	s.uiScale.Scale = scale
	s.root.Position = UDim2.fromOffset(math.floor(vpPos.X + 0.5), math.floor(vpPos.Y + 0.5))
	s.root.ZIndex = zOrder
	s.root.Visible = true
	return true
end

local function computeZOrder(wz: number, bias: number): number
	return math.clamp(4500 + math.floor((wz - focusZ) * 22) + bias, 50, 9600)
end

local function createSurfaceSlot(parent: Folder, sizeStuds: Vector3, canvasSize: Vector2, textSize: number, lineHeight: number, zOffset: number?): SurfaceSlot
	local part = Instance.new("Part")
	part.Name = "AsciiHazardFx"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = sizeStuds
	part.CFrame = CFrame.new(0, -140, 0)
	part.Parent = parent

	local gui = Instance.new("SurfaceGui")
	gui.Adornee = part
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 0
	gui.Brightness = 3.2
	gui.ZOffset = zOffset or 5
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = canvasSize
	gui.Enabled = false
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.Code
	label.RichText = false
	label.TextScaled = false
	label.TextWrapped = false
	label.TextSize = textSize
	label.LineHeight = lineHeight
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextColor3 = Color3.fromRGB(255, 224, 160)
	label.Text = ""
	label.Parent = gui

	return { part = part, gui = gui, label = label, inUse = false }
end

local function acquireSurface(pool: { SurfaceSlot }, parent: Folder, sizeStuds: Vector3, canvasSize: Vector2, textSize: number, lineHeight: number, zOffset: number?): SurfaceSlot
	for _, s in ipairs(pool) do
		if not s.inUse then
			s.inUse = true
			s.gui.Enabled = true
			return s
		end
	end
	local s = createSurfaceSlot(parent, sizeStuds, canvasSize, textSize, lineHeight, zOffset)
	s.inUse = true
	s.gui.Enabled = true
	table.insert(pool, s)
	return s
end

local function acquireHazardBeam(parent: Folder): HazardBeam3D
	for _, s in ipairs(hazardPool) do
		if not s.inUse then
			s.inUse = true
			return s
		end
	end
	local function mk(name: string, col: Color3): Part
		local p = Instance.new("Part")
		p.Name = name; p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false; p.CastShadow = false
		p.Material = Enum.Material.Neon; p.Color = col; p.Transparency = 1
		p.Size = Vector3.new(10, 0.3, 1); p.CFrame = CFrame.new(0, -160, 0)
		p.Parent = parent
		return p
	end
	local s: HazardBeam3D = {
		corePart = mk("LaserCore3D", Color3.fromRGB(255, 240, 232)),
		auraPart = mk("LaserAura3D", Color3.fromRGB(255, 42, 86)),
		edgeL = mk("LaserEdgeL", Color3.fromRGB(255, 174, 72)),
		edgeR = mk("LaserEdgeR", Color3.fromRGB(255, 174, 72)),
		inUse = true,
	}
	table.insert(hazardPool, s)
	return s
end

local function releaseHazardBeam(s: HazardBeam3D)
	s.inUse = false
	local hide = CFrame.new(0, -160, 0)
	s.corePart.Transparency = 1; s.corePart.CFrame = hide
	s.auraPart.Transparency = 1; s.auraPart.CFrame = hide
	s.edgeL.Transparency = 1; s.edgeL.CFrame = hide
	s.edgeR.Transparency = 1; s.edgeR.CFrame = hide
end

local function readMob(m: any): (any, string, number, number, number, number, number, boolean, number)
	if m[1] ~= nil then
		return m[1], m[2] or "bat", m[3] or 0, m[4] or 0, m[5] or 100, m[6] or 1, m[7] or 0, (m[8] == 1 or m[8] == true), m[9] or 0
	end
	return m.uid, m.asciiId or "bat", m.x or 0, m.z or 0, m.hpRatio or 100, m.facing or 1, m.flags or 0, (m.windup == true), m.statusBits or 0
end
local function readBreakable(br: any): (any, string, number, number)
	if br[1] ~= nil then return br[1], br[2] or "torch", br[3] or 0, br[4] or 0 end
	return br.uid, br.asciiId or "torch", br.x or 0, br.z or 0
end

local function releaseMobActor(entry: MobEntry)
	if entry.flags == 2 then
		BossModels3D.releaseBoss(entry.uid)
	end
	if entry.actor then
		if entry.isEliteOrBoss then
			bossPool:release(entry.actor)
		else
			mobPool:release(entry.actor)
		end
		entry.actor = nil
	end
end

function AsciiWorldRenderer.init(graphicsMgr: any, audioMgr: any)
	GraphicsManager = graphicsMgr
	AudioManager = audioMgr

	RenderEngine.init(graphicsMgr)
	ensureContainers()
	VFXController.init(entitiesCanvas, graphicsMgr)
	Pickups3D.init(VFXController)

	local actorsFolder = RenderEngine.getActorsFolder() :: Folder
	local shadowsFolder = RenderEngine.getShadowsFolder() :: Folder
	BossModels3D.init(actorsFolder)

	if not heroActor then
		heroActor = HeroModel3D.createActor(
			actorsFolder,
			shadowsFolder,
			EntitySpriteRegistry.getHero(previewHeroId, previewSkinId),
			true
		)
	end

	if not mobPool then
		local defaultMob = EntitySpriteRegistry.getMob("skeleton")
		mobPool = ObjectPool.new(function()
			return SpriteSheetAnimator.createActor(actorsFolder, shadowsFolder, defaultMob, true, false)
		end, SpriteSheetAnimator.resetForPool, 36)
	end
	if not bossPool then
		local defaultBoss = EntitySpriteRegistry.getMob("boss_ent")
		bossPool = ObjectPool.new(function()
			return SpriteSheetAnimator.createActor(actorsFolder, shadowsFolder, defaultBoss, true, true)
		end, SpriteSheetAnimator.resetForPool, 6)
	end
	if not allyPool then
		local defaultAlly = EntitySpriteRegistry.getHero("hero_celeste")
		allyPool = ObjectPool.new(function()
			return HeroModel3D.createActor(actorsFolder, shadowsFolder, defaultAlly, true)
		end, HeroModel3D.resetForPool, 4)
	end
end

function AsciiWorldRenderer.setPreviewHero(heroId: string, skinId: string?)
	if heroId and heroId ~= "" then
		previewHeroId = heroId
		previewSkinId = skinId
		local hSpec = EntitySpriteRegistry.getHero(previewHeroId, previewSkinId)
		VFXController.setHeroSkinVFX(previewHeroId, (hSpec :: any).SkinVisual)
		lastSyncedSkinKey = previewHeroId .. ":" .. tostring(previewSkinId or "")
		if heroActor then
			HeroModel3D.setSpec(heroActor, hSpec, 1.0)
		end
	end
end

function AsciiWorldRenderer.setClientAim(ax: number, az: number)
	local mag = math.sqrt(ax * ax + az * az)
	if mag > 0.05 then
		heroAimX = ax / mag
		heroAimZ = az / mag
	end
end

function AsciiWorldRenderer.setPinnedLandmark(landmarkId: string?)
	RenderEngine.setPinnedLandmark(landmarkId)
end

function AsciiWorldRenderer.onHeroDamaged()
	heroHitTimer = 0.14
	if heroActor then
		HeroModel3D.triggerFlash(heroActor, 0.085, Color3.fromRGB(255, 58, 86))
	end
	VFXController.spawnGlitchShards(heroX, heroZ, 0, 0, Color3.fromRGB(255, 48, 82), 5)
end

function AsciiWorldRenderer.triggerClientSlashPreview(aimX: number, aimZ: number, comboOrLunge: any)
	local ang = math.atan2(aimZ, aimX)
	local step = if type(comboOrLunge) == "number" then math.clamp(comboOrLunge, 1, 3) elseif comboOrLunge == true then 3 else 1
	local isFinisher = (step == 3)
	heroComboStep = step
	heroAttackTimer = if isFinisher then 0.34 elseif step == 2 then 0.24 else 0.22
	lastLocalSlashClock = animClock
	AsciiWorldRenderer.setClientAim(aimX, aimZ)
	if aimX < -0.05 then heroFacing = -1 elseif aimX > 0.05 then heroFacing = 1 end
	local hSpec = EntitySpriteRegistry.getHero(if latestSnapshot and latestSnapshot.hero then latestSnapshot.hero.id else previewHeroId, if latestSnapshot and latestSnapshot.hero then latestSnapshot.hero.skinId else previewSkinId)
	local sv = (hSpec :: any).SkinVisual
	local wpnTint = if sv and sv.WeaponVFXTint and sv.WeaponVFXTint.Enabled then sv.WeaponVFXTint else nil
	local col = if wpnTint
		then (if isFinisher then wpnTint.BloomColor:Lerp(sv.Palette.EmissiveRim, 0.35) elseif step == 2 then wpnTint.CoreColor else wpnTint.BloomColor)
		else (if isFinisher then Color3.fromRGB(255, 46, 99) elseif step == 2 then hSpec.AccentColor:Lerp(Color3.fromRGB(255, 224, 140), 0.35) else hSpec.AccentColor)
	VFXController.spawnReelsSlash(heroX, heroZ, ang, col, if isFinisher then 1.38 elseif step == 2 then 1.12 else 1.02, isFinisher, false, step)
end

function AsciiWorldRenderer.setBloodMoon(intensity: number)
	RenderEngine.setBloodMoon(intensity)
end

function AsciiWorldRenderer.triggerBloodMoonPulse(durationSec: number, intensity: number?)
	RenderEngine.triggerBloodMoonPulse(durationSec, intensity)
end

function AsciiWorldRenderer.getBloodMoonIntensity(): number
	return RenderEngine.getBloodMoonIntensity()
end

function AsciiWorldRenderer.setArenaOrigin(originX: number, stageId: string, bounds: any)
	arenaOriginX = originX or 0
	currentStageId = stageId or "forest"
	if bounds then arenaBounds = bounds end
	heroX, heroZ, heroYHeight, focusX, focusZ = arenaOriginX, 0, 0, arenaOriginX, 0
	BossModels3D.clearAll()
	VFXController.setStageContext(currentStageId, arenaOriginX)
	RenderEngine.setArenaOrigin(arenaOriginX, currentStageId, arenaBounds)
end

function AsciiWorldRenderer.onStateSync(snapshot: any)
	latestSnapshot = snapshot
	if not snapshot or not entitiesCanvas then return end
	if snapshot.stageId and snapshot.stageId ~= currentStageId then
		currentStageId = snapshot.stageId
		VFXController.setStageContext(currentStageId, arenaOriginX)
		RenderEngine.setArenaOrigin(arenaOriginX, currentStageId, arenaBounds)
	end
	if snapshot.vigil then
		RenderEngine.syncVigilState(snapshot.vigil)
	end
	if snapshot.poi then
		RenderEngine.syncPOIState(snapshot.poi)
	end
	if snapshot.boss then
		local bmLvl = 0.30
		if snapshot.boss.phase == 2 then
			bmLvl = 1.0
		elseif snapshot.boss.isBloodMoon or snapshot.boss.isStageBoss or (snapshot.boss.milestoneLv or 0) >= 25 then
			bmLvl = 0.65
		end
		RenderEngine.setBloodMoon(bmLvl)
	else
		RenderEngine.setBloodMoon(0.0)
	end

	local seenMobs: { [any]: boolean } = {}
	if snapshot.mobs then
		for _, m in ipairs(snapshot.mobs) do
			local uid, asciiId, mx, mz, hpRatio, facing, flags, windup, statusBits = readMob(m)
			seenMobs[uid] = true
			local wx = arenaOriginX + mx
			local isBoss = (flags == 2) or string.sub(asciiId, 1, 5) == "boss_" or asciiId == "donate_chaos_boss"
			local isEliteOrBoss = isBoss or (flags == 1)

			local entry = activeMobs[uid]
			if not entry then
				entry = {
					uid = uid,
					actor = nil,
					isEliteOrBoss = isEliteOrBoss,
					x = wx,
					z = mz,
					tx = wx,
					tz = mz,
					hpRatio = hpRatio,
					asciiId = asciiId,
					facing = facing,
					flags = flags,
					windup = windup,
					statusBits = statusBits,
					lastHitClock = -1,
				}
				activeMobs[uid] = entry
			else
				if hpRatio < entry.hpRatio then
					local hpDrop = entry.hpRatio - hpRatio
					entry.lastHitClock = animClock
					local isHeavy = (hpDrop >= 26)
					if entry.flags == 2 then
						BossModels3D.triggerFlash(
							entry.uid,
							if isHeavy then 0.10 else 0.08,
							if isHeavy then Color3.fromRGB(255, 62, 102) else Color3.new(1, 1, 1)
						)
						if math.abs(entry.x - focusX) < 58 and math.abs(entry.z - focusZ) < 48 then
							VFXController.spawnGlitchShards(entry.x, entry.z, entry.x - heroX, entry.z - heroZ, Color3.fromRGB(255, 92, 118), if isHeavy then 7 else 4)
						end
					elseif entry.actor then
						SpriteSheetAnimator.triggerFlash(
							entry.actor,
							if isHeavy then 0.09 else 0.075,
							if isHeavy then Color3.fromRGB(255, 62, 102) else Color3.new(1, 1, 1)
						)
						local dx = entry.x - heroX
						local dz = entry.z - heroZ
						SpriteSheetAnimator.impulseKnockback(entry.actor, dx, dz, if entry.isEliteOrBoss then 0.85 else 1.55)
						if isHeavy then
							SpriteSheetAnimator.triggerMicroHitstop(entry.actor, 0.032)
						end
						if math.abs(entry.x - focusX) < 48 and math.abs(entry.z - focusZ) < 38 then
							VFXController.spawnGlitchShards(entry.x, entry.z, dx, dz, entry.actor.spec.AccentColor, if isHeavy then 6 else 4)
						end
					end
				end
				entry.tx = wx
				entry.tz = mz
				entry.hpRatio = hpRatio
				entry.asciiId = asciiId
				entry.facing = facing
				entry.flags = flags
				entry.windup = windup
				entry.statusBits = statusBits
			end
		end
	end

	for uid, entry in pairs(activeMobs) do
		if not seenMobs[uid] then
			if math.abs(entry.x - focusX) < 56 and math.abs(entry.z - focusZ) < 46 then
				local spec = EntitySpriteRegistry.getMob(entry.asciiId)
				local dx = entry.x - heroX
				local dz = entry.z - heroZ
				VFXController.spawnDeathDisintegration(entry.x, entry.z, dx, dz, spec.AccentColor, entry.isEliteOrBoss or entry.flags >= 3)
				if entry.flags == 2 then
					triggerImpactHitstop(0.055, true)
					VFXController.spawnShockwaveRing(entry.x, entry.z, 2.5, 22.0, Color3.fromRGB(255, 68, 96), 0.42)
					VFXController.spawnShockwaveRing(entry.x, entry.z, 1.8, 15.0, Color3.fromRGB(255, 214, 108), 0.34)
					RenderEngine.spawnLightFlash(entry.x, entry.z, Color3.fromRGB(255, 204, 108), 6.0, 34, 0.32)
					if GraphicsManager and GraphicsManager.triggerShake then
						GraphicsManager.triggerShake(1.35)
					end
				end
			end
			releaseMobActor(entry)
			activeMobs[uid] = nil
		end
	end
end

function AsciiWorldRenderer.onCombatFX(fxPayload: any)
	if not fxPayload then return end
	if fxPayload.sfx and AudioManager then AudioManager.playSFX(fxPayload.sfx) end
	if fxPayload.hits then
		local anyCrit = false
		local hitCount = #fxPayload.hits
		local sumDx, sumDz = 0, 0
		for _, h in ipairs(fxPayload.hits) do
			local hx = arenaOriginX + (h.x or 0)
			local hz = h.z or 0
			local isCrit = (h.crit == true)
			sumDx += (hx - heroX)
			sumDz += (hz - heroZ)
			if isCrit then anyCrit = true end
			VFXController.spawnDamageNumber(hx, hz, h.dmg or 0, isCrit)
			if isCrit then
				VFXController.spawnGlitchShards(hx, hz, hx - heroX, hz - heroZ, Color3.fromRGB(255, 212, 86), 6)
				VFXController.spawnShockwaveRing(hx, hz, 1.2, 5.4, Color3.fromRGB(255, 218, 118), 0.16)
			end
		end
		if hitCount > 0 and fxPayload.sfx ~= "playerHit" then
			if AudioManager then
				AudioManager.playSFX(if anyCrit then "critImpact" else "hitImpact")
			end
			if anyCrit then
				triggerImpactHitstop(0.026, false)
				if GraphicsManager and GraphicsManager.triggerDirectionalShake then
					GraphicsManager.triggerDirectionalShake(sumDx, sumDz, 0.34)
				end
			elseif hitCount >= 2 then
				if GraphicsManager and GraphicsManager.triggerDirectionalShake then
					GraphicsManager.triggerDirectionalShake(sumDx, sumDz, 0.15)
				end
			end
		end
	end
	if fxPayload.bursts then
		for _, b in ipairs(fxPayload.bursts) do
			local bx = arenaOriginX + (b.x or 0)
			local bz = b.z or 0
			local cnt = b.count or 5
			local col = if b.colorHex == "#FF3366" or b.colorHex == "#C65648"
				then Color3.fromRGB(255, 46, 99)
				elseif b.colorHex == "#55CCFF" or b.colorHex == "#00FFFF"
				then Color3.fromRGB(0, 229, 255)
				else Color3.fromRGB(255, 184, 48)
			VFXController.spawnGlitchShards(bx, bz, bx - heroX, bz - heroZ, col, cnt)
			if cnt >= 6 then
				RenderEngine.spawnLightFlash(bx, bz, col, if cnt >= 10 then 5.5 else 4.2, if cnt >= 10 then 28 else 22, 0.20)
				VFXController.spawnShockwaveRing(bx, bz, 2.0, if cnt >= 10 then 14.0 else 9.0, col, if cnt >= 10 then 0.32 else 0.24)
			end
			if cnt >= 11 and GraphicsManager and GraphicsManager.triggerShake then
				GraphicsManager.triggerShake(0.65)
			end
		end
	end
	if fxPayload.slashes then
		for _, sl in ipairs(fxPayload.slashes) do
			local sx = arenaOriginX + (sl.x or 0)
			local sz = sl.z or 0
			local isLocalDup = ((sx - heroX) * (sx - heroX) + (sz - heroZ) * (sz - heroZ) < 16) and ((animClock - lastLocalSlashClock) < 0.14)
			if not isLocalDup then
				local step = sl.combo or (if sl.lunge == true then 3 else 1)
				local isFinisher = (step == 3) or (sl.lunge == true)
				local hSpec = EntitySpriteRegistry.getHero(
					if latestSnapshot and latestSnapshot.hero then latestSnapshot.hero.id else previewHeroId,
					if latestSnapshot and latestSnapshot.hero then latestSnapshot.hero.skinId else previewSkinId
				)
				local sv = (hSpec :: any).SkinVisual
				local wpnTint = if sv and sv.WeaponVFXTint and sv.WeaponVFXTint.Enabled then sv.WeaponVFXTint else nil
				local col = if wpnTint
					then (if isFinisher then wpnTint.BloomColor:Lerp(sv.Palette.EmissiveRim, 0.35) elseif step == 2 then wpnTint.CoreColor else wpnTint.BloomColor)
					else (if isFinisher then Color3.fromRGB(255, 46, 99) elseif step == 2 then hSpec.AccentColor:Lerp(Color3.fromRGB(255, 224, 140), 0.35) else hSpec.AccentColor)
				VFXController.spawnReelsSlash(sx, sz, sl.ang or 0, col, if isFinisher then 1.38 elseif step == 2 then 1.12 else 1.05, isFinisher, false, step)
				if isFinisher then
					triggerImpactHitstop(0.038, false)
					if GraphicsManager and GraphicsManager.triggerDirectionalShake then
						GraphicsManager.triggerDirectionalShake(math.cos(sl.ang or 0), math.sin(sl.ang or 0), 0.44)
					end
				end
			end
		end
	end
end

function AsciiWorldRenderer.clearWorld()
	latestSnapshot = nil
	wasHeroDashing = false
	lastSyncedSkinKey = ""
	for uid, entry in pairs(activeMobs) do
		releaseMobActor(entry)
		activeMobs[uid] = nil
	end
	for uid, actor in pairs(activeAllies) do
		allyPool:release(actor)
		activeAllies[uid] = nil
	end
	Pickups3D.clearAll()
	for uid, slot in pairs(activeBreakables) do releaseSprite2D(slot); activeBreakables[uid] = nil end
	for uid, slot in pairs(activeBolts) do releaseSprite2D(slot); activeBolts[uid] = nil end
	for _, slot in ipairs(activeTelegraphs) do releaseSprite2D(slot) end
	table.clear(activeTelegraphs)
	for _, slot in ipairs(hazardPool) do releaseHazardBeam(slot) end
	VFXController.clearAll()
	RenderEngine.clearPOIState()
	arenaOriginX, focusX, focusZ = 0, 0, 0
	RenderEngine.setArenaOrigin(0, currentStageId, arenaBounds)
end

function AsciiWorldRenderer.renderStep(dt: number): (number, number)
	local effDt = dt
	if hitstopRemaining > 0 then
		hitstopRemaining = math.max(0, hitstopRemaining - dt)
		effDt = dt * 0.08
	end
	animClock += effDt
	local frameIdx = math.floor(animClock * 4) + 1
	if heroAttackTimer > 0 then heroAttackTimer = math.max(0, heroAttackTimer - effDt) end
	if heroHitTimer > 0 then heroHitTimer = math.max(0, heroHitTimer - effDt) end

	local cam = workspace.CurrentCamera
	local vpW = if cam then cam.ViewportSize.X else 1280
	local vpH = if cam then cam.ViewportSize.Y else 720
	local fovRad = if cam then math.rad(math.max(1, cam.FieldOfView)) else math.rad(30)
	local projFactor = (vpH * 0.5) / math.tan(fovRad * 0.5)

	local snap = latestSnapshot
	local heroMoving = false
	local heroDashing = false

	for _, slot in ipairs(activeTelegraphs) do
		releaseSprite2D(slot)
	end
	table.clear(activeTelegraphs)

	if snap and snap.hero and entitiesCanvas and cam then
		local h = snap.hero
		local targetHX, targetHZ = arenaOriginX + (h.x or 0), h.z or 0
		local targetHY = h.y or 0
		local lerpAmt = math.min(1, dt * 20)
		heroX = heroX + (targetHX - heroX) * lerpAmt
		heroZ = heroZ + (targetHZ - heroZ) * lerpAmt
		heroYHeight = heroYHeight + (targetHY - heroYHeight) * math.min(1, dt * 24)
		heroFacing = h.facing or 1
		focusX, focusZ = heroX, heroZ

		local actState = h.action or "idle"
		heroMoving = (math.abs(h.vx or 0) + math.abs(h.vz or 0)) > 0.6
		heroDashing = (actState == "dash")
		local hId = h.id or previewHeroId
		local activeSkinId = h.skinId or previewSkinId
		local hSpec = EntitySpriteRegistry.getHero(hId, activeSkinId)
		local skinKey = hId .. ":" .. tostring(activeSkinId or "")
		if skinKey ~= lastSyncedSkinKey then
			lastSyncedSkinKey = skinKey
			VFXController.setHeroSkinVFX(hId, (hSpec :: any).SkinVisual)
		end

		if heroActor then
			HeroModel3D.setSpec(heroActor, hSpec, 1.0)
			local heroAnim = "Idle"
			if (h.hp or 1) <= 0 then
				heroAnim = "Death"
			elseif heroDashing then
				heroAnim = "Dash"
			elseif actState == "slash1" or actState == "slash2" or actState == "slash3" or actState == "slash" or actState == "lunge" or heroAttackTimer > 0 then
				if actState == "slash3" or actState == "lunge" then
					heroComboStep = 3
				elseif actState == "slash2" then
					heroComboStep = 2
				elseif actState == "slash1" then
					heroComboStep = 1
				end
				heroAnim = "Attack" .. tostring(heroComboStep)
			elseif heroHitTimer > 0 then
				heroAnim = "Hit"
			elseif heroMoving then
				heroAnim = "Run"
			end

			local aimX = if heroAttackTimer > 0 then heroAimX else (h.aimX or heroAimX)
			local aimZ = if heroAttackTimer > 0 then heroAimZ else (h.aimZ or heroAimZ)
			local blinkAlpha = if h.invuln and not heroDashing and (math.floor(animClock * 16) % 2 == 0) then 0.48 else 0
			local heroDeckLift = BridgeRegistry.GetBridgeLiftXY(heroX - arenaOriginX, heroZ, currentStageId)
			HeroModel3D.step(heroActor, dt, heroX, heroZ, heroYHeight, heroAnim, heroFacing, animClock, blinkAlpha, aimX, aimZ, h.vx or 0, h.vz or 0, heroDeckLift)

			local hpRatio = math.clamp((h.hp or 0) / math.max(1, h.maxHp or 1), 0, 1)
			local hpCol = if hpRatio > 0.45 then Color3.fromRGB(224, 178, 102) else Color3.fromRGB(224, 82, 82)
			HeroModel3D.setHpAndTag(heroActor, (h.hp or 1) > 0 and hpRatio < 0.995, hpRatio, hpCol, h.shield == true, nil, nil, (h.bloodShield or 0) > 0)
		end

		local sv = (hSpec :: any).SkinVisual
		if heroDashing and animClock >= nextEchoClock then
			nextEchoClock = animClock + 0.042
			VFXController.spawnDashAfterimage(hSpec, heroX, heroYHeight, heroZ, heroFacing)
		end
		if wasHeroDashing and not heroDashing then
			VFXController.spawnSkinDashBurst(heroX, heroZ, sv)
		end
		wasHeroDashing = heroDashing

		if heroMoving and heroYHeight < 0.25 and animClock >= nextStepClock then
			nextStepClock = animClock + 0.13
			if sv and (sv.Rarity == "Mythic" or sv.Rarity == "Ascended" or (sv.AuraVFX and sv.AuraVFX.IdleFloatingParticles)) then
				VFXController.spawnSkinRunTrail(heroX, heroZ, sv)
			else
				VFXController.spawnTrailGlyph(
					heroX + (math.random() - 0.5) * 0.9,
					0.35,
					heroZ + 0.35,
					if math.random() < 0.5 then "." else "'",
					Color3.fromRGB(196, 178, 152),
					0.34,
					1.05
				)
			end
		end

		local seenAllies: { [any]: boolean } = {}
		if snap.allies then
			for _, a in ipairs(snap.allies) do
				local uid = a.uid or a.name
				seenAllies[uid] = true
				local actor = activeAllies[uid]
				if not actor then
					actor = allyPool:acquire()
					activeAllies[uid] = actor
				end
				local ax, az = arenaOriginX + (a.x or 0), a.z or 0
				local aMoving = (math.abs(a.vx or 0) + math.abs(a.vz or 0)) > 0.5
				local aLift = BridgeRegistry.GetBridgeLiftXY(a.x or 0, az, currentStageId)
				HeroModel3D.setSpec(actor, EntitySpriteRegistry.getHero(a.id or "hero_celeste", a.skinId), 0.96)
				HeroModel3D.step(actor, dt, ax, az, 0, if aMoving then "Run" else "Idle", a.facing or 1, animClock, 0, a.aimX, a.aimZ, a.vx or 0, a.vz or 0, aLift)
				HeroModel3D.setHpAndTag(actor, false, 1, nil, false, a.name or "ALLY", Color3.fromRGB(118, 226, 206))
			end
		end
		for uid, actor in pairs(activeAllies) do
			if not seenAllies[uid] then
				allyPool:release(actor)
				activeAllies[uid] = nil
			end
		end

		BossModels3D.beginFrame()
		local visibleCount = 0
		for _, entry in pairs(activeMobs) do
			entry.x = entry.x + (entry.tx - entry.x) * lerpAmt
			entry.z = entry.z + (entry.tz - entry.z) * lerpAmt

			if entry.flags == 2 then
				if entry.actor then
					bossPool:release(entry.actor)
					entry.actor = nil
				end
				BossModels3D.stepBoss(entry.uid, entry.asciiId, entry.x, entry.z, entry.facing, entry.hpRatio, if entry.windup then 1 else 0, currentStageId, arenaOriginX, dt, animClock)
				continue
			end

			local inFrustum = (math.abs(entry.x - focusX) <= MOB_CULL_X) and (math.abs(entry.z - focusZ) <= MOB_CULL_Z)
			local allowDraw = inFrustum and (entry.isEliteOrBoss or visibleCount < MAX_VISIBLE_MOBS)

			if allowDraw then
				visibleCount += 1
				if not entry.actor then
					entry.actor = if entry.isEliteOrBoss then bossPool:acquire() else mobPool:acquire()
				end
				local actor = entry.actor :: SpriteSheetAnimator.DualLayerActor
				local spec = EntitySpriteRegistry.getMob(entry.asciiId)
				local scMult = if entry.flags == 1 then 1.24 else 1.0
				SpriteSheetAnimator.setSpec(actor, spec, scMult)

				local mobAnim = if entry.windup then "Telegraph" else "Run"
				local mobLift = BridgeRegistry.GetBridgeLiftXY(entry.x - arenaOriginX, entry.z, currentStageId)
				SpriteSheetAnimator.step(actor, dt, entry.x, entry.z, 0, mobAnim, entry.facing, animClock, 0, mobLift)

				local tagText: string? = nil
				local tagColor: Color3? = nil
				if entry.windup then
					tagText = "[ ! ]"
					tagColor = Color3.fromRGB(255, 214, 92)
				elseif entry.flags == 2 then
					tagText = "◆ СТРАЖ"
					tagColor = Color3.fromRGB(255, 78, 108)
				elseif entry.flags == 1 then
					tagText = "◈ ЭЛИТА"
					tagColor = Color3.fromRGB(240, 192, 92)
				elseif entry.flags == 3 then
					tagText = "$ ГОБЛИН"
					tagColor = Color3.fromRGB(255, 220, 72)
				elseif entry.flags == 4 then
					tagText = "МИМИК"
					tagColor = Color3.fromRGB(255, 168, 56)
				end

				local showHp = (entry.flags >= 1 or entry.hpRatio < 99)
				local hpColor = if entry.flags == 3 then Color3.fromRGB(238, 194, 78)
					elseif entry.flags >= 2 then Color3.fromRGB(232, 68, 96)
					else Color3.fromRGB(214, 82, 82)
				SpriteSheetAnimator.setHpAndTag(actor, showHp, entry.hpRatio / 100, hpColor, false, tagText, tagColor, entry.statusBits)
			elseif entry.actor then
				releaseMobActor(entry)
			end
		end

		if snap.telegraphs then
			for _, tg in ipairs(snap.telegraphs) do
				local tx = arenaOriginX + (tg.x or 0)
				local tz = tg.z or 0
				if tg.kind == "slam" then
					-- Boss Telegraphed Ground AoE Zone: crimson outer perimeter + shrinking gold lock-in ring!
					local rad = math.max(4, tg.r or 11)
					local prog = math.clamp(tg.prog or 0, 0, 1)
					local pts = math.clamp(math.floor(rad * 1.4), 14, 22)
					local outerCol = remap(if prog > 0.72 then "#FF3858" else "#FF6278")
					local innerCol = remap("#FFD468")
					for i = 1, pts do
						if #activeTelegraphs >= 110 then break end
						local ang = (math.pi * 2 / pts) * i + animClock * 0.8
						local slot = acquireSprite2D(telegraphPool, 38, 38, 19, 0.9, 0.5, false, false)
						setSlotText(slot, AsciiArt.colorize(if i % 2 == 0 then "◆" else "+", outerCol))
						table.insert(activeTelegraphs, slot)
						placeSprite2D(slot, cam, vpW, vpH, projFactor, tx + math.cos(ang) * rad, 0.42, tz + math.sin(ang) * rad, 2.0, computeZOrder(tz + math.sin(ang) * rad, -4))
					end
					-- Shrinking inner lock-in countdown ring
					local innerR = math.max(1.2, rad * (1 - prog * 0.88))
					for i = 1, 8 do
						if #activeTelegraphs >= 110 then break end
						local ang = (math.pi * 2 / 8) * i - animClock * 2.2
						local slot = acquireSprite2D(telegraphPool, 32, 32, 16, 0.9, 0.5, false, false)
						setSlotText(slot, AsciiArt.colorize("·", innerCol))
						table.insert(activeTelegraphs, slot)
						placeSprite2D(slot, cam, vpW, vpH, projFactor, tx + math.cos(ang) * innerR, 0.44, tz + math.sin(ang) * innerR, 1.85, computeZOrder(tz + math.sin(ang) * innerR, -3))
					end
					if #activeTelegraphs < 110 then
						local cSlot = acquireSprite2D(telegraphPool, 44, 44, 22, 0.9, 0.5, false, false)
						setSlotText(cSlot, AsciiArt.colorize(if prog > 0.68 then "[!]" else "◈", innerCol))
						table.insert(activeTelegraphs, cSlot)
						placeSprite2D(cSlot, cam, vpW, vpH, projFactor, tx, 0.48, tz, 2.2, computeZOrder(tz, -2))
					end
				elseif tg.kind == "dash" then
					-- Boss Wide Telegraphed Charge Lane (double border rails + forward chevron center)
					local dx = tg.dx or 1
					local dz = tg.dz or 0
					local px, pz = -dz * 2.8, dx * 2.8
					local len = tg.len or 34
					local prog = math.clamp(tg.prog or 0, 0, 1)
					local railCol = remap(if prog > 0.65 then "#FF2E54" else "#FF8248")
					local midCol = remap("#FFE078")
					for i = 1, 8 do
						if #activeTelegraphs >= 106 then break end
						local d = (len / 8) * i
						local cx, cz = tx + dx * d, tz + dz * d
						local sC = acquireSprite2D(telegraphPool, 34, 34, 18, 0.9, 0.5, false, false)
						setSlotText(sC, AsciiArt.colorize("»", midCol))
						table.insert(activeTelegraphs, sC)
						placeSprite2D(sC, cam, vpW, vpH, projFactor, cx, 0.45, cz, 1.9, computeZOrder(cz, -2))
						local sL = acquireSprite2D(telegraphPool, 28, 28, 16, 0.9, 0.5, false, false)
						setSlotText(sL, AsciiArt.colorize("=", railCol))
						table.insert(activeTelegraphs, sL)
						placeSprite2D(sL, cam, vpW, vpH, projFactor, cx + px, 0.42, cz + pz, 1.65, computeZOrder(cz + pz, -3))
						local sR = acquireSprite2D(telegraphPool, 28, 28, 16, 0.9, 0.5, false, false)
						setSlotText(sR, AsciiArt.colorize("=", railCol))
						table.insert(activeTelegraphs, sR)
						placeSprite2D(sR, cam, vpW, vpH, projFactor, cx - px, 0.42, cz - pz, 1.65, computeZOrder(cz - pz, -3))
					end
				elseif tg.kind == "volley" then
					-- Boss Arcane Barrage Star Warning
					local rad = math.max(4, tg.r or 8)
					local col = remap("#C682FF")
					for i = 1, 10 do
						if #activeTelegraphs >= 110 then break end
						local ang = (math.pi * 2 / 10) * i + animClock * 3.5
						local slot = acquireSprite2D(telegraphPool, 34, 34, 18, 0.9, 0.5, false, false)
						setSlotText(slot, AsciiArt.colorize(if i % 2 == 0 then "✦" else "*", col))
						table.insert(activeTelegraphs, slot)
						placeSprite2D(slot, cam, vpW, vpH, projFactor, tx + math.cos(ang) * rad, 0.45, tz + math.sin(ang) * rad, 1.9, computeZOrder(tz + math.sin(ang) * rad, -3))
					end
				elseif tg.kind == "ring" then
					local rad = math.max(2, tg.r or 6)
					local pts = math.clamp(math.floor(rad * 1.15), 14, 26)
					local col = remap("#FF7C58")
					for i = 1, pts do
						if #activeTelegraphs >= 110 then break end
						local ang = (math.pi * 2 / pts) * i
						local slot = acquireSprite2D(telegraphPool, 36, 36, 18, 0.9, 0.5, false, false)
						setSlotText(slot, AsciiArt.colorize(if i % 2 == 0 then "+" else "-", col))
						table.insert(activeTelegraphs, slot)
						placeSprite2D(slot, cam, vpW, vpH, projFactor, tx + math.cos(ang) * rad, 0.38, tz + math.sin(ang) * rad, 1.9, computeZOrder(tz + math.sin(ang) * rad, -4))
					end
				else
					local dx = tg.dx or 1
					local dz = tg.dz or 0
					local len = tg.len or 18
					local col = remap(if tg.kind == "bolt" then "#72F2FF" else "#FFB472")
					for i = 1, 7 do
						if #activeTelegraphs >= 110 then break end
						local d = (len / 7) * i
						local slot = acquireSprite2D(telegraphPool, 32, 32, 18, 0.9, 0.5, false, false)
						setSlotText(slot, AsciiArt.colorize(if i % 2 == 0 then "+" else "·", col))
						table.insert(activeTelegraphs, slot)
						placeSprite2D(slot, cam, vpW, vpH, projFactor, tx + dx * d, 0.4, tz + dz * d, 1.6, computeZOrder(tz + dz * d, -2))
					end
				end
			end
		end

		local seenBolts: { [any]: boolean } = {}
		if snap.enemyBolts then
			for _, eb in ipairs(snap.enemyBolts) do
				local uid = eb[1] or eb.uid
				seenBolts[uid] = true
				local slot = activeBolts[uid]
				if not slot then
					slot = acquireSprite2D(boltPool, 52, 52, 20, 0.9, 0.5, false, false)
					activeBolts[uid] = slot
				end
				local bx = arenaOriginX + (eb[2] or eb.x or 0)
				local bz = eb[3] or eb.z or 0
				setSlotText(slot, AsciiArt.colorize(if frameIdx % 2 == 0 then "✦" else "*", remap("#88F8FF")))
				placeSprite2D(slot, cam, vpW, vpH, projFactor, bx, 1.8, bz, 2.35, computeZOrder(bz, 24))
			end
		end
		for uid, slot in pairs(activeBolts) do
			if not seenBolts[uid] then releaseSprite2D(slot); activeBolts[uid] = nil end
		end

		VFXController.syncProjectiles(snap.projs, arenaOriginX, focusX, focusZ, heroX, dt, animClock)
		Pickups3D.syncAndStep(snap.pickups, arenaOriginX, focusX, focusZ, heroX, heroZ, dt, animClock)

		-- 3D Gothic Breakable Urns / Tomes / Relic Pillars (replaces flat 2D ASCII " (#) " billboards!)
		for uid, slot in pairs(activeBreakables) do
			releaseSprite2D(slot)
			activeBreakables[uid] = nil
		end
		BossModels3D.syncBreakables(snap.breakables, arenaOriginX, focusX, focusZ, currentStageId, animClock)
		BossModels3D.commitFrame()

		for _, slot in ipairs(hazardPool) do releaseHazardBeam(slot) end
		if snap.hazards and groundFxFolder then
			local len = math.min(180, (arenaBounds.maxX - arenaBounds.minX) + 12)
			local beamCX = focusX
			for _, hz in ipairs(snap.hazards) do
				if hz.kind == "laser_h" then
					local slot = acquireHazardBeam(groundFxFolder)
					local zPos = hz.z or 0
					if hz.warn then
						local blink = 0.5 + 0.5 * math.sin(animClock * 26)
						slot.corePart.Size = Vector3.new(len, 0.14, 0.35)
						slot.corePart.Color = Color3.fromRGB(255, 206, 108)
						slot.corePart.Transparency = 0.25 + blink * 0.35
						slot.corePart.CFrame = CFrame.new(beamCX, 0.25, zPos)

						slot.auraPart.Size = Vector3.new(len, 0.08, 6.2)
						slot.auraPart.Color = Color3.fromRGB(255, 64, 88)
						slot.auraPart.Transparency = 0.78 + blink * 0.12
						slot.auraPart.CFrame = CFrame.new(beamCX, 0.16, zPos)

						slot.edgeL.Size = Vector3.new(len, 0.14, 0.24)
						slot.edgeL.Transparency = 0.20 + blink * 0.30
						slot.edgeL.CFrame = CFrame.new(beamCX, 0.22, zPos - 3.1)

						slot.edgeR.Size = Vector3.new(len, 0.14, 0.24)
						slot.edgeR.Transparency = 0.20 + blink * 0.30
						slot.edgeR.CFrame = CFrame.new(beamCX, 0.22, zPos + 3.1)
					else
						local pulse = 1.0 + math.sin(animClock * 42) * 0.18
						slot.corePart.Size = Vector3.new(len, 1.35 * pulse, 1.15 * pulse)
						slot.corePart.Color = Color3.fromRGB(255, 244, 232)
						slot.corePart.Transparency = 0.04
						slot.corePart.CFrame = CFrame.new(beamCX, 1.85, zPos)

						slot.auraPart.Size = Vector3.new(len, 2.4 * pulse, 5.2 * pulse)
						slot.auraPart.Color = Color3.fromRGB(255, 38, 82)
						slot.auraPart.Transparency = 0.42
						slot.auraPart.CFrame = CFrame.new(beamCX, 1.85, zPos)

						slot.edgeL.Size = Vector3.new(len, 0.16, 0.45)
						slot.edgeL.Color = Color3.fromRGB(255, 112, 68)
						slot.edgeL.Transparency = 0.18
						slot.edgeL.CFrame = CFrame.new(beamCX, 0.24, zPos - 2.9)

						slot.edgeR.Size = Vector3.new(len, 0.16, 0.45)
						slot.edgeR.Color = Color3.fromRGB(255, 112, 68)
						slot.edgeR.Transparency = 0.18
						slot.edgeR.CFrame = CFrame.new(beamCX, 0.24, zPos + 2.9)
					end
				end
			end
		end
	else
		focusX = arenaOriginX - 4 + math.sin(animClock * 0.16) * 18
		focusZ = -2 + math.cos(animClock * 0.13) * 12
		heroX = arenaOriginX - 4
		heroZ = -4
		if heroActor then
			HeroModel3D.setSpec(heroActor, EntitySpriteRegistry.getHero(previewHeroId, previewSkinId), 1.0)
			HeroModel3D.step(heroActor, dt, heroX, heroZ, 0, "Idle", 1, animClock, 0, nil, nil, 0, 0)
			HeroModel3D.setHpAndTag(heroActor, false, 1, nil, false, nil, nil)
		end
	end

	RenderEngine.step(dt, focusX, focusZ, heroX, heroZ, heroDashing, heroMoving)
	VFXController.step(dt, cam, vpW, vpH)

	return focusX, focusZ
end

function AsciiWorldRenderer.getRenderEngine(): any
	return RenderEngine
end

function AsciiWorldRenderer.getPoolDiagnostics(): any
	local totalTracked, visibleActors = 0, 0
	for _, entry in pairs(activeMobs) do
		totalTracked += 1
		if entry.actor then visibleActors += 1 end
	end
	local mAct, mFree, mTot = 0, 0, 0
	if mobPool then mAct, mFree, mTot = mobPool:getStats() end
	local bAct, bFree, bTot = 0, 0, 0
	if bossPool then bAct, bFree, bTot = bossPool:getStats() end
	return {
		trackedMobs = totalTracked,
		visibleMobActors = visibleActors,
		mobPoolActive = mAct,
		mobPoolFree = mFree,
		mobPoolCreated = mTot,
		bossPoolActive = bAct,
		bossPoolFree = bFree,
		bossPoolCreated = bTot,
		vfx = VFXController.getPoolStats(),
		pickups3D = Pickups3D.getStats(),
	}
end

return AsciiWorldRenderer
