--!strict
--!optimize 2
-- ObjectPool.luau
-- Unified zero-allocation generic ObjectPool for Server & Client combat simulation:
-- projectiles, pools, pillars, summons, bolts, slashes, transient PointLights, damage numbers & scratch tables.
-- 100% eliminates Instance.new() / :Destroy() in hot combat loops.

local ObjectPool = {}
ObjectPool.__index = ObjectPool

export type Pool<T> = {
	Name: string,
	_free: { T },
	_active: { [T]: boolean },
	_activeCount: number,
	_create: () -> T,
	_reset: ((T) -> ())?,
	_destroy: ((T) -> ())?,
	_totalCreated: number,
	_maxSize: number,
	acquire: (self: Pool<T>) -> T,
	release: (self: Pool<T>, item: T) -> (),
	releaseAll: (self: Pool<T>) -> (),
	destroyAll: (self: Pool<T>) -> (),
	getStats: (self: Pool<T>) -> (number, number, number),
	-- PascalCase aliases for Combat modules
	Acquire: (self: Pool<T>) -> T,
	Release: (self: Pool<T>, item: T) -> (),
	ReleaseAll: (self: Pool<T>) -> (),
	DestroyAll: (self: Pool<T>) -> (),
	Prewarm: (self: Pool<T>, count: number) -> (),
	GetActiveCount: (self: Pool<T>) -> number,
	GetStats: (self: Pool<T>) -> (number, number, number),
}

local namedPools: { [string]: Pool<any> } = {}

function ObjectPool.new<T>(
	createFn: () -> T,
	resetFn: ((T) -> ())?,
	prewarmCount: number?,
	destroyFn: ((T) -> ())?,
	name: string?,
	maxSize: number?
): Pool<T>
	local self = setmetatable({
		Name = name or "UnnamedPool",
		_free = {} :: { T },
		_active = {} :: { [T]: boolean },
		_activeCount = 0,
		_create = createFn,
		_reset = resetFn,
		_destroy = destroyFn,
		_totalCreated = 0,
		_maxSize = maxSize or 0,
	}, ObjectPool)

	local pool = (self :: any) :: Pool<T>
	if prewarmCount and prewarmCount > 0 then
		pool:Prewarm(prewarmCount)
	end
	if name and name ~= "" then
		namedPools[name] = pool
	end
	return pool
end

function ObjectPool.Prewarm<T>(self: Pool<T>, count: number)
	local freeList = self._free
	local createFn = self._create
	local resetFn = self._reset
	for _ = 1, count do
		local item = createFn()
		self._totalCreated += 1
		if resetFn then
			resetFn(item)
		end
		freeList[#freeList + 1] = item
	end
end

function ObjectPool.acquire<T>(self: Pool<T>): T
	local freeList = self._free
	local n = #freeList
	local item: T
	if n > 0 then
		item = freeList[n]
		freeList[n] = nil
	else
		item = self._create()
		self._totalCreated += 1
	end
	self._active[item] = true
	self._activeCount += 1
	return item
end

function ObjectPool.release<T>(self: Pool<T>, item: T)
	if not self._active[item] then
		return
	end
	self._active[item] = nil
	self._activeCount -= 1
	if self._reset then
		self._reset(item)
	end
	if self._maxSize > 0 and #self._free >= self._maxSize then
		if self._destroy then
			self._destroy(item)
		end
		return
	end
	local freeList = self._free
	freeList[#freeList + 1] = item
end

function ObjectPool.releaseAll<T>(self: Pool<T>)
	if self._activeCount == 0 then
		return
	end
	local freeList = self._free
	local resetFn = self._reset
	local destroyFn = self._destroy
	local maxSize = self._maxSize
	for item in pairs(self._active) do
		self._active[item] = nil
		if resetFn then
			resetFn(item)
		end
		if maxSize > 0 and #freeList >= maxSize then
			if destroyFn then
				destroyFn(item)
			end
		else
			freeList[#freeList + 1] = item
		end
	end
	self._activeCount = 0
end

function ObjectPool.destroyAll<T>(self: Pool<T>)
	self:releaseAll()
	if self._destroy then
		local freeList = self._free
		for i = 1, #freeList do
			self._destroy(freeList[i])
		end
	end
	table.clear(self._free)
	table.clear(self._active)
	self._activeCount = 0
	self._totalCreated = 0
end

function ObjectPool.GetActiveCount<T>(self: Pool<T>): number
	return self._activeCount
end

function ObjectPool.getStats<T>(self: Pool<T>): (number, number, number)
	return self._activeCount, #self._free, self._totalCreated
end

ObjectPool.Acquire = ObjectPool.acquire
ObjectPool.Release = ObjectPool.release
ObjectPool.ReleaseAll = ObjectPool.releaseAll
ObjectPool.DestroyAll = ObjectPool.destroyAll
ObjectPool.GetStats = ObjectPool.getStats

function ObjectPool.CreateTablePool(prewarmCount: number?, name: string?): Pool<{ [any]: any }>
	return ObjectPool.new(
		function()
			return {}
		end,
		function(tbl)
			table.clear(tbl)
		end,
		prewarmCount or 32,
		nil,
		name
	)
end

function ObjectPool.GetNamedPool(name: string): Pool<any>?
	return namedPools[name]
end

function ObjectPool.ReleaseAllNamed()
	for _, pool in pairs(namedPools) do
		pool:ReleaseAll()
	end
end

function ObjectPool.GetGlobalStats(): { [string]: { Active: number, Free: number, TotalCreated: number } }
	local stats = {}
	for name, pool in pairs(namedPools) do
		local a, f, t = pool:GetStats()
		stats[name] = { Active = a, Free = f, TotalCreated = t }
	end
	return stats
end

return ObjectPool
