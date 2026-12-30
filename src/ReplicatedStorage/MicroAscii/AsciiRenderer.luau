--!strict
--!native
--!optimize 2
-- AsciiRenderer: рендерит SceneBuffer строго через EditableImage + единый buffer + buffer.writeu32

local AssetService = game:GetService("AssetService")

local AsciiConfig = require(script.Parent:WaitForChild("AsciiConfig"))
local BitmapFont = require(script.Parent:WaitForChild("BitmapFont"))
local SceneBuffer = require(script.Parent:WaitForChild("SceneBuffer"))

type ConfigType = AsciiConfig.ConfigType
type SceneBufferType = SceneBuffer.SceneBuffer

export type AsciiRenderer = {
	config: ConfigType,
	cols: number,
	rows: number,
	pixelWidth: number,
	pixelHeight: number,
	resolution: Vector2,
	stepX: number,
	stepY: number,
	ready: boolean,
	enabled: boolean,
	screenGui: ScreenGui,
	viewportFrame: Frame,
	imageLabel: ImageLabel,
	editableImage: EditableImage,
	frameBuffer: buffer,
	bgTemplate: buffer,
	litR: { number },
	litG: { number },
	litB: { number },
	litLum: { number },
	glowMap: { number },
	ramps: { [number]: { number } },
	targetZoom: number,
	currentZoom: number,
	zoomPresetIndex: number,
	focusU: number,
	focusV: number,
	isReady: (self: AsciiRenderer) -> boolean,
	isActive: (self: AsciiRenderer) -> boolean,
	setEnabled: (self: AsciiRenderer, enabled: boolean) -> (),
	setZoom: (self: AsciiRenderer, zoom: number) -> (),
	adjustZoom: (self: AsciiRenderer, delta: number) -> (),
	cycleZoomPreset: (self: AsciiRenderer) -> (),
	setFocusNormalized: (self: AsciiRenderer, u: number, v: number) -> (),
	updateCameraZoom: (self: AsciiRenderer, dt: number) -> (),
	render: (self: AsciiRenderer, scene: SceneBufferType) -> (),
	destroy: (self: AsciiRenderer) -> (),
}

local AsciiRenderer = {}
AsciiRenderer.__index = AsciiRenderer

local function packRGBA(r: number, g: number, b: number, a: number): number
	return bit32.bor(r, bit32.lshift(g, 8), bit32.lshift(b, 16), bit32.lshift(a, 24))
end

