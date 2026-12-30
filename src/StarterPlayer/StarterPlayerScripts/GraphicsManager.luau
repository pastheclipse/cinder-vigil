--!strict
-- GraphicsManager.luau
-- Manages graphics quality presets, CRT terminal overlay, color palette remapping,
-- screen shake, glitch flashes, Lighting post-FX, and Cinder Vigil 3/4 isometric camera with smooth zoom.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")

local GraphicsManager = {}

export type GraphicsSettings = {
	quality: string,
	palette: string,
	scanlines: boolean,
	bloom: boolean,
	damageNumbers: string,
	particleScale: number,
	screenShake: boolean,
	zoom: number,
	orthographic: boolean,
}

local settingsState: GraphicsSettings = {
	quality = "High",
	palette = "cinder",
	scanlines = false,
	bloom = true,
	damageNumbers = "all",
	particleScale = 1.0,
	screenShake = true,
	zoom = 58,
	orthographic = false,
}
local targetZoom = 58

local crtGui: ScreenGui? = nil
local scanlineContainer: Frame? = nil
local glitchFrame: Frame? = nil
local glitchBarA: Frame? = nil
local glitchBarB: Frame? = nil

local shakeIntensity = 0
local shakeClock = 0
local dirShakeX = 0
local dirShakeZ = 0

local glitchRemaining = 0
local glitchDuration = 0.16

local currentFocus: Vector3? = nil
local lobbyOrbitTime = 0
local lastAppliedOrtho: boolean? = nil
local lastAppliedOrthoZoom: number? = nil
local lastAppliedCam: Camera? = nil

local paletteCache: { [string]: { [string]: string } } = {
	matrix = {},
	amber = {},
	crimson = {},
}

local changeListeners: { (GraphicsSettings) -> () } = {}
local atmosphereOwnerRegistered = false

local function parseHexRGB(hex: string): (number, number, number)
	local clean = if string.sub(hex, 1, 1) == "#" then string.sub(hex, 2) else hex
	if #clean ~= 6 then
		return 1, 1, 1
	end
	local r = tonumber(string.sub(clean, 1, 2), 16)
	local g = tonumber(string.sub(clean, 3, 4), 16)
	local b = tonumber(string.sub(clean, 5, 6), 16)
	if not r or not g or not b then
		return 1, 1, 1
	end
	return r / 255, g / 255, b / 255
end

local function formatHexRGB(r: number, g: number, b: number): string
	local ri = math.clamp(math.floor(r * 255 + 0.5), 0, 255)
	local gi = math.clamp(math.floor(g * 255 + 0.5), 0, 255)
	local bi = math.clamp(math.floor(b * 255 + 0.5), 0, 255)
	return string.format("#%02X%02X%02X", ri, gi, bi)
end

