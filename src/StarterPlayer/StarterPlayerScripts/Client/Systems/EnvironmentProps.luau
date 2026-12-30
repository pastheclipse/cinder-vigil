--!strict
--!optimize 2
-- EnvironmentProps.luau
-- Stage 4 Overhaul: Centralized 4-Biome European Dark-Gothic Environment Prop Catalog,
-- Spawn Tables & Live Animation Controller (Occlusion Fade 0.50 / 0.15s, Tree/Willow Sway, Dash Grass Flatten).
--   * Strictly European dark gothic across all 4 districts (0% Japanese elements, 0% dark box frames!)
--   * Stage 1 (Cursed Thicket): pines, dead oaks, weeping willows, stumps/logs, chapels/crypts, gothic arches,
--     gravestones/crosses, gargoyles, iron fences, swaying grass, reeds, puddles, roots, glow mushrooms
--   * Stage 2 (Forgotten Scriptorium): carved bookshelves, gothic columns, tome stacks, candelabras, torn carpets, stained glass
--   * Stage 3 (Ossuary Catacombs): bone ossuary alcoves, sarcophagi, hanging chains, turquoise braziers, cavern puddles/spores
--   * Stage 4 (Chapel of Ash): ruined cathedral arches, charred pews, weeping angels, glowing ember cracks, memorial braziers

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local BiomePalettes = require(Shared:WaitForChild("BiomePalettes"))
local BridgeRegistry = require(Systems:WaitForChild("BridgeRegistry"))

local VigilWorld = GameConfig.VigilWorld

local EnvironmentProps = {}

export type SpawnFn = (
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
) -> ()

export type BuildContext = {
	stageId: string,
	arenaBounds: { minX: number, maxX: number, minZ: number, maxZ: number },
	spawnProp: SpawnFn,
	inBounds: (lx: number, lz: number, pad: number) -> boolean,
	nearPOI: (lx: number, lz: number) -> boolean,
	staticRoadBraziers: { { number } },
	stage2Braziers: { { number } },
	stage3Braziers: { { number } },
	stage4Braziers: { { number } },
	outerQuarryKilns: { { number } },
	addShadowCaster: (x: number, z: number, rx: number, rz: number, offX: number, offZ: number, str: number) -> (),
}

local function hash2(x: number, z: number, seed: number): number
	local n = math.sin(x * 127.1 + z * 311.7 + seed * 74.7) * 43758.5453123
	return n - math.floor(n)
end

local function nearAnyWaterfall(lx: number, lz: number, stageId: string, padX: number?, padZ: number?): boolean
	local wfs = VigilWorld.getWaterfalls(stageId)
	if not wfs or #wfs == 0 then
		return false
	end
	local px = padX or 5.5
	local pz = padZ or 5.5
	for i = 1, #wfs do
		local wf = wfs[i]
		if math.abs(lx - wf.colX) <= (wf.colRx + px) and math.abs(lz - wf.z) <= (wf.colRz + pz + 3.0) then
			return true
		end
	end
	return false
end

local function distPointToSegSq(px: number, pz: number, ax: number, az: number, bx: number, bz: number): number
	local dx, dz = bx - ax, bz - az
	local len2 = dx * dx + dz * dz
	local t = if len2 > 0.001 then math.clamp(((px - ax) * dx + (pz - az) * dz) / len2, 0, 1) else 0
	local cx, cz = ax + dx * t, az + dz * t
	return (px - cx) * (px - cx) + (pz - cz) * (pz - cz)
end

-- ============================================================================
-- STAGE 2: FORGOTTEN SCRIPTORIUM
-- ============================================================================
local function populateStage2(ctx: BuildContext)
	local spawnProp = ctx.spawnProp
	local function spawnClean(kind: string, lx: number, lz: number, v: number?, sRx: number?, sRz: number?, sStr: number?)
		if not ctx.inBounds(lx, lz, 10) then return end
		if ctx.nearPOI(lx, lz) then return end
		spawnProp(kind, lx, lz, v, nil, nil, nil, sRx, sRz, sStr)
	end

	-- Warm standing candelabras & archival braziers lining the nave
	for i, b in ipairs(ctx.stage2Braziers) do
		local kind = if (i % 2 == 0) then "candelabra" else "road_brazier"
		spawnClean(kind, b[1], b[2], (i % 3) + 1, 3.2, 2.2, 0.28)
	end

	-- Grand Carved Bookshelf Galleries lining expanded ±350x±170 Archive Cloisters
	for lx = -324, 324, 36 do
		local v = (math.abs(math.floor(lx / 36)) % 3) + 1
		spawnClean("bookshelf", lx, -78, v, 7.2, 4.4, 0.34)
		spawnClean("bookshelf", lx, 78, ((v + 1) % 3) + 1, 7.2, 4.4, 0.34)
		if math.abs(lx) > 40 then
			spawnClean("bookshelf", lx, -138, ((v + 2) % 3) + 1, 7.2, 4.4, 0.34)
			spawnClean("bookshelf", lx, 138, v, 7.2, 4.4, 0.34)
		end
	end
	for i, lz in ipairs({ -96, -46, 0, 46, 96 }) do
		spawnClean("bookshelf", -320, lz, (i % 3) + 1, 7.2, 4.4, 0.34)
		spawnClean("bookshelf", 320, lz, ((i + 1) % 3) + 1, 7.2, 4.4, 0.34)
	end

	-- Pointed Gothic Cloister Arches & Cracked Stained Glass Windows
	for i, ax in ipairs({ -296, -220, -148, -74, 0, 74, 148, 220, 296 }) do
		local k = if (i % 2 == 0) then "stained_glass" else "ruin_arch"
		spawnClean(k, ax, -56, (i % 2) + 1, 6.5, 3.8, 0.32)
		spawnClean(if k == "stained_glass" then "ruin_arch" else "stained_glass", ax, 56, ((i + 1) % 2) + 1, 6.5, 3.8, 0.32)
	end

	-- Stacked Folios & Chained Reading Lecterns (tome_stack, variants 1..3)
	for i, ts in ipairs({
		{ -196, -24 }, { -118, -22 }, { -42, -20 }, { 42, -20 }, { 118, -22 }, { 196, -24 },
		{ -196, 24 }, { -118, 22 }, { -42, 20 }, { 42, 20 }, { 118, 22 }, { 196, 24 },
		{ -254, -92 }, { 254, -92 }, { -254, 92 }, { 254, 92 },
	}) do
		spawnClean("tome_stack", ts[1], ts[2], (i % 3) + 1, 3.8, 2.4, 0.28)
	end

	-- Frayed Burgundy & Gold Torn Carpets underfoot (zero collision)
	for i, tc in ipairs({
		{ -180, 0 }, { -96, 0 }, { -28, 0 }, { 28, 0 }, { 96, 0 }, { 180, 0 },
		{ -140, -68 }, { 140, -68 }, { -140, 68 }, { 140, 68 },
	}) do
		spawnClean("torn_carpet", tc[1], tc[2], (i % 2) + 1, nil, nil, nil)
	end

	-- Guardian Statues & Gargoyles framing Relic Sanctums
	for i, st in ipairs({ { -132, -20 }, { -88, 20 }, { 88, -20 }, { 132, 20 }, { -250, -56 }, { 250, 56 } }) do
		spawnClean(if i % 3 == 0 then "gargoyle_statue" else "angel_statue", st[1], st[2], (i % 3) + 1, 7.0, 4.4, 0.34)
	end
	for i, st in ipairs({ { -132, 20 }, { -88, -20 }, { 88, 20 }, { 132, -20 }, { -250, 56 }, { 250, -56 } }) do
		spawnClean("warden_statue", st[1], st[2], (i % 3) + 1, 7.0, 4.4, 0.34)
	end

	-- Archival Vault Chapels/Crypts in the 4 Corners + Floor Cracks
	for i, cr in ipairs({ { -260, -106 }, { 260, -106 }, { -260, 106 }, { 260, 106 } }) do
		spawnClean("crypt", cr[1], cr[2], (i % 3) + 1, 8.5, 5.5, 0.34)
	end
	for i, rk in ipairs({ { -162, -12 }, { -52, 14 }, { 64, -14 }, { 164, 12 }, { -212, 46 }, { 212, -46 } }) do
		spawnClean("roots", rk[1], rk[2], 3, nil, nil, nil)
	end

	for _, pl in ipairs(VigilWorld.Stage2Pillars) do
		ctx.addShadowCaster(pl.x, pl.z, 7.5, 5.2, 2.2, 1.6, 0.34)
	end
