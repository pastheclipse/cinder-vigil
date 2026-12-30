--!strict
--!optimize 2
-- IronBehaviors.luau
-- Stage 5 (Batch D — School 8: Iron):
--   22) w_briar_bulwark       -> a_iron_maiden
--   23) w_penitent_lance      -> a_sovereign_spire
--   24) w_executioner_cleaver -> a_vigil_guillotine
-- Armor-scaled thorn shields, projectile reflection, QueryHighestHP sniper lance & QueryDensestCluster execution.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")

local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local CombatEventBus = require(Systems:WaitForChild("CombatEventBus"))

local IronBehaviors = {}

local function releaseList(list: { any }?, pool: any)
	if not list then return end
	for i = #list, 1, -1 do
		pool:Release(list[i])
		list[i] = nil
	end
end

-- ============================================================================
-- 22A. w_briar_bulwark — Терновый Оплот (Briar Bulwark)
-- 2->4 orbiting spiked shields (dmg 18->46 + Armor * 1.5, radius 8 st).
-- OnTakeDamage (0.5s ICD): fires ring of 8 iron thorns!
-- ============================================================================
IronBehaviors.w_briar_bulwark = {
	Id = "w_briar_bulwark",
	OnEquip = function(state: any, runCtx: any)
		state.level = state.lv or 1
		state.angle = 0
		state.hitCdMap = {}
		state.thorns = {}
		state.lastThornRing = -10
		state.subId = "w_briar_bulwark_thorns_" .. tostring(runCtx:AllocUid())

		runCtx.Bus:Subscribe("OnTakeDamage", state.subId, CombatEventBus.Priority.POST_EFFECT, 0, function(ctx)
			if ctx.IsSelfDamage then return end
			if (runCtx.Clock - state.lastThornRing) < 0.50 then return end
			state.lastThornRing = runCtx.Clock
			local lv = state.level or state.lv or 1
			local def = WeaponConfig.Weapons.w_briar_bulwark
			local ld = def.levels[math.clamp(lv, 1, def.maxLevel)]
			local st = runCtx:GetStats()
			local heroPos = runCtx:GetHeroPos()
			local thornDmg = ld.dmg + st.Armor * 1.5
			runCtx:EmitBurst(heroPos.X, heroPos.Z, "#9AA5B4", 8)
			for k = 1, 8 do
				if #state.thorns >= 48 then break end
				local ang = (math.pi * 2 / 8) * (k - 1)
				local th = runCtx.ProjPool:Acquire()
				th.x = heroPos.X
				th.z = heroPos.Z
				th.vx = math.cos(ang) * 46 * st.ProjectileSpeedMult
				th.vz = math.sin(ang) * 46 * st.ProjectileSpeedMult
				th.ang = ang
				th.age = 0
				th.life = 0.85
				th.dmg = thornDmg
				th.hitSet = th.hitSet or {}
				table.clear(th.hitSet)
				state.thorns[#state.thorns + 1] = th
			end
		end)
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_briar_bulwark
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()
		local heroPos = runCtx:GetHeroPos()
		local count = math.max(2, lvlData.amount + st.BonusProjectiles)
		local orbitR = 8 * st.AreaMultiplier
		local hitR = 2.6 * st.AreaMultiplier
		local shieldDmg = lvlData.dmg + st.Armor * 1.5
		local thornMartyr = runCtx.Hero and runCtx.Hero.vows and runCtx.Hero.vows.v_thorn_martyr == true

		state.angle += 3.8 * st.ProjectileSpeedMult * dt
		for i = 1, count do
			local ang = state.angle + (math.pi * 2 / count) * (i - 1)
			local sx = heroPos.X + math.cos(ang) * orbitR
			local sz = heroPos.Z + math.sin(ang) * orbitR
			runCtx:PushVisual("w_briar_bulwark", "thorn_shield", sx, sz, hitR, ang, "#9AA5B4")
			local hits = runCtx.Grid:QueryRadius(Vector3.new(sx, 0, sz), hitR, runCtx.QueryBuf)
			for h = 1, #hits do
				local m = hits[h]
				local k = m.uid or m
				if runCtx.Clock >= (state.hitCdMap[k] or 0) then
					state.hitCdMap[k] = runCtx.Clock + 0.45
					runCtx:DealDamage({
						SourceId = "w_briar_bulwark",
						Target = m,
						BaseDamage = shieldDmg,
						Schools = { "Iron", "Blood" },
						HitPos = Vector3.new(m.x, 0, m.z),
						Knockback = lvlData.knockback,
						KnockbackDir = Vector3.new(m.x - heroPos.X, 0, m.z - heroPos.Z),
						StatusToApply = if thornMartyr then { { Status = "Doom", Stacks = 1, Duration = 5.0 } } else nil,
					})
				end
			end
		end

		-- Step fired iron thorns
		local thorns = state.thorns
		for i = #thorns, 1, -1 do
			local th = thorns[i]
			th.age += dt
			th.x += th.vx * dt
			th.z += th.vz * dt
			if th.age >= th.life then
				runCtx.ProjPool:Release(th)
				table.remove(thorns, i)
			else
				runCtx:PushVisual("w_briar_bulwark", "knife", th.x, th.z, 1.8, th.ang, "#9AA5B4")
				local hits = runCtx.Grid:QueryRadius(Vector3.new(th.x, 0, th.z), 2.0, runCtx.QueryBuf)
				for h = 1, #hits do
					local m = hits[h]
					local k = m.uid or m
					if not th.hitSet[k] then
						th.hitSet[k] = true
						runCtx:DealDamage({
							SourceId = "w_briar_bulwark",
							Target = m,
							BaseDamage = th.dmg,
							Schools = { "Iron", "Blood" },
							IsProc = true,
							ChainDepth = 1,
							CanCritOverride = if thornMartyr then nil else false,
							StatusToApply = if thornMartyr then { { Status = "Doom", Stacks = 1, Duration = 5.0 } } else nil,
						})
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		if state.subId then runCtx.Bus:Unsubscribe(state.subId); state.subId = nil end
		releaseList(state.thorns, runCtx.ProjPool)
		if state.hitCdMap then table.clear(state.hitCdMap) end
	end,
}

-- ============================================================================
-- 22B. a_iron_maiden — Железная Дева (Iron Maiden — Ascended)
-- Continuous spiked fortress (+250% Armor scaling), inflicts Bleed on every hit,
-- and reflects 50% of enemy projectiles back at x3 damage!
-- ============================================================================
IronBehaviors.a_iron_maiden = {
	Id = "a_iron_maiden",
	OnEquip = function(state: any, _runCtx: any)
		state.angle = 0
		state.hitCdMap = {}
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_iron_maiden
		local st = runCtx:GetStats()
		local heroPos = runCtx:GetHeroPos()
		local count = math.max(6, def.amount + st.BonusProjectiles)
		local orbitR = 9.5 * st.AreaMultiplier
		local hitR = 3.2 * st.AreaMultiplier
		local dmg = def.dmg + st.Armor * 2.5
		local thornMartyr = runCtx.Hero and runCtx.Hero.vows and runCtx.Hero.vows.v_thorn_martyr == true

		state.angle += 4.8 * st.ProjectileSpeedMult * dt
		for i = 1, count do
			local ang = state.angle + (math.pi * 2 / count) * (i - 1)
			local sx = heroPos.X + math.cos(ang) * orbitR
			local sz = heroPos.Z + math.sin(ang) * orbitR
			runCtx:PushVisual("a_iron_maiden", "thorn_shield", sx, sz, hitR, ang, "#DCE4EE")
			-- 50% chance to reflect enemy projectiles at x3 damage!
			runCtx:ReflectEnemyProjectilesInRadius(sx, sz, hitR + 1.4, 0.50, 3.0, "a_iron_maiden")

			local hits = runCtx.Grid:QueryRadius(Vector3.new(sx, 0, sz), hitR, runCtx.QueryBuf)
			for h = 1, #hits do
				local m = hits[h]
				local k = m.uid or m
				if runCtx.Clock >= (state.hitCdMap[k] or 0) then
					state.hitCdMap[k] = runCtx.Clock + 0.30
					local stList: any = { { Status = "Bleed", Stacks = 2 } }
					if thornMartyr then table.insert(stList, { Status = "Doom", Stacks = 1, Duration = 5.0 }) end
					runCtx:DealDamage({
						SourceId = "a_iron_maiden",
						Target = m,
						BaseDamage = dmg,
						Schools = { "Iron", "Blood" },
						HitPos = Vector3.new(m.x, 0, m.z),
						Knockback = def.knockback,
						KnockbackDir = Vector3.new(m.x - heroPos.X, 0, m.z - heroPos.Z),
						StatusToApply = stList,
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
-- 23A. w_penitent_lance — Копьё Исповедника (Penitent Lance)
-- Strictly targets QueryHighestHP; 0.12s golden telegraph -> infinite-pierce line
-- with +35% bonus damage vs Elites and Bosses!
-- ============================================================================
IronBehaviors.w_penitent_lance = {
	Id = "w_penitent_lance",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.cdTimer = 0.05
		state.telegraphTimer = -1
		state.aimDir = Vector3.new(1, 0, 0)
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_penitent_lance
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()

		if state.telegraphTimer > 0 then
			state.telegraphTimer -= dt
			if state.telegraphTimer <= 0 then
				-- Fire blazing lance along full segment!
				local heroPos = runCtx:GetHeroPos()
				local dir = state.aimDir
				local len = 62 * st.AreaMultiplier
				local endPos = Vector3.new(heroPos.X + dir.X * len, 0, heroPos.Z + dir.Z * len)
				local ang = math.atan2(dir.Z, dir.X)
				runCtx:PushVisual("w_penitent_lance", "piercing_lance", (heroPos.X + endPos.X) * 0.5, (heroPos.Z + endPos.Z) * 0.5, len * 0.5, ang, "#E5C07B")
				runCtx:PlaySfx("laserZap")

				local hits = runCtx.Grid:QuerySegment(heroPos, endPos, 3.8 * st.AreaMultiplier, runCtx.QueryBuf)
				for i = 1, #hits do
					local m = hits[i]
					local isHeavy = (m.isBoss == true) or (m.IsBoss == true) or (m.isElite == true) or (m.IsElite == true) or (m.flags == 1) or (m.flags == 2)
					runCtx:DealDamage({
						SourceId = "w_penitent_lance",
						Target = m,
						BaseDamage = lvlData.dmg,
						BonusDamageMult = if isHeavy then 1.35 else 1.0,
						Schools = { "Iron", "Storm" },
						HitPos = Vector3.new(m.x, 0, m.z),
						Knockback = lvlData.knockback,
						KnockbackDir = dir,
					})
				end
			end
			return
		end

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.32, lvlData.cd * st.CooldownMultiplier)
			local heroPos = runCtx:GetHeroPos()
			local best = runCtx.Grid:QueryHighestHP(heroPos, 68)
			if best then
				local dx, dz = best.x - heroPos.X, best.z - heroPos.Z
				local d = math.sqrt(dx * dx + dz * dz)
				state.aimDir = if d > 0.01 then Vector3.new(dx / d, 0, dz / d) else runCtx:GetHeroAimDir()
			else
				state.aimDir = runCtx:GetHeroAimDir()
			end
			state.telegraphTimer = 0.12
		end
	end,
	OnUnequip = function(state: any, _runCtx: any)
		state.telegraphTimer = -1
	end,
}

-- ============================================================================
-- 23B. a_sovereign_spire — Шпиль Приговора (Sovereign Spire — Ascended)
-- Instant full-screen beam ignoring 100% armor, +60% vs bosses/elites,
-- plus 5 sequential diamond explosions along the trajectory!
-- ============================================================================
IronBehaviors.a_sovereign_spire = {
	Id = "a_sovereign_spire",
	OnEquip = function(state: any, _runCtx: any)
		state.cdTimer = 0.05
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		state.cdTimer -= dt
		if state.cdTimer > 0 then return end
		local def = WeaponConfig.Evolutions.a_sovereign_spire
		local st = runCtx:GetStats()
		state.cdTimer = math.max(0.28, def.cd * st.CooldownMultiplier)

		local heroPos = runCtx:GetHeroPos()
		local best = runCtx.Grid:QueryHighestHP(heroPos, 78)
		local dir = runCtx:GetHeroAimDir()
		if best then
			local dx, dz = best.x - heroPos.X, best.z - heroPos.Z
			local d = math.sqrt(dx * dx + dz * dz)
			if d > 0.01 then dir = Vector3.new(dx / d, 0, dz / d) end
		end
		local len = 75 * st.AreaMultiplier
		local endPos = Vector3.new(heroPos.X + dir.X * len, 0, heroPos.Z + dir.Z * len)
		local ang = math.atan2(dir.Z, dir.X)

		runCtx:PushVisual("a_sovereign_spire", "piercing_lance", (heroPos.X + endPos.X) * 0.5, (heroPos.Z + endPos.Z) * 0.5, len * 0.5, ang, "#FFF1C1")
		runCtx:PlaySfx("laserZap")

		-- Full-screen beam ignoring 100% armor + 60% bonus vs bosses/elites
		local hits = runCtx.Grid:QuerySegment(heroPos, endPos, 5.2 * st.AreaMultiplier, runCtx.QueryBuf)
		for i = 1, #hits do
			local m = hits[i]
			local isHeavy = (m.isBoss == true) or (m.IsBoss == true) or (m.isElite == true) or (m.IsElite == true) or (m.flags == 1) or (m.flags == 2)
			runCtx:DealDamage({
				SourceId = "a_sovereign_spire",
				Target = m,
				BaseDamage = def.dmg,
				BonusDamageMult = if isHeavy then 1.60 else 1.0,
				IgnoreArmorPercent = 1.0,
				Schools = { "Iron", "Storm" },
				HitPos = Vector3.new(m.x, 0, m.z),
				Knockback = def.knockback,
				KnockbackDir = dir,
			})
		end

		-- 5 sequential diamond explosions along the trajectory
		for k = 1, 5 do
			local frac = k / 5
			local bx = heroPos.X + dir.X * (len * frac)
			local bz = heroPos.Z + dir.Z * (len * frac)
			runCtx:EmitBurst(bx, bz, "#FFF1C1", 5)
			local blast = runCtx.Grid:QueryRadius(Vector3.new(bx, 0, bz), 7.0 * st.AreaMultiplier, runCtx.AuxQueryBuf)
			for j = 1, #blast do
				runCtx:DealDamage({
					SourceId = "a_sovereign_spire",
					Target = blast[j],
					BaseDamage = math.floor(def.dmg * 0.42),
					IgnoreArmorPercent = 1.0,
					Schools = { "Iron", "Storm" },
					IsProc = true,
					ChainDepth = 1,
				})
			end
		end
	end,
	OnUnequip = function(_state: any, _runCtx: any) end,
}

-- ============================================================================
-- 24A. w_executioner_cleaver — Топор Палача (Executioner's Cleaver)
-- Targets QueryDensestCluster; 0.30s crimson seal telegraph -> vertical guillotine
-- (radius 12->17 st, instant Execute threshold 20% HP on regular foes!).
-- ============================================================================
IronBehaviors.w_executioner_cleaver = {
	Id = "w_executioner_cleaver",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.cdTimer = 0.05
		state.telegraphTimer = -1
		state.targetX = 0
		state.targetZ = 0
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_executioner_cleaver
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()
		local radius = (12 + (lv - 1) * 1.0) * st.AreaMultiplier

		if state.telegraphTimer > 0 then
			state.telegraphTimer -= dt
			runCtx:PushVisual("w_executioner_cleaver", "guillotine_seal", state.targetX, state.targetZ, radius * 0.65, 0, "#FF3B5C")
			if state.telegraphTimer <= 0 then
				runCtx:EmitBurst(state.targetX, state.targetZ, "#FF3B5C", 10)
				runCtx:PlaySfx("explosion")
				local hits = runCtx.Grid:QueryRadius(Vector3.new(state.targetX, 0, state.targetZ), radius, runCtx.QueryBuf)
				for i = 1, #hits do
					local m = hits[i]
					runCtx:DealDamage({
						SourceId = "w_executioner_cleaver",
						Target = m,
						BaseDamage = lvlData.dmg,
						ExecuteThreshold = 0.20,
						Schools = { "Iron", "Doom" },
						HitPos = Vector3.new(m.x, 0, m.z),
						Knockback = lvlData.knockback,
						KnockbackDir = Vector3.new(m.x - state.targetX, 0, m.z - state.targetZ),
					})
				end
			end
			return
		end

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.45, lvlData.cd * st.CooldownMultiplier)
			local heroPos = runCtx:GetHeroPos()
			local cPos, cnt = runCtx.Grid:QueryDensestCluster(heroPos, 48, 14)
			if cnt > 0 then
				state.targetX, state.targetZ = cPos.X, cPos.Z
			else
				local aim = runCtx:GetHeroAimDir()
				state.targetX, state.targetZ = heroPos.X + aim.X * 14, heroPos.Z + aim.Z * 14
			end
			state.telegraphTimer = 0.30
		end
	end,
	OnUnequip = function(state: any, _runCtx: any)
		state.telegraphTimer = -1
	end,
}

-- ============================================================================
-- 24B. a_vigil_guillotine — Гильотина Дозора (Vigil Guillotine — Ascended)
-- Impact unleashes 30-stud X/Z shockwave cross; every executed/slain Elite
-- permanently grants +1% to ALL hero damage (cap +50%)!
-- ============================================================================
IronBehaviors.a_vigil_guillotine = {
	Id = "a_vigil_guillotine",
	OnEquip = function(state: any, runCtx: any)
		state.cdTimer = 0.05
		state.telegraphTimer = -1
		state.targetX = 0
		state.targetZ = 0
		state.eliteStacks = state.eliteStacks or 0
		state.subId = "a_vigil_guillotine_elite_" .. tostring(runCtx:AllocUid())

		runCtx.Bus:Subscribe("OnKill", state.subId, CombatEventBus.Priority.POST_EFFECT, 0, function(ctx)
			if ctx.IsElite and ctx.KillerSourceId == "a_vigil_guillotine" and state.eliteStacks < 50 then
				state.eliteStacks += 1
				runCtx.StatsAgg:SetSource("a_vigil_guillotine_stacks", {
					{ Stat = "DamageMult", AddPct = state.eliteStacks * 0.01 },
				})
			end
		end)
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_vigil_guillotine
		local st = runCtx:GetStats()
		local radius = 17 * st.AreaMultiplier

		if state.telegraphTimer > 0 then
			state.telegraphTimer -= dt
			runCtx:PushVisual("a_vigil_guillotine", "guillotine_seal", state.targetX, state.targetZ, radius * 0.75, 0, "#FF2052")
			if state.telegraphTimer <= 0 then
				local tx, tz = state.targetX, state.targetZ
				runCtx:EmitBurst(tx, tz, "#FF2052", 12)
				runCtx:PlaySfx("explosion")

				-- Central guillotine drop
				local hits = runCtx.Grid:QueryRadius(Vector3.new(tx, 0, tz), radius, runCtx.QueryBuf)
				for i = 1, #hits do
					runCtx:DealDamage({
						SourceId = "a_vigil_guillotine",
						Target = hits[i],
						BaseDamage = def.dmg,
						ExecuteThreshold = 0.20,
						Schools = { "Iron", "Doom" },
						HitPos = Vector3.new(hits[i].x, 0, hits[i].z),
						Knockback = def.knockback,
						KnockbackDir = Vector3.new(hits[i].x - tx, 0, hits[i].z - tz),
					})
				end

				-- 30-stud X/Z shockwave cross!
				local halfCross = 15 * st.AreaMultiplier
				runCtx:PushVisual("a_vigil_guillotine", "piercing_lance", tx, tz, halfCross, 0, "#FF2052")
				runCtx:PushVisual("a_vigil_guillotine", "piercing_lance", tx, tz, halfCross, math.pi * 0.5, "#FF2052")
				local xHits = runCtx.Grid:QuerySegment(Vector3.new(tx - halfCross, 0, tz), Vector3.new(tx + halfCross, 0, tz), 5.0 * st.AreaMultiplier, runCtx.AuxQueryBuf)
				for i = 1, #xHits do
					runCtx:DealDamage({
						SourceId = "a_vigil_guillotine",
						Target = xHits[i],
						BaseDamage = math.floor(def.dmg * 0.65),
						ExecuteThreshold = 0.20,
						Schools = { "Iron", "Doom" },
						IsProc = true,
						ChainDepth = 1,
					})
				end
				local zHits = runCtx.Grid:QuerySegment(Vector3.new(tx, 0, tz - halfCross), Vector3.new(tx, 0, tz + halfCross), 5.0 * st.AreaMultiplier, runCtx.AuxQueryBuf)
				for i = 1, #zHits do
					runCtx:DealDamage({
						SourceId = "a_vigil_guillotine",
						Target = zHits[i],
						BaseDamage = math.floor(def.dmg * 0.65),
						ExecuteThreshold = 0.20,
						Schools = { "Iron", "Doom" },
						IsProc = true,
						ChainDepth = 1,
					})
				end
			end
			return
		end

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.40, def.cd * st.CooldownMultiplier)
			local heroPos = runCtx:GetHeroPos()
			local cPos, cnt = runCtx.Grid:QueryDensestCluster(heroPos, 52, 16)
			if cnt > 0 then
				state.targetX, state.targetZ = cPos.X, cPos.Z
			else
				local aim = runCtx:GetHeroAimDir()
				state.targetX, state.targetZ = heroPos.X + aim.X * 14, heroPos.Z + aim.Z * 14
			end
			state.telegraphTimer = 0.28
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		state.telegraphTimer = -1
		if state.subId then runCtx.Bus:Unsubscribe(state.subId); state.subId = nil end
		runCtx.StatsAgg:RemoveSource("a_vigil_guillotine_stacks")
	end,
}

return IronBehaviors