local function lerpNum(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function lerpRGB(r1: number, g1: number, b1: number, r2: number, g2: number, b2: number, t: number): (number, number, number)
	local ct = math.clamp(t, 0, 1)
	return lerpNum(r1, r2, ct), lerpNum(g1, g2, ct), lerpNum(b1, b2, ct)
end

local function hexToColor3(hex: string): Color3
	local r, g, b = parseHexRGB(hex)
	return Color3.new(r, g, b)
end

local function syncPostProcessing()
	if not atmosphereOwnerRegistered then
		local asciiBloom = Lighting:FindFirstChild("AsciiBloom")
		if asciiBloom and asciiBloom:IsA("BloomEffect") then
			local enableBloom = settingsState.bloom and settingsState.quality ~= "Low"
			asciiBloom.Enabled = enableBloom
			asciiBloom.Threshold = 1.38
			if settingsState.quality == "Medium" then
				asciiBloom.Intensity = 0.26
				asciiBloom.Size = 14
			else
				asciiBloom.Intensity = 0.36
				asciiBloom.Size = 16
			end
		end

		local defaultBloom = Lighting:FindFirstChild("Bloom")
		if defaultBloom and defaultBloom:IsA("BloomEffect") then
			defaultBloom.Enabled = false
		end

		local asciiColor = Lighting:FindFirstChild("AsciiColor")
		if asciiColor and asciiColor:IsA("ColorCorrectionEffect") then
			asciiColor.Enabled = true
			asciiColor.Brightness = 0.08
			local pal = settingsState.palette
			if pal == "matrix" then
				asciiColor.TintColor = Color3.fromRGB(218, 255, 228)
				asciiColor.Contrast = 0.16
				asciiColor.Saturation = 0.12
			elseif pal == "amber" then
				asciiColor.TintColor = Color3.fromRGB(255, 236, 206)
				asciiColor.Contrast = 0.15
				asciiColor.Saturation = 0.10
			elseif pal == "crimson" then
				asciiColor.TintColor = Color3.fromRGB(255, 224, 230)
				asciiColor.Contrast = 0.17
				asciiColor.Saturation = 0.12
			else
				asciiColor.TintColor = Color3.fromRGB(238, 246, 255)
				asciiColor.Contrast = 0.14
				asciiColor.Saturation = 0.08
			end
		end
	end

	if scanlineContainer then
		scanlineContainer.Visible = settingsState.scanlines and settingsState.quality ~= "Low"
	end

	for i = 1, #changeListeners do
		changeListeners[i](settingsState)
	end
end

local function makeNonBlocking(guiObj: GuiObject)
	guiObj.Active = false
	guiObj.Selectable = false
	guiObj.Interactable = false
end

local function buildCrtOverlay(targetPlayerGui: PlayerGui)
	local existing = targetPlayerGui:FindFirstChild("AsciiCrtOverlay")
	if existing and existing:IsA("ScreenGui") then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "AsciiCrtOverlay"
	gui.DisplayOrder = 50
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local vigWrap = Instance.new("Frame")
	vigWrap.Name = "CinematicVignette"
	vigWrap.Size = UDim2.fromScale(1, 1)
	vigWrap.BackgroundTransparency = 1
	vigWrap.BorderSizePixel = 0
	makeNonBlocking(vigWrap)
	vigWrap.Parent = gui

	-- Subtle cinematic corner vignette strictly at the 4 screen corners (Transparency >= 0.65, zero darkening of gameplay center!)
	local function addCornerGrad(name: string, pos: UDim2, rot: number)
		local cf = Instance.new("Frame")
		cf.Name = name
		cf.Size = UDim2.fromScale(0.24, 0.24)
		cf.Position = pos
		cf.BackgroundColor3 = Color3.fromRGB(10, 16, 26)
		cf.BackgroundTransparency = 0.72
		cf.BorderSizePixel = 0
		makeNonBlocking(cf)
		cf.Parent = vigWrap
		local cg = Instance.new("UIGradient")
		cg.Rotation = rot
		cg.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0.0, 0.0),
			NumberSequenceKeypoint.new(0.32, 0.55),
			NumberSequenceKeypoint.new(0.58, 1.0),
			NumberSequenceKeypoint.new(1.0, 1.0),
		})
		cg.Parent = cf
	end
	addCornerGrad("VigCornerTL", UDim2.fromScale(0.0, 0.0), 45)
	addCornerGrad("VigCornerTR", UDim2.fromScale(0.76, 0.0), 135)
	addCornerGrad("VigCornerBL", UDim2.fromScale(0.0, 0.76), 315)
	addCornerGrad("VigCornerBR", UDim2.fromScale(0.76, 0.76), 225)

	local scanlines = Instance.new("Frame")
	scanlines.Name = "ScanlineContainer"
	scanlines.Size = UDim2.fromScale(1, 1)
	scanlines.BackgroundTransparency = 1
	scanlines.BorderSizePixel = 0
	makeNonBlocking(scanlines)
	scanlines.Parent = gui

	local barCount = 36
	for i = 1, barCount do
		local bar = Instance.new("Frame")
		bar.Name = "Scanline_" .. tostring(i)
		bar.Size = UDim2.new(1, 0, 0, 1)
		bar.Position = UDim2.fromScale(0, (i - 0.5) / barCount)
		bar.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		bar.BackgroundTransparency = 0.90
		bar.BorderSizePixel = 0
		makeNonBlocking(bar)
		bar.Parent = scanlines
	end

	local topVig = Instance.new("Frame")
	topVig.Name = "TopVignette"
	topVig.Size = UDim2.fromScale(1, 0.06)
	topVig.Position = UDim2.fromScale(0, 0)
	topVig.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	topVig.BackgroundTransparency = 0.85
	topVig.BorderSizePixel = 0
	makeNonBlocking(topVig)
	topVig.Parent = scanlines

	local topGrad = Instance.new("UIGradient")
	topGrad.Rotation = 90
	topGrad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	topGrad.Parent = topVig

	local botVig = Instance.new("Frame")
	botVig.Name = "BottomVignette"
	botVig.Size = UDim2.fromScale(1, 0.06)
	botVig.Position = UDim2.fromScale(0, 0.94)
	botVig.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	botVig.BackgroundTransparency = 0.85
	botVig.BorderSizePixel = 0
	makeNonBlocking(botVig)
	botVig.Parent = scanlines

	local botGrad = Instance.new("UIGradient")
	botGrad.Rotation = 270
	botGrad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	botGrad.Parent = botVig

	local flash = Instance.new("Frame")
	flash.Name = "GlitchFlash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.fromRGB(230, 166, 98)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Visible = false
	makeNonBlocking(flash)
	flash.Parent = gui

	local barA = Instance.new("Frame")
	barA.Name = "TearBarA"
	barA.Size = UDim2.fromScale(1, 0.025)
	barA.Position = UDim2.fromScale(0, 0.28)
	barA.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	barA.BackgroundTransparency = 0.72
	barA.BorderSizePixel = 0
	makeNonBlocking(barA)
	barA.Parent = flash

	local barB = Instance.new("Frame")
	barB.Name = "TearBarB"
	barB.Size = UDim2.fromScale(1, 0.015)
	barB.Position = UDim2.fromScale(0, 0.71)
	barB.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	barB.BackgroundTransparency = 0.76
	barB.BorderSizePixel = 0
	makeNonBlocking(barB)
	barB.Parent = flash

	gui.Parent = targetPlayerGui

	crtGui = gui
	scanlineContainer = scanlines
	glitchFrame = flash
	glitchBarA = barA
	glitchBarB = barB