end

-- ============================================================================
-- STAGE 3: OSSUARY CATACOMBS (With 2 Underground Aqueduct Waterfalls in WaterfallSystem!)
-- ============================================================================
local function populateStage3(ctx: BuildContext)
	local spawnProp = ctx.spawnProp
	local function spawnClean(kind: string, lx: number, lz: number, v: number?, sRx: number?, sRz: number?, sStr: number?)
		if not ctx.inBounds(lx, lz, 10) then return end
		if ctx.nearPOI(lx, lz) then return end
		if nearAnyWaterfall(lx, lz, ctx.stageId, 4.5, 5.0) then return end
		spawnProp(kind, lx, lz, v, nil, nil, nil, sRx, sRz, sStr)
	end

	-- Turquoise Catacomb Braziers
	for i, b in ipairs(ctx.stage3Braziers) do
		spawnClean("teal_brazier", b[1], b[2], (i % 3) + 1, 3.2, 2.2, 0.28)
	end

	-- Recessed Bone Ossuary Alcoves (ossuary_alcove, variants 1..3) lining expanded ±275 Vault Chambers
	local alcoves = {
		{ -168, -168 }, { -56, -168 }, { 56, -168 }, { 168, -168 },
		{ -168, -56 }, { 168, -56 }, { -168, 56 }, { 168, 56 },
		{ -168, 168 }, { -56, 168 }, { 56, 168 }, { 168, 168 },
		{ -224, -112 }, { 224, -112 }, { -224, 112 }, { 224, 112 },
		{ -112, -224 }, { 112, -224 }, { -112, 224 }, { 112, 224 },
	}
	for i, al in ipairs(alcoves) do
		spawnClean("ossuary_alcove", al[1], al[2], (i % 3) + 1, 7.0, 4.6, 0.34)
	end

	-- Carved Limestone Sarcophagi (sarcophagus, variants 1..3)
	for i, sc in ipairs({
		{ -78, -42 }, { 78, -42 }, { -78, 42 }, { 78, 42 },
		{ -146, -96 }, { 146, -96 }, { -146, 96 }, { 146, 96 },
		{ -36, 138 }, { 36, 138 }, { -188, 0 }, { 188, 0 },
	}) do
		spawnClean("sarcophagus", sc[1], sc[2], (i % 3) + 1, 6.2, 3.8, 0.32)
	end

	-- Dangling Iron Vault Chains & Bone Cages (hanging_chains, subtle sway)
	for i, hc in ipairs({
		{ -46, -68 }, { 46, -68 }, { -46, 68 }, { 46, 68 },
		{ -128, -32 }, { 128, -32 }, { -128, 32 }, { 128, 32 },
		{ -86, -148 }, { 86, -148 }, { -86, 148 }, { 86, 148 },
	}) do
		spawnClean("hanging_chains", hc[1], hc[2], (i % 3) + 1, nil, nil, nil)
	end

	-- Catacomb Pointed Bone-Vault Arches & Ribbed Columns
	for i, ar in ipairs({
		{ -84, -84 }, { 84, -84 }, { -84, 84 }, { 84, 84 },
		{ 0, -64 }, { 0, 64 }, { -64, 0 }, { 64, 0 },
		{ -152, -26 }, { 152, -26 }, { -152, 26 }, { 152, 26 },
		{ -28, -152 }, { 28, -152 }, { -28, 152 }, { 28, 152 },
	}) do
		spawnClean("ruin_arch", ar[1], ar[2], (i % 3) + 1, 6.5, 3.8, 0.32)
	end

	-- Vault Crypts, Gargoyles, Wardens & Celtic Gravestones
	for i, cr in ipairs({ { -184, -138 }, { 184, -138 }, { -184, 138 }, { 184, 138 }, { -140, -190 }, { 140, -190 }, { -140, 190 }, { 140, 190 } }) do
		spawnClean("crypt", cr[1], cr[2], (i % 3) + 1, 8.5, 5.5, 0.34)
	end
	for i, st in ipairs({ { -44, -84 }, { 44, -84 }, { -44, 84 }, { 44, 84 } }) do
		spawnClean("gargoyle_statue", st[1], st[2], (i % 3) + 1, 6.4, 4.0, 0.34)
	end
	for i, st in ipairs({ { -142, -78 }, { 142, -78 }, { -142, 78 }, { 142, 78 } }) do
		spawnClean("angel_statue", st[1], st[2], (i % 3) + 1, 7.2, 4.6, 0.34)
	end
	for i, gs in ipairs({
		{ -82, -138 }, { -96, -148 }, { 82, -138 }, { 96, -148 },
		{ -82, 138 }, { -96, 148 }, { 82, 138 }, { 96, 148 },
		{ -138, -42 }, { -146, 42 }, { 138, -42 }, { 146, 42 },
	}) do
		spawnClean("gravestone", gs[1], gs[2], (i % 4) + 1, 3.2, 2.2, 0.28)
	end

	-- Damp subterranean cistern puddles & bioluminescent catacomb spores
	for i, pd in ipairs({
		{ -56, -96 }, { 56, -96 }, { -34, -104 }, { 34, -104 },
		{ -92, 18 }, { 92, -18 }, { -22, 48 }, { 22, -48 },
	}) do
		spawnClean("puddle", pd[1], pd[2], (i % 3) + 1, nil, nil, nil)
	end
	for i, sh in ipairs({
		{ -72, -108 }, { -40, -108 }, { 40, -108 }, { 72, -108 },
		{ -124, -64 }, { 124, 64 }, { -62, 118 }, { 62, -162 },
	}) do
		spawnClean("glow_shrooms", sh[1], sh[2], (i % 3) + 1, nil, nil, nil)
	end

	-- Subterranean Cavern Perimeter Cliffs (3 variants)
	local b = ctx.arenaBounds
	local edgeMinX, edgeMaxX = b.minX + 16, b.maxX - 16
	local edgeMinZ, edgeMaxZ = b.minZ + 16, b.maxZ - 16
	for px = edgeMinX, edgeMaxX, 34 do
		local v = (math.abs(math.floor(px / 34)) % 3) + 1
		spawnClean("cliff", px, edgeMinZ, v, 11, 5.5, 0.34)
		spawnClean("cliff", px, edgeMaxZ, ((v + 1) % 3) + 1, 11, 5.5, 0.34)
	end
	for pz = edgeMinZ + 32, edgeMaxZ - 32, 34 do
		local v = (math.abs(math.floor(pz / 34)) % 3) + 1
		spawnClean("cliff", edgeMinX, pz, v, 11, 5.5, 0.34)
		spawnClean("cliff", edgeMaxX, pz, ((v + 1) % 3) + 1, 11, 5.5, 0.34)
	end

	for _, pl in ipairs(VigilWorld.Stage3Pillars) do
		ctx.addShadowCaster(pl.x, pl.z, 8.0, 5.6, 2.4, 1.8, 0.34)
	end
