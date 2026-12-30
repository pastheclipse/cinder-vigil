--!strict
--!optimize 2
-- FrostBehaviors.luau
-- Stage 3 (Batch B — School 3: Frost):
--   7) w_frost_crown          -> a_blizzard_oblivion
--   8) w_rime_shard           -> a_glacial_shroud
--   9) w_crystalline_pendulum -> a_northern_verdict
-- Zero linear mob scans (SpatialGrid only), pooled entities, clean OnUnequip.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")

local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local CombatEventBus = require(Systems:WaitForChild("CombatEventBus"))

local FrostBehaviors = {}

local function releaseList(list: { any }?, pool: any)
	if not list then return end
	for i = #list, 1, -1 do
		pool:Release(list[i])
		list[i] = nil
	end
end

-- ============================================================================
-- 7A. w_frost_crown — Морозный Венец (Frost Crown)
-- Drops 1->4 glacial shards (20->56 impact dmg) leaving 3.5s frost pools (8->22 tick, Chill).
-- ============================================================================
FrostBehaviors.w_frost_crown = {
	Id = "w_frost_crown",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.cdTimer = 0.05
		state.pools = {}
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_frost_crown
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()
		local poolTickDmg = math.floor(8 + (lv - 1) * 2.0)

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.35, lvlData.cd * st.CooldownMultiplier)
			local count = math.max(1, lvlData.amount + st.BonusProjectiles)
			local heroPos = runCtx:GetHeroPos()
			local cands = runCtx.Grid:QueryRadius(heroPos, 38, runCtx.AuxQueryBuf)
			local dropRadius = 6.2 * lvlData.area * st.AreaMultiplier

			for i = 1, count do
				local tx, tz: number, number
				if #cands > 0 then
					local pick = cands[((i - 1) % #cands) + 1]
					tx, tz = pick.x, pick.z
				else
					local ang = (math.pi * 2 / count) * (i - 1) + runCtx.Clock
					tx = heroPos.X + math.cos(ang) * 14
					tz = heroPos.Z + math.sin(ang) * 14
				end

				-- Vertical glacial impact blast
				runCtx:EmitBurst(tx, tz, "#56C2E6", 6)
				local hits = runCtx.Grid:QueryRadius(Vector3.new(tx, 0, tz), dropRadius, runCtx.QueryBuf)
				for h = 1, #hits do
					runCtx:DealDamage({
						SourceId = "w_frost_crown",
						Target = hits[h],
						BaseDamage = lvlData.dmg,
						Schools = { "Frost", "Iron" },
						HitPos = Vector3.new(hits[h].x, 0, hits[h].z),
						Knockback = lvlData.knockback,
						KnockbackDir = Vector3.new(hits[h].x - tx, 0, hits[h].z - tz),
						StatusToApply = { { Status = "Chill", Stacks = 1 } },
					})
				end

				-- Spawn pooled 3.5s frost pool
				if #state.pools < 24 then
					local p = runCtx.ProjPool:Acquire()
					p.x = tx
					p.z = tz
					p.radius = dropRadius
					p.age = 0
					p.life = 3.5 * st.DurationMultiplier
					p.tickTimer = 0.35
					state.pools[#state.pools + 1] = p
				end
			end
			runCtx:PlaySfx("spellcast")
		end

		local pools = state.pools
		for i = #pools, 1, -1 do
			local p = pools[i]
			p.age += dt
			if p.age >= p.life then
				runCtx.ProjPool:Release(p)
				table.remove(pools, i)
			else
				runCtx:PushVisual("w_frost_crown", "frost_pool", p.x, p.z, p.radius, 0, "#56C2E6")
				p.tickTimer -= dt * (st.DoTTickRateMult or 1.0)
				if p.tickTimer <= 0 then
					p.tickTimer = 0.40
					local hits = runCtx.Grid:QueryRadius(Vector3.new(p.x, 0, p.z), p.radius, runCtx.QueryBuf)
					for h = 1, #hits do
						runCtx:DealDamage({
							SourceId = "w_frost_crown",
							Target = hits[h],
							BaseDamage = poolTickDmg,
							Schools = { "Frost", "Iron" },
							IsProc = true,
							ChainDepth = 1,
							StatusToApply = { { Status = "Chill", Stacks = 1 } },
						})
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.pools, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 7B. a_blizzard_oblivion — Вьюга Забвения (Blizzard of Oblivion — Ascended)
-- Continuous 22-stud blizzard around hero: every 0.4s deals damage + 1 Chill;
-- enemies closer than 10 studs receive 2 stacks Chill immediately!
-- ============================================================================
FrostBehaviors.a_blizzard_oblivion = {
	Id = "a_blizzard_oblivion",
	OnEquip = function(state: any, _runCtx: any)
		state.tickTimer = 0.05
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_blizzard_oblivion
		local st = runCtx:GetStats()
		local heroPos = runCtx:GetHeroPos()
		local outerR = 22 * st.AreaMultiplier
		local innerR = 10 * st.AreaMultiplier
		local innerR2 = innerR * innerR

		runCtx:PushVisual("a_blizzard_oblivion", "frost_pool", heroPos.X, heroPos.Z, outerR, runCtx.Clock * 1.4, "#7CE0FF")

		state.tickTimer -= dt * (st.DoTTickRateMult or 1.0)
		if state.tickTimer > 0 then return end
		state.tickTimer = math.max(0.15, 0.40 * st.CooldownMultiplier)

		local hits = runCtx.Grid:QueryRadius(heroPos, outerR, runCtx.QueryBuf)
		for i = 1, #hits do
			local m = hits[i]
			local dx, dz = m.x - heroPos.X, m.z - heroPos.Z
			local chillStacks = if (dx * dx + dz * dz) <= innerR2 then 2 else 1
			runCtx:DealDamage({
				SourceId = "a_blizzard_oblivion",
				Target = m,
				BaseDamage = def.dmg,
				Schools = { "Frost", "Iron" },
				HitPos = Vector3.new(m.x, 0, m.z),
				Knockback = def.knockback,
				KnockbackDir = Vector3.new(dx, 0, dz),
				StatusToApply = { { Status = "Chill", Stacks = chillStacks } },
			})
		end
	end,
	OnUnequip = function(_state: any, _runCtx: any) end,
}

-- ============================================================================
-- 8A. w_rime_shard — Осколок Инея (Rime Shard)
-- Rotating fan of 3->8 crystal needles (+45 deg clockwise every volley), 1->3 pierce, 1 Chill.
-- ============================================================================
local function spawnIceNeedle(runCtx: any, list: { any }, weaponId: string, x: number, z: number, ang: number, speed: number, dmg: number, pierce: number, life: number, chillStacks: number, isProc: boolean, chainDepth: number)
	local p = runCtx.ProjPool:Acquire()
	p.weaponId = weaponId
	p.x = x
	p.z = z
	p.vx = math.cos(ang) * speed
	p.vz = math.sin(ang) * speed
	p.ang = ang
	p.age = 0
	p.life = life
	p.dmg = dmg
	p.pierce = pierce
	p.chillStacks = chillStacks
	p.isProc = isProc
	p.chainDepth = chainDepth
	p.hitSet = p.hitSet or {}
	table.clear(p.hitSet)
	list[#list + 1] = p
end

local function stepIceNeedles(list: { any }, dt: number, runCtx: any, colorHex: string)
	local st = runCtx:GetStats()
	local r = 2.1 * st.AreaMultiplier
	for i = #list, 1, -1 do
		local p = list[i]
		p.age += dt
		p.x += p.vx * dt
		p.z += p.vz * dt
		if p.age >= p.life or p.pierce <= 0 then
			runCtx.ProjPool:Release(p)
			table.remove(list, i)
		else
			runCtx:PushVisual(p.weaponId, "rime_shard", p.x, p.z, r, p.ang, colorHex)
			local hits = runCtx.Grid:QueryRadius(Vector3.new(p.x, 0, p.z), r, runCtx.QueryBuf)
			for h = 1, #hits do
				local m = hits[h]
				local k = m.uid or m
				if not p.hitSet[k] then
					p.hitSet[k] = true
					runCtx:DealDamage({
						SourceId = p.weaponId,
						Target = m,
						BaseDamage = p.dmg,
						Schools = { "Frost" },
						HitPos = Vector3.new(m.x, 0, m.z),
						IsProc = p.isProc,
						ChainDepth = p.chainDepth,
						Knockback = 3.0,
						KnockbackDir = Vector3.new(p.vx, 0, p.vz),
						StatusToApply = { { Status = "Chill", Stacks = p.chillStacks } },
					})
					p.pierce -= 1
					if p.pierce <= 0 then break end
				end
			end
		end
	end
end

FrostBehaviors.w_rime_shard = {
	Id = "w_rime_shard",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.cdTimer = 0.05
		state.fanAngle = 0
		state.needles = {}
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_rime_shard
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.22, lvlData.cd * st.CooldownMultiplier)
			local count = math.max(3, lvlData.amount + st.BonusProjectiles)
			local heroPos = runCtx:GetHeroPos()
			local spd = lvlData.speed * st.ProjectileSpeedMult
			local life = lvlData.duration * st.DurationMultiplier
			local pierce = lvlData.pierce + st.PierceBonus
			local arcSpan = math.rad(65)

			for i = 1, count do
				local frac = if count > 1 then ((i - 1) / (count - 1) - 0.5) else 0
				local ang = state.fanAngle + frac * arcSpan
				spawnIceNeedle(runCtx, state.needles, "w_rime_shard", heroPos.X, heroPos.Z, ang, spd, lvlData.dmg, pierce, life, 1, false, 0)
			end
			-- Rotate +45 degrees clockwise every volley!
			state.fanAngle = (state.fanAngle + math.rad(45)) % (math.pi * 2)
			runCtx:PlaySfx("slash")
		end

		stepIceNeedles(state.needles, dt, runCtx, "#56C2E6")
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.needles, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 8B. a_glacial_shroud — Ледяной Саван (Glacial Shroud — Ascended)
-- Twin opposing fans; any Frozen enemy dying explodes into 6 piercing shards
-- (80% dmg, 2 stacks Chill, ICD 0.10s, ChainDepth <= 3)!
-- ============================================================================
FrostBehaviors.a_glacial_shroud = {
	Id = "a_glacial_shroud",
	OnEquip = function(state: any, runCtx: any)
		state.cdTimer = 0.05
		state.fanAngle = 0
		state.needles = {}
		state.subId = "a_glacial_shroud_shatter_" .. tostring(runCtx:AllocUid())

		runCtx.Bus:Subscribe("OnKill", state.subId, CombatEventBus.Priority.POST_EFFECT, 0.10, function(ctx)
			if not ctx.ActiveStatuses or (ctx.ActiveStatuses.Freeze or 0) <= 0 then return end
			if ctx.ChainDepth >= CombatEventBus.MAX_EVENT_DEPTH then return end
			local def = WeaponConfig.Evolutions.a_glacial_shroud
			local st = runCtx:GetStats()
			local pos = ctx.KillPos
			local shatterDmg = math.floor(def.dmg * 0.80)
			local spd = def.speed * st.ProjectileSpeedMult
			runCtx:EmitBurst(pos.X, pos.Z, "#6CE5FF", 7)
			for k = 1, 6 do
				if #state.needles >= 96 then break end
				local ang = (math.pi * 2 / 6) * (k - 1)
				spawnIceNeedle(runCtx, state.needles, "a_glacial_shroud", pos.X, pos.Z, ang, spd, shatterDmg, 3 + st.PierceBonus, 1.4, 2, true, ctx.ChainDepth + 1)
			end
		end)
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_glacial_shroud
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.20, def.cd * st.CooldownMultiplier)
			local count = math.max(4, def.amount + st.BonusProjectiles)
			local heroPos = runCtx:GetHeroPos()
			local spd = def.speed * st.ProjectileSpeedMult
			local life = def.duration * st.DurationMultiplier
			local pierce = def.pierce + st.PierceBonus
			local arcSpan = math.rad(70)

			-- Opposing twin sectors (angle & angle + pi)
			for side = 0, 1 do
				local baseAng = state.fanAngle + side * math.pi
				for i = 1, count do
					if #state.needles >= 96 then break end
					local frac = if count > 1 then ((i - 1) / (count - 1) - 0.5) else 0
					spawnIceNeedle(runCtx, state.needles, "a_glacial_shroud", heroPos.X, heroPos.Z, baseAng + frac * arcSpan, spd, def.dmg, pierce, life, 1, false, 0)
				end
			end
			state.fanAngle = (state.fanAngle + math.rad(45)) % (math.pi * 2)
			runCtx:PlaySfx("slash")
		end

		stepIceNeedles(state.needles, dt, runCtx, "#6CE5FF")
	end,
	OnUnequip = function(state: any, runCtx: any)
		if state.subId then runCtx.Bus:Unsubscribe(state.subId); state.subId = nil end
		releaseList(state.needles, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 9A. w_crystalline_pendulum — Хрустальный Маятник (Crystalline Pendulum)
-- 140 deg glacial crescent (radius 20->28 st); x2.5 multiplier vs Chill/Freeze
-- without breaking Freeze!
-- ============================================================================
FrostBehaviors.w_crystalline_pendulum = {
	Id = "w_crystalline_pendulum",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.cdTimer = 0.05
		state.swingSign = 1
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		state.cdTimer -= dt
		if state.cdTimer > 0 then return end
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_crystalline_pendulum
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()
		state.cdTimer = math.max(0.32, lvlData.cd * st.CooldownMultiplier)

		local heroPos = runCtx:GetHeroPos()
		local dir = Vector3.new(0, 0, state.swingSign)
		state.swingSign = -state.swingSign
		local radius = (20 + (lv - 1) * 1.6) * st.AreaMultiplier
		local halfAngle = math.rad(70) -- 140 deg arc
		local ang = math.atan2(dir.Z, dir.X)

		runCtx:PushVisual("w_crystalline_pendulum", "ice_pendulum", heroPos.X + dir.X * (radius * 0.48), heroPos.Z + dir.Z * (radius * 0.48), radius * 0.78, ang, "#56C2E6")
		runCtx:PlaySfx("slash")

		local hits = runCtx.Grid:QueryArc(heroPos, dir, radius, halfAngle, runCtx.QueryBuf)
		for i = 1, #hits do
			local m = hits[i]
			local hasCold = runCtx.Statuses:HasStatus(m, "Chill") or runCtx.Statuses:HasStatus(m, "Freeze")
			local mult = if hasCold then 2.5 else 1.0
			runCtx:DealDamage({
				SourceId = "w_crystalline_pendulum",
				Target = m,
				BaseDamage = lvlData.dmg,
				BonusDamageMult = mult,
				Schools = { "Frost", "Dusk" },
				HitPos = Vector3.new(m.x, 0, m.z),
				Knockback = lvlData.knockback,
				KnockbackDir = dir,
			})
		end
	end,
	OnUnequip = function(_state: any, _runCtx: any) end,
}

-- ============================================================================
-- 9B. a_northern_verdict — Северный Приговор (Northern Verdict — Ascended)
-- Twin crossed pendulums above & below hero permanently shatter 40% of Elite/Boss armor
-- and leave 2.0s glacial spike arcs!
-- ============================================================================
FrostBehaviors.a_northern_verdict = {
	Id = "a_northern_verdict",
	OnEquip = function(state: any, _runCtx: any)
		state.cdTimer = 0.05
		state.spikes = {}
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_northern_verdict
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.28, def.cd * st.CooldownMultiplier)
			local heroPos = runCtx:GetHeroPos()
			local radius = 28 * st.AreaMultiplier
			local halfAngle = math.rad(75)
			local dirs = { Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) }

			for dIdx = 1, 2 do
				local dir = dirs[dIdx]
				local ang = math.atan2(dir.Z, dir.X)
				local sx = heroPos.X + dir.X * (radius * 0.48)
				local sz = heroPos.Z + dir.Z * (radius * 0.48)
				runCtx:PushVisual("a_northern_verdict", "ice_pendulum", sx, sz, radius * 0.85, ang, "#88ECFF")

				local hits = runCtx.Grid:QueryArc(heroPos, dir, radius, halfAngle, runCtx.QueryBuf)
				for i = 1, #hits do
					local m = hits[i]
					-- Permanently shatter 40% armor on Elites & Bosses
					local isHeavy = (m.isBoss == true) or (m.IsBoss == true) or (m.isElite == true) or (m.IsElite == true) or (m.flags == 1) or (m.flags == 2)
					if isHeavy and not m.northernVerdictShredded and (m.armor or 0) > 0 then
						m.northernVerdictShredded = true
						m.armor = math.floor(m.armor * 0.60)
					end
					local hasCold = runCtx.Statuses:HasStatus(m, "Chill") or runCtx.Statuses:HasStatus(m, "Freeze")
					runCtx:DealDamage({
						SourceId = "a_northern_verdict",
						Target = m,
						BaseDamage = def.dmg,
						BonusDamageMult = if hasCold then 2.5 else 1.0,
						Schools = { "Frost", "Dusk" },
						HitPos = Vector3.new(m.x, 0, m.z),
						Knockback = def.knockback,
						KnockbackDir = dir,
					})
				end

				-- Spawn 2.0s glacial spike zone along the arc
				if #state.spikes < 16 then
					local sp = runCtx.ProjPool:Acquire()
					sp.x = sx
					sp.z = sz
					sp.radius = 9.0 * st.AreaMultiplier
					sp.age = 0
					sp.life = 2.0 * st.DurationMultiplier
					sp.tickTimer = 0.35
					state.spikes[#state.spikes + 1] = sp
				end
			end
			runCtx:PlaySfx("slash")
		end

		-- Step 2.0s glacial spike arcs
		local spikes = state.spikes
		for i = #spikes, 1, -1 do
			local sp = spikes[i]
			sp.age += dt
			if sp.age >= sp.life then
				runCtx.ProjPool:Release(sp)
				table.remove(spikes, i)
			else
				runCtx:PushVisual("a_northern_verdict", "frost_pool", sp.x, sp.z, sp.radius, 0, "#88ECFF")
				sp.tickTimer -= dt * (st.DoTTickRateMult or 1.0)
				if sp.tickTimer <= 0 then
					sp.tickTimer = 0.40
					local hits = runCtx.Grid:QueryRadius(Vector3.new(sp.x, 0, sp.z), sp.radius, runCtx.QueryBuf)
					for h = 1, #hits do
						runCtx:DealDamage({
							SourceId = "a_northern_verdict",
							Target = hits[h],
							BaseDamage = math.floor(def.dmg * 0.32),
							Schools = { "Frost", "Dusk" },
							IsProc = true,
							ChainDepth = 1,
							StatusToApply = { { Status = "Chill", Stacks = 1 } },
						})
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.spikes, runCtx.ProjPool)
	end,
}

return FrostBehaviors