end

function GraphicsManager.init(playerGui: PlayerGui?)
	local targetGui = playerGui
	if not targetGui then
		local localPlayer = Players.LocalPlayer
		if localPlayer then
			targetGui = localPlayer:FindFirstChildOfClass("PlayerGui")
		end
	end
	if targetGui then
		buildCrtOverlay(targetGui)
	end
	syncPostProcessing()
end

function GraphicsManager.onSettingsChanged(cb: (GraphicsSettings) -> (), isAtmosphereOwner: boolean?)
	table.insert(changeListeners, cb)
	if isAtmosphereOwner == true then
		atmosphereOwnerRegistered = true
	end
end

function GraphicsManager.getSettings(): GraphicsSettings
	return settingsState
end

function GraphicsManager.applySetting(key: string, value: any)
	if key == "quality" and type(value) == "string" then
		settingsState.quality = value
	elseif key == "palette" and type(value) == "string" then
		settingsState.palette = value
	elseif key == "scanlines" and type(value) == "boolean" then
		settingsState.scanlines = value
	elseif key == "bloom" and type(value) == "boolean" then
		settingsState.bloom = value
	elseif key == "damageNumbers" and type(value) == "string" then
		settingsState.damageNumbers = value
	elseif key == "particleScale" and type(value) == "number" then
		settingsState.particleScale = math.clamp(value, 0, 1)
	elseif key == "screenShake" and type(value) == "boolean" then
		settingsState.screenShake = value
	elseif key == "zoom" and type(value) == "number" then
		targetZoom = math.clamp(value, 24, 96)
	elseif key == "orthographic" and type(value) == "boolean" then
		settingsState.orthographic = value
		lastAppliedOrtho = nil
	end
	syncPostProcessing()
end

function GraphicsManager.cycleZoom()
	local z = targetZoom
	if z > 62 then
		targetZoom = 46
	elseif z > 36 then
		targetZoom = 28
	else
		targetZoom = 74
	end