end

-- ============================================================================
-- STAGE 4: CHAPEL OF ASH
-- ============================================================================
local function populateStage4(ctx: BuildContext)
	local spawnProp = ctx.spawnProp
	local function spawnClean(kind: string, lx: number, lz: number, v: number?, sRx: number?, sRz: number?, sStr: number?)
		if not ctx.inBounds(lx, lz, 10) then return end
		if ctx.nearPOI(lx, lz) then return end
		spawnProp(kind, lx, lz, v, nil, nil, nil, sRx, sRz, sStr)
	end

	-- Massive Towering Memorial Braziers & Road Braziers
	for i, b in ipairs(ctx.stage4Braziers) do
		local k = if (i % 2 == 1) then "memorial_brazier" else "road_brazier"
		spawnClean(k, b[1], b[2], (i % 2) + 1, if k == "memorial_brazier" then 5.2 else 3.2, 3.0, 0.30)
	end

	-- Ruined Obsidian Cathedral Nave & Transept Arches (expanded ±285 Chapel of Ash!)
	for i, ar in ipairs({
		{ -44, -66 }, { 44, -66 }, { -44, 66 }, { 44, 66 },
		{ -98, -32 }, { 98, -32 }, { -98, 32 }, { 98, 32 },
		{ -164, -68 }, { 164, -68 }, { -164, 68 }, { 164, 68 },
		{ -68, -164 }, { 68, -164 }, { -68, 164 }, { 68, 164 },
		{ -228, -96 }, { 228, -96 }, { -228, 96 }, { 228, 96 },
		{ -96, -228 }, { 96, -228 }, { -96, 228 }, { 96, 228 },
	}) do
		spawnClean("cathedral_arch", ar[1], ar[2], (i % 3) + 1, 7.6, 4.4, 0.34)
	end

	-- Charred Cathedral Pews lining the Ash Sanctuary Aisles (charred_pew, variants 1..3)
	for i, pw in ipairs({
		{ -34, -24 }, { -34, -8 }, { -34, 8 }, { -34, 24 },
		{ 34, -24 }, { 34, -8 }, { 34, 8 }, { 34, 24 },
		{ -118, -88 }, { 118, -88 }, { -118, 88 }, { 118, 88 },
	}) do
		spawnClean("charred_pew", pw[1], pw[2], (i % 3) + 1, 5.2, 2.8, 0.30)
	end

	-- Glowing Smoking Molten Lava / Ember Fissures underfoot (ember_crack, variants 1..3)
	for i, ec in ipairs({
		{ -54, 0 }, { 54, 0 }, { 0, -48 }, { 0, 48 },
		{ -88, -64 }, { 88, -64 }, { -88, 64 }, { 88, 64 },
		{ -142, 0 }, { 142, 0 }, { 0, -134 }, { 0, 134 },
		{ -164, -118 }, { 164, 118 }, { -164, 118 }, { 164, -118 },
	}) do
		spawnClean("ember_crack", ec[1], ec[2], (i % 3) + 1, nil, nil, nil)
	end

	-- Charred Gothic Spires + Weeping Angels + Gargoyles + Mausoleums + Volcanic Boulders
	for i, sp in ipairs({
		{ -122, -46, 3 }, { 122, -46, 3 }, { -122, 46, 3 }, { 122, 46, 3 },
		{ -46, -122, 2 }, { 46, -122, 2 }, { -46, 122, 2 }, { 46, 122, 2 },
		{ -188, -112, 3 }, { 188, -112, 3 }, { -188, 112, 3 }, { 188, 112, 3 },
		{ -112, -188, 3 }, { 112, -188, 3 }, { -112, 188, 3 }, { 112, 188, 3 },
	}) do
		spawnClean("cypress", sp[1], sp[2], sp[3], 7.6, 5.0, 0.34)
	end
	for i, st in ipairs({ { -44, -44 }, { 44, -44 }, { -134, -112 }, { 134, -112 } }) do
		spawnClean("angel_statue", st[1], st[2], (i % 3) + 1, 7.5, 4.8, 0.34)
	end
	for i, st in ipairs({ { -44, 44 }, { 44, 44 }, { -134, 112 }, { 134, 112 } }) do
		spawnClean(if i % 2 == 0 then "gargoyle_statue" else "warden_statue", st[1], st[2], (i % 3) + 1, 7.2, 4.6, 0.34)
	end
	for i, cr in ipairs({ { -186, -184 }, { 186, -184 }, { -186, 184 }, { 186, 184 }, { 0, -186 }, { 0, 186 } }) do
		spawnClean("crypt", cr[1], cr[2], (i % 3) + 1, 8.5, 5.5, 0.34)
	end
	for i, bo in ipairs({ { -96, -126 }, { 96, -126 }, { -96, 126 }, { 96, 126 }, { -184, 0 }, { 184, 0 } }) do
		spawnClean("boulder", bo[1], bo[2], (i % 4) + 1, 6.2, 3.8, 0.32)
	end

	-- Jagged Obsidian Perimeter Crags
	local b = ctx.arenaBounds
	local edgeMinX, edgeMaxX = b.minX + 16, b.maxX - 16
	local edgeMinZ, edgeMaxZ = b.minZ + 16, b.maxZ - 16
	for px = edgeMinX, edgeMaxX, 34 do
		local v = (math.abs(math.floor(px / 34)) % 3) + 1
		local kN = if (math.floor(px / 34) % 2 == 0) then "cliff" else "dead_oak"
		spawnClean(kN, px, edgeMinZ, v, 10, 5.5, 0.34)
		spawnClean(kN, px, edgeMaxZ, ((v + 1) % 3) + 1, 10, 5.5, 0.34)
	end
	for pz = edgeMinZ + 32, edgeMaxZ - 32, 34 do
		local v = (math.abs(math.floor(pz / 34)) % 3) + 1
		local kW = if (math.floor(pz / 34) % 2 == 0) then "cliff" else "cypress"
		spawnClean(kW, edgeMinX, pz, v, 10, 5.5, 0.34)
		spawnClean(kW, edgeMaxX, pz, ((v + 1) % 3) + 1, 10, 5.5, 0.34)
	end

	for _, pl in ipairs(VigilWorld.Stage4Pillars) do
		ctx.addShadowCaster(pl.x, pl.z, 8.5, 6.0, 2.5, 1.8, 0.34)
	end
end

