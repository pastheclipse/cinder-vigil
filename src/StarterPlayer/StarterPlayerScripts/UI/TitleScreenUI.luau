--!strict
--!optimize 2
-- TitleScreenUI.luau
-- Atmospheric AAA Dark-Gothic Intro & Title Screen for "Cinder Vigil" by HanamiInteractive:
--   * Phase 1: Minimalist HanamiInteractive silver blossom-crest studio splash (skippable)
--   * Phase 2: Pure obsidian-black title screen with distressed antique-ivory "Cinder Vigil"
--     botanical filigree logo + misty smoke, "ver. 1.0", live 3D moonlit weapons planted in
--     rippling dark water (ViewportFrame + concentric ripples & reflections), drifting pale
--     ash petals, breathing "Press Any Button / Нажмите любую клавишу" prompt, and
--     "© 2026 HanamiInteractive. All Rights Reserved." copyright bar!
--   * Zero memory leaks: cleans up RenderStepped, InputBegan & ScreenGui on dismiss.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local TitleScreenUI = {}

local ASSET_TITLE_LOGO = "rbxassetid://113637119579339"
local ASSET_WATER_RIPPLES = "rbxassetid://80962669090130"
local ASSET_HANAMI_EMBLEM = "rbxassetid://136341618599776"

local active = false
local activeGui: ScreenGui? = nil

function TitleScreenUI.isActive(): boolean
	return active
end

local function makeVpPart(
	parent: Instance,
	size: Vector3,
	cf: CFrame,
	mat: Enum.Material,
	col: Color3,
	shape: Enum.PartType?,
	trans: number?
): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.Size = size
	p.CFrame = cf
	p.Material = mat
	p.Color = col
	p.Transparency = trans or 0
	if shape then p.Shape = shape end
	p.Parent = parent
	return p
end

local function makeVpWedge(
	parent: Instance,
	size: Vector3,
	cf: CFrame,
	mat: Enum.Material,
	col: Color3,
	trans: number?
): WedgePart
	local p = Instance.new("WedgePart")
	p.Anchored = true
	p.CanCollide = false
	p.Size = size
	p.CFrame = cf
	p.Material = mat
	p.Color = col
	p.Transparency = trans or 0
	p.Parent = parent
	return p
end

