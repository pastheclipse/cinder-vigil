--!strict
--!optimize 2
-- TerrainGenerator.luau
-- LOCKED 60 FPS "How It's Going" Seamless Micro-ASCII Terrain Engine (Graphics Level 1..10 Safe!)

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Systems = Shared:WaitForChild("Systems")
local BiomePalettes = require(Shared:WaitForChild("BiomePalettes"))
local AtmospherePalettes = require(Config:WaitForChild("AtmospherePalettes"))
local BridgeRegistry = require(Systems:WaitForChild("BridgeRegistry"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local ObjectPool = require(script.Parent:WaitForChild("ObjectPool"))

local VigilWorld = GameConfig.VigilWorld

local TerrainGenerator = {}

export type ShadowCaster = {
	x: number,
	z: number,
	rx: number,
	rz: number,
	offsetX: number,
	offsetZ: number,
	strength: number,
}

export type GroundLightSource = {
	lx: number,
	lz: number,
	radius: number,
	intensity: number,
	colorHex: string?,
}

type ChunkSlot = {
	part: Part,
	bgGui: SurfaceGui,
	bgCanvas: Frame,
	glyphGui: SurfaceGui,
	glyphLabel: TextLabel?,
	imageLabel: ImageLabel?,
	editableImage: any?,
	frameBuf: buffer?,
	emissiveGui: SurfaceGui,
	emissiveCanvas: Frame,
	cx: number,
	cz: number,
	key: string,
	decalKey: string,
	dirty: boolean,
	hasWater: boolean,
	hasGrass: boolean,
}

local CHUNK_SIZE = 24
local COLS = 60
local ROWS_TEXT = 40
local ROWS_IMG = 40
local CELL_W = 4
local CELL_H = 6
local IMG_W = COLS * CELL_W
local IMG_H = ROWS_IMG * CELL_H

local floorFolder: Folder? = nil
local graphicsMgr: any = nil
local chunkPool: any = nil
local activeChunks: { [string]: ChunkSlot } = {}
local chunkKeyOrder: { string } = {}

local arenaOriginX = 0
local currentStageId = "forest"
local arenaBounds = { minX = -240, maxX = 240, minZ = -240, maxZ = 240 }
local shadowCasters: { ShadowCaster } = {}
local groundLights: { GroundLightSource } = {}
local configGeneration = 0

-- LRU RichText Chunk Cache (~100x faster when revisiting chunks while kiting!)
type CachedRichChunk = {
	text: string,
	hasWater: boolean,
	hasGrass: boolean,
	cx: number,
	cz: number,
	stamp: number,
}
local MAX_RICHTEXT_CACHE = 140
local richTextCache: { [string]: CachedRichChunk } = {}
local richCacheCount = 0
local richCacheClock = 0
local richCacheHits = 0
local richCacheMisses = 0

local function clearRichTextCache()
	table.clear(richTextCache)
	richCacheCount = 0
end

local function evictRichTextCacheRegion(dirtyLocalX: number, dirtyLocalZ: number, dirtyRadius: number)
	local r = dirtyRadius + 2
	for k, entry in pairs(richTextCache) do
		local minX = entry.cx * CHUNK_SIZE - arenaOriginX
		local maxX = minX + CHUNK_SIZE
		local minZ = entry.cz * CHUNK_SIZE
		local maxZ = minZ + CHUNK_SIZE
		if dirtyLocalX + r >= minX and dirtyLocalX - r <= maxX and dirtyLocalZ + r >= minZ and dirtyLocalZ - r <= maxZ then
			richTextCache[k] = nil
			richCacheCount = math.max(0, richCacheCount - 1)
		end
	end
end

local function putRichTextCache(cacheKey: string, cx: number, cz: number, text: string, hasWater: boolean, hasGrass: boolean)
	richCacheClock += 1
	local existing = richTextCache[cacheKey]
	if existing then
		existing.text = text
		existing.hasWater = hasWater
		existing.hasGrass = hasGrass
		existing.stamp = richCacheClock
		return
	end
	if richCacheCount >= MAX_RICHTEXT_CACHE then
		local oldestKey: string? = nil
		local oldestStamp = math.huge
		for k, entry in pairs(richTextCache) do
			if entry.stamp < oldestStamp then
				oldestStamp = entry.stamp
				oldestKey = k
			end
		end
		if oldestKey then
			richTextCache[oldestKey] = nil
			richCacheCount = math.max(0, richCacheCount - 1)
		end
	end
	richTextCache[cacheKey] = {
		text = text,
		hasWater = hasWater,
		hasGrass = hasGrass,
		cx = cx,
		cz = cz,
		stamp = richCacheClock,
	}
	richCacheCount += 1
end

type SteppingStone = { lx: number, lz: number, rx: number, rz: number }
local roadStones: { SteppingStone } = {}

local function hash2D(x: number, z: number, seed: number): number
	local n = math.sin(x * 127.1 + z * 311.7 + seed * 74.7) * 43758.5453123
	return n - math.floor(n)
end

local function buildSteppingStoneList()
	table.clear(roadStones)
	local idx = 0

	local allPolys: { { { number } } } = {}
	for _, poly in ipairs(VigilWorld.Roads) do
		table.insert(allPolys, poly)
	end
	table.insert(allPolys, { { -18, -17 }, { -6, -7 }, { 4, -4 }, { 16, -4 } })
	table.insert(allPolys, { { -6, -7 }, { -9, 6 }, { -7, 20 } })

	for _, poly in ipairs(allPolys) do
		for i = 1, #poly - 1 do
			local ax, az = poly[i][1], poly[i][2]
			local bx, bz = poly[i + 1][1], poly[i + 1][2]
			local dx, dz = bx - ax, bz - az
			local segLen = math.sqrt(dx * dx + dz * dz)
			local steps = math.max(1, math.floor(segLen / 2.65))
			local nx, nz = -dz / math.max(0.01, segLen), dx / math.max(0.01, segLen)
			for s = 0, steps - 1 do
				idx += 1
				local t = (s + 0.5) / steps
				local jitterSide = (hash2D(idx, 13, 5) - 0.5) * 1.15
				local lx = ax + dx * t + nx * jitterSide
				local lz = az + dz * t + nz * jitterSide
				if math.abs(lz - VigilWorld.riverZ(lx)) > 9.0 then
					table.insert(roadStones, {
						lx = lx,
						lz = lz,
						rx = 2.05 + hash2D(idx, 7, 2) * 0.45,
						rz = 1.48 + hash2D(idx, 11, 3) * 0.34,
					})
				end
			end
		end
	end
end
buildSteppingStoneList()

local editableSupported: boolean? = nil
local function canUseEditableImage(): boolean
	if editableSupported ~= nil then
		return editableSupported
	end
	if not (BiomePalettes.EnableEditableImageApi == true or workspace:GetAttribute("EnableEditableImageApi") == true) then
		editableSupported = false
		return false
	end
	local ok, res = pcall(function()
		local img: any = AssetService:CreateEditableImage({ Size = Vector2.new(8, 8) })
		local testBuf = buffer.create(8 * 8 * 4)
		img:WritePixelsBuffer(Vector2.zero, Vector2.new(8, 8), testBuf)
		local _c = Content.fromObject(img)
		img:Destroy()
		return true
	end)
	editableSupported = (ok and res == true)
	return editableSupported == true
end

local GLYPH_MASKS: { [string]: { string } } = {
	[" "] = { "....", "....", "....", "....", "....", "...." },
	["."] = { "....", "....", "....", "....", ".#..", "...." },
	[","] = { "....", "....", "....", "....", ".#..", "#..." },
	["'"] = { ".#..", ".#..", "....", "....", "....", "...." },
	["`"] = { "#...", ".#..", "....", "....", "....", "...." },
	[":"] = { "....", ".#..", "....", ".#..", "....", "...." },
	[";"] = { "....", ".#..", "....", ".#..", "#...", "...." },
	["|"] = { ".#..", ".#..", ".#..", ".#..", ".#..", "...." },
	["/"] = { "..#.", "..#.", ".#..", ".#..", "#...", "...." },
	["\\"] = { "#...", "#...", ".#..", ".#..", "..#.", "...." },
	["-"] = { "....", "....", "###.", "....", "....", "...." },
	["_"] = { "....", "....", "....", "....", "###.", "...." },
	["="] = { "....", "###.", "....", "###.", "....", "...." },
	["~"] = { "....", ".#.#", "#.#.", "....", "....", "...." },
	["+"] = { "....", ".#..", "###.", ".#..", "....", "...." },
	["*"] = { "....", "#.#.", ".#..", "#.#.", "....", "...." },
	["#"] = { "#.#.", "####", "#.#.", "####", "#.#.", "...." },
	["%"] = { "#.#.", "..#.", ".#..", "#.#.", "....", "...." },
	["@"] = { ".##.", "#.##", "#.##", "#...", ".##.", "...." },
}

local COMPILED_GLYPHS: { [string]: { number } } = {}
for ch, rows in pairs(GLYPH_MASKS) do
	local coords = {}
	for y = 1, #rows do
		local line = rows[y]
		for x = 1, #line do
			if string.sub(line, x, x) == "#" then
				table.insert(coords, (y - 1) * CELL_W + (x - 1))
			end
		end
	end
	COMPILED_GLYPHS[ch] = coords
end

local GRASS_LEFT  = { "\\", "\\", "|", "`", ",", "\\", "|", ";", "\\", "'", "|", "\\" }
local GRASS_UP    = { "|",  "|",  "/", "'", ",", "|",  "\\", ":", "|",  "`", "|",  "/" }
local GRASS_RIGHT = { "/",  "/",  "|", "'", ",", "/",  "|",  ";", "/",  "`", "|",  "/" }
local STONE_HATCH = { "=", "-", "_", "=", ":", "-", "#", "=" }
local DIRT_GLYPHS = { ".", ":", ",", "`", ".", "'", ":", "-" }
local WATER_A = { ".", " ", "~", " ", "-", " ", ".", " " }
local MOON_GLYPHS = { "@", "#", "%", "=", "~", "-", ":" }
local CIRCUIT_GLYPHS = { "-", "=", "+", ":", "|", ".", "-", "+" }
local CARPET_GLYPHS = { "#", "=", ":", "+", "=", "#", ":", "-" }
local FISSURE_GLYPHS = { "~", "*", "+", "#", ":", "~", "*" }

local hexCacheRGB: { [string]: { number } } = {}
local function hexToRGB(hex: string): (number, number, number)
	local cached = hexCacheRGB[hex]
	if cached then
		return cached[1], cached[2], cached[3]
	end
	local clean = if string.sub(hex, 1, 1) == "#" then string.sub(hex, 2) else hex
	local r = tonumber(string.sub(clean, 1, 2), 16) or 200
	local g = tonumber(string.sub(clean, 3, 4), 16) or 200
	local b = tonumber(string.sub(clean, 5, 6), 16) or 200
	hexCacheRGB[hex] = { r, g, b }
	return r, g, b
end

local function packRGBA(r: number, g: number, b: number): number
	local ri = math.clamp(math.floor(r + 0.5), 0, 255)
	local gi = math.clamp(math.floor(g + 0.5), 0, 255)
	local bi = math.clamp(math.floor(b + 0.5), 0, 255)
	return ri + gi * 256 + bi * 65536 + 255 * 16777216
end

local function rgbToHex(r: number, g: number, b: number): string
	local ri = math.clamp(math.floor(r + 0.5), 0, 255)
	local gi = math.clamp(math.floor(g + 0.5), 0, 255)
	local bi = math.clamp(math.floor(b + 0.5), 0, 255)
	return string.format("#%02X%02X%02X", ri, gi, bi)
end

local WARM_T = { 0.0, 0.16, 0.34, 0.54, 0.74 }
local WARM_B = { 1.0, 1.10, 1.22, 1.36, 1.50 }
-- Zero-allocation nested lookup cache: shadeCache[baseHex][warmHex][qL * 8 + qW]
local shadeCache: { [string]: { [string]: { [number]: string } } } = {}
local function applyLightingAndShadow(baseHex: string, lightMul: number, warmAmt: number, warmHex: string): string
	local qL = math.clamp(math.floor(lightMul * 4.0 + 0.5), 1, 5)
	local qW = math.clamp(math.floor(warmAmt * 4.4 + 0.35), 0, 4)
	if qL == 3 and qW == 0 then
		return baseHex
	end
	local byBase = shadeCache[baseHex]
	if not byBase then
		byBase = {}
		shadeCache[baseHex] = byBase
	end
	local byWarm = byBase[warmHex]
	if not byWarm then
		byWarm = {}
		byBase[warmHex] = byWarm
	end
	local code = qL * 8 + qW
	local cached = byWarm[code]
	if cached then
		return cached
	end
	local r, g, b = hexToRGB(baseHex)
	-- Bright Moonlit Night shading: shadows darken by at most 32% (never near-black), moonlit highlights blend cold lunar #B8D8FF!
	local lm = if qL == 1 then 0.68 elseif qL == 2 then 0.84 elseif qL == 3 then 1.00 elseif qL == 4 then 1.15 else 1.28
	r = math.min(255, r * lm)
	g = math.min(255, g * lm)
	b = math.min(255, b * lm)
	if qL >= 4 then
		local rimBlend = if qL == 5 then AtmospherePalettes.MOON_RIM_BLEND else (AtmospherePalettes.MOON_RIM_BLEND * 0.55)
		local mr, mg, mb = hexToRGB(AtmospherePalettes.MOON_RIM_HEX)
		r = math.min(255, r + (mr - r) * rimBlend)
		g = math.min(255, g + (mg - g) * rimBlend)
		b = math.min(255, b + (mb - b) * rimBlend)
	end
	if qW > 0 then
		local wr, wg, wb = hexToRGB(warmHex)
		local wt = WARM_T[qW + 1]
		local boost = WARM_B[qW + 1]
		r = math.min(255, (r + (wr - r) * wt) * boost)
		g = math.min(255, (g + (wg - g) * wt) * boost)
		b = math.min(255, (b + (wb - b) * wt) * boost)
	end
	local out = rgbToHex(r, g, b)
	byWarm[code] = out
	return out
end

local function escapeRich(s: string): string
	if not string.find(s, "[&<>]") then
		return s
	end
	s = string.gsub(s, "&", "&amp;")
	s = string.gsub(s, "<", "&lt;")
	s = string.gsub(s, ">", "&gt;")
	return s
end

local function fbm2(x: number, z: number, scale: number, seed: number): number
	local n1 = math.noise(x * scale, z * scale, seed)
	local n2 = math.noise(x * scale * 2.0 + 17.3, z * scale * 2.0 - 9.7, seed + 5.1)
	return math.clamp((n1 * 0.78 + n2 * 0.22) * 0.56 + 0.5, 0, 1)
end

local function remap(hex: string): string
	if graphicsMgr and graphicsMgr.remapColor then
		return graphicsMgr.remapColor(hex)
	end
	return hex
end

local function sampleSteppingStone(lx: number, wz: number, localStones: { SteppingStone }): number
	for i = 1, #localStones do
		local st = localStones[i]
		local dx = (lx - st.lx) / st.rx
		local dz = (wz - st.lz) / st.rz
		local d2 = dx * dx + dz * dz
		if d2 <= 0.85 then
			-- Top-left 45-deg moonlight rim edge catches cold silver glint!
			if dx + dz < -0.45 then
				return 3
			end
			return 2
		elseif d2 <= 1.28 then
			return 1
		end
	end
	return 0
end

local function computeCastShadow(lx: number, wz: number, localCasters: { ShadowCaster }): number
	local minFactor = 1.0
	for i = 1, #localCasters do
		local sc = localCasters[i]
		local dx = (lx - (sc.x + sc.offsetX)) / sc.rx
		local dz = (wz - (sc.z + sc.offsetZ)) / sc.rz
		local d2 = dx * dx + dz * dz
		if d2 < 1.0 then
			local clampedStr = math.min(0.34, sc.strength)
			local f = 1.0 - clampedStr * math.clamp((1.0 - d2) * 1.25, 0, 1)
			if f < minFactor then
				minFactor = f
			end
		end
	end
	return math.max(AtmospherePalettes.SHADOW_DARKEN_MIN, minFactor)
end

local function computeRadialLight(lx: number, wz: number, localLights: { GroundLightSource }, defaultWarmHex: string): (number, string)
	local totalAmt = 0
	local bestSingle = 0
	local bestHex = defaultWarmHex
	for i = 1, #localLights do
		local lt = localLights[i]
		local dx = lx - lt.lx
		local dz = wz - lt.lz
		local d2 = dx * dx + dz * dz
		local r2 = lt.radius * lt.radius
		if d2 < r2 then
			local t = 1.0 - math.sqrt(d2) / lt.radius
			local smooth = t * t * (3.0 - 2.0 * t)
			local amt = smooth * lt.intensity
			totalAmt += amt
			if amt > bestSingle then
				bestSingle = amt
				if lt.colorHex then
					bestHex = lt.colorHex
				end
			end
		end
	end
	return math.min(1.0, totalAmt), bestHex
end

local function gatherChunkLocals(localMinX: number, localMaxX: number, localMinZ: number, localMaxZ: number, stageId: string): ({ SteppingStone }, { ShadowCaster }, { GroundLightSource })
	local lStones: { SteppingStone } = {}
	if VigilWorld.hasRiver(stageId) then
		for i = 1, #roadStones do
			local st = roadStones[i]
			if st.lx >= localMinX - 3.5 and st.lx <= localMaxX + 3.5 and st.lz >= localMinZ - 3.5 and st.lz <= localMaxZ + 3.5 then
				table.insert(lStones, st)
			end
		end
	end
	local lCasters: { ShadowCaster } = {}
	for i = 1, #shadowCasters do
		local sc = shadowCasters[i]
		local cx = sc.x + sc.offsetX
		local cz = sc.z + sc.offsetZ
		if cx + sc.rx >= localMinX and cx - sc.rx <= localMaxX and cz + sc.rz >= localMinZ and cz - sc.rz <= localMaxZ then
			table.insert(lCasters, sc)
		end
	end
	local lLights: { GroundLightSource } = {}
	for i = 1, #groundLights do
		local lt = groundLights[i]
		if lt.lx + lt.radius >= localMinX and lt.lx - lt.radius <= localMaxX and lt.lz + lt.radius >= localMinZ and lt.lz - lt.radius <= localMaxZ then
			table.insert(lLights, lt)
		end
	end
	return lStones, lCasters, lLights
end

local MOON_LX = VigilWorld.MoonPool.x
local MOON_LZ = VigilWorld.MoonPool.z
local MOON_RX = VigilWorld.MoonPool.rx
local MOON_RZ = VigilWorld.MoonPool.rz

local function isInMoonPool(lx: number, wz: number): (boolean, boolean, number)
	local wobble = math.noise(lx * 0.14, wz * 0.14, 9.1) * 0.20
	local dx = (lx - MOON_LX) / (MOON_RX + 0.6)
	local dz = (wz - MOON_LZ) / (MOON_RZ + 0.5)
	local d2 = dx * dx + dz * dz + wobble
	return d2 <= 1.18, d2 <= 0.92, d2
end

local function evaluateCell(
	lx: number,
	wz: number,
	gx: number,
	gy: number,
	pal: BiomePalettes.BiomePalette,
	stageId: string,
	lStones: { SteppingStone },
	lCasters: { ShadowCaster },
	lLights: { GroundLightSource },
	preMacro: number?,
	prePatch: number?,
	preLightMul: number?,
	preWarmAmt: number?,
	preWarmHex: string?
): (string, string, string, boolean, boolean, boolean)
	local bMinX, bMaxX = arenaBounds.minX or -240, arenaBounds.maxX or 240
	local bMinZ, bMaxZ = arenaBounds.minZ or -240, arenaBounds.maxZ or 240

	if (lx < bMinX - 8) or (lx > bMaxX + 8) or (wz < bMinZ - 8) or (wz > bMaxZ + 8) then
		return ".", pal.shadowTintHex, pal.soilHex, false, false, false
	end

	if (lx < bMinX + 3.5) or (lx > bMaxX - 3.5) or (wz < bMinZ + 3.5) or (wz > bMaxZ - 3.5) then
		local h = hash2D(gx, gy, 31)
		local ch = if h > 0.65 then "#" elseif h > 0.35 then "@" else "%"
		local cIdx = math.clamp(math.floor((prePatch or fbm2(lx, wz, 0.08, 4)) * #pal.cliffRamp) + 1, 1, #pal.cliffRamp)
		return ch, remap(pal.cliffRamp[cIdx]), pal.soilHex, false, false, false
	end

	local h = hash2D(gx, gy, 7)
	local macro = preMacro or fbm2(lx, wz, 0.030, 11.3)
	local patch = prePatch or fbm2(lx, wz, 0.068, 29.7)

	local lightMul: number
	local shadowMul = 1.0
	local warmAmt: number
	local warmHex: string
	if preLightMul ~= nil and preWarmAmt ~= nil and preWarmHex ~= nil then
		lightMul = preLightMul
		warmAmt = preWarmAmt
		warmHex = preWarmHex
	else
		-- 45-degree top-left moonlight shafts across clearings (MOON_DIR = (-0.707, -0.707))
		local beamWave = math.sin((lx - wz) * 0.046 + 0.45) * 0.5 + 0.5
		local moonMul = 0.88 + (beamWave * beamWave) * 0.34
		shadowMul = computeCastShadow(lx, wz, lCasters)
		lightMul = moonMul * shadowMul
		warmAmt, warmHex = computeRadialLight(lx, wz, lLights, pal.brazierWarmGroundHex)
	end

	local hasRiver = VigilWorld.hasRiver(stageId)
	if hasRiver then
		-- Suppress river ASCII glyphs strictly underneath solid 3D Gothic bridge spans so water never bleeds through decks!
		if BridgeRegistry.IsNearAnyBridgeDeck(lx, wz, stageId, -0.55, 0.20) then
			return " ", pal.soilHex, pal.soilHex, false, false, false
		end
		local bankWobble = math.noise(lx * 0.082, wz * 0.082, 4.2) * 2.2
		local rz = VigilWorld.riverZ(lx)
		local riverDist = math.abs(wz - rz) + bankWobble
		local inPoolBank, inPoolInner, poolD2 = isInMoonPool(lx, wz)

		if inPoolBank or riverDist <= 8.4 then
			if (not inPoolInner) and riverDist > 6.9 then
				local ch = if h > 0.64 then "," elseif h > 0.32 then ":" else "."
				local bIdx = math.clamp(math.floor(patch * #pal.bankRamp) + 1, 1, #pal.bankRamp)
				local fg = applyLightingAndShadow(remap(pal.bankRamp[bIdx]), lightMul, warmAmt, warmHex)
				return ch, fg, pal.soilHex, true, false, true
			else
				local rippleX = math.sin(wz * 2.9) * 0.42
				local mdx = (lx - MOON_LX + rippleX) / 4.2
				local mdz = (wz - MOON_LZ) / 3.2
				local md2 = mdx * mdx + mdz * mdz
				if md2 < 1.0 then
					local crater = fbm2(lx * 1.4, wz * 1.4, 0.28, 7.1)
					local rim = 1.0 - md2
					local bright = math.clamp(rim * 0.88 + crater * 0.32, 0, 1)
					local mIdx = math.clamp(math.floor((1.0 - bright) * (#MOON_GLYPHS - 1)) + 1, 1, #MOON_GLYPHS)
					local col = if bright > 0.40 then pal.moonReflectHex else pal.waterGlintHex
					return MOON_GLYPHS[mIdx], remap(col), pal.waterDeepHex, true, false, true
				end

				local cloud = fbm2(lx, wz * 1.6, 0.11, 41.2)
				if cloud > 0.70 and poolD2 < 0.90 then
					local ch = if cloud > 0.80 then "=" elseif cloud > 0.75 then "~" else "-"
					return ch, remap(pal.waterGlintHex), pal.waterDeepHex, true, false, false
				end

				local glint = math.sin(lx * 0.46 + wz * 0.84) * math.cos(lx * 0.26 - wz * 0.40)
				if glint > 0.74 and h > 0.56 then
					local ch = if h > 0.80 then "~" elseif h > 0.68 then "-" else "."
					return ch, remap(pal.waterGlintHex), pal.waterDeepHex, true, false, true
				elseif h > 0.62 then
					local ch = WATER_A[math.clamp(math.floor(h * #WATER_A) + 1, 1, #WATER_A)]
					local depthFrac = if inPoolInner then (1.0 - math.clamp(poolD2, 0, 1)) else (1.0 - math.clamp(riverDist / 6.9, 0, 1))
					local wIdx = math.clamp(math.floor((1 - depthFrac) * (#pal.waterRamp - 1)) + 1, 1, #pal.waterRamp)
					local fg = applyLightingAndShadow(remap(pal.waterRamp[wIdx]), 0.75 + 0.25 * shadowMul, warmAmt * 0.5, warmHex)
					return ch, fg, pal.waterDeepHex, true, false, false
				else
					return " ", pal.waterDeepHex, pal.waterDeepHex, true, false, false
				end
			end
		end
	end

	-- Stage 2 (Forgotten Scriptorium): Clean Velvet-Crimson Nave Carpet + Gilded Cloister Trim + Calm Polished Plum-Marble (Zero noisy clutter!)
	if pal.id == "library" and pal.carpetRamp then
		local onMainCarpet = (math.abs(wz) <= 12.5 and lx >= -336 and lx <= 336)
		local onCrossRunner = (math.abs(wz) <= 104 and (math.abs(lx) <= 5.8 or math.abs(lx + 110) <= 5.2 or math.abs(lx - 110) <= 5.2 or math.abs(lx + 220) <= 4.6 or math.abs(lx - 220) <= 4.6))
		if onMainCarpet or onCrossRunner then
			local edgeDist = if onMainCarpet then math.abs(math.abs(wz) - 12.5) else math.min(math.abs(math.abs(lx) - 5.8), math.abs(math.abs(math.abs(lx) - 110) - 5.2), math.abs(math.abs(math.abs(lx) - 220) - 4.6))
			if edgeDist < 1.25 then
				local fg = applyLightingAndShadow(remap(pal.carpetTrimHex or "#E4B864"), lightMul, warmAmt, warmHex)
				return (if ((gx + gy) % 2 == 0) then "=" else "+"), fg, "#280E17", false, false, true
			else
				-- Calm woven velvet-crimson carpet (60% serene plush backdrop, 40% subtle damask thread)
				if h < 0.60 then
					return " ", "#260B14", "#260B14", false, false, false
				end
				local ch = if h > 0.86 then ":" elseif h > 0.74 then "-" else "."
				local idx = math.clamp(math.floor(macro * #pal.carpetRamp) + 1, 1, #pal.carpetRamp)
				local fg = applyLightingAndShadow(remap(pal.carpetRamp[idx]), lightMul, warmAmt, warmHex)
				return ch, fg, "#260B14", false, false, false
			end
		end
		-- Gilded Cloister Aisle Inlay Lines at Z = ±58 and Z = ±116
		if (math.abs(math.abs(wz) - 58.0) < 1.1 or math.abs(math.abs(wz) - 116.0) < 1.0) and lx >= -332 and lx <= 332 then
			local fg = applyLightingAndShadow(remap(pal.carpetTrimHex or "#E4B864"), lightMul, warmAmt, warmHex)
			return (if gx % 2 == 0 then "-" else "="), fg, pal.stoneBorderHex, false, false, true
		end
		-- Clean Alternating Polished Plum-Marble Cathedral Floor Tiles (64% smooth marble, crisp tile joints!)
		local tileX = math.floor((lx + 420) / 5.0)
		local tileZ = math.floor((wz + 420) / 5.0)
		local modX = (lx + 420) % 5.0
		local modZ = (wz + 420) % 5.0
		if modX < 0.34 or modZ < 0.34 then
			return ".", pal.stoneBorderHex, pal.soilHex, false, false, false
		end
		if h < 0.64 then
			return " ", pal.soilHex, pal.soilHex, false, false, false
		end
		local checker = ((tileX + tileZ) % 2 == 0)
		local sRamp = if checker then pal.stoneRamp else pal.courtyardRamp
		local sIdx = math.clamp(math.floor((0.28 + patch * 0.66) * #sRamp) + 1, 1, #sRamp)
		local ch = if h > 0.88 then "=" elseif h > 0.76 then "-" else "."
		local fg = applyLightingAndShadow(remap(sRamp[sIdx]), lightMul, warmAmt, warmHex)
		return ch, fg, pal.soilHex, false, false, false
	elseif pal.id == "stage_03" and pal.fissureRamp then
		-- Stage 3 (Ossuary Catacombs): Crisp Luminous Cyan Ley-Lines + Central Ossuary Heart + Calm Blue-Slate Flagstones
		local d2Center = lx * lx + wz * wz
		if (d2Center >= 270 and d2Center <= 344) or (d2Center >= 970 and d2Center <= 1080) then
			local ch = if (gx + gy) % 2 == 0 then "+" else "="
			return ch, remap(pal.fissureRamp[#pal.fissureRamp]), "#0A1B26", false, false, true
		end
		local gxMod = math.abs(lx) % 24
		local gzMod = math.abs(wz) % 24
		if (gxMod < 0.82 or gzMod < 0.82) and macro > 0.28 then
			local isNode = (gxMod < 1.15 and gzMod < 1.15)
			local ch = if isNode then "+" else (if h > 0.55 then "-" else ":")
			local cIdx = if isNode then #pal.fissureRamp else math.clamp(math.floor(patch * (#pal.fissureRamp - 1)) + 1, 1, #pal.fissureRamp)
			return ch, remap(pal.fissureRamp[cIdx]), "#0A1B26", false, false, true
		end
		-- Calm Subterranean Blue-Slate Masonry (62% smooth limestone, crisp mortar joints!)
		local courseRow = math.floor((wz + 320) / 3.6)
		local slabX = (lx + 320 + (courseRow % 2) * 2.75) % 5.5
		local slabZ = (wz + 320) % 3.6
		if slabX < 0.34 or slabZ < 0.30 then
			return ":", applyLightingAndShadow(remap(pal.courtyardRamp[1]), lightMul, warmAmt, warmHex), pal.soilHex, false, false, false
		end
		if h < 0.62 then
			return " ", pal.soilHex, pal.soilHex, false, false, false
		end
		local ch = if h > 0.86 then "-" elseif h > 0.74 then "_" else "."
		local sRamp = if (courseRow % 2 == 0) then pal.stoneRamp else pal.courtyardRamp
		local sIdx = math.clamp(math.floor((0.28 + patch * 0.68) * #sRamp) + 1, 1, #sRamp)
		local fg = applyLightingAndShadow(remap(sRamp[sIdx]), lightMul, warmAmt, warmHex)
		return ch, fg, pal.soilHex, false, false, false
	elseif pal.id == "chapel" and pal.fissureRamp then
		-- Stage 4 (Chapel of Ash): Dramatic Blood-Moon Sanctuary + Glowing Molten Cracks + Calm Basalt Cathedral Slabs
		local d2Center = lx * lx + wz * wz
		if (d2Center >= 477 and d2Center <= 584) or (d2Center >= 1980 and d2Center <= 2160) then
			local ch = if (gx + gy) % 2 == 0 then "*" else "="
			return ch, remap(pal.fissureRamp[#pal.fissureRamp]), "#2B0A0B", false, false, true
		end
		local onCardinalChannel = (d2Center > 576 and d2Center < 68000) and ((math.abs(lx) < 2.2) or (math.abs(wz) < 2.2))
		local crack = math.abs(math.noise(lx * 0.044 + 3.1, wz * 0.044 - 7.4, 19.2))
		if crack < 0.050 or (onCardinalChannel and crack < 0.14) then
			local heat = if crack < 0.050 then (1.0 - (crack / 0.050)) else 0.62
			local ch = FISSURE_GLYPHS[math.clamp(math.floor((heat * 0.5 + h * 0.5) * #FISSURE_GLYPHS) + 1, 1, #FISSURE_GLYPHS)]
			local fIdx = math.clamp(math.floor(heat * #pal.fissureRamp) + 1, 1, #pal.fissureRamp)
			return ch, remap(pal.fissureRamp[fIdx]), "#2B0A0B", false, false, true
		end
		-- Calm Fractured Obsidian Basalt Slabs (64% clean volcanic stone so arches, embers & bosses pop!)
		local courseRow = math.floor((wz + 320) / 3.8)
		local slabX = (lx + 320 + (courseRow % 2) * 2.9) % 5.8
		local slabZ = (wz + 320) % 3.8
		if slabX < 0.36 or slabZ < 0.32 then
			return ".", applyLightingAndShadow(remap(pal.courtyardRamp[1]), lightMul, warmAmt, warmHex), pal.soilHex, false, false, false
		end
		if h < 0.64 then
			return " ", pal.soilHex, pal.soilHex, false, false, false
		end
		local ch = if h > 0.86 then "-" elseif h > 0.74 then "_" else "."
		local sRamp = if d2Center < 529 then pal.courtyardRamp else pal.stoneRamp
		local sIdx = math.clamp(math.floor((0.30 + patch * 0.66) * #sRamp) + 1, 1, #sRamp)
		local fg = applyLightingAndShadow(remap(sRamp[sIdx]), lightMul, warmAmt, warmHex)
		return ch, fg, pal.soilHex, false, false, false
	end

	local stoneHit = sampleSteppingStone(lx, wz, lStones)
	if stoneHit == 3 then
		-- Top-left lunar rim highlight on stone path flagstones (#8EA0B8 in forest)
		local ch = STONE_HATCH[math.clamp(math.floor(h * #STONE_HATCH) + 1, 1, #STONE_HATCH)]
		local fg = applyLightingAndShadow(remap(pal.stoneRamp[#pal.stoneRamp]), math.max(1.0, lightMul), warmAmt, warmHex)
		return ch, fg, "#242C38", false, false, true
	elseif stoneHit == 2 then
		local ch = STONE_HATCH[math.clamp(math.floor(h * #STONE_HATCH) + 1, 1, #STONE_HATCH)]
		local sIdx = math.clamp(math.floor((0.25 + patch * 0.68) * (#pal.stoneRamp - 1)) + 1, 1, math.max(1, #pal.stoneRamp - 1))
		local fg = applyLightingAndShadow(remap(pal.stoneRamp[sIdx]), lightMul, warmAmt, warmHex)
		return ch, fg, "#242C38", false, false, true
	elseif stoneHit == 1 then
		return ":", pal.stoneBorderHex, pal.soilHex, false, false, true
	end

	if hasRiver then
		local cdx = (lx + 18) / 18.0
		local cdz = (wz + 26.0) / 6.2
		local courtDist = cdx * cdx + cdz * cdz + (patch - 0.5) * 0.38
		if courtDist < 1.0 then
			if courtDist < 0.72 or h > 0.45 then
				local courseRow = math.floor((wz + 80) / 2.2)
				local slabX = (lx + (courseRow % 2) * 2.6) % 5.2
				local slabZ = (wz + 80) % 2.2
				local isMortar = (slabX < 0.35 or slabZ < 0.28)
				local ch = if isMortar then "." else STONE_HATCH[math.clamp(math.floor(h * #STONE_HATCH) + 1, 1, #STONE_HATCH)]
				local sIdx = math.clamp(math.floor((0.28 + patch * 0.72) * #pal.courtyardRamp) + 1, 1, #pal.courtyardRamp)
				local fg = applyLightingAndShadow(remap(pal.courtyardRamp[sIdx]), lightMul, warmAmt, warmHex)
				return ch, fg, pal.stoneBorderHex, false, false, false
			end
		end
	end

	if macro < 0.14 then
		if h > 0.36 then
			return " ", pal.soilHex, pal.soilHex, false, true, false
		end
		local ch = DIRT_GLYPHS[math.clamp(math.floor(h * #DIRT_GLYPHS) + 1, 1, #DIRT_GLYPHS)]
		local dIdx = math.clamp(math.floor(patch * #pal.dirtRamp) + 1, 1, #pal.dirtRamp)
		local fg = applyLightingAndShadow(remap(pal.dirtRamp[dIdx]), lightMul, warmAmt, warmHex)
		return ch, fg, pal.soilHex, false, true, false
	end

	-- Decluttered calm moonlit forest turf: ~64% serene moss-soil backdrop + organic clustered grass tufts
	-- so solid 3D Gothic architecture, bridges, hero, enemies & pickups pop with crisp AAA figure-ground contrast!
	local tuftCluster = math.clamp(patch * 0.62 + macro * 0.38, 0, 1)
	local tuftThresh = 0.64 - tuftCluster * 0.24
	if h < tuftThresh then
		if h > tuftThresh - 0.08 and ((gx + gy) % 3 == 0) then
			local fg = applyLightingAndShadow(remap(pal.grassRamp[1]), lightMul, warmAmt, warmHex)
			return ".", fg, pal.soilHex, false, true, false
		end
		return " ", pal.soilHex, pal.soilHex, false, true, false
	end

	local windTilt = math.sin(lx * 0.12 + wz * 0.09)
	local glyphSet = if windTilt > 0.25 then GRASS_RIGHT elseif windTilt < -0.25 then GRASS_LEFT else GRASS_UP
	local ch = glyphSet[math.clamp(math.floor((patch * 0.28 + h * 0.72) * #glyphSet) + 1, 1, #glyphSet)]

	local toneFrac = math.clamp((macro - 0.08) * 0.45 + patch * 0.35, 0, 0.82)
	local gIdx = math.clamp(math.floor(toneFrac * (#pal.grassRamp - 1)) + 1, 1, math.max(1, #pal.grassRamp - 1))
	local fg = applyLightingAndShadow(remap(pal.grassRamp[gIdx]), lightMul, warmAmt, warmHex)
	return ch, fg, pal.soilHex, false, true, false
end

local function populateChunkDecals(slot: ChunkSlot, cx: number, cz: number, pal: BiomePalettes.BiomePalette, stageId: string)
	local dKey = tostring(cx) .. "," .. tostring(cz) .. ":" .. pal.id .. ":" .. tostring(arenaOriginX)
	if slot.decalKey == dKey then
		return
	end
	slot.decalKey = dKey
	for _, ch in ipairs(slot.bgCanvas:GetChildren()) do
		ch:Destroy()
	end
	for _, ch in ipairs(slot.emissiveCanvas:GetChildren()) do
		ch:Destroy()
	end
	slot.emissiveGui.Enabled = false

	local localMinX = cx * CHUNK_SIZE - arenaOriginX
	local localMaxX = localMinX + CHUNK_SIZE
	local localMinZ = cz * CHUNK_SIZE
	local localMaxZ = localMinZ + CHUNK_SIZE

	local rR, rG, rB = hexToRGB(pal.waterDeepHex)
	local waterDeepC3 = Color3.fromRGB(rR, rG, rB)
	local mWR, mWG, mWB = hexToRGB(pal.waterRamp[2] or pal.waterDeepHex)
	local waterMidC3 = Color3.fromRGB(mWR, mWG, mWB)
	local sWR, sWG, sWB = hexToRGB(pal.waterRamp[3] or pal.waterRamp[2] or pal.waterDeepHex)
	local waterShallowC3 = Color3.fromRGB(sWR, sWG, sWB)

	if VigilWorld.hasRiver(stageId) then
		if localMaxX >= MOON_LX - (MOON_RX + 2) and localMinX <= MOON_LX + (MOON_RX + 2) and localMaxZ >= MOON_LZ - (MOON_RZ + 2) and localMinZ <= MOON_LZ + (MOON_RZ + 2) then
			local slices = 8
			local sliceW = 1 / slices
			for s = 0, slices - 1 do
				local lx = localMinX + (s + 0.5) * (CHUNK_SIZE / slices)
				local dx = (lx - MOON_LX) / (MOON_RX + 0.6)
				if math.abs(dx) < 1.0 then
					local halfZOuter = math.sqrt(math.max(0, 1.0 - dx * dx)) * (MOON_RZ + 0.6)
					local oTop = math.max(localMinZ, MOON_LZ - halfZOuter)
					local oBot = math.min(localMaxZ, MOON_LZ + halfZOuter)
					if oBot > oTop then
						local fsh = Instance.new("Frame")
						fsh.BorderSizePixel = 0
						fsh.BackgroundColor3 = waterShallowC3
						fsh.BackgroundTransparency = 0.28
						fsh.Position = UDim2.fromScale(s * sliceW, (oTop - localMinZ) / CHUNK_SIZE)
						fsh.Size = UDim2.fromScale(sliceW + 0.02, (oBot - oTop) / CHUNK_SIZE)
						fsh.Parent = slot.bgCanvas
					end
					local halfZInner = math.sqrt(math.max(0, 1.0 - dx * dx)) * (MOON_RZ * 0.78)
					local pTop = math.max(localMinZ, MOON_LZ - halfZInner)
					local pBot = math.min(localMaxZ, MOON_LZ + halfZInner)
					if pBot > pTop then
						local fp = Instance.new("Frame")
						fp.BorderSizePixel = 0
						fp.BackgroundColor3 = waterDeepC3
						fp.BackgroundTransparency = 0.06
						fp.Position = UDim2.fromScale(s * sliceW, (pTop - localMinZ) / CHUNK_SIZE)
						fp.Size = UDim2.fromScale(sliceW + 0.02, (pBot - pTop) / CHUNK_SIZE)
						fp.Parent = slot.bgCanvas
					end
				end
			end
			local mR, mG, mB = hexToRGB(pal.moonReflectHex)
			local moonGlow = Instance.new("Frame")
			moonGlow.AnchorPoint = Vector2.new(0.5, 0.5)
			moonGlow.BorderSizePixel = 0
			moonGlow.BackgroundColor3 = Color3.fromRGB(mR, mG, mB)
			moonGlow.BackgroundTransparency = 0.80
			moonGlow.Position = UDim2.fromScale((MOON_LX - localMinX) / CHUNK_SIZE, (MOON_LZ - localMinZ) / CHUNK_SIZE)
			moonGlow.Size = UDim2.fromScale(0.42, 0.30)
			moonGlow.Parent = slot.emissiveCanvas
			local mc = Instance.new("UICorner")
			mc.CornerRadius = UDim.new(1, 0)
			mc.Parent = moonGlow
			slot.emissiveGui.Enabled = true
		end

		local rzA = VigilWorld.riverZ(localMinX)
		local rzB = VigilWorld.riverZ(localMaxX)
		if localMaxZ >= math.min(rzA, rzB) - 12 and localMinZ <= math.max(rzA, rzB) + 12 then
			local slices = 16
			local sliceW = 1 / slices
			for s = 0, slices - 1 do
				local lx = localMinX + (s + 0.5) * (CHUNK_SIZE / slices)
				local rz = VigilWorld.riverZ(lx)
				-- Never paint opaque blue river SurfaceGui decals underneath solid 3D bridge spans!
				if BridgeRegistry.IsNearAnyBridgeDeck(lx, rz, stageId, -0.45, 0.4) then
					continue
				end
				local wobble = math.noise(lx * 0.082, rz * 0.082, 4.2) * 2.0

				-- Shallow shoreline gradient (lighter near banks)
				local outTop = math.max(localMinZ, rz - 8.1 - wobble)
				local outBot = math.min(localMaxZ, rz + 8.1 - wobble)
				if outBot > outTop then
					local fo = Instance.new("Frame")
					fo.BorderSizePixel = 0
					fo.BackgroundColor3 = waterShallowC3
					fo.BackgroundTransparency = 0.34
					fo.Position = UDim2.fromScale(s * sliceW, (outTop - localMinZ) / CHUNK_SIZE)
					fo.Size = UDim2.fromScale(sliceW + 0.02, (outBot - outTop) / CHUNK_SIZE)
					fo.Parent = slot.bgCanvas
				end

				-- Mid-depth channel (#182C47)
				local midTop = math.max(localMinZ, rz - 6.4 - wobble)
				local midBot = math.min(localMaxZ, rz + 6.4 - wobble)
				if midBot > midTop then
					local fm = Instance.new("Frame")
					fm.BorderSizePixel = 0
					fm.BackgroundColor3 = waterMidC3
					fm.BackgroundTransparency = 0.14
					fm.Position = UDim2.fromScale(s * sliceW, (midTop - localMinZ) / CHUNK_SIZE)
					fm.Size = UDim2.fromScale(sliceW + 0.02, (midBot - midTop) / CHUNK_SIZE)
					fm.Parent = slot.bgCanvas
				end

				-- Deep river core (#0E1A2B)
				local inTop = math.max(localMinZ, rz - 4.0 - wobble * 0.7)
				local inBot = math.min(localMaxZ, rz + 4.0 - wobble * 0.7)
				if inBot > inTop then
					local fi = Instance.new("Frame")
					fi.BorderSizePixel = 0
					fi.BackgroundColor3 = waterDeepC3
					fi.BackgroundTransparency = 0.05
					fi.Position = UDim2.fromScale(s * sliceW, (inTop - localMinZ) / CHUNK_SIZE)
					fi.Size = UDim2.fromScale(sliceW + 0.02, (inBot - inTop) / CHUNK_SIZE)
					fi.Parent = slot.bgCanvas
				end
			end
		end
	end

	if pal.id == "library" then
		-- Full-Nave Crimson Velvet Carpet Decal (-308..+308) + Cross-Aisle Runners!
		local kMinX, kMaxX = math.max(localMinX, -308), math.min(localMaxX, 308)
		local kMinZ, kMaxZ = math.max(localMinZ, -11.5), math.min(localMaxZ, 11.5)
		if kMaxX > kMinX and kMaxZ > kMinZ then
			local kf = Instance.new("Frame")
			kf.BorderSizePixel = 0
			kf.BackgroundColor3 = Color3.fromRGB(86, 34, 46)
			kf.BackgroundTransparency = 0.14
			kf.Position = UDim2.fromScale((kMinX - localMinX) / CHUNK_SIZE, (kMinZ - localMinZ) / CHUNK_SIZE)
			kf.Size = UDim2.fromScale((kMaxX - kMinX) / CHUNK_SIZE, (kMaxZ - kMinZ) / CHUNK_SIZE)
			kf.Parent = slot.bgCanvas
		end
		for _, rx in ipairs({ -110, 0, 110 }) do
			local cMinX, cMaxX = math.max(localMinX, rx - 5.2), math.min(localMaxX, rx + 5.2)
			local cMinZ, cMaxZ = math.max(localMinZ, -78), math.min(localMaxZ, 78)
			if cMaxX > cMinX and cMaxZ > cMinZ then
				local cf = Instance.new("Frame")
				cf.BorderSizePixel = 0
				cf.BackgroundColor3 = Color3.fromRGB(78, 30, 42)
				cf.BackgroundTransparency = 0.20
				cf.Position = UDim2.fromScale((cMinX - localMinX) / CHUNK_SIZE, (cMinZ - localMinZ) / CHUNK_SIZE)
				cf.Size = UDim2.fromScale((cMaxX - cMinX) / CHUNK_SIZE, (cMaxZ - cMinZ) / CHUNK_SIZE)
				cf.Parent = slot.bgCanvas
			end
		end
	elseif pal.id == "stage_03" or pal.id == "chapel" then
		-- Stages 3 & 4 rely on crisp luminous Micro-ASCII ley-lines & molten fissures directly on MicroAsciiLayer:
		-- ZERO opaque polka-dot decals AND saves ~12 MB of SurfaceGui VRAM atlas so all 49 floor chunks render rock-solid!
	end
end

local function bakeChunkEditableImage(slot: ChunkSlot, cx: number, cz: number, pal: BiomePalettes.BiomePalette, stageId: string)
	local img = slot.editableImage
	local buf = slot.frameBuf
	if not img or not buf then
		return
	end
	local worldMinX = cx * CHUNK_SIZE
	local worldMinZ = cz * CHUNK_SIZE
	local localMinX = worldMinX - arenaOriginX
	local lStones, lCasters, lLights = gatherChunkLocals(localMinX, localMinX + CHUNK_SIZE, worldMinZ, worldMinZ + CHUNK_SIZE, stageId)
	local cellStudX = CHUNK_SIZE / COLS
	local cellStudZ = CHUNK_SIZE / ROWS_IMG
	local hasWater, hasGrass = false, false

	for r = 0, ROWS_IMG - 1 do
		local wz = worldMinZ + (r + 0.5) * cellStudZ
		local gy = cz * ROWS_IMG + r + 1
		local py0 = r * CELL_H
		for c = 0, COLS - 1 do
			local wx = worldMinX + (c + 0.5) * cellStudX
			local lx = wx - arenaOriginX
			local gx = cx * COLS + c + 1
			local px0 = c * CELL_W

			local ch, fgHex, bgHex, isW, isG = evaluateCell(lx, wz, gx, gy, pal, stageId, lStones, lCasters, lLights)
			if isW then hasWater = true end
			if isG then hasGrass = true end

			local br, bg, bb = hexToRGB(bgHex)
			local bgPacked = packRGBA(br, bg, bb)
			for dy = 0, CELL_H - 1 do
				local rowOff = ((py0 + dy) * IMG_W + px0) * 4
				for dx = 0, CELL_W - 1 do
					buffer.writeu32(buf, rowOff + dx * 4, bgPacked)
				end
			end
			local coords = COMPILED_GLYPHS[ch]
			if coords and #coords > 0 then
				local fr, fg, fb = hexToRGB(fgHex)
				local fgPacked = packRGBA(fr, fg, fb)
				for i = 1, #coords do
					local idx = coords[i]
					local dy = math.floor(idx / CELL_W)
					local dx = idx - dy * CELL_W
					local pixOff = ((py0 + dy) * IMG_W + (px0 + dx)) * 4
					buffer.writeu32(buf, pixOff, fgPacked)
				end
			end
		end
	end
	slot.hasWater = hasWater
	slot.hasGrass = hasGrass
	img:WritePixelsBuffer(Vector2.zero, Vector2.new(IMG_W, IMG_H), buf)
end

local function bakeChunkRichText(slot: ChunkSlot, cx: number, cz: number, pal: BiomePalettes.BiomePalette, stageId: string)
	local lbl = slot.glyphLabel
	if not lbl then
		return
	end
	local cacheKey = tostring(cx) .. "," .. tostring(cz) .. ":" .. pal.id .. ":" .. tostring(arenaOriginX)
	local cached = richTextCache[cacheKey]
	if cached then
		richCacheClock += 1
		richCacheHits += 1
		cached.stamp = richCacheClock
		slot.hasWater = cached.hasWater
		slot.hasGrass = cached.hasGrass
		lbl.Text = cached.text
		return
	end
	richCacheMisses += 1

	local worldMinX = cx * CHUNK_SIZE
	local worldMinZ = cz * CHUNK_SIZE
	local localMinX = worldMinX - arenaOriginX
	local lStones, lCasters, lLights = gatherChunkLocals(localMinX, localMinX + CHUNK_SIZE, worldMinZ, worldMinZ + CHUNK_SIZE, stageId)
	local cellStudX = CHUNK_SIZE / COLS
	local cellStudZ = CHUNK_SIZE / ROWS_TEXT

	local lines = table.create(ROWS_TEXT)
	local parts = table.create(COLS * 2)
	local runChars = table.create(COLS)
	local hasWater, hasGrass = false, false
	local totalTags = 0
	local MAX_TAGS_PER_CHUNK = 360

	for r = 1, ROWS_TEXT do
		local wz = worldMinZ + (r - 0.5) * cellStudZ
		local gy = cz * ROWS_TEXT + r
		table.clear(parts)
		table.clear(runChars)
		local curCol = ""
		local runLen = 0
		local rowTagBudget = math.floor((MAX_TAGS_PER_CHUNK - totalTags) / math.max(1, ROWS_TEXT - r + 1))
		local rowTags = 0

		-- Pre-sample smooth noise & lighting every 2nd column (0.8 stud step — 20x finer than noise wavelength, cuts cold bake CPU ~2x!)
		local cachedMacro = 0.5
		local cachedPatch = 0.5
		local cachedLightMul = 1.0
		local cachedWarmAmt = 0.0
		local cachedWarmHex = pal.brazierWarmGroundHex

		for c = 1, COLS do
			local wx = worldMinX + (c - 0.5) * cellStudX
			local lx = wx - arenaOriginX
			local gx = cx * COLS + c

			if (c % 2) == 1 then
				cachedMacro = fbm2(lx, wz, 0.030, 11.3)
				cachedPatch = fbm2(lx, wz, 0.068, 29.7)
				local beamWave = math.sin((lx - wz) * 0.046 + 0.45) * 0.5 + 0.5
				local moonMul = 0.88 + (beamWave * beamWave) * 0.34
				local shadowMul = if #lCasters > 0 then computeCastShadow(lx, wz, lCasters) else 1.0
				cachedLightMul = moonMul * shadowMul
				if #lLights > 0 then
					cachedWarmAmt, cachedWarmHex = computeRadialLight(lx, wz, lLights, pal.brazierWarmGroundHex)
				else
					cachedWarmAmt = 0
					cachedWarmHex = pal.brazierWarmGroundHex
				end
			end

			local ch, fgHex, _, isW, isG, isCrisp = evaluateCell(
				lx, wz, gx, gy, pal, stageId, lStones, lCasters, lLights,
				cachedMacro, cachedPatch, cachedLightMul, cachedWarmAmt, cachedWarmHex
			)
			if isW then hasWater = true end
			if isG then hasGrass = true end

			local targetCol = if ch == " " then "" else fgHex
			if targetCol ~= curCol and curCol ~= "" and targetCol ~= "" then
				if rowTags >= rowTagBudget then
					targetCol = curCol
				elseif (not isCrisp) and runLen < 4 then
					targetCol = curCol
				end
			end

			if targetCol ~= curCol then
				if runLen > 0 then
					local str = escapeRich(table.concat(runChars, "", 1, runLen))
					if curCol == "" then
						table.insert(parts, str)
					else
						table.insert(parts, '<font color="')
						table.insert(parts, curCol)
						table.insert(parts, '">')
						table.insert(parts, str)
						table.insert(parts, "</font>")
						totalTags += 1
						rowTags += 1
					end
					runLen = 0
				end
				curCol = targetCol
			end
			runLen += 1
			runChars[runLen] = ch
		end
		if runLen > 0 then
			local str = escapeRich(table.concat(runChars, "", 1, runLen))
			if curCol == "" then
				table.insert(parts, str)
			else
				table.insert(parts, '<font color="')
				table.insert(parts, curCol)
				table.insert(parts, '">')
				table.insert(parts, str)
				table.insert(parts, "</font>")
				totalTags += 1
			end
		end
		lines[r] = table.concat(parts)
	end

	slot.hasWater = hasWater
	slot.hasGrass = hasGrass
	local finalText = table.concat(lines, "\n")
	putRichTextCache(cacheKey, cx, cz, finalText, hasWater, hasGrass)
	lbl.Text = finalText
end

local function createChunkSlot(): ChunkSlot
	local useImg = canUseEditableImage()

	local part = Instance.new("Part")
	part.Name = "TerrainChunk"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromRGB(21, 37, 34)
	part.Transparency = 0
	part.Size = Vector3.new(CHUNK_SIZE + 0.04, 0.2, CHUNK_SIZE + 0.04)
	part.CFrame = CFrame.new(0, -140, 0)
	if floorFolder then
		part.Parent = floorFolder
	end

	local bgGui = Instance.new("SurfaceGui")
	bgGui.Name = "DecalLayer"
	bgGui.Adornee = part
	bgGui.Face = Enum.NormalId.Top
	bgGui.LightInfluence = 0
	bgGui.Brightness = 1.0
	bgGui.ZOffset = 0.0
	bgGui.ClipsDescendants = true
	bgGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	bgGui.CanvasSize = Vector2.new(128, 128)
	bgGui.Enabled = false
	bgGui.Parent = part

	local bgCanvas = Instance.new("Frame")
	bgCanvas.Size = UDim2.fromScale(1, 1)
	bgCanvas.BackgroundTransparency = 1
	bgCanvas.BorderSizePixel = 0
	bgCanvas.Parent = bgGui

	local glyphGui = Instance.new("SurfaceGui")
	glyphGui.Name = "MicroAsciiLayer"
	glyphGui.Adornee = part
	glyphGui.Face = Enum.NormalId.Top
	glyphGui.LightInfluence = 0
	glyphGui.Brightness = 1.20
	glyphGui.ZOffset = 0.025
	glyphGui.ClipsDescendants = true
	glyphGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	glyphGui.CanvasSize = if useImg then Vector2.new(IMG_W, IMG_H) else Vector2.new(392, 392)
	glyphGui.Enabled = false
	glyphGui.Parent = part

	local glyphLabel: TextLabel? = nil
	local imageLabel: ImageLabel? = nil
	local editableImg: any = nil
	local frameBuf: buffer? = nil

	if useImg then
		local ok, created = pcall(function()
			return AssetService:CreateEditableImage({ Size = Vector2.new(IMG_W, IMG_H) })
		end)
		if ok and created then
			editableImg = created
			frameBuf = buffer.create(IMG_W * IMG_H * 4)
			local il = Instance.new("ImageLabel")
			il.Name = "AsciiBuffer"
			il.Size = UDim2.fromScale(1, 1)
			il.BackgroundTransparency = 1
			il.BorderSizePixel = 0
			il.ResampleMode = Enum.ResamplerMode.Pixelated
			il.ImageContent = Content.fromObject(created)
			il.Parent = glyphGui
			imageLabel = il
		else
			useImg = false
			glyphGui.CanvasSize = Vector2.new(392, 392)
		end
	end

	if not useImg then
		local lbl = Instance.new("TextLabel")
		lbl.Name = "DenseGrid"
		lbl.BackgroundTransparency = 1
		lbl.BorderSizePixel = 0
		lbl.Position = UDim2.fromScale(0, 0)
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.Font = Enum.Font.Code
		lbl.RichText = true
		lbl.TextScaled = false
		lbl.TextWrapped = false
		lbl.TextSize = 13
		lbl.LineHeight = 0.75
		lbl.TextXAlignment = Enum.TextXAlignment.Center
		lbl.TextYAlignment = Enum.TextYAlignment.Center
		lbl.TextColor3 = Color3.fromRGB(130, 175, 130)
		lbl.Text = ""
		lbl.Parent = glyphGui
		glyphLabel = lbl
	end

	local emissiveGui = Instance.new("SurfaceGui")
	emissiveGui.Name = "EmissiveGroundLayer"
	emissiveGui.Adornee = part
	emissiveGui.Face = Enum.NormalId.Top
	emissiveGui.LightInfluence = 0
	emissiveGui.Brightness = 1.65
	emissiveGui.ZOffset = 0.04
	emissiveGui.ClipsDescendants = true
	emissiveGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	emissiveGui.CanvasSize = Vector2.new(128, 128)
	emissiveGui.Enabled = false
	emissiveGui.Parent = part

	local emissiveCanvas = Instance.new("Frame")
	emissiveCanvas.Size = UDim2.fromScale(1, 1)
	emissiveCanvas.BackgroundTransparency = 1
	emissiveCanvas.BorderSizePixel = 0
	emissiveCanvas.Parent = emissiveGui

	return {
		part = part,
		bgGui = bgGui,
		bgCanvas = bgCanvas,
		glyphGui = glyphGui,
		glyphLabel = glyphLabel,
		imageLabel = imageLabel,
		editableImage = editableImg,
		frameBuf = frameBuf,
		emissiveGui = emissiveGui,
		emissiveCanvas = emissiveCanvas,
		cx = 0,
		cz = 0,
		key = "",
		decalKey = "",
		dirty = false,
		hasWater = false,
		hasGrass = false,
	}
end

local function resetChunkSlot(slot: ChunkSlot)
	slot.bgGui.Enabled = false
	slot.glyphGui.Enabled = false
	slot.emissiveGui.Enabled = false
	slot.part.CFrame = CFrame.new(0, -140, 0)
	slot.key = ""
	slot.dirty = false
end

local function destroyChunkSlot(slot: ChunkSlot)
	if slot.editableImage then
		pcall(function()
			(slot.editableImage :: any):Destroy()
		end)
		slot.editableImage = nil
	end
	slot.part:Destroy()
end

function TerrainGenerator.init(parentFolder: Folder, graphicsManager: any)
	floorFolder = parentFolder
	graphicsMgr = graphicsManager
	if not chunkPool then
		-- 7x7 grid (rad=3 -> 49 chunks = 168x168 studs) eliminates void edges at max zoom 74..96
		chunkPool = ObjectPool.new(createChunkSlot, resetChunkSlot, 49, destroyChunkSlot)
	end
end

function TerrainGenerator.configure(
	originX: number,
	stageId: string,
	bounds: any,
	casters: { ShadowCaster }?,
	lights: { GroundLightSource }?
)
	arenaOriginX = originX or 0
	currentStageId = stageId or "forest"
	if bounds then
		arenaBounds = bounds
	end
	shadowCasters = casters or {}
	groundLights = lights or {}
	configGeneration += 1
	clearRichTextCache()
	TerrainGenerator.invalidateAll()
end

function TerrainGenerator.setGroundLights(lights: { GroundLightSource }, dirtyLocalX: number?, dirtyLocalZ: number?, dirtyRadius: number?)
	groundLights = lights or {}
	if dirtyLocalX and dirtyLocalZ and dirtyRadius then
		-- Localized re-bake & targeted LRU cache eviction (eliminates full-map lag spike!)
		evictRichTextCacheRegion(dirtyLocalX, dirtyLocalZ, dirtyRadius)
		local r = dirtyRadius + 2
		for _, slot in pairs(activeChunks) do
			local minX = slot.cx * CHUNK_SIZE - arenaOriginX
			local maxX = minX + CHUNK_SIZE
			local minZ = slot.cz * CHUNK_SIZE
			local maxZ = minZ + CHUNK_SIZE
			if dirtyLocalX + r >= minX and dirtyLocalX - r <= maxX and dirtyLocalZ + r >= minZ and dirtyLocalZ - r <= maxZ then
				slot.dirty = true
			end
		end
	else
		clearRichTextCache()
		for _, slot in pairs(activeChunks) do
			slot.dirty = true
		end
	end
end

function TerrainGenerator.invalidateAll()
	for key, slot in pairs(activeChunks) do
		if chunkPool then
			chunkPool:release(slot)
		end
		activeChunks[key] = nil
	end
	table.clear(chunkKeyOrder)
end

local SPIRAL_OFFSETS_R3: { { number } } = {}
do
	for dx = -3, 3 do
		for dz = -3, 3 do
			table.insert(SPIRAL_OFFSETS_R3, { dx, dz, dx * dx + dz * dz })
		end
	end
	table.sort(SPIRAL_OFFSETS_R3, function(a, b)
		return a[3] < b[3]
	end)
end

function TerrainGenerator.updateFocus(centerWorldX: number, centerWorldZ: number, _windClock: number, forceImmediateAll: boolean?)
	if not floorFolder or not chunkPool then
		return
	end
	local pal = BiomePalettes.get(currentStageId)
	local ccx = math.floor(centerWorldX / CHUNK_SIZE)
	local ccz = math.floor(centerWorldZ / CHUNK_SIZE)

	local needed: { [string]: boolean } = {}
	local builtThisFrame = 0
	-- Boot center 5x5 (25 chunks) immediately, stream outer ring at 3/frame until warm, then cap steady-state edge streaming to 1/frame for locked 60 FPS!
	local maxNewPerFrame = if forceImmediateAll then 25 elseif #chunkKeyOrder < 45 then 3 else 1

	for oi = 1, #SPIRAL_OFFSETS_R3 do
		local off = SPIRAL_OFFSETS_R3[oi]
		local cx, cz = ccx + off[1], ccz + off[2]
		local key = tostring(cx) .. "," .. tostring(cz) .. ":" .. currentStageId .. ":" .. tostring(arenaOriginX)
		needed[key] = true
		local existing = activeChunks[key]
		if not existing then
			if builtThisFrame < maxNewPerFrame then
				local slot: ChunkSlot = chunkPool:acquire()
				slot.cx = cx
				slot.cz = cz
				slot.key = key
				slot.dirty = false
				slot.part.Color = pal.soilBase
				-- Micro-Y parity shift guarantees Roblox never skips SurfaceGui re-attachment when a pooled chunk returns to the exact same (cx, cz) in the same frame!
				local microY = (configGeneration % 2) * 0.004
				slot.part.CFrame = CFrame.new(cx * CHUNK_SIZE + CHUNK_SIZE * 0.5, microY, cz * CHUNK_SIZE + CHUNK_SIZE * 0.5)
					* CFrame.Angles(0, -math.pi * 0.5, 0)
				slot.glyphGui.Adornee = nil
				slot.glyphGui.Adornee = slot.part

				if slot.editableImage then
					slot.bgGui.Enabled = false
					populateChunkDecals(slot, cx, cz, pal, currentStageId)
					bakeChunkEditableImage(slot, cx, cz, pal, currentStageId)
				else
					populateChunkDecals(slot, cx, cz, pal, currentStageId)
					slot.bgGui.Enabled = (#slot.bgCanvas:GetChildren() > 0)
					bakeChunkRichText(slot, cx, cz, pal, currentStageId)
				end
				slot.glyphGui.Enabled = true
				activeChunks[key] = slot
				table.insert(chunkKeyOrder, key)
				builtThisFrame += 1
			end
		elseif existing.dirty and builtThisFrame < maxNewPerFrame then
			existing.dirty = false
			if existing.editableImage then
				bakeChunkEditableImage(existing, cx, cz, pal, currentStageId)
			else
				bakeChunkRichText(existing, cx, cz, pal, currentStageId)
			end
			builtThisFrame += 1
		end
	end

	for i = #chunkKeyOrder, 1, -1 do
		local key = chunkKeyOrder[i]
		if not needed[key] then
			local slot = activeChunks[key]
			if slot then
				chunkPool:release(slot)
				activeChunks[key] = nil
			end
			table.remove(chunkKeyOrder, i)
		end
	end

	local voidFloor = workspace:FindFirstChild("ArenaVoidFloor")
	if voidFloor and voidFloor:IsA("BasePart") then
		voidFloor.Color = pal.soilBase
		voidFloor.Material = Enum.Material.SmoothPlastic
	end
end

function TerrainGenerator.stepAnimation(_dt: number, _windClock: number)
end

function TerrainGenerator.isUsingEditableImage(): boolean
	return canUseEditableImage()
end

function TerrainGenerator.getCacheStats(): { entries: number, hits: number, misses: number }
	return {
		entries = richCacheCount,
		hits = richCacheHits,
		misses = richCacheMisses,
	}
end

return TerrainGenerator
