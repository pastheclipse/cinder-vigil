--!strict
--!optimize 2
-- MicroSpriteShader.luau
-- Port of Cinder Vigil's 3D-Isometric-to-ASCII Typesetting Engine (Art.js) into Luau!

local MicroSpriteShader = {}

local SCENERY_RAMP = { ".", ",", ":", ";", "!", "i", "|", "/", "t", "x", "z", "j", "f", "o", "a", "h", "H", "N", "M", "@" }
local SCENERY_LEN = #SCENERY_RAMP

local WARM_RAMP = { ".", ":", "i", "t", "f", "E", "J", "H", "#", "@" }
local WARM_LEN = #WARM_RAMP

local CHAR_RAMP = { ".", "'", ":", "t", "j", "f", "z", "x", "a", "o", "n", "N", "H", "E", "H", "M", "#", "@" }
local CHAR_LEN = #CHAR_RAMP

local CACHE: { [string]: string } = {}
local HEX_OPEN: { [number]: string } = {}

local function escapeRich(s: string): string
	if not string.find(s, "[&<>]") then
		return s
	end
	s = string.gsub(s, "&", "&amp;")
	s = string.gsub(s, "<", "&lt;")
	s = string.gsub(s, ">", "&gt;")
	return s
end

local function makeRng(seed: number): () -> number
	local s = math.floor(math.abs(seed) + 1) % 2147483647
	return function(): number
		s = (s * 16807) % 2147483647
		return (s - 1) / 2147483646
	end
end

local function hash2(x: number, y: number, seed: number): number
	local n = math.sin(x * 127.1 + y * 311.7 + seed * 74.7) * 43758.5453
	return n - math.floor(n)
end

local function parseHex(hex: string): (number, number, number)
	local clean = if string.sub(hex, 1, 1) == "#" then string.sub(hex, 2) else hex
	if #clean ~= 6 then
		return 0.8, 0.8, 0.8
	end
	local r = (tonumber(string.sub(clean, 1, 2), 16) or 200) / 255
	local g = (tonumber(string.sub(clean, 3, 4), 16) or 200) / 255
	local b = (tonumber(string.sub(clean, 5, 6), 16) or 200) / 255
	return r, g, b
end

local function quantizeHex(r255: number, g255: number, b255: number, step: number): number
	local qr = math.clamp(math.floor(r255 / step + 0.5) * step, 0, 255)
	local qg = math.clamp(math.floor(g255 / step + 0.5) * step, 0, 255)
	local qb = math.clamp(math.floor(b255 / step + 0.5) * step, 0, 255)
	return qr * 65536 + qg * 256 + qb
end

local function getOpenTag(hex: number): string
	local t = HEX_OPEN[hex]
	if t then
		return t
	end
	t = string.format('<font color="#%06X">', hex)
	HEX_OPEN[hex] = t
	return t
end

local STAGE_MOD: { [string]: { r: number, g: number, b: number, glowR: number, glowG: number, glowB: number, folR: number, folG: number, folB: number } } = {
	forest = { r = 1.00, g = 1.00, b = 1.00, glowR = 1.00, glowG = 0.70, glowB = 0.42, folR = 0.78, folG = 1.24, folB = 1.16 },
	library = { r = 1.08, g = 0.98, b = 0.88, glowR = 1.00, glowG = 0.80, glowB = 0.46, folR = 0.98, folG = 1.05, folB = 0.78 },
	mainframe = { r = 0.84, g = 0.98, b = 1.14, glowR = 0.44, glowG = 0.92, glowB = 1.00, folR = 0.56, folG = 1.16, folB = 1.28 },
	chapel = { r = 1.08, g = 0.88, b = 0.96, glowR = 1.00, glowG = 0.46, glowB = 0.56, folR = 1.06, folG = 0.76, folB = 0.92 },
}

local function isoProject(x: number, y: number, z: number?): (number, number)
	local zz = z or 0
	return x - 0.77 * y, 0.275 * x + 0.58 * y - zz
end

type IsoCanvas = {
	cols: number,
	rows: number,
	sw: number,
	sh: number,
	left: number,
	top: number,
	scaleX: number,
	scaleY: number,
	bufR: { number },
	bufG: { number },
	bufB: { number },
	bufA: { number },
	toSX: (px: number) -> number,
	toSY: (py: number) -> number,
	blendPixel: (ix: number, iy: number, r: number, g: number, b: number, a: number) -> (),
	poly2D: (pts: { { number } }, r: number, g: number, b: number, a: number?) -> (),
	line2D: (x1: number, y1: number, x2: number, y2: number, r: number, g: number, b: number, width: number?, a: number?) -> (),
	oval2D: (cx: number, cy: number, rx: number, ry: number, r: number, g: number, b: number, angle: number?, a: number?) -> (),
	face: (pts3D: { { number } }, r: number, g: number, b: number, a: number?) -> (),
	edge: (a3D: { number }, b3D: { number }, r: number, g: number, b: number, width: number?, a: number?) -> (),
	box: (x: number, y: number, z: number, w: number, d: number, h: number, fHex: string, sHex: string, tHex: string) -> (),
	arch: (x: number, width: number, height: number, base: number, y: number, hex: string) -> (),
}

