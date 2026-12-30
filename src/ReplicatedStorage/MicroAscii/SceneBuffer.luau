--!strict
--!native
--!optimize 2
-- SceneBuffer: универсальный буфер сцены (цвет, яркость, материал, свечение, роль и динамический свет)

local MAX_LIGHTS = 32

export type SceneBuffer = {
	cols: number,
	rows: number,
	size: number,
	r: { number },
	g: { number },
	b: { number },
	lum: { number },
	mat: { number },
	emissive: { number },
	role: { number },
	lightCount: number,
	lightX: { number },
	lightY: { number },
	lightR: { number },
	lightG: { number },
	lightB: { number },
	lightRadius: { number },
	lightIntensity: { number },
	clear: (self: SceneBuffer, r: number, g: number, b: number, baseLum: number, matId: number) -> (),
	setCell: (self: SceneBuffer, x: number, y: number, r: number, g: number, b: number, lum: number, matId: number, emissive: number?, role: number?) -> (),
	drawRect: (self: SceneBuffer, x: number, y: number, w: number, h: number, r: number, g: number, b: number, lum: number, matId: number, emissive: number?, role: number?) -> (),
	drawRectOutline: (self: SceneBuffer, x: number, y: number, w: number, h: number, r: number, g: number, b: number, lum: number, matId: number, emissive: number?, role: number?) -> (),
	drawCircle: (self: SceneBuffer, cx: number, cy: number, radius: number, r: number, g: number, b: number, lum: number, matId: number, emissive: number?, role: number?) -> (),
	drawMask: (self: SceneBuffer, x: number, y: number, maskRows: { string }, r: number, g: number, b: number, lum: number, matId: number, emissive: number?, role: number?) -> (),
	addLight: (self: SceneBuffer, x: number, y: number, r: number, g: number, b: number, radius: number, intensity: number) -> (),
}

local SceneBuffer = {}
SceneBuffer.__index = SceneBuffer

function SceneBuffer.new(cols: number, rows: number): SceneBuffer
	local size = cols * rows
	local self = setmetatable({
		cols = cols,
		rows = rows,
		size = size,
		r = table.create(size, 0),
		g = table.create(size, 0),
		b = table.create(size, 0),
		lum = table.create(size, 0),
		mat = table.create(size, 1),
		emissive = table.create(size, 0),
		role = table.create(size, 0),
		lightCount = 0,
		lightX = table.create(MAX_LIGHTS, 0),
		lightY = table.create(MAX_LIGHTS, 0),
		lightR = table.create(MAX_LIGHTS, 1),
		lightG = table.create(MAX_LIGHTS, 1),
		lightB = table.create(MAX_LIGHTS, 1),
		lightRadius = table.create(MAX_LIGHTS, 10),
		lightIntensity = table.create(MAX_LIGHTS, 1),
	}, SceneBuffer)
	return (self :: any) :: SceneBuffer
end

function SceneBuffer.clear(self: SceneBuffer, r: number, g: number, b: number, baseLum: number, matId: number)
	self.lightCount = 0
	local arrR, arrG, arrB = self.r, self.g, self.b
	local arrL, arrM, arrE, arrRole = self.lum, self.mat, self.emissive, self.role
	for i = 1, self.size do
		arrR[i] = r; arrG[i] = g; arrB[i] = b
		arrL[i] = baseLum; arrM[i] = matId; arrE[i] = 0; arrRole[i] = 0
	end
end

function SceneBuffer.setCell(self: SceneBuffer, x: number, y: number, r: number, g: number, b: number, lum: number, matId: number, emissive: number?, role: number?)
	local ix = math.floor(x)
	local iy = math.floor(y)
	if ix < 0 or ix >= self.cols or iy < 0 or iy >= self.rows then return end
	local idx = iy * self.cols + ix + 1
	self.r[idx] = r; self.g[idx] = g; self.b[idx] = b
	self.lum[idx] = lum; self.mat[idx] = matId; self.emissive[idx] = emissive or 0; self.role[idx] = role or 0
end

function SceneBuffer.drawRect(self: SceneBuffer, x: number, y: number, w: number, h: number, r: number, g: number, b: number, lum: number, matId: number, emissive: number?, role: number?)
	local x0 = math.max(0, math.floor(x))
	local y0 = math.max(0, math.floor(y))
	local x1 = math.min(self.cols - 1, math.floor(x + w - 1))
	local y1 = math.min(self.rows - 1, math.floor(y + h - 1))
	if x0 > x1 or y0 > y1 then return end
	local em = emissive or 0
	local rl = role or 0
	local cols = self.cols
	local arrR, arrG, arrB = self.r, self.g, self.b
	local arrL, arrM, arrE, arrRole = self.lum, self.mat, self.emissive, self.role
	for cy = y0, y1 do
		local rowOff = cy * cols
		for cx = x0, x1 do
			local idx = rowOff + cx + 1
			arrR[idx] = r; arrG[idx] = g; arrB[idx] = b
			arrL[idx] = lum; arrM[idx] = matId; arrE[idx] = em; arrRole[idx] = rl
		end
	end