-- ============================================================================
-- STAGE 1: CURSED THICKET (Full 480x480 Gothic Woodland, 4 Tree Types, 3 Waterfalls, Zero Bald Fields!)
-- ============================================================================
local function pickForestTreeKind(lx: number, lz: number, idx: number): (string, number)
	-- Lakeside weeping willows near river/Moon Pool; pines, dead oaks, and leafy trees inland!
	local rz = VigilWorld.riverZ(lx)
	local mp = VigilWorld.MoonPool
	local nearWater = (math.abs(lz - rz) < 22) or ((lx - mp.x) ^ 2 + (lz - mp.z) ^ 2 < 24 * 24)
	local h = hash2(lx, lz, idx * 13 + 7)
	if nearWater and h < 0.48 then
		return "weeping_willow", (idx % 3) + 1
	elseif h < 0.44 then
		return "pine", (idx % 3) + 1
	elseif h < 0.72 then
		return "dead_oak", (idx % 3) + 1
	else
		return "tree", (idx % 3) + 1
	end
end

local function populateStage1(ctx: BuildContext)
	local spawnProp = ctx.spawnProp
	local b = ctx.arenaBounds
	local bMinX, bMaxX, bMinZ, bMaxZ = b.minX, b.maxX, b.minZ, b.maxZ

	local function isNearFenceOrPool(lx: number, lz: number): boolean
		-- Keep wrought-iron courtyard fence spans 100% free of trees, boulders & braziers!
		if math.abs(lz - VigilWorld.FenceZ) < 4.4 then
			for _, sp in ipairs(VigilWorld.FenceSpans) do
				if lx >= (sp.x1 - 3.5) and lx <= (sp.x2 + 3.5) then
					return true
				end
			end
		end
		-- Keep Moon Pool water & shoreline clear!
		local pool = VigilWorld.MoonPool
		if pool then
			local dx = (lx - pool.x) / (pool.rx + 3.0)
			local dz = (lz - pool.z) / (pool.rz + 2.8)
			if dx * dx + dz * dz <= 1.0 then
				return true
			end
		end
		return false
	end

	local function spawnOuter(kind: string, lx: number, lz: number, v: number?, extraCol: string?, sRx: number?, sRz: number?, sStr: number?)
		if not ctx.inBounds(lx, lz, 10) then return end
		if math.abs(lz - VigilWorld.riverZ(lx)) < 12.6 then return end
		if isNearFenceOrPool(lx, lz) then return end
		if BridgeRegistry.IsNearAnyBridgeDeck(lx, lz, ctx.stageId, 5.2, 6.2) then return end
		if nearAnyWaterfall(lx, lz, ctx.stageId, 5.0, 5.0) then return end
		if ctx.nearPOI(lx, lz) then return end
		-- Keep an inviting spacious combat clearing right in front of the Watchhouse plaza!
		if lx >= -24 and lx <= 6 and lz >= -17 and lz <= 8 then
			if kind ~= "reeds" and kind ~= "grass_tuft" then
				return
			end
		end
		spawnProp(kind, lx, lz, v, nil, extraCol, nil, sRx, sRz, sStr)
	end

	-- Core Watchhouse & Wrought-Iron Cemetery Fences (2 variants)
	spawnProp("guildhall", -18, -31, 1, "bell", nil, "◇", 20, 12, 0.34)
	for i, fx in ipairs({ -52, -36, 30, 44 }) do
		spawnProp("fence", fx, VigilWorld.FenceZ, (i % 2) + 1, nil, nil, nil, 7, 2.2, 0.28)
	end

	-- Gothic Bridges are rendered in full solid elevated 3D (planks, flagstones, iron straps, ramps, lanterns) by StageLandmarks3D!

	for _, st in ipairs(VigilWorld.MarketStalls) do
		spawnProp("stall", st.x, st.z, 1, nil, st.color, nil, 8, 5, 0.32)
	end
	for _, kl in ipairs(VigilWorld.Kilns) do
		spawnProp("kiln", kl.x, kl.z, 1, nil, nil, nil, 6.5, 4.5, 0.32)
	end
	local millCfg = VigilWorld.SurveyStations[1]
	spawnProp("mill", millCfg.x, millCfg.z, 1, millCfg.id, nil, "◇", 11, 7, 0.34)

	for _, br in ipairs(ctx.staticRoadBraziers) do
		local bx, bz = br[1], br[2]
		if ctx.inBounds(bx, bz, 12)
			and math.abs(bz - VigilWorld.riverZ(bx)) >= 11.8
			and not isNearFenceOrPool(bx, bz)
			and not BridgeRegistry.IsNearAnyBridgeDeck(bx, bz, ctx.stageId, 4.8, 5.6)
			and not nearAnyWaterfall(bx, bz, ctx.stageId, 3.2, 3.2)
		then
			spawnProp("road_brazier", bx, bz, 1, nil, nil, nil, 3.2, 2.2, 0.26)
		end
	end

	-- Statues & Gothic Gargoyles (mix of angels, wardens & 3-variant perched gargoyles — all off bridges & fences!)
	spawnProp("angel_statue", 18, -18, 1, nil, nil, nil, 7.5, 4.8, 0.34)
	spawnProp("warden_statue", 28, -6, 1, nil, nil, nil, 7.2, 4.6, 0.34)
	spawnProp("gargoyle_statue", -60, -28, 1, nil, nil, nil, 6.2, 3.8, 0.32)
	spawnProp("gargoyle_statue", -36, 78, 2, nil, nil, nil, 6.2, 3.8, 0.32)
	spawnProp("gargoyle_statue", 78, 66, 3, nil, nil, nil, 6.2, 3.8, 0.32)
	spawnProp("gargoyle_statue", -25, 16, 1, nil, nil, nil, 5.6, 3.4, 0.30) -- guarding west Watchhouse approach cleanly clear of central bridge!

	-- Multi-tiered Pines & Cypress Spires framing widened Courtyard & Groves (zero clipping into FenceZ=10!)
	local coniferClusters = {
		{ -38, -12, "pine", 1 }, { -44, 0, "cypress", 2 }, { -32, -20, "pine", 3 },
		{ -50, -6, "pine", 2 }, { -56, 2, "weeping_willow", 1 },
		{ 38, -20, "pine", 3 }, { 44, -12, "dead_oak", 1 },
		{ -52, -36, "cypress", 3 }, { 14, -36, "pine", 2 },
		{ -56, 62, "pine", 3 }, { -48, 70, "dead_oak", 2 },
		{ 52, 72, "pine", 1 }, { 58, 80, "cypress", 2 },
	}
	for _, cy in ipairs(coniferClusters) do
		spawnOuter(cy[3] :: string, cy[1] :: number, cy[2] :: number, cy[4] :: number, nil, 7.4, 4.8, 0.34)
	end

	-- Lakeside Weeping Willows draping gently over Reedwater River & Moon Pool banks!
	local riverWillows = {
		{ -54, 14, 1 }, { -104, 38, 2 }, { 34, 42, 3 }, { 88, 44, 1 },
		{ -148, 42, 2 }, { 142, 14, 3 }, { 26, 22, 1 }, { -26, 40, 2 },
	}
	for _, w in ipairs(riverWillows) do
		spawnOuter("weeping_willow", w[1], w[2], w[3], nil, 8.0, 5.0, 0.32)
	end

	-- Gabled Stone Chapels & Mausoleum Crypts (variants 1..3 — 0% pagodas!)
	local crypts = { { -86, -42, 1 }, { 112, -16, 2 }, { -68, 74, 3 }, { 46, 88, 1 } }
	for _, cr in ipairs(crypts) do
		spawnOuter("crypt", cr[1], cr[2], cr[3], nil, 8.5, 5.5, 0.34)
	end

	-- Gothic Pointed Road Arches & Shattered Columns (hero passes through with Y-sorting + Occlusion Fade!)
	local arches = { { -58, -14, 1 }, { 32, 4, 3 }, { -10, 48, 1 }, { 78, 44, 2 }, { -98, -6, 3 }, { 62, -40, 1 } }
	for _, ar in ipairs(arches) do
		spawnOuter("ruin_arch", ar[1], ar[2], ar[3], nil, 6.5, 3.8, 0.32)
	end

	-- Tilted Gravestones, Celtic Crosses & Obelisks (4 variants!)
	local gravestones = {
		{ -72, -36 }, { -80, -32 }, { -66, -46 },
		{ -54, 68 }, { -62, 82 }, { -34, 92 },
		{ 102, -6 }, { 118, 4 }, { 34, 78 }, { 56, 94 },
	}
	for i, gs in ipairs(gravestones) do
		spawnOuter("gravestone", gs[1], gs[2], (i % 4) + 1, nil, 3.2, 2.2, 0.28)
	end

	-- Diverse Inner Forest (4 tree types: pine, dead_oak, weeping_willow, broadleaf tree!)
	for i, tr in ipairs(VigilWorld.Trees) do
		local k, v = pickForestTreeKind(tr.x, tr.z, i)
		spawnOuter(k, tr.x, tr.z, v, nil, 7.5, 4.8, 0.33)
	end
	local extraWoodland = {
		{ -122, -48 }, { -114, -26 }, { -136, -34 }, { -46, -58 }, { -16, -62 },
		{ 6, -56 }, { 84, -62 }, { 118, -50 }, { 126, -24 }, { 124, 16 },
		{ 128, 48 }, { 118, 72 }, { 112, 108 }, { 82, 114 }, { 34, 116 },
		{ -8, 118 }, { -66, 118 }, { -102, 98 }, { -126, 72 }, { -134, 42 },
		{ -140, 10 }, { -144, -20 },
	}
	for i, tr in ipairs(extraWoodland) do
		local k, v = pickForestTreeKind(tr[1], tr[2], i + 40)
		spawnOuter(k, tr[1], tr[2], v, nil, 7.5, 4.8, 0.33)
	end

	-- Mossy Stumps & Fallen Hollow Logs (stump_log, variants 1..3)
	for i, sl in ipairs({
		{ -30, -14 }, { 26, -26 }, { -64, 44 }, { 24, 52 }, { -98, 66 },
		{ 94, 34 }, { -148, -68 }, { 64, -76 }, { -16, 106 }, { 112, 68 },
		{ -144, 96 }, { 142, -52 }, { -76, -86 }, { 42, 128 },
	}) do
		spawnOuter("stump_log", sl[1], sl[2], (i % 3) + 1, nil, 4.6, 2.8, 0.28)
	end

	-- Layered Mossy Boulders (4 unique variants!) & Terraced Cliffs (3 variants!)
	for i, bo in ipairs({
		{ -28, -2 }, { 20, -16 }, { -34, 14 }, { -44, 18 }, { 26, 20 },
		{ -76, 40 }, { 92, 24 }, { -58, -48 }, { 38, -46 }, { -104, 52 },
		{ 14, 84 }, { 74, 98 }, { -90, -20 },
	}) do
		spawnOuter("boulder", bo[1], bo[2], (i % 4) + 1, nil, 6.2, 3.8, 0.32)
	end
	for i, cl in ipairs({
		{ -144, -56 }, { -96, -74 }, { -40, -76 }, { 28, -74 }, { 96, -72 }, { 146, -50 },
		{ -146, 22 }, { 144, 34 },
	}) do
		spawnOuter("cliff", cl[1], cl[2], (i % 3) + 1, nil, 11, 5.5, 0.34)
	end

	-- ========================================================================
	-- 4 OUTER GOTHIC DISTRICTS (Rich multi-variant props, 0% bald plains!)
	-- ========================================================================
	-- 1. NW Cursed Cemetery
	for i, p in ipairs({ { -152, -118 }, { -192, -138 }, { -136, -172 }, { -188, -188 } }) do
		spawnOuter("crypt", p[1], p[2], (i % 3) + 1, nil, 8.5, 5.5, 0.34)
	end
	for i, p in ipairs({ { -168, -156 }, { -126, -144 } }) do spawnOuter("angel_statue", p[1], p[2], (i % 3) + 1, nil, 7.5, 4.8, 0.34) end
	for i, p in ipairs({ { -196, -102 }, { -164, -196 } }) do spawnOuter("gargoyle_statue", p[1], p[2], (i % 3) + 1, nil, 6.4, 4.0, 0.32) end
	for i, p in ipairs({ { -134, -96 }, { -172, -124 }, { -156, -182 } }) do spawnOuter("ruin_arch", p[1], p[2], (i % 3) + 1, nil, 6.5, 3.8, 0.32) end
	for i, p in ipairs({
		{ -144, -106 }, { -162, -104 }, { -178, -112 }, { -140, -134 }, { -164, -138 },
		{ -184, -126 }, { -122, -158 }, { -148, -158 }, { -176, -168 }, { -198, -162 },
		{ -128, -188 }, { -152, -196 }, { -174, -204 }, { -204, -182 }, { -114, -122 }, { -198, -118 },
	}) do
		spawnOuter("gravestone", p[1], p[2], (i % 4) + 1, nil, 3.2, 2.2, 0.28)
	end
	for i, p in ipairs({
		{ -124, -108 }, { -148, -94 }, { -184, -96 }, { -206, -122 }, { -174, -144 },
		{ -118, -178 }, { -146, -206 }, { -186, -208 }, { -208, -154 }, { -208, -198 },
	}) do
		spawnOuter(if i % 3 == 0 then "dead_oak" else "cypress", p[1], p[2], (i % 3) + 1, nil, 7.2, 4.8, 0.34)
	end
	for i, p in ipairs({ { -164, -84 }, { -196, -78 }, { -116, -202 }, { -212, -92 }, { -134, -146 }, { -206, -172 } }) do
		spawnOuter(if i % 2 == 0 then "pine" else "dead_oak", p[1], p[2], (i % 3) + 1, nil, 7.5, 4.8, 0.33)
	end

	-- 2. North Barrows & NE Cathedral Ruins
	for i, p in ipairs({
		{ 118, -144 }, { 152, -144 }, { 186, -144 },
		{ 118, -182 }, { 152, -182 }, { 186, -182 },
		{ -62, -138 }, { -18, -168 }, { 48, -156 },
	}) do
		spawnOuter("ruin_arch", p[1], p[2], (i % 3) + 1, nil, 6.5, 3.8, 0.32)
	end
	for i, p in ipairs({ { 98, -164 }, { 204, -164 }, { 152, -204 }, { -78, -174 }, { -24, -196 } }) do
		spawnOuter("crypt", p[1], p[2], (i % 3) + 1, nil, 8.5, 5.5, 0.34)
	end
	for i, p in ipairs({ { 134, -164 }, { 170, -164 }, { 58, -124 } }) do spawnOuter("angel_statue", p[1], p[2], (i % 3) + 1, nil, 7.5, 4.8, 0.34) end
	for i, p in ipairs({ { 112, -118 }, { 194, -118 }, { -46, -116 } }) do spawnOuter("warden_statue", p[1], p[2], (i % 3) + 1, nil, 7.2, 4.6, 0.34) end
	for i, p in ipairs({
		{ 102, -128 }, { 132, -126 }, { 176, -126 }, { 208, -134 },
		{ 104, -196 }, { 196, -198 }, { -84, -146 }, { -44, -184 }, { 22, -172 }, { 68, -192 },
	}) do
		spawnOuter(if i % 2 == 0 then "pine" else "cypress", p[1], p[2], (i % 3) + 1, nil, 7.2, 4.8, 0.34)
	end
	for i, p in ipairs({
		{ -92, -112 }, { -70, -104 }, { -34, -96 }, { -10, -124 }, { 48, -94 },
		{ 82, -108 }, { 122, -98 }, { 178, -96 }, { 208, -94 }, { -56, -206 },
		{ 2, -204 }, { 44, -202 }, { 84, -208 }, { 124, -208 }, { 184, -208 },
	}) do
		local k, v = pickForestTreeKind(p[1], p[2], i + 90)
		spawnOuter(k, p[1], p[2], v, nil, 7.5, 4.8, 0.33)
	end
	for i, p in ipairs({ { -68, -162 }, { -36, -152 }, { 26, -142 }, { 74, -168 }, { 134, -196 }, { 172, -196 }, { 202, -110 } }) do
		spawnOuter("boulder", p[1], p[2], (i % 4) + 1, nil, 6.2, 3.8, 0.32)
	end

	-- 3. SW Rotting Mire (Weeping Willows, Dead Oaks, Stumps, Reeds & Glowing Mushrooms!)
	for i, p in ipairs({
		{ -146, 66 }, { -184, 62 }, { -208, 74 }, { -158, 108 }, { -196, 104 },
		{ -114, 134 }, { -146, 148 }, { -188, 144 }, { -210, 132 },
		{ -124, 178 }, { -164, 188 }, { -202, 178 }, { -142, 206 }, { -188, 208 },
	}) do
		local k = if i % 3 == 0 then "weeping_willow" elseif i % 3 == 1 then "dead_oak" else "pine"
		spawnOuter(k, p[1], p[2], (i % 3) + 1, nil, 7.5, 4.8, 0.33)
	end
	for i, p in ipairs({ { -134, 128 }, { -172, 124 }, { -110, 166 }, { -152, 174 }, { -198, 158 }, { -174, 204 } }) do
		spawnOuter("cypress", p[1], p[2], (i % 3) + 1, nil, 7.2, 4.8, 0.34)
	end
	for i, p in ipairs({ { -154, 86 }, { -192, 122 }, { -136, 162 }, { -178, 172 } }) do
		spawnOuter("ruin_arch", p[1], p[2], (i % 3) + 1, nil, 6.5, 3.8, 0.32)
	end
	for i, p in ipairs({ { -166, 134 }, { -116, 198 } }) do spawnOuter("crypt", p[1], p[2], (i % 3) + 1, nil, 8.5, 5.5, 0.34) end
	for i, p in ipairs({
		{ -148, 78 }, { -162, 92 }, { -186, 84 }, { -198, 96 }, { -142, 122 }, { -168, 114 },
		{ -188, 132 }, { -126, 152 }, { -154, 158 }, { -178, 154 }, { -196, 168 }, { -138, 186 },
		{ -162, 196 }, { -184, 194 }, { -206, 192 }, { -116, 148 },
	}) do
		spawnOuter("reeds", p[1], p[2], (i % 3) + 1, nil, nil, nil, nil)
	end
	for i, p in ipairs({ { -174, 72 }, { -204, 116 }, { -156, 138 }, { -132, 174 }, { -192, 198 }, { -112, 184 } }) do
		spawnOuter("boulder", p[1], p[2], (i % 4) + 1, nil, 6.2, 3.8, 0.32)
	end

	-- 4. SE Quarry Bastion & Southern Crags
	for _, kl in ipairs(ctx.outerQuarryKilns) do spawnOuter("kiln", kl[1], kl[2], 1, nil, 6.5, 4.5, 0.32) end
	spawnOuter("stall", 94, 114, 1, "crimson", 8, 5, 0.32)
	spawnOuter("stall", 132, 114, 1, "ochre", 8, 5, 0.32)
	for i, p in ipairs({ { 164, 126 }, { 202, 144 }, { 142, 196 }, { 184, 206 }, { -68, 168 }, { 28, 188 } }) do
		spawnOuter("cliff", p[1], p[2], (i % 3) + 1, nil, 11, 5.5, 0.34)
	end
	for i, p in ipairs({ { 136, 132 }, { 182, 134 }, { 126, 168 }, { 168, 194 }, { -46, 148 }, { 4, 162 }, { 56, 152 }, { -18, 196 } }) do
		spawnOuter("ruin_arch", p[1], p[2], (i % 3) + 1, nil, 6.5, 3.8, 0.32)
	end
	for i, p in ipairs({ { 146, 162 }, { 196, 168 }, { 18, 144 } }) do
		spawnOuter(if i == 2 then "gargoyle_statue" else "warden_statue", p[1], p[2], (i % 3) + 1, nil, 7.2, 4.6, 0.34)
	end
	for i, p in ipairs({ { -78, 142 }, { 48, 182 } }) do spawnOuter("crypt", p[1], p[2], (i % 3) + 1, nil, 8.5, 5.5, 0.34) end
	for i, p in ipairs({
		{ -86, 132 }, { -62, 138 }, { -26, 144 }, { 16, 134 }, { 54, 136 }, { 84, 142 },
		{ -84, 188 }, { -48, 184 }, { -8, 178 }, { 38, 166 }, { 78, 176 }, { 112, 154 },
		{ 118, 194 }, { 162, 166 }, { 204, 122 }, { 208, 164 }, { 204, 202 },
	}) do
		local k, v = pickForestTreeKind(p[1], p[2], i + 160)
		spawnOuter(k, p[1], p[2], v, nil, 7.5, 4.8, 0.33)
	end
	for i, p in ipairs({
		{ -54, 158 }, { -22, 164 }, { 34, 154 }, { 72, 162 }, { 104, 142 }, { 138, 158 },
		{ 178, 166 }, { 198, 132 }, { 164, 198 }, { 96, 198 }, { 12, 204 }, { -58, 202 },
	}) do
		spawnOuter("boulder", p[1], p[2], (i % 4) + 1, nil, 6.2, 3.8, 0.32)
	end

	-- 5. Far West & East Approaches + Natural Perimeter Ring
	for i, p in ipairs({
		{ -188, -36 }, { -208, -14 }, { -184, -8 }, { -198, 12 }, { -192, 48 }, { -152, 48 },
		{ 188, -36 }, { 208, -12 }, { 186, 4 }, { 204, 14 }, { 192, 54 }, { 154, 58 },
		{ 184, 88 }, { 208, 78 }, { 156, 86 },
	}) do
		local k, v = pickForestTreeKind(p[1], p[2], i + 210)
		spawnOuter(k, p[1], p[2], v, nil, 7.5, 4.8, 0.33)
	end
	for i, p in ipairs({ { -196, -24 }, { -152, -26 }, { 196, -24 }, { 184, 68 }, { -196, 56 } }) do
		spawnOuter("boulder", p[1], p[2], (i % 4) + 1, nil, 6.2, 3.8, 0.32)
	end
	for i, p in ipairs({ { -168, -4 }, { 168, -4 }, { -168, 54 }, { 168, 56 } }) do
		spawnOuter("ruin_arch", p[1], p[2], (i % 3) + 1, nil, 6.5, 3.8, 0.32)
	end

	local edgeMinX, edgeMaxX = bMinX + 14, bMaxX - 14
	local edgeMinZ, edgeMaxZ = bMinZ + 14, bMaxZ - 14
	for px = edgeMinX, edgeMaxX, 30 do
		local vN = ((math.abs(math.floor(px / 30)) % 3) + 1)
		local kN = if (math.floor(px / 30) % 2 == 0) then "cliff" else "pine"
		spawnOuter(kN, px, edgeMinZ, vN, nil, if kN == "cliff" then 11 else 7.5, if kN == "cliff" then 5.5 else 4.8, 0.34)
		local kS = if (math.floor(px / 30) % 2 == 1) then "cliff" else "pine"
		spawnOuter(kS, px, edgeMaxZ, vN, nil, if kS == "cliff" then 11 else 7.5, if kS == "cliff" then 5.5 else 4.8, 0.34)
	end
	for pz = edgeMinZ + 28, edgeMaxZ - 28, 30 do
		local vW = ((math.abs(math.floor(pz / 30)) % 3) + 1)
		local kW = if (math.floor(pz / 30) % 2 == 0) then "cliff" else "cypress"
		spawnOuter(kW, edgeMinX, pz, vW, nil, if kW == "cliff" then 11 else 7.2, if kW == "cliff" then 5.5 else 4.8, 0.34)
		local kE = if (math.floor(pz / 30) % 2 == 1) then "cliff" else "cypress"
		spawnOuter(kE, edgeMaxX, pz, vW, nil, if kE == "cliff" then 11 else 7.2, if kE == "cliff" then 5.5 else 4.8, 0.34)
	end

	-- Full-Width Riverside Reeds (3 variants, skipping bridges & waterfalls!)
	local reedIdx = 0
	for lx = bMinX + 14, bMaxX - 14, 14 do
		local nearBridge = false
		for _, bx in ipairs(VigilWorld.BridgeXs) do
			if math.abs(lx - bx) < 10.5 then nearBridge = true; break end
		end
		if not nearBridge then
			local rz = VigilWorld.riverZ(lx)
			if ctx.inBounds(lx, rz, 10) then
				reedIdx += 1
				local jitter = ((math.sin(lx * 1.7) * 43758.5) % 1) * 1.8
				if not nearAnyWaterfall(lx, rz - 8.6, ctx.stageId, 2.5, 2.0) then
					spawnProp("reeds", lx + jitter, rz - 8.6, (reedIdx % 3) + 1, nil, nil, nil, nil, nil, nil)
				end
				if (math.floor(lx / 14) % 2) == 0 then
					spawnProp("reeds", lx - jitter, rz + 8.8, ((reedIdx + 1) % 3) + 1, nil, nil, nil, nil, nil, nil)
				end
			end
		end
	end
	-- Moon Pool & Waterfall-flank reeds
	local mp = VigilWorld.MoonPool
	for i, pr in ipairs({
		{ mp.x - 8.6, mp.z - 1.5 }, { mp.x - 7.0, mp.z + 3.6 },
		{ mp.x + 8.8, mp.z - 1.8 }, { mp.x + 9.2, mp.z + 2.2 },
		{ mp.x + 4.5, mp.z + 5.2 }, { mp.x - 1.5, mp.z + 5.4 },
		{ -142, 22 }, { -122, 22 }, { 104, 24 }, { 124, 24 },
	}) do
		spawnProp("reeds", pr[1], pr[2], (i % 3) + 1, nil, nil, nil, nil, nil, nil)
	end

	-- Living Micro-Decor Underfoot: Moonlit Puddles on stone plazas/roads, Roots & Glowing Forest Spores!
	for i, pd in ipairs({
		{ -14, -10 }, { -4, 6 }, { -16, 42 }, { 42, -2 }, { -66, -6 },
		{ 72, 46 }, { -94, 4 }, { 14, -22 }, { -34, 86 }, { 108, 72 },
	}) do
		if not BridgeRegistry.IsNearAnyBridgeDeck(pd[1], pd[2], ctx.stageId, 2.0, 3.0) then
			spawnProp("puddle", pd[1], pd[2], (i % 3) + 1, nil, nil, nil, nil, nil, nil)
		end
	end
	for i, rt in ipairs({
		{ -28, -10 }, { 24, -10 }, { -62, -22 }, { -90, -18 }, { 48, 46 },
		{ -46, 52 }, { 88, -32 }, { -116, 48 }, { 118, 46 }, { -12, 92 },
	}) do
		spawnProp("roots", rt[1], rt[2], (i % 3) + 1, nil, nil, nil, nil, nil, nil)
	end
	for i, sh in ipairs({
		{ 2, 12 }, { 22, 12 }, { -140, 18 }, { 104, 18 }, { -48, -38 },
		{ -154, 126 }, { -172, 152 }, { 92, -138 }, { -74, 78 }, { 34, 82 },
	}) do
		spawnOuter("glow_shrooms", sh[1], sh[2], (i % 3) + 1, nil, nil, nil, nil)
	end

	-- Windswept 4-Variant Tall Grass (responds to wind wave & flattens on Hero Dash!)
	local grassRoadPolys: { { { number } } } = {}
	for _, poly in ipairs(VigilWorld.Roads) do table.insert(grassRoadPolys, poly) end
	table.insert(grassRoadPolys, { { -18, -17 }, { -6, -7 }, { 4, -4 }, { 16, -4 } })
	table.insert(grassRoadPolys, { { -6, -7 }, { -9, 6 }, { -7, 20 } })

	local function isValidGrassSpot(gx: number, gz: number): boolean
		if ((gx - mp.x) / (mp.rx + 1.5)) ^ 2 + ((gz - mp.z) / (mp.rz + 1.5)) ^ 2 < 1.0 then return false end
		if BridgeRegistry.IsNearAnyBridgeDeck(gx, gz, ctx.stageId, 2.5, 4.0) then return false end
		if nearAnyWaterfall(gx, gz, ctx.stageId, 2.0, 2.0) then return false end
		if math.abs(gz - VigilWorld.riverZ(gx)) < 9.5 then return false end
		if gx > -40 and gx < 4 and gz > -46 and gz < -17 then return false end
		for _, poly in ipairs(grassRoadPolys) do
			for i = 1, #poly - 1 do
				if distPointToSegSq(gx, gz, poly[i][1], poly[i][2], poly[i + 1][1], poly[i + 1][2]) < 3.4 * 3.4 then
					return false
				end
			end
		end
		for _, st in ipairs(VigilWorld.MarketStalls) do
			if math.abs(gx - st.x) < 7.5 and math.abs(gz - st.z) < 5.5 then return false end
		end
		for _, kl in ipairs(VigilWorld.Kilns) do
			if math.abs(gx - kl.x) < 6.5 and math.abs(gz - kl.z) < 6.0 then return false end
		end
		for _, cr in ipairs(crypts) do
			if math.abs(gx - cr[1]) < 9.0 and math.abs(gz - cr[2]) < 7.5 then return false end
		end
		for _, br in ipairs(ctx.staticRoadBraziers) do
			if (gx - br[1]) ^ 2 + (gz - br[2]) ^ 2 < 3.2 * 3.2 then return false end
		end
		if ctx.nearPOI(gx, gz) then return false end
		return true
	end

	local spawnMeadowGrass = {
		{ -24, -14, 2 }, { -10, -16, 1 }, { 2, -16, 4 }, { 14, -11, 2 },
		{ -30, -10, 3 }, { -14, -3, 2 }, { -4, -12, 4 }, { 12, -10, 1 },
		{ -24, 6, 3 }, { -18, 12, 2 }, { -4, 4, 2 }, { 4, 6, 4 },
		{ 14, 4, 2 }, { 22, 4, 3 }, { 28, -12, 2 }, { 32, 8, 1 },
		{ -36, 4, 2 }, { -26, 18, 3 }, { -2, 16, 2 }, { 22, 14, 4 },
		{ 30, 18, 3 }, { -42, -6, 3 }, { -40, 12, 2 }, { -1, 10, 3 },
		{ -15, 5, 4 }, { 18, 1, 2 },
	}
	for _, g in ipairs(spawnMeadowGrass) do
		if isValidGrassSpot(g[1], g[2]) then
			spawnProp("tall_grass", g[1], g[2], g[3], nil, nil, nil, nil, nil, nil)
		end
	end

	local grassIdx = 0
	for gx = bMinX + 24, bMaxX - 24, 28 do
		for gz = bMinZ + 24, bMaxZ - 24, 26 do
			grassIdx += 1
			local jx = hash2(gx, gz, 11)
			local jz = hash2(gx, gz, 29)
			local wx = gx + (jx - 0.5) * 12.0
			local wz = gz + (jz - 0.5) * 10.0
			if ctx.inBounds(wx, wz, 16) and isValidGrassSpot(wx, wz) then
				spawnProp("tall_grass", wx, wz, (grassIdx % 4) + 1, nil, nil, nil, nil, nil, nil)
			end
		end
	end
