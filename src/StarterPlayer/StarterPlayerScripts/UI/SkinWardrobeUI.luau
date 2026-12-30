--!strict
-- SkinWardrobeUI.luau
-- Stage 5: Live 3D Gothic Fitting Room ("Примерочная Стражей")
--   * Left panel: Clean 2x3 grid of 6 cards (Default + 5 tier skins) with rarity borders, lock emblems,
--     EQUIPPED badge, live portrait thumbnails, and Relic Dust craft cost.
--   * Right panel: Live 3D Mini-Arena ViewportFrame mounting the real PBR R15 HeroModel3D + 3D
--     HeroVisualController attachments (headgear, cloaks, wings/halos/tomes, weapon ornaments & 3D
--     rotating aura ring) on a carved Gothic stone pedestal + zero-alloc 2D particle/dash/strike overlay!
--   * 3 Interactive Preview Buttons: [ Шаг / Walk ], [ Рывок / Dash ], [ Удар / Strike ]
--   * Dynamic Skin Feature Tags + [ Экипировать ] OR [ Скрафтить за X Пыли ] + [ Найти в Реликварии ]
--   * 0% combat stats (100% cosmetic), zero leaks across rapid switching & close.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local UITheme = require(Shared:WaitForChild("UITheme"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local EntitySpriteRegistry = require(Shared:WaitForChild("EntitySpriteRegistry"))
local SkinRegistry = require(Config:WaitForChild("SkinRegistry"))
local ItemRegistry = require(Config:WaitForChild("ItemRegistry"))

local HeroModel3D = require(script.Parent.Parent:WaitForChild("Render"):WaitForChild("HeroModel3D"))

local SkinWardrobeUI = {}

export type WardrobeCallbacks = {
	OnEquipSkin: (heroId: string, skinId: string) -> (),
	OnCraftSkin: (skinId: string) -> (),
	OnOpenReliquary: (() -> ())?,
	OnClickSfx: (() -> ())?,
	MountPortrait: ((heroId: string, holder: Frame, accent: Color3, skinId: string?) -> (() -> ())?)?,
}

export type WardrobeHandle = {
	Overlay: Frame,
	Open: (heroId: string, profile: any, lang: string) -> (),
	Refresh: (profile: any, lang: string) -> (),
	Close: () -> (),
	IsOpen: () -> boolean,
	PreviewSkin: (skinId: string?) -> (),
	SetActionMode: (mode: "Idle" | "Walk" | "Dash" | "Strike") -> (),
	GetDiagnostics: () -> { previewParts: number, activeCards: number, mode: string, skinId: string },
}

local STYLE_GLYPHS: { [string]: { string } } = {
	Ash = { "·", "~", ".", "*" },
	BloodDrops = { "°", "*", ",", "·" },
	Feathers = { "/", "\\", "~", "v" },
	FrostShards = { "*", "✦", "◇", "+" },
	LightningArcs = { "⚡", "/", "\\", "+" },
	GoldenEmbers = { "*", "+", "✦", "·" },
	ShadowSmoke = { "~", "°", ":", "·" },
}

type FxParticle = {
	lbl: TextLabel,
	active: boolean,
	x: number,
	y: number,
	vx: number,
	vy: number,
	age: number,
	life: number,
}

local function makePedestalPart(parent: Instance, name: string, size: Vector3, mat: Enum.Material, col: Color3, cf: CFrame, shape: Enum.PartType?, trans: number?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = mat
	p.Color = col
	p.Transparency = trans or 0
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
	return p
end

function SkinWardrobeUI.Create(parent: Instance, cb: WardrobeCallbacks): WardrobeHandle
	local C, F = UITheme.Colors, UITheme.Fonts

	local overlay = Instance.new("Frame")
	overlay.Name = "SkinWardrobeOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(4, 6, 11)
	overlay.BackgroundTransparency = 0.22
	overlay.BorderSizePixel = 0
	overlay.Visible = false
	overlay.Active = true
	overlay.ZIndex = 84
	overlay.Parent = parent

	local win = Instance.new("Frame")
	win.Name = "WardrobeWindow"
	win.Size = UDim2.fromOffset(940, 560)
	win.AnchorPoint = Vector2.new(0.5, 0.5)
	win.Position = UDim2.fromScale(0.5, 0.5)
	win.BackgroundColor3 = C.GlassDark
	win.BorderSizePixel = 0
	win.ZIndex = 85
	win.Parent = overlay
	UITheme.applyCorner(win, 6)
	UITheme.applyBorder(win, C.BorderGold, 1.4, 0)
	UITheme.applyStoneGradient(win)
	UITheme.addGothicFiligree(win, C.BorderGold, true, true)

	local scale = Instance.new("UIScale")
	scale.Parent = win
	local function updateScale()
		local vp = if workspace.CurrentCamera then workspace.CurrentCamera.ViewportSize else Vector2.new(1280, 720)
		scale.Scale = math.clamp(math.min((vp.X - 20) / 960, (vp.Y - 20) / 580, 1.0), 0.42, 1.0)
	end

	-- Persistent Header
	local headerBar = Instance.new("Frame")
	headerBar.Name = "HeaderBar"
	headerBar.Size = UDim2.new(1, 0, 0, 48)
	headerBar.BackgroundColor3 = C.HeaderBar
	headerBar.BorderSizePixel = 0
	headerBar.ZIndex = 86
	headerBar.Parent = win
	UITheme.applyCorner(headerBar, 6)
	UITheme.applyStoneGradient(headerBar)
	UITheme.addGothicFiligree(headerBar, C.BorderGold, false, true)

	local titleLbl = UITheme.makeLabel(headerBar, "", UDim2.fromOffset(540, 28), UDim2.fromOffset(18, 10), C.Gold, 18, Enum.TextXAlignment.Left, F.Display)
	titleLbl.ZIndex = 87
	local dustLbl = UITheme.makeLabel(headerBar, "", UDim2.fromOffset(240, 22), UDim2.new(1, -296, 0, 13), C.GoldBright, 12, Enum.TextXAlignment.Right, F.Mono)
	dustLbl.ZIndex = 87

	-- Left 6-Card Grid Container (Default + 5 Tier Skins)
	local cardsPanel = Instance.new("Frame")
	cardsPanel.Name = "CardsGridPanel"
	cardsPanel.Size = UDim2.fromOffset(472, 486)
	cardsPanel.Position = UDim2.fromOffset(16, 60)
	cardsPanel.BackgroundTransparency = 1
	cardsPanel.ZIndex = 86
	cardsPanel.Parent = win

	local cardsGrid = Instance.new("UIGridLayout")
	cardsGrid.CellSize = UDim2.fromOffset(230, 155)
	cardsGrid.CellPadding = UDim2.fromOffset(10, 10)
	cardsGrid.SortOrder = Enum.SortOrder.LayoutOrder
	cardsGrid.Parent = cardsPanel

	-- Right Live 3D Fitting Room Container
	local rightPanel = Instance.new("Frame")
	rightPanel.Name = "FittingArenaPanel"
	rightPanel.Size = UDim2.fromOffset(424, 486)
	rightPanel.Position = UDim2.fromOffset(500, 60)
	rightPanel.BackgroundColor3 = Color3.fromRGB(8, 11, 18)
	rightPanel.BorderSizePixel = 0
	rightPanel.ZIndex = 86
	rightPanel.Parent = win
	UITheme.applyCorner(rightPanel, 6)
	local rightStroke = UITheme.applyBorder(rightPanel, C.BorderGold, 1.4, 0)
	UITheme.applyStoneGradient(rightPanel)
	UITheme.addGothicFiligree(rightPanel, C.BorderGold, true, true)

	-- Live 3D ViewportFrame (Mounts real PBR R15 HeroModel3D + HeroVisualController!)
	local vpFrame = Instance.new("ViewportFrame")
	vpFrame.Name = "Live3DStage"
	vpFrame.Size = UDim2.fromOffset(408, 256)
	vpFrame.Position = UDim2.fromOffset(8, 8)
	vpFrame.BackgroundColor3 = Color3.fromRGB(11, 16, 26)
	vpFrame.BackgroundTransparency = 0
	vpFrame.BorderSizePixel = 0
	vpFrame.Ambient = Color3.fromRGB(126, 150, 182)
	vpFrame.LightColor = Color3.fromRGB(224, 238, 255)
	vpFrame.LightDirection = Vector3.new(-0.707, -0.707, -0.45)
	vpFrame.ZIndex = 87
	vpFrame.Parent = rightPanel
	UITheme.applyCorner(vpFrame, 5)
	local vpStroke = UITheme.applyBorder(vpFrame, Color3.fromRGB(48, 62, 86), 1.1, 0)

	-- Subtle lunar spotlight backdrop behind ViewportFrame via UIGradient
	local vpGrad = Instance.new("UIGradient")
	vpGrad.Rotation = 90
	vpGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(26, 36, 58)),
		ColorSequenceKeypoint.new(0.65, Color3.fromRGB(13, 18, 30)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(8, 10, 16)),
	})
	vpGrad.Parent = vpFrame

	local vpCam = Instance.new("Camera")
	vpCam.FieldOfView = 33
	vpCam.CFrame = CFrame.lookAt(Vector3.new(1.8, 5.1, 14.8), Vector3.new(0, 3.55, 0))
	vpCam.Parent = vpFrame
	vpFrame.CurrentCamera = vpCam

	-- WorldModel with Gothic Stone Pedestal (reused cleanly while open)
	local worldModel = Instance.new("WorldModel")
	worldModel.Name = "PedestalWorld"
	worldModel.Parent = vpFrame

	-- Carved 3-tier Gothic Pedestal (Cylinder height axis is local X -> rotate Z by pi/2!)
	makePedestalPart(worldModel, "PedestalBase", Vector3.new(0.55, 10.6, 10.6), Enum.Material.Slate, Color3.fromRGB(34, 40, 52), CFrame.new(0, -0.45, 0) * CFrame.Angles(0, 0, math.pi * 0.5), Enum.PartType.Cylinder)
	makePedestalPart(worldModel, "PedestalMid", Vector3.new(0.36, 8.2, 8.2), Enum.Material.Basalt, Color3.fromRGB(48, 56, 72), CFrame.new(0, -0.04, 0) * CFrame.Angles(0, 0, math.pi * 0.5), Enum.PartType.Cylinder)
	local pedestalRim = makePedestalPart(worldModel, "PedestalRim", Vector3.new(0.08, 8.45, 8.45), Enum.Material.Neon, C.Gold, CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.pi * 0.5), Enum.PartType.Cylinder, 0.22)
	-- Gothic Stone Arch backdrop pillars
	makePedestalPart(worldModel, "ArchPillarL", Vector3.new(1.1, 8.4, 1.1), Enum.Material.Slate, Color3.fromRGB(32, 38, 50), CFrame.new(-4.8, 3.6, -4.6))
	makePedestalPart(worldModel, "ArchPillarR", Vector3.new(1.1, 8.4, 1.1), Enum.Material.Slate, Color3.fromRGB(32, 38, 50), CFrame.new(4.8, 3.6, -4.6))
	makePedestalPart(worldModel, "ArchLintel", Vector3.new(11.2, 0.9, 1.2), Enum.Material.Slate, Color3.fromRGB(40, 48, 62), CFrame.new(0, 8.0, -4.6))
	local archGlyph = makePedestalPart(worldModel, "ArchKeystone", Vector3.new(0.85, 0.85, 0.35), Enum.Material.Neon, C.Gold, CFrame.new(0, 8.0, -3.95) * CFrame.Angles(0, 0, math.rad(45)), Enum.PartType.Block, 0.15)

	-- Zero-Allocation 2D VFX Overlay inside ViewportFrame (Aura motes, Dash ghosts/particles, Strike arc, Burst ring)
	local fxOverlay = Instance.new("Frame")
	fxOverlay.Name = "PreviewFxOverlay"
	fxOverlay.Size = UDim2.fromScale(1, 1)
	fxOverlay.BackgroundTransparency = 1
	fxOverlay.ClipsDescendants = true
	fxOverlay.ZIndex = 90
	fxOverlay.Parent = vpFrame

	local dashGhostFrames: { Frame } = {}
	for i = 1, 3 do
		local gf = Instance.new("Frame")
		gf.Name = "DashGhost" .. tostring(i)
		gf.AnchorPoint = Vector2.new(0.5, 0.5)
		gf.Size = UDim2.fromOffset(48 - i * 6, 108 - i * 8)
		gf.Position = UDim2.fromScale(0.5, 0.5)
		gf.BackgroundColor3 = C.Gold
		gf.BackgroundTransparency = 1
		gf.BorderSizePixel = 0
		gf.Visible = false
		gf.ZIndex = 90
		gf.Parent = fxOverlay
		UITheme.applyCorner(gf, 20)
		table.insert(dashGhostFrames, gf)
	end

	local burstRing = Instance.new("Frame")
	burstRing.Name = "PreviewBurstRing"
	burstRing.AnchorPoint = Vector2.new(0.5, 0.5)
	burstRing.Position = UDim2.fromScale(0.5, 0.56)
	burstRing.Size = UDim2.fromOffset(20, 20)
	burstRing.BackgroundTransparency = 1
	burstRing.Visible = false
	burstRing.ZIndex = 91
	burstRing.Parent = fxOverlay
	UITheme.applyCorner(burstRing, 999)
	local burstStroke = UITheme.applyBorder(burstRing, C.GoldBright, 3.0, 0)

	local strikeArc = Instance.new("TextLabel")
	strikeArc.Name = "PreviewStrikeArc"
	strikeArc.AnchorPoint = Vector2.new(0.5, 0.5)
	strikeArc.Position = UDim2.fromScale(0.54, 0.48)
	strikeArc.Size = UDim2.fromOffset(210, 90)
	strikeArc.BackgroundTransparency = 1
	strikeArc.Font = Enum.Font.Code
	strikeArc.TextSize = 36
	strikeArc.Text = "━━✦═══>>"
	strikeArc.TextColor3 = C.GoldBright
	strikeArc.TextStrokeTransparency = 0.1
	strikeArc.TextStrokeColor3 = Color3.new(1, 1, 1)
	strikeArc.Visible = false
	strikeArc.ZIndex = 92
	strikeArc.Parent = fxOverlay

	local fxPool: { FxParticle } = {}
	for i = 1, 18 do
		local lbl = Instance.new("TextLabel")
		lbl.Name = "FxP" .. tostring(i)
		lbl.AnchorPoint = Vector2.new(0.5, 0.5)
		lbl.Size = UDim2.fromOffset(24, 24)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.Code
		lbl.TextSize = 18
		lbl.Text = "✦"
		lbl.TextColor3 = C.GoldBright
		lbl.TextStrokeTransparency = 0.35
		lbl.Visible = false
		lbl.ZIndex = 91
		lbl.Parent = fxOverlay
		table.insert(fxPool, { lbl = lbl, active = false, x = 0.5, y = 0.5, vx = 0, vy = 0, age = 0, life = 0.5 })
	end

	-- Mode Pill Badge (top-left of Viewport) + Rarity Badge (top-right)
	local modeBadge = UITheme.makeLabel(vpFrame, "", UDim2.fromOffset(140, 18), UDim2.fromOffset(10, 6), C.TextSecondary, 10, Enum.TextXAlignment.Left, F.Mono)
	modeBadge.ZIndex = 93
	local rarityBadge = UITheme.makeLabel(vpFrame, "", UDim2.fromOffset(156, 18), UDim2.new(1, -166, 0, 6), C.Gold, 10, Enum.TextXAlignment.Right, F.Mono)
	rarityBadge.ZIndex = 93

	-- Interactive Action Buttons Row (below Viewport)
	local actionBtnRow = Instance.new("Frame")
	actionBtnRow.Name = "ActionButtonsRow"
	actionBtnRow.Size = UDim2.fromOffset(408, 32)
	actionBtnRow.Position = UDim2.fromOffset(8, 270)
	actionBtnRow.BackgroundTransparency = 1
	actionBtnRow.ZIndex = 88
	actionBtnRow.Parent = rightPanel

	-- Skin Info & Dynamic Feature Tags Area
	local infoArea = Instance.new("Frame")
	infoArea.Name = "SkinInfoArea"
	infoArea.Size = UDim2.fromOffset(408, 134)
	infoArea.Position = UDim2.fromOffset(8, 306)
	infoArea.BackgroundTransparency = 1
	infoArea.ZIndex = 88
	infoArea.Parent = rightPanel

	-- Bottom Equip / Craft / Find in Reliquary Bar
	local bottomBar = Instance.new("Frame")
	bottomBar.Name = "BottomActionBar"
	bottomBar.Size = UDim2.fromOffset(408, 38)
	bottomBar.Position = UDim2.fromOffset(8, 442)
	bottomBar.BackgroundTransparency = 1
	bottomBar.ZIndex = 88
	bottomBar.Parent = rightPanel

	-- Runtime State
	local curHeroId = "hero_cassian"
	local curProfile: any = nil
	local curLang = "RU"
	local previewSkinId: string? = nil -- "" means default, nil means follow equipped
	local previewMode: "Idle" | "Walk" | "Dash" | "Strike" = "Idle"
	local previewActor: HeroModel3D.Hero3DActor? = nil
	local previewConn: RBXScriptConnection? = nil
	local cardCleanups: { () -> () } = {}
	type CardRef = { btn: TextButton, stroke: UIStroke, skinId: string?, borderBaseCol: Color3, isEq: boolean, isOwned: boolean }
	local cardRefs: { CardRef } = {}
	local activeSkinVisual: any = nil
	local activeAccentCol: Color3 = C.Gold

	local animClock = 0
	local modeTimer = 0
	local strikeCombo = 1
	local nextAmbientClock = 0
	local nextDashFxClock = 0
	local burstAge = 99
	local burstCol = C.GoldBright
	local strikeFxAge = 99
	local strikeFxCol = C.GoldBright

	local function sfx()
		if cb.OnClickSfx then cb.OnClickSfx() end
	end

	local function clearFxPool()
		for i = 1, #fxPool do
			fxPool[i].active = false
			fxPool[i].lbl.Visible = false
		end
		for i = 1, #dashGhostFrames do
			dashGhostFrames[i].Visible = false
		end
		burstRing.Visible = false
		strikeArc.Visible = false
		burstAge = 99
		strikeFxAge = 99
	end

	local function spawnFxParticle(x: number, y: number, vx: number, vy: number, glyph: string, col: Color3, life: number, textSize: number?)
		for i = 1, #fxPool do
			local p = fxPool[i]
			if not p.active then
				p.active = true
				p.x = x
				p.y = y
				p.vx = vx
				p.vy = vy
				p.age = 0
				p.life = life
				p.lbl.Text = glyph
				p.lbl.TextColor3 = col
				p.lbl.TextSize = textSize or 17
				p.lbl.TextTransparency = 0.05
				p.lbl.Position = UDim2.fromScale(x, y)
				p.lbl.Visible = true
				return
			end
		end
	end

	local function triggerBurst(col: Color3)
		burstAge = 0
		burstCol = col
		burstStroke.Color = col
		burstRing.Visible = true
	end

	local function triggerStrikeFx(col: Color3, combo: number)
		strikeFxAge = 0
		strikeFxCol = col
		strikeArc.TextColor3 = col
		strikeArc.Text = if combo == 3 then "✦═══◈═══✦" elseif combo == 2 then "<<═══✦━━" else "━━✦═══>>"
		strikeArc.Rotation = if combo == 2 then -14 elseif combo == 3 then 0 else 12
		strikeArc.Visible = true
		for i = 1, 6 do
			local a = (i - 1) * (math.pi * 2 / 6)
			spawnFxParticle(0.54, 0.48, math.cos(a) * 0.45, math.sin(a) * 0.45, if i % 2 == 0 then "✦" else "*", col, 0.36, 18)
		end
	end

	local function cleanupCards()
		for i = 1, #cardCleanups do
			pcall(cardCleanups[i])
		end
		table.clear(cardCleanups)
		table.clear(cardRefs)
		for _, ch in ipairs(cardsPanel:GetChildren()) do
			if not ch:IsA("UIGridLayout") then
				ch:Destroy()
			end
		end
	end

	local function clearFrameChildren(f: Frame)
		for _, ch in ipairs(f:GetChildren()) do
			ch:Destroy()
		end
	end

	local function stopPreview()
		if previewConn then
			previewConn:Disconnect()
			previewConn = nil
		end
		if previewActor then
			HeroModel3D.destroy(previewActor)
			previewActor = nil
		end
		cleanupCards()
		clearFxPool()
	end

	local function ensurePreviewLoop()
		if previewConn then return end
		previewConn = RunService.RenderStepped:Connect(function(dt)
			if not overlay.Visible or not previewActor then return end
			local safeDt = math.clamp(dt, 0.001, 0.05)
			animClock += safeDt
			modeTimer += safeDt

			local sv = activeSkinVisual
			local wx, wz = 0, 0
			local animName = "Idle"
			local aimX, aimZ = 0.30, 0.95
			local vx, vz = 0, 0

			if previewMode == "Idle" then
				local sway = math.sin(animClock * 0.75) * 0.42
				aimX = math.sin(sway + 0.28)
				aimZ = math.cos(sway + 0.28)
				animName = "Idle"
			elseif previewMode == "Walk" then
				animName = "Run"
				aimX = 0.52
				aimZ = 0.85
				vx = 4.2
				vz = 6.8
				if animClock >= nextAmbientClock then
					nextAmbientClock = animClock + 0.14
					local style = if sv and sv.DashVFX then sv.DashVFX.ParticleStyle else "Ash"
					local gl = STYLE_GLYPHS[style] or STYLE_GLYPHS.Ash
					local col = if sv and sv.AuraVFX and sv.AuraVFX.Type ~= "None" then sv.AuraVFX.Color else activeAccentCol
					spawnFxParticle(0.45 + (math.random() - 0.5) * 0.08, 0.78, -0.18, -0.12 - math.random() * 0.14, gl[math.random(1, #gl)], col, 0.45, 15)
				end
			elseif previewMode == "Dash" then
				local cycle = 0.72
				local phase = (modeTimer % cycle) / cycle
				if phase < 0.52 then
					animName = "Dash"
					local u = phase / 0.52
					wx = -2.4 + u * 4.8
					aimX = 0.94
					aimZ = 0.34
					vx = 18
					vz = 6
					local dCol = if sv and sv.DashVFX then sv.DashVFX.AfterimageColor else activeAccentCol
					for g = 1, #dashGhostFrames do
						local gf = dashGhostFrames[g]
						gf.Visible = true
						gf.BackgroundColor3 = dCol
						gf.Position = UDim2.fromScale(0.32 + u * 0.36 - g * 0.065, 0.50)
						gf.BackgroundTransparency = math.clamp(0.46 + g * 0.15, 0.42, 0.92)
					end
					if animClock >= nextDashFxClock then
						nextDashFxClock = animClock + 0.06
						local style = if sv and sv.DashVFX then sv.DashVFX.ParticleStyle else "Ash"
						local gl = STYLE_GLYPHS[style] or STYLE_GLYPHS.Ash
						local coreC = if sv and sv.Palette then sv.Palette.EmissiveCore else dCol
						for k = 1, 2 do
							spawnFxParticle(0.32 + u * 0.36, 0.42 + (math.random() - 0.5) * 0.28, -0.26 - math.random() * 0.25, (math.random() - 0.5) * 0.26, gl[math.random(1, #gl)], if k == 1 then dCol else coreC, 0.40, 17)
						end
					end
				else
					animName = "Idle"
					local restU = (phase - 0.52) / 0.48
					wx = 2.4 * (1 - restU)
					aimX = 0.36
					aimZ = 0.93
					for g = 1, #dashGhostFrames do
						dashGhostFrames[g].Visible = false
					end
					if restU < 0.08 and burstAge > 0.22 and sv and sv.DashVFX and sv.DashVFX.BurstOnEnd then
						local bCol = sv.DashVFX.AfterimageColor
						triggerBurst(bCol)
						local gl = STYLE_GLYPHS[sv.DashVFX.ParticleStyle] or STYLE_GLYPHS.GoldenEmbers
						for k = 1, 6 do
							local a = (k - 1) * (math.pi * 2 / 6)
							spawnFxParticle(0.64, 0.52, math.cos(a) * 0.42, math.sin(a) * 0.36, gl[((k - 1) % #gl) + 1], if k % 2 == 0 then sv.Palette.EmissiveCore else bCol, 0.42, 18)
						end
					end
				end
			elseif previewMode == "Strike" then
				local cycle = 0.68
				local stepIdx = (math.floor(modeTimer / cycle) % 3) + 1
				local phase = (modeTimer % cycle) / cycle
				if stepIdx ~= strikeCombo then
					strikeCombo = stepIdx
					local wCol = if sv and sv.WeaponVFXTint and sv.WeaponVFXTint.Enabled then sv.WeaponVFXTint.BloomColor else activeAccentCol
					triggerStrikeFx(wCol, strikeCombo)
				elseif phase < 0.06 and strikeFxAge > 0.28 then
					local wCol = if sv and sv.WeaponVFXTint and sv.WeaponVFXTint.Enabled then sv.WeaponVFXTint.BloomColor else activeAccentCol
					triggerStrikeFx(wCol, strikeCombo)
				end
				animName = if phase < 0.58 then ("Attack" .. tostring(strikeCombo)) else "Idle"
				aimX = 0.55
				aimZ = 0.83
			end

			-- Ambient Aura floating motes for skins with AuraVFX
			if previewMode ~= "Walk" and sv and sv.AuraVFX and (sv.AuraVFX.Type ~= "None" or sv.AuraVFX.IdleFloatingParticles) and animClock >= nextAmbientClock then
				nextAmbientClock = animClock + (if sv.Rarity == "Ascended" then 0.16 elseif sv.Rarity == "Mythic" then 0.22 else 0.32)
				local gl = STYLE_GLYPHS[sv.DashVFX.ParticleStyle] or STYLE_GLYPHS.GoldenEmbers
				local pCol = if math.random() < 0.5 then sv.AuraVFX.Color else sv.Palette.EmissiveCore
				spawnFxParticle(0.32 + math.random() * 0.36, 0.76 - math.random() * 0.16, (math.random() - 0.5) * 0.08, -0.22 - math.random() * 0.18, gl[math.random(1, #gl)], pCol, 0.72, 15)
			end

			-- Step 3D HeroModel3D + 3D HeroVisualController attachments inside WorldModel!
			HeroModel3D.step(previewActor, safeDt, wx, wz, 0, animName, 1, animClock, 0, aimX, aimZ, vx, vz)

			-- Step 2D VFX Overlay Pool (zero allocations!)
			for i = 1, #fxPool do
				local p = fxPool[i]
				if p.active then
					p.age += safeDt
					if p.age >= p.life then
						p.active = false
						p.lbl.Visible = false
					else
						local u = p.age / p.life
						p.x += p.vx * safeDt
						p.y += p.vy * safeDt
						p.lbl.Position = UDim2.fromScale(p.x, p.y)
						p.lbl.TextTransparency = math.clamp(0.05 + u * 0.95, 0, 1)
					end
				end
			end

			if burstAge < 0.32 then
				burstAge += safeDt
				local u = math.clamp(burstAge / 0.32, 0, 1)
				local sz = math.floor(28 + u * 168)
				burstRing.Size = UDim2.fromOffset(sz, math.floor(sz * 0.56))
				burstStroke.Transparency = math.clamp(u ^ 0.9, 0, 1)
				if u >= 1 then burstRing.Visible = false end
			end

			if strikeFxAge < 0.26 then
				strikeFxAge += safeDt
				local u = math.clamp(strikeFxAge / 0.26, 0, 1)
				strikeArc.TextTransparency = math.clamp(u ^ 1.1, 0, 1)
				strikeArc.TextStrokeTransparency = math.clamp(0.1 + u * 0.9, 0, 1)
				strikeArc.Position = UDim2.fromScale(0.50 + u * 0.10, 0.46 - u * 0.04)
				if u >= 1 then strikeArc.Visible = false end
			end
		end)
	end

	local renderCards: () -> ()
	local renderPreviewPanel: () -> ()
	local function updateCardHighlights(selectedId: string?)
		for _, cr in ipairs(cardRefs) do
			local isSel = (cr.skinId == selectedId)
			cr.btn.BackgroundColor3 = if isSel then Color3.fromRGB(22, 27, 40) else Color3.fromRGB(13, 17, 26)
			cr.stroke.Color = if cr.isEq then C.GoldBright else cr.borderBaseCol
			cr.stroke.Thickness = if isSel or cr.isEq then 1.9 else 1.1
			cr.stroke.Transparency = if cr.isOwned or isSel then 0 else 0.35
		end
	end

	local function setMode(mode: "Idle" | "Walk" | "Dash" | "Strike")
		previewMode = mode
		modeTimer = 0
		strikeCombo = 1
		clearFxPool()
		if mode == "Strike" then
			local sv = activeSkinVisual
			local wCol = if sv and sv.WeaponVFXTint and sv.WeaponVFXTint.Enabled then sv.WeaponVFXTint.BloomColor else activeAccentCol
			triggerStrikeFx(wCol, 1)
		end
		if overlay.Visible then renderPreviewPanel() end
	end

	-- Close Button in Header
	local closeBtn, _, closeLbl = UITheme.makeButton(headerBar, {
		text = "X",
		size = UDim2.fromOffset(32, 30),
		pos = UDim2.new(1, -44, 0, 9),
		accent = C.Gold,
		textColor = C.TextPrimary,
		textSize = 13,
		onClick = function()
			sfx()
			stopPreview()
			overlay.Visible = false
		end,
	})
	closeBtn.ZIndex = 88
	closeLbl.ZIndex = 89

	renderPreviewPanel = function()
		if not curProfile then return end
		clearFrameChildren(actionBtnRow)
		clearFrameChildren(infoArea)
		clearFrameChildren(bottomBar)

		local hCfg = GameConfig.Heroes[curHeroId] or GameConfig.Heroes.hero_cassian
		local unlocked = curProfile.UnlockedSkins or {}
		local equipped = curProfile.EquippedSkins or {}
		local eqSkinId = equipped[curHeroId]
		local dust = math.floor(tonumber(curProfile.RelicDust or curProfile.relicDust) or 0)
		local activePreviewId = if previewSkinId ~= nil then previewSkinId else eqSkinId
		local activeSkin = if activePreviewId and activePreviewId ~= "" then SkinRegistry.Get(activePreviewId) else nil
		local spec = EntitySpriteRegistry.getHero(curHeroId, if activeSkin then activeSkin.Id else nil)
		local rMeta = if activeSkin then ItemRegistry.GetRarityMeta(activeSkin.Rarity) else nil
		local accCol = if rMeta then rMeta.Color3 else spec.AccentColor

		activeSkinVisual = (spec :: any).SkinVisual
		activeAccentCol = spec.AccentColor
		updateCardHighlights(if activeSkin then activeSkin.Id else nil)

		titleLbl.Text = (if curLang == "RU" then "ПРИМЕРОЧНАЯ СТРАЖА · " else "WARDEN FITTING ROOM · ") .. (if curLang == "RU" then hCfg.titleRU else hCfg.titleEN)
		dustLbl.Text = string.format("%s: %d", if curLang == "RU" then "Пыль Реликвий" else "Relic Dust", dust)

		rightStroke.Color = accCol
		vpStroke.Color = accCol
		pedestalRim.Color = if activeSkinVisual then activeSkinVisual.Palette.EmissiveCore else spec.AccentColor
		archGlyph.Color = accCol

		-- Mount or instantaneously swap HeroModel3D + 3D HeroVisualController skin inside ViewportFrame!
		if not previewActor then
			previewActor = HeroModel3D.createActor(worldModel, worldModel, spec, false, true)
		else
			HeroModel3D.setSpec(previewActor, spec, 1.0)
		end
		ensurePreviewLoop()

		modeBadge.Text = if previewMode == "Walk" then (if curLang == "RU" then "▶ ШАГ" else "▶ WALK")
			elseif previewMode == "Dash" then (if curLang == "RU" then "▶ РЫВОК" else "▶ DASH")
			elseif previewMode == "Strike" then (if curLang == "RU" then "▶ УДАР" else "▶ STRIKE")
			else (if curLang == "RU" then "◆ СТОЙКА" else "◆ IDLE")
		rarityBadge.Text = if rMeta then string.upper(if curLang == "RU" then rMeta.LabelRU else rMeta.LabelEN) else (if curLang == "RU" then "БАЗОВЫЙ" else "DEFAULT")
		rarityBadge.TextColor3 = accCol

		-- 3 Interactive Preview Buttons: [ Шаг ], [ Рывок ], [ Удар ]
		local btnW = 130
		local modeButtons: { { id: "Walk" | "Dash" | "Strike", ru: string, en: string } } = {
			{ id = "Walk", ru = "Шаг", en = "Walk" },
			{ id = "Dash", ru = "Рывок", en = "Dash" },
			{ id = "Strike", ru = "Удар", en = "Strike" },
		}
		for idx, mb in ipairs(modeButtons) do
			local isAct = (previewMode == mb.id)
			local b = UITheme.makeButton(actionBtnRow, {
				text = "[ " .. (if curLang == "RU" then mb.ru else mb.en) .. " ]",
				size = UDim2.fromOffset(btnW, 30),
				pos = UDim2.fromOffset((idx - 1) * (btnW + 9), 1),
				accent = if isAct then accCol else C.Border,
				bgColor = if isAct then Color3.fromRGB(28, 32, 46) else C.Surface,
				textColor = if isAct then C.White else C.TextSecondary,
				textSize = 11,
				font = F.Mono,
				onClick = function()
					sfx()
					if previewMode == mb.id then
						setMode("Idle")
					else
						setMode(mb.id)
					end
				end,
			})
			b.ZIndex = 89
		end

		-- Skin Title, Lore & Dynamic Feature Tags
		local skName = if activeSkin then (if curLang == "RU" then activeSkin.TitleRU else activeSkin.TitleEN) else (if curLang == "RU" then "Базовый облик Стража" else "Default Warden Vestment")
		local skLore = if activeSkin then (if curLang == "RU" then activeSkin.LoreRU else activeSkin.LoreEN) else (if curLang == "RU" then "Классическое облачение Стража Ночного Дозора." else "Standard vestments of the Night Watch.")
		UITheme.makeLabel(infoArea, skName, UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 0), accCol, 15, Enum.TextXAlignment.Left, F.Heading).ZIndex = 89
		UITheme.makeLabel(infoArea, skLore, UDim2.new(1, 0, 0, 32), UDim2.fromOffset(0, 22), C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Body, true).ZIndex = 89

		-- Feature Tags Strip (◆ Уникальный силуэт, ◆ Особый рывок, ◆ Аура ..., ◆ VFX оружия)
		local tagsWrap = Instance.new("Frame")
		tagsWrap.Name = "FeatureTagsWrap"
		tagsWrap.Size = UDim2.new(1, 0, 0, 52)
		tagsWrap.Position = UDim2.fromOffset(0, 58)
		tagsWrap.BackgroundTransparency = 1
		tagsWrap.ZIndex = 89
		tagsWrap.Parent = infoArea
		local tLayout = Instance.new("UIGridLayout")
		tLayout.CellSize = UDim2.fromOffset(198, 22)
		tLayout.CellPadding = UDim2.fromOffset(8, 6)
		tLayout.Parent = tagsWrap

		local tags = SkinRegistry.GetFeatureTags(activeSkin, curLang)
		for idx, tagText in ipairs(tags) do
			if idx > 4 then break end
			local pill = Instance.new("Frame")
			pill.BackgroundColor3 = Color3.fromRGB(18, 22, 34)
			pill.BorderSizePixel = 0
			pill.ZIndex = 90
			pill.Parent = tagsWrap
			UITheme.applyCorner(pill, 4)
			UITheme.applyBorder(pill, accCol, 1, 0.45)
			UITheme.makeLabel(pill, tagText, UDim2.new(1, -10, 1, 0), UDim2.fromOffset(6, 0), C.TextPrimary, 10, Enum.TextXAlignment.Left, F.Mono).ZIndex = 91
		end

		UITheme.makeLabel(infoArea, if curLang == "RU" then "0% боевых бонусов · 100% косметика" else "0% combat stats · 100% cosmetic", UDim2.new(1, 0, 0, 14), UDim2.fromOffset(0, 116), C.TextMuted, 10, Enum.TextXAlignment.Left, F.Mono).ZIndex = 89

		-- Bottom Action Row: [ Экипировать ] OR [ Скрафтить за X Пыли ] + [ Найти в Реликварии ]
		local isActiveDefault = (activeSkin == nil)
		local isActiveEq = if isActiveDefault then (eqSkinId == nil or eqSkinId == "") else (eqSkinId == activeSkin.Id)
		local isActiveOwned = isActiveDefault or (activeSkin ~= nil and unlocked[activeSkin.Id] == true)

		if isActiveEq then
			UITheme.makeButton(bottomBar, {
				text = if curLang == "RU" then "✓ ОБЛИК НАДЕТ" else "✓ EQUIPPED",
				size = UDim2.fromOffset(408, 36),
				pos = UDim2.fromOffset(0, 1),
				accent = C.Gold,
				bgColor = Color3.fromRGB(38, 32, 18),
				textColor = C.GoldBright,
				textSize = 12,
				font = F.Heading,
				onClick = function() end,
			}).ZIndex = 90
		elseif isActiveOwned then
			local targetId = if activeSkin then activeSkin.Id else "default"
			UITheme.makeButton(bottomBar, {
				text = if curLang == "RU" then "ЭКИПИРОВАТЬ ОБЛИК" else "EQUIP SKIN",
				size = UDim2.fromOffset(408, 36),
				pos = UDim2.fromOffset(0, 1),
				accent = C.Teal,
				bgColor = Color3.fromRGB(16, 36, 38),
				textColor = C.White,
				textSize = 12,
				font = F.Heading,
				onClick = function()
					sfx()
					previewSkinId = if activeSkin then activeSkin.Id else ""
					cb.OnEquipSkin(curHeroId, targetId)
				end,
			}).ZIndex = 90
		elseif activeSkin then
			local canCraft = (dust >= activeSkin.CraftDustCost)
			UITheme.makeButton(bottomBar, {
				text = string.format(if curLang == "RU" then "Скрафтить (%d Пыли)" else "Craft (%d Dust)", activeSkin.CraftDustCost),
				size = UDim2.fromOffset(204, 36),
				pos = UDim2.fromOffset(0, 1),
				accent = if canCraft then C.Violet else C.BorderSubtle,
				bgColor = if canCraft then Color3.fromRGB(36, 22, 52) else C.Surface,
				textColor = if canCraft then C.White else C.TextMuted,
				textSize = 11,
				font = F.Mono,
				onClick = function()
					if canCraft then
						sfx()
						previewSkinId = activeSkin.Id
						cb.OnCraftSkin(activeSkin.Id)
					end
				end,
			}).ZIndex = 90

			UITheme.makeButton(bottomBar, {
				text = if curLang == "RU" then "Найти в Реликварии" else "Find in Reliquary",
				size = UDim2.fromOffset(196, 36),
				pos = UDim2.fromOffset(212, 1),
				accent = C.Gold,
				bgColor = Color3.fromRGB(32, 26, 16),
				textColor = C.GoldBright,
				textSize = 11,
				font = F.Mono,
				onClick = function()
					sfx()
					stopPreview()
					overlay.Visible = false
					if cb.OnOpenReliquary then cb.OnOpenReliquary() end
				end,
			}).ZIndex = 90
		end
	end

	renderCards = function()
		if not curProfile then return end
		cleanupCards()
		local hCfg = GameConfig.Heroes[curHeroId] or GameConfig.Heroes.hero_cassian
		local unlocked = curProfile.UnlockedSkins or {}
		local equipped = curProfile.EquippedSkins or {}
		local eqSkinId = equipped[curHeroId]
		local activePreviewId = if previewSkinId ~= nil then previewSkinId else eqSkinId
		local activeSkin = if activePreviewId and activePreviewId ~= "" then SkinRegistry.Get(activePreviewId) else nil

		-- Left 6-Card Grid: Card 1 (Default) + Cards 2..6 (5 Tier Skins)
		local function buildSkinCard(layoutOrder: number, sk: SkinRegistry.SkinDef?)
			local isDef = (sk == nil)
			local isOwned = isDef or (sk ~= nil and unlocked[sk.Id] == true)
			local isEq = if isDef then (eqSkinId == nil or eqSkinId == "") else (sk ~= nil and eqSkinId == sk.Id)
			local isSelected = if isDef then (activeSkin == nil) else (sk ~= nil and activeSkin ~= nil and activeSkin.Id == sk.Id)
			local cardMeta = if sk then ItemRegistry.GetRarityMeta(sk.Rarity) else nil
			local baseBorderCol = if cardMeta then cardMeta.Color3 else C.Border
			local borderCol = if isEq then C.GoldBright else baseBorderCol
			local cardAccent = if sk then Color3.fromHex(sk.AccentHex) else UITheme.getAccent(curHeroId, hCfg.colorHex, C.Gold)

			local card = Instance.new("TextButton")
			card.Name = "SkinCard_" .. (if sk then sk.Id else "default")
			card.BackgroundColor3 = if isSelected then Color3.fromRGB(22, 27, 40) else Color3.fromRGB(13, 17, 26)
			card.BorderSizePixel = 0
			card.Text = ""
			card.AutoButtonColor = false
			card.LayoutOrder = layoutOrder
			card.ZIndex = 87
			card.Parent = cardsPanel
			UITheme.applyCorner(card, 5)
			local st = UITheme.applyBorder(card, borderCol, if isSelected or isEq then 1.9 else 1.1, if isOwned or isSelected then 0 else 0.35)
			table.insert(cardRefs, { btn = card, stroke = st, skinId = if sk then sk.Id else nil, borderBaseCol = baseBorderCol, isEq = isEq, isOwned = isOwned })

			-- Portrait Thumbnail (shows the actual skin silhouette!)
			local thumb = Instance.new("Frame")
			thumb.Size = UDim2.fromOffset(54, 64)
			thumb.Position = UDim2.fromOffset(10, 10)
			thumb.BackgroundColor3 = Color3.fromRGB(8, 11, 18)
			thumb.BorderSizePixel = 0
			thumb.ClipsDescendants = true
			thumb.ZIndex = 88
			thumb.Parent = card
			UITheme.applyCorner(thumb, 4)
			UITheme.applyBorder(thumb, cardAccent, 1, 0.2)
			if cb.MountPortrait then
				local cleanup = cb.MountPortrait(curHeroId, thumb, cardAccent, if sk then sk.Id else nil)
				if cleanup then table.insert(cardCleanups, cleanup) end
			end

			local titleTxt = if sk then (if curLang == "RU" then sk.TitleRU else sk.TitleEN) else (if curLang == "RU" then "Базовый облик" else "Default Skin")
			local tierTxt = if cardMeta then (if curLang == "RU" then cardMeta.LabelRU else cardMeta.LabelEN) else (if curLang == "RU" then "Классика" else "Classic")
			UITheme.makeLabel(card, tierTxt, UDim2.fromOffset(146, 14), UDim2.fromOffset(72, 10), if cardMeta then cardMeta.Color3 else C.TextMuted, 10, Enum.TextXAlignment.Left, F.Mono).ZIndex = 89
			UITheme.makeLabel(card, titleTxt, UDim2.fromOffset(146, 36), UDim2.fromOffset(72, 26), if isOwned then C.TextPrimary else C.TextSecondary, 12, Enum.TextXAlignment.Left, F.Heading, true).ZIndex = 89

			-- Status Footer Strip (НАДЕТО / ОТКРЫТО / 🔒 X Пыли)
			local foot = Instance.new("Frame")
			foot.Size = UDim2.new(1, -20, 0, 24)
			foot.Position = UDim2.new(0, 10, 1, -32)
			foot.BackgroundColor3 = if isEq then Color3.fromRGB(40, 34, 18) elseif isOwned then Color3.fromRGB(16, 30, 32) else Color3.fromRGB(18, 20, 30)
			foot.BorderSizePixel = 0
			foot.ZIndex = 88
			foot.Parent = card
			UITheme.applyCorner(foot, 4)
			UITheme.applyBorder(foot, if isEq then C.Gold elseif isOwned then C.Teal else C.BorderSubtle, 1, 0.35)

			local statusTxt = if isEq then (if curLang == "RU" then "✓ НАДЕТО" else "✓ EQUIPPED")
				elseif isOwned then (if curLang == "RU" then "ОТКРЫТО · ОСМОТР" else "OWNED · PREVIEW")
				elseif sk then string.format(if curLang == "RU" then "🔒 %d Пыли" else "🔒 %d Dust", sk.CraftDustCost)
				else ""
			local statusCol = if isEq then C.GoldBright elseif isOwned then C.Teal else C.TextSecondary
			UITheme.makeLabel(foot, statusTxt, UDim2.fromScale(1, 1), UDim2.new(), statusCol, 10, Enum.TextXAlignment.Center, F.Mono).ZIndex = 89

			-- Localized Feature Hint Tag (0% raw code identifiers!)
			local cardTags = SkinRegistry.GetFeatureTags(sk, curLang)
			local shortHint = if #cardTags > 0 then cardTags[#cardTags] else (if curLang == "RU" then "◆ Классический облик" else "◆ Classic Vestment")
			UITheme.makeLabel(card, shortHint, UDim2.new(1, -20, 0, 16), UDim2.fromOffset(10, 86), C.TextMuted, 9, Enum.TextXAlignment.Left, F.Mono).ZIndex = 89

			card.MouseButton1Click:Connect(function()
				sfx()
				previewSkinId = if sk then sk.Id else ""
				clearFxPool()
				renderPreviewPanel()
			end)
		end

		buildSkinCard(1, nil)
		for idx, sk in ipairs(SkinRegistry.GetForHero(curHeroId)) do
			buildSkinCard(idx + 1, sk)
		end
	end

	return {
		Overlay = overlay,
		Open = function(heroId, profile, lang)
			curHeroId = heroId
			curProfile = profile
			curLang = lang
			previewSkinId = nil
			previewMode = "Idle"
			modeTimer = 0
			updateScale()
			overlay.Visible = true
			renderCards()
			renderPreviewPanel()
		end,
		Refresh = function(profile, lang)
			curProfile = profile
			curLang = lang
			if overlay.Visible then
				renderCards()
				renderPreviewPanel()
			end
		end,
		Close = function()
			stopPreview()
			overlay.Visible = false
		end,
		IsOpen = function(): boolean
			return overlay.Visible
		end,
		PreviewSkin = function(skinId: string?)
			previewSkinId = skinId or ""
			clearFxPool()
			if overlay.Visible then renderPreviewPanel() end
		end,
		SetActionMode = function(mode: "Idle" | "Walk" | "Dash" | "Strike")
			setMode(mode)
		end,
		GetDiagnostics = function()
			local cnt = 0
			if previewActor and previewActor.model then
				cnt = #previewActor.model:GetDescendants()
			end
			local cards = 0
			for _, ch in ipairs(cardsPanel:GetChildren()) do
				if ch:IsA("TextButton") then cards += 1 end
			end
			return {
				previewParts = cnt,
				activeCards = cards,
				mode = previewMode,
				skinId = tostring(previewSkinId or ""),
			}
		end,
	}
end

return SkinWardrobeUI