end

function SceneBuffer.drawRectOutline(self: SceneBuffer, x: number, y: number, w: number, h: number, r: number, g: number, b: number, lum: number, matId: number, emissive: number?, role: number?)
	local x0 = math.floor(x)
	local y0 = math.floor(y)
	local x1 = math.floor(x + w - 1)
	local y1 = math.floor(y + h - 1)
	for cx = x0, x1 do
		self:setCell(cx, y0, r, g, b, lum, matId, emissive, role)
		self:setCell(cx, y1, r, g, b, lum, matId, emissive, role)
	end
	for cy = y0 + 1, y1 - 1 do
		self:setCell(x0, cy, r, g, b, lum, matId, emissive, role)
		self:setCell(x1, cy, r, g, b, lum, matId, emissive, role)
	end
end

function SceneBuffer.drawCircle(self: SceneBuffer, cx: number, cy: number, radius: number, r: number, g: number, b: number, lum: number, matId: number, emissive: number?, role: number?)
	local r2 = radius * radius
	local x0 = math.max(0, math.floor(cx - radius))
	local y0 = math.max(0, math.floor(cy - radius))
	local x1 = math.min(self.cols - 1, math.ceil(cx + radius))
	local y1 = math.min(self.rows - 1, math.ceil(cy + radius))
	if x0 > x1 or y0 > y1 then return end
	local em = emissive or 0
	local rl = role or 0
	local cols = self.cols
	local arrR, arrG, arrB = self.r, self.g, self.b
	local arrL, arrM, arrE, arrRole = self.lum, self.mat, self.emissive, self.role
	for py = y0, y1 do
		local dy = py - cy
		local dy2 = dy * dy
		local rowOff = py * cols
		for px = x0, x1 do
			local dx = px - cx
			local d2 = dx * dx + dy2
			if d2 <= r2 then
				local shade = 0.65 + 0.35 * (1 - math.sqrt(d2) / math.max(0.001, radius))
				local idx = rowOff + px + 1
				arrR[idx] = r; arrG[idx] = g; arrB[idx] = b
				arrL[idx] = lum * shade; arrM[idx] = matId; arrE[idx] = em; arrRole[idx] = rl
			end
		end
	end
end

function SceneBuffer.drawMask(self: SceneBuffer, x: number, y: number, maskRows: { string }, r: number, g: number, b: number, lum: number, matId: number, emissive: number?, role: number?)
	local ox = math.floor(x)
	local oy = math.floor(y)
	local em = emissive or 0
	local rl = role or 0
	local cols, rows = self.cols, self.rows
	local arrR, arrG, arrB = self.r, self.g, self.b
	local arrL, arrM, arrE, arrRole = self.lum, self.mat, self.emissive, self.role
	for rowIdx = 1, #maskRows do
		local rowStr = maskRows[rowIdx]
		local py = oy + rowIdx - 1
		if py >= 0 and py < rows then
			local rowOff = py * cols
			for colIdx = 1, #rowStr do
				local byte = string.byte(rowStr, colIdx)
				if byte ~= 32 then
					local px = ox + colIdx - 1
					if px >= 0 and px < cols then
						local mult = if byte == 35 then 1.0 elseif byte == 43 then 0.78 else 0.55
						local idx = rowOff + px + 1
						arrR[idx] = r; arrG[idx] = g; arrB[idx] = b
						arrL[idx] = lum * mult; arrM[idx] = matId; arrE[idx] = em * mult; arrRole[idx] = rl
					end
				end
			end
		end
	end
end

function SceneBuffer.addLight(self: SceneBuffer, x: number, y: number, r: number, g: number, b: number, radius: number, intensity: number)
	local idx = self.lightCount + 1
	if idx > MAX_LIGHTS then return end
	self.lightCount = idx
	self.lightX[idx] = x; self.lightY[idx] = y
	self.lightR[idx] = r; self.lightG[idx] = g; self.lightB[idx] = b
	self.lightRadius[idx] = math.max(1, radius); self.lightIntensity[idx] = intensity
end

return SceneBuffer
