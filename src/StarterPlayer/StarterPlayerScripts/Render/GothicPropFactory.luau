--!strict
--!optimize 2
-- GothicPropFactory.luau
-- High-Density Procedural European Dark-Gothic Micro-ASCII Prop Engine (ZERO Japanese motifs, ZERO InkBacking boxes!).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BiomePalettes = require(Shared:WaitForChild("BiomePalettes"))

local GothicPropFactory = {}

export type WorldProp = {
	kind: string,
	landmarkId: string?,
	wx: number,
	wz: number,
	widthStuds: number,
	heightStuds: number,
	part: Part,
	shadowCore: Part?,
	shadowPart: Part?,
	shadowGui: SurfaceGui?,
	baseGui: SurfaceGui,
	baseLabel: TextLabel,
	canopyGui: SurfaceGui?,
	canopyLabel: TextLabel?,
	emissiveGui: SurfaceGui?,
	emissiveLabel: TextLabel?,
	markerGui: BillboardGui?,
	markerLabel: TextLabel?,
	pointLight: PointLight?,
	baseLightBrightness: number,
	lightPhase: number,
	emitter: ParticleEmitter?,
	canOcclude: boolean,
	isAnimated: boolean,
	isWindGrass: boolean,
	isTreeSway: boolean,
	scaleMult: number,
	flipX: boolean,
	baseCFrame: CFrame,
	bendAmount: number,
	bendDirX: number,
	bendDirZ: number,
	lastWindPhase: number,
	variant: number,
	extraColor: string?,
}

local PROP_FACE_VEC = Vector3.new(-0.14, 0.34, 0.86).Unit

local function escapeRich(s: string): string
	if not string.find(s, "[&<>]") then
		return s
	end
	s = string.gsub(s, "&", "&amp;")
	s = string.gsub(s, "<", "&lt;")
	s = string.gsub(s, ">", "&gt;")
	return s
end

local function hash2(x: number, y: number, seed: number): number
	local n = math.sin(x * 127.1 + y * 311.7 + seed * 74.7) * 43758.5453123
	return n - math.floor(n)
end

type AsciiCanvas = {
	w: number,
	h: number,
	ch: { string },
	col: { string },
}

local function newCanvas(w: number, h: number): AsciiCanvas
	local total = w * h
	return {
		w = w,
		h = h,
		ch = table.create(total, " "),
		col = table.create(total, ""),
	}
end

local function setCell(cv: AsciiCanvas, x: number, y: number, ch: string, hex: string)
	local xi = math.floor(x + 0.5)
	local yi = math.floor(y + 0.5)
	if xi < 1 or xi > cv.w or yi < 1 or yi > cv.h then
		return
	end
	local idx = (yi - 1) * cv.w + xi
	cv.ch[idx] = ch
	cv.col[idx] = hex
end

local function fillRect(cv: AsciiCanvas, x1: number, y1: number, x2: number, y2: number, fn: (number, number) -> (string?, string?))
	local ix1 = math.max(1, math.floor(x1))
	local ix2 = math.min(cv.w, math.floor(x2))
	local iy1 = math.max(1, math.floor(y1))
	local iy2 = math.min(cv.h, math.floor(y2))
	for y = iy1, iy2 do
		for x = ix1, ix2 do
			local c, h = fn(x, y)
			if c and h then
				local idx = (y - 1) * cv.w + x
				cv.ch[idx] = c
				cv.col[idx] = h
			end
		end
	end
end

local MIRROR_MAP: { [string]: string } = {
	["/"] = "\\",
	["\\"] = "/",
	["("] = ")",
	[")"] = "(",
	["<"] = ">",
	[">"] = "<",
	["["] = "]",
	["]"] = "[",
}

local function mirrorCanvasH(cv: AsciiCanvas): AsciiCanvas
	local out = newCanvas(cv.w, cv.h)
	local w = cv.w
	for y = 1, cv.h do
		local rowOff = (y - 1) * w
		for x = 1, w do
			local srcIdx = rowOff + (w - x + 1)
			local dstIdx = rowOff + x
			local ch = cv.ch[srcIdx]
			out.ch[dstIdx] = MIRROR_MAP[ch] or ch
			out.col[dstIdx] = cv.col[srcIdx]
		end
	end
	return out
end

