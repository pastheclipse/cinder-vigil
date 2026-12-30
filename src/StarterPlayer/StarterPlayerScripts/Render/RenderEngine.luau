--!strict
-- RenderEngine.luau
-- Master 5-Layer 2.5D Workspace Renderer for "Cinder Vigil · ASCII Survivors" (Option A).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")
local BiomePalettes = require(Shared:WaitForChild("BiomePalettes"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local BridgeRegistry = require(Systems:WaitForChild("BridgeRegistry"))

local ObjectPool = require(script.Parent:WaitForChild("ObjectPool"))
local TerrainGenerator = require(script.Parent:WaitForChild("TerrainGenerator"))
local GothicPropFactory = require(script.Parent:WaitForChild("GothicPropFactory"))
local GothicProps3D = require(script.Parent:WaitForChild("GothicProps3D"))
local POILandmarks3D = require(script.Parent:WaitForChild("POILandmarks3D"))
local StageLandmarks3D = require(script.Parent:WaitForChild("StageLandmarks3D"))
local ClientSystems = script.Parent.Parent:WaitForChild("Client"):WaitForChild("Systems")
local AtmosphereController = require(ClientSystems:WaitForChild("AtmosphereController"))
local WaterfallSystem = require(ClientSystems:WaitForChild("WaterfallSystem"))
local EnvironmentProps = require(ClientSystems:WaitForChild("EnvironmentProps"))

local VigilWorld = GameConfig.VigilWorld

local RenderEngine = {}

type LightFlash = {
	part: Part,
	light: PointLight,
	age: number,
	life: number,
	startBrightness: number,
}

local worldRoot: Folder? = nil
local groundFolder: Folder? = nil
local shadowsFolder: Folder? = nil
local propsFolder: Folder? = nil
local actorsFolder: Folder? = nil
local vfxFolder: Folder? = nil
local atmoFolder: Folder? = nil

local graphicsMgr: any = nil
local arenaOriginX = 0
local currentStageId = "forest"
local arenaBounds = { minX = -290, maxX = 290, minZ = -290, maxZ = 290 }
local builtKey = ""

local props: { any } = {}
local windGrassProps: { GothicPropFactory.WorldProp } = {}

-- 2D Spatial Hash Grid for O(visible) Prop Culling (cuts RenderEngine.step iterations ~8-10x!)
local PROP_CELL = 48
local propGrid: { [number]: { any } } = {}
local windGrassGrid: { [number]: { GothicPropFactory.WorldProp } } = {}
local visibleProps: { [any]: boolean } = {}
local nextVisibleScratch: { [any]: boolean } = {}

local function propCellKey(wx: number, wz: number): number
	local cx = math.floor(wx / PROP_CELL)
	local cz = math.floor(wz / PROP_CELL)
	return cx * 4096 + cz
end

local function insertIntoGrid(grid: { [number]: { any } }, pr: any)
	local key = propCellKey(pr.wx, pr.wz)
	local bucket = grid[key]
	if not bucket then
		bucket = {}
		grid[key] = bucket
	end
	table.insert(bucket, pr)
end
local litWatchfires: { [string]: boolean } = {}
local discoveredStations: { [string]: boolean } = {}
local hearthLit = false
local bellTolled = false
local pinnedLandmarkId: string? = nil
local lastGraphicsPalette = "cinder"
local graphicsListenerBound = false

local MAX_ACTIVE_POINT_LIGHTS = 2
local lightCandidatesScratch: { { pr: any, d2: number, baseBr: number } } = {}
local staticRoadBraziers = {
	-- Inner district braziers (100% dry ground, well clear of Reedwater River, Moon Pool, bridge ramps & fences!)
	{ -20, -14 }, { 10, -10 },
	{ -24, 15 }, { 26, 4 },
	{ -54, 2 }, { 52, 6 },
	{ 46, -12 },
	{ -94, 4 }, { 42, -32 },
	{ -36, 86 }, { 84, 68 },
	-- Outer 4 gothic districts & wider frontier approaches
	{ -138, -82 }, { -184, -158 }, { -232, -214 },
	{ 16, -86 }, { -56, -132 }, { 0, -218 },
	{ 138, -154 }, { 164, -66 }, { 226, -206 },
	{ -138, 118 }, { -184, 174 }, { -228, 224 },
	{ 126, 118 }, { 184, 168 }, { 226, 220 },
	{ -192, 2 }, { 192, 4 },
}
local outerQuarryKilns = {
	{ 148, 146 }, { 174, 152 }, { 156, 178 }, { 192, 186 },
}

local stage2Braziers = {
	{ -316, -20 }, { -316, 20 }, { -260, -20 }, { -260, 20 }, { -180, -20 }, { -180, 20 },
	{ -110, -22 }, { -110, 22 }, { -34, -20 }, { -34, 20 },
	{ 34, -20 }, { 34, 20 }, { 110, -22 }, { 110, 22 },
	{ 180, -20 }, { 180, 20 }, { 260, -20 }, { 260, 20 }, { 316, -20 }, { 316, 20 },
	{ -240, -104 }, { -110, -104 }, { 0, -104 }, { 110, -104 }, { 240, -104 },
	{ -240, 104 }, { -110, 104 }, { 0, 104 }, { 110, 104 }, { 240, 104 },
}
local stage3Braziers = {
	{ -42, -42 }, { 42, -42 }, { -42, 42 }, { 42, 42 },
	{ -112, -56 }, { 112, -56 }, { -112, 56 }, { 112, 56 },
	{ -56, -112 }, { 56, -112 }, { -56, 112 }, { 56, 112 },
	{ -168, -112 }, { 168, -112 }, { -168, 112 }, { 168, 112 },
	{ 0, -168 }, { 0, 168 }, { -168, 0 }, { 168, 0 },
	{ -224, -168 }, { 224, -168 }, { -224, 168 }, { 224, 168 },
}
local stage4Braziers = {
	{ -36, -36 }, { 36, -36 }, { -36, 36 }, { 36, 36 },
	{ 0, -68 }, { 0, 68 }, { -68, 0 }, { 68, 0 },
	{ -114, -114 }, { 114, -114 }, { -114, 114 }, { 114, 114 },
	{ 0, -156 }, { 0, 156 }, { -156, 0 }, { 156, 0 },
	{ -188, -82 }, { 188, -82 }, { -188, 82 }, { 188, 82 },
	{ -224, -184 }, { 224, -184 }, { -224, 184 }, { 224, 184 },
}

local function buildGroundLightList(stageId: string): { TerrainGenerator.GroundLightSource }
	local pal = BiomePalettes.get(stageId)
	local lights: { TerrainGenerator.GroundLightSource } = {}

	if VigilWorld.hasRiver(stageId) then
		for _, b in ipairs(staticRoadBraziers) do
			table.insert(lights, { lx = b[1], lz = b[2], radius = 20, intensity = 0.92, colorHex = pal.brazierWarmGroundHex })
		end
		-- Warm amber entrance lantern-braziers flanking both approaches of all 5 Reedwater bridges!
		for _, br in ipairs(BridgeRegistry.GetBridges(stageId)) do
			table.insert(lights, { lx = br.EntryA.X, lz = br.EntryA.Y, radius = 16, intensity = 0.80, colorHex = pal.brazierWarmGroundHex })
			table.insert(lights, { lx = br.EntryB.X, lz = br.EntryB.Y, radius = 16, intensity = 0.80, colorHex = pal.brazierWarmGroundHex })
		end
		table.insert(lights, { lx = -18, lz = -24, radius = 24, intensity = 0.72, colorHex = pal.windowGlowHex })
		for _, kl in ipairs(VigilWorld.Kilns) do
			table.insert(lights, { lx = kl.x, lz = kl.z + 3, radius = 16, intensity = 0.78, colorHex = pal.brazierWarmGroundHex })
		end
		for _, kl in ipairs(outerQuarryKilns) do
			table.insert(lights, { lx = kl[1], lz = kl[2] + 3, radius = 16, intensity = 0.74, colorHex = pal.brazierWarmGroundHex })
		end
	elseif pal.id == "library" then
		for _, b in ipairs(stage2Braziers) do
			table.insert(lights, { lx = b[1], lz = b[2], radius = 22, intensity = 0.88, colorHex = pal.brazierWarmGroundHex })
		end
		table.insert(lights, { lx = -110, lz = 0, radius = 20, intensity = 0.85, colorHex = pal.windowGlowHex })
		table.insert(lights, { lx = 110, lz = 0, radius = 20, intensity = 0.85, colorHex = pal.windowGlowHex })
	elseif pal.id == "stage_03" then
		for _, b in ipairs(stage3Braziers) do
			table.insert(lights, { lx = b[1], lz = b[2], radius = 20, intensity = 0.86, colorHex = pal.brazierWarmGroundHex })
		end
		table.insert(lights, { lx = 0, lz = 0, radius = 24, intensity = 0.82, colorHex = pal.windowGlowHex })
	else
		for _, b in ipairs(stage4Braziers) do
			table.insert(lights, { lx = b[1], lz = b[2], radius = 22, intensity = 0.94, colorHex = pal.brazierWarmGroundHex })
		end
		table.insert(lights, { lx = 0, lz = 0, radius = 28, intensity = 0.92, colorHex = pal.brazierWarmGroundHex })
	end

	table.insert(lights, { lx = VigilWorld.SurveyDesk.x, lz = VigilWorld.SurveyDesk.z, radius = 12, intensity = 0.55, colorHex = pal.windowGlowHex })
	table.insert(lights, { lx = VigilWorld.SurveyStations[2].x, lz = VigilWorld.SurveyStations[2].z, radius = 16, intensity = 0.60, colorHex = pal.windowGlowHex })
	for _, wf in ipairs(VigilWorld.Watchfires) do
		if litWatchfires[wf.id] then
			table.insert(lights, { lx = wf.x, lz = wf.z, radius = 24, intensity = 1.0, colorHex = pal.brazierWarmGroundHex })
		end
	end
	if discoveredStations["beacon"] then
		local bcn = VigilWorld.SurveyStations[3]
		table.insert(lights, { lx = bcn.x, lz = bcn.z, radius = 28, intensity = 1.0, colorHex = pal.brazierWarmGroundHex })
	end
	if hearthLit then
		table.insert(lights, { lx = VigilWorld.WaysideHearth.x, lz = VigilWorld.WaysideHearth.z, radius = 20, intensity = 0.92, colorHex = pal.brazierWarmGroundHex })
	end
	return lights
end

local function buildAtmosphereBrazierList(stageId: string): { AtmosphereController.BrazierPoint }
	local raw = buildGroundLightList(stageId)
	local pts: { AtmosphereController.BrazierPoint } = {}
	for i = 1, #raw do
		pts[i] = { lx = raw[i].lx, lz = raw[i].lz }
	end
	return pts
end

local flashPool: any = nil
local activeFlashes: { LightFlash } = {}

local animClock = 0
local lastPropTick = -1
local lastWindTick = -1

local function getOrCreateFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function createFlashSlot(): LightFlash
	local p = Instance.new("Part")
	p.Name = "CombatLightFlash"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.CFrame = CFrame.new(0, -140, 0)
	if atmoFolder then
		p.Parent = atmoFolder
	end

	local pl = Instance.new("PointLight")
	pl.Brightness = 0
	pl.Range = 22
	pl.Shadows = false
	pl.Enabled = false
	pl.Parent = p

	return { part = p, light = pl, age = 0, life = 0.2, startBrightness = 4 }
end

local function resetFlashSlot(f: LightFlash)
	f.light.Enabled = false
	f.light.Brightness = 0
	f.part.CFrame = CFrame.new(0, -140, 0)
end

function RenderEngine.applyBiomeLighting(stageId: string)
	AtmosphereController.applyBiome(stageId, arenaOriginX, buildAtmosphereBrazierList(stageId))
end

local function clearAllProps()
	for i = 1, #props do
		local pr = props[i]
		if pr.part then pr.part:Destroy() end
		if pr.shadowCore then pr.shadowCore:Destroy() end
		if pr.shadowPart then pr.shadowPart:Destroy() end
	end
	table.clear(props)
	table.clear(windGrassProps)
	table.clear(propGrid)
	table.clear(windGrassGrid)
	table.clear(visibleProps)
	WaterfallSystem.clear()
end

local function rebuildWorldProps()
	local key = currentStageId .. ":" .. tostring(arenaOriginX)
	if builtKey == key then
		return
	end
	builtKey = key
	clearAllProps()

	if not propsFolder or not shadowsFolder then
		return
	end
	local pf = propsFolder
	local sf = shadowsFolder

	local bMinX = arenaBounds.minX or -240
	local bMaxX = arenaBounds.maxX or 240
	local bMinZ = arenaBounds.minZ or -240
	local bMaxZ = arenaBounds.maxZ or 240
	local function clampX(x: number): number
		return math.clamp(x, bMinX + 12, bMaxX - 12)
	end
	local function clampZ(z: number): number
		return math.clamp(z, bMinZ + 12, bMaxZ - 12)
	end
	local function inBounds(x: number, z: number, pad: number): boolean
		return x >= (bMinX + pad) and x <= (bMaxX - pad) and z >= (bMinZ + pad) and z <= (bMaxZ - pad)
	end

	local poiClearCenters = {
		{ 16, -98, 16 }, { 112, 98, 16 }, -- Merchants
		{ -124, 96, 16 }, { 148, -76, 16 }, -- Altars
		{ -76, -12, 15 }, { 68, 2, 15 }, { 14, 62, 15 }, -- Watchfires/Beacons
	}
	local function nearPOI(x: number, z: number): boolean
		for _, pt in ipairs(poiClearCenters) do
			local dx, dz = x - pt[1], z - pt[2]
			if dx * dx + dz * dz < pt[3] * pt[3] then
				return true
			end
		end
		return false
	end

	local shadowCasters: { TerrainGenerator.ShadowCaster } = {}

	local function spawnProp(
		kind: string,
		lx: number,
		lz: number,
		variant: number?,
		landmarkId: string?,
		extraColor: string?,
		markerGlyph: string?,
		shadowRx: number?,
		shadowRz: number?,
		shadowStr: number?
	)
		local clx = clampX(lx)
		local clz = clampZ(lz)
		local wx = arenaOriginX + clx
		local pr: any
		if GothicProps3D.supports(kind) then
			pr = GothicProps3D.create(pf, sf, kind, wx, clz, currentStageId, variant, landmarkId, extraColor, markerGlyph)
		else
			pr = GothicPropFactory.create(pf, sf, kind, wx, clz, currentStageId, variant, landmarkId, extraColor, markerGlyph)
		end
		-- Start culled until RenderEngine.step brings visible spatial-grid cells into view!
		if pr.baseGui then pr.baseGui.Enabled = false end
		if pr.canopyGui then pr.canopyGui.Enabled = false end
		if pr.emissiveGui then pr.emissiveGui.Enabled = false end
		if pr.markerGui then pr.markerGui.Enabled = false end
		if pr.shadowGui then pr.shadowGui.Enabled = false end
		if pr.emitter then pr.emitter.Enabled = false end
		if pr.pointLight then pr.pointLight.Enabled = false end
		table.insert(props, pr)
		insertIntoGrid(propGrid, pr)
		if pr.isWindGrass then
			table.insert(windGrassProps, pr)
			insertIntoGrid(windGrassGrid, pr)
		end
		if shadowRx and shadowRz then
			-- Directional cast shadow strictly bottom-right (+X, +Z), opposite 45-deg top-left MOON_DIR (-0.707, -0.707), 28..34% max darken
			table.insert(shadowCasters, {
				x = clx,
				z = clz,
				rx = shadowRx,
				rz = shadowRz,
				offsetX = shadowRx * 0.28,
				offsetZ = shadowRz * 0.24,
				strength = math.min(0.34, shadowStr or 0.32),
			})
		end
	end

	EnvironmentProps.populateStage({
		stageId = currentStageId,
		arenaBounds = arenaBounds,
		spawnProp = spawnProp,
		inBounds = inBounds,
		nearPOI = nearPOI,
		staticRoadBraziers = staticRoadBraziers,
		stage2Braziers = stage2Braziers,
		stage3Braziers = stage3Braziers,
		stage4Braziers = stage4Braziers,
		outerQuarryKilns = outerQuarryKilns,
		addShadowCaster = function(x: number, z: number, rx: number, rz: number, offX: number, offZ: number, str: number)
			table.insert(shadowCasters, {
				x = x,
				z = z,
				rx = rx,
				rz = rz,
				offsetX = offX,
				offsetZ = offZ,
				strength = math.min(0.34, str),
			})
		end,
	})

	WaterfallSystem.build(currentStageId, arenaOriginX)
	StageLandmarks3D.build(currentStageId, arenaOriginX)
	TerrainGenerator.configure(arenaOriginX, currentStageId, arenaBounds, shadowCasters, buildGroundLightList(currentStageId))
end

function RenderEngine.init(graphicsManager: any)
	graphicsMgr = graphicsManager

	local w = workspace:FindFirstChild("AsciiWorld")
	if not w or not w:IsA("Folder") then
		w = Instance.new("Folder")
		w.Name = "AsciiWorld"
		w.Parent = workspace
	end
	worldRoot = w :: Folder

	for _, legacyName in ipairs({ "FloorChunks", "Props", "Entities", "Effects" }) do
		local old = w:FindFirstChild(legacyName)
		if old then
			old:Destroy()
		end
	end

	groundFolder = getOrCreateFolder(w, "Layer0_Ground")
	shadowsFolder = getOrCreateFolder(w, "Layer1_Shadows")
	propsFolder = getOrCreateFolder(w, "Layer2_WorldProps")
	actorsFolder = getOrCreateFolder(w, "Layer2_Actors")
	vfxFolder = getOrCreateFolder(w, "Layer3_VFX")
	atmoFolder = getOrCreateFolder(w, "Layer4_Atmosphere")

	TerrainGenerator.init(groundFolder :: Folder, graphicsManager)
	POILandmarks3D.init(propsFolder :: Folder)
	StageLandmarks3D.init(propsFolder :: Folder)
	WaterfallSystem.init(propsFolder :: Folder)
	AtmosphereController.init(atmoFolder :: Folder, graphicsManager)
	if graphicsManager and graphicsManager.onSettingsChanged and not graphicsListenerBound then
		graphicsListenerBound = true
		if graphicsManager.getSettings then
			local initSet = graphicsManager.getSettings()
			if initSet and initSet.palette then
				lastGraphicsPalette = initSet.palette
			end
		end
		graphicsManager.onSettingsChanged(function(st: any)
			AtmosphereController.syncFromGraphicsSettings(st)
			WaterfallSystem.syncFromGraphicsSettings(st)
			local newPal = if st and type(st.palette) == "string" then st.palette else "cinder"
			if newPal ~= lastGraphicsPalette then
				lastGraphicsPalette = newPal
				TerrainGenerator.setGroundLights(buildGroundLightList(currentStageId))
			end
		end, true)
	end
	if not flashPool then
		flashPool = ObjectPool.new(createFlashSlot, resetFlashSlot, 12)
	end

	RenderEngine.applyBiomeLighting(currentStageId)
	rebuildWorldProps()
	TerrainGenerator.updateFocus(0, 0, 0, true)
	RenderEngine.step(0.016, 0, 0, 0, 0, false, false)
end

function RenderEngine.setArenaOrigin(originX: number, stageId: string, bounds: any)
	arenaOriginX = originX or 0
	currentStageId = stageId or "forest"
	if bounds then
		arenaBounds = bounds
	end
	local hadAnyLit = hearthLit or bellTolled
	for _ in pairs(litWatchfires) do hadAnyLit = true; break end
	for _ in pairs(discoveredStations) do hadAnyLit = true; break end
	table.clear(litWatchfires)
	table.clear(discoveredStations)
	hearthLit = false
	bellTolled = false

	local targetKey = currentStageId .. ":" .. tostring(arenaOriginX)
	RenderEngine.applyBiomeLighting(currentStageId)
	if builtKey ~= targetKey then
		builtKey = ""
		rebuildWorldProps()
		POILandmarks3D.setArenaOrigin(arenaOriginX)
		TerrainGenerator.updateFocus(arenaOriginX, 0, animClock, true)
	elseif hadAnyLit then
		TerrainGenerator.setGroundLights(buildGroundLightList(currentStageId))
		TerrainGenerator.updateFocus(arenaOriginX, 0, animClock, true)
	end
	RenderEngine.step(0.016, arenaOriginX, 0, arenaOriginX, 0, false, false)
end

function RenderEngine.syncVigilState(vg: any)
	if not vg then
		return
	end
	local dirtyX: number?, dirtyZ: number?, dirtyR: number? = nil, nil, nil
	local lightChanges = 0
	if vg.fires then
		for id, lit in pairs(vg.fires) do
			if (lit == true) ~= (litWatchfires[id] == true) then
				litWatchfires[id] = (lit == true)
				lightChanges += 1
				for _, wf in ipairs(VigilWorld.Watchfires) do
					if wf.id == id then dirtyX, dirtyZ, dirtyR = wf.x, wf.z, 26; break end
				end
			end
		end
	end
	if vg.stations then
		for id, done in pairs(vg.stations) do
			if id == "beacon" and (done == true) ~= (discoveredStations[id] == true) then
				lightChanges += 1
				local bcn = VigilWorld.SurveyStations[3]
				dirtyX, dirtyZ, dirtyR = bcn.x, bcn.z, 30
			end
			discoveredStations[id] = (done == true)
		end
	end
	if (vg.hearth == true) ~= hearthLit then
		hearthLit = (vg.hearth == true)
		lightChanges += 1
		dirtyX, dirtyZ, dirtyR = VigilWorld.WaysideHearth.x, VigilWorld.WaysideHearth.z, 22
	end
	bellTolled = (vg.bell == true)
	if lightChanges == 1 and dirtyX and dirtyZ and dirtyR then
		TerrainGenerator.setGroundLights(buildGroundLightList(currentStageId), dirtyX, dirtyZ, dirtyR)
		AtmosphereController.setLightSources(buildAtmosphereBrazierList(currentStageId))
	elseif lightChanges > 1 then
		TerrainGenerator.setGroundLights(buildGroundLightList(currentStageId))
		AtmosphereController.setLightSources(buildAtmosphereBrazierList(currentStageId))
	end
end

function RenderEngine.syncPOIState(poi: any)
	if not poi then return end
	POILandmarks3D.sync(poi, arenaOriginX)
	if not poi.beacons then return end
	local dirtyX: number?, dirtyZ: number?, dirtyR: number? = nil, nil, nil
	local lightChanges = 0
	for _, b in ipairs(poi.beacons) do
		local isLit = (b.state == "Lit" or b.state == "Claimed")
		if isLit ~= (litWatchfires[b.id] == true) then
			litWatchfires[b.id] = isLit
			lightChanges += 1
			dirtyX, dirtyZ, dirtyR = b.x, b.z, 26
		end
	end
	if lightChanges == 1 and dirtyX and dirtyZ and dirtyR then
		TerrainGenerator.setGroundLights(buildGroundLightList(currentStageId), dirtyX, dirtyZ, dirtyR)
		AtmosphereController.setLightSources(buildAtmosphereBrazierList(currentStageId))
	elseif lightChanges > 1 then
		TerrainGenerator.setGroundLights(buildGroundLightList(currentStageId))
		AtmosphereController.setLightSources(buildAtmosphereBrazierList(currentStageId))
	end
end

function RenderEngine.clearPOIState()
	POILandmarks3D.clear()
end

function RenderEngine.setPinnedLandmark(landmarkId: string?)
	pinnedLandmarkId = landmarkId
end

local MAX_DYNAMIC_LIGHTS = 12

function RenderEngine.spawnLightFlash(wx: number, wz: number, color: Color3, brightness: number, range: number, duration: number)
	if not flashPool then
		return
	end
	local fl: LightFlash
	if #activeFlashes >= MAX_DYNAMIC_LIGHTS then
		-- Evict dimmest / oldest fading flash so hard cap MAX_DYNAMIC_LIGHTS = 12 is strictly enforced
		local evictIdx = 1
		local lowestScore = math.huge
		for i = 1, #activeFlashes do
			local cand = activeFlashes[i]
			local rem = math.max(0, 1 - (cand.age / math.max(0.01, cand.life)))
			local sc = cand.startBrightness * rem
			if sc < lowestScore then
				lowestScore = sc
				evictIdx = i
			end
		end
		fl = activeFlashes[evictIdx]
	else
		fl = flashPool:acquire()
		table.insert(activeFlashes, fl)
	end
	fl.part.CFrame = CFrame.new(wx, 3.2, wz)
	fl.light.Color = color
	fl.light.Brightness = brightness
	fl.light.Range = range
	fl.light.Enabled = true
	fl.age = 0
	fl.life = math.max(0.05, duration)
	fl.startBrightness = brightness
end

function RenderEngine.impulseGrassWave(wx: number, wz: number, radius: number, strength: number?)
	if #windGrassProps == 0 then
		return
	end
	local r2 = radius * radius
	local str = math.clamp(strength or 1.0, 0.2, 1.5)
	local minCx = math.floor((wx - radius) / PROP_CELL)
	local maxCx = math.floor((wx + radius) / PROP_CELL)
	local minCz = math.floor((wz - radius) / PROP_CELL)
	local maxCz = math.floor((wz + radius) / PROP_CELL)
	for cx = minCx, maxCx do
		local rowOff = cx * 4096
		for cz = minCz, maxCz do
			local bucket = windGrassGrid[rowOff + cz]
			if bucket then
				for i = 1, #bucket do
					local pr = bucket[i]
					local dx = pr.wx - wx
					local dz = pr.wz - wz
					local d2 = dx * dx + dz * dz
					if d2 < r2 and d2 > 0.01 then
						local d = math.sqrt(d2)
						local falloff = (1 - d / radius) * str
						if falloff > pr.bendAmount then
							pr.bendAmount = math.min(1.0, falloff)
							pr.bendDirX = dx / d
							pr.bendDirZ = dz / d
						end
					end
				end
			end
		end
	end
end

function RenderEngine.getActorsFolder(): Folder?
	return actorsFolder
end

function RenderEngine.getShadowsFolder(): Folder?
	return shadowsFolder
end

function RenderEngine.getVfxFolder(): Folder?
	return vfxFolder
end

function RenderEngine.getWorldRoot(): Folder?
	return worldRoot
end

function RenderEngine.step(dt: number, focusX: number, focusZ: number, heroX: number, heroZ: number, heroDashing: boolean, heroMoving: boolean)
	animClock += dt

	TerrainGenerator.updateFocus(focusX, focusZ, animClock)
	TerrainGenerator.stepAnimation(dt, animClock)
	POILandmarks3D.step(animClock, focusX, focusZ)
	StageLandmarks3D.step(animClock, focusX, focusZ, heroX, heroZ)
	WaterfallSystem.step(dt, focusX, focusZ, heroX, heroZ)
	AtmosphereController.step(dt, focusX, focusZ, heroX, heroZ)

	if heroDashing then
		RenderEngine.impulseGrassWave(heroX, heroZ, 12.5, 1.15)
	elseif heroMoving then
		RenderEngine.impulseGrassWave(heroX, heroZ, 6.2, 0.48)
	end

	for i = #activeFlashes, 1, -1 do
		local fl = activeFlashes[i]
		fl.age += dt
		if fl.age >= fl.life then
			flashPool:release(fl)
			table.remove(activeFlashes, i)
		else
			local t = 1.0 - (fl.age / fl.life)
			fl.light.Brightness = fl.startBrightness * (t * t)
		end
	end

	local pal = BiomePalettes.get(currentStageId)
	local propTick = math.floor(animClock * 4.0)
	local doPropAnim = (propTick ~= lastPropTick)
	if doPropAnim then lastPropTick = propTick end

	local all3Lit = true
	for _, wf in ipairs(VigilWorld.Watchfires) do
		if not litWatchfires[wf.id] then
			all3Lit = false
			break
		end
	end

	local wfBaseText: string? = nil
	local wfEmisText: string? = nil
	local litFlameText: string? = nil

	if doPropAnim then
		litFlameText = GothicPropFactory.buildFlameText(pal, propTick, true)
	end

	local lightCandidates = lightCandidatesScratch
	table.clear(lightCandidates)

	local nextVis = nextVisibleScratch
	table.clear(nextVis)

	local minCx = math.floor((focusX - 68) / PROP_CELL)
	local maxCx = math.floor((focusX + 68) / PROP_CELL)
	local minCz = math.floor((focusZ - 54) / PROP_CELL)
	local maxCz = math.floor((focusZ + 54) / PROP_CELL)

	for cx = minCx, maxCx do
		local rowOff = cx * 4096
		for cz = minCz, maxCz do
			local bucket = propGrid[rowOff + cz]
			if not bucket then
				continue
			end
			for i = 1, #bucket do
				local pr = bucket[i]
				local dx = pr.wx - focusX
				local dz = pr.wz - focusZ
				local adx = math.abs(dx)
				local adz = math.abs(dz)
				local inFrustum = if pr.isWindGrass
					then (adx <= 52 and adz <= 42)
					else (adx <= 66 and adz <= 52)
				if not inFrustum then
					continue
				end

				nextVis[pr] = true
				if not visibleProps[pr] then
					visibleProps[pr] = true
					if pr.baseGui then pr.baseGui.Enabled = true end
					if pr.canopyGui then pr.canopyGui.Enabled = true end
					if pr.emissiveGui then pr.emissiveGui.Enabled = true end
					if pr.markerGui then pr.markerGui.Enabled = true end
					if pr.shadowGui then pr.shadowGui.Enabled = true end
					if pr.emitter then pr.emitter.Enabled = (pr.baseLightBrightness > 0.4) end
				end

				-- Smooth Occlusion Fade (0.50 over 0.15s), 3D Landmark Rotation, Tree/Willow Sway & Dash-Flattening Grass
				if pr.is3D then
					GothicProps3D.stepProp(pr, dt, animClock, heroX, heroZ)
				else
					EnvironmentProps.stepProp(pr, dt, animClock, heroX, heroZ)
				end

				local activeLightBase = pr.baseLightBrightness
				if pr.kind == "watchfire" and pr.landmarkId then
					local isLit = (litWatchfires[pr.landmarkId] == true)
					activeLightBase = if isLit then pal.brazierLightBrightness else 0.0
					if pr.is3D then
						GothicProps3D.setFlameVisible(pr, isLit)
					elseif doPropAnim and pr.emissiveLabel then
						local nxt = if isLit then (litFlameText :: string) else ""
						if pr.emissiveLabel.Text ~= nxt then pr.emissiveLabel.Text = nxt end
					end
					if pr.emitter then
						if pr.emitter.Enabled ~= isLit then
							pr.emitter.Enabled = isLit
							pr.emitter.Rate = if isLit then 4 else 0
						end
					end
					if pr.markerLabel then
						pr.markerLabel.Visible = (not isLit) or (pinnedLandmarkId == pr.landmarkId)
					end
				elseif pr.kind == "road_brazier" or pr.kind == "candelabra" or pr.kind == "teal_brazier" or pr.kind == "memorial_brazier" then
					if (not pr.is3D) and doPropAnim and pr.emissiveLabel then
						pr.emissiveLabel.Text = litFlameText :: string
					end
				elseif pr.kind == "beacon" then
					local bLit = (discoveredStations["beacon"] == true)
					activeLightBase = if bLit then pal.brazierLightBrightness * 1.15 else 0.6
					if pr.is3D then
						GothicProps3D.setFlameVisible(pr, bLit)
					elseif doPropAnim and pr.emissiveLabel then
						local nxt = if bLit then (litFlameText :: string) else ""
						if pr.emissiveLabel.Text ~= nxt then pr.emissiveLabel.Text = nxt end
					end
					if pr.emitter then
						if pr.emitter.Enabled ~= bLit then
							pr.emitter.Enabled = bLit
							pr.emitter.Rate = if bLit then 5 else 0
						end
					end
					if pr.markerLabel then
						pr.markerLabel.Visible = (not bLit) or (pinnedLandmarkId == "beacon")
					end
				elseif pr.kind == "hearth" then
					activeLightBase = if hearthLit then pal.brazierLightBrightness else 0.0
					if pr.is3D then
						GothicProps3D.setFlameVisible(pr, hearthLit)
					elseif doPropAnim and pr.emissiveLabel then
						local nxt = if hearthLit then (litFlameText :: string) else ""
						if pr.emissiveLabel.Text ~= nxt then pr.emissiveLabel.Text = nxt end
					end
					if pr.emitter then
						if pr.emitter.Enabled ~= hearthLit then
							pr.emitter.Enabled = hearthLit
							pr.emitter.Rate = if hearthLit then 4 else 0
						end
					end
					if pr.markerLabel then
						pr.markerLabel.Visible = (not hearthLit) or (pinnedLandmarkId == "hearth")
					end
				elseif pr.kind == "waterfall" then
					if doPropAnim then
						if not wfBaseText then
							wfBaseText, wfEmisText = GothicPropFactory.buildWaterfallText(pal, propTick)
						end
						pr.baseLabel.Text = wfBaseText :: string
						if pr.emissiveLabel then
							pr.emissiveLabel.Text = wfEmisText :: string
						end
					end
				elseif pr.landmarkId == "mill" and pr.markerLabel then
					pr.markerLabel.Visible = (not discoveredStations["mill"]) or (pinnedLandmarkId == "mill")
				elseif pr.kind == "stars" and pr.markerLabel then
					pr.markerLabel.Visible = (not discoveredStations["stars"]) or (pinnedLandmarkId == "stars")
				elseif pr.kind == "desk" and pr.markerLabel then
					local allCharted = discoveredStations["mill"] and discoveredStations["stars"] and discoveredStations["beacon"]
					pr.markerLabel.Visible = (not allCharted) or (pinnedLandmarkId == "desk")
				elseif pr.landmarkId == "bell" and pr.markerLabel then
					pr.markerLabel.Visible = (all3Lit and not bellTolled) or (pinnedLandmarkId == "bell")
				end

				if pr.pointLight then
					if activeLightBase > 0.05 then
						table.insert(lightCandidates, { pr = pr, d2 = dx * dx + dz * dz, baseBr = activeLightBase })
					else
						pr.pointLight.Enabled = false
					end
				end
			end
		end
	end

	-- Disable any previously visible prop that moved outside the frustum!
	for pr in pairs(visibleProps) do
		if not nextVis[pr] then
			visibleProps[pr] = nil
			if pr.baseGui then pr.baseGui.Enabled = false end
			if pr.canopyGui then pr.canopyGui.Enabled = false end
			if pr.emissiveGui then pr.emissiveGui.Enabled = false end
			if pr.markerGui then pr.markerGui.Enabled = false end
			if pr.shadowGui then pr.shadowGui.Enabled = false end
			if pr.emitter then pr.emitter.Enabled = false end
			if pr.pointLight and pr.pointLight.Enabled then
				pr.pointLight.Enabled = false
			end
		end
	end

	if doPropAnim then
		if #lightCandidates > MAX_ACTIVE_POINT_LIGHTS then
			table.sort(lightCandidates, function(a, b)
				return a.d2 < b.d2
			end)
		end
		for idx = 1, #lightCandidates do
			local c = lightCandidates[idx]
			local pl = c.pr.pointLight :: PointLight
			if idx <= MAX_ACTIVE_POINT_LIGHTS then
				if not pl.Enabled then pl.Enabled = true end
				local flicker = 1.0 + 0.08 * math.sin(animClock * 5.0 + c.pr.lightPhase)
				pl.Brightness = c.baseBr * flicker
			else
				if pl.Enabled then pl.Enabled = false end
			end
		end
	end
end

function RenderEngine.setBloodMoon(intensity: number)
	AtmosphereController.setBloodMoon(intensity)
end

function RenderEngine.triggerBloodMoonPulse(durationSec: number, intensity: number?)
	AtmosphereController.triggerBloodMoonPulse(durationSec, intensity)
end

function RenderEngine.getBloodMoonIntensity(): number
	return AtmosphereController.getBloodMoonIntensity()
end

function RenderEngine.getStats(): { propCount: number, editableTerrain: boolean, stageId: string }
	return {
		propCount = #props,
		editableTerrain = TerrainGenerator.isUsingEditableImage(),
		stageId = currentStageId,
	}
end

return RenderEngine