end

function GraphicsManager.applyPreset(preset: string)
	local p = string.lower(preset)
	if p == "low" then
		settingsState.quality = "Low"
		settingsState.scanlines = false
		settingsState.bloom = false
		settingsState.particleScale = 0.15
		settingsState.damageNumbers = "crits"
	elseif p == "medium" or p == "med" then
		settingsState.quality = "Medium"
		settingsState.scanlines = false
		settingsState.bloom = true
		settingsState.particleScale = 0.5
		settingsState.damageNumbers = "all"
	else
		settingsState.quality = "High"
		settingsState.scanlines = false
		settingsState.bloom = true
		settingsState.particleScale = 1.0
		settingsState.damageNumbers = "all"
	end
	syncPostProcessing()
end

function GraphicsManager.remapColor(hex: string): string
	local pal = settingsState.palette
	if pal == "cinder" or pal == "default" or type(hex) ~= "string" or #hex < 4 then
		return hex
	end

	local subCache = paletteCache[pal]
	if subCache then
		local cached = subCache[hex]
		if cached then return cached end
	end

	local r, g, b = parseHexRGB(hex)
	local lum = math.clamp(0.2126 * r + 0.7152 * g + 0.0722 * b, 0, 1)
	local outR, outG, outB = r, g, b

	if pal == "matrix" then
		if lum < 0.28 then
			outR, outG, outB = lerpRGB(0.02, 0.06, 0.03, 0.12, 0.42, 0.20, lum / 0.28)
		else
			outR, outG, outB = lerpRGB(0.20, 1.00, 0.40, 0.67, 1.00, 0.80, (lum - 0.28) / 0.72)
		end
	elseif pal == "amber" then
		if lum < 0.28 then
			outR, outG, outB = lerpRGB(0.06, 0.035, 0.01, 0.44, 0.26, 0.05, lum / 0.28)
		else
			outR, outG, outB = lerpRGB(1.00, 0.67, 0.13, 1.00, 0.93, 0.53, (lum - 0.28) / 0.72)
		end
	elseif pal == "crimson" then
		if lum < 0.28 then
			outR, outG, outB = lerpRGB(0.07, 0.015, 0.03, 0.46, 0.07, 0.14, lum / 0.28)
		else
			outR, outG, outB = lerpRGB(1.00, 0.13, 0.27, 1.00, 0.73, 0.73, (lum - 0.28) / 0.72)
		end
	end

	local mapped = formatHexRGB(outR, outG, outB)
	if subCache then subCache[hex] = mapped end
	return mapped
end

function GraphicsManager.triggerShake(intensity: number?)
	if not settingsState.screenShake then return end
	local amt = math.clamp(intensity or 0.8, 0, 4.5)
	if amt > shakeIntensity then shakeIntensity = amt end
end

function GraphicsManager.triggerDirectionalShake(dirX: number, dirZ: number, power: number?)
	if not settingsState.screenShake then return end
	local len = math.sqrt(dirX * dirX + dirZ * dirZ)
	if len < 0.001 then return end
	local p = math.clamp(power or 0.35, 0, 2.2)
	dirShakeX = math.clamp(dirShakeX + (dirX / len) * p, -2.4, 2.4)
	dirShakeZ = math.clamp(dirShakeZ + (dirZ / len) * p, -2.4, 2.4)
end

function GraphicsManager.triggerGlitch(duration: number?, colorHex: string?)
	local dur = math.clamp(duration or 0.16, 0.04, 1.2)
	glitchDuration = dur
	glitchRemaining = dur

	local col = if colorHex and #colorHex >= 4 then hexToColor3(GraphicsManager.remapColor(colorHex)) else Color3.fromRGB(230, 166, 98)
	if glitchFrame then
		glitchFrame.BackgroundColor3 = col
		glitchFrame.BackgroundTransparency = 0.84
		glitchFrame.Visible = true
	end
	if glitchBarA then
		glitchBarA.BackgroundColor3 = col
		glitchBarA.Position = UDim2.fromScale(0, 0.15 + math.random() * 0.35)
	end
	if glitchBarB then
		glitchBarB.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		glitchBarB.Position = UDim2.fromScale(0, 0.55 + math.random() * 0.35)
	end
