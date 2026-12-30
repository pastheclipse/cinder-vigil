--!strict
--!native
--!optimize 2
-- MicroAsciiGameLayer: адаптер реальной игры ASCII Survivors под модульный EditableImage рендерер MicroAscii.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local MicroAscii = ReplicatedStorage:WaitForChild("MicroAscii")
local AsciiConfig = require(MicroAscii:WaitForChild("AsciiConfig"))
local SceneBuffer = require(MicroAscii:WaitForChild("SceneBuffer"))
local AsciiRenderer = require(MicroAscii:WaitForChild("AsciiRenderer"))

type RendererType = AsciiRenderer.AsciiRenderer
type SceneType = SceneBuffer.SceneBuffer

local MicroAsciiGameLayer = {}

local CELLS_PER_STUD = 1.65
local MAX_PARTICLES = 64

local renderer: RendererType? = nil
local scene: SceneType? = nil
local graphicsMgr: any = nil

local latestSnapshot: any = nil
local arenaOriginX = 0
local currentStageId = "forest"
local previewHeroId = "antonio"
local arenaBounds = { minX = -240, maxX = 240, minZ = -240, maxZ = 240 }
local animClock = 0
local currentInLobby = true

local partActive = table.create(MAX_PARTICLES, false)
local partX = table.create(MAX_PARTICLES, 0)
local partZ = table.create(MAX_PARTICLES, 0)
local partVx = table.create(MAX_PARTICLES, 0)
local partVz = table.create(MAX_PARTICLES, 0)
local partR = table.create(MAX_PARTICLES, 1)
local partG = table.create(MAX_PARTICLES, 0.8)
local partB = table.create(MAX_PARTICLES, 0.4)
local partAge = table.create(MAX_PARTICLES, 0)
local partLife = table.create(MAX_PARTICLES, 0.4)
local partCursor = 1

local STAGE_THEMES: { [string]: { floorR: number, floorG: number, floorB: number, texR: number, texG: number, texB: number, metalR: number, metalG: number, metalB: number, torchR: number, torchG: number, torchB: number } } = {
	forest = {
		floorR = 0.28, floorG = 0.34, floorB = 0.38,
		texR = 0.24, texG = 0.46, texB = 0.32,
		metalR = 0.56, metalG = 0.60, metalB = 0.66,
		torchR = 1.00, torchG = 0.72, torchB = 0.34,
	},
	library = {
		floorR = 0.34, floorG = 0.30, floorB = 0.28,
		texR = 0.46, texG = 0.34, texB = 0.22,
		metalR = 0.64, metalG = 0.56, metalB = 0.44,
		torchR = 1.00, torchG = 0.80, torchB = 0.42,
	},
	mainframe = {
		floorR = 0.20, floorG = 0.30, floorB = 0.38,
		texR = 0.16, texG = 0.44, texB = 0.54,
		metalR = 0.44, metalG = 0.66, metalB = 0.78,
		torchR = 0.36, torchG = 0.92, torchB = 1.00,
	},
	chapel = {
		floorR = 0.34, floorG = 0.24, floorB = 0.32,
		texR = 0.46, texG = 0.22, texB = 0.36,
		metalR = 0.66, metalG = 0.46, metalB = 0.58,
		torchR = 1.00, torchG = 0.44, torchB = 0.58,
	},
}

local HERO_MASKS: { [string]: { rows: { string }, r: number, g: number, b: number, lr: number, lg: number, lb: number } } = {
	antonio = {
		rows = { "  .##.  ", " .####. ", " +####+ ", " .####+ ", "  #  #  " },
		r = 0.42, g = 0.96, b = 0.80, lr = 0.44, lg = 0.95, lb = 0.82,
	},
	imelda = {
		rows = { "   ##   ", "  .##.  ", " ###### ", " +####+ ", " .#++#. " },
		r = 0.48, g = 0.78, b = 1.00, lr = 0.45, lg = 0.82, lb = 1.00,
	},
	pasqualina = {
		rows = { " +####+ ", "  .##.  ", " +####+ ", " .####. ", "  #  #  " },
		r = 1.00, g = 0.84, b = 0.38, lr = 1.00, lg = 0.82, lb = 0.36,
	},
	gennaro = {
		rows = { "  .##.  ", "+.####.+", " +####+ ", "  +##+  ", "  #  #  " },
		r = 1.00, g = 0.48, b = 0.62, lr = 1.00, lg = 0.52, lb = 0.64,
	},
	dracul = {
		rows = { "# .##. #", "##+##+##", " +####+ ", " .####. ", "  #  #  " },
		r = 0.96, g = 0.24, b = 0.34, lr = 1.00, lg = 0.28, lb = 0.38,
	},
	architect = {
		rows = { "  .##.  ", ".+####+.", " +####+ ", " .+##+. ", "   ##   " },
		r = 0.84, g = 0.52, b = 1.00, lr = 0.68, lg = 0.48, lb = 1.00,
	},
}