local function createIsoCanvas(cols: number, rows: number, left: number, top: number, worldW: number, worldH: number): IsoCanvas
	local sw = cols * 2
	local sh = rows * 2
	local n = sw * sh
	local bufR = table.create(n, 0)
	local bufG = table.create(n, 0)
	local bufB = table.create(n, 0)
	local bufA = table.create(n, 0)
	local scaleX = sw / worldW
	local scaleY = sh / worldH

	local function toSX(px: number): number
		return (px - left) * scaleX
	end
	local function toSY(py: number): number
		return (py - top) * scaleY
	end

	local function blendPixel(ix: number, iy: number, r: number, g: number, b: number, a: number)
		if ix < 0 or ix >= sw or iy < 0 or iy >= sh or a <= 0 then
			return
		end
		local idx = iy * sw + ix + 1
		if a >= 0.99 then
			bufR[idx] = r
			bufG[idx] = g
			bufB[idx] = b
			bufA[idx] = 1
		else
			local inv = 1 - a
			bufR[idx] = bufR[idx] * inv + r * a
			bufG[idx] = bufG[idx] * inv + g * a
			bufB[idx] = bufB[idx] * inv + b * a
			bufA[idx] = math.min(1, bufA[idx] + a * (1 - bufA[idx]))
		end
	end

	local xsBuf = table.create(16, 0)

	local function poly2D(pts: { { number } }, r: number, g: number, b: number, a: number?)
		local alpha = a or 1
		local count = #pts
		if count < 3 then
			return
		end
		local minY = math.huge
		local maxY = -math.huge
		for i = 1, count do
			local sy = toSY(pts[i][2])
			if sy < minY then minY = sy end
			if sy > maxY then maxY = sy end
		end
		local iy0 = math.max(0, math.floor(minY))
		local iy1 = math.min(sh - 1, math.ceil(maxY))
		for iy = iy0, iy1 do
			local py = iy + 0.5
			local nx = 0
			local prev = pts[count]
			local x1, y1 = toSX(prev[1]), toSY(prev[2])
			for i = 1, count do
				local cur = pts[i]
				local x2, y2 = toSX(cur[1]), toSY(cur[2])
				if (y1 <= py and y2 > py) or (y2 <= py and y1 > py) then
					local ix = x1 + (py - y1) / (y2 - y1) * (x2 - x1)
					nx += 1
					xsBuf[nx] = ix
				end
				x1, y1 = x2, y2
			end
			for i = 2, nx do
				local v = xsBuf[i]
				local j = i - 1
				while j >= 1 and xsBuf[j] > v do
					xsBuf[j + 1] = xsBuf[j]
					j -= 1
				end
				xsBuf[j + 1] = v
			end
			local k = 1
			while k + 1 <= nx do
				local sx0 = math.max(0, math.floor(xsBuf[k]))
				local sx1 = math.min(sw - 1, math.floor(xsBuf[k + 1] + 0.5))
				for ix = sx0, sx1 do
					blendPixel(ix, iy, r, g, b, alpha)
				end
				k += 2
			end
		end
	end

	local function line2D(x1: number, y1: number, x2: number, y2: number, r: number, g: number, b: number, width: number?, a: number?)
		local alpha = a or 1
		local sx1, sy1 = toSX(x1), toSY(y1)
		local sx2, sy2 = toSX(x2), toSY(y2)
		local hw = math.max(0.55, (width or 1.2) * (scaleX + scaleY) * 0.26)
		local minX = math.max(0, math.floor(math.min(sx1, sx2) - hw - 1))
		local maxX = math.min(sw - 1, math.ceil(math.max(sx1, sx2) + hw + 1))
		local minY = math.max(0, math.floor(math.min(sy1, sy2) - hw - 1))
		local maxY = math.min(sh - 1, math.ceil(math.max(sy1, sy2) + hw + 1))
		local vx, vy = sx2 - sx1, sy2 - sy1
		local l2 = vx * vx + vy * vy
		local hw2 = hw * hw
		for iy = minY, maxY do
			local py = iy + 0.5
			for ix = minX, maxX do
				local px = ix + 0.5
				local wx, wy = px - sx1, py - sy1
				local t = if l2 > 0.0001 then math.clamp((wx * vx + wy * vy) / l2, 0, 1) else 0
				local dx = px - (sx1 + vx * t)
				local dy = py - (sy1 + vy * t)
				if dx * dx + dy * dy <= hw2 then
					blendPixel(ix, iy, r, g, b, alpha)
				end
			end
		end
	end

	local function oval2D(cx: number, cy: number, rx: number, ry: number, r: number, g: number, b: number, angle: number?, a: number?)
		local alpha = a or 1
		local scx, scy = toSX(cx), toSY(cy)
		local srx = math.max(0.7, rx * scaleX)
		local sry = math.max(0.7, ry * scaleY)
		local maxR = math.max(srx, sry)
		local minX = math.max(0, math.floor(scx - maxR - 1))
		local maxX = math.min(sw - 1, math.ceil(scx + maxR + 1))
		local minY = math.max(0, math.floor(scy - maxR - 1))
		local maxY = math.min(sh - 1, math.ceil(scy + maxR + 1))
		local ang = angle or 0
		local ca, sa = math.cos(ang), math.sin(ang)
		for iy = minY, maxY do
			local dy = (iy + 0.5) - scy
			for ix = minX, maxX do
				local dx = (ix + 0.5) - scx
				local rxp = (dx * ca + dy * sa) / srx
				local ryp = (-dx * sa + dy * ca) / sry
				if rxp * rxp + ryp * ryp <= 1.0 then
					blendPixel(ix, iy, r, g, b, alpha)
				end
			end
		end
	end

	local function face(pts3D: { { number } }, r: number, g: number, b: number, a: number?)
		local p2 = table.create(#pts3D)
		for i = 1, #pts3D do
			local pt = pts3D[i]
			local px, py = isoProject(pt[1], pt[2], pt[3] or 0)
			p2[i] = { px, py }
		end
		poly2D(p2, r, g, b, a)
	end

	local function edge(a3D: { number }, b3D: { number }, r: number, g: number, b: number, width: number?, a: number?)
		local x1, y1 = isoProject(a3D[1], a3D[2], a3D[3] or 0)
		local x2, y2 = isoProject(b3D[1], b3D[2], b3D[3] or 0)
		line2D(x1, y1, x2, y2, r, g, b, width, a)
	end

	local function box(x: number, y: number, z: number, w: number, d: number, h: number, fHex: string, sHex: string, tHex: string)
		local fr, fg, fb = parseHex(fHex)
		local sr, sg, sb = parseHex(sHex)
		local tr, tg, tb = parseHex(tHex)
		face({ { x, y + d, z }, { x + w, y + d, z }, { x + w, y + d, z + h }, { x, y + d, z + h } }, fr, fg, fb)
		face({ { x + w, y + d, z }, { x + w, y, z }, { x + w, y, z + h }, { x + w, y + d, z + h } }, sr, sg, sb)
		face({ { x, y, z + h }, { x + w, y, z + h }, { x + w, y + d, z + h }, { x, y + d, z + h } }, tr, tg, tb)
	end

	local function arch(x: number, width: number, height: number, base: number, y: number, hex: string)
		local r, g, b = parseHex(hex)
		local pts = {
			{ x - width * 0.5, y, base },
			{ x - width * 0.5, y, base + height - width * 0.72 },
		}
		for i = 0, 10 do
			local t = i / 10
			local peak = math.pow(math.sin(t * math.pi), 0.75)
			table.insert(pts, { x + (t - 0.5) * width, y, base + height - width * 0.72 * (1 - peak) })
		end
		table.insert(pts, { x + width * 0.5, y, base })
		face(pts, r, g, b)
	end

	return {
		cols = cols, rows = rows, sw = sw, sh = sh, left = left, top = top, scaleX = scaleX, scaleY = scaleY,
		bufR = bufR, bufG = bufG, bufB = bufB, bufA = bufA,
		toSX = toSX, toSY = toSY, blendPixel = blendPixel,
		poly2D = poly2D, line2D = line2D, oval2D = oval2D, face = face, edge = edge, box = box, arch = arch,
	}
end

-- Curated 18-color Ink & Ember palette for compact RLE RichText (< 7 KB even on Guildhall!)
local EMBER_PALETTE_HEX = {
	0x1E2228, 0x2F353E, 0x454B54, 0x5E666E, 0x7A848A, 0x9BA6A6,
	0x203531, 0x314E48, 0x4A6E64, 0x6F968A,
	0x47332D, 0x68483C, 0x8C604C, 0xB27E5A,
	0xC89660, 0xE6B472, 0xFFE29E, 0xE6E0D2,
}
local EMBER_PAL_R, EMBER_PAL_G, EMBER_PAL_B = table.create(#EMBER_PALETTE_HEX), table.create(#EMBER_PALETTE_HEX), table.create(#EMBER_PALETTE_HEX)
for i, hx in ipairs(EMBER_PALETTE_HEX) do
	EMBER_PAL_R[i] = math.floor(hx / 65536)
	EMBER_PAL_G[i] = math.floor(hx / 256) % 256
	EMBER_PAL_B[i] = hx % 256
end

local function nearestPaletteHex(r255: number, g255: number, b255: number, prevIdx: number): (number, number)
	local bestIdx, bestD2 = 1, 1e9
	for i = 1, #EMBER_PALETTE_HEX do
		local dr = r255 - EMBER_PAL_R[i]
		local dg = g255 - EMBER_PAL_G[i]
		local db = b255 - EMBER_PAL_B[i]
		local d2 = dr * dr + dg * dg + db * db
		if d2 < bestD2 then bestD2 = d2; bestIdx = i end
	end
	if prevIdx > 0 then
		local dr = r255 - EMBER_PAL_R[prevIdx]
		local dg = g255 - EMBER_PAL_G[prevIdx]
		local db = b255 - EMBER_PAL_B[prevIdx]
		if dr * dr + dg * dg + db * db <= bestD2 + 3800 then
			return EMBER_PALETTE_HEX[prevIdx], prevIdx
		end
	end
	return EMBER_PALETTE_HEX[bestIdx], bestIdx
end

local function typesetIsoCanvas(cv: IsoCanvas, seed: number, stageId: string, _quantStep: number?): string
	local mod = STAGE_MOD[stageId] or STAGE_MOD.forest
	local cols, rows, sw = cv.cols, cv.rows, cv.sw
	local bufR, bufG, bufB, bufA = cv.bufR, cv.bufG, cv.bufB, cv.bufA
	local lines = table.create(rows)
	local parts = table.create(cols * 2)
	local runChars = table.create(cols)
	local cellCh = table.create(cols)
	local cellHx = table.create(cols)

	for row = 0, rows - 1 do
		local sy = math.min(cv.sh - 1, row * 2 + 1)
		local syUp = math.max(0, sy - 2)
		local lastNonSpace = 0
		local prevPalIdx = 0
		for col = 0, cols - 1 do
			local sx = math.min(sw - 1, col * 2 + 1)
			local sxLeft = math.max(0, sx - 2)
			local idx = sy * sw + sx + 1
			local a = bufA[idx]
			local ch, hx = " ", -1
			if a >= 0.34 then
				lastNonSpace = col + 1
				local r = math.clamp(bufR[idx] * mod.r, 0, 1)
				local g = math.clamp(bufG[idx] * mod.g, 0, 1)
				local b = math.clamp(bufB[idx] * mod.b, 0, 1)
				local gLeft = bufG[sy * sw + sxLeft + 1] * mod.g
				local gUp = bufG[syUp * sw + sx + 1] * mod.g
				local bevel = math.clamp((g - (gLeft + gUp) * 0.5) * 2.8, -0.22, 0.32)
				local n = hash2(col, row, seed)
				local v = math.clamp(0.27 * r + 0.55 * g + 0.18 * b, 0.02, 1.0)
				local isWarm = (r > b * 1.38 and r > 0.38)
				local factor = 1.48 * (0.78 + n * 0.40 + bevel)
				local ramp = if isWarm then WARM_RAMP else SCENERY_RAMP
				local rLen = if isWarm then WARM_LEN else SCENERY_LEN
				local gi = math.clamp(math.floor((math.sqrt(v) * 0.84 + n * 0.34 - 0.08 + bevel * 0.35) * rLen) + 1, 1, rLen)
				ch = ramp[gi]
				hx, prevPalIdx = nearestPaletteHex(math.clamp(r * factor * 255, 0, 255), math.clamp(g * factor * 255, 0, 255), math.clamp(b * factor * 255, 0, 255), prevPalIdx)
			end
			cellCh[col + 1] = ch
			cellHx[col + 1] = hx
		end
		if lastNonSpace == 0 then
			lines[row + 1] = " "
		else
			table.clear(parts); table.clear(runChars)
			local curHex, runLen = -1, 0
			for i = 1, lastNonSpace do
				local ch, hx = cellCh[i], cellHx[i]
				if ch == " " and curHex ~= -1 then hx = curHex end
				if hx ~= curHex then
					if runLen > 0 then
						local chunk = escapeRich(table.concat(runChars, "", 1, runLen))
						if curHex == -1 then table.insert(parts, chunk)
						else table.insert(parts, getOpenTag(curHex)); table.insert(parts, chunk); table.insert(parts, "</font>") end
						runLen = 0
					end
					curHex = hx
				end
				runLen += 1; runChars[runLen] = ch
			end
			if runLen > 0 then
				local chunk = escapeRich(table.concat(runChars, "", 1, runLen))
				if curHex == -1 then table.insert(parts, chunk)
				else table.insert(parts, getOpenTag(curHex)); table.insert(parts, chunk); table.insert(parts, "</font>") end
			end
			lines[row + 1] = table.concat(parts)
		end
	end
	return table.concat(lines, "\n")
end

function MicroSpriteShader.getGuildhall(stageId: string): string
	local key = "guildhall:" .. stageId
	local cached = CACHE[key]
	if cached then return cached end

	local cv = createIsoCanvas(52, 24, -255, -345, 555, 425)

	local function straightSlateRoof(x: number, y: number, width: number, depth: number, z: number, rise: number)
		local ridgeY = y - depth * 0.52
		local function pos(u: number, v: number): { number }
			return { x + u * width, y + (ridgeY - y) * v, z + rise * v }
		end
		local strips = 18
		for i = 0, strips - 1 do
			for j = 0, 3 do
				local u0, u1 = i / strips, (i + 1) / strips
				local v0, v1 = j / 4, (j + 1) / 4
				local k = (0.17 + 0.06 * v0 + hash2(i, j, 19) * 0.08)
				cv.face({ pos(u0, v0), pos(u1, v0), pos(u1, v1), pos(u0, v1) }, k * 0.80, k * 1.04, k * 1.16)
				cv.edge(pos(u0, v0), pos(u0, v1), 0.45, 0.53, 0.56, 1.0)
			end
			cv.edge(pos(i / strips, 0), pos((i + 1) / strips, 0), 0.78, 0.64, 0.44, 2.2)
			cv.edge(pos(i / strips, 1), pos((i + 1) / strips, 1), 0.70, 0.70, 0.66, 2.0)
		end
		cv.face({ pos(1, 0), pos(1, 1), { x + width, y - depth, z } }, 0.34, 0.32, 0.35)
		cv.edge(pos(1, 1), { x + width, y - depth, z }, 0.58, 0.56, 0.53, 1.8)
	end

	cv.box(-185, -100, 0, 370, 114, 11, "#726868", "#4d474e", "#94867a")
	for j = 0, 2 do
		cv.box(-54, 12 + j * 7, 0, 108, 7, 10 - j * 3, "#766d65", "#4c4a4d", "#a69c88")
	end

	cv.box(-172, -62, 11, 344, 14, 92, "#5b5356", "#3d373b", "#7a706c")
	for _, wx in ipairs({ -138, 86 }) do
		cv.box(wx, -50, 22, 52, 6, 66, "#c29664", "#6e4e3e", "#aa764e")
		for i = 0, 4 do
			cv.edge({ wx + i * 12, -43, 23 }, { wx + i * 12, -43, 87 }, 0.24, 0.17, 0.17, 1.6)
		end
		for i = 0, 4 do
			cv.edge({ wx, -43, 26 + i * 14 }, { wx + 52, -43, 26 + i * 14 }, 0.24, 0.17, 0.17, 1.4)
		end
	end

	for _, px in ipairs({ -166, -78, 78, 166 }) do
		cv.box(px - 8, -84, 11, 16, 14, 94, "#4b3834", "#362829", "#c89e66")
		cv.box(px - 10, -2, 11, 20, 14, 8, "#8c8076", "#645a54", "#a89880")
		cv.box(px - 7, 0, 19, 14, 11, 86, "#885644", "#5c3b32", "#c89e66")
		cv.box(px - 12, -1, 96, 24, 15, 9, "#7d6e66", "#4b4240", "#d1a56c")
	end
	cv.box(-184, -6, 104, 368, 18, 13, "#6d5b54", "#473c3a", "#9c8574")

	cv.arch(0, 62, 74, 12, -42, "#2a2428")
	local bx, by = isoProject(0, -6, 62)
	cv.edge({ -16, -5, 102 }, { -8, -5, 84 }, 0.65, 0.56, 0.42, 1.6)
	cv.edge({ 16, -5, 102 }, { 8, -5, 84 }, 0.65, 0.56, 0.42, 1.6)
	cv.oval2D(bx, by, 19, 22, 0.54, 0.43, 0.31, 0.12)
	cv.oval2D(bx, by + 2, 16, 18, 0.84, 0.70, 0.46, 0.12)
	cv.oval2D(bx, by + 15, 21, 6, 0.92, 0.78, 0.52, 0.08)
	cv.oval2D(bx, by + 19, 5, 5, 1.00, 0.88, 0.62, 0)

	for _, lx3 in ipairs({ -154, -72, 72, 154 }) do
		local lx, ly = isoProject(lx3, 14, 78)
		cv.edge({ lx3, 14, 103 }, { lx3, 14, 86 }, 0.82, 0.65, 0.42, 1.1)
		cv.oval2D(lx, ly, 8, 11, 1.00, 0.72, 0.42, 0)
		cv.oval2D(lx, ly, 4.5, 6.5, 1.00, 0.92, 0.68, 0)
	end
	for _, fx in ipairs({ -54, 34 }) do
		cv.face({ { fx, 13, 103 }, { fx + 20, 13, 103 }, { fx + 20, 14, 78 }, { fx + 10, 14, 70 }, { fx, 13, 78 } }, 0.32, 0.43, 0.53)
		cv.edge({ fx + 4, 14, 96 }, { fx + 16, 14, 84 }, 0.86, 0.68, 0.44, 1.5)
	end

	straightSlateRoof(-212, 24, 424, 156, 117, 50)

	cv.box(-118, -98, 152, 236, 78, 48, "#a68462", "#785c46", "#967454")
	for x = -112, 112, 18 do
		cv.box(x, -23, 154, 5, 5, 45, "#5c4338", "#3b2c28", "#c89e66")
	end
	for _, zBar in ipairs({ 164, 182, 196 }) do
		cv.edge({ -118, -17, zBar }, { 118, -17, zBar }, 0.44, 0.32, 0.28, 2.2)
	end

	cv.box(-94, -76, 196, 18, 18, 62, "#6e5c58", "#483e40", "#96847c")
	cv.box(76, -76, 196, 18, 18, 62, "#6e5c58", "#483e40", "#96847c")
	straightSlateRoof(-148, -4, 296, 124, 200, 52)

	local out = typesetIsoCanvas(cv, 31, stageId, 68)
	CACHE[key] = out
	return out
end

function MicroSpriteShader.getClusterTree(variant: number, stageId: string): string
	local vIdx = ((variant - 1) % 3) + 1
	local key = "ctree:" .. tostring(vIdx) .. ":" .. stageId
	local cached = CACHE[key]
	if cached then return cached end

	local seeds = { 55, 22, 87 }
	local sizes = { 108, 92, 128 }
	local seed = seeds[vIdx]
	local s = sizes[vIdx]
	local rand = makeRng(seed)
	local mod = STAGE_MOD[stageId] or STAGE_MOD.forest

	local cols = if vIdx == 3 then 34 elseif vIdx == 1 then 30 else 26
	local rows = if vIdx == 3 then 30 elseif vIdx == 1 then 26 else 24
	local cv = createIsoCanvas(cols, rows, -s * 0.64, -s * 1.44, s * 1.28, s * 1.50)

	cv.poly2D({
		{ -0.09 * s, 0 }, { -0.045 * s, -s * 0.42 }, { -0.16 * s, -s * 0.77 },
		{ -0.035 * s, -s * 0.69 }, { 0, -s * 1.10 }, { 0.065 * s, -s * 0.66 },
		{ 0.105 * s, -s * 0.90 }, { 0.14 * s, -s * 0.83 }, { 0.06 * s, -s * 0.44 },
		{ 0.035 * s, -s * 0.08 }, { 0.13 * s, 0 },
	}, 0.34, 0.30, 0.28)
	cv.line2D(-s * 0.02, -s * 0.04, s * 0.015, -s * 0.75, 0.56, 0.47, 0.39, 2.4)

	local clusters = table.create(58)
	for i = 1, 58 do
		local a = rand() * math.pi * 2
		local r = math.sqrt(rand())
		clusters[i] = {
			math.cos(a) * r * s * 0.43,
			-s * 0.93 + math.sin(a) * r * s * 0.31,
			s * (0.085 + rand() * 0.115),
		}
	end
	table.sort(clusters, function(a, b) return a[2] < b[2] end)

	for _, cl in ipairs(clusters) do
		local cx, cy, cr = cl[1], cl[2], cl[3]
		cv.oval2D(cx, cy, cr, cr * 0.88, 0.15 * mod.folR, 0.24 * mod.folG * 0.85, 0.23 * mod.folB * 0.85)
		for _ = 1, 14 do
			local a = rand() * math.pi * 2
			local rr = math.sqrt(rand())
			local dx, dy = math.cos(a) * rr, math.sin(a) * rr
			local k = (26 + math.max(0, (-dx - dy) * 0.62) * 86 + rand() * 32) / 255
			cv.oval2D(
				cx + dx * cr,
				cy + dy * cr * 0.85,
				1.6 + rand() * 3.8,
				1.4 + rand() * 2.8,
				math.clamp(k * mod.folR, 0, 1),
				math.clamp(k * mod.folG, 0, 1),
				math.clamp(k * mod.folB, 0, 1)
			)
		end
	end

	local out = typesetIsoCanvas(cv, 100 + vIdx * 17, stageId, 38)
	CACHE[key] = out
	return out
end

function MicroSpriteShader.getMarketStall(colorName: string, stageId: string): string
	local key = "stall:" .. colorName .. ":" .. stageId
	local cached = CACHE[key]
	if cached then return cached end

	local mainHex = if colorName == "slate" then "#546c81" elseif colorName == "ochre" then "#b18a56" else "#9d655a"
	local mr, mg, mb = parseHex(mainHex)
	local pr, pg, pb = parseHex("#b4a07a")

	local cv = createIsoCanvas(26, 20, -44, -98, 118, 116)
	for _, px in ipairs({ -28, 28 }) do
		for _, py in ipairs({ -27, 2 }) do
			cv.box(px - 2, py - 2, 0, 4, 4, 54, "#896447", "#4b3940", "#aa8764")
		end
	end
	cv.box(-30, -24, 15, 60, 28, 5, "#896d52", "#5d4942", "#ba9b73")
	for i = 0, 8 do
		local x = -36 + i * 8
		local useMain = (i % 3 ~= 0)
		local r = if useMain then mr else pr
		local g = if useMain then mg else pg
		local b = if useMain then mb else pb
		cv.face({ { x, -32, 63 }, { x + 8, -32, 63 }, { x + 8, 10, 47 }, { x, 10, 47 } }, r, g, b)
		cv.face({ { x, 10, 47 }, { x + 8, 10, 47 }, { x + 8, 10, 40 }, { x + 2, 10, 38 } }, r * 0.9, g * 0.9, b * 0.9)
	end
	for i = 0, 5 do
		local cHex = if i % 2 == 1 then "#9490ac" else mainHex
		cv.box(-24 + i * 8, -13, 20, 6, 12, 5 + (i % 3) * 2, cHex, "#68534e", "#c4a484")
	end

	local out = typesetIsoCanvas(cv, 211 + #colorName, stageId, 38)
	CACHE[key] = out
	return out
end

function MicroSpriteShader.getBrickKiln(frame: number, stageId: string): string
	local f = ((frame - 1) % 2) + 1
	local key = "kiln:" .. tostring(f) .. ":" .. stageId
	local cached = CACHE[key]
	if cached then return cached end

	local cv = createIsoCanvas(22, 20, -44, -96, 92, 114)
	cv.oval2D(0, 0, 36, 11, 0.46, 0.38, 0.35)
	cv.oval2D(0, -14, 33, 25, 0.66, 0.43, 0.31)
	cv.box(6, -16, 22, 11, 12, 42, "#9c6848", "#674d43", "#aa8563")
	for j = 0, 3 do
		cv.line2D(-28 + j, -3 - j * 7, 24 - j, -3 - j * 7, 0.52, 0.36, 0.31, 1.5)
	end
	cv.oval2D(0, -6, 12, 12, 0.22, 0.17, 0.18)
	local glowBoost = if f == 1 then 1.0 else 0.86
	cv.oval2D(0, -5, 8.5, 7.5, 0.96 * glowBoost, 0.62 * glowBoost, 0.32 * glowBoost)
	cv.oval2D(0, -4, 4.5, 4.0, 1.0, 0.86 * glowBoost, 0.52)

	local out = typesetIsoCanvas(cv, 241 + f, stageId, 38)
	CACHE[key] = out
	return out
end

function MicroSpriteShader.getTimberBridge(stageId: string): string
	local key = "bridge:" .. stageId
	local cached = CACHE[key]
	if cached then return cached end

	local cv = createIsoCanvas(34, 18, -82, -48, 166, 108)
	for j = 0, 15 do
		local y = -48 + j * 6.4
		local k = 0.36 + hash2(j, 4, 17) * 0.14
		local topHex = string.format("#%02X%02X%02X", math.floor(k * 255), math.floor(k * 0.85 * 255), math.floor(k * 0.70 * 255))
		cv.box(-24, y, 0, 48, 5.6, 2.5, topHex, "#54483e", topHex)
	end
	for _, px in ipairs({ -25, 25 }) do
		for _, py in ipairs({ -48, 0, 48 }) do
			cv.box(px - 2, py, 0, 4, 3.5, 16, "#927c62", "#57483c", "#b8a080")
		end
		cv.edge({ px, -48, 14 }, { px, 50, 14 }, 0.74, 0.62, 0.47, 2.2)
	end

	local out = typesetIsoCanvas(cv, 277, stageId, 40)
	CACHE[key] = out
	return out
end

function MicroSpriteShader.getStoneFence(stageId: string): string
	local key = "fence:" .. stageId
	local cached = CACHE[key]
	if cached then return cached end

	local span = 62
	local cv = createIsoCanvas(28, 13, -6, -32, span + 14, span * 0.28 + 38)
	for _, z in ipairs({ 8, 17 }) do
		cv.edge({ 0, 0, z }, { span, 0, z }, 0.48, 0.46, 0.57, 2.6)
		cv.edge({ 0, 0, z + 1.5 }, { span, 0, z + 1.5 }, 0.70, 0.65, 0.72, 1.1)
	end
	for x = 4, span - 4, 8 do
		cv.edge({ x, 0, 3 }, { x, 0, 18 }, 0.41, 0.39, 0.49, 1.5)
	end
	for _, px in ipairs({ 0, span }) do
		cv.box(px - 2.5, -2.5, 0, 5, 5, 23, "#9c94a6", "#4f4e63", "#ccc0b4")
		local fx, fy = isoProject(px, 0, 27)
		cv.poly2D({ { fx, fy - 3.5 }, { fx + 3.5, fy }, { fx, fy + 3.5 }, { fx - 3.5, fy } }, 0.88, 0.71, 0.46)
	end

	local out = typesetIsoCanvas(cv, 293, stageId, 38)
	CACHE[key] = out
	return out
end

function MicroSpriteShader.getWatchfire(lit: boolean, frame: number, stageId: string): string
	local f = ((frame - 1) % 3) + 1
	local key = "wfire:" .. (if lit then "1:" .. tostring(f) else "0") .. ":" .. stageId
	local cached = CACHE[key]
	if cached then return cached end

	local cv = createIsoCanvas(20, 18, -19, -36, 38, 42)
	cv.oval2D(0, 1, 12, 4, 0.35, 0.33, 0.36)
	for _, lx in ipairs({ -7.5, 7.5 }) do
		cv.line2D(lx, 1, lx * 0.55, -13, 0.58, 0.51, 0.45, 2.5)
	end
	cv.poly2D({ { -13, -18 }, { 13, -18 }, { 9, -11 }, { 0, -8 }, { -9, -11 } }, 0.57, 0.48, 0.42)
	cv.oval2D(0, -18, 13, 4.2, 0.78, 0.63, 0.46)
	cv.oval2D(0, -18, 9.5, 2.6, if lit then 0.92 else 0.24, if lit then 0.46 else 0.19, 0.20)
	for x = -6, 6, 4 do
		cv.line2D(x, -18, x + 3, -22, 0.76, 0.54, 0.36, 2.0)
	end

	if lit then
		local sway = if f == 1 then -2.0 elseif f == 2 then 1.8 else 0.2
		cv.oval2D(sway * 0.4, -24, 9.5, 7.5, 0.95, 0.54, 0.24)
		cv.oval2D(sway * 0.7, -28, 6.2, 7.0, 1.00, 0.76, 0.38)
		cv.oval2D(sway, -31, 3.2, 4.5, 1.00, 0.93, 0.68)
		cv.oval2D(-5 + sway * 0.5, -32 - (f % 2) * 2, 1.8, 2.2, 1.00, 0.72, 0.36)
		cv.oval2D(5 - sway * 0.4, -30 - f, 1.6, 2.0, 1.00, 0.84, 0.48)
	end

	local out = typesetIsoCanvas(cv, 317 + f * 5, stageId, 36)
	CACHE[key] = out
	return out
end

function MicroSpriteShader.getSurveyDesk(stageId: string): string
	local key = "desk:" .. stageId
	local cached = CACHE[key]
	if cached then return cached end

	local cv = createIsoCanvas(22, 16, -40, -54, 84, 74)
	for _, px in ipairs({ -19, 15 }) do
		for _, py in ipairs({ -10, 9 }) do
			cv.box(px, py, 0, 3.5, 3.5, 18, "#82644a", "#534a40", "#b0a381")
		end
	end
	cv.box(-22, -13, 18, 44, 28, 3.5, "#94775b", "#5a534b", "#b6a07c")
	cv.face({ { -16, -10, 22 }, { 11, -10, 22 }, { 11, 10, 22 }, { -16, 10, 22 } }, 0.86, 0.82, 0.68)
	for i = 0, 6 do
		cv.edge({ -14 + i * 3.5, -5 + math.sin(i) * 4, 22.4 }, { -10.5 + i * 3.5, -5 + math.sin(i + 1) * 4, 22.4 }, 0.32, 0.45, 0.50, 1.4)
	end
	cv.box(12, 4, 22, 5.5, 5.5, 10, "#e6a85c", "#9c7e54", "#ffe4aa")

	local out = typesetIsoCanvas(cv, 347, stageId, 38)
	CACHE[key] = out
	return out
end

function MicroSpriteShader.getWatermill(frame: number, stageId: string): string
	local f = ((frame - 1) % 2) + 1
	local key = "mill:" .. tostring(f) .. ":" .. stageId
	local cached = CACHE[key]
	if cached then return cached end

	local cv = createIsoCanvas(36, 24, -88, -130, 192, 164)
	cv.box(-62, -31, 0, 94, 53, 9, "#817a68", "#505954", "#9d977c")
	cv.box(-58, -31, 9, 86, 45, 44, "#ab946e", "#6b6357", "#bbaa8b")
	for _, px in ipairs({ -55, -29, -2, 24 }) do
		cv.box(px, 13, 9, 4.5, 3.5, 45, "#66493d", "#463a35", "#c7ab86")
	end
	for i = 0, 14 do
		local x = -68 + i * 7
		local c = if i % 3 ~= 0 then 0.44 else 0.55
		cv.face({ { x, -14, 80 }, { x + 7, -14, 80 }, { x + 7, 26, 53 }, { x, 26, 53 } }, c * 0.92, c * 1.04, c * 1.02)
	end
	cv.face({ { 37, 26, 53 }, { 37, -14, 80 }, { 37, -41, 54 } }, 0.53, 0.44, 0.34)
	for _, px in ipairs({ -42, -16, 8 }) do
		cv.face({ { px, 23, 45 }, { px + 14, 23, 45 }, { px + 14, 24, 24 }, { px + 2, 24, 26 } }, 0.82, 0.78, 0.65)
	end
	local wx, wy = isoProject(45, 13, 29)
	local rotOff = if f == 1 then 0 else (math.pi / 12)
	for i = 0, 11 do
		local a = i * (math.pi / 6) + rotOff
		local b = a + (math.pi / 6)
		local ax, ay = wx + 22 * math.cos(a), wy + 27 * math.sin(a)
		local bx2, by2 = wx + 22 * math.cos(b), wy + 27 * math.sin(b)
		cv.line2D(wx, wy, ax, ay, 0.76, 0.60, 0.41, 1.8)
		cv.line2D(ax, ay, bx2, by2, 0.60, 0.47, 0.34, 3.2)
	end
	cv.oval2D(wx, wy, 4.5, 4.5, 0.88, 0.74, 0.52)

	local out = typesetIsoCanvas(cv, 373 + f, stageId, 42)
	CACHE[key] = out
	return out
end

function MicroSpriteShader.getObservatory(frame: number, stageId: string): string
	local f = ((frame - 1) % 2) + 1
	local key = "stars:" .. tostring(f) .. ":" .. stageId
	local cached = CACHE[key]
	if cached then return cached end

	local cv = createIsoCanvas(34, 26, -84, -152, 180, 188)
	for i = 0, 2 do
		cv.box(-42 + i * 5, -28 + i * 3, i * 5, 84 - i * 10, 55 - i * 6, 5, "#787c7e", "#545963", "#a4a49a")
	end
	cv.box(-27, -20, 15, 54, 35, 32, "#8e8783", "#625f68", "#bba78f")
	for x = -22, 22, 11 do
		cv.edge({ x, 16, 17 }, { x, 16, 43 }, 0.38, 0.36, 0.40, 2.0)
	end
	local ox, oy = isoProject(0, 0, 78)
	local rings = {
		{ 35, 32, 0.0, 0.80, 0.67, 0.48 },
		{ 36, 11, -0.57 + (f - 1) * 0.08, 0.94, 0.83, 0.60 },
		{ 14, 32, 0.42 - (f - 1) * 0.08, 0.72, 0.61, 0.49 },
	}
	for i = 0, 31 do
		local a = i * (math.pi / 16)
		local b = (i + 1) * (math.pi / 16)
		for _, rg in ipairs(rings) do
			local rx, ry, tilt, cr, cg, cb = rg[1], rg[2], rg[3], rg[4], rg[5], rg[6]
			local ct, st = math.cos(tilt), math.sin(tilt)
			local x1 = ox + rx * math.cos(a) * ct - ry * math.sin(a) * st
			local y1 = oy + rx * math.cos(a) * st + ry * math.sin(a) * ct
			local x2 = ox + rx * math.cos(b) * ct - ry * math.sin(b) * st
			local y2 = oy + rx * math.cos(b) * st + ry * math.sin(b) * ct
			cv.line2D(x1, y1, x2, y2, cr, cg, cb, 2.2)
		end
	end
	for _, side in ipairs({ -1, 1 }) do
		cv.line2D(ox + side * 21, oy + 26, ox + side * 12, oy + 40, 0.72, 0.62, 0.47, 2.8)
	end
	cv.line2D(ox - 28, oy + 32, ox + 34, oy - 38, 0.95, 0.78, 0.55, 2.0)
	cv.oval2D(ox, oy, 4.2, 4.2, 1.0, 0.92, 0.72)

	local out = typesetIsoCanvas(cv, 401 + f, stageId, 42)
	CACHE[key] = out
	return out
end

function MicroSpriteShader.getBeaconTower(lit: boolean, frame: number, stageId: string): string
	local f = ((frame - 1) % 2) + 1
	local key = "beacon:" .. (if lit then "1:" .. tostring(f) else "0") .. ":" .. stageId
	local cached = CACHE[key]
	if cached then return cached end

	local cv = createIsoCanvas(26, 28, -56, -142, 114, 160)
	cv.box(-25, -19, 0, 50, 35, 8, "#7b7977", "#525660", "#a7a090")
	for _, px in ipairs({ -18, 15 }) do
		for _, py in ipairs({ -13, 9 }) do
			cv.box(px, py, 8, 5, 5, 72, "#b68c63", "#755951", "#d6b08a")
		end
	end
	for _, z in ipairs({ 12, 42 }) do
		cv.edge({ -16, 13, z }, { 17, 13, z + 31 }, 0.64, 0.52, 0.40, 2.6)
		cv.edge({ 17, 13, z }, { -16, 13, z + 31 }, 0.52, 0.42, 0.35, 2.6)
	end
	cv.box(-22, -17, 77, 44, 33, 5, "#aa8e6a", "#756256", "#dcc098")
	if lit then
		cv.box(-12, -8, 82, 24, 16, 18, "#ffb969", "#d68642", "#fff0be")
	else
		cv.box(-11, -8, 82, 22, 16, 18, "#667e80", "#48585e", "#c2bfa2")
	end
	cv.face({ { -22, 14, 101 }, { 22, 14, 101 }, { 0, 0, 120 } }, 0.46, 0.50, 0.49)
	cv.face({ { 22, 14, 101 }, { 22, -14, 101 }, { 0, 0, 120 } }, 0.32, 0.37, 0.40)
	cv.edge({ 0, 0, 119 }, { 0, 0, 129 }, 0.88, 0.72, 0.52, 2.2)

	local out = typesetIsoCanvas(cv, 433 + f, stageId, 40)
	CACHE[key] = out
	return out
end

function MicroSpriteShader.getWaysideHearth(lit: boolean, frame: number, stageId: string): string
	local f = ((frame - 1) % 2) + 1
	local key = "hearth:" .. (if lit then "1:" .. tostring(f) else "0") .. ":" .. stageId
	local cached = CACHE[key]
	if cached then return cached end

	local cv = createIsoCanvas(22, 18, -36, -64, 78, 78)
	cv.box(-18, -10, 0, 36, 20, 6, "#827c77", "#525558", "#b3a892")
	cv.box(-13, -7, 6, 26, 14, 26, "#787276", "#4e4b52", "#9e9694")
	cv.face({ { -17, 9, 32 }, { 17, 9, 32 }, { 0, -2, 48 } }, 0.45, 0.53, 0.55)
	cv.arch(0, 16, 18, 6, 8, if lit then "#ffaa5a" else "#3a3438")
	if lit then
		local hx, hy = isoProject(0, 9, 12)
		cv.oval2D(hx, hy, 5.5, 6.5, 1.0, if f == 1 then 0.78 else 0.66, 0.36)
	end

	local out = typesetIsoCanvas(cv, 461 + f, stageId, 38)
	CACHE[key] = out
	return out
end

local function ellipseSDF(px: number, py: number, cx: number, cy: number, rx: number, ry: number): number
	local dx = (px - cx) / math.max(0.001, rx)
	local dy = (py - cy) / math.max(0.001, ry)
	return dx * dx + dy * dy
end

local function segDist(px: number, py: number, x1: number, y1: number, x2: number, y2: number): number
	local vx, vy = x2 - x1, y2 - y1
	local wx, wy = px - x1, py - y1
	local l2 = vx * vx + vy * vy
	local t = if l2 > 0.0001 then math.clamp((wx * vx + wy * vy) / l2, 0, 1) else 0
	local cx, cy = x1 + vx * t, y1 + vy * t
	local dx, dy = px - cx, py - cy
	return math.sqrt(dx * dx + dy * dy)
end

type EvalFn = (x: number, y: number, w: number, h: number) -> (boolean, number, number, number, number, string?)

local function renderRLE(w: number, h: number, seed: number, evalFn: EvalFn, quantStep: number?): string
	local step = quantStep or 32
	local lines = table.create(h)
	local parts = table.create(w * 3)
	local runChars = table.create(w)

	for y = 0, h - 1 do
		table.clear(parts)
		table.clear(runChars)
		local curHex = -1
		local runLen = 0
		local anyNonSpace = false

		for x = 0, w - 1 do
			local hit, lum, r, g, b, forced = evalFn(x, y, w, h)
			local ch = " "
			local hx = -1
			if hit then
				anyNonSpace = true
				local l = math.clamp(lum, 0.06, 1.0)
				if forced then
					ch = forced
				else
					local n = (hash2(x, y, seed) - 0.5) * 0.22
					local idx = math.clamp(math.floor((l + n) * CHAR_LEN) + 1, 1, CHAR_LEN)
					ch = CHAR_RAMP[idx]
				end
				if ch ~= " " then
					hx = quantizeHex(r * 255, g * 255, b * 255, step)
				end
			end

			local targetHex = if ch == " " then -1 else hx
			if targetHex ~= curHex then
				if runLen > 0 then
					local chunk = escapeRich(table.concat(runChars, "", 1, runLen))
					if curHex == -1 then
						table.insert(parts, chunk)
					else
						table.insert(parts, getOpenTag(curHex))
						table.insert(parts, chunk)
						table.insert(parts, "</font>")
					end
					runLen = 0
				end
				curHex = targetHex
			end
			runLen += 1
			runChars[runLen] = ch
		end

		if runLen > 0 then
			local chunk = escapeRich(table.concat(runChars, "", 1, runLen))
			if curHex == -1 then
				table.insert(parts, chunk)
			else
				table.insert(parts, getOpenTag(curHex))
				table.insert(parts, chunk)
				table.insert(parts, "</font>")
			end
		end
		lines[y + 1] = if anyNonSpace then table.concat(parts) else " "
	end

	return table.concat(lines, "\n")
end

function MicroSpriteShader.getHero(heroId: string, frame: number, facing: number, pose: string?): string
	local f = ((frame - 1) % 2) + 1
	local dir = if facing < 0 then -1 else 1
	local act = pose or "idle"
	local key = "hero:" .. heroId .. ":" .. tostring(f) .. ":" .. tostring(dir) .. ":" .. act
	local cached = CACHE[key]
	if cached then return cached end

	local w, h = 24, 23
	local stride = if f == 1 then -1.5 else 1.5
	local lean = if act == "dash" then 2.2 elseif act == "lunge" then 1.8 elseif act == "slash" then 0.9 else 0.0
	local swingY = if act == "slash" then -4.5 elseif act == "lunge" then -1.0 else 0.0

	local out = renderRLE(w, h, 200 + #heroId, function(rawX, y)
		local baseX = if dir < 0 then (w - 1 - rawX) else rawX
		local x = baseX - lean * ((21 - y) / 20)
		local cx = 11.0
		local dx = x - cx
		local adx = math.abs(dx)
		local headD = ellipseSDF(x, y, cx, 6.2, 3.6, 3.2)
		local inHead = headD <= 1.0
		local pleat = math.cos(dx * 1.35 + y * 0.25) * 0.12

		if heroId == "imelda" then
			if y >= 0 and y <= 4 and adx <= 1.1 + y * 1.38 then
				return true, 0.74 + (if dx < 0 then 0.22 else 0.05), 0.42, 0.68, 1.0
			end
			if y == 4 and adx <= 8.0 then return true, 0.92, 0.50, 0.80, 1.0, "#" end
			if inHead then
				if y == 6 and (math.abs(dx - 1.3) < 0.8 or math.abs(dx + 1.3) < 0.8) then return true, 1.0, 0.66, 0.98, 1.0, "@" end
				return true, 0.86, 0.92, 0.88, 0.82
			end
			if segDist(x, y, 18.0, 4 + swingY * 0.5, 19.5, 20) < 1.0 then return true, 0.80, 0.78, 0.62, 0.46 end
			if ellipseSDF(x, y, 18.0, 3.6 + swingY * 0.5, 2.3, 2.3) <= 1.0 then return true, 1.0, 0.54, 0.96, 1.0, "@" end
			if y >= 9 and y <= 13 and x >= 1 and x <= 5.5 then return true, 0.94, 1.0, 0.86, 0.48, "#" end
			if y >= 9 and y <= 21 and adx <= 5.0 + (y - 9) * 0.34 then
				local trim = if y >= 19 or adx < 1.1 or adx > 4.3 + (y - 9) * 0.34 then 0.28 else 0
				return true, 0.66 + trim + pleat + (if dx < 0 then 0.16 else 0), 0.40 + trim, 0.64 + trim * 0.8, 1.0
			end
		elseif heroId == "pasqualina" then
			local haloD = ellipseSDF(x, y, cx, 2.0, 5.8, 1.2)
			if haloD <= 1.2 and haloD >= 0.40 then return true, 1.0, 1.0, 0.86, 0.42, "@" end
			if inHead then return true, 0.86, 0.94, 0.88, 0.78 end
			if segDist(x, y, 18.5, 4 + swingY * 0.4, 19.2, 20) < 1.0 then return true, 0.88, 0.96, 0.78, 0.40 end
			if ellipseSDF(x, y, 18.5, 3.8 + swingY * 0.4, 2.2, 2.2) <= 1.0 then return true, 1.0, 1.0, 0.92, 0.48, "#" end
			if y >= 8 and y <= 12 and adx <= 8.0 then return true, 0.92 + pleat, 1.0, 0.82, 0.42 end
			if y >= 10 and y <= 21 and adx <= 5.4 + (y - 10) * 0.26 then
				return true, 0.68 + pleat + (if dx < 0 then 0.20 else 0), 0.58, 0.50, 0.90
			end
		elseif heroId == "gennaro" then
			if y >= 2 and y <= 9 and adx <= 4.7 - math.max(0, 5 - y) * 0.5 then
				if y == 6 and dx > -0.4 and dx < 2.6 then return true, 1.0, 1.0, 0.68, 0.80, "@" end
				return true, 0.70 + (if dx < 0 then 0.18 else 0), 0.82, 0.36, 0.48
			end
			if segDist(x, y, 14.5, 11, 22.5, 8.0 + swingY) < 1.15 or segDist(x, y, 7, 11.5, 1, 14 - swingY * 0.5) < 1.1 then
				return true, 1.0, 1.0, 0.76, 0.82, "#"
			end
			if y >= 9 and y <= 12 and adx <= 7.0 then return true, 0.94, 1.0, 0.50, 0.62 end
			if y >= 11 and y <= 18 and adx <= 5.5 then return true, 0.72 + pleat + (if dx < 0 then 0.16 else 0), 0.70, 0.34, 0.44 end
			if y >= 18 and y <= 22 and (math.abs(dx - 2.3 - stride * 0.5) < 1.8 or math.abs(dx + 2.3 + stride * 0.5) < 1.8) then
				return true, 0.68, 0.64, 0.38, 0.46
			end
		elseif heroId == "dracul" then
			if y >= 1 and y <= 4 and adx <= 4.5 and ((math.floor(x) % 2 == 0) or y == 4) then return true, 1.0, 1.0, 0.84, 0.38, "#" end
			if inHead then
				if y == 6 and adx > 0.5 and adx < 2.3 then return true, 1.0, 1.0, 0.32, 0.40, "@" end
				return true, 0.88, 0.95, 0.92, 0.92
			end
			if act == "slash" or act == "lunge" then
				if segDist(x, y, 15, 11, 23, 8 + swingY) < 1.15 then return true, 1.0, 1.0, 0.72, 0.56, "#" end
			end
			if y >= 7 and y <= 21 then
				local capeW = 5.8 + (y - 7) * 0.44 + (if y < 14 then 2.4 else 0)
				if adx <= math.min(9.8, capeW) then
					local core = if adx < 3.4 then 0.25 else 0
					return true, 0.64 + core + pleat + (if dx < 0 then 0.18 else 0), 0.92, 0.25, 0.34
				end
			end
		elseif heroId == "architect" then
			local ringD = ellipseSDF(x, y, cx, 11.5, 9.4, 2.6)
			if ringD <= 1.18 and ringD >= 0.70 then return true, 1.0, 0.46, 0.96, 1.0, "@" end
			if ellipseSDF(x, y, cx, 4.8, 3.2, 3.2) <= 1.0 then return true, 0.96, 0.88, 0.60, 1.0 end
			if y >= 8 and y <= 21 and adx <= 6.2 * (1 - math.abs(y - 14) / 8.8) + 1.1 then
				return true, 0.82 + pleat + (if dx < 0 then 0.16 else 0), 0.70, 0.48, 1.0
			end
		else
			if y >= 2 and y <= 9 and adx <= 4.7 - math.max(0, 5 - y) * 0.55 then
				if y == 6 and dx >= 0.0 and dx <= 2.9 then return true, 1.0, 0.98, 0.82, 0.52, "@" end
				return true, 0.74 + (if dx < 0 then 0.20 else 0), 0.54, 0.78, 0.76
			end
			if y >= 8 and y <= 12 and adx <= 7.4 then
				local trim = if y == 12 then 0.22 else 0
				return true, 0.88 + trim, 0.56 + trim, 0.88, 0.82
			end
			if segDist(x, y, 4.5, 10, 1.0, 15 + (if f == 1 then 1 else -1)) < 1.35 then
				return true, 0.88, 0.86, 0.68, 0.46
			end
			local tipX = if act == "lunge" then 23.2 elseif act == "slash" then 22.6 else 21.2
			local tipY = if act == "lunge" then 10.5 elseif act == "slash" then 6.0 else (14.5 + (if f == 1 then -1.2 else 1.2))
			if segDist(x, y, 14.5, 12.0, tipX, tipY) < 1.15 then
				local isEdge = (act == "slash" or act == "lunge")
				return true, 1.0, if isEdge then 1.0 else 0.86, if isEdge then 0.88 else 0.96, if isEdge then 0.62 else 0.94, "#"
			end
			if y >= 11 and y <= 19 and adx <= 5.0 + (y - 11) * 0.30 then
				local hem = if y >= 18 then 0.26 else 0
				local trim = if adx < 1.0 or adx > 4.2 + (y - 11) * 0.30 then 0.22 else 0
				return true, 0.64 + trim + hem + pleat + (if dx < 0 then 0.18 else 0), 0.46 + hem * 0.9, 0.70 + trim * 0.4, 0.72
			end
			if y >= 19 and y <= 22 and (math.abs(dx - 2.3 - stride * 0.4) < 1.8 or math.abs(dx + 2.3 + stride * 0.4) < 1.8) then
				return true, 0.68, 0.60, 0.66, 0.66
			end
		end
		return false, 0, 0, 0, 0
	end, 36)

	CACHE[key] = out
	return out
end

function MicroSpriteShader.getHeroEcho(heroId: string, facing: number): string
	local dir = if facing < 0 then -1 else 1
	local key = "echo:" .. heroId .. ":" .. tostring(dir)
	local cached = CACHE[key]
	if cached then return cached end

	local w, h = 24, 23
	local out = renderRLE(w, h, 260 + #heroId, function(rawX, y)
		local x = (if dir < 0 then (w - 1 - rawX) else rawX) - 1.8 * ((21 - y) / 20)
		local adx = math.abs(x - 11.0)
		if y >= 3 and y <= 20 and adx <= (if y < 9 then 4.2 else 5.2 + (y - 9) * 0.25) then
			return true, 0.68, 0.88, 0.74, 0.54
		end
		return false, 0, 0, 0, 0
	end, 48)

	CACHE[key] = out
	return out
end

function MicroSpriteShader.getMob(asciiId: string, frame: number, facing: number, isFlash: boolean, flags: number, isWindup: boolean?): string
	local f = ((frame - 1) % 2) + 1
	local dir = if facing < 0 then -1 else 1
	local fl = if isFlash then "1" elseif isWindup then "W" else "0"
	local key = "mob:" .. asciiId .. ":" .. tostring(f) .. ":" .. tostring(dir) .. ":" .. fl .. ":" .. tostring(flags)
	local cached = CACHE[key]
	if cached then return cached end

	local isBoss = (flags == 2) or string.sub(asciiId, 1, 5) == "boss_" or asciiId == "donate_chaos_boss"
	local w = if isBoss then 32 else 22
	local h = if isBoss then 26 else 20
	local wingY = if f == 1 then -2.4 else 2.0

	local out = renderRLE(w, h, 400 + #asciiId * 7, function(rawX, y)
		local x = if dir < 0 then (w - 1 - rawX) else rawX
		local cx = (w - 1) * 0.5
		local cy = (h - 1) * 0.5
		local dx = x - cx
		local adx = math.abs(dx)

		local hit = false
		local lum = 0.74
		local r, g, b = 0.92, 0.84, 0.78
		local forced: string? = nil

		if isBoss then
			local hornL = segDist(x, y, cx - 5, 6, cx - 12, 1 + (if f == 1 then 0 else 1)) < 1.5
			local hornR = segDist(x, y, cx + 5, 6, cx + 12, 1 + (if f == 1 then 0 else 1)) < 1.5
			local crown = (y >= 2 and y <= 4 and adx <= 5.5 and (math.floor(x) % 2 == 0))
			local skull = ellipseSDF(x, y, cx, 7.5, 5.2, 4.4) <= 1.0
			local shoulders = ellipseSDF(x, y, cx, 13.5, 11.5, 4.6) <= 1.0
			local torso = y >= 11 and y <= 23 and adx <= 8.2 - (y - 11) * 0.18
			local auraR = segDist(x, y, cx + 10, 10, cx + 14, 24) < 1.2
			if hornL or hornR or crown then
				hit = true; lum = 0.98; r, g, b = 1.0, 0.84, 0.44; forced = if crown then "T" else nil
			elseif skull then
				hit = true
				if y == 7 and (math.abs(dx - 2.0) < 1.1 or math.abs(dx + 2.0) < 1.1) then
					lum = 1.0; r, g, b = 1.0, if isWindup then 0.95 else 0.26, 0.36; forced = "@"
				else
					lum = 0.88 - ellipseSDF(x, y, cx, 7.5, 5.2, 4.4) * 0.24
					r, g, b = 0.95, 0.86, 0.80
				end
			elseif auraR then
				hit = true; lum = 0.98; r, g, b = 1.0, 0.62, 0.38; forced = "#"
			elseif shoulders or torso then
				hit = true
				local bellCore = ellipseSDF(x, y, cx, 15.5, 3.0, 3.2) <= 1.0
				if bellCore then
					lum = 1.0; r, g, b = 1.0, 0.82, 0.36; forced = if math.abs(dx) < 1.2 and math.abs(y - 15.5) < 1.2 then "O" else "#"
				else
					lum = 0.64 + (1 - adx / 12) * 0.30
					r, g, b = 0.92, 0.42, 0.38
				end
			end
		elseif asciiId == "bat" or asciiId == "gargoyle" or asciiId == "seraph" then
			local body = ellipseSDF(x, y, cx, cy + 1, 3.2, 3.8) <= 1.0
			local wL = segDist(x, y, cx - 2, cy, 1.5, cy - 3.5 + wingY) < 2.2 or segDist(x, y, cx - 3, cy + 2, 2.5, cy + 1.5 + wingY * 0.6) < 1.6
			local wR = segDist(x, y, cx + 2, cy, w - 2.5, cy - 3.5 + wingY) < 2.2 or segDist(x, y, cx + 3, cy + 2, w - 3.5, cy + 1.5 + wingY * 0.6) < 1.6
			local ears = (y >= cy - 5 and y <= cy - 2 and math.abs(adx - 2.0) < 0.9)
			if body or wL or wR or ears then
				hit = true
				if y == math.floor(cy) and math.abs(adx - 1.3) < 0.8 then
					lum = 1.0; r, g, b = 1.0, 0.32, 0.38; forced = "@"
				elseif asciiId == "seraph" then
					lum = 0.88; r, g, b = 1.0, 0.90, 0.64
				elseif asciiId == "gargoyle" then
					lum = 0.78; r, g, b = 0.80, 0.84, 0.90
				else
					lum = 0.78 + (if body then 0.16 else 0.04)
					r, g, b = 0.72, 0.88, 0.92
				end
			end
		elseif asciiId == "donate_goblin" then
			local sack = ellipseSDF(x, y, cx - 3.2, cy - 1, 4.4, 4.8) <= 1.0
			local head = ellipseSDF(x, y, cx + 2.2, cy - 2.2, 2.6, 2.6) <= 1.0
			local torso = ellipseSDF(x, y, cx + 2.0, cy + 3.0, 3.0, 3.6) <= 1.0
			if sack or head or torso then
				hit = true
				if sack and math.abs(x - (cx - 3.2)) < 0.9 and math.abs(y - (cy - 1)) < 0.9 then
					lum = 1.0; r, g, b = 1.0, 0.95, 0.40; forced = "$"
				elseif sack then
					lum = 0.88; r, g, b = 1.0, 0.82, 0.24
				else
					lum = 0.82; r, g, b = 0.56, 0.94, 0.42
				end
			end
		elseif asciiId == "donate_mimic" then
			if y >= 5 and y <= 15 and adx <= 7.5 then
				hit = true
				if y == 10 and (math.floor(x) % 2 == 0) then
					lum = 1.0; r, g, b = 1.0, 0.96, 0.88; forced = "v"
				elseif y == 7 and adx < 1.8 then
					lum = 1.0; r, g, b = 1.0, 0.32, 0.26; forced = "@"
				elseif y == 5 or y == 15 or adx >= 6.4 then
					lum = 0.90; r, g, b = 1.0, 0.80, 0.28
				else
					lum = 0.68; r, g, b = 0.78, 0.46, 0.24
				end
			end
		elseif asciiId == "werewolf" or asciiId == "golem" or asciiId == "armor" or asciiId == "vampire_knight" then
			local helm = ellipseSDF(x, y, cx, 5.5, 3.3, 3.0) <= 1.0
			local chest = ellipseSDF(x, y, cx, 10.5, 6.5, 4.5) <= 1.0
			local legs = y >= 13 and y <= 18 and (math.abs(adx - 2.6) < 1.8)
			local weapon = segDist(x, y, cx + 6.2, 11, cx + 9.4, 3 + (if f == 1 then 0 else 2)) < 1.15
			if helm or chest or legs or weapon then
				hit = true
				if y == 5 and math.abs(adx - 1.2) < 0.8 then
					lum = 1.0; r, g, b = 1.0, 0.86, 0.42; forced = "="
				elseif weapon then
					lum = 0.98; r, g, b = 0.96, 0.88, 0.72; forced = "/"
				elseif asciiId == "vampire_knight" then
					lum = 0.82; r, g, b = 0.94, 0.38, 0.46
				elseif asciiId == "golem" then
					lum = 0.78; r, g, b = 0.76, 0.82, 0.84
				elseif asciiId == "armor" then
					lum = 0.84; r, g, b = 0.86, 0.82, 0.74
				else
					lum = 0.82; r, g, b = 0.88, 0.72, 0.52
				end
			end
		elseif asciiId == "skeleton" or asciiId == "reaper" then
			local skull = ellipseSDF(x, y, cx, 5.5, 3.1, 2.9) <= 1.0
			local rib = y >= 8 and y <= 17 and adx <= 3.8 + (y - 8) * (if asciiId == "reaper" then 0.26 else -0.06)
			local scythePole = segDist(x, y, cx + 5.5, 3, cx + 6.5, 18) < 0.9
			local scytheBlade = y >= 2 and y <= 5 and x >= cx - 2 and x <= cx + 6
			if skull or rib or scythePole or scytheBlade then
				hit = true
				if y == 5 and math.abs(adx - 1.1) < 0.8 then
					lum = 1.0; r, g, b = 1.0, 0.40, 0.34; forced = "@"
				elseif scytheBlade then
					lum = 0.96; r, g, b = 0.96, 0.92, 0.84; forced = "#"
				elseif asciiId == "reaper" then
					lum = 0.78; r, g, b = 0.86, 0.64, 0.92
				else
					lum = 0.86; r, g, b = 0.94, 0.88, 0.80
				end
			end
		else
			local head = ellipseSDF(x, y, cx, 6.2, 3.0, 2.8) <= 1.0
			local body = ellipseSDF(x, y, cx, 12.2, 4.4 + (if f == 1 then 0.4 else -0.3), 5.1) <= 1.0
			local limbs = (y >= 15 and y <= 18 and math.abs(adx - 2.2) < 1.3)
			if head or body or limbs then
				hit = true
				if y == 6 and math.abs(adx - 1.2) < 0.85 then
					lum = 1.0; r, g, b = 1.0, 0.90, 0.56; forced = "="
				elseif asciiId == "cultist" or asciiId == "scholar" then
					lum = 0.82; r, g, b = 0.68, 0.88, 0.88
				elseif asciiId == "drone" or asciiId == "bug" then
					lum = 0.86; r, g, b = 0.50, 0.94, 1.0
				elseif asciiId == "tome" then
					lum = 0.88; r, g, b = 0.96, 0.82, 0.46
				else
					lum = 0.80; r, g, b = 0.78, 0.70, 0.74
				end
			end
		end

		if not hit then
			return false, 0, 0, 0, 0
		end
		if isFlash then
			return true, 1.0, 1.0, 0.98, 0.92, forced
		end
		if isWindup then
			r = math.min(1, r * 0.55 + 0.45)
			g = math.min(1, g * 0.55 + 0.38)
			b = math.min(1, b * 0.45 + 0.22)
			lum = math.min(1, lum + 0.22)
		elseif flags == 1 then
			r = math.min(1, r * 1.18 + 0.14)
			g = math.min(1, g * 1.08 + 0.10)
			b = math.min(1, b * 0.88)
			lum = math.min(1, lum + 0.16)
		end
		return true, lum, r, g, b, forced
	end, 36)

	CACHE[key] = out
	return out
end

function MicroSpriteShader.getGothicArchGate(stageId: string): string
	return MicroSpriteShader.getGuildhall(stageId)
end
function MicroSpriteShader.getCitadelPanel(_side: string, stageId: string): string
	return MicroSpriteShader.getGuildhall(stageId)
end
function MicroSpriteShader.getBrazierObelisk(frame: number, stageId: string): string
	return MicroSpriteShader.getWatchfire(true, frame, stageId)
end
function MicroSpriteShader.getRuinedWall(_variant: string, stageId: string): string
	return MicroSpriteShader.getStoneFence(stageId)
end
function MicroSpriteShader.getDarkPine(variant: number, stageId: string): string
	return MicroSpriteShader.getClusterTree(variant, stageId)
end

return MicroSpriteShader