end

-- ============================================================================
-- PUBLIC API
-- ============================================================================
function EnvironmentProps.populateStage(ctx: BuildContext)
	local pal = BiomePalettes.get(ctx.stageId)
	local isThicket = VigilWorld.hasRiver(ctx.stageId)

	-- Shared Vigil Interactive Landmarks
	ctx.spawnProp("desk", VigilWorld.SurveyDesk.x, VigilWorld.SurveyDesk.z, 1, "desk", nil, "◇", 5, 3.5, 0.30)
	for _, wf in ipairs(VigilWorld.Watchfires) do
		ctx.spawnProp("watchfire", wf.x, wf.z, 1, wf.id, nil, "◇", 3.5, 2.5, 0.28)
	end
	local obsCfg = VigilWorld.SurveyStations[2]
	ctx.spawnProp("stars", obsCfg.x, obsCfg.z, 1, obsCfg.id, nil, "◇", 10, 7, 0.34)
	local bcnCfg = VigilWorld.SurveyStations[3]
	ctx.spawnProp("beacon", bcnCfg.x, bcnCfg.z, 1, bcnCfg.id, nil, "◇", 9, 6, 0.34)
	local hrth = VigilWorld.WaysideHearth
	ctx.spawnProp("hearth", hrth.x, hrth.z, 1, hrth.id, nil, "◇", 5.5, 3.8, 0.30)

	if isThicket then
		populateStage1(ctx)
		return
	end

	-- Stages 2, 3, 4 shared station crypts
	local millCfg = VigilWorld.SurveyStations[1]
	ctx.spawnProp("crypt", millCfg.x, millCfg.z, 1, millCfg.id, nil, "◇", 8.5, 5.5, 0.34)
	ctx.spawnProp("crypt", -18, -31, 3, "bell", nil, "◇", 10, 6.5, 0.34)

	if pal.id == "library" then
		populateStage2(ctx)
	elseif pal.id == "stage_03" then
		populateStage3(ctx)
	else
		populateStage4(ctx)
	end