local MASK_SMALL: { string } = { " .##. ", " #### ", " +..+ " }
local MASK_FLYER: { string } = { "# ## #", "######", "  ++  " }
local MASK_GOLEM: { string } = { " .####. ", " ###### ", "##+##+##", " ##  ## " }
local MASK_BOSS: { string } = { " ##  ##  ## ", " .########. ", "###+####+###", " ###########", "  ###  ###  " }
local MASK_MIMIC: { string } = { " .####. ", "#+####+#", "########", " .++++. " }
local MASK_BREAKABLE: { string } = { " ## ", "++++", " .. " }

local function hexToRGB01(hex: string?): (number, number, number)
	if not hex then return 1, 1, 1 end
	local clean = string.gsub(hex, "#", "")
	if #clean ~= 6 then return 1, 1, 1 end
	return (tonumber(string.sub(clean, 1, 2), 16) or 255) / 255,
		(tonumber(string.sub(clean, 3, 4), 16) or 255) / 255,
		(tonumber(string.sub(clean, 5, 6), 16) or 255) / 255
end

local function readMob(m: any): (string, number, number, number, number)
	if m[1] ~= nil then return m[2] or "bat", m[3] or 0, m[4] or 0, m[5] or 100, m[7] or 0 end
	return m.asciiId or "bat", m.x or 0, m.z or 0, m.hpRatio or 100, m.flags or 0
end

local function readProj(p: any): (string, number, number, number, string)
	if p[1] ~= nil then return p[2] or "wand", p[3] or 0, p[4] or 0, p[5] or 2, p[7] or "#FFFFFF" end
	return p.asciiId or "wand", p.x or 0, p.z or 0, p.radius or 2, p.colorHex or "#FFFFFF"
end

local function readPickup(pk: any): (string, number, number)
	if pk[1] ~= nil then return pk[2] or "xp1", pk[3] or 0, pk[4] or 0 end
	return pk.kind or "xp1", pk.x or 0, pk.z or 0
end

local function readBreakable(br: any): (number, number)
	if br[1] ~= nil then return br[3] or 0, br[4] or 0 end
	return br.x or 0, br.z or 0
end

local function worldToScreen(wx: number, wz: number, focusX: number, focusZ: number, halfCols: number, halfRows: number): (number, number)
	return halfCols + (wx - focusX) * CELLS_PER_STUD, halfRows + (wz - focusZ) * CELLS_PER_STUD
end

local function spawnParticle(wx: number, wz: number, vx: number, vz: number, r: number, g: number, b: number, life: number)
	local idx = partCursor
	partCursor = (partCursor % MAX_PARTICLES) + 1
	partActive[idx] = true
	partX[idx] = wx; partZ[idx] = wz
	partVx[idx] = vx; partVz[idx] = vz
	partR[idx] = r; partG[idx] = g; partB[idx] = b
	partAge[idx] = 0; partLife[idx] = life
end

function MicroAsciiGameLayer.init(playerGui: PlayerGui, gMgr: any)
	graphicsMgr = gMgr
	local ok, ren = pcall(function()
		return AsciiRenderer.new(playerGui, AsciiConfig)
	end)
	if not ok or not ren then
		warn("[MicroAsciiGameLayer] Ошибка инициализации AsciiRenderer: " .. tostring(ren))
		return
	end
	renderer = ren
	scene = SceneBuffer.new(ren.cols, ren.rows)

	UserInputService.InputChanged:Connect(function(input: InputObject, gp: boolean)
		if gp or currentInLobby or not renderer or not renderer:isActive() then return end
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			renderer:adjustZoom(input.Position.Z)
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gp: boolean)
		if gp or currentInLobby or not renderer or not renderer:isActive() then return end
		if input.KeyCode == Enum.KeyCode.C then
			renderer:cycleZoomPreset()
		end
	end)
