--!strict
--!optimize 2
-- AshBehaviors.luau
-- Stage 2 (Batch A — School 2: Ash):
--   4) w_cinder_censer    -> a_cathedral_pyre
--   5) w_sepulcher_pillar -> a_ruinous_circle
--   6) w_eclipse_eye      -> a_black_sun
-- All projectiles/furrows/pillars/singularities use ObjectPool + SpatialGrid (zero hot-loop allocs).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))

local AshBehaviors = {}

local function releaseList(list: { any }?, pool: any)
	if not list then return end
	for i = #list, 1, -1 do
		pool:Release(list[i])
		list[i] = nil
	end
end

local function pointInTriangle2D(px: number, pz: number, ax: number, az: number, bx: number, bz: number, cx: number, cz: number): boolean
	local d1 = (px - bx) * (az - bz) - (ax - bx) * (pz - bz)
	local d2 = (px - cx) * (bz - cz) - (bx - cx) * (pz - cz)
	local d3 = (px - ax) * (cz - az) - (cx - ax) * (pz - az)
	local hasNeg = (d1 < 0) or (d2 < 0) or (d3 < 0)
	local hasPos = (d1 > 0) or (d2 > 0) or (d3 > 0)
	return not (hasNeg and hasPos)
end

-- ============================================================================
-- 4A. w_cinder_censer — Кадило Пепла (Cinder Censer)
-- Parabolic fiery orbs piercing 3->8 enemies and inflicting 2 Burn stacks.
-- ============================================================================
AshBehaviors.w_cinder_censer = {
	Id = "w_cinder_censer",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.cdTimer = 0.05
		state.orbs = {}
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_cinder_censer
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()

		-- Launch parabolic censer spheres
		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.28, lvlData.cd * st.CooldownMultiplier)
			local count = math.max(1, lvlData.amount + st.BonusProjectiles)
			local heroPos = runCtx:GetHeroPos()
			local aim = runCtx:GetHeroAimDir()
			local baseAng = math.atan2(aim.Z, aim.X)
			local spd = lvlData.speed * st.ProjectileSpeedMult

			for i = 1, count do
				local spread = (i - (count + 1) * 0.5) * 0.28
				local ang = baseAng + spread
				local orb = runCtx.ProjPool:Acquire()
				orb.x = heroPos.X
				orb.z = heroPos.Z
				orb.vx = math.cos(ang) * spd
				orb.vz = math.sin(ang) * spd
				-- Parabolic perpendicular curve acceleration
				orb.ax = -math.sin(ang) * 14 * (if i % 2 == 0 then 1 else -1)
				orb.az = math.cos(ang) * 14 * (if i % 2 == 0 then 1 else -1)
				orb.age = 0
				orb.life = lvlData.duration * st.DurationMultiplier
				orb.pierce = lvlData.pierce + st.PierceBonus
				orb.radius = 2.8 * lvlData.area * st.AreaMultiplier
				orb.dmg = lvlData.dmg
				orb.kb = lvlData.knockback
				orb.hitSet = orb.hitSet or {}
				table.clear(orb.hitSet)
				state.orbs[#state.orbs + 1] = orb
			end
			runCtx:PlaySfx("spellcast")
		end

		-- Step pooled orbs
		local orbs = state.orbs
		for i = #orbs, 1, -1 do
			local o = orbs[i]
			o.age += dt
			o.vx += o.ax * dt
			o.vz += o.az * dt
			o.x += o.vx * dt
			o.z += o.vz * dt

			if o.age >= o.life or o.pierce <= 0 then
				runCtx.ProjPool:Release(o)
				table.remove(orbs, i)
			else
				runCtx:PushVisual("w_cinder_censer", "censer_orb", o.x, o.z, o.radius, math.atan2(o.vz, o.vx), "#F28C38")
				local hits = runCtx.Grid:QueryRadius(Vector3.new(o.x, 0, o.z), o.radius, runCtx.QueryBuf)
				for h = 1, #hits do
					local m = hits[h]
					local key = m.uid or m
					if not o.hitSet[key] then
						o.hitSet[key] = true
						runCtx:DealDamage({
							SourceId = "w_cinder_censer",
							Target = m,
							BaseDamage = o.dmg,
							Schools = { "Ash" },
							HitPos = Vector3.new(m.x, 0, m.z),
							Knockback = o.kb,
							KnockbackDir = Vector3.new(o.vx, 0, o.vz),
							StatusToApply = { { Status = "Burn", Stacks = 2 } },
						})
						o.pierce -= 1
						if o.pierce <= 0 then break end
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.orbs, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 4B. a_cathedral_pyre — Костёр Собора (Cathedral Pyre — Ascended)
-- Infinite pierce; every pierced enemy explodes (0.10s ICD); every 0.15s leaves
-- a 3.0s burning fire furrow on the ground applying Burn!
-- ============================================================================
AshBehaviors.a_cathedral_pyre = {
	Id = "a_cathedral_pyre",
	OnEquip = function(state: any, _runCtx: any)
		state.cdTimer = 0.05
		state.lastBlastClock = -10
		state.orbs = {}
		state.furrows = {}
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_cathedral_pyre
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.24, def.cd * st.CooldownMultiplier)
			local count = math.max(1, def.amount + st.BonusProjectiles)
			local heroPos = runCtx:GetHeroPos()
			local aim = runCtx:GetHeroAimDir()
			local baseAng = math.atan2(aim.Z, aim.X)
			local spd = def.speed * st.ProjectileSpeedMult

			for i = 1, count do
				local ang = baseAng + (i - (count + 1) * 0.5) * 0.34
				local orb = runCtx.ProjPool:Acquire()
				orb.x = heroPos.X
				orb.z = heroPos.Z
				orb.vx = math.cos(ang) * spd
				orb.vz = math.sin(ang) * spd
				orb.age = 0
				orb.life = 2.2 * st.DurationMultiplier
				orb.trailAccum = 0
				orb.radius = 3.6 * st.AreaMultiplier
				orb.hitSet = orb.hitSet or {}
				table.clear(orb.hitSet)
				state.orbs[#state.orbs + 1] = orb
			end
			runCtx:PlaySfx("spellcast")
		end

		-- Step orbs & spawn 3.0s fire furrows every 0.15s
		local orbs = state.orbs
		for i = #orbs, 1, -1 do
			local o = orbs[i]
			o.age += dt
			o.x += o.vx * dt
			o.z += o.vz * dt
			o.trailAccum += dt

			if o.trailAccum >= 0.15 and #state.furrows < 48 then
				o.trailAccum -= 0.15
				local f = runCtx.ProjPool:Acquire()
				f.x = o.x
				f.z = o.z
				f.age = 0
				f.life = 3.0 * st.DurationMultiplier
				f.tickTimer = 0.05
				f.radius = 4.6 * st.AreaMultiplier
				state.furrows[#state.furrows + 1] = f
			end

			if o.age >= o.life then
				runCtx.ProjPool:Release(o)
				table.remove(orbs, i)
			else
				runCtx:PushVisual("a_cathedral_pyre", "censer_orb", o.x, o.z, o.radius, math.atan2(o.vz, o.vx), "#FF7B29")
				local hits = runCtx.Grid:QueryRadius(Vector3.new(o.x, 0, o.z), o.radius, runCtx.QueryBuf)
				for h = 1, #hits do
					local m = hits[h]
					local key = m.uid or m
					if not o.hitSet[key] then
						o.hitSet[key] = true
						runCtx:DealDamage({
							SourceId = "a_cathedral_pyre",
							Target = m,
							BaseDamage = def.dmg,
							Schools = { "Ash" },
							HitPos = Vector3.new(m.x, 0, m.z),
							Knockback = def.knockback,
							KnockbackDir = Vector3.new(o.vx, 0, o.vz),
							StatusToApply = { { Status = "Burn", Stacks = 2 } },
						})
						-- Mini fire explosion on pierced enemy (0.10s ICD)
						if (runCtx.Clock - state.lastBlastClock) >= 0.10 then
							state.lastBlastClock = runCtx.Clock
							runCtx:EmitBurst(m.x, m.z, "#FF7B29", 5)
							local blastHits = runCtx.Grid:QueryRadius(Vector3.new(m.x, 0, m.z), 7.5 * st.AreaMultiplier, runCtx.AuxQueryBuf)
							for b = 1, #blastHits do
								runCtx:DealDamage({
									SourceId = "a_cathedral_pyre",
									Target = blastHits[b],
									BaseDamage = math.floor(def.dmg * 0.45),
									Schools = { "Ash" },
									IsProc = true,
									ChainDepth = 1,
									StatusToApply = { { Status = "Burn", Stacks = 1 } },
								})
							end
						end
					end
				end
			end
		end

		-- Step 3.0s burning fire furrows
		local furrows = state.furrows
		for i = #furrows, 1, -1 do
			local f = furrows[i]
			f.age += dt
			if f.age >= f.life then
				runCtx.ProjPool:Release(f)
				table.remove(furrows, i)
			else
				runCtx:PushVisual("a_cathedral_pyre", "fire_furrow", f.x, f.z, f.radius, 0, "#FF7B29")
				f.tickTimer -= dt * (st.DoTTickRateMult or 1.0)
				if f.tickTimer <= 0 then
					f.tickTimer = 0.35
					local hits = runCtx.Grid:QueryRadius(Vector3.new(f.x, 0, f.z), f.radius, runCtx.QueryBuf)
					for h = 1, #hits do
						runCtx:DealDamage({
							SourceId = "a_cathedral_pyre",
							Target = hits[h],
							BaseDamage = math.floor(def.dmg * 0.30),
							Schools = { "Ash" },
							IsProc = true,
							ChainDepth = 1,
							StatusToApply = { { Status = "Burn", Stacks = 1 } },
						})
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.orbs, runCtx.ProjPool)
		releaseList(state.furrows, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 5A. w_sepulcher_pillar — Погребальный Столп (Sepulcher Pillar)
-- Max pillars 1->3 (+ExtraSummons), life 8->12s, fires at nearest foes & connects
-- pairs within <= 32 studs via QuerySegment fire beams (0.30s tick).
-- ============================================================================
AshBehaviors.w_sepulcher_pillar = {
	Id = "w_sepulcher_pillar",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.deployTimer = 0.05
		state.beamTickTimer = 0.30
		state.pillars = {}
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_sepulcher_pillar
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()
		local maxPillars = lvlData.amount + (st.ExtraSummons or 0)
		local beamDmg = math.floor(16 + (lv - 1) * 5.2)
		local summonMult = st.SummonDamageMult or 1.0
		local durMult = (st.SummonDurationMult or 1.0) * st.DurationMultiplier

		-- Deploy new stone brazier pillar near hero
		state.deployTimer -= dt
		if state.deployTimer <= 0 then
			state.deployTimer = math.max(0.6, lvlData.cd * st.CooldownMultiplier)
			if #state.pillars >= maxPillars then
				runCtx.ProjPool:Release(state.pillars[1])
				table.remove(state.pillars, 1)
			end
			local heroPos = runCtx:GetHeroPos()
			local ang = (#state.pillars * 2.1) + runCtx.Clock * 0.4
			local p = runCtx.ProjPool:Acquire()
			p.x = heroPos.X + math.cos(ang) * 10
			p.z = heroPos.Z + math.sin(ang) * 10
			p.age = 0
			p.life = lvlData.duration * durMult
			p.fireTimer = 0.15
			state.pillars[#state.pillars + 1] = p
			runCtx:EmitBurst(p.x, p.z, "#F28C38", 5)
			runCtx:PlaySfx("spellcast")
		end

		local pillars = state.pillars
		for i = #pillars, 1, -1 do
			local p = pillars[i]
			p.age += dt
			if p.age >= p.life then
				runCtx.ProjPool:Release(p)
				table.remove(pillars, i)
			else
				runCtx:PushVisual("w_sepulcher_pillar", "sepulcher_pillar", p.x, p.z, 3.2, 0, "#F28C38")
				p.fireTimer -= dt
				if p.fireTimer <= 0 then
					p.fireTimer = math.max(0.25, 0.75 * st.CooldownMultiplier)
					local target = runCtx.Grid:QueryNearest(Vector3.new(p.x, 0, p.z), 32)
					if target then
						runCtx:DealDamage({
							SourceId = "w_sepulcher_pillar",
							Target = target,
							BaseDamage = lvlData.dmg * summonMult,
							Schools = { "Ash", "Crypt" },
							HitPos = Vector3.new(target.x, 0, target.z),
							CanCritOverride = if st.SummonsInheritCrit then nil else false,
							StatusToApply = { { Status = "Burn", Stacks = 1 } },
						})
					end
				end
			end
		end

		-- Connecting fire beams between pairs within <= 32 studs (QuerySegment!)
		state.beamTickTimer -= dt * (st.DoTTickRateMult or 1.0)
		local doBeamTick = (state.beamTickTimer <= 0)
		if doBeamTick then state.beamTickTimer = 0.30 end

		local linkRange2 = 32 * 32
		for i = 1, #pillars do
			local a = pillars[i]
			for j = i + 1, #pillars do
				local b = pillars[j]
				local dx, dz = b.x - a.x, b.z - a.z
				if dx * dx + dz * dz <= linkRange2 then
					runCtx:PushVisual("w_sepulcher_pillar", "pillar_beam", (a.x + b.x) * 0.5, (a.z + b.z) * 0.5, math.sqrt(dx * dx + dz * dz) * 0.5, math.atan2(dz, dx), "#F28C38", b.x, b.z)
					if doBeamTick then
						local hits = runCtx.Grid:QuerySegment(Vector3.new(a.x, 0, a.z), Vector3.new(b.x, 0, b.z), 3.4 * st.AreaMultiplier, runCtx.QueryBuf)
						for h = 1, #hits do
							runCtx:DealDamage({
								SourceId = "w_sepulcher_pillar",
								Target = hits[h],
								BaseDamage = beamDmg * summonMult,
								Schools = { "Ash", "Crypt" },
								IsProc = true,
								ChainDepth = 1,
								CanCritOverride = if st.SummonsInheritCrit then nil else false,
								StatusToApply = { { Status = "Burn", Stacks = 1 } },
							})
						end
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.pillars, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 5B. a_ruinous_circle — Круг Погибели (Ruinous Circle — Ascended)
-- When 3 pillars exist, fills the triangle with a blazing barrier (×2.2 tick dmg, Burn)
-- AND destroys all enemy projectiles inside/crossing the triangle!
-- ============================================================================
AshBehaviors.a_ruinous_circle = {
	Id = "a_ruinous_circle",
	OnEquip = function(state: any, _runCtx: any)
		state.deployTimer = 0.05
		state.tickTimer = 0.25
		state.pillars = {}
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_ruinous_circle
		local st = runCtx:GetStats()
		local maxPillars = 3 + (st.ExtraSummons or 0)
		local summonMult = st.SummonDamageMult or 1.0
		local durMult = (st.SummonDurationMult or 1.0) * st.DurationMultiplier

		state.deployTimer -= dt
		if state.deployTimer <= 0 then
			state.deployTimer = math.max(0.5, def.cd * st.CooldownMultiplier)
			if #state.pillars >= maxPillars then
				runCtx.ProjPool:Release(state.pillars[1])
				table.remove(state.pillars, 1)
			end
			local heroPos = runCtx:GetHeroPos()
			local ang = (#state.pillars * (math.pi * 2 / 3)) + runCtx.Clock * 0.25
			local p = runCtx.ProjPool:Acquire()
			p.x = heroPos.X + math.cos(ang) * 13
			p.z = heroPos.Z + math.sin(ang) * 13
			p.age = 0
			p.life = def.duration * durMult
			p.fireTimer = 0.15
			state.pillars[#state.pillars + 1] = p
			runCtx:EmitBurst(p.x, p.z, "#FF9933", 6)
		end

		local pillars = state.pillars
		for i = #pillars, 1, -1 do
			local p = pillars[i]
			p.age += dt
			if p.age >= p.life then
				runCtx.ProjPool:Release(p)
				table.remove(pillars, i)
			else
				runCtx:PushVisual("a_ruinous_circle", "sepulcher_pillar", p.x, p.z, 3.8, 0, "#FF9933")
			end
		end

		-- Blazing triangle barrier when >= 3 pillars are active
		if #pillars >= 3 then
			local p1, p2, p3 = pillars[1], pillars[2], pillars[3]
			local cx = (p1.x + p2.x + p3.x) / 3
			local cz = (p1.z + p2.z + p3.z) / 3
			local r1 = math.sqrt((p1.x - cx) ^ 2 + (p1.z - cz) ^ 2)
			local r2 = math.sqrt((p2.x - cx) ^ 2 + (p2.z - cz) ^ 2)
			local r3 = math.sqrt((p3.x - cx) ^ 2 + (p3.z - cz) ^ 2)
			local boundR = math.max(r1, r2, r3) + 2.5

			runCtx:PushVisual("a_ruinous_circle", "fire_furrow", cx, cz, boundR, 0, "#FF9933")
			-- Destroy enemy projectiles crossing/entering the blazing triangle!
			runCtx:DestroyEnemyProjectilesInTriangle(p1.x, p1.z, p2.x, p2.z, p3.x, p3.z)

			state.tickTimer -= dt * (st.DoTTickRateMult or 1.0)
			if state.tickTimer <= 0 then
				state.tickTimer = 0.25
				local cands = runCtx.Grid:QueryRadius(Vector3.new(cx, 0, cz), boundR, runCtx.QueryBuf)
				local barrierDmg = math.floor(42 * 2.2 * summonMult)
				for h = 1, #cands do
					local m = cands[h]
					if pointInTriangle2D(m.x, m.z, p1.x, p1.z, p2.x, p2.z, p3.x, p3.z) then
						runCtx:DealDamage({
							SourceId = "a_ruinous_circle",
							Target = m,
							BaseDamage = barrierDmg,
							Schools = { "Ash", "Crypt" },
							HitPos = Vector3.new(m.x, 0, m.z),
							CanCritOverride = if st.SummonsInheritCrit then nil else false,
							StatusToApply = { { Status = "Burn", Stacks = 2 } },
						})
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.pillars, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 6A. w_eclipse_eye — Око Затмения (Eclipse Eye — Mythic)
-- Spawns at QueryDensestCluster; pulls regular mobs inward 2.5s (bosses ignore pull
-- but take full tick dmg), then collapses in a massive crimson-white blast (120->290).
-- ============================================================================
AshBehaviors.w_eclipse_eye = {
	Id = "w_eclipse_eye",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.cdTimer = 0.15
		state.eyes = {}
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_eclipse_eye
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()

		local pullRadius = (20 + (lv - 1) * 2.67) * st.AreaMultiplier
		local collapseRadius = (16 + (lv - 1) * 2.0) * st.AreaMultiplier
		local tickDmg = math.floor(18 + (lv - 1) * 8.67)
		local collapseDmg = lvlData.dmg

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.8, lvlData.cd * st.CooldownMultiplier)
			local heroPos = runCtx:GetHeroPos()
			local clusterPos, cnt = runCtx.Grid:QueryDensestCluster(heroPos, 46, 16)
			local sx, sz = clusterPos.X, clusterPos.Z
			if cnt == 0 then
				local aim = runCtx:GetHeroAimDir()
				sx, sz = heroPos.X + aim.X * 18, heroPos.Z + aim.Z * 18
			end
			local eye = runCtx.ProjPool:Acquire()
			eye.x = sx
			eye.z = sz
			eye.age = 0
			eye.life = 2.5
			eye.tickTimer = 0.05
			state.eyes[#state.eyes + 1] = eye
			runCtx:PlaySfx("spellcast")
		end

		local eyes = state.eyes
		for i = #eyes, 1, -1 do
			local e = eyes[i]
			e.age += dt
			if e.age >= e.life then
				-- Final collapse detonation!
				runCtx:EmitBurst(e.x, e.z, "#FF3B5C", 12)
				runCtx:PlaySfx("explosion")
				local hits = runCtx.Grid:QueryRadius(Vector3.new(e.x, 0, e.z), collapseRadius, runCtx.QueryBuf)
				for h = 1, #hits do
					local m = hits[h]
					runCtx:DealDamage({
						SourceId = "w_eclipse_eye",
						Target = m,
						BaseDamage = collapseDmg,
						Schools = { "Ash", "Doom" },
						HitPos = Vector3.new(m.x, 0, m.z),
						Knockback = lvlData.knockback,
						KnockbackDir = Vector3.new(m.x - e.x, 0, m.z - e.z),
						StatusToApply = { { Status = "Burn", Stacks = 2 } },
					})
				end
				runCtx.ProjPool:Release(e)
				table.remove(eyes, i)
			else
				runCtx:PushVisual("w_eclipse_eye", "eclipse_eye", e.x, e.z, pullRadius * 0.45, e.age * 3, "#FF3B5C")
				-- Gentle inward vortex pull for non-boss mobs
				local near = runCtx.Grid:QueryRadius(Vector3.new(e.x, 0, e.z), pullRadius, runCtx.QueryBuf)
				for h = 1, #near do
					local m = near[h]
					if not m.isBoss and not m.IsBoss and m.flags ~= 2 then
						local dx, dz = e.x - m.x, e.z - m.z
						local dist = math.sqrt(dx * dx + dz * dz)
						if dist > 1.5 then
							local pullStep = math.min(dist - 1.0, 14 * dt)
							m.x += (dx / dist) * pullStep
							m.z += (dz / dist) * pullStep
						end
					end
				end

				e.tickTimer -= dt * (st.DoTTickRateMult or 1.0)
				if e.tickTimer <= 0 then
					e.tickTimer = 0.35
					for h = 1, #near do
						runCtx:DealDamage({
							SourceId = "w_eclipse_eye",
							Target = near[h],
							BaseDamage = tickDmg,
							Schools = { "Ash", "Doom" },
							HitPos = Vector3.new(near[h].x, 0, near[h].z),
						})
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.eyes, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 6B. a_black_sun — Чёрное Солнце (Black Sun — Ascended)
-- Twin eclipsed suns permanently orbit each other drifting with the hero, absorbing
-- enemy projectiles, pulling regular crowds, and firing a collapse blast every 3.0s!
-- ============================================================================
AshBehaviors.a_black_sun = {
	Id = "a_black_sun",
	OnEquip = function(state: any, _runCtx: any)
		state.angle = 0
		state.tickTimer = 0.15
		state.collapseTimer = 3.0
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_black_sun
		local st = runCtx:GetStats()
		local heroPos = runCtx:GetHeroPos()
		state.angle += dt * 2.2
		local orbitR = 13.5 * st.AreaMultiplier
		local pullR = 18 * st.AreaMultiplier

		local sx1 = heroPos.X + math.cos(state.angle) * orbitR
		local sz1 = heroPos.Z + math.sin(state.angle) * orbitR
		local sx2 = heroPos.X - math.cos(state.angle) * orbitR
		local sz2 = heroPos.Z - math.sin(state.angle) * orbitR

		local suns = { { x = sx1, z = sz1 }, { x = sx2, z = sz2 } }
		state.tickTimer -= dt * (st.DoTTickRateMult or 1.0)
		local doTick = (state.tickTimer <= 0)
		if doTick then state.tickTimer = 0.30 end

		state.collapseTimer -= dt
		local doCollapse = (state.collapseTimer <= 0)
		if doCollapse then
			state.collapseTimer = math.max(0.8, def.cd * st.CooldownMultiplier)
			runCtx:PlaySfx("explosion")
		end

		for sIdx = 1, 2 do
			local s = suns[sIdx]
			runCtx:PushVisual("a_black_sun", "black_sun", s.x, s.z, 6.2 * st.AreaMultiplier, state.angle, "#FF2052")
			-- Absorb enemy projectiles
			runCtx:DestroyEnemyProjectilesInRadius(s.x, s.z, 8.0 * st.AreaMultiplier)

			local near = runCtx.Grid:QueryRadius(Vector3.new(s.x, 0, s.z), pullR, runCtx.QueryBuf)
			for h = 1, #near do
				local m = near[h]
				if not m.isBoss and not m.IsBoss and m.flags ~= 2 then
					local dx, dz = s.x - m.x, s.z - m.z
					local d = math.sqrt(dx * dx + dz * dz)
					if d > 1.5 then
						local pullStep = math.min(d - 1.0, 16 * dt)
						m.x += (dx / d) * pullStep
						m.z += (dz / d) * pullStep
					end
				end
				if doTick then
					runCtx:DealDamage({
						SourceId = "a_black_sun",
						Target = m,
						BaseDamage = 64,
						Schools = { "Ash", "Doom" },
						HitPos = Vector3.new(m.x, 0, m.z),
					})
				end
			end

			if doCollapse then
				runCtx:EmitBurst(s.x, s.z, "#FF2052", 12)
				local blastHits = runCtx.Grid:QueryRadius(Vector3.new(s.x, 0, s.z), 20 * st.AreaMultiplier, runCtx.AuxQueryBuf)
				for h = 1, #blastHits do
					local m = blastHits[h]
					runCtx:DealDamage({
						SourceId = "a_black_sun",
						Target = m,
						BaseDamage = def.dmg,
						Schools = { "Ash", "Doom" },
						HitPos = Vector3.new(m.x, 0, m.z),
						Knockback = def.knockback,
						KnockbackDir = Vector3.new(m.x - s.x, 0, m.z - s.z),
						StatusToApply = { { Status = "Burn", Stacks = 3 } },
					})
				end
			end
		end
	end,
	OnUnequip = function(_state: any, _runCtx: any) end,
}

return AshBehaviors