function AsciiRenderer.new(playerGui: PlayerGui, customConfig: ConfigType?): AsciiRenderer
	local cfg = customConfig or AsciiConfig
	local stepX = cfg.GlyphWidth + cfg.SpacingX
	local stepY = cfg.GlyphHeight + cfg.SpacingY
	local cols = math.min(cfg.GridCols, math.floor(1024 / stepX))
	local rows = math.min(cfg.GridRows, math.floor(1024 / stepY))
	local pixelW = cols * stepX
	local pixelH = rows * stepY
	local resolution = Vector2.new(pixelW, pixelH)
	local totalBytes = pixelW * pixelH * 4

	local okCreate, editableOrErr = pcall(function()
		return AssetService:CreateEditableImage({ Size = resolution })
	end)
	if not okCreate or not editableOrErr then
		error("[MicroAscii] Не удалось создать EditableImage: " .. tostring(editableOrErr))
	end
	local editableImage = editableOrErr :: EditableImage

	local frameBuffer = buffer.create(totalBytes)
	local bgTemplate = buffer.create(totalBytes)
	local bgR = math.clamp(math.floor(cfg.BackgroundColor.R * 255 + 0.5), 0, 255)
	local bgG = math.clamp(math.floor(cfg.BackgroundColor.G * 255 + 0.5), 0, 255)
	local bgB = math.clamp(math.floor(cfg.BackgroundColor.B * 255 + 0.5), 0, 255)
	local bgU32 = packRGBA(bgR, bgG, bgB, 255)
	for offset = 0, totalBytes - 4, 4 do
		buffer.writeu32(bgTemplate, offset, bgU32)
	end
	buffer.copy(frameBuffer, 0, bgTemplate, 0, totalBytes)

	local okWrite, writeErr = pcall(function()
		editableImage:WritePixelsBuffer(Vector2.zero, resolution, frameBuffer)
	end)
	if not okWrite then
		warn("[MicroAscii] Включите Game Settings -> Security -> Allow Mesh / Image APIs, чтобы активировать EditableImage микро-ASCII рендерер! (" .. tostring(writeErr) .. ")")
	end

	local old = playerGui:FindFirstChild("MicroAsciiScreenGui")
	if old then old:Destroy() end

	local gui = Instance.new("ScreenGui")
	gui.Name = "MicroAsciiScreenGui"
	gui.DisplayOrder = 1
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = okWrite

	local container = Instance.new("Frame")
	container.Name = "ViewportContainer"
	container.Size = UDim2.fromScale(1, 1)
	container.BackgroundColor3 = cfg.BackgroundColor
	container.BorderSizePixel = 0
	container.ClipsDescendants = true
	container.Parent = gui

	local img = Instance.new("ImageLabel")
	img.Name = "AsciiCanvas"
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundColor3 = cfg.BackgroundColor
	img.BackgroundTransparency = 0
	img.BorderSizePixel = 0
	img.ScaleType = Enum.ScaleType.Stretch
	img.ResampleMode = Enum.ResamplerMode.Pixelated
	if okWrite then
		local okContent = pcall(function()
			(img :: any).ImageContent = Content.fromObject(editableImage)
		end)
		if not okContent then
			okWrite = false
			gui.Enabled = false
		end
	end
	img.Parent = container
	gui.Parent = playerGui

	local ramps: { [number]: { number } } = {}
	ramps[1] = BitmapFont.compileRamp(cfg.BaseRamp)
	for matId, profile in pairs(cfg.Materials) do
		ramps[matId] = BitmapFont.compileRamp(profile.Ramp)
	end

	local cellCount = cols * rows
	local self = setmetatable({
		config = cfg, cols = cols, rows = rows,
		pixelWidth = pixelW, pixelHeight = pixelH,
		resolution = resolution, stepX = stepX, stepY = stepY,
		ready = okWrite, enabled = okWrite,
		screenGui = gui, viewportFrame = container, imageLabel = img,
		editableImage = editableImage, frameBuffer = frameBuffer, bgTemplate = bgTemplate,
		litR = table.create(cellCount, 0), litG = table.create(cellCount, 0),
		litB = table.create(cellCount, 0), litLum = table.create(cellCount, 0),
		glowMap = table.create(cellCount, 0), ramps = ramps,
		targetZoom = cfg.ZoomMin, currentZoom = cfg.ZoomMin, zoomPresetIndex = 1,
		focusU = 0.5, focusV = 0.5,
	}, AsciiRenderer)
	return (self :: any) :: AsciiRenderer
end

function AsciiRenderer.isReady(self: AsciiRenderer): boolean return self.ready end
function AsciiRenderer.isActive(self: AsciiRenderer): boolean return self.ready and self.enabled end

function AsciiRenderer.setEnabled(self: AsciiRenderer, enabled: boolean)
	self.enabled = enabled
	self.screenGui.Enabled = self.ready and self.enabled
end

function AsciiRenderer.setZoom(self: AsciiRenderer, zoom: number)
	self.targetZoom = math.clamp(zoom, self.config.ZoomMin, self.config.ZoomMax)
end

function AsciiRenderer.adjustZoom(self: AsciiRenderer, delta: number)
	self.targetZoom = math.clamp(self.targetZoom + delta * self.config.ZoomStep, self.config.ZoomMin, self.config.ZoomMax)
end