end

function MicroAsciiGameLayer.isReady(): boolean return renderer ~= nil and renderer:isReady() end
function MicroAsciiGameLayer.isActive(): boolean return renderer ~= nil and renderer:isActive() end
function MicroAsciiGameLayer.getRenderer(): RendererType? return renderer end

function MicroAsciiGameLayer.setEnabled(enabled: boolean)
	if renderer then renderer:setEnabled(enabled) end
end

function MicroAsciiGameLayer.setPreviewHero(heroId: string)
	if heroId and HERO_MASKS[heroId] then previewHeroId = heroId end
end

function MicroAsciiGameLayer.setArenaOrigin(originX: number, stageId: string, bounds: any)
	arenaOriginX = originX or 0
	currentStageId = stageId or "forest"
	if bounds then arenaBounds = bounds end
end

function MicroAsciiGameLayer.onStateSync(snapshot: any)
	latestSnapshot = snapshot
	if snapshot and snapshot.stageId then currentStageId = snapshot.stageId end
end

function MicroAsciiGameLayer.onCombatFX(fxPayload: any)
	if not fxPayload or not fxPayload.bursts then return end
	for _, b in ipairs(fxPayload.bursts) do
		local bx = arenaOriginX + (b.x or 0)
		local bz = b.z or 0
		local cr, cg, cb = hexToRGB01(b.colorHex)
		local count = math.min(8, b.count or 4)
		for i = 1, count do
			local ang = (math.pi * 2 / count) * i + animClock
			local spd = 10 + (i % 3) * 6
			spawnParticle(bx, bz, math.cos(ang) * spd, math.sin(ang) * spd, cr, cg, cb, 0.36)
		end
	end
end

local function drawEnvironment(s: SceneType, cols: number, rows: number, focusX: number, focusZ: number, theme: any)
	local halfCols, halfRows = cols * 0.5, rows * 0.5
	s:clear(theme.floorR, theme.floorG, theme.floorB, 0.34, 2)

	local tileW, tileH = 14, 10
	local offX = math.floor(focusX * CELLS_PER_STUD) % tileW
	local offY = math.floor(focusZ * CELLS_PER_STUD) % tileH
	for y = -offY, rows - 1, tileH do
		if y >= 0 then s:drawRect(0, y, cols, 1, theme.floorR * 1.32, theme.floorG * 1.32, theme.floorB * 1.35, 0.48, 2, 0, 0) end
	end
	for x = -offX, cols - 1, tileW do
		if x >= 0 then s:drawRect(x, 0, 1, rows, theme.floorR * 1.32, theme.floorG * 1.32, theme.floorB * 1.35, 0.48, 2, 0, 0) end
	end

	s:drawRect(0, 0, cols, 10, theme.texR, theme.texG, theme.texB, 0.56, 3, 0, 0)
	s:drawRect(0, rows - 10, cols, 10, theme.texR, theme.texG, theme.texB, 0.56, 3, 0, 0)
	s:drawRect(0, 10, 16, rows - 20, theme.texR, theme.texG, theme.texB, 0.54, 3, 0, 0)
	s:drawRect(cols - 16, 10, 16, rows - 20, theme.texR, theme.texG, theme.texB, 0.54, 3, 0, 0)

	local bx0, bz0 = worldToScreen(arenaOriginX + (arenaBounds.minX or -240), arenaBounds.minZ or -240, focusX, focusZ, halfCols, halfRows)
	local bx1, bz1 = worldToScreen(arenaOriginX + (arenaBounds.maxX or 240), arenaBounds.maxZ or 240, focusX, focusZ, halfCols, halfRows)
	s:drawRectOutline(bx0, bz0, bx1 - bx0, bz1 - bz0, 0.85, 0.32, 0.36, 0.88, 4, 0.25, 0)

	local pillarStepX, pillarStepZ = 56, 38
	local basePX = math.floor(focusX / pillarStepX) * pillarStepX
	local basePZ = math.floor(focusZ / pillarStepZ) * pillarStepZ
	local pulse = 1.0 + math.sin(animClock * 4.5) * 0.08
	for dx = -1, 1 do
		for dz = -1, 1 do
			if dx ~= 0 or dz ~= 0 then
				local wx = basePX + dx * pillarStepX + 28
				local wz = basePZ + dz * pillarStepZ + 19
				local sx, sy = worldToScreen(wx, wz, focusX, focusZ, halfCols, halfRows)
				if sx >= -12 and sx <= cols + 12 and sy >= -12 and sy <= rows + 12 then
					s:drawRect(sx - 3, sy - 3, 6, 6, theme.metalR, theme.metalG, theme.metalB, 0.72, 4, 0.04, 0)
					s:drawCircle(sx, sy, 1.5, theme.torchR, theme.torchG, theme.torchB, 1.0, 5, 0.90, 3)
					s:addLight(sx, sy, theme.torchR, theme.torchG, theme.torchB, 34 * pulse, 1.25)
				end
			end
		end
	end
