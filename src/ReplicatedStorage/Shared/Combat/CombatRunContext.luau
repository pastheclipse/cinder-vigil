--!strict
--!optimize 2
-- CombatRunContext.luau
-- Shared zero-allocation per-hero combat context uniting SpatialGrid, CombatEventBus,
-- StatAggregator, StatusEffectManager, DamageResolver, ObjectPool & WeaponVFXPresets.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")
local Combat = Shared:WaitForChild("Combat")

local CombatEventBus = require(Systems:WaitForChild("CombatEventBus"))
local StatAggregator = require(Systems:WaitForChild("StatAggregator"))
local SchoolSynergies = require(Systems:WaitForChild("SchoolSynergies"))
local ObjectPool = require(Combat:WaitForChild("ObjectPool"))
local SpatialGrid = require(Combat:WaitForChild("SpatialGrid"))
local StatusEffectManager = require(Combat:WaitForChild("StatusEffectManager"))
local DamageResolver = require(Combat:WaitForChild("DamageResolver"))
local WeaponVFXPresets = require(Combat:WaitForChild("WeaponVFXPresets"))

local CombatRunContext = {}
CombatRunContext.__index = CombatRunContext

export type VisualEntity = {
	uid: number,
	weaponId: string,
	asciiId: string,
	x: number,
	z: number,
	radius: number,
	rot: number,
	colorHex: string,
	x2: number?,
	z2: number?,
}

export type RunContextHooks = {
	AllocUid: (() -> number)?,
	QueueFxHit: ((x: number, z: number, dmg: number, isCrit: boolean, colorHex: string?, executed: boolean?) -> ())?,
	QueueFxBurst: ((x: number, z: number, colorHex: string, count: number) -> ())?,
	QueueSfx: ((sfx: string) -> ())?,
	GetEnemyBolts: (() -> { any })?,
	GetPickups: (() -> { any })?,
	OnWeaponDamage: ((weaponId: string, amount: number) -> ())?,
}

export type RunContext = {
	Hero: any,
	Grid: SpatialGrid.GridInstance,
	Bus: CombatEventBus.BusInstance,
	StatsAgg: StatAggregator.Aggregator,
	Statuses: StatusEffectManager.StatusManagerInstance,
	Resolver: DamageResolver.ResolverInstance,
	Synergies: SchoolSynergies.SynergyState,
	ProjPool: ObjectPool.Pool<{ [any]: any }>,
	QueryBuf: { SpatialGrid.MobLike },
	AuxQueryBuf: { SpatialGrid.MobLike },
	_depthBufs: { { SpatialGrid.MobLike } },
	_depthIdx: number,
	Visuals: { VisualEntity },
	Clock: number,
	Hooks: RunContextHooks,
	_localUid: number,
	_blackMirrorProc: boolean,
	AllocUid: (self: RunContext) -> number,
	AcquireQueryBuf: (self: RunContext) -> { SpatialGrid.MobLike },
	ReleaseQueryBuf: (self: RunContext) -> (),
	GetStats: (self: RunContext) -> StatAggregator.ComputedStats,
	GetHeroPos: (self: RunContext) -> Vector3,
	GetHeroAimDir: (self: RunContext) -> Vector3,
	DealDamage: (self: RunContext, req: DamageResolver.DamageRequest) -> DamageResolver.DamageResult,
	ApplyStatus: (self: RunContext, req: StatusEffectManager.StatusApplyRequest) -> boolean,
	HealHero: (self: RunContext, amount: number, sourceId: string) -> (number, number),
	ApplySelfSacrifice: (self: RunContext, pctCurrentHp: number) -> number,
	PushVisual: (self: RunContext, weaponId: string, asciiId: string, x: number, z: number, radius: number, rot: number?, colorHex: string?, x2: number?, z2: number?) -> (),
	ClearVisuals: (self: RunContext) -> (),
	EmitBurst: (self: RunContext, x: number, z: number, colorHex: string, count: number) -> (),
	PlaySfx: (self: RunContext, sfx: string) -> (),
	DestroyEnemyProjectilesInRadius: (self: RunContext, cx: number, cz: number, radius: number) -> number,
	ReflectEnemyProjectilesInRadius: (self: RunContext, cx: number, cz: number, radius: number, reflectChance: number, dmgMult: number, sourceId: string) -> number,
	DestroyEnemyProjectilesInTriangle: (self: RunContext, ax: number, az: number, bx: number, bz: number, cx: number, cz: number) -> number,
	FetchPickups: (self: RunContext, x: number, z: number, radius: number, maxCount: number) -> number,
	Step: (self: RunContext, dt: number) -> (),
	Reset: (self: RunContext) -> (),
}