end

function GraphicsManager.updateCamera(dt: number, worldX: number?, worldZ: number?, inLobby: boolean?)
	local safeDt = math.clamp(dt or (1 / 60), 0.0005, 0.25)

	if glitchRemaining > 0 then
		glitchRemaining = math.max(0, glitchRemaining - safeDt)
		if glitchFrame then
			if glitchRemaining <= 0 then
				glitchFrame.Visible = false
				glitchFrame.BackgroundTransparency = 1
			else
				local ratio = glitchRemaining / math.max(0.01, glitchDuration)
				glitchFrame.BackgroundTransparency = 1 - (0.16 * ratio)
				if glitchBarA then glitchBarA.Position = UDim2.fromScale(0, (0.12 + (glitchRemaining * 13) % 0.75)) end
				if glitchBarB then glitchBarB.Position = UDim2.fromScale(0, (0.85 - (glitchRemaining * 17) % 0.72)) end
			end
		end
	end

	local cam = workspace.CurrentCamera
	if not cam then return end
	if cam.CameraType ~= Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Scriptable
	end

	local baseX = worldX or 0
	local baseZ = worldZ or 0
	local targetFocus: Vector3

	if inLobby then
		lobbyOrbitTime += safeDt * 0.20
		local ox = math.cos(lobbyOrbitTime) * 10
		local oz = math.sin(lobbyOrbitTime * 0.7) * 6
		targetFocus = Vector3.new(baseX + ox, 2.5, baseZ + oz)
	else
		targetFocus = Vector3.new(baseX, 2.0, baseZ - 3.5)
	end

	if not currentFocus or (targetFocus - currentFocus).Magnitude > 180 then
		currentFocus = targetFocus
	else
		local alpha = 1 - math.exp(-9.5 * safeDt)
		currentFocus = currentFocus:Lerp(targetFocus, alpha)
	end

	targetZoom = math.clamp(targetZoom, 24, 96)
	settingsState.zoom = settingsState.zoom + (targetZoom - settingsState.zoom) * (1 - math.exp(-10 * safeDt))

	local focus = currentFocus :: Vector3

	if shakeIntensity > 0.005 then
		shakeClock += safeDt * 58
		if settingsState.screenShake then
			local sx = math.sin(shakeClock * 1.7) * math.cos(shakeClock * 0.9) * shakeIntensity
			local sz = math.cos(shakeClock * 2.1) * shakeIntensity
			focus = focus + Vector3.new(sx, 0, sz)
		end
		shakeIntensity = math.max(0, shakeIntensity - safeDt * 5.2)
	else
		shakeIntensity = 0
	end

	if math.abs(dirShakeX) > 0.004 or math.abs(dirShakeZ) > 0.004 then
		if settingsState.screenShake then
			focus = focus + Vector3.new(dirShakeX, 0, dirShakeZ)
		end
		local decay = math.exp(-22 * safeDt)
		dirShakeX *= decay
		dirShakeZ *= decay
	else
		dirShakeX, dirShakeZ = 0, 0
	end

	local zoom = math.clamp(settingsState.zoom, 24, 96)
	local camPos = focus + Vector3.new(-zoom * 0.14, zoom * 0.88, zoom * 0.86)
	cam.FieldOfView = 30
	cam.CFrame = CFrame.lookAt(camPos, focus)

	if lastAppliedCam ~= cam or lastAppliedOrtho ~= settingsState.orthographic or lastAppliedOrthoZoom ~= zoom then
		lastAppliedCam = cam
		lastAppliedOrtho = settingsState.orthographic
		lastAppliedOrthoZoom = zoom
		if settingsState.orthographic then
			pcall(function()
				(cam :: any).ProjectionType = (Enum :: any).ProjectionType.Orthographic;
				(cam :: any).OrthographicSize = zoom * 0.55
			end)
		else
			pcall(function()
				(cam :: any).ProjectionType = (Enum :: any).ProjectionType.Perspective
			end)
		end
	end
end

return GraphicsManager
