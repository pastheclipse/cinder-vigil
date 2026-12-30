--!strict
--!optimize 2
-- TerrainCollision.luau
-- Unified passability & physics contract for Cinder Vigil (Stage 3 Overhaul):
--   1. Strict priority law: Bridge Override > Water Block
--   2. Safe step-sweep movement & Dash protection (slides smoothly along bridge railings & shorelines; ZERO water traps!)
--   3. 1-frame Emergency Unstuck Guard for knockback / jump landing recovery

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local BridgeRegistry = require(Systems:WaitForChild("BridgeRegistry"))

local VigilWorld = GameConfig.VigilWorld

local TerrainCollision = {}

TerrainCollision.HERO_RADIUS = 1.35

export type Bounds2D = {
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

function TerrainCollision.IsOnBridge(worldPos: Vector2, stageId: string?, entityRadius: number?): (boolean, BridgeRegistry.BridgeDef?, number, number)
	return BridgeRegistry.IsOnBridge(worldPos, stageId, entityRadius)
end

function TerrainCollision.IsWaterXY(lx: number, lz: number, stageId: string?, entityRadius: number?): boolean
	if not VigilWorld.hasRiver(stageId) then
		return false
	end
	local r = entityRadius or 0
	local rz = VigilWorld.riverZ(lx)
	if math.abs(lz - rz) <= (VigilWorld.RiverHalfWidth + r * 0.45) then
		return true
	end
	local pool = VigilWorld.MoonPool
	if pool then
		local rx = pool.rx + r * 0.45
		local rzp = pool.rz + r * 0.45
		local dx = lx - pool.x
		local dz = lz - pool.z
		if math.abs(dx) <= rx and math.abs(dz) <= rzp then
			local ndx = dx / rx
			local ndz = dz / rzp
			if ndx * ndx + ndz * ndz <= 1.0 then
				return true
			end
		end
	end
	return false
end

-- Returns true if point falls inside Reedwater River or the Moon Pool (ignoring bridges).
function TerrainCollision.IsWater(worldPos: Vector2, stageId: string?, entityRadius: number?): boolean
	return TerrainCollision.IsWaterXY(worldPos.X, worldPos.Y, stageId, entityRadius)
end

function TerrainCollision.IsSolidObstacleXY(lx: number, lz: number, entityRadius: number?, stageId: string?, yHeight: number?): boolean
	local s = stageId or "stage_01"
	local r = entityRadius or 0
	local y = yHeight or 0

	-- Waterfall rocky cliff / ruined dam impassable ellipse collision (smooth slide via MoveWithSlideXY)
	local wfs = VigilWorld.getWaterfalls(s)
	if wfs and #wfs > 0 then
		for i = 1, #wfs do
			local wf = wfs[i]
			local rx = wf.colRx + r * 0.45
			local rz = wf.colRz + r * 0.45
			local dx = lx - wf.colX
			local dz = lz - wf.colZ
			if math.abs(dx) <= rx and math.abs(dz) <= rz then
				local ndx = dx / rx
				local ndz = dz / rz
				if ndx * ndx + ndz * ndz <= 1.0 then
					return true
				end
			end
		end
	end

	if VigilWorld.hasRiver(s) then
		if y <= 1.0 and math.abs(lz - VigilWorld.FenceZ) <= (2.1 + r * 0.35) then
			for i = 1, #VigilWorld.FenceSpans do
				local sp = VigilWorld.FenceSpans[i]
				if lx >= (sp.x1 - r * 0.3) and lx <= (sp.x2 + r * 0.3) then
					return true
				end
			end
		end
		for i = 1, #VigilWorld.Obstacles do
			local ob = VigilWorld.Obstacles[i]
			local dx = lx - ob.x
			local dz = lz - ob.z
			local rr = ob.r + r * 0.35
			if dx * dx + dz * dz < rr * rr then
				return true
			end
		end
		return false
	end

	local pillars = if (s == "stage_02" or s == "library") then VigilWorld.Stage2Pillars
		elseif (s == "stage_03" or s == "mainframe") then VigilWorld.Stage3Pillars
		else VigilWorld.Stage4Pillars
	for i = 1, #pillars do
		local ob = pillars[i]
		local dx = lx - ob.x
		local dz = lz - ob.z
		local rr = ob.r + r * 0.35
		if dx * dx + dz * dz < rr * rr then
			return true
		end
	end
	return false
end

function TerrainCollision.IsSolidObstacle(worldPos: Vector2, entityRadius: number?, stageId: string?, yHeight: number?): boolean
	return TerrainCollision.IsSolidObstacleXY(worldPos.X, worldPos.Y, entityRadius, stageId, yHeight)
end

function TerrainCollision.IsWalkableXY(lx: number, lz: number, entityRadius: number?, stageId: string?, yHeight: number?, isFlying: boolean?): boolean
	local r = entityRadius or TerrainCollision.HERO_RADIUS
	local y = yHeight or 0
	local fly = (isFlying == true)

	-- Priority 1: Bridge Override > Water Block
	if BridgeRegistry.IsOnBridgeXY(lx, lz, stageId, r) then
		return not TerrainCollision.IsSolidObstacleXY(lx, lz, r, stageId, y)
	end

	-- Priority 2 & 3: Bridge side railings + Water (for non-flying entities)
	if not fly then
		if BridgeRegistry.IsInBridgeRailingXY(lx, lz, stageId, r) then
			return false
		end
		if TerrainCollision.IsWaterXY(lx, lz, stageId, r) then
			return false
		end
	end

	-- Priority 4: Solid landmarks & pillars
	return not TerrainCollision.IsSolidObstacleXY(lx, lz, r, stageId, y)
end

function TerrainCollision.IsWalkable(worldPos: Vector2, entityRadius: number?, stageId: string?, yHeight: number?, isFlying: boolean?): boolean
	return TerrainCollision.IsWalkableXY(worldPos.X, worldPos.Y, entityRadius, stageId, yHeight, isFlying)
end

local function clampXY(x: number, z: number, bounds: Bounds2D?, pad: number): (number, number)
	if not bounds then
		return x, z
	end
	return math.clamp(x, (bounds.minX or -240) + pad, (bounds.maxX or 240) - pad),
		math.clamp(z, (bounds.minZ or -240) + pad, (bounds.maxZ or 240) - pad)
end

local function clampBounds(p: Vector2, bounds: Bounds2D?, pad: number): Vector2
	if not bounds then
		return p
	end
	return Vector2.new(
		math.clamp(p.X, (bounds.minX or -240) + pad, (bounds.maxX or 240) - pad),
		math.clamp(p.Y, (bounds.minZ or -240) + pad, (bounds.maxZ or 240) - pad)
	)
end

-- Zero-allocation hot-path swept movement (used by 100+ mobs & hero movement/Dash!)
function TerrainCollision.MoveWithSlideXY(
	sx: number,
	sz: number,
	dx: number,
	dz: number,
	entityRadius: number?,
	stageId: string?,
	yHeight: number?,
	isFlying: boolean?,
	bounds: Bounds2D?
): (number, number, boolean)
	local r = entityRadius or TerrainCollision.HERO_RADIUS
	local y = yHeight or 0
	local fly = (isFlying == true)
	local dist2 = dx * dx + dz * dz
	if dist2 < 1e-8 then
		local cx, cz = clampXY(sx, sz, bounds, 6)
		return cx, cz, false
	end

	local dist = math.sqrt(dist2)
	local stepLen = math.max(0.45, r * 0.5)
	local steps = if dist <= stepLen then 1 else math.clamp(math.ceil(dist / stepLen), 1, 24)
	local subX = dx / steps
	local subZ = dz / steps
	local curX, curZ = sx, sz
	local hitAny = false

	for _ = 1, steps do
		local candX, candZ = clampXY(curX + subX, curZ + subZ, bounds, 6)
		if TerrainCollision.IsWalkableXY(candX, candZ, r, stageId, y, fly) then
			curX, curZ = candX, candZ
		else
			hitAny = true
			local slid = false

			-- 1. If currently on a bridge (or entering a bridge ramp), slide cleanly along the bridge axis!
			local onBr, br = BridgeRegistry.IsOnBridgeXY(curX, curZ, stageId, 0)
			if not onBr then
				onBr, br = BridgeRegistry.IsInBridgeRailingXY(curX, curZ, stageId, r + 0.6)
			end
			if br then
				local projAlong = subX * br.AxisX + subZ * br.AxisY
				if math.abs(projAlong) > 0.001 then
					local ax, az = clampXY(curX + br.AxisX * projAlong, curZ + br.AxisY * projAlong, bounds, 6)
					if TerrainCollision.IsWalkableXY(ax, az, r, stageId, y, fly) then
						curX, curZ = ax, az
						slid = true
					else
						local lx, ly = BridgeRegistry.ToBridgeLocalXY(ax, az, br)
						local maxLat = math.max(0.2, br.HalfWidth - br.RailingMargin - r - 0.05)
						local clampedLy = math.clamp(ly, -maxLat, maxLat)
						local px = br.Center.X + br.AxisX * lx + br.PerpX * clampedLy
						local pz = br.Center.Y + br.AxisY * lx + br.PerpY * clampedLy
						px, pz = clampXY(px, pz, bounds, 6)
						if TerrainCollision.IsWalkableXY(px, pz, r, stageId, y, fly) then
							curX, curZ = px, pz
							slid = true
						end
					end
				end
			end

			-- 2. Try X-only or Z-only axis slide
			if not slid then
				local okX = math.abs(subX) > 0.0005 and TerrainCollision.IsWalkableXY(candX, curZ, r, stageId, y, fly)
				local okZ = math.abs(subZ) > 0.0005 and TerrainCollision.IsWalkableXY(curX, candZ, r, stageId, y, fly)
				if okX and okZ then
					if math.abs(subX) >= math.abs(subZ) then curX = candX else curZ = candZ end
					slid = true
				elseif okX then
					curX = candX
					slid = true
				elseif okZ then
					curZ = candZ
					slid = true
				end
			end

			-- 3. Smooth river-shore tangent slide when moving obliquely into curved riverbanks
			if not slid and not fly and VigilWorld.hasRiver(stageId) then
				local slope = VigilWorld.riverSlope(curX)
				local invLen = 1.0 / math.sqrt(1.0 + slope * slope)
				local tx, tz = invLen, slope * invLen
				local proj = subX * tx + subZ * tz
				if math.abs(proj) > 0.002 then
					local nx, nz = clampXY(curX + tx * proj, curZ + tz * proj, bounds, 6)
					if TerrainCollision.IsWalkableXY(nx, nz, r, stageId, y, fly) then
						curX, curZ = nx, nz
						slid = true
					end
				end
			end

			if not slid then
				break
			end
		end
	end

	return curX, curZ, hitAny
end

-- Vector2 contract wrapper for swept movement with smooth railing & shoreline slide collision.
function TerrainCollision.MoveWithSlide(
	startPos: Vector2,
	delta: Vector2,
	entityRadius: number?,
	stageId: string?,
	yHeight: number?,
	isFlying: boolean?,
	bounds: Bounds2D?
): (Vector2, boolean)
	local nx, nz, hit = TerrainCollision.MoveWithSlideXY(startPos.X, startPos.Y, delta.X, delta.Y, entityRadius, stageId, yHeight, isFlying, bounds)
	return Vector2.new(nx, nz), hit
end

-- 1-frame Emergency Unstuck Guard:
-- If knockback, boss hit, or jump landing leaves a non-flying entity inside water/railing/obstacle,
-- immediately eject it to the nearest valid dry bank point or nearest bridge deck center.
local UNSTUCK_DIRS: { Vector2 } = {}
do
	for k = 0, 7 do
		local a = k * (math.pi * 0.25)
		UNSTUCK_DIRS[k + 1] = Vector2.new(math.cos(a), math.sin(a))
	end
end
local UNSTUCK_RADII = { 1.5, 3.0, 5.0, 8.0, 11.5, 15.0 }

function TerrainCollision.EnsureSafePosition(
	pos: Vector2,
	entityRadius: number?,
	stageId: string?,
	isFlying: boolean?,
	bounds: Bounds2D?,
	fallbackPos: Vector2?
): (Vector2, boolean)
	local r = entityRadius or TerrainCollision.HERO_RADIUS
	local fly = (isFlying == true)
	local clamped = clampBounds(pos, bounds, 6)
	if TerrainCollision.IsWalkable(clamped, r, stageId, 0, fly) then
		return clamped, false
	end

	-- 1. If right beside a bridge deck, pull cleanly onto that bridge's safe walkable strip!
	local bridges = BridgeRegistry.GetBridges(stageId)
	for i = 1, #bridges do
		local br = bridges[i]
		local lx, ly = BridgeRegistry.ToBridgeLocal(clamped, br)
		if math.abs(lx) <= (br.HalfLength + br.RampPadding + 1.5) and math.abs(ly) <= (br.HalfWidth + 6.0) then
			local safeLx = math.clamp(lx, -(br.HalfLength + br.RampPadding - 0.5), br.HalfLength + br.RampPadding - 0.5)
			local maxLat = math.max(0.2, br.HalfWidth - br.RailingMargin - r - 0.15)
			local safeLy = math.clamp(ly, -maxLat, maxLat)
			local cand = clampBounds(BridgeRegistry.LocalToWorld(safeLx, safeLy, br), bounds, 6)
			if TerrainCollision.IsWalkable(cand, r, stageId, 0, fly) then
				return cand, true
			end
		end
	end

	-- 2. Radial search for the closest valid dry point (north/south bank or around pillar)
	for ri = 1, #UNSTUCK_RADII do
		local rad = UNSTUCK_RADII[ri]
		for di = 1, #UNSTUCK_DIRS do
			local cand = clampBounds(clamped + UNSTUCK_DIRS[di] * rad, bounds, 6)
			if TerrainCollision.IsWalkable(cand, r, stageId, 0, fly) then
				return cand, true
			end
		end
	end

	-- 3. Fallback to last known safe position or nearest bridge center
	if fallbackPos and TerrainCollision.IsWalkable(fallbackPos, r, stageId, 0, fly) then
		return fallbackPos, true
	end
	local nearestBr = BridgeRegistry.FindNearestBridge(clamped, nil, stageId)
	if nearestBr then
		return nearestBr.Center, true
	end
	return Vector2.new(0, 0), true
end

return TerrainCollision
