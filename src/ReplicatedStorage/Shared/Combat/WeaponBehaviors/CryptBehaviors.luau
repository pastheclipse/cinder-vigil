--!strict
--!optimize 2
-- CryptBehaviors.luau
-- Stage 5 (Batch D — School 7: Crypt):
--   19) w_crypt_breviary -> a_codex_damned
--   20) w_ossuary_choir  -> a_crypt_vanguard
--   21) w_murder_crows   -> a_eclipse_flock
-- Autonomous summon AI, enemy projectile interception, pickup fetching & 60 FPS clone caps.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))

local CryptBehaviors = {}

local RANGED_MOB_IDS: { [string]: boolean } = { scholar = true, drone = true, cultist = true, seraph = true }

local function releaseList(list: { any }?, pool: any)
	if not list then return end
	for i = #list, 1, -1 do
		pool:Release(list[i])
		list[i] = nil
	end
end

-- ============================================================================
-- 19A. w_crypt_breviary — Требник Склепа (Crypt Breviary)
-- 1->5 tomes orbit at 12 studs, active 3.5->5.0s / pause 2.5->1.8s, destroys enemy shots!
-- ============================================================================
CryptBehaviors.w_crypt_breviary = {
	Id = "w_crypt_breviary",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.active = true
		state.phaseTimer = 3.5
		state.angle = 0
		state.hitCdMap = {}
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_crypt_breviary
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()

		state.phaseTimer -= dt
		if state.phaseTimer <= 0 then
			state.active = not state.active
			if state.active then
				state.phaseTimer = lvlData.duration * st.DurationMultiplier * (st.SummonDurationMult or 1.0)
				table.clear(state.hitCdMap)
				runCtx:PlaySfx("spellcast")
			else
				state.phaseTimer = math.max(0.35, lvlData.cd * st.CooldownMultiplier)
			end
		end
		if not state.active then return end

		local count = math.max(1, lvlData.amount + st.BonusProjectiles + (st.ExtraSummons or 0))
		local orbitR = 12 * st.AreaMultiplier
		local hitR = 2.8 * lvlData.area * st.AreaMultiplier
		local heroPos = runCtx:GetHeroPos()
		state.angle += lvlData.speed * st.ProjectileSpeedMult * dt

		local dmg = lvlData.dmg * (st.SummonDamageMult or 1.0)
		local canCrit: boolean? = if st.SummonsInheritCrit then nil else false

		for i = 1, count do
			local ang = state.angle + (math.pi * 2 / count) * (i - 1)
			local tx = heroPos.X + math.cos(ang) * orbitR
			local tz = heroPos.Z + math.sin(ang) * orbitR
			runCtx:PushVisual("w_crypt_breviary", "bible", tx, tz, hitR, ang, "#4CC9B0")
			-- Destroy minor enemy projectiles on contact!
			runCtx:DestroyEnemyProjectilesInRadius(tx, tz, hitR + 1.2)

			local hits = runCtx.Grid:QueryRadius(Vector3.new(tx, 0, tz), hitR, runCtx.QueryBuf)
			for h = 1, #hits do
				local m = hits[h]
				local k = m.uid or m
				if runCtx.Clock >= (state.hitCdMap[k] or 0) then
					state.hitCdMap[k] = runCtx.Clock + 0.35
					runCtx:DealDamage({
						SourceId = "w_crypt_breviary",
						Target = m,
						BaseDamage = dmg,
						Schools = { "Crypt", "Storm" },
						HitPos = Vector3.new(m.x, 0, m.z),
						CanCritOverride = canCrit,
						Knockback = lvlData.knockback,
						KnockbackDir = Vector3.new(m.x - heroPos.X, 0, m.z - heroPos.Z),
					})
				end
			end
		end
	end,
	OnUnequip = function(state: any, _runCtx: any)
		if state.hitCdMap then table.clear(state.hitCdMap) end
	end,
}