local function pointInTriangle2D(px: number, pz: number, ax: number, az: number, bx: number, bz: number, cx: number, cz: number): boolean
	local d1 = (px - bx) * (az - bz) - (ax - bx) * (pz - bz)
	local d2 = (px - cx) * (bz - cz) - (bx - cx) * (pz - cz)
	local d3 = (px - ax) * (cz - az) - (cx - ax) * (pz - az)
	local hasNeg = (d1 < 0) or (d2 < 0) or (d3 < 0)
	local hasPos = (d1 > 0) or (d2 > 0) or (d3 > 0)
	return not (hasNeg and hasPos)
end

function CombatRunContext.new(hero: any, grid: SpatialGrid.GridInstance?, hooks: RunContextHooks?): RunContext
	local bus = CombatEventBus.new()
	local statsAgg = StatAggregator.new()
	local statuses = StatusEffectManager.new(bus)
	local h = hooks or {}

	local self: any = setmetatable({
		Hero = hero,
		Grid = grid or SpatialGrid.new(16),
		Bus = bus,
		StatsAgg = statsAgg,
		Statuses = statuses,
		Resolver = nil :: any,
		Synergies = nil :: any,
		ProjPool = ObjectPool.CreateTablePool(48, "combat_proj_" .. tostring(hero and hero.id or "run")),
		QueryBuf = table.create(32),
		AuxQueryBuf = table.create(32),
		_depthBufs = {
			table.create(32), table.create(32), table.create(32), table.create(32),
			table.create(32), table.create(32), table.create(32), table.create(32),
		},
		_depthIdx = 0,
		Visuals = table.create(32),
		Clock = 0,
		Hooks = h,
		_localUid = 900000,
		_blackMirrorProc = false,
	}, CombatRunContext)

	local resolver = DamageResolver.new(bus, statuses, {
		OnDamageNumber = function(pos, amount, isCrit, _isDoT, colorHex, executed)
			if self.Hooks.QueueFxHit then
				self.Hooks.QueueFxHit(pos.X, pos.Z, amount, isCrit, colorHex, executed)
			end
		end,
		OnDoomExplosion = function(pos, damage, radius, sourceId, chainDepth)
			self:EmitBurst(pos.X, pos.Z, "#F5B942", 7)
			local buf = self:AcquireQueryBuf()
			local hits = self.Grid:QueryRadius(pos, radius, buf)
			local st = self:GetStats()
			for i = 1, #hits do
				local m = hits[i]
				if m and not m.isDead and not m.IsDead then
					self.Resolver:DealDamage({
						SourceId = sourceId,
						Target = m,
						BaseDamage = damage,
						Schools = { "Doom" },
						HitPos = Vector3.new(m.x, 0, m.z),
						IsProc = true,
						ChainDepth = chainDepth,
					}, st)
				end
			end
			self:ReleaseQueryBuf()
		end,
	})
	self.Resolver = resolver

	local synergies = SchoolSynergies.new(bus, statsAgg, {
		GetMaxHP = function() return self.Hero.maxHp or 100 end,
		GetHeroPos = function() return self:GetHeroPos() end,
		AddBloodShield = function(overflow, capPct)
			local maxShield = math.floor((self.Hero.maxHp or 100) * math.max(0, capPct))
			local cur = math.min(maxShield, (self.Hero.bloodShield or 0) + overflow)
			self.Hero.bloodShield = cur
			return cur, maxShield
		end,
		ConsumeBloodShield = function()
			local v = self.Hero.bloodShield or 0
			self.Hero.bloodShield = 0
			return v
		end,
		SpawnCrimsonWave = function(pos, dmg, radius)
			self:EmitBurst(pos.X, pos.Z, "#FF3B5C", 10)
			self:PlaySfx("explosion")
			local buf = self:AcquireQueryBuf()
			local hits = self.Grid:QueryRadius(pos, radius, buf)
			local st = self:GetStats()
			for i = 1, #hits do
				local m = hits[i]
				if m and not m.isDead and not m.IsDead then
					self.Resolver:DealDamage({
						SourceId = "synergy_blood_6",
						Target = m,
						BaseDamage = dmg,
						Schools = { "Blood" },
						IsProc = true,
						ChainDepth = 1,
						Knockback = 10,
						KnockbackDir = Vector3.new(m.x - pos.X, 0, m.z - pos.Z),
					}, st)
				end
			end
			self:ReleaseQueryBuf()
		end,
		SpawnAshExplosion = function(pos, dmg, radius, spreadBurn, chainDepth)
			self:EmitBurst(pos.X, pos.Z, "#F28C38", 6)
			local buf = self:AcquireQueryBuf()
			local hits = self.Grid:QueryRadius(pos, radius, buf)
			local st = self:GetStats()
			for i = 1, #hits do
				local m = hits[i]
				if m and not m.isDead and not m.IsDead then
					local statusList = if spreadBurn then { { Status = "Burn" :: StatusEffectManager.StatusId, Stacks = 1, BonusMult = 1.10 } } else nil
					self.Resolver:DealDamage({
						SourceId = "synergy_ash_4",
						Target = m,
						BaseDamage = dmg,
						Schools = { "Ash" },
						IsProc = true,
						ChainDepth = chainDepth,
						StatusToApply = statusList,
					}, st)
				end
			end
			self:ReleaseQueryBuf()
		end,
		SpawnFrostNeedles = function(pos, count, chillStacks, chainDepth)
			self:EmitBurst(pos.X, pos.Z, "#56C2E6", count)
			local buf = self:AcquireQueryBuf()
			local hits = self.Grid:QueryRadius(pos, 14, buf)
			local st = self:GetStats()
			for i = 1, math.min(count, #hits) do
				local m = hits[i]
				if m and not m.isDead and not m.IsDead then
					self.Resolver:DealDamage({
						SourceId = "synergy_frost_6",
						Target = m,
						BaseDamage = 26,
						Schools = { "Frost" },
						IsProc = true,
						ChainDepth = chainDepth,
						StatusToApply = { { Status = "Chill", Stacks = chillStacks } },
					}, st)
				end
			end
			self:ReleaseQueryBuf()
		end,
		SpawnFreeLightning = function(pos, chainDepth)
			self:EmitBurst(pos.X, pos.Z, "#6B8CFF", 5)
			local target = self.Grid:QueryNearest(pos, 18)
			if target then
				self.Resolver:DealDamage({
					SourceId = "synergy_storm_6",
					Target = target,
					BaseDamage = 48,
					Schools = { "Storm" },
					IsProc = true,
					ChainDepth = chainDepth,
					StatusToApply = { { Status = "Shock", Duration = 0.25 } },
				}, self:GetStats())
			end
		end,
		SpawnShadowStiletto = function(pos, chainDepth)
			local target = self.Grid:QueryNearest(pos, 26)
			if target then
				self.Resolver:DealDamage({
					SourceId = "synergy_dusk_4",
					Target = target,
					BaseDamage = 32,
					Schools = { "Dusk" },
					IsProc = true,
					ChainDepth = chainDepth,
				}, self:GetStats())
			end
		end,
		SpawnPlagueWave = function(pos, dmg, radius, chainDepth)
			self:EmitBurst(pos.X, pos.Z, "#7FB069", 7)
			local buf = self:AcquireQueryBuf()
			local hits = self.Grid:QueryRadius(pos, radius, buf)
			local st = self:GetStats()
			for i = 1, #hits do
				local m = hits[i]
				if m and not m.isDead and not m.IsDead then
					self.Resolver:DealDamage({
						SourceId = "synergy_doom_6",
						Target = m,
						BaseDamage = dmg,
						Schools = { "Doom" },
						IsProc = true,
						ChainDepth = chainDepth,
						StatusToApply = { { Status = "Plague", Stacks = 1 } },
					}, st)
				end
			end
			self:ReleaseQueryBuf()
		end,
		SpawnIronThornBurst = function(pos, dmg, radius)
			self:EmitBurst(pos.X, pos.Z, "#9AA5B4", 8)
			local buf = self:AcquireQueryBuf()
			local hits = self.Grid:QueryRadius(pos, radius, buf)
			local st = self:GetStats()
			for i = 1, #hits do
				local m = hits[i]
				if m and not m.isDead and not m.IsDead then
					self.Resolver:DealDamage({
						SourceId = "synergy_iron_4",
						Target = m,
						BaseDamage = dmg,
						Schools = { "Iron" },
						IsProc = true,
						ChainDepth = 1,
						Knockback = 8,
						KnockbackDir = Vector3.new(m.x - pos.X, 0, m.z - pos.Z),
					}, st)
				end
			end
			self:ReleaseQueryBuf()
		end,
		SetDuskGuaranteedCrit = function(dur)
			self.Hero.duskGuaranteedCritUntil = math.max(self.Hero.duskGuaranteedCritUntil or 0, self.Clock + dur)
		end,
	})
	self.Synergies = synergies

	-- Dusk 6 guaranteed crit window in PRE_CALC (note: Blood Reaper CanCrit=false still overrides!)
	bus:Subscribe("OnHit", "dusk6_crit_window", CombatEventBus.Priority.PRE_CALC, 0, function(ctx)
		if (self.Hero.duskGuaranteedCritUntil or 0) > self.Clock then
			ctx.CritChance = math.max(ctx.CritChance or 0, 1.0)
		end
	end)

	return (self :: any) :: RunContext
end

function CombatRunContext.AllocUid(self: RunContext): number
	if self.Hooks.AllocUid then
		return self.Hooks.AllocUid()
	end
	self._localUid += 1
	return self._localUid
end

function CombatRunContext.AcquireQueryBuf(self: RunContext): { SpatialGrid.MobLike }
	self._depthIdx += 1
	local b = self._depthBufs[self._depthIdx]
	if b then
		table.clear(b)
		return b
	end
	return table.create(16)
end

function CombatRunContext.ReleaseQueryBuf(self: RunContext)
	if self._depthIdx > 0 then
		self._depthIdx -= 1
	end
end

function CombatRunContext.GetStats(self: RunContext): StatAggregator.ComputedStats
	return self.StatsAgg:GetStats()
end

function CombatRunContext.GetHeroPos(self: RunContext): Vector3
	return Vector3.new(self.Hero.x or 0, 0, self.Hero.z or 0)
end

function CombatRunContext.GetHeroAimDir(self: RunContext): Vector3
	local ax = self.Hero.aimX or (self.Hero.facing or 1)
	local az = self.Hero.aimZ or 0
	local len = math.sqrt(ax * ax + az * az)
	if len < 1e-4 then
		return Vector3.new(self.Hero.facing or 1, 0, 0)
	end
	return Vector3.new(ax / len, 0, az / len)
end

function CombatRunContext.DealDamage(self: RunContext, req: DamageResolver.DamageRequest): DamageResolver.DamageResult
	if self._blackMirrorProc then
		req.IsProc = true
	end
	local st = self:GetStats()
	local target = req.Target
	-- Respect Vigil Sanctum -35% knockback resistance debuff if active on target
	if target and target.ccVulnUntil and self.Clock < target.ccVulnUntil and req.Knockback and req.Knockback > 0 then
		req.Knockback = req.Knockback * 1.35
	end
	local res = self.Resolver:DealDamage(req, st)
	if res.Applied and self.Hooks.OnWeaponDamage then
		self.Hooks.OnWeaponDamage(req.SourceId, res.FinalDamage)
	end
	return res
end

function CombatRunContext.ApplyStatus(self: RunContext, req: StatusEffectManager.StatusApplyRequest): boolean
	return self.Statuses:ApplyStatus(req, self:GetStats())
end

function CombatRunContext.HealHero(self: RunContext, amount: number, sourceId: string): (number, number)
	if amount <= 0 or not self.Hero then
		return 0, 0
	end
	local st = self:GetStats()
	local scaled = amount * (st.HealPower or 1.0)
	local maxHp = self.Hero.maxHp or st.MaxHP or 100
	local curHp = self.Hero.hp or maxHp
	local actual = math.min(maxHp - curHp, scaled)
	local overflow = math.max(0, scaled - actual)
	self.Hero.hp = math.min(maxHp, curHp + actual)

	-- Blood Shield overheal accumulation if BloodShieldCapPct > 0 without Blood 4 synergy
	-- (When Blood 4 is active, SchoolSynergies' OnHeal handler adds overflow once to prevent 2x accumulation)
	local synAny = self.Synergies :: any
	local bloodTier = (synAny and synAny._tiers and synAny._tiers.Blood) or 0
	if overflow > 0 and (st.BloodShieldCapPct or 0) > 0 and bloodTier < 4 then
		local maxShield = math.floor(maxHp * st.BloodShieldCapPct)
		self.Hero.bloodShield = math.min(maxShield, (self.Hero.bloodShield or 0) + overflow)
	end

	self.Bus:Emit("OnHeal", {
		Requested = scaled,
		ActualHealed = actual,
		Overflow = overflow,
		SourceId = sourceId,
	})
	return actual, overflow
end

-- Ritual Blade self-sacrifice contract: ignores armor, NEVER drops below 1 HP, NEVER strips Blood Shield, NEVER emits enemy OnTakeDamage
function CombatRunContext.ApplySelfSacrifice(self: RunContext, pctCurrentHp: number): number
	if not self.Hero or pctCurrentHp <= 0 then
		return 0
	end
	local cur = self.Hero.hp or 1
	if cur <= 1 then
		return 0
	end
	local drain = cur * pctCurrentHp
	local nextHp = math.max(1, cur - drain)
	local lost = cur - nextHp
	self.Hero.hp = nextHp
	return lost
end

function CombatRunContext.PushVisual(
	self: RunContext,
	weaponId: string,
	asciiId: string,
	x: number,
	z: number,
	radius: number,
	rot: number?,
	colorHex: string?,
	x2: number?,
	z2: number?
)
	local preset = WeaponVFXPresets.Get(weaponId)
	local v: VisualEntity = {
		uid = self:AllocUid(),
		weaponId = weaponId,
		asciiId = asciiId,
		x = x,
		z = z,
		radius = radius,
		rot = rot or 0,
		colorHex = colorHex or preset.BloomHex,
		x2 = x2,
		z2 = z2,
	}
	self.Visuals[#self.Visuals + 1] = v
end

function CombatRunContext.ClearVisuals(self: RunContext)
	table.clear(self.Visuals)
end

function CombatRunContext.EmitBurst(self: RunContext, x: number, z: number, colorHex: string, count: number)
	if self.Hooks.QueueFxBurst then
		self.Hooks.QueueFxBurst(x, z, colorHex, count)
	end
end

function CombatRunContext.PlaySfx(self: RunContext, sfx: string)
	if self.Hooks.QueueSfx then
		self.Hooks.QueueSfx(sfx)
	end
end

function CombatRunContext.DestroyEnemyProjectilesInRadius(self: RunContext, cx: number, cz: number, radius: number): number
	if not self.Hooks.GetEnemyBolts then return 0 end
	local bolts = self.Hooks.GetEnemyBolts()
	if not bolts then return 0 end
	local r2 = radius * radius
	local destroyed = 0
	for i = #bolts, 1, -1 do
		local b = bolts[i]
		local dx, dz = b.x - cx, b.z - cz
		if dx * dx + dz * dz <= r2 then
			table.remove(bolts, i)
			destroyed += 1
		end
	end
	return destroyed
end

function CombatRunContext.ReflectEnemyProjectilesInRadius(
	self: RunContext, cx: number, cz: number, radius: number, reflectChance: number, dmgMult: number, sourceId: string
): number
	if not self.Hooks.GetEnemyBolts then return 0 end
	local bolts = self.Hooks.GetEnemyBolts()
	if not bolts then return 0 end
	local r2 = radius * radius
	local reflected = 0
	for i = #bolts, 1, -1 do
		local b = bolts[i]
		local dx, dz = b.x - cx, b.z - cz
		if dx * dx + dz * dz <= r2 then
			table.remove(bolts, i)
			if math.random() <= reflectChance then
				reflected += 1
				local target = self.Grid:QueryNearest(Vector3.new(b.x, 0, b.z), 36)
				if target then
					self:DealDamage({
						SourceId = sourceId,
						Target = target,
						BaseDamage = math.max(15, (b.dmg or 12) * dmgMult),
						Schools = { "Iron" },
						HitPos = Vector3.new(target.x, 0, target.z),
						IsProc = true,
						ChainDepth = 1,
					})
				end
			end
		end
	end
	return reflected
end

function CombatRunContext.FetchPickups(self: RunContext, x: number, z: number, radius: number, maxCount: number): number
	if not self.Hooks.GetPickups or not self.Hero then return 0 end
	local pickups = self.Hooks.GetPickups()
	if not pickups then return 0 end
	local r2 = radius * radius
	local fetched = 0
	for i = 1, #pickups do
		if fetched >= maxCount then break end
		local pk = pickups[i]
		if pk and not pk.magnetized and (pk.kind == "xp1" or pk.kind == "xp2" or pk.kind == "xp3" or pk.kind == "xp4" or pk.kind == "gold") then
			local dx, dz = pk.x - x, pk.z - z
			if dx * dx + dz * dz <= r2 then
				pk.magnetized = true
				pk.owner = self.Hero
				fetched += 1
			end
		end
	end
	return fetched
end

function CombatRunContext.DestroyEnemyProjectilesInTriangle(
	self: RunContext,
	ax: number, az: number, bx: number, bz: number, cx: number, cz: number
): number
	if not self.Hooks.GetEnemyBolts then return 0 end
	local bolts = self.Hooks.GetEnemyBolts()
	if not bolts then return 0 end
	local destroyed = 0
	for i = #bolts, 1, -1 do
		local b = bolts[i]
		if pointInTriangle2D(b.x, b.z, ax, az, bx, bz, cx, cz) then
			table.remove(bolts, i)
			destroyed += 1
		end
	end
	return destroyed
end

function CombatRunContext.Step(self: RunContext, dt: number)
	if dt <= 0 then return end
	self.Clock += dt
	local st = self:GetStats()
	self.Statuses:Tick(dt, st, function(mob, statusName, dmg, sourceId, _stacks)
		self.Resolver:DealDamage({
			SourceId = sourceId,
			Target = mob,
			BaseDamage = dmg,
			IsProc = true,
			IsDoT = true,
			DoTStatus = statusName,
			ChainDepth = 1,
		}, st)
	end)
end

function CombatRunContext.Reset(self: RunContext)
	self.Bus:ResetAll()
	self.Statuses:ResetAll()
	self.Synergies:Reset()
	self.ProjPool:ReleaseAll()
	table.clear(self.Visuals)
	self.Clock = 0
end

return CombatRunContext
