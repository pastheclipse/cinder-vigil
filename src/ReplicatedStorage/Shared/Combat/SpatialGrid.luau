--!strict
--!optimize 2
-- SpatialGrid.luau
-- O(1) cell-hashed spatial partition (CELL_SIZE = 16) with zero per-frame table allocations.
-- Reuses internal bucket arrays across frames so 100+ mobs + 6 Ascended weapons stay locked at 60 FPS.

local SpatialGrid = {}
SpatialGrid.__index = SpatialGrid

SpatialGrid.CELL_SIZE = 16
local INV_CELL_SIZE = 1 / 16
local KEY_STRIDE = 100003 -- supports world coords up to +/- 800,000 studs cleanly without string concat

export type MobLike = {
	uid: number?,
	x: number,
	z: number,
	radius: number?,
	hp: number?,
	maxHp: number?,
	isDead: boolean?,
	IsDead: boolean?,
	isBoss: boolean?,
	IsBoss: boolean?,
	isElite: boolean?,
	IsElite: boolean?,
	[any]: any,
}

export type GridInstance = {
	CellSize: number,
	_invCellSize: number,
	_buckets: { [number]: { MobLike } },
	_activeKeys: { number },
	_activeCount: number,
	_mobCount: number,
	_scratchCluster: { MobLike },
	_scratchCandidates: { MobLike },
	Clear: (self: GridInstance) -> (),
	Insert: (self: GridInstance, mob: MobLike) -> (),
	Rebuild: (self: GridInstance, mobs: { MobLike }) -> (),
	QueryRadius: (self: GridInstance, pos: any, radius: number, outBuffer: { MobLike }?) -> { MobLike },
	QueryArc: (self: GridInstance, origin: any, dir: any, radius: number, halfAngleRad: number, outBuffer: { MobLike }?) -> { MobLike },
	QuerySegment: (self: GridInstance, p1: any, p2: any, width: number, outBuffer: { MobLike }?) -> { MobLike },
	QueryNearest: (self: GridInstance, pos: any, maxRadius: number, excludeSet: { [any]: boolean }?) -> MobLike?,
	QueryHighestHP: (self: GridInstance, pos: any, maxRadius: number, excludeSet: { [any]: boolean }?) -> MobLike?,
	QueryDensestCluster: (self: GridInstance, pos: any, maxRadius: number, clusterRadius: number) -> (Vector3, number, MobLike?),
	GetMobCount: (self: GridInstance) -> number,
}

local function extractXZ(v: any): (number, number)
	if typeof(v) == "Vector3" then
		return v.X, v.Z
	elseif typeof(v) == "Vector2" then
		return v.X, v.Y
	elseif type(v) == "table" then
		return (v.x or v.X or 0), (v.z or v.Z or v.y or v.Y or 0)
	end
	return 0, 0
end

local function isMobAlive(m: MobLike): boolean
	if m.isDead or m.IsDead then
		return false
	end
	if m.hp ~= nil and m.hp <= 0 then
		return false
	end
	return true
end

local function makeKey(cx: number, cz: number): number
	return cx * KEY_STRIDE + cz
end

function SpatialGrid.new(cellSize: number?): GridInstance
	local cs = cellSize or SpatialGrid.CELL_SIZE
	local self = setmetatable({
		CellSize = cs,
		_invCellSize = 1 / cs,
		_buckets = {} :: { [number]: { MobLike } },
		_activeKeys = {} :: { number },
		_activeCount = 0,
		_mobCount = 0,
		_scratchCluster = {} :: { MobLike },
		_scratchCandidates = {} :: { MobLike },
	}, SpatialGrid)
	return (self :: any) :: GridInstance
end

function SpatialGrid.Clear(self: GridInstance)
	local buckets = self._buckets
	local activeKeys = self._activeKeys
	for i = 1, self._activeCount do
		local bucket = buckets[activeKeys[i]]
		if bucket then
			table.clear(bucket)
		end
	end
	self._activeCount = 0
	self._mobCount = 0
