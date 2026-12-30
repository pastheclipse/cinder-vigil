--!strict
-- ObjectPool.luau
-- Zero-allocation generic object pool used across Terrain chunks, 3D world props,
-- transient PointLight flashes, combat VFX, glitch shards, projectiles & damage numbers.

local ObjectPool = {}
ObjectPool.__index = ObjectPool

export type Pool<T> = {
	_free: { T },
	_active: { [T]: boolean },
	_create: () -> T,
	_reset: ((T) -> ())?,
	_destroy: ((T) -> ())?,
	_totalCreated: number,
	acquire: (self: Pool<T>) -> T,
	release: (self: Pool<T>, item: T) -> (),
	releaseAll: (self: Pool<T>) -> (),
	destroyAll: (self: Pool<T>) -> (),
	getStats: (self: Pool<T>) -> (number, number, number),
}

function ObjectPool.new<T>(createFn: () -> T, resetFn: ((T) -> ())?, prewarmCount: number?, destroyFn: ((T) -> ())?): Pool<T>
	local self = setmetatable({
		_free = {} :: { T },
		_active = {} :: { [T]: boolean },
		_create = createFn,
		_reset = resetFn,
		_destroy = destroyFn,
		_totalCreated = 0,
	}, ObjectPool)

	local count = prewarmCount or 0
	for _ = 1, count do
		local item = createFn()
		self._totalCreated += 1
		if resetFn then
			resetFn(item)
		end
		table.insert(self._free, item)
	end

	return (self :: any) :: Pool<T>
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
	return item
end

function ObjectPool.release<T>(self: Pool<T>, item: T)
	if not self._active[item] then
		return
	end
	self._active[item] = nil
	if self._reset then
		self._reset(item)
	end
	table.insert(self._free, item)
end

function ObjectPool.releaseAll<T>(self: Pool<T>)
	local toRelease = {}
	for item in pairs(self._active) do
		table.insert(toRelease, item)
	end
	for i = 1, #toRelease do
		self:release(toRelease[i])
	end
end

function ObjectPool.destroyAll<T>(self: Pool<T>)
	self:releaseAll()
	if self._destroy then
		for i = 1, #self._free do
			self._destroy(self._free[i])
		end
	end
	table.clear(self._free)
	table.clear(self._active)
	self._totalCreated = 0
end

function ObjectPool.getStats<T>(self: Pool<T>): (number, number, number)
	local activeCount = 0
	for _ in pairs(self._active) do
		activeCount += 1
	end
	return activeCount, #self._free, self._totalCreated
end

return ObjectPool