-- ============================================================================
-- 19B. a_codex_damned — Книга Проклятых (Codex of the Damned — Ascended)
-- 0s pause (perpetual rotation) at x1.8 speed + 2nd outer ring of burning pages
-- at radius 19 studs inflicting Burn!
-- ============================================================================
CryptBehaviors.a_codex_damned = {
	Id = "a_codex_damned",
	OnEquip = function(state: any, _runCtx: any)
		state.angleInner = 0
		state.angleOuter = 0
		state.hitCdInner = {}
		state.hitCdOuter = {}
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_codex_damned
		local st = runCtx:GetStats()
		local heroPos = runCtx:GetHeroPos()
		local count = math.max(5, def.amount + st.BonusProjectiles + (st.ExtraSummons or 0))
		local innerR = 12 * st.AreaMultiplier
		local outerR = 19 * st.AreaMultiplier
		local hitR = 3.2 * st.AreaMultiplier

		-- x1.8 rotation speed, perpetual 0s pause!
		local rotSpeed = 4.8 * 1.8 * st.ProjectileSpeedMult
		state.angleInner += rotSpeed * dt
		state.angleOuter -= rotSpeed * 0.72 * dt

		local dmg = def.dmg * (st.SummonDamageMult or 1.0)
		local canCrit: boolean? = if st.SummonsInheritCrit then nil else false

		for i = 1, count do
			-- Inner ring: golden-white tomes
			local angIn = state.angleInner + (math.pi * 2 / count) * (i - 1)
			local ix = heroPos.X + math.cos(angIn) * innerR
			local iz = heroPos.Z + math.sin(angIn) * innerR
			runCtx:PushVisual("a_codex_damned", "unholy_vespers", ix, iz, hitR, angIn, "#F5B942")
			runCtx:DestroyEnemyProjectilesInRadius(ix, iz, hitR + 1.2)
			local hitsIn = runCtx.Grid:QueryRadius(Vector3.new(ix, 0, iz), hitR, runCtx.QueryBuf)
			for h = 1, #hitsIn do
				local m = hitsIn[h]
				local k = m.uid or m
				if runCtx.Clock >= (state.hitCdInner[k] or 0) then
					state.hitCdInner[k] = runCtx.Clock + 0.28
					runCtx:DealDamage({
						SourceId = "a_codex_damned",
						Target = m,
						BaseDamage = dmg,
						Schools = { "Crypt", "Storm" },
						HitPos = Vector3.new(m.x, 0, m.z),
						CanCritOverride = canCrit,
						Knockback = def.knockback,
						KnockbackDir = Vector3.new(m.x - heroPos.X, 0, m.z - heroPos.Z),
					})
				end
			end

			-- Outer ring (radius 19 st): burning pages inflicting Burn!
			local angOut = state.angleOuter + (math.pi * 2 / count) * (i - 1)
			local ox = heroPos.X + math.cos(angOut) * outerR
			local oz = heroPos.Z + math.sin(angOut) * outerR
			runCtx:PushVisual("a_codex_damned", "burning_page", ox, oz, hitR * 0.92, angOut, "#FF7B29")
			runCtx:DestroyEnemyProjectilesInRadius(ox, oz, hitR + 1.0)
			local hitsOut = runCtx.Grid:QueryRadius(Vector3.new(ox, 0, oz), hitR, runCtx.AuxQueryBuf)
			for h = 1, #hitsOut do
				local m = hitsOut[h]
				local k = m.uid or m
				if runCtx.Clock >= (state.hitCdOuter[k] or 0) then
					state.hitCdOuter[k] = runCtx.Clock + 0.30
					runCtx:DealDamage({
						SourceId = "a_codex_damned",
						Target = m,
						BaseDamage = math.floor(dmg * 0.78),
						Schools = { "Crypt", "Ash" },
						HitPos = Vector3.new(m.x, 0, m.z),
						CanCritOverride = canCrit,
						Knockback = def.knockback * 0.8,
						KnockbackDir = Vector3.new(m.x - heroPos.X, 0, m.z - heroPos.Z),
						StatusToApply = { { Status = "Burn", Stacks = 1 } },
					})
				end
			end
		end
	end,
	OnUnequip = function(state: any, _runCtx: any)
		if state.hitCdInner then table.clear(state.hitCdInner) end
		if state.hitCdOuter then table.clear(state.hitCdOuter) end
	end,
}