end

function SpatialGrid.Insert(self: GridInstance, mob: MobLike)
	if not isMobAlive(mob) then
		return
	end
	local inv = self._invCellSize
	local cx = math.floor(mob.x * inv)
	local cz = math.floor(mob.z * inv)
	local key = makeKey(cx, cz)
	local bucket = self._buckets[key]
	if not bucket then
		bucket = table.create(12) :: { MobLike }
		self._buckets[key] = bucket
	end
	if #bucket == 0 then
		self._activeCount += 1
		self._activeKeys[self._activeCount] = key
	end
	bucket[#bucket + 1] = mob
	self._mobCount += 1
end

function SpatialGrid.Rebuild(self: GridInstance, mobs: { MobLike })
	self:Clear()
	local inv = self._invCellSize
	local buckets = self._buckets
	local activeKeys = self._activeKeys
	local activeCount = 0
	local mobCount = 0

	for i = 1, #mobs do
		local m = mobs[i]
		if m and isMobAlive(m) then
			local cx = math.floor(m.x * inv)
			local cz = math.floor(m.z * inv)
			local key = cx * KEY_STRIDE + cz
			local bucket = buckets[key]
			if not bucket then
				bucket = table.create(12) :: { MobLike }
				buckets[key] = bucket
			end
			if #bucket == 0 then
				activeCount += 1
				activeKeys[activeCount] = key
			end
			bucket[#bucket + 1] = m
			mobCount += 1
		end
	end

	self._activeCount = activeCount
	self._mobCount = mobCount
end

function SpatialGrid.GetMobCount(self: GridInstance): number
	return self._mobCount
end

function SpatialGrid.QueryRadius(self: GridInstance, pos: any, radius: number, outBuffer: { MobLike }?): { MobLike }
	local out = outBuffer or {}
	table.clear(out)
	if self._mobCount == 0 or radius < 0 then
		return out
	end
	local ox, oz = extractXZ(pos)
	local inv = self._invCellSize
	local pad = radius + 4 -- cover large bosses' bounding radius
	local minCX = math.floor((ox - pad) * inv)
	local maxCX = math.floor((ox + pad) * inv)
	local minCZ = math.floor((oz - pad) * inv)
	local maxCZ = math.floor((oz + pad) * inv)
	local buckets = self._buckets
	local outN = 0

	for cx = minCX, maxCX do
		local rowBase = cx * KEY_STRIDE
		for cz = minCZ, maxCZ do
			local bucket = buckets[rowBase + cz]
			if bucket then
				local bn = #bucket
				for i = 1, bn do
					local m = bucket[i]
					if isMobAlive(m) then
						local dx = m.x - ox
						local dz = m.z - oz
						local rr = radius + (m.radius or 0)
						if dx * dx + dz * dz <= rr * rr then
							outN += 1
							out[outN] = m
						end
					end
				end
			end
		end
	end
	return out
end

function SpatialGrid.QueryArc(
	self: GridInstance,
	origin: any,
	dir: any,
	radius: number,
	halfAngleRad: number,
	outBuffer: { MobLike }?
): { MobLike }
	local out = outBuffer or {}
	table.clear(out)
	if self._mobCount == 0 or radius <= 0 then
		return out
	end
	local ox, oz = extractXZ(origin)
	local dx0, dz0 = extractXZ(dir)
	local dLen = math.sqrt(dx0 * dx0 + dz0 * dz0)
	if dLen < 1e-5 then
		dx0, dz0 = 1, 0
	else
		dx0 /= dLen
		dz0 /= dLen
	end
	local cosHalf = math.cos(halfAngleRad)
	local isFullCircle = halfAngleRad >= math.pi - 1e-4

	local inv = self._invCellSize
	local pad = radius + 4
	local minCX = math.floor((ox - pad) * inv)
	local maxCX = math.floor((ox + pad) * inv)
	local minCZ = math.floor((oz - pad) * inv)
	local maxCZ = math.floor((oz + pad) * inv)
	local buckets = self._buckets
	local outN = 0

	for cx = minCX, maxCX do
		local rowBase = cx * KEY_STRIDE
		for cz = minCZ, maxCZ do
			local bucket = buckets[rowBase + cz]
			if bucket then
				local bn = #bucket
				for i = 1, bn do
					local m = bucket[i]
					if isMobAlive(m) then
						local vx = m.x - ox
						local vz = m.z - oz
						local d2 = vx * vx + vz * vz
						local mr = m.radius or 0
						local rr = radius + mr
						if d2 <= rr * rr then
							if isFullCircle or d2 <= (mr + 0.5) * (mr + 0.5) then
								outN += 1
								out[outN] = m
							else
								local dist = math.sqrt(d2)
								local dot = (vx * dx0 + vz * dz0) / dist
								if dot >= cosHalf then
									outN += 1
									out[outN] = m
								end
							end
						end
					end
				end
			end
		end
	end
	return out
end

function SpatialGrid.QuerySegment(
	self: GridInstance,
	p1: any,
	p2: any,
	width: number,
	outBuffer: { MobLike }?
): { MobLike }
	local out = outBuffer or {}
	table.clear(out)
	if self._mobCount == 0 then
		return out
	end
	local x1, z1 = extractXZ(p1)
	local x2, z2 = extractXZ(p2)
	local halfW = math.max(0.25, width * 0.5)
	local pad = halfW + 4
	local inv = self._invCellSize
	local minCX = math.floor((math.min(x1, x2) - pad) * inv)
	local maxCX = math.floor((math.max(x1, x2) + pad) * inv)
	local minCZ = math.floor((math.min(z1, z2) - pad) * inv)
	local maxCZ = math.floor((math.max(z1, z2) + pad) * inv)

	local sx = x2 - x1
	local sz = z2 - z1
	local segLen2 = sx * sx + sz * sz
	local buckets = self._buckets
	local outN = 0

	for cx = minCX, maxCX do
		local rowBase = cx * KEY_STRIDE
		for cz = minCZ, maxCZ do
			local bucket = buckets[rowBase + cz]
			if bucket then
				local bn = #bucket
				for i = 1, bn do
					local m = bucket[i]
					if isMobAlive(m) then
						local px = m.x - x1
						local pz = m.z - z1
						local t = 0
						if segLen2 > 1e-6 then
							t = math.clamp((px * sx + pz * sz) / segLen2, 0, 1)
						end
						local cxPt = x1 + sx * t
						local czPt = z1 + sz * t
						local dx = m.x - cxPt
						local dz = m.z - czPt
						local rr = halfW + (m.radius or 0)
						if dx * dx + dz * dz <= rr * rr then
							outN += 1
							out[outN] = m
						end
					end
				end
			end
		end
	end
	return out
end

function SpatialGrid.QueryNearest(
	self: GridInstance,
	pos: any,
	maxRadius: number,
	excludeSet: { [any]: boolean }?
): MobLike?
	if self._mobCount == 0 or maxRadius <= 0 then
		return nil
	end
	local ox, oz = extractXZ(pos)
	local cs = self.CellSize
	local inv = self._invCellSize
	local centerCX = math.floor(ox * inv)
	local centerCZ = math.floor(oz * inv)
	local maxRing = math.ceil((maxRadius + 4) * inv)
	local buckets = self._buckets

	local best: MobLike? = nil
	local bestD2 = maxRadius * maxRadius

	for ring = 0, maxRing do
		-- Early exit once minimum possible distance of the next ring exceeds current best
		if best and ring >= 2 then
			local minRingDist = (ring - 1) * cs
			if minRingDist * minRingDist > bestD2 then
				break
			end
		end
		local minCX = centerCX - ring
		local maxCX = centerCX + ring
		local minCZ = centerCZ - ring
		local maxCZ = centerCZ + ring

		for cx = minCX, maxCX do
			local rowBase = cx * KEY_STRIDE
			for cz = minCZ, maxCZ do
				if ring > 0 and cx > minCX and cx < maxCX and cz > minCZ and cz < maxCZ then
					continue
				end
				local bucket = buckets[rowBase + cz]
				if bucket then
					local bn = #bucket
					for i = 1, bn do
						local m = bucket[i]
						if isMobAlive(m) and (not excludeSet or (not excludeSet[m] and not (m.uid and excludeSet[m.uid]))) then
							local dx = m.x - ox
							local dz = m.z - oz
							local d2 = dx * dx + dz * dz
							if d2 < bestD2 then
								bestD2 = d2
								best = m
							end
						end
					end
				end
			end
		end
	end
	return best
end

function SpatialGrid.QueryHighestHP(
	self: GridInstance,
	pos: any,
	maxRadius: number,
	excludeSet: { [any]: boolean }?
): MobLike?
	if self._mobCount == 0 or maxRadius <= 0 then
		return nil
	end
	local ox, oz = extractXZ(pos)
	local inv = self._invCellSize
	local pad = maxRadius + 4
	local minCX = math.floor((ox - pad) * inv)
	local maxCX = math.floor((ox + pad) * inv)
	local minCZ = math.floor((oz - pad) * inv)
	local maxCZ = math.floor((oz + pad) * inv)
	local buckets = self._buckets
	local maxR2 = maxRadius * maxRadius

	local best: MobLike? = nil
	local bestHP = -1
	local bestD2 = math.huge

	for cx = minCX, maxCX do
		local rowBase = cx * KEY_STRIDE
		for cz = minCZ, maxCZ do
			local bucket = buckets[rowBase + cz]
			if bucket then
				local bn = #bucket
				for i = 1, bn do
					local m = bucket[i]
					if isMobAlive(m) and (not excludeSet or (not excludeSet[m] and not (m.uid and excludeSet[m.uid]))) then
						local dx = m.x - ox
						local dz = m.z - oz
						local d2 = dx * dx + dz * dz
						if d2 <= maxR2 then
							local hp = m.hp or m.maxHp or 1
							if hp > bestHP or (hp == bestHP and d2 < bestD2) then
								bestHP = hp
								bestD2 = d2
								best = m
							end
						end
					end
				end
			end
		end
	end
	return best
end

function SpatialGrid.QueryDensestCluster(
	self: GridInstance,
	pos: any,
	maxRadius: number,
	clusterRadius: number
): (Vector3, number, MobLike?)
	local ox, oz = extractXZ(pos)
	if self._mobCount == 0 or maxRadius <= 0 then
		return Vector3.new(ox, 0, oz), 0, nil
	end

	local candidates = self:QueryRadius(pos, maxRadius, self._scratchCandidates)
	local n = #candidates
	if n == 0 then
		return Vector3.new(ox, 0, oz), 0, nil
	end
	if n == 1 then
		local m = candidates[1]
		return Vector3.new(m.x, 0, m.z), 1, m
	end

	-- Bound evaluation cost to O(1) even with 200+ mobs by sampling stride when dense
	local stride = if n > 48 then math.floor(n / 32) else 1
	local bestMob: MobLike = candidates[1]
	local bestCount = 0
	local bestSumX, bestSumZ = bestMob.x, bestMob.z
	local scratch = self._scratchCluster

	for i = 1, n, stride do
		local cand = candidates[i]
		local neighbors = self:QueryRadius(cand, clusterRadius, scratch)
		local cnt = #neighbors
		if cnt > bestCount then
			bestCount = cnt
			bestMob = cand
			local sx, sz = 0, 0
			for j = 1, cnt do
				sx += neighbors[j].x
				sz += neighbors[j].z
			end
			bestSumX = sx / cnt
			bestSumZ = sz / cnt
		end
	end

	return Vector3.new(bestSumX, 0, bestSumZ), bestCount, bestMob
end

return SpatialGrid