end

-- Live per-prop Occlusion Fade (smoothly 0.0 -> 0.50 in ~0.15s!), Tree Sway & Dash-Flattening Grass!
function EnvironmentProps.stepProp(pr: any, dt: number, animClock: number, heroX: number, heroZ: number)
	-- 1. Occlusion Fade (0.50 transparency over 0.15s whenever hero walks behind a tall tree/chapel/arch!)
	if pr.canOcclude then
		local coversHero = (pr.wz > heroZ + 0.5)
			and (pr.wz - heroZ < pr.heightStuds * 0.90)
			and (math.abs(pr.wx - heroX) < pr.widthStuds * 0.48)
		local targetTrans = if coversHero then 0.50 else 0.0
		-- Smooth ~0.15s convergence (1 - exp(-dt * 18) reaches 93% in 0.15s)
		local alpha = math.min(1.0, dt * 18.0)
		local targetLbl = pr.canopyLabel or pr.baseLabel
		local cur = targetLbl.TextTransparency
		if math.abs(targetTrans - cur) > 0.004 then
			local nxt = cur + (targetTrans - cur) * alpha
			targetLbl.TextTransparency = nxt
			-- If tall building has glowing windows on EmissiveSurface, gently soften them too while occluding
			if pr.emissiveLabel and not pr.isAnimated then
				pr.emissiveLabel.TextTransparency = nxt * 0.65
			end
		elseif cur ~= targetTrans then
			targetLbl.TextTransparency = targetTrans
			if pr.emissiveLabel and not pr.isAnimated then
				pr.emissiveLabel.TextTransparency = targetTrans * 0.65
			end
		end
	end

	-- 2. Living Tall Grass & Reeds (wind wave + Hero Dash flatten & recovery)
	if pr.isWindGrass then
		if pr.bendAmount > 0.005 then
			pr.bendAmount = math.max(0, pr.bendAmount - dt * 1.9)
		end
		local gustDeg = math.sin(animClock * 2.4 + pr.wx * 0.11 + pr.wz * 0.08) * 5.2
		local bendDeg = pr.bendDirX * pr.bendAmount * 28.0
		local totalDeg = gustDeg + bendDeg
		if math.abs(totalDeg - pr.lastWindPhase) >= 0.65 then
			pr.lastWindPhase = totalDeg
			-- When flattened by Dash, also tilt slightly downward (X pitch) so blades visibly press flat!
			local flattenPitch = pr.bendAmount * 0.42
			pr.part.CFrame = pr.baseCFrame * CFrame.Angles(flattenPitch, 0, math.rad(totalDeg))
		end
	elseif pr.isTreeSway then
		-- Gentle treetop / weeping-willow / hanging-chain breeze sway (zero SurfaceGui re-rasterization!)
		local swayAmp = if pr.kind == "weeping_willow" or pr.kind == "hanging_chains" then 2.1 else 1.15
		local swaySpeed = if pr.kind == "weeping_willow" then 1.45 else 1.10
		local swayDeg = math.sin(animClock * swaySpeed + pr.wx * 0.07 + pr.wz * 0.05) * swayAmp
		if math.abs(swayDeg - pr.lastWindPhase) >= 0.30 then
			pr.lastWindPhase = swayDeg
			pr.part.CFrame = pr.baseCFrame * CFrame.Angles(0, 0, math.rad(swayDeg))
		end
	end
end

return EnvironmentProps