-- ============================================================================
-- 20A. w_ossuary_choir — Костяной Хор (Ossuary Choir)
-- 2->5 skeletal halberdiers (HP 60->180, strike 20->52 every 0.9s, respawn 6.0s).
-- On death: explodes in bone shards for x2.5 damage!
-- ============================================================================
local function spawnGuard(runCtx: any, list: { any }, maxHp: number, angleIdx: number)
	local hp = runCtx:GetHeroPos()
	local ang = angleIdx * 1.4 + runCtx.Clock * 0.3
	local g = runCtx.ProjPool:Acquire()
	g.x = hp.X + math.cos(ang) * 7
	g.z = hp.Z + math.sin(ang) * 7
	g.hp = maxHp
	g.maxHp = maxHp
	g.atkTimer = 0.20
	g.contactTimer = 0.50
	list[#list + 1] = g
end

CryptBehaviors.w_ossuary_choir = {
	Id = "w_ossuary_choir",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.guards = {}
		state.respawnTimer = 0.1
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_ossuary_choir
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()
		local maxGuards = lvlData.amount + (st.ExtraSummons or 0)
		local guardMaxHp = math.floor((60 + (lv - 1) * 20) * (st.SummonDurationMult or 1.0))
		local hitDmg = lvlData.dmg * (st.SummonDamageMult or 1.0)
		local canCrit: boolean? = if st.SummonsInheritCrit then nil else false

		-- Spawn/respawn missing guards (initial burst or 6.0s respawn per lost guard)
		if #state.guards < maxGuards then
			state.respawnTimer -= dt
			if state.respawnTimer <= 0 then
				spawnGuard(runCtx, state.guards, guardMaxHp, #state.guards + 1)
				state.respawnTimer = if #state.guards < maxGuards then 0.25 else math.max(1.5, 6.0 * st.CooldownMultiplier)
			end
		else
			state.respawnTimer = math.max(1.5, 6.0 * st.CooldownMultiplier)
		end

		local heroPos = runCtx:GetHeroPos()
		local guards = state.guards
		for i = #guards, 1, -1 do
			local g = guards[i]
			local gPos = Vector3.new(g.x, 0, g.z)
			local target = runCtx.Grid:QueryNearest(gPos, 28)

			-- Move guard toward target or leash back toward hero
			local destX, destZ = heroPos.X + math.cos(i * 1.7) * 8, heroPos.Z + math.sin(i * 1.7) * 8
			if target and (Vector3.new(target.x - heroPos.X, 0, target.z - heroPos.Z).Magnitude <= 34) then
				destX, destZ = target.x, target.z
			end
			local dx, dz = destX - g.x, destZ - g.z
			local dist = math.sqrt(dx * dx + dz * dz)
			if dist > 2.4 then
				local step = math.min(dist - 2.0, 18 * dt)
				g.x += (dx / dist) * step
				g.z += (dz / dist) * step
			end

			runCtx:PushVisual("w_ossuary_choir", "skeleton_guard", g.x, g.z, 3.0, math.atan2(dz, dx), "#4CC9B0")

			-- Halberd strike every 0.90s
			g.atkTimer -= dt
			if g.atkTimer <= 0 and target and dist <= 6.5 then
				g.atkTimer = math.max(0.28, 0.90 * st.CooldownMultiplier)
				runCtx:DealDamage({
					SourceId = "w_ossuary_choir",
					Target = target,
					BaseDamage = hitDmg,
					Schools = { "Crypt", "Iron" },
					HitPos = Vector3.new(target.x, 0, target.z),
					CanCritOverride = canCrit,
					Knockback = lvlData.knockback,
					KnockbackDir = Vector3.new(target.x - g.x, 0, target.z - g.z),
				})
			end

			-- Enemies in melee range deal contact damage to guard
			g.contactTimer -= dt
			if g.contactTimer <= 0 then
				g.contactTimer = 0.50
				local touching = runCtx.Grid:QueryRadius(Vector3.new(g.x, 0, g.z), 3.0, runCtx.AuxQueryBuf)
				for t = 1, #touching do
					g.hp -= math.max(4, (touching[t].dmg or 10) * 0.5)
				end
			end

			-- Bone shard detonation (x2.5 damage) on guard death!
			if g.hp <= 0 then
				runCtx:EmitBurst(g.x, g.z, "#4CC9B0", 8)
				local blast = runCtx.Grid:QueryRadius(Vector3.new(g.x, 0, g.z), 9.5 * st.AreaMultiplier, runCtx.QueryBuf)
				for b = 1, #blast do
					runCtx:DealDamage({
						SourceId = "w_ossuary_choir",
						Target = blast[b],
						BaseDamage = hitDmg * 2.5,
						Schools = { "Crypt", "Iron" },
						IsProc = true,
						ChainDepth = 1,
						CanCritOverride = canCrit,
					})
				end
				runCtx.ProjPool:Release(g)
				table.remove(guards, i)
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.guards, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 20B. a_crypt_vanguard — Стража Склепа (Crypt Vanguard — Ascended)
-- Heavy armored knights (x2.5 HP, taunt nearby elites), 360 deg greatsword sweeps,
-- reflect 40% of damage taken as thorns around themselves!
-- ============================================================================
CryptBehaviors.a_crypt_vanguard = {
	Id = "a_crypt_vanguard",
	OnEquip = function(state: any, _runCtx: any)
		state.guards = {}
		state.respawnTimer = 0.1
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_crypt_vanguard
		local st = runCtx:GetStats()
		local maxGuards = def.amount + (st.ExtraSummons or 0)
		local knightMaxHp = math.floor(180 * 2.5 * (st.SummonDurationMult or 1.0))
		local hitDmg = def.dmg * (st.SummonDamageMult or 1.0)
		local canCrit: boolean? = if st.SummonsInheritCrit then nil else false

		if #state.guards < maxGuards then
			state.respawnTimer -= dt
			if state.respawnTimer <= 0 then
				spawnGuard(runCtx, state.guards, knightMaxHp, #state.guards + 1)
				state.respawnTimer = if #state.guards < maxGuards then 0.25 else math.max(1.5, 5.0 * st.CooldownMultiplier)
			end
		end

		local heroPos = runCtx:GetHeroPos()
		local guards = state.guards
		for i = #guards, 1, -1 do
			local g = guards[i]
			local gPos = Vector3.new(g.x, 0, g.z)
			local target = runCtx.Grid:QueryNearest(gPos, 32)
			local destX, destZ = heroPos.X + math.cos(i * 1.4) * 10, heroPos.Z + math.sin(i * 1.4) * 10
			if target and (Vector3.new(target.x - heroPos.X, 0, target.z - heroPos.Z).Magnitude <= 38) then
				destX, destZ = target.x, target.z
			end
			local dx, dz = destX - g.x, destZ - g.z
			local dist = math.sqrt(dx * dx + dz * dz)
			if dist > 2.6 then
				local step = math.min(dist - 2.2, 20 * dt)
				g.x += (dx / dist) * step
				g.z += (dz / dist) * step
			end

			runCtx:PushVisual("a_crypt_vanguard", "skeleton_guard", g.x, g.z, 4.2, math.atan2(dz, dx), "#7CE8D4")

			-- Taunt nearby elites within 18 studs!
			local near = runCtx.Grid:QueryRadius(Vector3.new(g.x, 0, g.z), 18, runCtx.AuxQueryBuf)
			for n = 1, #near do
				local m = near[n]
				if m.isElite or m.IsElite or m.flags == 1 then
					m.tauntTarget = g
					m.tauntUntil = runCtx.Clock + 1.0
				end
			end

			-- Wide 360 deg greatsword cleave every 0.80s
			g.atkTimer -= dt
			if g.atkTimer <= 0 then
				g.atkTimer = math.max(0.25, def.cd * st.CooldownMultiplier)
				local cleaveHits = runCtx.Grid:QueryRadius(Vector3.new(g.x, 0, g.z), 9.0 * st.AreaMultiplier, runCtx.QueryBuf)
				if #cleaveHits > 0 then
					runCtx:EmitBurst(g.x, g.z, "#7CE8D4", 5)
					for h = 1, #cleaveHits do
						runCtx:DealDamage({
							SourceId = "a_crypt_vanguard",
							Target = cleaveHits[h],
							BaseDamage = hitDmg,
							Schools = { "Crypt", "Iron" },
							HitPos = Vector3.new(cleaveHits[h].x, 0, cleaveHits[h].z),
							CanCritOverride = canCrit,
							Knockback = def.knockback,
							KnockbackDir = Vector3.new(cleaveHits[h].x - g.x, 0, cleaveHits[h].z - g.z),
						})
					end
				end
			end

			-- Reflect 40% of damage taken as thorns around the knight!
			g.contactTimer -= dt
			if g.contactTimer <= 0 then
				g.contactTimer = 0.50
				local touching = runCtx.Grid:QueryRadius(Vector3.new(g.x, 0, g.z), 3.6, runCtx.AuxQueryBuf)
				local dmgTaken = 0
				for t = 1, #touching do
					dmgTaken += math.max(5, (touching[t].dmg or 12) * 0.5)
				end
				if dmgTaken > 0 then
					g.hp -= dmgTaken
					local reflectDmg = math.max(4, dmgTaken * 0.40)
					local thornHits = runCtx.Grid:QueryRadius(Vector3.new(g.x, 0, g.z), 10 * st.AreaMultiplier, runCtx.QueryBuf)
					for h = 1, #thornHits do
						runCtx:DealDamage({
							SourceId = "a_crypt_vanguard",
							Target = thornHits[h],
							BaseDamage = reflectDmg,
							Schools = { "Crypt", "Iron" },
							IsProc = true,
							ChainDepth = 1,
						})
					end
				end
			end

			if g.hp <= 0 then
				runCtx:EmitBurst(g.x, g.z, "#7CE8D4", 10)
				local blast = runCtx.Grid:QueryRadius(Vector3.new(g.x, 0, g.z), 12 * st.AreaMultiplier, runCtx.QueryBuf)
				for b = 1, #blast do
					runCtx:DealDamage({
						SourceId = "a_crypt_vanguard",
						Target = blast[b],
						BaseDamage = hitDmg * 2.5,
						Schools = { "Crypt", "Iron" },
						IsProc = true,
						ChainDepth = 1,
						CanCritOverride = canCrit,
					})
				end
				runCtx.ProjPool:Release(g)
				table.remove(guards, i)
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.guards, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 21A. w_murder_crows — Рой Воронов (Murder of Crows)
-- 2->5 crows dive with smart priority (ranged -> elites -> nearest) every 0.75s
-- and fetch up to 3 XP/Gold crystals on return loop!
-- ============================================================================
local function pickCrowTarget(runCtx: any, origin: Vector3, maxR: number): any
	local cands = runCtx.Grid:QueryRadius(origin, maxR, runCtx.AuxQueryBuf)
	if #cands == 0 then return nil end
	local bestRanged, bestRangedD2 = nil, math.huge
	local bestElite, bestEliteD2 = nil, math.huge
	local bestAny, bestAnyD2 = nil, math.huge
	for i = 1, #cands do
		local m = cands[i]
		local dx, dz = m.x - origin.X, m.z - origin.Z
		local d2 = dx * dx + dz * dz
		if m.id and RANGED_MOB_IDS[m.id] and d2 < bestRangedD2 then
			bestRangedD2 = d2; bestRanged = m
		elseif (m.isElite or m.IsElite or m.flags == 1) and d2 < bestEliteD2 then
			bestEliteD2 = d2; bestElite = m
		end
		if d2 < bestAnyD2 then
			bestAnyD2 = d2; bestAny = m
		end
	end
	return bestRanged or bestElite or bestAny
end

CryptBehaviors.w_murder_crows = {
	Id = "w_murder_crows",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.crows = {}
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_murder_crows
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()
		local targetCount = lvlData.amount + (st.ExtraSummons or 0)
		local heroPos = runCtx:GetHeroPos()

		while #state.crows < targetCount do
			local c = runCtx.ProjPool:Acquire()
			local ang = #state.crows * 1.6
			c.x = heroPos.X + math.cos(ang) * 5
			c.z = heroPos.Z + math.sin(ang) * 5
			c.returning = false
			c.diveCd = 0.1 * #state.crows
			state.crows[#state.crows + 1] = c
		end

		local dmg = lvlData.dmg * (st.SummonDamageMult or 1.0)
		local spd = lvlData.speed * st.ProjectileSpeedMult
		local canCrit: boolean? = if st.SummonsInheritCrit then nil else false

		for i = 1, #state.crows do
			local c = state.crows[i]
			c.diveCd = math.max(0, c.diveCd - dt)
			local destX, destZ = heroPos.X + math.cos(runCtx.Clock * 2.5 + i) * 7, heroPos.Z + math.sin(runCtx.Clock * 2.5 + i) * 7

			if not c.returning and c.diveCd <= 0 then
				local tgt = pickCrowTarget(runCtx, heroPos, 46)
				if tgt then
					destX, destZ = tgt.x, tgt.z
					local dx, dz = destX - c.x, destZ - c.z
					local d = math.sqrt(dx * dx + dz * dz)
					if d <= 2.6 then
						runCtx:DealDamage({
							SourceId = "w_murder_crows",
							Target = tgt,
							BaseDamage = dmg,
							Schools = { "Crypt", "Dusk" },
							HitPos = Vector3.new(tgt.x, 0, tgt.z),
							CanCritOverride = canCrit,
							Knockback = lvlData.knockback,
							KnockbackDir = Vector3.new(dx, 0, dz),
						})
						c.returning = true
						c.diveCd = math.max(0.25, 0.75 * st.CooldownMultiplier)
					end
				end
			else
				-- Return loop toward hero: fetch up to 3 XP/Gold crystals!
				runCtx:FetchPickups(c.x, c.z, 10, 3)
				local hdx, hdz = heroPos.X - c.x, heroPos.Z - c.z
				if hdx * hdx + hdz * hdz <= 8 * 8 then
					c.returning = false
				end
			end

			local dx, dz = destX - c.x, destZ - c.z
			local d = math.sqrt(dx * dx + dz * dz)
			if d > 0.2 then
				local step = math.min(d, spd * dt)
				c.x += (dx / d) * step
				c.z += (dz / d) * step
			end
			runCtx:PushVisual("w_murder_crows", "crow_dive", c.x, c.z, 2.6, math.atan2(dz, dx), "#A76BFF")
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.crows, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 21B. a_eclipse_flock — Стая Затмения (Eclipse Flock — Ascended)
-- Crows trail burning black-fire DoT zones; critical dives spawn a 4.0s shadow
-- crow clone (hard cap: 2 clones per base crow)!
-- ============================================================================
CryptBehaviors.a_eclipse_flock = {
	Id = "a_eclipse_flock",
	OnEquip = function(state: any, _runCtx: any)
		state.crows = {}
		state.clones = {}
		state.trails = {}
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_eclipse_flock
		local st = runCtx:GetStats()
		local baseCount = def.amount + (st.ExtraSummons or 0)
		local cloneCap = baseCount * 2
		local heroPos = runCtx:GetHeroPos()

		while #state.crows < baseCount do
			local c = runCtx.ProjPool:Acquire()
			c.x = heroPos.X + math.cos(#state.crows) * 6
			c.z = heroPos.Z + math.sin(#state.crows) * 6
			c.returning = false
			c.diveCd = 0
			c.trailAccum = 0
			state.crows[#state.crows + 1] = c
		end

		local dmg = def.dmg * (st.SummonDamageMult or 1.0)
		local spd = def.speed * st.ProjectileSpeedMult

		local function stepCrow(c: any, isClone: boolean, idx: number)
			c.diveCd = math.max(0, c.diveCd - dt)
			c.trailAccum = (c.trailAccum or 0) + dt
			if c.trailAccum >= 0.35 and #state.trails < 36 then
				c.trailAccum = 0
				local tr = runCtx.ProjPool:Acquire()
				tr.x = c.x
				tr.z = c.z
				tr.age = 0
				tr.life = 2.0
				tr.tickTimer = 0.05
				state.trails[#state.trails + 1] = tr
			end

			local destX, destZ = heroPos.X + math.cos(runCtx.Clock * 3 + idx) * 8, heroPos.Z + math.sin(runCtx.Clock * 3 + idx) * 8
			if not c.returning and c.diveCd <= 0 then
				local tgt = pickCrowTarget(runCtx, heroPos, 52)
				if tgt then
					destX, destZ = tgt.x, tgt.z
					local dx, dz = destX - c.x, destZ - c.z
					local d = math.sqrt(dx * dx + dz * dz)
					if d <= 3.0 then
						local res = runCtx:DealDamage({
							SourceId = "a_eclipse_flock",
							Target = tgt,
							BaseDamage = dmg,
							Schools = { "Crypt", "Dusk" },
							HitPos = Vector3.new(tgt.x, 0, tgt.z),
							Knockback = def.knockback,
							KnockbackDir = Vector3.new(dx, 0, dz),
							StatusToApply = { { Status = "Burn", Stacks = 1 } },
						})
						-- Critical dive spawns 4.0s shadow crow clone (cap 2 per base crow!)
						if (not isClone) and res.IsCrit and #state.clones < cloneCap then
							local cl = runCtx.ProjPool:Acquire()
							cl.x = c.x
							cl.z = c.z
							cl.returning = false
							cl.diveCd = 0.25
							cl.age = 0
							cl.life = 4.0 * (st.SummonDurationMult or 1.0)
							cl.trailAccum = 0
							state.clones[#state.clones + 1] = cl
						end
						c.returning = true
						c.diveCd = math.max(0.20, def.cd * st.CooldownMultiplier)
					end
				end
			else
				runCtx:FetchPickups(c.x, c.z, 12, 3)
				local hdx, hdz = heroPos.X - c.x, heroPos.Z - c.z
				if hdx * hdx + hdz * hdz <= 9 * 9 then c.returning = false end
			end

			local dx, dz = destX - c.x, destZ - c.z
			local d = math.sqrt(dx * dx + dz * dz)
			if d > 0.2 then
				local step = math.min(d, spd * dt)
				c.x += (dx / d) * step
				c.z += (dz / d) * step
			end
			runCtx:PushVisual("a_eclipse_flock", "crow_dive", c.x, c.z, if isClone then 2.4 else 3.2, math.atan2(dz, dx), if isClone then "#C490FF" else "#F5B942")
		end

		for i = 1, #state.crows do stepCrow(state.crows[i], false, i) end

		local clones = state.clones
		for i = #clones, 1, -1 do
			local cl = clones[i]
			cl.age += dt
			if cl.age >= cl.life then
				runCtx.ProjPool:Release(cl)
				table.remove(clones, i)
			else
				stepCrow(cl, true, i + 10)
			end
		end

		-- Step burning black-fire DoT trails
		local trails = state.trails
		for i = #trails, 1, -1 do
			local tr = trails[i]
			tr.age += dt
			if tr.age >= tr.life then
				runCtx.ProjPool:Release(tr)
				table.remove(trails, i)
			else
				runCtx:PushVisual("a_eclipse_flock", "fire_furrow", tr.x, tr.z, 3.8 * st.AreaMultiplier, 0, "#C490FF")
				tr.tickTimer -= dt * (st.DoTTickRateMult or 1.0)
				if tr.tickTimer <= 0 then
					tr.tickTimer = 0.40
					local hits = runCtx.Grid:QueryRadius(Vector3.new(tr.x, 0, tr.z), 3.8 * st.AreaMultiplier, runCtx.QueryBuf)
					for h = 1, #hits do
						runCtx:DealDamage({
							SourceId = "a_eclipse_flock",
							Target = hits[h],
							BaseDamage = math.floor(dmg * 0.28),
							Schools = { "Crypt", "Dusk" },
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
		releaseList(state.crows, runCtx.ProjPool)
		releaseList(state.clones, runCtx.ProjPool)
		releaseList(state.trails, runCtx.ProjPool)
	end,
}

return CryptBehaviors
