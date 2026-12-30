--!strict
--!optimize 2
-- FusionBehaviors.luau
-- Stage 6 — 4 Legendary Hybrid Fusions (DPS ~x2.6-3.0 of single base weapon, frees 1 weapon slot, +2 points to both Schools):
--   1) f_thermal_ruin      (w_cinder_censer + w_rime_shard)         [Ash, Frost]
--   2) f_sanguine_maelstrom (w_cinder_lash + w_tempest_signet)      [Blood, Storm]
--   3) f_dirge_flock       (w_murder_crows + w_vespers_bell)        [Crypt, Doom]
--   4) f_phantom_execution (w_dusk_stilettos + w_executioner_cleaver) [Dusk, Iron]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")
local Config = Shared:WaitForChild("Config")

local FusionRegistry = require(Config:WaitForChild("FusionRegistry"))
local CombatEventBus = require(Systems:WaitForChild("CombatEventBus"))

local FusionBehaviors = {}

local function releaseList(list: { any }?, pool: any)
	if not list then return end
	for i = #list, 1, -1 do
		pool:Release(list[i])
		list[i] = nil
	end
end

-- ============================================================================
-- 1. f_thermal_ruin — Паровой Катаклизм (Thermal Ruin) [Ash, Frost]
-- Launches 3 paired fire-and-ice meteors every 1.3s; on contact applies Burn + Freeze
-- simultaneously and triggers Thermal Shatter (x3.0 damage in 14 st, preserving Freeze!).
-- ============================================================================
FusionBehaviors.f_thermal_ruin = {
	Id = "f_thermal_ruin",
	OnEquip = function(state: any, _runCtx: any)
		state.cdTimer = 0.05
		state.meteors = {}
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = FusionRegistry.Fusions.f_thermal_ruin
		local cs = def.CombatStats
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.30, cs.cd * st.CooldownMultiplier)
			local count = math.max(3, cs.amount + st.BonusProjectiles)
			local heroPos = runCtx:GetHeroPos()
			local aim = runCtx:GetHeroAimDir()
			local baseAng = math.atan2(aim.Z, aim.X)
			local spd = cs.speed * st.ProjectileSpeedMult

			for i = 1, count do
				if #state.meteors >= 24 then break end
				local ang = baseAng + (i - (count + 1) * 0.5) * 0.42
				local m = runCtx.ProjPool:Acquire()
				m.x = heroPos.X
				m.z = heroPos.Z
				m.vx = math.cos(ang) * spd
				m.vz = math.sin(ang) * spd
				m.ang = ang
				m.age = 0
				m.life = cs.duration * st.DurationMultiplier
				m.hitSet = m.hitSet or {}
				table.clear(m.hitSet)
				state.meteors[#state.meteors + 1] = m
			end
			runCtx:PlaySfx("spellcast")
		end

		local meteors = state.meteors
		local hitR = 4.2 * st.AreaMultiplier
		local shatterR = 14 * st.AreaMultiplier
		for i = #meteors, 1, -1 do
			local met = meteors[i]
			met.age += dt
			met.x += met.vx * dt
			met.z += met.vz * dt
			if met.age >= met.life then
				runCtx.ProjPool:Release(met)
				table.remove(meteors, i)
			else
				runCtx:PushVisual("f_thermal_ruin", "thermal_meteor", met.x, met.z, hitR, met.ang, "#FF7B29")
				local hits = runCtx.Grid:QueryRadius(Vector3.new(met.x, 0, met.z), hitR, runCtx.QueryBuf)
				for h = 1, #hits do
					local mob = hits[h]
					local k = mob.uid or mob
					if not met.hitSet[k] then
						met.hitSet[k] = true
						-- Apply Burn + Freeze simultaneously -> instant Thermal Shatter (x3.0 dmg in 14st, keeps Freeze!)
						runCtx:ApplyStatus({ Target = mob, Status = "Burn", Stacks = 2, BaseHitDamage = cs.dmg, SourceId = "f_thermal_ruin" })
						runCtx:ApplyStatus({ Target = mob, Status = "Freeze", Duration = 1.6, BaseHitDamage = cs.dmg, SourceId = "f_thermal_ruin" })
						runCtx:EmitBurst(mob.x, mob.z, "#56C2E6", 8)
						runCtx:EmitBurst(mob.x, mob.z, "#FF7B29", 8)
						runCtx:PlaySfx("explosion")

						local blastBuf = runCtx:AcquireQueryBuf()
						local blast = runCtx.Grid:QueryRadius(Vector3.new(mob.x, 0, mob.z), shatterR, blastBuf)
						for b = 1, #blast do
							local tgt = blast[b]
							if tgt and not tgt.isDead and not tgt.IsDead then
								runCtx:DealDamage({
									SourceId = "f_thermal_ruin",
									Target = tgt,
									BaseDamage = cs.dmg * 3.0, -- Thermal Shatter x3.0!
									BonusCritChance = cs.bonusCrit,
									Schools = { "Ash", "Frost" },
									HitPos = Vector3.new(tgt.x, 0, tgt.z),
									IsProc = (tgt ~= mob),
									ChainDepth = if tgt == mob then 0 else 1,
									Knockback = cs.knockback,
									KnockbackDir = Vector3.new(tgt.x - mob.x, 0, tgt.z - mob.z),
									StatusToApply = {
										{ Status = "Burn", Stacks = 1 },
										{ Status = "Chill", Stacks = 2 },
									},
								})
							end
						end
						runCtx:ReleaseQueryBuf()
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.meteors, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 2. f_sanguine_maelstrom — Багровая Буря (Sanguine Maelstrom) [Blood, Storm]
-- Every 0.95s sweeps a 360 deg crimson whip arc + bloody chain lightning across
-- 10 (+ChainTargetsBonus) foes; crits heal +2 HP (0.15s ICD) and inflict Shock!
-- ============================================================================
FusionBehaviors.f_sanguine_maelstrom = {
	Id = "f_sanguine_maelstrom",
	OnEquip = function(state: any, runCtx: any)
		state.cdTimer = 0.05
		state.excludeScratch = {}
		state.lastCritHeal = -10
		state.subId = "f_sanguine_maelstrom_crit_" .. tostring(runCtx:AllocUid())

		runCtx.Bus:Subscribe("OnCrit", state.subId, CombatEventBus.Priority.POST_EFFECT, 0, function(ctx)
			if ctx.SourceId ~= "f_sanguine_maelstrom" then return end
			if (runCtx.Clock - state.lastCritHeal) >= 0.15 then
				state.lastCritHeal = runCtx.Clock
				runCtx:HealHero(2, "f_sanguine_maelstrom")
			end
			if ctx.Target and not ctx.Target.isDead and not ctx.Target.IsDead then
				runCtx:ApplyStatus({ Target = ctx.Target, Status = "Shock", Duration = 0.25, SourceId = "f_sanguine_maelstrom", IsProc = true, ChainDepth = math.min(3, (ctx.ChainDepth or 0) + 1) })
			end
		end)
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		state.cdTimer -= dt
		if state.cdTimer > 0 then return end
		local def = FusionRegistry.Fusions.f_sanguine_maelstrom
		local cs = def.CombatStats
		local st = runCtx:GetStats()
		state.cdTimer = math.max(0.22, cs.cd * st.CooldownMultiplier)

		local heroPos = runCtx:GetHeroPos()
		local sweepR = 20 * st.AreaMultiplier
		runCtx:PushVisual("f_sanguine_maelstrom", "bloody_stream", heroPos.X, heroPos.Z, sweepR * 0.90, runCtx.Clock * 3, "#FF2052")
		runCtx:PushVisual("f_sanguine_maelstrom", "bell_wave", heroPos.X, heroPos.Z, sweepR, 0, "#FF2052")
		runCtx:PlaySfx("lightning")

		-- 360 deg crimson whip sweep
		table.clear(state.excludeScratch)
		local hits = runCtx.Grid:QueryRadius(heroPos, sweepR, runCtx.QueryBuf)
		local chainStartPos = heroPos
		for i = 1, #hits do
			local m = hits[i]
			state.excludeScratch[m] = true
			chainStartPos = Vector3.new(m.x, 0, m.z)
			runCtx:DealDamage({
				SourceId = "f_sanguine_maelstrom",
				Target = m,
				BaseDamage = cs.dmg,
				BonusCritChance = cs.bonusCrit,
				Schools = { "Blood", "Storm" },
				HitPos = chainStartPos,
				Knockback = cs.knockback,
				KnockbackDir = Vector3.new(m.x - heroPos.X, 0, m.z - heroPos.Z),
				StatusToApply = { { Status = "Bleed", Stacks = 2 } },
			})
		end

		-- Bloody chain lightning across 10 (+ChainTargetsBonus) targets!
		local chainTargets = 10 + (st.ChainTargetsBonus or 0)
		local curPos = chainStartPos
		for _ = 1, chainTargets do
			local nxt = runCtx.Grid:QueryNearest(curPos, 28, state.excludeScratch)
			if not nxt then break end
			state.excludeScratch[nxt] = true
			local nPos = Vector3.new(nxt.x, 0, nxt.z)
			runCtx:PushVisual("f_sanguine_maelstrom", "storm_arc", (curPos.X + nPos.X) * 0.5, (curPos.Z + nPos.Z) * 0.5, (nPos - curPos).Magnitude * 0.5, math.atan2(nPos.Z - curPos.Z, nPos.X - curPos.X), "#FF2052")
			runCtx:DealDamage({
				SourceId = "f_sanguine_maelstrom",
				Target = nxt,
				BaseDamage = math.floor(cs.dmg * 0.85),
				BonusCritChance = cs.bonusCrit,
				Schools = { "Blood", "Storm" },
				HitPos = nPos,
				IsProc = true,
				ChainDepth = 1,
				StatusToApply = { { Status = "Shock", Duration = 0.25 } },
			})
			curPos = nPos
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		if state.subId then runCtx.Bus:Unsubscribe(state.subId); state.subId = nil end
		if state.excludeScratch then table.clear(state.excludeScratch) end
	end,
}

-- ============================================================================
-- 3. f_dirge_flock — Похоронный Хор (Dirge of the Flock) [Crypt, Doom]
-- 6 gilded crows dive foes inflicting Doom + mini-toll AoE; death of ANY doomed foe
-- spawns a 4.0s temporary crow (strict hard cap: 12 total active crows for 60 FPS!).
-- ============================================================================
FusionBehaviors.f_dirge_flock = {
	Id = "f_dirge_flock",
	OnEquip = function(state: any, runCtx: any)
		state.crows = {}
		state.tempCrows = {}
		state.subId = "f_dirge_flock_doomkill_" .. tostring(runCtx:AllocUid())

		runCtx.Bus:Subscribe("OnKill", state.subId, CombatEventBus.Priority.POST_EFFECT, 0.05, function(ctx)
			if not ctx.ActiveStatuses or (ctx.ActiveStatuses.Doom or 0) <= 0 then return end
			local totalCrows = #state.crows + #state.tempCrows
			if totalCrows >= 12 then return end -- strict 12-crow hard cap for 60 FPS!
			local c = runCtx.ProjPool:Acquire()
			c.x = ctx.KillPos.X
			c.z = ctx.KillPos.Z
			c.age = 0
			c.life = 4.0 * (runCtx:GetStats().SummonDurationMult or 1.0)
			c.diveCd = 0.15
			state.tempCrows[#state.tempCrows + 1] = c
		end)
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = FusionRegistry.Fusions.f_dirge_flock
		local cs = def.CombatStats
		local st = runCtx:GetStats()
		local baseCount = math.min(12, cs.amount + (st.ExtraSummons or 0))
		local heroPos = runCtx:GetHeroPos()

		while #state.crows < baseCount do
			local c = runCtx.ProjPool:Acquire()
			local ang = #state.crows * 1.05
			c.x = heroPos.X + math.cos(ang) * 7
			c.z = heroPos.Z + math.sin(ang) * 7
			c.diveCd = 0.08 * #state.crows
			state.crows[#state.crows + 1] = c
		end

		local dmg = cs.dmg * (st.SummonDamageMult or 1.0)
		local spd = cs.speed * st.ProjectileSpeedMult
		local tollR = 7.5 * st.AreaMultiplier

		local function stepCrow(c: any, idx: number, isTemp: boolean)
			c.diveCd = math.max(0, c.diveCd - dt)
			local tgt = runCtx.Grid:QueryNearest(Vector3.new(c.x, 0, c.z), 48)
			local destX, destZ = heroPos.X + math.cos(runCtx.Clock * 3 + idx) * 10, heroPos.Z + math.sin(runCtx.Clock * 3 + idx) * 10
			if tgt then
				destX, destZ = tgt.x, tgt.z
			end
			local dx, dz = destX - c.x, destZ - c.z
			local d = math.sqrt(dx * dx + dz * dz)
			if d > 0.2 then
				local step = math.min(d, spd * dt)
				c.x += (dx / d) * step
				c.z += (dz / d) * step
			end
			if tgt and d <= 3.2 and c.diveCd <= 0 then
				c.diveCd = math.max(0.20, cs.cd * st.CooldownMultiplier)
				runCtx:EmitBurst(tgt.x, tgt.z, "#F5B942", 4)
				local tollHits = runCtx.Grid:QueryRadius(Vector3.new(tgt.x, 0, tgt.z), tollR, runCtx.QueryBuf)
				for h = 1, #tollHits do
					local m = tollHits[h]
					runCtx:DealDamage({
						SourceId = "f_dirge_flock",
						Target = m,
						BaseDamage = if m == tgt then dmg else math.floor(dmg * 0.65),
						BonusCritChance = cs.bonusCrit,
						Schools = { "Crypt", "Doom" },
						HitPos = Vector3.new(m.x, 0, m.z),
						IsProc = (m ~= tgt),
						ChainDepth = if m == tgt then 0 else 1,
						StatusToApply = { { Status = "Doom", Stacks = 1, Duration = 5.0 } },
					})
				end
			end
			runCtx:PushVisual("f_dirge_flock", "crow_dive", c.x, c.z, if isTemp then 2.6 else 3.4, math.atan2(dz, dx), "#F5B942")
		end

		for i = 1, #state.crows do stepCrow(state.crows[i], i, false) end

		local temps = state.tempCrows
		for i = #temps, 1, -1 do
			local tc = temps[i]
			tc.age += dt
			if tc.age >= tc.life then
				runCtx.ProjPool:Release(tc)
				table.remove(temps, i)
			else
				stepCrow(tc, i + 8, true)
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		if state.subId then runCtx.Bus:Unsubscribe(state.subId); state.subId = nil end
		releaseList(state.crows, runCtx.ProjPool)
		releaseList(state.tempCrows, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 4. f_phantom_execution — Суд Гильотины (Phantom Execution) [Dusk, Iron]
-- Relentless piercing shadow stiletto stream (0.16s CD); every 10th critical hit
-- OR any hit on enemy < 20% HP (0.35s ICD) drops Vigil Guillotine with execution!
-- ============================================================================
FusionBehaviors.f_phantom_execution = {
	Id = "f_phantom_execution",
	OnEquip = function(state: any, _runCtx: any)
		state.cdTimer = 0.04
		state.critCounter = 0
		state.lastGuillotine = -10
		state.blades = {}
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = FusionRegistry.Fusions.f_phantom_execution
		local cs = def.CombatStats
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.08, cs.cd * st.CooldownMultiplier)
			local count = math.max(2, cs.amount + math.min(3, st.BonusProjectiles))
			local heroPos = runCtx:GetHeroPos()
			local aim = runCtx:GetHeroAimDir()
			local baseAng = math.atan2(aim.Z, aim.X)
			local spd = cs.speed * st.ProjectileSpeedMult
			local pierce = cs.pierce + st.PierceBonus
			local life = cs.duration * st.DurationMultiplier

			for i = 1, count do
				if #state.blades >= 84 then break end
				local ang = baseAng + (i - (count + 1) * 0.5) * 0.09
				local b = runCtx.ProjPool:Acquire()
				b.x = heroPos.X
				b.z = heroPos.Z
				b.vx = math.cos(ang) * spd
				b.vz = math.sin(ang) * spd
				b.ang = ang
				b.age = 0
				b.life = life
				b.pierce = pierce
				b.hitSet = b.hitSet or {}
				table.clear(b.hitSet)
				state.blades[#state.blades + 1] = b
			end
			runCtx:PlaySfx("slash")
		end

		local function dropGuillotine(x: number, z: number)
			state.lastGuillotine = runCtx.Clock
			runCtx:PushVisual("f_phantom_execution", "guillotine_seal", x, z, 11 * st.AreaMultiplier, 0, "#FF2052")
			runCtx:EmitBurst(x, z, "#FF2052", 10)
			runCtx:PlaySfx("explosion")
			local gBuf = runCtx:AcquireQueryBuf()
			local gHits = runCtx.Grid:QueryRadius(Vector3.new(x, 0, z), 13 * st.AreaMultiplier, gBuf)
			for g = 1, #gHits do
				local gm = gHits[g]
				if gm and not gm.isDead and not gm.IsDead then
					runCtx:DealDamage({
						SourceId = "f_phantom_execution",
						Target = gm,
						BaseDamage = 320,
						ExecuteThreshold = 0.20,
						Schools = { "Dusk", "Iron" },
						HitPos = Vector3.new(gm.x, 0, gm.z),
						IsProc = true,
						ChainDepth = 1,
					})
				end
			end
			runCtx:ReleaseQueryBuf()
		end

		local blades = state.blades
		local rad = 2.4 * st.AreaMultiplier
		for i = #blades, 1, -1 do
			local b = blades[i]
			b.age += dt
			b.x += b.vx * dt
			b.z += b.vz * dt
			if b.age >= b.life or b.pierce <= 0 then
				runCtx.ProjPool:Release(b)
				table.remove(blades, i)
			else
				runCtx:PushVisual("f_phantom_execution", "thousand_edge", b.x, b.z, rad, b.ang, "#C490FF")
				local hits = runCtx.Grid:QueryRadius(Vector3.new(b.x, 0, b.z), rad, runCtx.QueryBuf)
				for h = 1, #hits do
					local m = hits[h]
					local k = m.uid or m
					if not b.hitSet[k] then
						b.hitSet[k] = true
						local maxHp = math.max(1, m.maxHp or m.hp or 1)
						local preHpFrac = (m.hp or maxHp) / maxHp
						local res = runCtx:DealDamage({
							SourceId = "f_phantom_execution",
							Target = m,
							BaseDamage = cs.dmg,
							BonusCritChance = cs.bonusCrit,
							Schools = { "Dusk", "Iron" },
							HitPos = Vector3.new(m.x, 0, m.z),
							Knockback = cs.knockback,
							KnockbackDir = Vector3.new(b.vx, 0, b.vz),
						})
						if res.IsCrit then
							state.critCounter += 1
						end
						local lowHpTrigger = (preHpFrac < 0.20) or ((not m.isDead) and ((m.hp or maxHp) / maxHp < 0.20))
						local crit10Trigger = (state.critCounter >= 10)
						if (crit10Trigger or lowHpTrigger) and (runCtx.Clock - state.lastGuillotine) >= 0.35 then
							if crit10Trigger then state.critCounter -= 10 end
							dropGuillotine(m.x, m.z)
						end
						b.pierce -= 1
						if b.pierce <= 0 then break end
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.blades, runCtx.ProjPool)
	end,
}

return FusionBehaviors