local function buildMoonlitWeaponsScene(vp: ViewportFrame)
	local wm = Instance.new("WorldModel")
	wm.Parent = vp

	local silverBright = Color3.fromRGB(238, 240, 244)
	local silverMid = Color3.fromRGB(186, 192, 202)
	local silverDark = Color3.fromRGB(118, 126, 138)
	local moonCore = Color3.fromRGB(252, 250, 244)
	local UPRIGHT_CYL = CFrame.Angles(0, 0, math.pi * 0.5)

	-- 1. CENTER TALLEST: Cassian's Moonlit Gothic Saw-Cleaver Greatsword planted slightly tilted in the dark water!
	local swCF = CFrame.new(0.05, 0.0, 0.0) * CFrame.Angles(0.04, 0.22, -0.09)
	makeVpPart(wm, Vector3.new(0.26, 4.4, 0.72), swCF * CFrame.new(0, 1.9, 0), Enum.Material.Metal, silverBright)
	makeVpPart(wm, Vector3.new(0.14, 3.8, 0.16), swCF * CFrame.new(0, 2.0, 0.38), Enum.Material.Neon, moonCore, nil, 0.25)
	makeVpWedge(wm, Vector3.new(0.24, 1.2, 0.44), swCF * CFrame.new(0, 3.6, -0.50), Enum.Material.Metal, silverMid)
	-- Ornate crossguard, leather grip & pommel rising high into moonlight
	makeVpPart(wm, Vector3.new(0.42, 0.34, 1.48), swCF * CFrame.new(0, 4.22, 0), Enum.Material.Metal, silverMid)
	makeVpPart(wm, Vector3.new(1.55, 0.24, 0.24), swCF * CFrame.new(0, 5.05, 0) * UPRIGHT_CYL, Enum.Material.Metal, silverDark, Enum.PartType.Cylinder)
	makeVpPart(wm, Vector3.new(0.44, 0.44, 0.44), swCF * CFrame.new(0, 5.92, 0), Enum.Material.Metal, silverBright, Enum.PartType.Ball)

	-- 2. LEFT: Celeste's Ornate Cathedral Astrolabe Staff
	local stCF = CFrame.new(-1.55, 0.0, 0.42) * CFrame.Angles(0.02, -0.18, 0.06)
	makeVpPart(wm, Vector3.new(4.2, 0.14, 0.14), stCF * CFrame.new(0, 1.85, 0) * UPRIGHT_CYL, Enum.Material.Metal, silverMid, Enum.PartType.Cylinder)
	local headCF = stCF * CFrame.new(0, 4.15, 0)
	makeVpPart(wm, Vector3.new(0.28, 0.42, 0.42), headCF * CFrame.new(0, -0.52, 0) * UPRIGHT_CYL, Enum.Material.Metal, silverBright, Enum.PartType.Cylinder)
	makeVpWedge(wm, Vector3.new(0.12, 0.96, 0.34), headCF * CFrame.new(-0.34, 0.08, 0) * CFrame.Angles(0, math.pi * 0.5, -0.22), Enum.Material.Metal, silverBright)
	makeVpWedge(wm, Vector3.new(0.12, 0.96, 0.34), headCF * CFrame.new(0.34, 0.08, 0) * CFrame.Angles(0, -math.pi * 0.5, 0.22), Enum.Material.Metal, silverBright)
	makeVpWedge(wm, Vector3.new(0.12, 0.85, 0.26), headCF * CFrame.new(0, 0.62, 0), Enum.Material.Metal, silverBright)
	makeVpPart(wm, Vector3.new(0.42, 0.42, 0.42), headCF, Enum.Material.Neon, moonCore, Enum.PartType.Ball, 0.15)

	-- 3. RIGHT: Corvin's Twin Crossed Moonlit Dusk Stilettos
	local d1CF = CFrame.new(1.22, 0.0, 0.28) * CFrame.Angles(0.04, 0.12, -0.34)
	makeVpPart(wm, Vector3.new(0.14, 2.35, 0.30), d1CF * CFrame.new(0, 1.1, 0), Enum.Material.Metal, silverBright)
	makeVpPart(wm, Vector3.new(0.08, 2.15, 0.10), d1CF * CFrame.new(0, 1.15, 0.16), Enum.Material.Neon, moonCore, nil, 0.22)
	makeVpPart(wm, Vector3.new(0.22, 0.16, 0.86), d1CF * CFrame.new(0, 2.35, 0), Enum.Material.Metal, silverMid)
	makeVpPart(wm, Vector3.new(0.82, 0.15, 0.15), d1CF * CFrame.new(0, 2.82, 0) * UPRIGHT_CYL, Enum.Material.Metal, silverDark, Enum.PartType.Cylinder)
	makeVpPart(wm, Vector3.new(0.26, 0.26, 0.26), d1CF * CFrame.new(0, 3.26, 0), Enum.Material.Metal, silverBright, Enum.PartType.Ball)

	local d2CF = CFrame.new(1.48, 0.0, -0.15) * CFrame.Angles(-0.05, -0.18, 0.36)
	makeVpPart(wm, Vector3.new(0.14, 2.05, 0.28), d2CF * CFrame.new(0, 0.95, 0), Enum.Material.Metal, silverMid)
	makeVpPart(wm, Vector3.new(0.08, 1.85, 0.10), d2CF * CFrame.new(0, 1.0, 0.15), Enum.Material.Neon, moonCore, nil, 0.28)
	makeVpPart(wm, Vector3.new(0.20, 0.15, 0.78), d2CF * CFrame.new(0, 2.04, 0), Enum.Material.Metal, silverBright)
	makeVpPart(wm, Vector3.new(0.76, 0.14, 0.14), d2CF * CFrame.new(0, 2.48, 0) * UPRIGHT_CYL, Enum.Material.Metal, silverDark, Enum.PartType.Cylinder)
	makeVpPart(wm, Vector3.new(0.24, 0.24, 0.24), d2CF * CFrame.new(0, 2.90, 0), Enum.Material.Metal, silverBright, Enum.PartType.Ball)

	local cam = Instance.new("Camera")
	cam.FieldOfView = 34
	cam.CFrame = CFrame.lookAt(Vector3.new(0.15, 3.6, 11.2), Vector3.new(0.12, 2.25, 0))
	cam.Parent = vp
	vp.CurrentCamera = cam