-- Applies subtle 45-deg top-left lunar rim highlight (#B8D8FF blend) to exposed left/top edge cells
local function applyLunarRim(cv: AsciiCanvas, rimHex: string)
	local w, h = cv.w, cv.h
	for y = 1, math.floor(h * 0.78) do
		local rowOff = (y - 1) * w
		for x = 1, math.floor(w * 0.68) do
			local idx = rowOff + x
			if cv.ch[idx] ~= " " then
				local leftEmpty = (x == 1) or (cv.ch[idx - 1] == " ")
				local topEmpty = (y == 1) or (cv.ch[idx - w] == " ")
				if leftEmpty or topEmpty then
					cv.col[idx] = rimHex
				end
			end
		end
	end
end

local function canvasToRichText(cv: AsciiCanvas): string
	local lines = table.create(cv.h)
	local parts = {}
	local runChars = {}
	local w = cv.w
	local totalTags = 0
	local MAX_TAGS = 430
	for y = 1, cv.h do
		table.clear(parts)
		table.clear(runChars)
		local curHex = ""
		local runLen = 0
		local rowOff = (y - 1) * w
		local rowBudget = math.floor((MAX_TAGS - totalTags) / math.max(1, cv.h - y + 1))
		local rowTags = 0
		for x = 1, w do
			local idx = rowOff + x
			local c = cv.ch[idx]
			local hex = if c == " " then "" else cv.col[idx]
			if hex ~= curHex and curHex ~= "" and hex ~= "" and rowTags >= rowBudget then
				hex = curHex
			end
			if hex ~= curHex then
				if runLen > 0 then
					local s = escapeRich(table.concat(runChars, "", 1, runLen))
					if curHex == "" then
						table.insert(parts, s)
					else
						table.insert(parts, '<font color="')
						table.insert(parts, curHex)
						table.insert(parts, '">')
						table.insert(parts, s)
						table.insert(parts, "</font>")
						totalTags += 1
						rowTags += 1
					end
					runLen = 0
				end
				curHex = hex
			end
			runLen += 1
			runChars[runLen] = c
		end
		if runLen > 0 then
			local s = escapeRich(table.concat(runChars, "", 1, runLen))
			if curHex == "" then
				table.insert(parts, s)
			else
				table.insert(parts, '<font color="')
				table.insert(parts, curHex)
				table.insert(parts, '">')
				table.insert(parts, s)
				table.insert(parts, "</font>")
				totalTags += 1
			end
		end
		lines[y] = table.concat(parts)
	end
	return table.concat(lines, "\n")
end

local function paintGothicRoofSlope(
	cv: AsciiCanvas,
	pal: BiomePalettes.BiomePalette,
	apexX: number,
	topY: number,
	botY: number,
	topHalfW: number,
	botHalfW: number,
	hatchDir: number
)
	local spanY = math.max(1, botY - topY)
	for y = math.floor(topY), math.floor(botY) do
		local t = (y - topY) / spanY
		local hw = topHalfW + (botHalfW - topHalfW) * t
		local lx = math.floor(apexX - hw)
		local rx = math.floor(apexX + hw)
		for x = lx, rx do
			local isEdge = (x <= lx + 1) or (x >= rx - 1) or (y == math.floor(topY)) or (y == math.floor(botY))
			local side = if x < apexX then -1 else 1
			local dir = if hatchDir == 0 then side else hatchDir
			local diag = if dir < 0 then (x + y * 2) else (x - y * 2)
			local onHatch = ((diag % 4) == 0)
			if y == math.floor(botY) then
				setCell(cv, x, y, "=", pal.roofHatchHex)
			elseif isEdge then
				local edgeCh = if y == math.floor(topY) then "^" elseif x <= lx + 1 then "/" else "\\"
				setCell(cv, x, y, edgeCh, pal.roofHatchHex)
			elseif onHatch then
				local hCh = if dir < 0 then "/" else "\\"
				setCell(cv, x, y, hCh, pal.roofHatchHex)
			else
				local n = hash2(x, y, 17)
				local shade = if (t < 0.35 or (x < apexX and t < 0.7)) then pal.roofMidHex else pal.roofDarkHex
				local tileCh = if (y % 2 == 0) then (if dir < 0 then "/" else "\\") elseif n > 0.55 then "#" else "="
				setCell(cv, x, y, tileCh, shade)
			end
		end
	end
end

local function paintMasonryRect(cv: AsciiCanvas, pal: BiomePalettes.BiomePalette, x1: number, y1: number, x2: number, y2: number)
	local w = math.max(1, x2 - x1)
	local h = math.max(1, y2 - y1)
	fillRect(cv, x1, y1, x2, y2, function(x, y)
		local u = (x - x1) / w
		local v = (y - y1) / h
		local isMortar = ((y % 3) == 0) or (((x + (math.floor(y / 3) % 2) * 3) % 6) == 0)
		local lum = math.clamp(0.75 - u * 0.32 - v * 0.28, 0, 1)
		if x <= x1 + 1 or y == y1 then
			return (if y == y1 then "=" else "|"), pal.masonryRamp[4]
		elseif x >= x2 - 1 then
			return "|", pal.masonryRamp[1]
		elseif isMortar then
			return (if y % 3 == 0 then "-" else ":"), pal.masonryRamp[1]
		else
			local n = hash2(x, y, 23)
			local idx = math.clamp(math.floor(lum * 3) + 1, 1, 4)
			local ch = if lum > 0.62 then (if n > 0.5 then "#" else "=") elseif lum > 0.38 then (if n > 0.5 then "%" else ":") else "."
			return ch, pal.masonryRamp[idx]
		end
	end)
end

local function carvePointedArch(
	baseCv: AsciiCanvas,
	emisCv: AsciiCanvas?,
	pal: BiomePalettes.BiomePalette,
	cx: number,
	topY: number,
	botY: number,
	halfW: number,
	glowHex: string?,
	frameHex: string
)
	local archH = math.max(2, math.floor((botY - topY) * 0.38))
	for y = math.floor(topY), math.floor(botY) do
		local hw = halfW
		if y < topY + archH then
			local t = (y - topY) / archH
			hw = math.max(0, halfW * math.sqrt(t))
		end
		local lx = math.floor(cx - hw)
		local rx = math.floor(cx + hw)
		for x = lx - 1, rx + 1 do
			if x == lx - 1 or x == rx + 1 then
				setCell(baseCv, x, y, if y < topY + archH then (if x < cx then "/" else "\\") else "|", frameHex)
			elseif x >= lx and x <= rx then
				local isMullion = (x == math.floor(cx) and halfW >= 2.2) or ((y % 4) == 0)
				if isMullion then
					setCell(baseCv, x, y, if (y % 4) == 0 then "-" else "|", pal.roofDarkHex)
				else
					setCell(baseCv, x, y, ":", pal.roofMidHex)
					if emisCv and glowHex then
						local nearCenter = (math.abs(x - cx) <= math.max(0.5, halfW * 0.55)) and (y > topY + 2) and (y < botY - 1)
						local ch = if nearCenter then ":" else "."
						local col = if nearCenter then pal.brazierCoreHex else glowHex
						setCell(emisCv, x, y, ch, col)
					end
				end
			end
		end
	end
end

type BakedPropArt = {
	base: string,
	canopy: string?,
	emissive: string?,
}
local artCache: { [string]: BakedPropArt } = {}

local function bakeGuildhall(pal: BiomePalettes.BiomePalette): BakedPropArt
	local w, h = 64, 42
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local cx = 32

	setCell(base, cx, 1, "+", pal.roofHatchHex)
	setCell(base, cx, 2, "|", pal.roofHatchHex)
	setCell(emis, cx, 1, "*", pal.beaconEmissiveHex)
	paintGothicRoofSlope(base, pal, cx, 3, 12, 0.5, 9.5, 0)
	paintGothicRoofSlope(base, pal, cx, 11, 23, 14, 29, 1)
	paintGothicRoofSlope(base, pal, cx, 10, 21, 1, 10.5, 0)

	paintMasonryRect(base, pal, 6, 24, 58, 39)
	for _, bx in ipairs({ 6, 17, 25, 39, 47, 58 }) do
		paintMasonryRect(base, pal, bx - 1, 23, bx + 1, 40)
	end
	fillRect(base, 4, 40, 60, 42, function(x, y)
		local ch = if y == 40 then "=" elseif (x % 4 == 0) then ":" else "-"
		return ch, pal.masonryRamp[if y == 40 then 4 elseif y == 41 then 3 else 2]
	end)

	carvePointedArch(base, emis, pal, cx, 14, 19, 2.2, pal.beaconEmissiveHex, pal.masonryRamp[4])
	carvePointedArch(base, emis, pal, 12, 26, 36, 2.4, pal.windowGlowHex, pal.masonryRamp[4])
	carvePointedArch(base, emis, pal, 21, 26, 36, 2.0, pal.windowGlowHex, pal.masonryRamp[4])
	carvePointedArch(base, emis, pal, 43, 26, 36, 2.0, pal.windowGlowHex, pal.masonryRamp[4])
	carvePointedArch(base, emis, pal, 52, 26, 36, 2.4, pal.windowGlowHex, pal.masonryRamp[4])
	carvePointedArch(base, emis, pal, cx, 25, 39, 4.2, pal.brazierHaloHex, pal.masonryRamp[4])

	return { base = canvasToRichText(base), canopy = nil, emissive = canvasToRichText(emis) }
end

local function bakeCrypt(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 44, 34
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local cx = 22

	if v == 1 then
		-- Variant 1: Steep gabled gothic stone chapel with white diagonal shingle hatching & glowing lancet window
		setCell(base, cx, 1, "+", pal.roofHatchHex)
		setCell(base, cx, 2, "|", pal.roofHatchHex)
		paintGothicRoofSlope(base, pal, cx, 3, 16, 0.8, 18, 0)
		paintMasonryRect(base, pal, 6, 17, 38, 32)
		paintMasonryRect(base, pal, 5, 17, 8, 32)
		paintMasonryRect(base, pal, 36, 17, 39, 32)
		fillRect(base, 4, 32, 40, 34, function(_, y)
			return (if y == 32 then "=" else "-"), pal.masonryRamp[if y == 32 then 4 else 2]
		end)
		carvePointedArch(base, emis, pal, cx, 19, 31, 4.5, pal.windowGlowHex, pal.masonryRamp[4])
		carvePointedArch(base, emis, pal, 12, 20, 27, 1.8, pal.windowGlowHex, pal.masonryRamp[4])
		carvePointedArch(base, emis, pal, 32, 20, 27, 1.8, pal.windowGlowHex, pal.masonryRamp[4])
		for y = 21, 31 do
			setCell(base, cx - 2, y, "|", pal.masonryRamp[1])
			setCell(base, cx, y, "|", pal.masonryRamp[1])
			setCell(base, cx + 2, y, "|", pal.masonryRamp[1])
		end
	elseif v == 2 then
		-- Variant 2: Ruined gothic bell-chapel with partially collapsed right roof slope & hanging ivy
		setCell(base, cx - 2, 1, "+", pal.roofHatchHex)
		setCell(base, cx - 2, 2, "|", pal.roofHatchHex)
		paintGothicRoofSlope(base, pal, cx - 2, 3, 15, 0.6, 16, 0)
		-- Shatter right roof corner for authentic gothic ruin silhouette
		for y = 4, 14 do
			for x = cx + 6 + math.floor((14 - y) * 0.2), w do
				if hash2(x, y, 71) > 0.25 then setCell(base, x, y, " ", "") end
			end
		end
		paintMasonryRect(base, pal, 6, 16, 37, 32)
		paintMasonryRect(base, pal, 5, 16, 8, 32)
		carvePointedArch(base, emis, pal, cx - 1, 18, 31, 4.2, pal.windowGlowHex, pal.masonryRamp[4])
		carvePointedArch(base, emis, pal, cx - 2, 7, 12, 1.6, pal.brazierCoreHex, pal.roofHatchHex)
		-- Moss & ivy creeping across cracked stones
		for x = 8, 34, 3 do
			local iy = 16 + math.floor(hash2(x, 5, 13) * 8)
			setCell(base, x, iy, ",", pal.treeRamp[4])
			setCell(base, x, iy + 1, ":", pal.treeRamp[3])
		end
		fillRect(base, 4, 32, 39, 34, function(_, y)
			return (if y == 32 then "=" else "-"), pal.masonryRamp[if y == 32 then 4 else 2]
		end)
	else
		-- Variant 3: Twin-pinnacle gothic mausoleum crypt with rose window & wrought-iron gate
		setCell(base, 10, 4, "^", pal.roofHatchHex); setCell(base, 10, 5, "|", pal.masonryRamp[4])
		setCell(base, 34, 4, "^", pal.roofHatchHex); setCell(base, 34, 5, "|", pal.masonryRamp[3])
		paintGothicRoofSlope(base, pal, cx, 6, 16, 2.0, 16, 0)
		paintMasonryRect(base, pal, 7, 16, 37, 32)
		paintMasonryRect(base, pal, 8, 6, 12, 32)
		paintMasonryRect(base, pal, 32, 6, 36, 32)
		carvePointedArch(base, emis, pal, cx, 19, 31, 5.2, pal.windowGlowHex, pal.masonryRamp[4])
		-- Rose medallion above gate
		setCell(base, cx, 11, "O", pal.roofHatchHex); setCell(emis, cx, 11, "*", pal.windowGlowHex)
		setCell(base, cx - 1, 11, "(", pal.masonryRamp[4]); setCell(base, cx + 1, 11, ")", pal.masonryRamp[3])
		for y = 21, 31 do
			for gx = cx - 4, cx + 4, 2 do
				setCell(base, gx, y, "|", pal.masonryRamp[1])
			end
		end
		fillRect(base, 5, 32, 39, 34, function(_, y)
			return (if y == 32 then "=" else "-"), pal.masonryRamp[if y == 32 then 4 else 2]
		end)
	end

	return { base = canvasToRichText(base), canopy = nil, emissive = canvasToRichText(emis) }
end

local function bakeRuinArch(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 40, 30
	local base = newCanvas(w, h)
	local cx = 20

	if v == 2 then
		-- Variant 2: Twin shattered ribbed gothic columns (open road colonnade)
		paintMasonryRect(base, pal, 6, 6, 13, 28)
		paintMasonryRect(base, pal, 27, 11, 34, 28)
		-- Jagged broken tops
		for x = 6, 13 do
			local c = 4 + (x % 3)
			for y = 1, c do setCell(base, x, y, " ", "") end
			setCell(base, x, c + 1, "^", pal.masonryRamp[4])
		end
		for x = 27, 34 do
			local c = 9 + ((x + 1) % 3)
			for y = 1, c do setCell(base, x, y, " ", "") end
			setCell(base, x, c + 1, "#", pal.masonryRamp[4])
		end
		-- Plinths
		fillRect(base, 4, 28, 15, 29, function(_, y) return if y == 28 then "=" else "-", pal.masonryRamp[if y == 28 then 4 else 2] end)
		fillRect(base, 25, 28, 36, 29, function(_, y) return if y == 28 then "=" else "-", pal.masonryRamp[if y == 28 then 4 else 2] end)
		applyLunarRim(base, pal.roofHatchHex)
		return { base = canvasToRichText(base), canopy = nil, emissive = nil }
	end

	-- Variants 1 & 3: Tall pointed gothic stone archway (v == 3 has ivy drape & central keystone cross)
	paintMasonryRect(base, pal, 5, 5, 35, 29)
	for x = 5, 35 do
		local cut = if v == 3
			then math.floor(3 + math.abs(math.sin(x * 0.25)) * 2.2)
			else math.floor(4 + math.abs(math.sin(x * 0.42)) * 4 + (if x > 24 then (x - 24) * 0.28 else 0))
		for y = 1, cut do setCell(base, x, y, " ", "") end
		setCell(base, x, cut + 1, if x % 2 == 0 then "^" else "#", pal.masonryRamp[4])
	end
	for y = 9, 29 do
		local hw = 8.2
		if y < 18 then
			local t = (y - 9) / 9
			hw = 8.2 * math.sqrt(t)
		end
		local lx = math.floor(cx - hw)
		local rx = math.floor(cx + hw)
		for x = lx, rx do setCell(base, x, y, " ", "") end
		setCell(base, lx - 1, y, if y < 18 then "/" else "|", pal.roofHatchHex)
		setCell(base, rx + 1, y, if y < 18 then "\\" else "|", pal.masonryRamp[2])
	end
	if v == 3 then
		setCell(base, cx, 7, "+", pal.roofHatchHex)
		for x = 7, 33, 2 do
			local drape = 5 + math.floor(hash2(x, 7, 31) * 7)
			for y = 6, drape do
				if base.ch[(y - 1) * w + x] ~= " " or y <= 11 then
					setCell(base, x, y, if y == drape then "'" else ",", pal.treeRamp[4])
				end
			end
		end
	else
		for x = 7, 32, 3 do
			local y = 7 + math.floor(hash2(x, 3, 9) * 5)
			if base.ch[(y - 1) * w + x] ~= " " then
				setCell(base, x, y, ",", pal.treeRamp[3])
			end
		end
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = nil }
end

local function bakeGravestone(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 4)
	local w, h = 22, 22
	local base = newCanvas(w, h)
	local cx = 11
	local mr = pal.masonryRamp

	if v == 2 then
		-- Variant 2: Carved Stone Celtic / Gothic Wheel Cross
		for y = 2, 18 do
			setCell(base, cx - 1, y, "|", mr[4])
			setCell(base, cx, y, "#", mr[3])
			setCell(base, cx + 1, y, "|", mr[2])
		end
		for x = cx - 5, cx + 5 do
			setCell(base, x, 6, "=", mr[4])
			setCell(base, x, 7, "#", mr[3])
			setCell(base, x, 8, "-", mr[2])
		end
		-- Celtic halo ring behind cross intersection
		setCell(base, cx - 3, 4, "/", mr[4]); setCell(base, cx + 3, 4, "\\", mr[3])
		setCell(base, cx - 4, 5, "/", mr[4]); setCell(base, cx + 4, 5, "\\", mr[2])
		setCell(base, cx - 4, 9, "\\", mr[3]); setCell(base, cx + 4, 9, "/", mr[2])
		setCell(base, cx - 3, 10, "\\", mr[2]); setCell(base, cx + 3, 10, "/", mr[1])
		fillRect(base, 5, 19, 17, 21, function(_, y) return if y == 19 then "=" else "#", mr[if y == 19 then 4 else 2] end)
	elseif v == 3 then
		-- Variant 3: Arched gothic tomb slab with wrought-iron spear surround
		for y = 6, 18 do
			local hw = if y == 6 then 2 elseif y == 7 then 3 else 4
			for x = cx - hw, cx + hw do
				local lum = 1 - ((x - (cx - hw)) / math.max(1, hw * 2)) * 0.5
				local idx = math.clamp(math.floor(lum * 4) + 1, 1, 4)
				setCell(base, x, y, if y == 10 then "=" elseif hash2(x, y, 17) > 0.5 then "#" else ":", mr[idx])
			end
		end
		-- Flanking iron fence spears
		for _, fx in ipairs({ 3, 5, 17, 19 }) do
			setCell(base, fx, 10, "^", pal.roofHatchHex)
			for y = 11, 19 do setCell(base, fx, y, "|", mr[2]) end
		end
		for x = 3, 19 do setCell(base, x, 13, "-", mr[2]); setCell(base, x, 18, "=", mr[3]) end
		fillRect(base, 2, 19, 20, 21, function(_, y) return if y == 19 then "=" else "-", mr[if y == 19 then 3 else 1] end)
	elseif v == 4 then
		-- Variant 4: Cracked gothic cemetery obelisk spire
		setCell(base, cx, 2, "^", pal.roofHatchHex)
		for y = 3, 18 do
			local hw = 1.0 + ((y - 3) / 15) * 2.8
			for x = math.floor(cx - hw), math.floor(cx + hw) do
				local isCrack = (y == 10 and x == cx) or (y == 11 and x == cx + 1)
				if not isCrack then
					local col = if x == math.floor(cx - hw) then pal.roofHatchHex elseif x <= cx then mr[4] else mr[2]
					setCell(base, x, y, if y % 4 == 0 then "=" else "#", col)
				end
			end
		end
		fillRect(base, 5, 19, 17, 21, function(_, y) return if y == 19 then "=" else "#", mr[if y == 19 then 4 else 2] end)
	else
		-- Variant 1: Tilted weathered gothic gravestone with small finial cross
		local tilt = 1
		setCell(base, cx - 1, 3, "|", pal.roofHatchHex)
		setCell(base, cx - 2, 4, "-", pal.roofHatchHex); setCell(base, cx - 1, 4, "+", pal.roofHatchHex); setCell(base, cx, 4, "-", mr[3])
		for y = 5, 18 do
			local shift = math.floor(((18 - y) / 13) * tilt)
			local hw = if y == 5 then 3 elseif y == 6 then 4 else 5
			for x = cx - hw - shift, cx + hw - shift do
				local lum = 1 - ((x - (cx - hw - shift)) / (hw * 2)) * 0.55 - ((y - 5) / 14) * 0.30
				local idx = math.clamp(math.floor(lum * 4) + 1, 1, 4)
				local ch = if x == cx - hw - shift then "/" elseif x == cx + hw - shift then "\\" elseif y == 10 and math.abs(x - (cx - shift)) <= 2 then "=" elseif hash2(x, y, 5) > 0.5 then "#" else ":"
				setCell(base, x, y, ch, if x == cx - hw - shift then pal.roofHatchHex else mr[idx])
			end
		end
		fillRect(base, 3, 19, 19, 21, function(_, y)
			return (if y == 19 then "=" else "-"), mr[if y == 19 then 3 else 1]
		end)
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = nil }
end

local bakeTree: (pal: BiomePalettes.BiomePalette, stageId: string, variant: number) -> BakedPropArt

local function bakeCypress(pal: BiomePalettes.BiomePalette, stageId: string, variant: number): BakedPropArt
	if pal.id == "library" or pal.id == "stage_03" or pal.id == "chapel" then
		return bakeTree(pal, stageId, variant)
	end
	local w = if variant == 3 then 38 elseif variant == 2 then 34 else 32
	local h = if variant == 3 then 58 elseif variant == 2 then 50 else 46
	local trunk = newCanvas(w, h)
	local canopy = newCanvas(w, h)
	local cx = math.floor(w * 0.5)
	local trunkTop = math.floor(h * 0.80)

	for y = trunkTop, h do
		local t = (y - trunkTop) / math.max(1, h - trunkTop)
		local hw = 1.6 + t * 1.4
		for x = math.floor(cx - hw), math.floor(cx + hw) do
			local lum = 1 - ((x - (cx - hw)) / math.max(1, hw * 2)) * 0.78
			local idx = math.clamp(math.floor(lum * #pal.trunkRamp) + 1, 1, #pal.trunkRamp)
			local ch = if (x + y) % 2 == 0 then "|" else "#"
			setCell(trunk, x, y, ch, pal.trunkRamp[idx])
		end
	end

	local canopyBot = math.floor(h * 0.85)
	local puffs = {
		{ 0.0, 0.14, 0.24 },
		{ -0.14, 0.28, 0.36 }, { 0.14, 0.31, 0.34 },
		{ -0.18, 0.46, 0.44 }, { 0.16, 0.49, 0.42 }, { 0.0, 0.42, 0.42 },
		{ -0.20, 0.65, 0.46 }, { 0.18, 0.67, 0.44 }, { 0.0, 0.60, 0.48 },
		{ -0.16, 0.80, 0.42 }, { 0.16, 0.82, 0.40 }, { 0.0, 0.78, 0.44 },
	}
	local glyphs = { "#", "%", "@", "&", "*", "+", ":", "," }
	for y = 2, canopyBot do
		local vFrac = y / canopyBot
		local envW = (w * 0.44) * math.sin(math.clamp(vFrac * 0.92 + 0.08, 0.08, 0.98) * math.pi) ^ 0.62
		envW = math.max(2.0, envW * (0.85 + 0.15 * math.sin(vFrac * 18 + variant * 2.1)))
		for x = math.floor(cx - envW), math.floor(cx + envW) do
			local nx = (x - cx) / math.max(1, envW)
			local puffBump = 0.0
			for p = 1, #puffs do
				local pf = puffs[p]
				local px = cx + pf[1] * w * 0.55
				local py = pf[2] * canopyBot
				local pr = pf[3] * w * 0.52
				local dx = (x - px) / math.max(1, pr)
				local dy = (y - py) / math.max(1, pr * 1.15)
				local d2 = dx * dx + dy * dy
				if d2 < 1.0 then
					local dome = math.sqrt(1.0 - d2) * (0.65 - dx * 0.35 - dy * 0.25)
					if dome > puffBump then
						puffBump = dome
					end
				end
			end
			local n = hash2(x, y, variant * 19 + 7)
			local lum = math.clamp(0.42 - nx * 0.44 + puffBump * 0.42 + (1.0 - vFrac) * 0.14 + (n - 0.5) * 0.10, 0.02, 0.99)
			local idx = math.clamp(math.floor(lum * #pal.cypressRamp) + 1, 1, #pal.cypressRamp)
			local ch: string
			if lum > 0.72 then
				ch = if n > 0.5 then "@" else "#"
			elseif lum > 0.46 then
				ch = if n > 0.5 then "%" else "&"
			elseif lum > 0.24 then
				ch = if n > 0.5 then "*" else ":"
			else
				ch = glyphs[math.clamp(math.floor(n * #glyphs) + 1, 1, #glyphs)]
			end
			setCell(canopy, x, y, ch, pal.cypressRamp[idx])
		end
	end

	return { base = canvasToRichText(trunk), canopy = canvasToRichText(canopy), emissive = nil }
end

local function bakeAngelStatue(pal: BiomePalettes.BiomePalette): BakedPropArt
	local w, h = 48, 54
	local base = newCanvas(w, h)
	local cx = 24
	local sr = pal.statueRamp

	for y = 5, 36 do
		local t = (y - 5) / 31
		local wingSpan: number
		if t < 0.22 then
			wingSpan = 4.5 + (t / 0.22) ^ 0.75 * 13.0
		else
			wingSpan = 17.5 * (1.0 - ((t - 0.22) / 0.78) ^ 1.15 * 0.62)
		end
		local innerW = 3.8 + t * 2.0
		for side = -1, 1, 2 do
			local x1 = math.floor(cx + side * innerW)
			local x2 = math.floor(cx + side * wingSpan)
			local lo, hi = math.min(x1, x2), math.max(x1, x2)
			for x = lo, hi do
				local u = (math.abs(x - cx) - innerW) / math.max(1, wingSpan - innerW)
				if t > 0.35 and u > 0.72 and ((y % 3) == 0) then
					continue
				end
				local feather = ((y + math.floor(math.abs(x - cx) * 0.7)) % 3 == 0)
				local lum = math.clamp(0.76 - (if side > 0 then 0.32 else 0.0) - t * 0.34 + (if feather then 0.14 else -0.06), 0.04, 0.99)
				local idx = math.clamp(math.floor(lum * #sr) + 1, 1, #sr)
				local ch = if feather then (if side < 0 then "/" else "\\") elseif lum > 0.62 then "#" elseif lum > 0.38 then "=" else ":"
				setCell(base, x, y, ch, sr[idx])
			end
		end
	end

	for y = 8, 15 do
		local hw = if y <= 10 then 2.6 elseif y <= 13 then 3.4 else 2.8
		for x = math.floor(cx - hw), math.floor(cx + hw) do
			local lum = math.clamp(0.86 - ((x - (cx - hw)) / math.max(1, hw * 2)) * 0.55, 0.1, 0.99)
			local idx = math.clamp(math.floor(lum * #sr) + 1, 1, #sr)
			setCell(base, x, y, if lum > 0.62 then "@" else "#", sr[idx])
		end
	end
	for y = 16, 40 do
		local t = (y - 16) / 24
		local hw = 4.2 + t * 3.8
		for x = math.floor(cx - hw), math.floor(cx + hw) do
			local nx = (x - cx) / math.max(1, hw)
			local fold = math.sin(nx * 6.5) * 0.18
			local lum = math.clamp(0.76 - nx * 0.34 - t * 0.16 + fold, 0.06, 0.99)
			local idx = math.clamp(math.floor(lum * #sr) + 1, 1, #sr)
			local ch = if math.abs(fold) > 0.11 then "|" elseif lum > 0.66 then "#" elseif lum > 0.40 then "%" else ":"
			setCell(base, x, y, ch, sr[idx])
		end
	end

	local tiers = {
		{ y1 = 41, y2 = 44, hw = 10 },
		{ y1 = 45, y2 = 49, hw = 15 },
		{ y1 = 50, y2 = 53, hw = 20 },
	}
	for _, tr in ipairs(tiers) do
		for y = tr.y1, tr.y2 do
			local isTopEdge = (y == tr.y1)
			for x = cx - tr.hw, cx + tr.hw do
				local nx = (x - cx) / tr.hw
				local lum = math.clamp((if isTopEdge then 0.92 else 0.58) - nx * 0.24 - ((y - tr.y1) / 4) * 0.20, 0.08, 0.99)
				local idx = math.clamp(math.floor(lum * #sr) + 1, 1, #sr)
				local ch = if isTopEdge then "=" elseif (x % 5 == 0) then "|" elseif (y % 2 == 0) then "-" else "#"
				setCell(base, x, y, ch, sr[idx])
			end
		end
	end

	return { base = canvasToRichText(base), canopy = nil, emissive = nil }
end

local function bakeWardenStatue(pal: BiomePalettes.BiomePalette): BakedPropArt
	local w, h = 46, 52
	local base = newCanvas(w, h)
	local cx = 24
	local sr = pal.statueRamp

	local sx = cx - 8
	setCell(base, sx, 6, "+", sr[#sr])
	setCell(base, sx - 1, 7, "/", sr[#sr]); setCell(base, sx, 7, "O", sr[#sr]); setCell(base, sx + 1, 7, "\\", sr[#sr - 1])
	setCell(base, sx, 8, "+", sr[#sr - 1])
	for y = 9, 39 do
		setCell(base, sx, y, "|", sr[if y % 3 == 0 then #sr else #sr - 1])
	end

	for y = 7, 15 do
		local hw = if y <= 9 then 2.4 elseif y <= 13 then 3.8 else 4.6
		for x = math.floor(cx - hw), math.floor(cx + hw) do
			local nx = (x - cx) / math.max(1, hw)
			local isFaceVoid = (y >= 10 and y <= 13 and math.abs(x - cx) <= 1.4)
			if isFaceVoid then
				setCell(base, x, y, ":", sr[1])
			else
				local lum = math.clamp(0.84 - nx * 0.42, 0.10, 0.99)
				local idx = math.clamp(math.floor(lum * #sr) + 1, 1, #sr)
				setCell(base, x, y, if lum > 0.65 then "@" else "#", sr[idx])
			end
		end
	end

	for y = 16, 39 do
		local t = (y - 16) / 23
		local hw = 6.2 + t * 2.2
		for x = math.floor(cx - hw), math.floor(cx + hw) do
			local nx = (x - cx) / math.max(1, hw)
			local fold = math.sin(nx * 5.2 + t * 1.6) * 0.20
			local lum = math.clamp(0.74 - nx * 0.36 - t * 0.14 + fold, 0.06, 0.99)
			local idx = math.clamp(math.floor(lum * #sr) + 1, 1, #sr)
			local ch = if math.abs(fold) > 0.12 then "|" elseif lum > 0.62 then "#" elseif lum > 0.38 then "=" else ":"
			setCell(base, x, y, ch, sr[idx])
		end
	end

	local tiers = {
		{ y1 = 40, y2 = 43, hw = 10 },
		{ y1 = 44, y2 = 47, hw = 14 },
		{ y1 = 48, y2 = 51, hw = 19 },
	}
	for _, tr in ipairs(tiers) do
		for y = tr.y1, tr.y2 do
			local isTopEdge = (y == tr.y1)
			for x = cx - tr.hw, cx + tr.hw do
				local nx = (x - cx) / tr.hw
				local lum = math.clamp((if isTopEdge then 0.92 else 0.56) - nx * 0.24 - ((y - tr.y1) / 4) * 0.18, 0.08, 0.99)
				local idx = math.clamp(math.floor(lum * #sr) + 1, 1, #sr)
				local ch = if isTopEdge then "=" elseif (x % 5 == 0) then "|" elseif (y % 2 == 0) then "-" else "#"
				setCell(base, x, y, ch, sr[idx])
			end
		end
	end

	return { base = canvasToRichText(base), canopy = nil, emissive = nil }
end

bakeTree = function(pal: BiomePalettes.BiomePalette, stageId: string, variant: number): BakedPropArt
	if pal.id == "library" then
		local w, h = 36, 36
		local trunk = newCanvas(w, h)
		local canopy = newCanvas(w, h)
		local emis = newCanvas(w, h)
		paintMasonryRect(trunk, pal, 5, 29, 31, 35)
		fillRect(canopy, 4, 2, 32, 30, function(x, y)
			local isFrame = (x <= 5 or x >= 31 or y <= 3 or (y % 6) == 0)
			if isFrame then
				return (if y <= 3 or (y % 6) == 0 then "=" else "|"), pal.woodRamp[if x <= 6 or y <= 3 then 4 else 2]
			else
				local b = hash2(x, math.floor(y / 6), 11 + variant)
				local col = if b > 0.72 then (pal.carpetTrimHex or "#E8BC66") elseif b > 0.40 then (if pal.carpetRamp then pal.carpetRamp[3] else pal.woodRamp[3]) else pal.masonryRamp[3]
				return (if (x % 2 == 0) then "|" else "#"), col
			end
		end)
		-- Warm gold candle sconces crowning the gothic archive shelf
		setCell(emis, 9, 2, "*", pal.brazierCoreHex)
		setCell(emis, 18, 2, "+", pal.windowGlowHex)
		setCell(emis, 27, 2, "*", pal.brazierCoreHex)
		return { base = canvasToRichText(trunk), canopy = canvasToRichText(canopy), emissive = canvasToRichText(emis) }
	elseif pal.id == "chapel" then
		-- Charred Obsidian Gothic Cathedral Spire / Ruined Ashen Monolith (ZERO forest pine trees!)
		local w, h = 36, 46
		local trunk = newCanvas(w, h)
		local canopy = newCanvas(w, h)
		local emis = newCanvas(w, h)
		local cx = 18
		paintMasonryRect(trunk, pal, 9, 34, 27, 45)
		for y = 2, 35 do
			local t = (y - 2) / 33
			local hw = if y < 12 then (1.0 + (y - 2) * 0.45) else (5.5 + t * 3.8)
			local crack = math.sin(y * 0.55 + variant * 1.7) * 0.9
			for x = math.floor(cx - hw), math.floor(cx + hw) do
				local nx = (x - cx) / math.max(1, hw)
				local isEdge = (x == math.floor(cx - hw)) or (x == math.floor(cx + hw))
				local isRib = (y == 12 or y == 22 or y == 32)
				local lum = math.clamp(0.76 - nx * 0.36 - t * 0.24, 0.05, 0.98)
				local idx = math.clamp(math.floor(lum * #pal.cliffRamp) + 1, 1, #pal.cliffRamp)
				local ch = if y <= 4 then "^" elseif isEdge then (if nx < 0 then "/" else "\\") elseif isRib then "=" elseif hash2(x, y, variant * 13) > 0.52 then "#" else ":"
				setCell(canopy, x, y, ch, pal.cliffRamp[idx])
				if math.abs((x - cx) - crack) < 0.85 and y >= 9 and y <= 33 and (y % 2 == 0) then
					setCell(emis, x, y, if y % 4 == 0 then "*" else "|", if y % 4 == 0 then pal.brazierCoreHex else pal.brazierHaloHex)
				end
			end
		end
		setCell(emis, cx, 2, "*", pal.beaconEmissiveHex)
		return { base = canvasToRichText(trunk), canopy = canvasToRichText(canopy), emissive = canvasToRichText(emis) }
	elseif pal.id == "stage_03" then
		local w, h = 34, 38
		local trunk = newCanvas(w, h)
		local canopy = newCanvas(w, h)
		local emis = newCanvas(w, h)
		paintMasonryRect(trunk, pal, 11, 28, 23, 37)
		fillRect(canopy, 8, 3, 26, 29, function(x, y)
			local edge = (x == 8 or x == 26 or y == 3 or y == 29)
			if edge then
				return (if y == 3 or y == 29 then "=" else "|"), pal.treeRamp[5]
			end
			local lum = 1 - ((x - 8) / 18) * 0.65
			local idx = math.clamp(math.floor(lum * 4) + 1, 1, 4)
			return (if (y % 3 == 0) then "=" elseif (x % 2 == 0) then "#" else ":"), pal.treeRamp[idx]
		end)
		for y = 6, 26, 4 do
			for x = 14, 20 do
				setCell(emis, x, y, if x == 17 then "+" else "=", if x == 17 then pal.brazierCoreHex else pal.brazierHaloHex)
			end
		end
		return { base = canvasToRichText(trunk), canopy = canvasToRichText(canopy), emissive = canvasToRichText(emis) }
	end

	local w = if variant == 3 then 46 elseif variant == 2 then 40 else 42
	local h = if variant == 3 then 50 elseif variant == 2 then 42 else 46
	local trunk = newCanvas(w, h)
	local canopy = newCanvas(w, h)
	local cx = math.floor(w * 0.5)
	local trunkTop = math.floor(h * 0.68)

	for y = trunkTop, h do
		local t = (y - trunkTop) / math.max(1, h - trunkTop)
		local hw = 2.0 + t * t * 3.0
		for x = math.floor(cx - hw), math.floor(cx + hw) do
			local lum = 1 - ((x - (cx - hw)) / math.max(1, hw * 2)) * 0.8
			local idx = math.clamp(math.floor(lum * #pal.trunkRamp) + 1, 1, #pal.trunkRamp)
			local ch = if x == math.floor(cx - hw) then "/" elseif x == math.floor(cx + hw) then "\\" elseif (x + y) % 2 == 0 then "|" else "#"
			setCell(trunk, x, y, ch, pal.trunkRamp[idx])
		end
	end

	local tiers = if variant == 3 then 5 else 4
	local canopyBottom = math.floor(h * 0.80)
	local needleGlyphs = { "^", "/", "\\", "*", "#", "%", ":", "'" }
	for tier = 1, tiers do
		local tStart = (tier - 1) / tiers
		local yTop = math.floor(2 + tStart * (canopyBottom - 14))
		local tierH = math.floor((canopyBottom - 4) / tiers) + 6
		local maxHalfW = math.floor((w * 0.44) * (0.34 + 0.66 * (tier / tiers)))

		for dy = 0, tierH do
			local y = yTop + dy
			if y > canopyBottom then break end
			local f = dy / math.max(1, tierH)
			local hw = math.max(1, maxHalfW * (0.14 + 0.86 * (f ^ 0.88)))
			for x = math.floor(cx - hw), math.floor(cx + hw) do
				local nx = (x - cx) / math.max(1, hw)
				local scallop = math.sin(nx * 7.5 + tier * 2.1 + variant) * 0.14
				if f > 0.82 and scallop < -0.05 then
					continue
				end
				local n = hash2(x, y, tier * 13 + variant)
				local lum = math.clamp(0.62 - nx * 0.34 - f * 0.42 + (1 - tStart) * 0.26 + (n - 0.5) * 0.12, 0.02, 0.99)
				local idx = math.clamp(math.floor(lum * #pal.treeRamp) + 1, 1, #pal.treeRamp)
				local ch: string
				if dy == 0 then
					ch = "^"
				elseif f > 0.84 then
					ch = if nx < -0.15 then "/" elseif nx > 0.15 then "\\" else "v"
				elseif lum > 0.72 then
					ch = if n > 0.5 then "^" else "*"
				elseif lum > 0.45 then
					ch = if nx < 0 then "/" elseif nx > 0 then "\\" else "#"
				else
					ch = needleGlyphs[math.clamp(math.floor(n * #needleGlyphs) + 1, 1, #needleGlyphs)]
				end
				setCell(canopy, x, y, ch, pal.treeRamp[idx])
			end
		end
	end

	return { base = canvasToRichText(trunk), canopy = canvasToRichText(canopy), emissive = nil }
end

local function bakeBoulder(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 4)
	local w, h = 44, 26
	local base = newCanvas(w, h)
	local cx, cy = 22, 14
	local cr = pal.cliffRamp
	local mossHex = pal.treeRamp[4]
	local lunarHex = pal.roofHatchHex

	for y = 2, h - 1 do
		for x = 2, w - 1 do
			local nx = (x - cx) / (if v == 1 then 18.0 elseif v == 2 then 19.5 elseif v == 3 then 20.0 else 16.5)
			local ny = (y - cy) / (if v == 3 then 7.2 else 9.8)
			local ridge: number
			if v == 1 then
				-- Angular layered boulder monolith
				ridge = math.sin(nx * 3.4 + 0.5) * 0.14 + math.cos(nx * 6.8) * 0.06
			elseif v == 2 then
				-- Cleft twin boulder formation
				ridge = -math.abs(nx) * 0.25 + math.cos(nx * 5.2) * 0.18
			elseif v == 3 then
				-- Broad flat mossy slab stone
				ridge = math.sin(nx * 2.4) * 0.07
			else
				-- Steep horned crag boulder
				ridge = -nx * 0.24 + math.sin(nx * 4.8 + 1.1) * 0.16
			end
			local d = nx * nx + (ny - ridge) * (ny - ridge)
			if d <= 1.0 and y <= h - 2 then
				local fissure = ((x + math.floor(y * 0.6) + v * 3) % 9 == 0) and (d < 0.72)
				local isTopLeftRim = (nx < 0.18 and ny < -0.25 and d > 0.68)
				local isMossCap = (ny < -0.45 + ridge and nx > -0.65 and nx < 0.55 and hash2(x, y, v * 17) > 0.34)
				if isTopLeftRim then
					setCell(base, x, y, if ny < -0.5 then "=" else "/", lunarHex)
				elseif isMossCap then
					setCell(base, x, y, if hash2(x, y, 29) > 0.5 then "," else "~", mossHex)
				elseif d > 0.85 then
					setCell(base, x, y, if ny < 0 then "_" else ":", pal.stoneBorderHex)
				elseif fissure then
					setCell(base, x, y, if v % 2 == 0 then "/" else "|", pal.stoneBorderHex)
				else
					local lum = math.clamp(0.68 - ny * 0.46 - nx * 0.26 + (1 - d) * 0.18, 0.04, 0.98)
					local n = hash2(x, y, 41 + v * 7)
					local idx = math.clamp(math.floor(lum * #cr) + 1, 1, #cr)
					local ch: string
					if lum > 0.78 then
						ch = if n > 0.5 then "@" else "#"
					elseif lum > 0.55 then
						ch = if n > 0.5 then "%" else "="
					elseif lum > 0.34 then
						ch = if n > 0.5 then ":" else "-"
					else
						ch = "."
					end
					setCell(base, x, y, ch, cr[idx])
				end
			end
		end
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = nil }
end

local function bakeCliff(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 58, 30
	local base = newCanvas(w, h)
	local cr = pal.cliffRamp
	local mossHex = pal.treeRamp[4]
	for x = 2, w - 1 do
		local u = x / w
		local topH: number
		if v == 1 then
			topH = math.floor(4 + math.sin(x * 0.22) * 2.6 + math.cos(x * 0.53) * 1.4)
		elseif v == 2 then
			topH = math.floor(3 + math.abs(u - 0.5) * 8 + math.sin(x * 0.35) * 1.8)
		else
			topH = math.floor(4 + (1 - u) * 3.5 + math.sin(x * 0.28 + 1.2) * 2.4)
		end
		for y = topH, h - 1 do
			local vf = (y - topH) / math.max(1, h - topH)
			local n = hash2(x, y, 53 + v * 11)
			local fissure = ((x + math.floor(math.sin(y * 0.4) * 2) + v * 2) % 7) == 0
			local lum = math.clamp(0.88 - vf * 0.68 - u * 0.16 - (if fissure then 0.32 else 0), 0.04, 0.99)
			local idx = math.clamp(math.floor(lum * #cr) + 1, 1, #cr)
			if y == topH and u < 0.65 then
				setCell(base, x, y, if n > 0.4 then "=" else "^", pal.roofHatchHex)
			elseif y == topH + 1 and n > 0.55 then
				setCell(base, x, y, ",", mossHex)
			else
				local ch: string
				if y <= topH + 2 then
					ch = if n > 0.5 then "@" else "#"
				elseif y <= topH + 5 then
					ch = if n > 0.5 then "%" else "="
				elseif fissure then
					ch = "|"
				else
					ch = if n > 0.6 then "|" elseif n > 0.3 then "/" else ":"
				end
				setCell(base, x, y, ch, cr[idx])
			end
		end
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = nil }
end

local function bakeBrazier(pal: BiomePalettes.BiomePalette): BakedPropArt
	local w, h = 24, 28
	local base = newCanvas(w, h)
	local cx = 12
	for y = 12, 27 do
		local hw = if y <= 14 then (7 - (y - 12)) elseif y <= 23 then 3.2 else (4 + (y - 23) * 1.4)
		for x = math.floor(cx - hw), math.floor(cx + hw) do
			local lum = 1 - ((x - (cx - hw)) / math.max(1, hw * 2)) * 0.72
			local idx = math.clamp(math.floor(lum * 4) + 1, 1, 4)
			local ch = if y == 12 or y == 27 then "=" elseif y <= 14 then "#" elseif x == math.floor(cx - hw) then "/" elseif x == math.floor(cx + hw) then "\\" else "|"
			setCell(base, x, y, ch, pal.masonryRamp[idx])
		end
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = "" }
end

local function bakeStall(pal: BiomePalettes.BiomePalette, extraColor: string?): BakedPropArt
	local w, h = 44, 30
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local clothDark = "#5E1F2A"
	local clothBright = "#B03B4C"
	if extraColor == "slate" then
		clothDark = "#243A54"
		clothBright = "#527DA8"
	elseif extraColor == "ochre" then
		clothDark = "#6A4C20"
		clothBright = "#CFA048"
	end

	for y = 3, 14 do
		local t = (y - 3) / 11
		local lx = math.floor(8 - t * 6)
		local rx = math.floor(36 + t * 6)
		for x = lx, rx do
			local stripe = (math.floor((x - lx) / 4) % 2) == 0
			local col = if y == 14 then pal.woodRamp[4] elseif stripe then clothBright else clothDark
			local ch = if y == 14 then "=" elseif stripe then "/" else "#"
			setCell(base, x, y, ch, col)
		end
	end
	for y = 15, 28 do
		setCell(base, 6, y, "|", pal.woodRamp[3]); setCell(base, 7, y, "#", pal.woodRamp[2])
		setCell(base, 37, y, "#", pal.woodRamp[2]); setCell(base, 38, y, "|", pal.woodRamp[1])
	end
	fillRect(base, 6, 21, 38, 28, function(x, y)
		local ch = if y == 21 then "=" elseif (x % 4 == 0) then "|" else "#"
		return ch, pal.woodRamp[if y == 21 then 4 elseif y < 25 then 3 else 2]
	end)
	setCell(emis, 22, 16, "*", pal.brazierCoreHex)
	setCell(emis, 21, 17, "(", pal.windowGlowHex); setCell(emis, 22, 17, "#", pal.brazierCoreHex); setCell(emis, 23, 17, ")", pal.windowGlowHex)
	return { base = canvasToRichText(base), canopy = nil, emissive = canvasToRichText(emis) }
end

local function bakeKiln(pal: BiomePalettes.BiomePalette): BakedPropArt
	local w, h = 36, 32
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local cx = 18
	paintMasonryRect(base, pal, 14, 3, 22, 10)
	for y = 9, 30 do
		local hw = if y < 18 then 4 + math.sqrt((y - 9) / 9) * 10 else 14
		for x = math.floor(cx - hw), math.floor(cx + hw) do
			local lum = 1 - ((x - (cx - hw)) / math.max(1, hw * 2)) * 0.75
			local idx = math.clamp(math.floor(lum * 4) + 1, 1, 4)
			local ch = if y % 3 == 0 then "-" elseif (x + y) % 2 == 0 then "#" else "="
			setCell(base, x, y, ch, pal.masonryRamp[idx])
		end
	end
	carvePointedArch(base, emis, pal, cx, 20, 30, 4.5, pal.brazierHaloHex, pal.masonryRamp[4])
	setCell(emis, cx, 1, "*", pal.brazierHaloHex)
	setCell(emis, cx + 1, 2, "'", pal.brazierCoreHex)
	return { base = canvasToRichText(base), canopy = nil, emissive = canvasToRichText(emis) }
end

local function bakeBeaconTower(pal: BiomePalettes.BiomePalette): BakedPropArt
	local w, h = 42, 54
	local base = newCanvas(w, h)
	local cx = 21
	paintMasonryRect(base, pal, 12, 12, 30, 16)
	for y = 16, 52 do
		local t = (y - 16) / 36
		local hw = 7.5 + t * 5.5
		for x = math.floor(cx - hw), math.floor(cx + hw) do
			local lum = 1 - ((x - (cx - hw)) / math.max(1, hw * 2)) * 0.72
			local isMortar = (y % 4 == 0)
			local idx = math.clamp(math.floor(lum * 4) + 1, 1, 4)
			local ch = if isMortar then "-" elseif x <= math.floor(cx - hw) + 1 then "|" else "#"
			setCell(base, x, y, ch, pal.masonryRamp[if isMortar then 1 else idx])
		end
	end
	for _, sy in ipairs({ 22, 33, 44 }) do
		for y = sy, sy + 4 do
			setCell(base, cx, y, "|", pal.roofDarkHex)
		end
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = "" }
end

local function bakeWatermill(pal: BiomePalettes.BiomePalette): BakedPropArt
	local w, h = 50, 38
	local base = newCanvas(w, h)
	paintGothicRoofSlope(base, pal, 30, 3, 17, 1, 17, 0)
	paintMasonryRect(base, pal, 15, 18, 45, 36)
	carvePointedArch(base, nil, pal, 30, 23, 36, 3.5, nil, pal.masonryRamp[4])
	local wcx, wcy = 9, 27
	for y = 19, 35 do
		for x = 2, 16 do
			local d = math.sqrt((x - wcx) ^ 2 + (y - wcy) ^ 2)
			if d <= 7.2 and d >= 5.2 then
				setCell(base, x, y, "#", pal.woodRamp[4])
			elseif d < 5.2 and (math.abs(x - wcx) <= 0.6 or math.abs(y - wcy) <= 0.6) then
				setCell(base, x, y, "+", pal.woodRamp[3])
			end
		end
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = nil }
end

local function bakeObservatory(pal: BiomePalettes.BiomePalette): BakedPropArt
	local w, h = 48, 42
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local cx = 24
	for y = 2, 16 do
		for x = 12, 36 do
			local d = math.sqrt(((x - cx) / 10.5) ^ 2 + ((y - 9) / 6.5) ^ 2)
			if math.abs(d - 1.0) < 0.16 or (d < 0.95 and (math.abs(x - cx) <= 0.8 or math.abs(y - 9) <= 0.6)) then
				setCell(base, x, y, "=", pal.windowGlowHex)
				setCell(emis, x, y, if d < 0.3 then "*" else "=", pal.beaconEmissiveHex)
			end
		end
	end
	paintGothicRoofSlope(base, pal, cx, 14, 24, 9, 19, 0)
	paintMasonryRect(base, pal, 9, 25, 39, 40)
	carvePointedArch(base, emis, pal, cx, 28, 40, 3.5, pal.windowGlowHex, pal.masonryRamp[4])
	return { base = canvasToRichText(base), canopy = nil, emissive = canvasToRichText(emis) }
end

local function bakeDesk(pal: BiomePalettes.BiomePalette): BakedPropArt
	local w, h = 28, 18
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	fillRect(base, 4, 5, 24, 10, function(x, y)
		if y >= 6 and y <= 8 and x >= 8 and x <= 18 then
			return "=", pal.roofHatchHex
		end
		return "#", pal.woodRamp[if y == 5 then 4 else 2]
	end)
	for y = 11, 17 do
		setCell(base, 6, y, "|", pal.woodRamp[3]); setCell(base, 7, y, "#", pal.woodRamp[2])
		setCell(base, 21, y, "#", pal.woodRamp[2]); setCell(base, 22, y, "|", pal.woodRamp[1])
	end
	setCell(emis, 21, 3, "*", pal.brazierCoreHex)
	setCell(emis, 20, 4, "(", pal.windowGlowHex); setCell(emis, 21, 4, "#", pal.brazierCoreHex); setCell(emis, 22, 4, ")", pal.windowGlowHex)
	return { base = canvasToRichText(base), canopy = nil, emissive = canvasToRichText(emis) }
end

local function bakeFence(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 2)
	local w, h = 44, 15
	local base = newCanvas(w, h)
	for x = 2, 42 do
		local brokenGap = (v == 2 and x >= 19 and x <= 25)
		if (x % 5) == 2 and not brokenGap then
			setCell(base, x, 2, "^", pal.roofHatchHex)
			for y = 3, 13 do setCell(base, x, y, "|", pal.masonryRamp[if y <= 5 then 4 else 3]) end
		elseif x <= 4 or x >= 40 then
			for y = 2, 13 do setCell(base, x, y, "#", pal.masonryRamp[if x <= 4 then 4 else 2]) end
			setCell(base, if x <= 4 then 3 else 41, 1, "+", pal.roofHatchHex)
		end
		if not brokenGap then
			setCell(base, x, 5, "=", pal.masonryRamp[3])
			setCell(base, x, 11, "=", pal.masonryRamp[2])
			if (x % 5) == 4 then setCell(base, x, 8, "o", pal.masonryRamp[3]) end
		end
		setCell(base, x, 13, "=", pal.masonryRamp[4])
		setCell(base, x, 14, "-", pal.masonryRamp[1])
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = nil }
end

local function bakeHearth(pal: BiomePalettes.BiomePalette): BakedPropArt
	local w, h = 30, 26
	local base = newCanvas(w, h)
	local cx = 15
	paintGothicRoofSlope(base, pal, cx, 2, 11, 1, 12, 0)
	paintMasonryRect(base, pal, 5, 12, 25, 25)
	carvePointedArch(base, nil, pal, cx, 14, 25, 4.5, nil, pal.masonryRamp[4])
	return { base = canvasToRichText(base), canopy = nil, emissive = "" }
end

local function bakeBridge(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	-- European Dark-Gothic Bridge Deck ASCII Art (Layer 1.0, oriented cleanly North-South across river!)
	-- variant == 1 -> StoneArch (staggered light-graphite stone slabs, horizontal =/-/_/# hatching, moss cracks, lunar top-left rim)
	-- variant == 2 -> IronTimber (iron-bound weathered forest oak planks, forged iron brackets/rivets, stone shore abutments)
	local isTimber = (variant == 2)
	local w, h = 34, 34
	local base = newCanvas(w, h)
	local stoneDark = pal.stoneRamp[1] or "#3B4350"
	local stoneMid = pal.stoneRamp[2] or "#4A5463"
	local stoneHi = pal.stoneRamp[3] or "#5A6577"
	local stoneRim = pal.stoneRamp[4] or "#8EA0B8"
	local mossCol = pal.grassRamp[4] or "#3A6048"
	local woodDark = pal.woodRamp[1] or "#443023"
	local woodMid = pal.woodRamp[2] or "#624634"
	local woodHi = pal.woodRamp[3] or "#846048"
	local ironCol = pal.masonryRamp[3] or "#6E809A"
	local ironHi = pal.masonryRamp[4] or "#96AAC4"

	if not isTimber then
		-- StoneArch: staggered gothic stone flagstone courses with horizontal hatching & moss crevices
		for y = 1, h do
			local course = math.floor((y - 1) / 3)
			local rowInCourse = (y - 1) % 3
			local stagger = (course % 2) * 4
			for x = 1, w do
				if x <= 2 or x >= w - 1 then
					-- Carved stone parapet curb border (left edge catches top-left moonlight rim!)
					local ch = if (y % 3 == 0) then "#" else "|"
					local col = if x <= 2 then stoneRim else stoneHi
					setCell(base, x, y, ch, col)
				elseif rowInCourse == 0 then
					-- Horizontal mortar seam with occasional creeping moss
					local mHash = hash2(x, y, 41)
					if mHash > 0.86 then
						setCell(base, x, y, ",", mossCol)
					else
						setCell(base, x, y, "_", stoneDark)
					end
				else
					local slabMod = (x + stagger) % 8
					if slabMod == 0 then
						setCell(base, x, y, ":", stoneDark)
					else
						local sh = hash2(x, y, 19)
						local ch = if rowInCourse == 1 then (if sh > 0.65 then "=" elseif sh > 0.30 then "-" else "#") else (if sh > 0.55 then "-" elseif sh > 0.25 then "=" else "_")
						local col: string
						if slabMod == 1 and rowInCourse == 1 then
							-- Top-left stone bevel catches cool lunar rim light
							col = stoneRim
						elseif (x + course) % 5 == 0 then
							col = stoneHi
						elseif sh > 0.45 then
							col = stoneMid
						else
							col = stoneHi
						end
						setCell(base, x, y, ch, col)
					end
				end
			end
		end
	else
		-- IronTimber: stone shore abutments at ends (y <= 3 or y >= h - 2) + weathered oak planks with forged iron straps!
		for y = 1, h do
			local isAbutment = (y <= 3 or y >= h - 2)
			for x = 1, w do
				if isAbutment then
					local ch = if (x % 4 == 0) then "#" elseif (y % 2 == 0) then "=" else "-"
					local col = if x <= 4 then stoneRim else stoneHi
					setCell(base, x, y, ch, col)
				elseif x <= 2 or x >= w - 1 then
					-- Forged iron & rope side border
					local ch = if (y % 4 == 0) then "#" else "|"
					setCell(base, x, y, ch, if x <= 2 then ironHi else ironCol)
				elseif x == 6 or x == w - 5 then
					-- Longitudinal iron binding straps + rivets holding planks
					local isRivet = (y % 3 == 1)
					setCell(base, x, y, if isRivet then "+" else "#", if isRivet then ironHi else ironCol)
				elseif y % 3 == 0 then
					-- Subtle dark seam between horizontal timber planks
					local sh = hash2(x, y, 73)
					setCell(base, x, y, if sh > 0.78 then "." else "_", woodDark)
				else
					-- Horizontal weathered oak planks with wood grain hatching
					local sh = hash2(x, y, 27)
					local ch = if sh > 0.62 then "=" elseif sh > 0.24 then "-" else "_"
					local col = if (y % 3 == 1 and x < 14) then woodHi elseif sh > 0.42 then woodMid else woodDark
					setCell(base, x, y, ch, col)
				end
			end
		end
	end

	return { base = canvasToRichText(base), canopy = nil, emissive = nil }
end

local function bakeReeds(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 34, 15
	local base = newCanvas(w, h)
	local stalks = if v == 1
		then { 4, 7, 10, 13, 16, 19, 22, 26, 29 }
		elseif v == 2 then { 3, 6, 9, 12, 15, 18, 21, 24, 27, 30 }
		else { 5, 8, 12, 15, 18, 22, 25, 28 }
	for i, sx in ipairs(stalks) do
		local lean = if v == 3 then 1 elseif i % 3 == 0 then -1 elseif i % 3 == 1 then 1 else 0
		local topY = 2 + ((i + v) % 4)
		local hasCattail = (v == 2 and (i % 3 == 0))
		for y = topY, 14 do
			local x = sx + math.floor((14 - y) * lean * 0.28)
			local t = (y - topY) / math.max(1, 14 - topY)
			local col = if t < 0.32 then pal.reedRamp[3] elseif t < 0.72 then pal.reedRamp[2] else pal.reedRamp[1]
			if hasCattail and y >= topY + 1 and y <= topY + 3 then
				setCell(base, x, y, "#", pal.woodRamp[2])
			else
				local ch = if y == topY then "'" elseif lean < 0 then "\\" elseif lean > 0 then "/" else "|"
				setCell(base, x, y, ch, col)
			end
		end
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = nil }
end

-- ============================================================================
-- STAGE 4 NEW EUROPEAN DARK-GOTHIC PROP BAKERS (4 TREE TYPES, GARGOYLES, MICRO-DECOR, 4-STAGE SETS)
-- ============================================================================
local function bakePine(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 44, 52
	local trunk = newCanvas(w, h)
	local canopy = newCanvas(w, h)
	local cx = 22 + (if v == 3 then -2 else 0)
	local tiers = if v == 1 then 6 elseif v == 2 then 5 else 7
	local tr = pal.treeRamp
	local cr = pal.cypressRamp
	local lunarHex = pal.roofHatchHex

	-- Dark ribbed conifer trunk
	for y = 32, h - 1 do
		local hw = if y >= h - 5 then 3 else 2
		for x = cx - hw, cx + hw do
			local col = if x == cx - hw then pal.trunkRamp[3] elseif x <= cx then pal.trunkRamp[2] else pal.trunkRamp[1]
			setCell(trunk, x, y, if x == cx then "|" else "#", col)
		end
	end

	-- Stepped multi-tier ancient spruce/pine boughs (^ / \ A # |) with 45-deg top-left lunar highlights
	setCell(canopy, cx, 2, "^", lunarHex)
	setCell(canopy, cx, 3, "A", lunarHex)
	local topStart = 4
	local botEnd = 42
	for tier = 1, tiers do
		local t0 = (tier - 1) / tiers
		local t1 = tier / tiers
		local yStart = math.floor(topStart + t0 * (botEnd - topStart))
		local yEnd = math.floor(topStart + t1 * (botEnd - topStart)) + 3
		local maxHalfW = math.floor((if v == 2 then 18 else 15) * (0.28 + 0.72 * t1))
		local windShift = if v == 3 then math.floor((1 - t1) * 2.5) else 0
		for y = yStart, math.min(botEnd, yEnd) do
			local lt = (y - yStart) / math.max(1, yEnd - yStart)
			local hw = math.max(1, math.floor(maxHalfW * (0.25 + 0.75 * lt)))
			for x = cx - hw + windShift, cx + hw + windShift do
				local nx = (x - (cx + windShift)) / math.max(1, hw)
				local n = hash2(x, y, v * 31 + tier * 7)
				if lt > 0.82 and math.abs(nx) > 0.65 and n < 0.35 then continue end
				local isLeftEdge = (x <= cx - hw + windShift + 1)
				local isRightEdge = (x >= cx + hw + windShift - 1)
				local lum = math.clamp(0.74 - nx * 0.44 - lt * 0.26 + (1 - t1) * 0.16 + (n - 0.5) * 0.12, 0.04, 0.99)
				local idx = math.clamp(math.floor(lum * #cr) + 1, 1, #cr)
				local ch: string
				if isLeftEdge then
					ch = if lt < 0.5 then "/" else "^"
				elseif isRightEdge then
					ch = if lt < 0.5 then "\\" else "^"
				elseif lum > 0.72 then
					ch = if n > 0.5 then "A" else "^"
				elseif lum > 0.45 then
					ch = if n > 0.5 then "#" else "/"
				else
					ch = if n > 0.5 then "|" else ":"
				end
				local col = if (isLeftEdge and y < botEnd - 6 and n > 0.25) then lunarHex elseif nx < -0.35 then tr[math.min(#tr, idx + 1)] else cr[idx]
				setCell(canopy, x, y, ch, col)
			end
		end
	end
	return { base = canvasToRichText(trunk), canopy = canvasToRichText(canopy), emissive = nil }
end

local function bakeDeadOak(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 48, 48
	local base = newCanvas(w, h)
	local canopy = newCanvas(w, h)
	local cx = 24
	local wr = pal.trunkRamp
	local lunarHex = pal.roofHatchHex
	local lichenHex = pal.reedRamp[2]

	-- Gnarled knotted oak trunk with hollow cavity & buttress roots
	for y = 20, h - 2 do
		local t = (y - 20) / (h - 22)
		local bend = math.floor(math.sin(t * 3.1 + v) * 2.2)
		local hw = math.floor(2.2 + t * t * 4.4)
		for x = cx + bend - hw, cx + bend + hw do
			local isHollow = (v ~= 3 and y >= 31 and y <= 35 and math.abs(x - (cx + bend)) <= 1)
			if isHollow then
				setCell(base, x, y, ".", pal.stoneBorderHex)
			else
				local col = if x == cx + bend - hw then lunarHex elseif x < cx + bend then wr[3] elseif x == cx + bend then wr[2] else wr[1]
				local ch = if x == cx + bend - hw then "(" elseif x == cx + bend + hw then ")" elseif y % 3 == 0 then "#" else "|"
				setCell(base, x, y, ch, col)
			end
		end
	end

	-- Twisted asymmetric bare skeletal branches
	local branches = if v == 1 then {
		{ x0 = cx - 1, y0 = 24, dx = -0.82, dy = -0.78, len = 18 },
		{ x0 = cx + 1, y0 = 22, dx = 0.78, dy = -0.82, len = 17 },
		{ x0 = cx - 2, y0 = 28, dx = -0.95, dy = -0.42, len = 15 },
		{ x0 = cx + 2, y0 = 27, dx = 0.90, dy = -0.45, len = 14 },
		{ x0 = cx, y0 = 21, dx = -0.15, dy = -0.96, len = 16 },
	} elseif v == 2 then {
		{ x0 = cx - 1, y0 = 22, dx = -0.72, dy = -0.85, len = 20 },
		{ x0 = cx + 1, y0 = 25, dx = 0.92, dy = -0.58, len = 18 },
		{ x0 = cx - 3, y0 = 27, dx = -0.98, dy = -0.25, len = 14 },
		{ x0 = cx, y0 = 20, dx = 0.22, dy = -0.94, len = 17 },
	} else {
		{ x0 = cx - 1, y0 = 23, dx = -0.88, dy = -0.68, len = 19 },
		{ x0 = cx + 1, y0 = 21, dx = 0.65, dy = -0.92, len = 19 },
		{ x0 = cx + 2, y0 = 29, dx = 0.95, dy = -0.30, len = 15 },
		{ x0 = cx - 1, y0 = 20, dx = -0.32, dy = -0.90, len = 15 },
	}

	for bi, br in ipairs(branches) do
		for s = 0, br.len do
			local frac = s / br.len
			local wiggle = math.sin(frac * 5.2 + bi + v) * 1.4
			local bx = math.floor(br.x0 + br.dx * s + wiggle)
			local by = math.floor(br.y0 + br.dy * s)
			local ch = if math.abs(br.dx) > 0.75 then (if br.dx < 0 then "\\" else "/") else "|"
			local col = if br.dx < 0 and frac > 0.35 then lunarHex elseif frac < 0.5 then wr[3] else wr[2]
			setCell(canopy, bx, by, ch, col)
			if frac < 0.45 then
				setCell(canopy, bx + 1, by, "#", wr[1])
			end
			-- Secondary twig fork + hanging dry moss tendrils
			if s == math.floor(br.len * 0.55) then
				for ts = 1, 6 do
					local tx = math.floor(bx + (if bi % 2 == 0 then -ts * 0.6 else ts * 0.6))
					local ty = math.floor(by - ts * 0.85)
					setCell(canopy, tx, ty, if bi % 2 == 0 then "\\" else "/", if bi % 2 == 0 then lunarHex else wr[2])
				end
			end
			if s > 5 and (s % 4 == 0) then
				local mossLen = 2 + ((s + bi) % 4)
				for my = 1, mossLen do
					setCell(canopy, bx, by + my, if my == mossLen then "'" else ":", lichenHex)
				end
			end
		end
	end
	return { base = canvasToRichText(base), canopy = canvasToRichText(canopy), emissive = nil }
end

local function bakeWeepingWillow(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 50, 48
	local trunk = newCanvas(w, h)
	local canopy = newCanvas(w, h)
	local cx = 25
	local lean = if v == 2 then 3 elseif v == 3 then -2 else 0
	local tr = pal.treeRamp
	local rr = pal.reedRamp
	local lunarHex = pal.roofHatchHex

	-- Thick leaning lakeside willow trunk
	for y = 22, h - 2 do
		local t = (y - 22) / (h - 24)
		local ox = math.floor((1 - t) * lean)
		local hw = math.floor(2.0 + t * t * 3.2)
		for x = cx + ox - hw, cx + ox + hw do
			local col = if x == cx + ox - hw then pal.trunkRamp[3] elseif x <= cx + ox then pal.trunkRamp[2] else pal.trunkRamp[1]
			setCell(trunk, x, y, if x == cx + ox then "|" else "#", col)
		end
	end

	-- Broad domed weeping crown + long hanging vertical curtain tendrils!
	local crownCx = cx + lean
	local crownCy = 15
	for y = 4, 24 do
		for x = 4, w - 3 do
			local nx = (x - crownCx) / (if v == 1 then 19.5 else 17.5)
			local ny = (y - crownCy) / 10.5
			if nx * nx + ny * ny <= 1.0 then
				local n = hash2(x, y, v * 19)
				local lum = math.clamp(0.76 - nx * 0.40 - ny * 0.32 + (n - 0.5) * 0.14, 0.05, 0.99)
				local idx = math.clamp(math.floor(lum * #tr) + 1, 1, #tr)
				local isRim = (nx < -0.25 and ny < -0.25 and nx * nx + ny * ny > 0.65)
				local ch = if isRim then "~" elseif lum > 0.68 then "@" elseif lum > 0.42 then "%" else ":"
				setCell(canopy, x, y, ch, if isRim then lunarHex else tr[idx])
			end
		end
	end
	-- Long cascading willow tendrils draping down to the water!
	for x = 6, w - 5, 2 do
		local distX = math.abs(x - crownCx) / 19.0
		if distX <= 0.98 then
			local startY = math.floor(16 + distX * distX * 6)
			local drop = math.floor(14 + (1 - distX * 0.5) * 11 + hash2(x, 3, v * 23) * 6)
			for y = startY, math.min(h - 3, startY + drop) do
				local frac = (y - startY) / math.max(1, drop)
				local ch = if frac > 0.85 then "'" elseif frac > 0.5 then ":" else "|"
				local col = if x < crownCx - 4 and frac < 0.35 then tr[#tr] elseif frac > 0.6 then rr[3] else tr[3]
				setCell(canopy, x, y, ch, col)
			end
		end
	end
	return { base = canvasToRichText(trunk), canopy = canvasToRichText(canopy), emissive = nil }
end

local function bakeStumpLog(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 34, 18
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local wr = pal.trunkRamp
	local mossHex = pal.treeRamp[4]
	local lunarHex = pal.roofHatchHex

	if v == 2 then
		-- Variant 2: Fallen hollow mossy log with tiny mushrooms
		for x = 5, 29 do
			for y = 9, 15 do
				local isEnd = (x <= 7 or x >= 27)
				local isHollow = (x <= 6 and y >= 11 and y <= 13)
				if isHollow then
					setCell(base, x, y, "o", pal.stoneBorderHex)
				elseif y == 9 and hash2(x, y, 41) > 0.42 then
					setCell(base, x, y, "~", mossHex)
				else
					local col = if y == 9 and x < 18 then lunarHex elseif y <= 11 then wr[3] elseif y <= 13 then wr[2] else wr[1]
					local ch = if isEnd then "(" elseif y % 2 == 0 then "=" else "#"
					setCell(base, x, y, ch, col)
				end
			end
		end
		-- Tiny glowing forest mushrooms on log
		setCell(base, 14, 7, "^", lunarHex); setCell(base, 14, 8, "|", pal.masonryRamp[3]); setCell(emis, 14, 7, "*", "#8CE8D6")
		setCell(base, 16, 8, "^", lunarHex); setCell(emis, 16, 8, ".", "#8CE8D6")
		setCell(base, 22, 8, ",", pal.tallGrassRamp[3]); setCell(base, 23, 8, "/", pal.tallGrassRamp[4])
	else
		-- Variants 1 & 3: Jagged mossy cut stump with sprawling roots & fungi
		local cx = 17
		for y = 7, 15 do
			local hw = 4.5 + ((y - 7) / 8) ^ 2 * 5.5
			for x = math.floor(cx - hw), math.floor(cx + hw) do
				if y == 7 then
					local ch = if (x + v) % 3 == 0 then "^" else "="
					setCell(base, x, y, ch, if x < cx then lunarHex else wr[3])
				else
					local col = if x == math.floor(cx - hw) then lunarHex elseif x <= cx then wr[3] else wr[1]
					setCell(base, x, y, if x % 3 == 0 then "|" else "#", col)
				end
			end
		end
		setCell(base, cx - 5, 13, "^", lunarHex); setCell(base, cx - 5, 14, "|", pal.masonryRamp[3]); setCell(emis, cx - 5, 13, "*", "#8CE8D6")
		setCell(base, cx + 4, 12, ",", mossHex); setCell(base, cx + 5, 13, "~", mossHex)
		setCell(base, cx - 7, 15, "/", pal.tallGrassRamp[3]); setCell(base, cx + 7, 15, "\\", pal.tallGrassRamp[2])
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = canvasToRichText(emis) }
end

local function bakeGargoyleStatue(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 36, 40
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local cx = 18
	local sr = pal.statueRamp
	local lunarHex = pal.roofHatchHex

	-- Bat-like stone wings flaring behind crouching gargoyle
	for y = 5, 22 do
		local t = (y - 5) / 17
		local span = if t < 0.35 then (5 + t * 32) else (16.2 * (1 - (t - 0.35) * 0.55))
		for side = -1, 1, 2 do
			local x1 = math.floor(cx + side * 3.5)
			local x2 = math.floor(cx + side * span)
			for x = math.min(x1, x2), math.max(x1, x2) do
				local isEdge = (x == x2) or (y == 5)
				local col = if side < 0 and isEdge then lunarHex elseif side < 0 then sr[4] else sr[2]
				local ch = if isEdge then (if side < 0 then "/" else "\\") elseif (x + y) % 3 == 0 then "#" else ":"
				setCell(base, x, y, ch, col)
			end
		end
	end
	-- Horned head + crouching clawed body
	setCell(base, cx - 2, 7, "\\", lunarHex); setCell(base, cx + 2, 7, "/", sr[4])
	for y = 8, 25 do
		local hw = if y <= 12 then 3 elseif y <= 19 then 5 else 4
		for x = cx - hw, cx + hw do
			local col = if x == cx - hw then lunarHex elseif x <= cx then sr[4] else sr[2]
			setCell(base, x, y, if y <= 12 then "@" elseif (x + y) % 2 == 0 then "#" else "%", col)
		end
	end
	-- Faint eerie eyes on variant 3
	if v == 3 then
		setCell(emis, cx - 1, 10, ".", pal.brazierHaloHex)
		setCell(emis, cx + 1, 10, ".", pal.brazierHaloHex)
	end
	-- Gothic carved stone plinth
	paintMasonryRect(base, pal, 8, 26, 28, 38)
	fillRect(base, 6, 38, 30, 39, function(_, y) return if y == 38 then "=" else "-", sr[if y == 38 then 4 else 1] end)
	return { base = canvasToRichText(base), canopy = nil, emissive = if v == 3 then canvasToRichText(emis) else nil }
end

-- Flat underfoot living micro-decor (Y = 0.114, ZOffset = 0.028 -> zero collision, strictly under bridges & shadows!)
local function bakePuddle(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 24, 14
	local base = newCanvas(w, h)
	local cx, cy = 12, 7
	for y = 2, h - 1 do
		for x = 2, w - 1 do
			local nx = (x - cx) / (if v == 1 then 9.5 elseif v == 2 then 8.0 else 10.5)
			local ny = (y - cy) / (if v == 2 then 5.2 else 4.4)
			local wob = math.sin(nx * 3.2 + v * 1.4) * 0.14
			local d = nx * nx + (ny - wob) * (ny - wob)
			if d <= 1.0 then
				local isGlint = (ny < -0.15 and nx > -0.6 and nx < 0.25 and (x + y) % 3 == 0)
				local ch = if isGlint then "~" elseif d > 0.78 then "." elseif (x + y) % 2 == 0 then "-" else ":"
				local col = if isGlint then pal.moonReflectHex elseif d < 0.45 then pal.waterGlintHex else pal.waterRamp[2]
				setCell(base, x, y, ch, col)
			end
		end
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = nil }
end

local function bakeRoots(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 26, 14
	local base = newCanvas(w, h)
	local colHi = if v == 3 then pal.masonryRamp[1] else pal.trunkRamp[3]
	local colLo = if v == 3 then pal.stoneBorderHex else pal.trunkRamp[1]
	-- 3 radiating roots / stone cracks
	for i = 1, 3 do
		local ang = (i - 1) * 2.1 + v * 0.7
		local dx, dy = math.cos(ang), math.sin(ang) * 0.55
		for s = 0, 10 do
			local x = math.floor(13 + dx * s + math.sin(s * 0.7 + i) * 1.1)
			local y = math.floor(7 + dy * s)
			local ch = if math.abs(dx) > 0.6 then (if dx * dy < 0 then "/" else "\\") else "~"
			setCell(base, x, y, ch, if s < 5 then colHi else colLo)
		end
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = nil }
end

local function bakeGlowShrooms(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 20, 12
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local capHex = if pal.id == "stage_03" then "#76CCE0" elseif pal.id == "chapel" then "#FFA048" else "#7EE8C8"
	local spots = if v == 1 then { { 6, 7 }, { 10, 5 }, { 14, 8 } } elseif v == 2 then { { 5, 8 }, { 9, 6 }, { 12, 7 }, { 15, 6 } } else { { 7, 6 }, { 11, 5 }, { 13, 8 } }
	for _, sp in ipairs(spots) do
		local sx, sy = sp[1], sp[2]
		setCell(base, sx - 1, sy, "/", capHex); setCell(base, sx, sy, "^", "#E8FFF8"); setCell(base, sx + 1, sy, "\\", capHex)
		setCell(emis, sx, sy, "*", capHex)
		for y = sy + 1, 10 do setCell(base, sx, y, "|", pal.masonryRamp[3]) end
	end
	for x = 4, 16, 2 do setCell(base, x, 11, ",", pal.treeRamp[3]) end
	return { base = canvasToRichText(base), canopy = nil, emissive = canvasToRichText(emis) }
end

-- STAGE 2 (SCRIPTORIUM) BESPOKE PROPS
local function bakeBookshelf(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 42, 44
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local wr = pal.woodRamp
	local bookColors = { "#8E2A38", "#C8984E", "#4A648C", "#6A4276", "#3E6B58" }
	-- Carved mahogany frame & gothic cornice
	paintMasonryRect(base, pal, 4, 4, 38, 42)
	fillRect(base, 5, 5, 37, 41, function(x, y)
		if x <= 6 or x >= 36 then return "|", wr[if x <= 6 then 4 else 1] end
		if y == 5 or y == 13 or y == 21 or y == 29 or y == 37 or y == 41 then
			return "=", wr[if y == 5 then 4 else 3]
		end
		local shelfRow = math.floor((y - 6) / 8)
		local bookIdx = ((x + shelfRow * 3 + v * 2) % #bookColors) + 1
		if hash2(x, shelfRow, v * 17) < 0.14 then return " ", "" end
		local ch = if (x % 3 == 0) then "|" elseif (x % 2 == 0) then "#" else "["
		return ch, bookColors[bookIdx]
	end)
	-- Pointed gothic pediment crown + flickering candle on ledge
	paintGothicRoofSlope(base, pal, 21, 1, 5, 12, 18, 0)
	setCell(base, 12, 12, "|", pal.roofHatchHex); setCell(emis, 12, 11, "*", pal.brazierCoreHex)
	if v >= 2 then
		setCell(base, 30, 28, "|", pal.roofHatchHex); setCell(emis, 30, 27, "*", pal.brazierCoreHex)
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = canvasToRichText(emis) }
end

local function bakeTomeStack(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 24, 18
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local wr = pal.woodRamp
	if v == 2 then
		-- Chained reading lectern with open illuminated grimoire
		fillRect(base, 6, 4, 18, 8, function(x, y)
			if x == 12 then return "|", wr[2] end
			return (if y == 4 then "=" else "~"), pal.roofHatchHex
		end)
		setCell(emis, 9, 6, "*", pal.windowGlowHex); setCell(emis, 15, 6, "*", pal.windowGlowHex)
		for y = 9, 16 do setCell(base, 11, y, "|", wr[3]); setCell(base, 12, y, "#", wr[2]); setCell(base, 13, y, "|", wr[1]) end
		fillRect(base, 8, 16, 16, 17, function() return "=", wr[3] end)
	else
		-- Stacked ancient leather folios & parchment scrolls
		local cols = { "#8E2A38", "#C8984E", "#4A648C", "#6A4276" }
		for stack = 0, 3 do
			local y = 15 - stack * 2
			local hw = 7 - stack
			for x = 12 - hw, 12 + hw do
				setCell(base, x, y, "=", cols[((stack + v) % #cols) + 1])
				setCell(base, x, y + 1, "#", pal.roofHatchHex)
			end
		end
		setCell(emis, 12, 6, "*", pal.brazierCoreHex)
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = canvasToRichText(emis) }
end

local function bakeCandelabra(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 24, 34
	local base = newCanvas(w, h)
	local cx = 12
	local brassHi = "#E2BC72"
	local brassMid = "#A88240"
	-- Tall gothic standing iron/brass candelabra (flames animated on emissive layer!)
	for y = 10, 31 do
		setCell(base, cx, y, "|", brassHi)
		if y == 14 or y == 22 then setCell(base, cx - 1, y, "(", brassMid); setCell(base, cx + 1, y, ")", brassMid) end
	end
	-- Candelabra arms
	local armSpan = if v == 2 then 7 else 5
	for x = cx - armSpan, cx + armSpan do setCell(base, x, 12, "=", brassHi) end
	for _, ax in ipairs({ cx - armSpan, cx, cx + armSpan }) do
		setCell(base, ax, 10, "|", pal.roofHatchHex); setCell(base, ax, 11, "#", brassMid)
	end
	if v == 2 then
		for _, ax in ipairs({ cx - 3, cx + 3 }) do
			setCell(base, ax, 10, "|", pal.roofHatchHex); setCell(base, ax, 11, "#", brassMid)
		end
	end
	-- Tripod claw base
	fillRect(base, cx - 4, 32, cx + 4, 33, function(_, y) return if y == 32 then "=" else "^", brassMid end)
	return { base = canvasToRichText(base), canopy = nil, emissive = "" }
end

local function bakeTornCarpet(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 2)
	local w, h = 28, 16
	local base = newCanvas(w, h)
	local cr = pal.carpetRamp or { "#4D1E28", "#602632", "#752E3C", "#993D4E" }
	local trim = pal.carpetTrimHex or "#FFB866"
	for y = 2, h - 1 do
		for x = 2, w - 1 do
			local tear = (x < 4 + math.floor(hash2(y, 3, v * 11) * 4)) or (x > w - 3 - math.floor(hash2(y, 7, v * 13) * 4))
			if not tear then
				local isBorder = (y == 2 or y == h - 1)
				local ch = if isBorder then "=" elseif (x + y) % 4 == 0 then ":" else "#"
				local col = if isBorder then trim else cr[((x + y) % #cr) + 1]
				setCell(base, x, y, ch, col)
			end
		end
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = nil }
end

local function bakeStainedGlass(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 2)
	local w, h = 38, 42
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local cx = 19
	paintMasonryRect(base, pal, 5, 4, 33, 40)
	local glassCols = if v == 1 then { "#FFB866", "#D9485C", "#7898DC" } else { "#76CCE0", "#FFB866", "#B068D8" }
	for y = 7, 37 do
		local hw = 9.0
		if y < 18 then hw = 9.0 * math.sqrt((y - 7) / 11) end
		for x = math.floor(cx - hw), math.floor(cx + hw) do
			local isLead = (x == cx) or (y % 6 == 0) or (math.abs(x - cx) == math.floor(hw))
			local isCrack = (y == 22 and math.abs(x - cx) < 5) or (x == cx + 3 and y > 18 and y < 28)
			if isCrack then
				setCell(base, x, y, " ", "")
			elseif isLead then
				setCell(base, x, y, if y % 6 == 0 then "-" else "|", pal.masonryRamp[1])
			else
				local gc = glassCols[((math.floor(x / 3) + math.floor(y / 4)) % #glassCols) + 1]
				setCell(base, x, y, ":", gc)
				if (x + y) % 2 == 0 then setCell(emis, x, y, "*", gc) end
			end
		end
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = canvasToRichText(emis) }
end

-- STAGE 3 (OSSUARY CATACOMBS) BESPOKE PROPS
local function bakeOssuaryAlcove(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 38, 38
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local cx = 19
	local boneHi = "#DCE8F4"
	local boneMid = "#94A8BC"
	paintMasonryRect(base, pal, 4, 4, 34, 36)
	-- Recessed gothic skull-stacked alcove!
	for y = 8, 33 do
		local hw = 10.0
		if y < 16 then hw = 10.0 * math.sqrt((y - 8) / 8) end
		for x = math.floor(cx - hw), math.floor(cx + hw) do
			if y % 4 == 0 then
				setCell(base, x, y, "=", boneMid)
			elseif (x % 3 == 0) then
				setCell(base, x, y, "o", if x < cx then boneHi else boneMid)
			else
				setCell(base, x, y, if (x + y) % 2 == 0 then ":" else "-", pal.masonryRamp[1])
			end
		end
	end
	if v >= 2 then
		-- Eerie turquoise ossuary soul-candle in alcove
		setCell(emis, cx, 20, "*", pal.brazierCoreHex)
		setCell(emis, cx - 1, 20, "(", pal.brazierHaloHex); setCell(emis, cx + 1, 20, ")", pal.brazierHaloHex)
	end
	applyLunarRim(base, pal.roofHatchHex)
	return { base = canvasToRichText(base), canopy = nil, emissive = if v >= 2 then canvasToRichText(emis) else nil }
end

local function bakeSarcophagus(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 38, 22
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local mr = pal.masonryRamp
	-- Carved limestone sarcophagus chest + beveled lid (v == 2 ajar with cyan glow!)
	paintMasonryRect(base, pal, 5, 7, 33, 19)
	fillRect(base, 4, 5, 34, 8, function(x, y)
		if v == 2 and x > 14 and x < 24 and y == 6 then return " ", "" end
		return (if y == 5 then "=" else "#"), (if x < 18 and y == 5 then pal.roofHatchHex else mr[4])
	end)
	-- Cross effigy carved on lid
	for x = 14, 24 do setCell(base, x, 6, "-", pal.roofHatchHex) end
	setCell(base, 19, 5, "+", pal.roofHatchHex); setCell(base, 19, 7, "|", mr[3])
	if v == 2 then
		for x = 15, 23 do setCell(emis, x, 6, "~", pal.brazierHaloHex) end
	end
	fillRect(base, 3, 19, 35, 21, function(_, y) return if y == 19 then "=" else "-", mr[if y == 19 then 3 else 1] end)
	return { base = canvasToRichText(base), canopy = nil, emissive = if v == 2 then canvasToRichText(emis) else nil }
end

local function bakeHangingChains(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 22, 40
	local base = newCanvas(w, h)
	local ir = pal.masonryRamp
	local chains = if v == 1 then { 7, 11, 15 } elseif v == 2 then { 9, 13 } else { 6, 11, 16 }
	for ci, cx in ipairs(chains) do
		local drop = 22 + ((ci * 5 + v * 3) % 14)
		for y = 1, drop do
			local ch = if y % 2 == 0 then "8" else "|"
			setCell(base, cx, y, ch, if ci == 1 then pal.roofHatchHex else ir[3])
		end
		if ci == 2 and v == 2 then
			-- Suspended iron catacomb ribcage / lantern cage
			for y = drop, math.min(h - 2, drop + 7) do
				setCell(base, cx - 2, y, "|", ir[4]); setCell(base, cx, y, "#", ir[2]); setCell(base, cx + 2, y, "|", ir[2])
			end
		end
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = nil }
end

-- STAGE 4 (CHAPEL OF ASH) BESPOKE PROPS
local function bakeCathedralArch(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 44, 40
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local cx = 22
	paintMasonryRect(base, pal, 4, 4, 40, 38)
	-- Jagged shattered gothic cathedral crown
	for x = 4, 40 do
		local cut = math.floor(3 + math.abs(math.sin(x * 0.32 + v)) * 5)
		for y = 1, cut do setCell(base, x, y, " ", "") end
		setCell(base, x, cut + 1, "^", pal.roofHatchHex)
	end
	-- Towering lancet nave opening
	for y = 10, 38 do
		local hw = 10.5
		if y < 22 then hw = 10.5 * math.sqrt((y - 10) / 12) end
		for x = math.floor(cx - hw), math.floor(cx + hw) do setCell(base, x, y, " ", "") end
		setCell(base, math.floor(cx - hw) - 1, y, if y < 22 then "/" else "|", pal.roofHatchHex)
		setCell(base, math.floor(cx + hw) + 1, y, if y < 22 then "\\" else "|", pal.masonryRamp[2])
	end
	-- Glowing ember fissure veins climbing the blackened basalt piers
	for y = 24, 37, 2 do
		setCell(emis, 8 + (y % 2), y, ":", "#FF6B35")
		setCell(emis, 35 - (y % 2), y, ".", "#FFD166")
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = canvasToRichText(emis) }
end

local function bakeCharredPew(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 36, 18
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local wr = pal.woodRamp
	for x = 4, 32 do
		local broken = (v == 2 and x >= 15 and x <= 21)
		if not broken then
			setCell(base, x, 6, "=", if x < 18 then pal.roofHatchHex else wr[3])
			setCell(base, x, 7, "#", wr[2])
			setCell(base, x, 8, "#", wr[1])
			setCell(base, x, 11, "=", wr[3])
			setCell(base, x, 12, "-", wr[1])
		end
	end
	for y = 5, 16 do
		setCell(base, 4, y, "|", wr[4]); setCell(base, 5, y, "#", wr[2])
		setCell(base, 31, y, "#", wr[2]); setCell(base, 32, y, "|", wr[1])
	end
	if v == 3 then
		setCell(emis, 16, 11, "*", "#FF6B35"); setCell(emis, 18, 12, ".", "#FFD166")
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = if v == 3 then canvasToRichText(emis) else nil }
end

local function bakeEmberCrack(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 3)
	local w, h = 28, 16
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	-- Jagged molten basalt ember fissure (#FF6B35 / #FFD166)
	local cy = 8
	for x = 3, w - 2 do
		local y = math.floor(cy + math.sin(x * 0.48 + v * 1.9) * 3.2)
		setCell(base, x, y - 1, "#", pal.cliffRamp[1])
		setCell(base, x, y + 1, "#", pal.cliffRamp[1])
		local core = ((x + v) % 3 == 0)
		setCell(base, x, y, if core then "=" else "~", if core then "#FFD166" else "#FF6B35")
		setCell(emis, x, y, if core then "*" else "~", if core then "#FFD166" else "#FF6B35")
		if x % 6 == 0 then
			local dir = if (x % 12 == 0) then -1 else 1
			setCell(emis, x + 1, y + dir * 2, ":", "#FF6B35")
		end
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = canvasToRichText(emis) }
end

local function bakeMemorialBrazier(pal: BiomePalettes.BiomePalette, variant: number?): BakedPropArt
	local v = math.clamp(variant or 1, 1, 2)
	local w, h = 32, 36
	local base = newCanvas(w, h)
	local cx = 16
	local mr = pal.masonryRamp
	-- Towering colossal iron funerary cauldron brazier
	for y = 14, 34 do
		local hw = if y <= 18 then (10 - (y - 14) * 1.1) elseif y <= 29 then 4.5 else (5.5 + (y - 29) * 1.6)
		for x = math.floor(cx - hw), math.floor(cx + hw) do
			local lum = 1 - ((x - (cx - hw)) / math.max(1, hw * 2)) * 0.72
			local idx = math.clamp(math.floor(lum * 4) + 1, 1, 4)
			local ch = if y == 14 or y == 34 then "=" elseif y <= 18 then (if (x + v) % 3 == 0 then "#" else "/") elseif x == math.floor(cx - hw) then "/" elseif x == math.floor(cx + hw) then "\\" else "|"
			setCell(base, x, y, ch, if x == math.floor(cx - hw) then pal.roofHatchHex else mr[idx])
		end
	end
	return { base = canvasToRichText(base), canopy = nil, emissive = "" }
end

local function bakeTallGrass(pal: BiomePalettes.BiomePalette, variant: number, phaseB: boolean): string
	local v = math.clamp(variant or 1, 1, 4)
	local w = if v == 4 then 36 elseif v == 3 then 34 elseif v == 2 then 30 else 26
	local h = if v == 4 then 14 elseif v == 3 then 13 elseif v == 2 then 11 else 10
	local base = newCanvas(w, h)
	local lean = if phaseB then 1.0 else -0.65
	local seed = v * 17 + 5
	for sx = 3, w - 2 do
		local edgeDist = math.abs((sx - w * 0.5) / (w * 0.5))
		if hash2(sx, 3, seed) < edgeDist * 0.62 then
			continue
		end
		local maxH = math.max(3, math.floor((h - 2) * (1.0 - edgeDist * edgeDist * 0.52)))
		local hgt = math.max(2, math.floor(maxH * (0.48 + hash2(sx, 7, seed) * 0.52)))
		for dy = 0, hgt do
			local y = h - dy
			local t = dy / math.max(1, hgt)
			local x = sx + math.floor((t * t) * lean * 2.2 + (hash2(sx, 11, seed) - 0.5) * 0.8)
			local idx = math.clamp(math.floor(t * #pal.tallGrassRamp) + 1, 1, #pal.tallGrassRamp)
			local ch: string
			if t > 0.78 then
				ch = if phaseB then "/" else (if hash2(sx, dy, seed) > 0.45 then "\\" else "'")
			elseif t > 0.35 then
				ch = if phaseB then (if hash2(sx, dy, seed) > 0.35 then "/" else "|") else (if hash2(sx, dy, seed) > 0.45 then "|" else "\\")
			else
				ch = if hash2(sx, dy, seed) > 0.5 then "|" else ","
			end
			setCell(base, x, y, ch, pal.tallGrassRamp[idx])
		end
	end
	return canvasToRichText(base)
end

local function bakeMirroredRichText(rich: string?): string?
	if not rich or rich == "" then
		return rich
	end
	-- Reverses character order per line while preserving <font color="#XXXXXX">...</font> tags & swapping / <-> \!
	local outLines = {}
	for line in (rich .. "\n"):gmatch("(.-)\n") do
		local cells: { { ch: string, hex: string } } = {}
		local pos = 1
		local len = #line
		while pos <= len do
			local sTag, eTag, hex = string.find(line, '^<font color="([^"]+)">', pos)
			if sTag and eTag and hex then
				local closeS, closeE = string.find(line, "</font>", eTag + 1, true)
				if closeS and closeE then
					local content = string.sub(line, eTag + 1, closeS - 1)
					content = string.gsub(content, "&amp;", "&")
					content = string.gsub(content, "&lt;", "<")
					content = string.gsub(content, "&gt;", ">")
					for ci = 1, #content do
						table.insert(cells, { ch = string.sub(content, ci, ci), hex = hex })
					end
					pos = closeE + 1
				else
					break
				end
			else
				local nextTag = string.find(line, "<font ", pos, true) or (len + 1)
				local plain = string.sub(line, pos, nextTag - 1)
				plain = string.gsub(plain, "&amp;", "&")
				plain = string.gsub(plain, "&lt;", "<")
				plain = string.gsub(plain, "&gt;", ">")
				for ci = 1, #plain do
					table.insert(cells, { ch = string.sub(plain, ci, ci), hex = "" })
				end
				pos = nextTag
			end
		end
		-- Rebuild reversed line
		local parts = {}
		local run = {}
		local curHex = ""
		local runLen = 0
		for ci = #cells, 1, -1 do
			local c = cells[ci]
			local ch = MIRROR_MAP[c.ch] or c.ch
			if c.hex ~= curHex then
				if runLen > 0 then
					local s = escapeRich(table.concat(run, "", 1, runLen))
					if curHex == "" then
						table.insert(parts, s)
					else
						table.insert(parts, '<font color="' .. curHex .. '">' .. s .. "</font>")
					end
					runLen = 0
				end
				curHex = c.hex
			end
			runLen += 1
			run[runLen] = ch
		end
		if runLen > 0 then
			local s = escapeRich(table.concat(run, "", 1, runLen))
			if curHex == "" then
				table.insert(parts, s)
			else
				table.insert(parts, '<font color="' .. curHex .. '">' .. s .. "</font>")
			end
		end
		table.insert(outLines, table.concat(parts))
	end
	if #outLines > 0 and outLines[#outLines] == "" then
		table.remove(outLines)
	end
	return table.concat(outLines, "\n")
end

local function getCachedArt(kind: string, pal: BiomePalettes.BiomePalette, stageId: string, variant: number, extraColor: string?, flipX: boolean?): BakedPropArt
	local flipKey = if flipX then ":F" else ""
	local key = kind .. ":" .. stageId .. ":" .. tostring(variant) .. ":" .. (extraColor or "") .. flipKey
	local cached = artCache[key]
	if cached then
		return cached
	end

	if flipX then
		local unflipped = getCachedArt(kind, pal, stageId, variant, extraColor, false)
		local flipped: BakedPropArt = {
			base = bakeMirroredRichText(unflipped.base) or "",
			canopy = bakeMirroredRichText(unflipped.canopy),
			emissive = bakeMirroredRichText(unflipped.emissive),
		}
		artCache[key] = flipped
		return flipped
	end

	local art: BakedPropArt
	if kind == "guildhall" then art = bakeGuildhall(pal)
	elseif kind == "crypt" or kind == "chapel" then art = bakeCrypt(pal, variant)
	elseif kind == "ruin_arch" or kind == "gothic_arch" or kind == "column_ruin" then art = bakeRuinArch(pal, if kind == "column_ruin" then 2 else variant)
	elseif kind == "gravestone" or kind == "gothic_cross" then art = bakeGravestone(pal, if kind == "gothic_cross" then 2 else variant)
	elseif kind == "cypress" then art = bakeCypress(pal, stageId, variant)
	elseif kind == "pine" then art = bakePine(pal, variant)
	elseif kind == "dead_oak" then art = bakeDeadOak(pal, variant)
	elseif kind == "weeping_willow" then art = bakeWeepingWillow(pal, variant)
	elseif kind == "stump_log" then art = bakeStumpLog(pal, variant)
	elseif kind == "gargoyle_statue" then art = bakeGargoyleStatue(pal, variant)
	elseif kind == "angel_statue" then art = bakeAngelStatue(pal)
	elseif kind == "warden_statue" then art = bakeWardenStatue(pal)
	elseif kind == "tree" then art = bakeTree(pal, stageId, variant)
	elseif kind == "boulder" then art = bakeBoulder(pal, variant)
	elseif kind == "cliff" then art = bakeCliff(pal, variant)
	elseif kind == "watchfire" or kind == "road_brazier" or kind == "teal_brazier" then art = bakeBrazier(pal)
	elseif kind == "memorial_brazier" then art = bakeMemorialBrazier(pal, variant)
	elseif kind == "stall" then art = bakeStall(pal, extraColor)
	elseif kind == "kiln" then art = bakeKiln(pal)
	elseif kind == "beacon" then art = bakeBeaconTower(pal)
	elseif kind == "mill" then art = bakeWatermill(pal)
	elseif kind == "stars" then art = bakeObservatory(pal)
	elseif kind == "desk" then art = bakeDesk(pal)
	elseif kind == "fence" or kind == "iron_fence" then art = bakeFence(pal, variant)
	elseif kind == "hearth" then art = bakeHearth(pal)
	elseif kind == "bridge" then art = bakeBridge(pal, variant)
	elseif kind == "reeds" then art = bakeReeds(pal, variant)
	elseif kind == "tall_grass" then art = { base = bakeTallGrass(pal, variant, false), canopy = nil, emissive = nil }
	elseif kind == "puddle" then art = bakePuddle(pal, variant)
	elseif kind == "roots" then art = bakeRoots(pal, variant)
	elseif kind == "glow_shrooms" then art = bakeGlowShrooms(pal, variant)
	elseif kind == "bookshelf" then art = bakeBookshelf(pal, variant)
	elseif kind == "tome_stack" then art = bakeTomeStack(pal, variant)
	elseif kind == "candelabra" then art = bakeCandelabra(pal, variant)
	elseif kind == "torn_carpet" then art = bakeTornCarpet(pal, variant)
	elseif kind == "stained_glass" then art = bakeStainedGlass(pal, variant)
	elseif kind == "ossuary_alcove" then art = bakeOssuaryAlcove(pal, variant)
	elseif kind == "sarcophagus" then art = bakeSarcophagus(pal, variant)
	elseif kind == "hanging_chains" then art = bakeHangingChains(pal, variant)
	elseif kind == "cathedral_arch" then art = bakeCathedralArch(pal, variant)
	elseif kind == "charred_pew" then art = bakeCharredPew(pal, variant)
	elseif kind == "ember_crack" then art = bakeEmberCrack(pal, variant)
	else art = { base = "", canopy = nil, emissive = nil } end
	artCache[key] = art
	return art
end

local flameCache: { [string]: string } = {}
function GothicPropFactory.buildFlameText(pal: BiomePalettes.BiomePalette, tick: number, isLit: boolean): string
	if not isLit then
		return ""
	end
	local f = ((tick - 1) % 4) + 1
	local key = pal.id .. ":" .. tostring(f)
	if flameCache[key] then
		return flameCache[key]
	end
	local w, h = 24, 28
	local cv = newCanvas(w, h)
	local cx = 12
	local sway = if f == 2 then 1 elseif f == 3 then -1 else 0
	for y = 3, 12 do
		local t = (y - 3) / 9
		local hw = math.max(0.5, t * 5.2)
		local rowCx = cx + math.floor((1 - t) * sway * 1.4)
		for x = math.floor(rowCx - hw), math.floor(rowCx + hw) do
			local dist = math.abs(x - rowCx) / math.max(0.5, hw)
			local isCore = (t > 0.38 and dist < 0.52)
			local ch = if y <= 4 then "*" elseif isCore then "#" elseif dist < 0.78 then "^" else "+"
			setCell(cv, x, y, ch, if isCore then pal.brazierCoreHex else pal.brazierHaloHex)
		end
	end
	setCell(cv, cx + sway * 2, 1, "'", pal.brazierCoreHex)
	setCell(cv, cx - sway, 2, "*", pal.brazierHaloHex)
	local out = canvasToRichText(cv)
	flameCache[key] = out
	return out
end

function GothicPropFactory.buildWaterfallText(pal: BiomePalettes.BiomePalette, tick: number): (string, string)
	local w, h = 24, 28
	local base = newCanvas(w, h)
	local emis = newCanvas(w, h)
	local glyphs = pal.waterfallGlyphs
	local ramp = pal.waterfallRamp
	for y = 1, h do
		for x = 1, w do
			if x <= 3 or x >= w - 2 then
				local col = pal.cliffRamp[if x == 3 or x == w - 2 then 3 else 2]
				setCell(base, x, y, if (x + y) % 2 == 0 then "#" else "|", col)
			else
				local v = (y - tick + x * 3) % #glyphs
				if v < 0 then v += #glyphs end
				local g = glyphs[v + 1]
				local crest = (y >= h - 2) or ((y + x + tick) % 5 == 0)
				local col = if crest then ramp[#ramp] elseif (x + y) % 2 == 0 then ramp[3] else ramp[2]
				setCell(base, x, y, g, col)
				if crest then
					setCell(emis, x, y, g, ramp[#ramp])
				end
			end
		end
	end
	return canvasToRichText(base), canvasToRichText(emis)
end

local tallGrassCache: { [string]: string } = {}
function GothicPropFactory.getTallGrassText(pal: BiomePalettes.BiomePalette, variant: number, phaseB: boolean): string
	local v = math.clamp(variant or 1, 1, 4)
	local key = pal.id .. ":" .. tostring(v) .. (if phaseB then ":B" else ":A")
	if not tallGrassCache[key] then
		tallGrassCache[key] = bakeTallGrass(pal, v, phaseB)
	end
	return tallGrassCache[key]
end

local function makePropSurface(part: Part, name: string, face: Enum.NormalId, canvasW: number, canvasH: number, lightInf: number, brightness: number, zOff: number, textSize: number): (SurfaceGui, TextLabel)
	local sg = Instance.new("SurfaceGui")
	sg.Name = name
	sg.Adornee = part
	sg.Face = face
	sg.LightInfluence = lightInf
	sg.Brightness = brightness
	sg.ZOffset = zOff
	sg.ClipsDescendants = false
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(canvasW, canvasH)
	sg.Enabled = false
	sg.Parent = part

	local lbl = Instance.new("TextLabel")
	lbl.Name = "AsciiArt"
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.BorderSizePixel = 0
	lbl.Font = Enum.Font.Code
	lbl.RichText = true
	lbl.TextScaled = false
	lbl.TextWrapped = false
	lbl.TextSize = textSize
	lbl.LineHeight = 0.80
	lbl.TextXAlignment = Enum.TextXAlignment.Center
	lbl.TextYAlignment = Enum.TextYAlignment.Bottom
	lbl.TextColor3 = Color3.fromRGB(235, 240, 246)
	lbl.TextStrokeTransparency = 0.22
	lbl.TextStrokeColor3 = Color3.fromRGB(4, 6, 10)
	lbl.Text = ""
	lbl.Parent = sg

	return sg, lbl
end

local function attachEmberEmitter(part: Part, pal: BiomePalettes.BiomePalette, rate: number): ParticleEmitter
	local em = Instance.new("ParticleEmitter")
	em.Name = "BrazierEmbers"
	em.Color = ColorSequence.new(pal.emberPrimary, pal.emberSecondary)
	em.LightEmission = 1
	em.LightInfluence = 0
	em.Brightness = 4.2
	em.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.24),
		NumberSequenceKeypoint.new(0.6, 0.16),
		NumberSequenceKeypoint.new(1, 0.0),
	})
	em.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(0.75, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	em.Lifetime = NumberRange.new(1.1, 2.2)
	em.Rate = rate
	em.Speed = NumberRange.new(2.2, 4.8)
	em.SpreadAngle = Vector2.new(26, 26)
	em.Acceleration = Vector3.new(0.8, 1.4, -0.4)
	em.EmissionDirection = Enum.NormalId.Top
	em.Parent = part
	return em
end

function GothicPropFactory.create(
	propsFolder: Folder,
	shadowsFolder: Folder,
	kind: string,
	wx: number,
	wz: number,
	stageId: string,
	variant: number?,
	landmarkId: string?,
	extraColor: string?,
	markerGlyph: string?,
	scaleOverride: number?,
	flipXOverride: boolean?
): WorldProp
	local pal = BiomePalettes.get(stageId)
	local v = variant or 1

	local widthStuds, heightStuds = 10, 12
	local canvasW, canvasH, textSize = 560, 560, 16
	local flatOnGround = false
	local flatMicroDecor = false
	local canOcclude = false
	local isAnimated = false
	local isWindGrass = false
	local isTreeSway = false
	local allowRandomVar = true
	local hasShadow = true
	local castsRealShadow = false
	local shadowCoreShape = "block"
	local shadowW, shadowD = 8, 5
	local lightColor: Color3? = nil
	local lightRange = 26
	local lightBrightness = 0
	local hasEmberEmitter = false

	-- Determine organic variation (Scale 0.88..1.14 + FlipX) for natural/decorative props
	local noVarKinds = (kind == "bridge" or kind == "guildhall" or kind == "fence" or kind == "iron_fence" or kind == "desk" or kind == "beacon" or kind == "mill" or kind == "stars" or kind == "hearth" or kind == "watchfire")
	if noVarKinds then
		allowRandomVar = false
	end
	local hRand = hash2(wx * 0.13, wz * 0.17, v * 29)
	local scaleMult = scaleOverride or (if allowRandomVar then (0.88 + hRand * 0.26) else 1.0)
	local flipX = if flipXOverride ~= nil then flipXOverride else (allowRandomVar and (hash2(wx * 0.29, wz * 0.11, v * 43) > 0.50))

	local art = getCachedArt(kind, pal, stageId, v, extraColor, flipX)
	local baseText = art.base
	local canopyText = art.canopy
	local emissiveText = art.emissive

	if kind == "guildhall" then
		widthStuds, heightStuds = 36, 26
		canvasW, canvasH, textSize = 720, 540, 14
		canOcclude = true
		shadowW, shadowD = 34, 16
		lightColor = pal.windowLightColor; lightRange = 36; lightBrightness = 2.4
	elseif kind == "crypt" or kind == "chapel" then
		widthStuds, heightStuds = 16.5, 14.5
		canvasW, canvasH, textSize = 500, 420, 14
		canOcclude = true
		shadowW, shadowD = 14, 8.5
		lightColor = pal.windowLightColor; lightRange = 18; lightBrightness = 1.6
	elseif kind == "angel_statue" then
		widthStuds, heightStuds = 15.5, 19.5
		canvasW, canvasH, textSize = 520, 590, 13
		canOcclude = true
		shadowW, shadowD = 14.0, 8.2
	elseif kind == "warden_statue" then
		widthStuds, heightStuds = 14.5, 18.5
		canvasW, canvasH, textSize = 500, 570, 13
		canOcclude = true
		shadowW, shadowD = 13.0, 7.6
	elseif kind == "gargoyle_statue" then
		widthStuds, heightStuds = 11.5, 13.5
		canvasW, canvasH, textSize = 420, 460, 13
		canOcclude = true
		shadowW, shadowD = 9.5, 5.8
	elseif kind == "cypress" then
		canOcclude = true
		isTreeSway = true
		local sizes = { { 10.5, 19.5, 9.0, 5.4 }, { 11.8, 22.5, 10.2, 6.0 }, { 13.2, 26.0, 11.5, 6.8 } }
		local sz = sizes[math.clamp(v, 1, 3)]
		widthStuds, heightStuds, shadowW, shadowD = sz[1], sz[2], sz[3], sz[4]
		canvasW, canvasH, textSize = 420, 640, 13
	elseif kind == "pine" then
		canOcclude = true
		isTreeSway = true
		local sizes = { { 14.5, 21.0, 11.5, 6.6 }, { 16.2, 19.5, 12.8, 7.2 }, { 13.8, 23.5, 10.8, 6.2 } }
		local sz = sizes[math.clamp(v, 1, 3)]
		widthStuds, heightStuds, shadowW, shadowD = sz[1], sz[2], sz[3], sz[4]
		canvasW, canvasH, textSize = 480, 580, 13
	elseif kind == "dead_oak" then
		canOcclude = true
		local sizes = { { 16.0, 17.5, 12.5, 6.8 }, { 15.0, 18.8, 11.8, 6.4 }, { 17.2, 16.8, 13.4, 7.2 } }
		local sz = sizes[math.clamp(v, 1, 3)]
		widthStuds, heightStuds, shadowW, shadowD = sz[1], sz[2], sz[3], sz[4]
		canvasW, canvasH, textSize = 520, 540, 13
	elseif kind == "weeping_willow" then
		canOcclude = true
		isTreeSway = true
		local sizes = { { 17.5, 17.5, 14.0, 7.8 }, { 16.2, 18.5, 13.0, 7.2 }, { 18.4, 16.8, 14.5, 8.0 } }
		local sz = sizes[math.clamp(v, 1, 3)]
		widthStuds, heightStuds, shadowW, shadowD = sz[1], sz[2], sz[3], sz[4]
		canvasW, canvasH, textSize = 540, 540, 13
	elseif kind == "stump_log" then
		widthStuds, heightStuds = 9.2, 5.2
		canvasW, canvasH, textSize = 360, 210, 13
		shadowW, shadowD = 8.0, 4.2
	elseif kind == "ruin_arch" or kind == "gothic_arch" or kind == "column_ruin" then
		widthStuds, heightStuds = 14.5, 12.2
		canvasW, canvasH, textSize = 460, 380, 14
		canOcclude = true
		shadowW, shadowD = 12, 6
	elseif kind == "gravestone" or kind == "gothic_cross" then
		widthStuds, heightStuds = 6.4, 6.8
		canvasW, canvasH, textSize = 265, 280, 14
		shadowW, shadowD = 5, 3
	elseif kind == "tree" then
		canOcclude = true
		isTreeSway = true
		local sizes = { { 15.5, 18.5, 12.5, 7.0 }, { 14.0, 16.0, 11.0, 6.2 }, { 17.5, 21.0, 14.0, 8.0 } }
		local sz = sizes[math.clamp(v, 1, 3)]
		widthStuds, heightStuds, shadowW, shadowD = sz[1], sz[2], sz[3], sz[4]
		canvasW, canvasH, textSize = 500, 560, 13
	elseif kind == "watchfire" or kind == "road_brazier" or kind == "teal_brazier" then
		widthStuds, heightStuds = 6.6, 8.2
		canvasW, canvasH, textSize = 360, 440, 18
		shadowW, shadowD = 5.5, 3.6
		isAnimated = true
		emissiveText = GothicPropFactory.buildFlameText(pal, 1, kind == "road_brazier" or kind == "teal_brazier")
		lightColor = pal.brazierLightColor; lightRange = pal.brazierLightRange
		lightBrightness = if (kind == "road_brazier" or kind == "teal_brazier") then pal.brazierLightBrightness else 0
		hasEmberEmitter = true
	elseif kind == "memorial_brazier" then
		widthStuds, heightStuds = 10.2, 12.2
		canvasW, canvasH, textSize = 420, 490, 16
		canOcclude = true
		shadowW, shadowD = 8.5, 5.4
		isAnimated = true
		emissiveText = GothicPropFactory.buildFlameText(pal, 1, true)
		lightColor = pal.brazierLightColor; lightRange = 32; lightBrightness = 3.2
		hasEmberEmitter = true
	elseif kind == "candelabra" then
		widthStuds, heightStuds = 6.8, 10.2
		canvasW, canvasH, textSize = 300, 420, 15
		shadowW, shadowD = 4.6, 3.0
		isAnimated = true
		emissiveText = GothicPropFactory.buildFlameText(pal, 1, true)
		lightColor = pal.windowLightColor; lightRange = 22; lightBrightness = 2.0
		hasEmberEmitter = false
	elseif kind == "bookshelf" then
		widthStuds, heightStuds = 14.5, 16.5
		canvasW, canvasH, textSize = 480, 520, 13
		canOcclude = true
		shadowW, shadowD = 12.0, 6.4
	elseif kind == "tome_stack" then
		widthStuds, heightStuds = 6.8, 5.4
		canvasW, canvasH, textSize = 290, 230, 14
		shadowW, shadowD = 5.4, 3.4
	elseif kind == "stained_glass" then
		widthStuds, heightStuds = 13.5, 16.5
		canvasW, canvasH, textSize = 440, 500, 13
		canOcclude = true
		shadowW, shadowD = 11.0, 5.2
		lightColor = pal.windowLightColor; lightRange = 22; lightBrightness = 1.8
	elseif kind == "ossuary_alcove" then
		widthStuds, heightStuds = 13.5, 14.5
		canvasW, canvasH, textSize = 460, 480, 13
		canOcclude = true
		shadowW, shadowD = 11.5, 6.2
	elseif kind == "sarcophagus" then
		widthStuds, heightStuds = 11.5, 6.8
		canvasW, canvasH, textSize = 440, 270, 14
		shadowW, shadowD = 10.5, 5.2
	elseif kind == "hanging_chains" then
		widthStuds, heightStuds = 7.4, 15.5
		canvasW, canvasH, textSize = 270, 470, 14
		canOcclude = true
		isTreeSway = true
		hasShadow = false
	elseif kind == "cathedral_arch" then
		widthStuds, heightStuds = 16.5, 16.5
		canvasW, canvasH, textSize = 510, 490, 13
		canOcclude = true
		shadowW, shadowD = 14.0, 6.8
	elseif kind == "charred_pew" then
		widthStuds, heightStuds = 10.5, 5.5
		canvasW, canvasH, textSize = 410, 230, 14
		shadowW, shadowD = 9.5, 4.2
	elseif kind == "puddle" or kind == "roots" or kind == "torn_carpet" or kind == "ember_crack" then
		widthStuds = if kind == "torn_carpet" then 11.5 elseif kind == "ember_crack" then 10.5 else 7.8
		heightStuds = if kind == "torn_carpet" then 7.2 elseif kind == "ember_crack" then 6.2 else 5.2
		canvasW, canvasH, textSize = 310, 200, 14
		flatOnGround = true
		flatMicroDecor = true
		hasShadow = false
		if kind == "ember_crack" then
			lightColor = Color3.fromRGB(255, 118, 54); lightRange = 16; lightBrightness = 1.4
		end
	elseif kind == "glow_shrooms" then
		widthStuds, heightStuds = 5.4, 3.6
		canvasW, canvasH, textSize = 240, 160, 14
		hasShadow = false
	elseif kind == "boulder" then
		widthStuds, heightStuds = 11.5, 7.2
		canvasW, canvasH, textSize = 580, 380, 18
		castsRealShadow = true
		shadowW, shadowD = 11, 5.8
	elseif kind == "cliff" then
		widthStuds, heightStuds = 20, 11.5
		canvasW, canvasH, textSize = 760, 440, 18
		castsRealShadow = true
		shadowW, shadowD = 19, 8
	elseif kind == "waterfall" then
		widthStuds, heightStuds = 13, 15
		canvasW, canvasH, textSize = 380, 460, 18
		hasShadow = false
		isAnimated = true
		baseText, emissiveText = GothicPropFactory.buildWaterfallText(pal, 1)
		lightColor = if pal.id == "stage_03" then pal.brazierLightColor else Color3.fromRGB(115, 185, 235)
		lightRange = 24; lightBrightness = 2.4
	elseif kind == "reeds" then
		widthStuds, heightStuds = 8.4, 4.4
		canvasW, canvasH, textSize = 340, 170, 14
		hasShadow = false
		isWindGrass = true
	elseif kind == "tall_grass" then
		local sizes = { { 8.4, 3.6, 275, 135 }, { 9.6, 4.1, 315, 148 }, { 10.8, 4.6, 350, 168 }, { 11.4, 4.9, 370, 178 } }
		local sz = sizes[math.clamp(v, 1, 4)]
		widthStuds, heightStuds = sz[1], sz[2]
		canvasW, canvasH, textSize = sz[3], sz[4], 13
		hasShadow = false
		isWindGrass = true
	elseif kind == "stall" then
		widthStuds, heightStuds = 14.5, 11.0
		canvasW, canvasH, textSize = 620, 480, 18
		canOcclude = true
		shadowW, shadowD = 13, 7
		lightColor = pal.windowLightColor; lightRange = 20; lightBrightness = 2.0
	elseif kind == "kiln" then
		widthStuds, heightStuds = 11.5, 11.5
		canvasW, canvasH, textSize = 520, 500, 18
		canOcclude = true
		shadowW, shadowD = 10.5, 6.8
		isAnimated = true
		lightColor = pal.brazierLightColor; lightRange = 26; lightBrightness = 3.6
		hasEmberEmitter = true
	elseif kind == "beacon" then
		widthStuds, heightStuds = 14.5, 22.0
		canvasW, canvasH, textSize = 600, 820, 18
		canOcclude = true
		castsRealShadow = true
		shadowW, shadowD = 12.5, 8
		isAnimated = true
		emissiveText = GothicPropFactory.buildFlameText(pal, 1, false)
		lightColor = pal.brazierLightColor; lightRange = 36; lightBrightness = 1.4
		hasEmberEmitter = true
	elseif kind == "mill" then
		widthStuds, heightStuds = 19, 16.5
		canvasW, canvasH, textSize = 700, 580, 18
		canOcclude = true
		castsRealShadow = true
		shadowW, shadowD = 16.5, 9
	elseif kind == "stars" then
		widthStuds, heightStuds = 18, 17.5
		canvasW, canvasH, textSize = 680, 640, 18
		canOcclude = true
		castsRealShadow = true
		shadowW, shadowD = 15.5, 8.5
		lightColor = pal.windowLightColor; lightRange = 26; lightBrightness = 2.8
	elseif kind == "desk" then
		widthStuds, heightStuds = 8.8, 5.8
		canvasW, canvasH, textSize = 420, 280, 18
		shadowW, shadowD = 7.8, 4.5
		lightColor = pal.windowLightColor; lightRange = 18; lightBrightness = 2.0
	elseif kind == "fence" or kind == "iron_fence" then
		widthStuds, heightStuds = 15.5, 5.2
		canvasW, canvasH, textSize = 620, 220, 18
		shadowW, shadowD = 14, 2.5
	elseif kind == "hearth" then
		widthStuds, heightStuds = 9.5, 9.2
		canvasW, canvasH, textSize = 440, 400, 18
		shadowW, shadowD = 8.5, 5.2
		isAnimated = true
		emissiveText = GothicPropFactory.buildFlameText(pal, 1, false)
		lightColor = pal.brazierLightColor; lightRange = 26; lightBrightness = 1.2
		hasEmberEmitter = true
	elseif kind == "bridge" then
		-- With FLAT_ROT (-90 deg Y), Part.Size.X spans World North-South (length = 18.6) and Part.Size.Z spans World East-West (width = 13.0)!
		widthStuds, heightStuds = 18.6, 13.0
		canvasW, canvasH, textSize = 440, 520, 16
		flatOnGround = true
		hasShadow = false
	end

	-- Apply organic scale variation (0.88..1.14) to natural & decorative props
	if scaleMult ~= 1.0 then
		widthStuds *= scaleMult
		heightStuds *= scaleMult
	end

	local part = Instance.new("Part")
	part.Name = "Prop_" .. kind
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1

	local baseCFrame: CFrame
	local face: Enum.NormalId
	if flatOnGround then
		if flatMicroDecor then
			-- Flat ground micro-decor (puddles, roots, torn carpets, ember cracks): Y=0.114, ZOffset=0.028 -> strictly below bridges (0.220) & shadows (0.290)!
			part.Size = Vector3.new(heightStuds, 0.016, widthStuds)
			baseCFrame = CFrame.new(wx, 0.114, wz) * CFrame.Angles(0, -math.pi * 0.5, 0)
		else
			-- Layer 1.0 bridge deck: Y = 0.228 (top 0.236, ZOffset 0.02 -> y_eff = 0.250)
			part.Size = Vector3.new(widthStuds, 0.016, heightStuds)
			baseCFrame = CFrame.new(wx, 0.228, wz) * CFrame.Angles(0, -math.pi * 0.5, 0)
		end
		face = Enum.NormalId.Top
	else
		part.Size = Vector3.new(widthStuds, heightStuds, 0.15)
		local yFactor = if isWindGrass then 0.38 else 0.44
		local pos = Vector3.new(wx, heightStuds * yFactor, wz)
		baseCFrame = CFrame.lookAt(pos, pos + PROP_FACE_VEC)
		face = Enum.NormalId.Front
	end
	part.CFrame = baseCFrame
	part.Parent = propsFolder

	-- Scale SurfaceGui resolution by 0.78x (-40% GPU SurfaceGui VRAM atlas footprint with identical on-screen crispness!)
	canvasW = math.floor(canvasW * 0.78)
	canvasH = math.floor(canvasH * 0.78)
	textSize = math.max(9, math.floor(textSize * 0.78 + 0.5))

	-- LightInfluence = 0 prevents nearby flickering PointLights from forcing per-frame SurfaceGui texture re-rasterization!
	local baseBright = if isWindGrass then 1.08 elseif kind == "bridge" then 1.15 else 1.15
	local baseZOff = if flatMicroDecor then 0.028 elseif kind == "bridge" then 0.02 else 0.0
	local baseGui, baseLabel = makePropSurface(part, "BaseSurface", face, canvasW, canvasH, 0, baseBright, baseZOff, textSize)
	if isWindGrass then
		baseLabel.TextStrokeTransparency = 0.45
		baseLabel.AnchorPoint = Vector2.new(0.5, 1.0)
		baseLabel.Position = UDim2.fromScale(0.5, 1.0)
	end
	if flatOnGround then
		baseLabel.TextYAlignment = Enum.TextYAlignment.Center
	end
	baseLabel.Text = baseText

	local canopyGui: SurfaceGui? = nil
	local canopyLabel: TextLabel? = nil
	if canopyText then
		local cg, cl = makePropSurface(part, "CanopySurface", face, canvasW, canvasH, 0.0, 1.16, 0.06, textSize)
		cl.Text = canopyText
		canopyGui = cg
		canopyLabel = cl
	end

	local shadowCore: Part? = nil

	local emissiveGui: SurfaceGui? = nil
	local emissiveLabel: TextLabel? = nil
	if emissiveText ~= nil then
		local emisBright = if kind == "guildhall" or kind == "crypt" or kind == "chapel" or kind == "stall" or kind == "stained_glass" then 3.1 elseif kind == "glow_shrooms" or kind == "ember_crack" then 2.8 else 4.2
		local emisZOff = if flatMicroDecor then 0.032 else 0.10
		local eg, el = makePropSurface(part, "EmissiveSurface", face, canvasW, canvasH, 0, emisBright, emisZOff, textSize)
		el.TextStrokeTransparency = 0.65
		el.Text = emissiveText
		emissiveGui = eg
		emissiveLabel = el
	end

	local pointLight: PointLight? = nil
	if lightColor then
		local pl = Instance.new("PointLight")
		pl.Name = "PropLight"
		pl.Color = lightColor
		pl.Range = lightRange
		pl.Brightness = lightBrightness
		pl.Shadows = false
		pl.Enabled = lightBrightness > 0.05
		pl.Parent = part
		pointLight = pl
	end

	local emitter: ParticleEmitter? = nil
	if hasEmberEmitter then
		local em = attachEmberEmitter(part, pal, if lightBrightness > 0.5 then 4 else 0)
		em.Enabled = lightBrightness > 0.5
		emitter = em
	end

	local markerGui: BillboardGui? = nil
	local markerLabel: TextLabel? = nil
	if markerGlyph then
		local bg = Instance.new("BillboardGui")
		bg.Name = "LandmarkMarker"
		bg.Adornee = part
		bg.AlwaysOnTop = true
		bg.Size = UDim2.fromOffset(30, 30)
		bg.StudsOffset = Vector3.new(0, heightStuds * 0.54, 0)
		bg.LightInfluence = 0
		bg.Brightness = 3.8
		bg.Parent = part

		local ml = Instance.new("TextLabel")
		ml.Size = UDim2.fromScale(1, 1)
		ml.BackgroundTransparency = 1
		ml.Font = Enum.Font.Code
		ml.TextSize = 22
		ml.TextColor3 = Color3.fromRGB(242, 198, 124)
		ml.TextStrokeTransparency = 0.15
		ml.TextStrokeColor3 = Color3.fromRGB(6, 8, 12)
		ml.Text = markerGlyph
		ml.Parent = bg

		markerGui = bg
		markerLabel = ml
	end

	local shadowPart: Part? = nil
	local shadowGui: SurfaceGui? = nil
	-- Soft cast shadows are baked directly into Layer 0 ground chunks (eliminates 85+ extra SurfaceGuis for locked 60 FPS!)

	return {
		kind = kind,
		landmarkId = landmarkId,
		wx = wx,
		wz = wz,
		widthStuds = widthStuds,
		heightStuds = heightStuds,
		part = part,
		shadowCore = shadowCore,
		shadowPart = shadowPart,
		shadowGui = shadowGui,
		baseGui = baseGui,
		baseLabel = baseLabel,
		canopyGui = canopyGui,
		canopyLabel = canopyLabel,
		emissiveGui = emissiveGui,
		emissiveLabel = emissiveLabel,
		markerGui = markerGui,
		markerLabel = markerLabel,
		pointLight = pointLight,
		baseLightBrightness = lightBrightness,
		lightPhase = (wx * 0.37 + wz * 0.51) % 6.28,
		emitter = emitter,
		canOcclude = canOcclude,
		isAnimated = isAnimated,
		isWindGrass = isWindGrass,
		isTreeSway = isTreeSway,
		scaleMult = scaleMult,
		flipX = flipX,
		baseCFrame = baseCFrame,
		bendAmount = 0,
		bendDirX = 0,
		bendDirZ = 0,
		lastWindPhase = 0,
		variant = v,
		extraColor = extraColor,
	}
end

return GothicPropFactory