end

function MicroAsciiGameLayer.step(dt: number, focusX: number, focusZ: number, inLobby: boolean)
	currentInLobby = inLobby
	local ren, s = renderer, scene
	if not ren or not s or not ren:isActive() then return end

	local safeDt = math.min(dt, 0.05)
	animClock += safeDt
	local cols, rows = ren.cols, ren.rows
	local halfCols, halfRows = cols * 0.5, rows * 0.5
	local theme = STAGE_THEMES[currentStageId] or STAGE_THEMES.forest

	drawEnvironment(s, cols, rows, focusX, focusZ, theme)

	local snap = latestSnapshot
	if not inLobby and snap and snap.hero then
		if snap.projs then
			for _, p in ipairs(snap.projs) do
				local asciiId, px, pz, radius, colorHex = readProj(p)
				local sx, sy = worldToScreen(arenaOriginX + px, pz, focusX, focusZ, halfCols, halfRows)
				local sr = math.max(1.2, radius * CELLS_PER_STUD)
				local pr, pg, pb = hexToRGB01(colorHex)
				if asciiId == "garlic" or asciiId == "soul_eater" or asciiId == "water" or asciiId == "la_borra" then
					s:drawCircle(sx, sy, sr, pr, pg, pb, 0.62, 1, 0.25, 3)
					s:addLight(sx, sy, pr, pg, pb, sr * 1.4, 0.45)
				else
					s:drawCircle(sx, sy, math.min(3.5, sr * 0.6), pr, pg, pb, 1.0, 5, 0.72, 3)
				end
			end
		end

		if snap.hazards then
			for _, hz in ipairs(snap.hazards) do
				if hz.kind == "laser_h" then
					local _, sy = worldToScreen(arenaOriginX, hz.z or 0, focusX, focusZ, halfCols, halfRows)
					if hz.warn then
						s:drawRect(0, sy - 2, cols, 4, 1.0, 0.85, 0.22, 0.68, 4, 0.30, 3)
					else
						s:drawRect(0, sy - 3, cols, 6, 1.0, 0.16, 0.26, 1.0, 5, 0.92, 3)
						s:addLight(halfCols, sy, 1.0, 0.22, 0.32, 42, 1.1)
					end
				end
			end
		end

		if snap.breakables then
			for _, br in ipairs(snap.breakables) do
				local bx, bz = readBreakable(br)
				local sx, sy = worldToScreen(arenaOriginX + bx, bz, focusX, focusZ, halfCols, halfRows)
				if sx >= -6 and sx <= cols + 6 and sy >= -6 and sy <= rows + 6 then
					s:drawMask(sx - 2, sy - 1, MASK_BREAKABLE, 0.95, 0.74, 0.38, 0.88, 5, 0.35, 3)
				end
			end
		end

		if snap.pickups then
			for _, pk in ipairs(snap.pickups) do
				local kind, px, pz = readPickup(pk)
				local sx, sy = worldToScreen(arenaOriginX + px, pz, focusX, focusZ, halfCols, halfRows)
				if sx >= -4 and sx <= cols + 4 and sy >= -4 and sy <= rows + 4 then
					if kind == "chest" or kind == "evo_chest" then
						s:drawRect(sx - 2, sy - 1, 4, 3, 1.0, 0.86, 0.26, 1.0, 5, 0.72, 3)
						s:addLight(sx, sy, 1.0, 0.84, 0.28, 14, 0.85)
					elseif kind == "gold" then
						s:setCell(sx, sy, 1.0, 0.86, 0.26, 0.95, 5, 0.55, 3)
					elseif kind == "chicken" or kind == "roast" then
						s:drawCircle(sx, sy, 1.2, 1.0, 0.55, 0.42, 0.95, 5, 0.45, 3)
					else
						s:setCell(sx, sy, 0.34, 0.92, 1.0, 0.92, 5, 0.48, 3)
					end
				end
			end
		end

		if snap.mobs then
			for _, m in ipairs(snap.mobs) do
				local asciiId, mx, mz, _hpRatio, flags = readMob(m)
				local sx, sy = worldToScreen(arenaOriginX + mx, mz, focusX, focusZ, halfCols, halfRows)
				if sx >= -12 and sx <= cols + 12 and sy >= -12 and sy <= rows + 12 then
					if flags == 2 then
						s:drawMask(sx - 6, sy - 2, MASK_BOSS, 1.0, 0.26, 0.54, 1.0, 5, 0.65, 2)
						s:addLight(sx, sy, 1.0, 0.24, 0.52, 22, 0.95)
					elseif flags == 3 then
						s:drawMask(sx - 3, sy - 1, MASK_SMALL, 1.0, 0.86, 0.22, 1.0, 5, 0.62, 2)
						s:addLight(sx, sy, 1.0, 0.85, 0.25, 16, 0.80)
					elseif flags == 4 then
						s:drawMask(sx - 4, sy - 2, MASK_MIMIC, 1.0, 0.66, 0.18, 0.98, 5, 0.56, 2)
					elseif flags == 1 then
						s:drawMask(sx - 4, sy - 2, MASK_GOLEM, 1.0, 0.78, 0.30, 0.98, 5, 0.55, 2)
					elseif asciiId == "bat" or asciiId == "ghost" then
						s:drawMask(sx - 3, sy - 1, MASK_FLYER, 0.86, 0.50, 1.0, 0.96, 5, 0.48, 2)
					else
						s:drawMask(sx - 3, sy - 1, MASK_SMALL, 0.96, 0.42, 0.46, 0.96, 5, 0.46, 2)
					end
				end
			end
		end

		local h = snap.hero
		local hDef = HERO_MASKS[h.id or previewHeroId] or HERO_MASKS.antonio
		local hsx, hsy = worldToScreen(arenaOriginX + (h.x or 0), h.z or 0, focusX, focusZ, halfCols, halfRows)
		s:drawMask(hsx - 4, hsy - 2, hDef.rows, hDef.r, hDef.g, hDef.b, 1.0, 5, 0.42, 1)
		s:addLight(hsx, hsy, hDef.lr, hDef.lg, hDef.lb, 36, 1.25)
	else
		local hDef = HERO_MASKS[previewHeroId] or HERO_MASKS.antonio
		s:drawMask(halfCols - 4, halfRows - 2, hDef.rows, hDef.r, hDef.g, hDef.b, 1.0, 5, 0.46, 1)
		s:addLight(halfCols, halfRows, hDef.lr, hDef.lg, hDef.lb, 44, 1.45)
	end

	for i = 1, MAX_PARTICLES do
		if partActive[i] then
			partAge[i] += safeDt
			if partAge[i] >= partLife[i] then
				partActive[i] = false
			else
				partX[i] += partVx[i] * safeDt
				partZ[i] += partVz[i] * safeDt
				local psx, psy = worldToScreen(partX[i], partZ[i], focusX, focusZ, halfCols, halfRows)
				s:setCell(psx, psy, partR[i], partG[i], partB[i], 1.0, 5, 0.72, 3)
			end
		end
	end

	ren:setFocusNormalized(0.5, 0.5)
	ren:updateCameraZoom(safeDt)
	ren:render(s)
end

return MicroAsciiGameLayer