end

function TitleScreenUI.show(playerGui: PlayerGui, audioMgr: any?, lang: string?, onComplete: (() -> ())?)
	if activeGui then
		activeGui:Destroy()
		activeGui = nil
	end
	active = true
	local isRU = (lang ~= "EN")

	local gui = Instance.new("ScreenGui")
	gui.Name = "CinderVigilTitleScreen"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 60
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	activeGui = gui

	local root = Instance.new("Frame")
	root.Name = "TitleRoot"
	root.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	root.BackgroundTransparency = 0
	root.BorderSizePixel = 0
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = gui

	-- Full-screen click catcher (Mouse + Touch support alongside ANY Keyboard/Gamepad key!)
	local clickCatcher = Instance.new("TextButton")
	clickCatcher.Name = "AnyButtonCatcher"
	clickCatcher.BackgroundTransparency = 1
	clickCatcher.Size = UDim2.fromScale(1, 1)
	clickCatcher.Text = ""
	clickCatcher.AutoButtonColor = false
	clickCatcher.ZIndex = 30
	clickCatcher.Parent = root

	-- ========================================================================
	-- LAYER 0: DRIFTING PALE ASH PETALS & FLOATING LUNAR SPECKS (60 FPS!)
	-- ========================================================================
	local particleLayer = Instance.new("Frame")
	particleLayer.BackgroundTransparency = 1
	particleLayer.Size = UDim2.fromScale(1, 1)
	particleLayer.ZIndex = 4
	particleLayer.Parent = root

	type AshMote = {
		frame: Frame,
		x: number,
		y: number,
		vx: number,
		vy: number,
		phase: number,
		spin: number,
		baseAlpha: number,
	}
	local motes: { AshMote } = {}
	for i = 1, 34 do
		local isPetal = (i % 4 == 0)
		local szW = if isPetal then math.random(5, 9) else math.random(2, 4)
		local szH = if isPetal then math.random(2, 4) else szW
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Size = UDim2.fromOffset(szW, szH)
		f.BackgroundColor3 = if isPetal then Color3.fromRGB(246, 242, 232) else Color3.fromRGB(218, 224, 232)
		f.BackgroundTransparency = 0.35 + math.random() * 0.45
		f.BorderSizePixel = 0
		f.ZIndex = 4
		f.Parent = particleLayer
		local cr = Instance.new("UICorner")
		cr.CornerRadius = UDim.new(1, 0)
		cr.Parent = f
		table.insert(motes, {
			frame = f,
			x = math.random(),
			y = math.random(),
			vx = (math.random() - 0.35) * 0.016,
			vy = 0.008 + math.random() * 0.018,
			phase = math.random() * math.pi * 2,
			spin = (math.random() - 0.5) * 55,
			baseAlpha = 0.25 + math.random() * 0.55,
		})
	end

	-- ========================================================================
	-- PHASE 1: HANAMI INTERACTIVE STUDIO INTRO SPLASH
	-- ========================================================================
	local studioGroup = Instance.new("CanvasGroup")
	studioGroup.Name = "HanamiStudioSplash"
	studioGroup.BackgroundTransparency = 1
	studioGroup.Size = UDim2.fromScale(1, 1)
	studioGroup.GroupTransparency = 1
	studioGroup.ZIndex = 12
	studioGroup.Parent = root

	local emblem = Instance.new("ImageLabel")
	emblem.Name = "HanamiEmblem"
	emblem.AnchorPoint = Vector2.new(0.5, 0.5)
	emblem.Position = UDim2.fromScale(0.5, 0.42)
	emblem.Size = UDim2.fromOffset(124, 124)
	emblem.BackgroundTransparency = 1
	emblem.Image = ASSET_HANAMI_EMBLEM
	emblem.ScaleType = Enum.ScaleType.Fit
	emblem.Parent = studioGroup

	local studioName = Instance.new("TextLabel")
	studioName.AnchorPoint = Vector2.new(0.5, 0.5)
	studioName.Position = UDim2.fromScale(0.5, 0.555)
	studioName.Size = UDim2.fromOffset(620, 40)
	studioName.BackgroundTransparency = 1
	studioName.Font = Enum.Font.Bodoni
	studioName.Text = "HanamiInteractive"
	studioName.TextColor3 = Color3.fromRGB(240, 236, 224)
	studioName.TextSize = 30
	studioName.Parent = studioGroup

	local studioRule = Instance.new("Frame")
	studioRule.AnchorPoint = Vector2.new(0.5, 0.5)
	studioRule.Position = UDim2.fromScale(0.5, 0.60)
	studioRule.Size = UDim2.fromOffset(156, 1)
	studioRule.BackgroundColor3 = Color3.fromRGB(196, 188, 170)
	studioRule.BackgroundTransparency = 0.48
	studioRule.BorderSizePixel = 0
	studioRule.Parent = studioGroup

	local presentsLbl = Instance.new("TextLabel")
	presentsLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	presentsLbl.Position = UDim2.fromScale(0.5, 0.635)
	presentsLbl.Size = UDim2.fromOffset(300, 20)
	presentsLbl.BackgroundTransparency = 1
	presentsLbl.Font = Enum.Font.Bodoni
	presentsLbl.Text = if isRU then "П Р Е Д С Т А В Л Я Е Т" else "P R E S E N T S"
	presentsLbl.TextColor3 = Color3.fromRGB(154, 148, 138)
	presentsLbl.TextSize = 12
	presentsLbl.Parent = studioGroup

	-- ========================================================================
	-- PHASE 2: MAIN "CINDER VIGIL" DARK-GOTHIC TITLE SCREEN
	-- ========================================================================
	local mainGroup = Instance.new("CanvasGroup")
	mainGroup.Name = "MainTitleContent"
	mainGroup.BackgroundTransparency = 1
	mainGroup.Size = UDim2.fromScale(1, 1)
	mainGroup.GroupTransparency = 1
	mainGroup.Visible = false
	mainGroup.ZIndex = 10
	mainGroup.Parent = root

	-- Bottom-Right Moonlit Water Ripples + Shimmering Reflections + Live 3D Weapons!
	local vignetteWrap = Instance.new("Frame")
	vignetteWrap.Name = "WeaponsWaterVignette"
	vignetteWrap.AnchorPoint = Vector2.new(0.5, 0.5)
	vignetteWrap.Position = UDim2.fromScale(0.77, 0.72)
	vignetteWrap.Size = UDim2.fromScale(0.46, 0.54)
	vignetteWrap.BackgroundTransparency = 1
	vignetteWrap.ZIndex = 5
	vignetteWrap.Parent = mainGroup
	local vigAR = Instance.new("UIAspectRatioConstraint")
	vigAR.AspectRatio = 1.45
	vigAR.Parent = vignetteWrap

	local rippleImg = Instance.new("ImageLabel")
	rippleImg.Name = "WaterRipplesOverlay"
	rippleImg.AnchorPoint = Vector2.new(0.5, 0.5)
	rippleImg.Position = UDim2.fromScale(0.5, 0.67)
	rippleImg.Size = UDim2.fromScale(1.10, 0.78)
	rippleImg.BackgroundTransparency = 1
	rippleImg.Image = ASSET_WATER_RIPPLES
	rippleImg.ScaleType = Enum.ScaleType.Fit
	rippleImg.ZIndex = 5
	rippleImg.Parent = vignetteWrap

	-- Subtle concentric lunar water shimmer pulse (pure smooth elliptical asset breathing, zero box strokes!)
	local ripplePulse = Instance.new("ImageLabel")
	ripplePulse.Name = "WaterRipplesPulse"
	ripplePulse.AnchorPoint = Vector2.new(0.5, 0.5)
	ripplePulse.Position = UDim2.fromScale(0.5, 0.67)
	ripplePulse.Size = UDim2.fromScale(1.10, 0.78)
	ripplePulse.BackgroundTransparency = 1
	ripplePulse.Image = ASSET_WATER_RIPPLES
	ripplePulse.ImageTransparency = 0.55
	ripplePulse.ScaleType = Enum.ScaleType.Fit
	ripplePulse.ZIndex = 6
	ripplePulse.Parent = vignetteWrap

	-- Live 3D ViewportFrame holding our pale-silver Saw-Cleaver, Astrolabe Staff & Crossed Stilettos plunging into the water glow!
	local weaponVp = Instance.new("ViewportFrame")
	weaponVp.Name = "MoonlitWeapons3D"
	weaponVp.AnchorPoint = Vector2.new(0.5, 1)
	weaponVp.Position = UDim2.fromScale(0.5, 0.655)
	weaponVp.Size = UDim2.fromScale(0.76, 0.68)
	weaponVp.BackgroundTransparency = 1
	weaponVp.Ambient = Color3.fromRGB(168, 174, 186)
	weaponVp.LightColor = Color3.fromRGB(255, 252, 244)
	weaponVp.LightDirection = Vector3.new(-0.55, -0.45, -0.70)
	weaponVp.ZIndex = 7
	weaponVp.Parent = vignetteWrap
	buildMoonlitWeaponsScene(weaponVp)

	-- Center-Upper Distressed Antique-Ivory "Cinder Vigil" Filigree & Smoke Logo!
	local logoImg = Instance.new("ImageLabel")
	logoImg.Name = "CinderVigilLogo"
	logoImg.AnchorPoint = Vector2.new(0.5, 0.5)
	logoImg.Position = UDim2.fromScale(0.52, 0.34)
	logoImg.Size = UDim2.fromScale(0.78, 0.34)
	logoImg.BackgroundTransparency = 1
	logoImg.Image = ASSET_TITLE_LOGO
	logoImg.ScaleType = Enum.ScaleType.Fit
	logoImg.ZIndex = 10
	logoImg.Parent = mainGroup

	-- Subtle "ver. 1.0" underneath the title
	local verLbl = Instance.new("TextLabel")
	verLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	verLbl.Position = UDim2.fromScale(0.5, 0.458)
	verLbl.Size = UDim2.fromOffset(220, 26)
	verLbl.BackgroundTransparency = 1
	verLbl.Font = Enum.Font.Bodoni
	verLbl.Text = "ver. 1.0"
	verLbl.TextColor3 = Color3.fromRGB(184, 180, 170)
	verLbl.TextSize = 18
	verLbl.ZIndex = 10
	verLbl.Parent = mainGroup

	-- Breathing "Press Any Button / Нажмите любую клавишу" prompt
	local promptLbl = Instance.new("TextLabel")
	promptLbl.Name = "PressAnyPrompt"
	promptLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	promptLbl.Position = UDim2.fromScale(0.5, 0.665)
	promptLbl.Size = UDim2.fromOffset(520, 40)
	promptLbl.BackgroundTransparency = 1
	promptLbl.Font = Enum.Font.Bodoni
	promptLbl.Text = if isRU then "Нажмите любую клавишу" else "Press Any Button"
	promptLbl.TextColor3 = Color3.fromRGB(218, 212, 200)
	promptLbl.TextSize = 26
	promptLbl.TextTransparency = 0.22
	promptLbl.ZIndex = 10
	promptLbl.Parent = mainGroup

	-- Bottom-Center Studio Copyright Notice
	local copyLbl = Instance.new("TextLabel")
	copyLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	copyLbl.Position = UDim2.fromScale(0.5, 0.935)
	copyLbl.Size = UDim2.fromOffset(680, 26)
	copyLbl.BackgroundTransparency = 1
	copyLbl.Font = Enum.Font.Bodoni
	copyLbl.Text = "© 2026 HanamiInteractive. All Rights Reserved."
	copyLbl.TextColor3 = Color3.fromRGB(182, 176, 162)
	copyLbl.TextSize = 17
	copyLbl.ZIndex = 10
	copyLbl.Parent = mainGroup

	-- Delicate Silver Flash Flare for Dismiss Transition
	local flashBar = Instance.new("Frame")
	flashBar.AnchorPoint = Vector2.new(0.5, 0.5)
	flashBar.Position = UDim2.fromScale(0.5, 0.665)
	flashBar.Size = UDim2.fromOffset(40, 2)
	flashBar.BackgroundColor3 = Color3.fromRGB(252, 248, 236)
	flashBar.BackgroundTransparency = 1
	flashBar.BorderSizePixel = 0
	flashBar.ZIndex = 20
	flashBar.Parent = mainGroup

	-- ========================================================================
	-- STATE MACHINE & 60 FPS ATMOSPHERE LOOP
	-- ========================================================================
	local phase = "studio" -- "studio" | "main" | "closing"
	local clock = 0
	local studioElapsed = 0
	local phaseEnteredAt = 0
	local renderConn: RBXScriptConnection? = nil
	local inputConn: RBXScriptConnection? = nil

	local function enterMainPhase()
		if phase ~= "studio" then return end
		phase = "main"
		phaseEnteredAt = clock
		TweenService:Create(studioGroup, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { GroupTransparency = 1 }):Play()
		mainGroup.Visible = true
		mainGroup.GroupTransparency = 1
		TweenService:Create(mainGroup, TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { GroupTransparency = 0 }):Play()
	end

	local function dismissTitle()
		-- 0.45s input grace guard prevents accidental stray keypresses on join from double-skipping!
		if (clock - phaseEnteredAt) < 0.45 then return end
		if phase == "studio" then
			enterMainPhase()
			return
		end
		if phase ~= "main" then return end
		phase = "closing"
		if audioMgr and audioMgr.playSFX then
			audioMgr.playSFX("bellToll", 0.90)
		end
		flashBar.BackgroundTransparency = 0.15
		TweenService:Create(flashBar, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(520, 2),
			BackgroundTransparency = 1,
		}):Play()
		TweenService:Create(promptLbl, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			TextColor3 = Color3.fromRGB(255, 250, 236),
			TextTransparency = 0,
		}):Play()
		task.delay(0.18, function()
			TweenService:Create(mainGroup, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { GroupTransparency = 1 }):Play()
			local fadeOut = TweenService:Create(root, TweenInfo.new(0.58, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 })
			fadeOut:Play()
			fadeOut.Completed:Connect(function()
				if renderConn then renderConn:Disconnect(); renderConn = nil end
				if inputConn then inputConn:Disconnect(); inputConn = nil end
				active = false
				if activeGui == gui then activeGui = nil end
				gui:Destroy()
				if onComplete then onComplete() end
			end)
		end)
	end

	clickCatcher.MouseButton1Click:Connect(dismissTitle)
	inputConn = UserInputService.InputBegan:Connect(function(inp, _gp)
		if phase == "closing" then return end
		local ut = inp.UserInputType
		if ut == Enum.UserInputType.Keyboard or ut == Enum.UserInputType.Gamepad1 or ut == Enum.UserInputType.Touch then
			dismissTitle()
		end
	end)

	-- Animate Phase 1 Studio Splash smoothly in
	emblem.Size = UDim2.fromOffset(112, 112)
	TweenService:Create(studioGroup, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { GroupTransparency = 0 }):Play()
	TweenService:Create(emblem, TweenInfo.new(1.8, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(128, 128) }):Play()

	renderConn = RunService.RenderStepped:Connect(function(dt: number)
		local safeDt = math.min(dt, 0.05)
		clock += safeDt

		-- Auto-advance from HanamiInteractive studio splash -> Main Title after 2.1s
		if phase == "studio" then
			studioElapsed += safeDt
			if studioElapsed >= 2.1 then
				enterMainPhase()
			end
		end

		-- Drift pale silver ash petals & lunar specks smoothly across screen
		for i = 1, #motes do
			local m = motes[i]
			m.x = (m.x + (m.vx + math.sin(clock * 0.8 + m.phase) * 0.008) * safeDt) % 1.0
			m.y = (m.y + m.vy * safeDt) % 1.0
			m.frame.Position = UDim2.fromScale(m.x, m.y)
			m.frame.Rotation = (m.frame.Rotation + m.spin * safeDt) % 360
			local twinkle = 0.5 + 0.5 * math.sin(clock * 1.9 + m.phase)
			m.frame.BackgroundTransparency = math.clamp(m.baseAlpha + (1 - twinkle) * 0.25, 0.12, 0.92)
		end

		if phase == "main" then
			-- Gentle lunar breathing on Title Logo, Prompt & Moonlit Water Ripple shimmer!
			logoImg.Position = UDim2.fromScale(0.52, 0.34 + math.sin(clock * 1.1) * 0.004)
			promptLbl.TextTransparency = 0.14 + (0.5 + 0.5 * math.sin(clock * 2.4)) * 0.44
			local rCycle = (clock * 0.32) % 1.0
			local rScale = 1.0 + rCycle * 0.10
			ripplePulse.Size = UDim2.fromScale(1.10 * rScale, 0.78 * rScale)
			ripplePulse.ImageTransparency = 0.48 + rCycle * 0.52
		end
	end)
end

return TitleScreenUI