function AsciiRenderer.cycleZoomPreset(self: AsciiRenderer)
	local presets = self.config.ZoomPresets
	if #presets == 0 then return end
	self.zoomPresetIndex = (self.zoomPresetIndex % #presets) + 1
	self.targetZoom = math.clamp(presets[self.zoomPresetIndex], self.config.ZoomMin, self.config.ZoomMax)
end

function AsciiRenderer.setFocusNormalized(self: AsciiRenderer, u: number, v: number)
	self.focusU = math.clamp(u, 0, 1)
	self.focusV = math.clamp(v, 0, 1)
end

function AsciiRenderer.updateCameraZoom(self: AsciiRenderer, dt: number)
	local alpha = 1 - math.exp(-self.config.ZoomSmoothness * math.min(dt, 0.1))
	self.currentZoom = self.currentZoom + (self.targetZoom - self.currentZoom) * alpha
	local z = self.currentZoom
	self.imageLabel.Size = UDim2.fromScale(z, z)
	if z > 1.001 then
		local maxShift = (z - 1) * 0.5
		local posX = 0.5 + math.clamp((0.5 - self.focusU) * z, -maxShift, maxShift)
		local posY = 0.5 + math.clamp((0.5 - self.focusV) * z, -maxShift, maxShift)
		self.imageLabel.Position = UDim2.fromScale(posX, posY)
	else
		self.imageLabel.Position = UDim2.fromScale(0.5, 0.5)
	end
end

function AsciiRenderer.render(self: AsciiRenderer, scene: SceneBufferType)
	if not self.ready or not self.enabled then return end
	local cfg = self.config
	local cols, rows = self.cols, self.rows
	local pixelW, stepX, stepY = self.pixelWidth, self.stepX, self.stepY
	local frameBuf = self.frameBuffer
	buffer.copy(frameBuf, 0, self.bgTemplate, 0, pixelW * self.pixelHeight * 4)

	local arrR, arrG, arrB = scene.r, scene.g, scene.b
	local arrL, arrM, arrE, arrRole = scene.lum, scene.mat, scene.emissive, scene.role
	local litR, litG, litB, litLum, glowMap = self.litR, self.litG, self.litB, self.litLum, self.glowMap
	local lightCount = scene.lightCount
	local lx, ly, lr, lg, lb, lrad, lint = scene.lightX, scene.lightY, scene.lightR, scene.lightG, scene.lightB, scene.lightRadius, scene.lightIntensity
	local ambR = cfg.AmbientColor.R * cfg.AmbientIntensity
	local ambG = cfg.AmbientColor.G * cfg.AmbientIntensity
	local ambB = cfg.AmbientColor.B * cfg.AmbientIntensity
	local contrast, gamma = cfg.Contrast, cfg.Gamma
	local glowThresh, glowStrength, edgeStrength = cfg.GlowThreshold, cfg.GlowStrength, cfg.EdgeHighlightStrength
	local entityHalo = cfg.EntityHalo

	for cy = 0, rows - 1 do
		local rowOff = cy * cols
		for cx = 0, cols - 1 do
			local idx = rowOff + cx + 1
			local baseL, em, rl = arrL[idx], arrE[idx], arrRole[idx]
			local accR, accG, accB = ambR, ambG, ambB
			for i = 1, lightCount do
				local dx, dy = cx - lx[i], cy - ly[i]
				local rad = lrad[i]
				local d2 = dx * dx + dy * dy
				if d2 < rad * rad then
					local att = 1 - math.sqrt(d2) / rad
					local power = att * att * lint[i]
					accR += lr[i] * power; accG += lg[i] * power; accB += lb[i] * power
				end
			end
			local cr = arrR[idx] * accR + arrR[idx] * em
			local cg = arrG[idx] * accG + arrG[idx] * em
			local cb = arrB[idx] * accB + arrB[idx] * em
			local l = (0.2126 * cr + 0.7152 * cg + 0.0722 * cb) * (0.35 + baseL * 0.85) + em * 0.45
			l = math.clamp(((l - 0.35) * contrast) + 0.35, 0, 1)
			if rl == 2 then
				l = math.max(l, 0.72)
				cr = math.max(cr, arrR[idx] * 0.92); cg = math.max(cg, arrG[idx] * 0.86); cb = math.max(cb, arrB[idx] * 0.86)
			elseif rl == 1 then
				l = math.max(l, 0.76)
				cr = math.max(cr, arrR[idx] * 0.95); cg = math.max(cg, arrG[idx] * 0.95); cb = math.max(cb, arrB[idx] * 0.95)
			end
			if l > 0 then l = l ^ gamma end
			litR[idx] = cr; litG[idx] = cg; litB[idx] = cb; litLum[idx] = l
			glowMap[idx] = if l > glowThresh then (l - glowThresh) / (1 - glowThresh + 0.001) else 0
		end
	end

	local ramps = self.ramps
	local defaultRamp = ramps[1]
	for cy = 0, rows - 1 do
		local rowOff = cy * cols
		local basePy = cy * stepY
		for cx = 0, cols - 1 do
			local idx = rowOff + cx + 1
			local rl = arrRole[idx]
			if entityHalo and rl == 0 then
				local adj = false
				if cx > 0 and (arrRole[idx - 1] == 2 or arrRole[idx - 1] == 1) then adj = true
				elseif cx < cols - 1 and (arrRole[idx + 1] == 2 or arrRole[idx + 1] == 1) then adj = true
				elseif cy > 0 and (arrRole[idx - cols] == 2 or arrRole[idx - cols] == 1) then adj = true
				elseif cy < rows - 1 and (arrRole[idx + cols] == 2 or arrRole[idx + cols] == 1) then adj = true end
				if adj then continue end
			end
			local l = litLum[idx]
			local nGlow, edgeDiff = 0, 0
			if cx > 0 then nGlow += glowMap[idx - 1]; edgeDiff += math.abs(l - litLum[idx - 1]) end
			if cx < cols - 1 then nGlow += glowMap[idx + 1]; edgeDiff += math.abs(l - litLum[idx + 1]) end
			if cy > 0 then nGlow += glowMap[idx - cols]; edgeDiff += math.abs(l - litLum[idx - cols]) end
			if cy < rows - 1 then nGlow += glowMap[idx + cols]; edgeDiff += math.abs(l - litLum[idx + cols]) end
			local boost = nGlow * 0.25 * glowStrength + math.min(0.45, edgeDiff * 0.25) * edgeStrength
			local finalLum = math.clamp(l + boost, 0, 1)
			if finalLum > 0.03 then
				local ramp = ramps[arrM[idx]] or defaultRamp
				local rampLen = #ramp
				local rIdx = math.clamp(math.floor(finalLum * (rampLen - 1) + 0.5) + 1, 1, rampLen)
				local glyphByte = ramp[rIdx]
				if glyphByte ~= 32 then
					local glyph = BitmapFont.getByByte(glyphByte)
					local gCount = glyph.count
					if gCount > 0 then
						local colScale = 0.72 + finalLum * 0.55 + boost * 0.65
						local r255 = math.clamp(math.floor(litR[idx] * colScale * 255), 0, 255)
						local g255 = math.clamp(math.floor(litG[idx] * colScale * 255), 0, 255)
						local b255 = math.clamp(math.floor(litB[idx] * colScale * 255), 0, 255)
						local colorU32 = packRGBA(r255, g255, b255, 255)
						local basePx = cx * stepX
						local xs, ys = glyph.xs, glyph.ys
						for k = 1, gCount do
							buffer.writeu32(frameBuf, ((basePy + ys[k]) * pixelW + (basePx + xs[k])) * 4, colorU32)
						end
					end
				end
			end
		end
	end

	local okWrite = pcall(function()
		self.editableImage:WritePixelsBuffer(Vector2.zero, self.resolution, frameBuf)
	end)
	if not okWrite then
		self.ready = false; self.enabled = false; self.screenGui.Enabled = false
	end
end

function AsciiRenderer.destroy(self: AsciiRenderer)
	self.screenGui:Destroy()
	self.editableImage:Destroy()
end

return AsciiRenderer
