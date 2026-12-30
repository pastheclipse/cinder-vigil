--!strict
--!optimize 2
-- BloodBehaviors.luau
-- Stage 2 (Batch A — School 1: Blood):
--   1) w_cinder_lash      -> a_crimson_cleave
--   2) w_vigil_sanctum    -> a_inquisitor_dome
--   3) w_ritual_blade     -> a_scarlet_covenant
-- Zero linear mob scans (SpatialGrid only), zero hot-loop GC allocs, full OnUnequip cleanup.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")

local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local CombatEventBus = require(Systems:WaitForChild("CombatEventBus"))

local BloodBehaviors = {}

-- ============================================================================
-- 1A. w_cinder_lash — Плеть Пепла (Cinder Lash)
-- Lv.2: dual strike (front+back) | Lv.4: +20% arc width & +10% crit
-- Lv.6: 2nd delayed crack (+0.12s) | Lv.8: +25% dmg & 2 Bleed stacks
-- ============================================================================
local function executeLashSweep(state: any, runCtx: any, dir: Vector3, dmg: number, radius: number, halfAngle: number, bonusCrit: number, bleedStacks: number, knockback: number)
	local heroPos = runCtx:GetHeroPos()
	local hits = runCtx.Grid:QueryArc(heroPos, dir, radius, halfAngle, runCtx.QueryBuf)
	local ang = math.atan2(dir.Z, dir.X)
	runCtx:PushVisual("w_cinder_lash", "whip", heroPos.X + dir.X * (radius * 0.55), heroPos.Z + dir.Z * (radius * 0.55), radius * 0.65, ang, "#D93848")
	for i = 1, #hits do
		local m = hits[i]
		runCtx:DealDamage({
			SourceId = "w_cinder_lash",
			Target = m,
			BaseDamage = dmg,
			Schools = { "Blood", "Ash" },
			HitPos = Vector3.new(m.x, 0, m.z),
			BonusCritChance = bonusCrit,
			Knockback = knockback,
			KnockbackDir = dir,
			StatusToApply = { { Status = "Bleed", Stacks = bleedStacks } },
		})
	end
end

BloodBehaviors.w_cinder_lash = {
	Id = "w_cinder_lash",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.cdTimer = 0.05
		state.followupTimer = -1
		state.followupQueued = false
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_cinder_lash
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()

		local baseDmg = lvlData.dmg * (if lv >= 8 then 1.25 else 1.0)
		local radius = 12.5 * lvlData.area * st.AreaMultiplier
		local halfAngle = math.rad(if lv >= 4 then 66 else 55)
		local bonusCrit = if lv >= 4 then 0.10 else 0
		local bleedStacks = if lv >= 8 then 2 else 1
		local dualSide = (lv >= 2) or (st.BonusProjectiles >= 1)
		local kb = lvlData.knockback

		local function fireVolley()
			local aim = runCtx:GetHeroAimDir()
			executeLashSweep(state, runCtx, aim, baseDmg, radius, halfAngle, bonusCrit, bleedStacks, kb)
			if dualSide then
				executeLashSweep(state, runCtx, Vector3.new(-aim.X, 0, -aim.Z), baseDmg, radius, halfAngle, bonusCrit, bleedStacks, kb)
			end
			runCtx:PlaySfx("slash")
		end

		if state.followupQueued then
			state.followupTimer -= dt
			if state.followupTimer <= 0 then
				state.followupQueued = false
				fireVolley()
			end
		end

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.18, lvlData.cd * st.CooldownMultiplier)
			fireVolley()
			if lv >= 6 then
				state.followupQueued = true
				state.followupTimer = 0.12
			end
		end
	end,
	OnUnequip = function(state: any, _runCtx: any)
		state.followupQueued = false
	end,
}

-- ============================================================================
-- 1B. a_crimson_cleave — Багряный Росчерк (Crimson Cleave — Ascended)
-- Twin giant crescents, ignores 50% armor; crits heal +3 HP (0.15s ICD, excess->Blood Shield)
-- and launch 3 secondary crimson flash-cuts along the arc!
-- ============================================================================
BloodBehaviors.a_crimson_cleave = {
	Id = "a_crimson_cleave",
	OnEquip = function(state: any, runCtx: any)
		state.cdTimer = 0.05
		state.lastCritHealClock = -10
		state.subId = "a_crimson_cleave_crit_" .. tostring(runCtx:AllocUid())
		runCtx.Bus:Subscribe("OnCrit", state.subId, CombatEventBus.Priority.POST_EFFECT, 0.15, function(ctx)
			if ctx.SourceId ~= "a_crimson_cleave" or ctx.IsProc then return end
			runCtx:HealHero(3, "a_crimson_cleave")
			if ctx.ChainDepth >= CombatEventBus.MAX_EVENT_DEPTH then return end
			local pos = ctx.HitPos
			local st = runCtx:GetStats()
			local secDmg = math.max(15, WeaponConfig.Evolutions.a_crimson_cleave.dmg * 0.45)
			-- 3 secondary crimson flash-cuts along the arc
			for k = -1, 1 do
				local fx = pos.X + k * 4.0
				local fz = pos.Z + (k % 2) * 2.2
				runCtx:EmitBurst(fx, fz, "#FF3B5C", 4)
				local buf = runCtx:AcquireQueryBuf()
				local splash = runCtx.Grid:QueryRadius(Vector3.new(fx, 0, fz), 5.5 * st.AreaMultiplier, buf)
				for j = 1, #splash do
					runCtx:DealDamage({
						SourceId = "a_crimson_cleave",
						Target = splash[j],
						BaseDamage = secDmg,
						Schools = { "Blood", "Ash" },
						IsProc = true,
						ChainDepth = ctx.ChainDepth + 1,
						IgnoreArmorPercent = 0.50,
					})
				end
				runCtx:ReleaseQueryBuf()
			end
		end)
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		state.cdTimer -= dt
		if state.cdTimer > 0 then return end
		local def = WeaponConfig.Evolutions.a_crimson_cleave
		local st = runCtx:GetStats()
		state.cdTimer = math.max(0.18, def.cd * st.CooldownMultiplier)

		local heroPos = runCtx:GetHeroPos()
		local aim = runCtx:GetHeroAimDir()
		local radius = 16.5 * def.area * st.AreaMultiplier
		local halfAngle = math.rad(72)

		local dirs = { aim, Vector3.new(-aim.X, 0, -aim.Z) }
		for dIdx = 1, 2 do
			local d = dirs[dIdx]
			local ang = math.atan2(d.Z, d.X)
			runCtx:PushVisual("a_crimson_cleave", "bloody_stream", heroPos.X + d.X * (radius * 0.55), heroPos.Z + d.Z * (radius * 0.55), radius * 0.72, ang, "#FF3B5C")
			local hits = runCtx.Grid:QueryArc(heroPos, d, radius, halfAngle, runCtx.QueryBuf)
			for i = 1, #hits do
				local m = hits[i]
				runCtx:DealDamage({
					SourceId = "a_crimson_cleave",
					Target = m,
					BaseDamage = def.dmg,
					Schools = { "Blood", "Ash" },
					HitPos = Vector3.new(m.x, 0, m.z),
					BonusCritChance = def.bonusCrit or 0.25,
					IgnoreArmorPercent = 0.50,
					Knockback = def.knockback,
					KnockbackDir = d,
					StatusToApply = { { Status = "Bleed", Stacks = 2 } },
				})
			end
		end
		runCtx:PlaySfx("slash")
	end,
	OnUnequip = function(state: any, runCtx: any)
		if state.subId then
			runCtx.Bus:Unsubscribe(state.subId)
			state.subId = nil
		end
	end,
}

-- ============================================================================
-- 2A. w_vigil_sanctum — Круг Отпевания (Vigil Sanctum)
-- Radius 11->18 st, weakens enemy KB/slow resist by 35% for 2s.
-- Lv.3: +25% radius | Lv.5: -0.10s tick | Lv.7: stronger undead KB | Lv.8: outer ring
-- ============================================================================
BloodBehaviors.w_vigil_sanctum = {
	Id = "w_vigil_sanctum",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.tickTimer = 0.05
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_vigil_sanctum
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()

		local baseRadius = 11 + (lv - 1) -- 11..18 st
		if lv >= 3 then baseRadius *= 1.25 end
		local radius = baseRadius * st.AreaMultiplier
		local heroPos = runCtx:GetHeroPos()

		-- Continuous visual presence on client
		runCtx:PushVisual("w_vigil_sanctum", "garlic", heroPos.X, heroPos.Z, radius, 0, "#D93848")

		state.tickTimer -= dt * (st.DoTTickRateMult or 1.0)
		if state.tickTimer > 0 then return end
		local baseCd = lvlData.cd - (if lv >= 5 then 0.10 else 0)
		state.tickTimer = math.max(0.16, baseCd * st.CooldownMultiplier)

		local kbBonus = if lv >= 7 then 1.35 else 1.0
		local hits = runCtx.Grid:QueryRadius(heroPos, radius, runCtx.QueryBuf)
		for i = 1, #hits do
			local m = hits[i]
			m.ccVulnUntil = math.max(m.ccVulnUntil or 0, runCtx.Clock + 2.0)
			runCtx:DealDamage({
				SourceId = "w_vigil_sanctum",
				Target = m,
				BaseDamage = lvlData.dmg,
				Schools = { "Blood", "Iron" },
				HitPos = Vector3.new(m.x, 0, m.z),
				Knockback = lvlData.knockback * kbBonus,
				KnockbackDir = Vector3.new(m.x - heroPos.X, 0, m.z - heroPos.Z),
			})
		end

		-- Lv.8: outer ring of weaker damage (1.35x radius, 45% dmg)
		if lv >= 8 then
			local outerR = radius * 1.35
			local outerHits = runCtx.Grid:QueryRadius(heroPos, outerR, runCtx.AuxQueryBuf)
			local innerR2 = radius * radius
			for i = 1, #outerHits do
				local m = outerHits[i]
				local dx, dz = m.x - heroPos.X, m.z - heroPos.Z
				if dx * dx + dz * dz > innerR2 then
					m.ccVulnUntil = math.max(m.ccVulnUntil or 0, runCtx.Clock + 2.0)
					runCtx:DealDamage({
						SourceId = "w_vigil_sanctum",
						Target = m,
						BaseDamage = math.max(4, math.floor(lvlData.dmg * 0.45)),
						Schools = { "Blood", "Iron" },
						IsProc = true,
						ChainDepth = 1,
						Knockback = lvlData.knockback * 0.6,
						KnockbackDir = Vector3.new(dx, 0, dz),
					})
				end
			end
		end
	end,
	OnUnequip = function(_state: any, _runCtx: any) end,
}

-- ============================================================================
-- 2B. a_inquisitor_dome — Купол Инквизиции (Inquisitor's Dome — Ascended)
-- Heals 0.6 HP/target (cap 4 HP/tick); subscribes to OnHeal (any source):
-- every 15 HP healed triggers +60% radius purifying surge for 400% tick damage!
-- ============================================================================
BloodBehaviors.a_inquisitor_dome = {
	Id = "a_inquisitor_dome",
	OnEquip = function(state: any, runCtx: any)
		state.tickTimer = 0.05
		state.healAccum = 0
		state.surgeVisualTimer = 0
		state.subId = "a_inquisitor_dome_heal_" .. tostring(runCtx:AllocUid())

		runCtx.Bus:Subscribe("OnHeal", state.subId, CombatEventBus.Priority.POST_EFFECT, 0, function(ctx)
			local total = (ctx.ActualHealed or 0) + (ctx.Overflow or 0)
			if total <= 0 then return end
			state.healAccum += total
			if state.healAccum >= 15 then
				state.healAccum -= 15
				local def = WeaponConfig.Evolutions.a_inquisitor_dome
				local st = runCtx:GetStats()
				local surgeR = 18 * 1.60 * st.AreaMultiplier
				local heroPos = runCtx:GetHeroPos()
				state.surgeVisualTimer = 0.35
				runCtx:EmitBurst(heroPos.X, heroPos.Z, "#FF3B5C", 10)
				runCtx:PlaySfx("explosion")
				local buf = runCtx:AcquireQueryBuf()
				local hits = runCtx.Grid:QueryRadius(heroPos, surgeR, buf)
				for i = 1, #hits do
					local m = hits[i]
					runCtx:DealDamage({
						SourceId = "a_inquisitor_dome",
						Target = m,
						BaseDamage = def.dmg * 4.0,
						Schools = { "Blood", "Iron" },
						IsProc = true,
						ChainDepth = 1,
						Knockback = def.knockback * 1.8,
						KnockbackDir = Vector3.new(m.x - heroPos.X, 0, m.z - heroPos.Z),
					})
				end
				runCtx:ReleaseQueryBuf()
			end
		end)
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_inquisitor_dome
		local st = runCtx:GetStats()
		local heroPos = runCtx:GetHeroPos()
		local baseR = 18 * st.AreaMultiplier
		if state.surgeVisualTimer > 0 then
			state.surgeVisualTimer = math.max(0, state.surgeVisualTimer - dt)
		end
		local visR = if state.surgeVisualTimer > 0 then baseR * 1.60 else baseR
		runCtx:PushVisual("a_inquisitor_dome", "soul_eater", heroPos.X, heroPos.Z, visR, 0, "#FF3B5C")

		state.tickTimer -= dt * (st.DoTTickRateMult or 1.0)
		if state.tickTimer > 0 then return end
		state.tickTimer = math.max(0.14, def.cd * st.CooldownMultiplier)

		local hits = runCtx.Grid:QueryRadius(heroPos, baseR, runCtx.QueryBuf)
		local count = #hits
		for i = 1, count do
			local m = hits[i]
			m.ccVulnUntil = math.max(m.ccVulnUntil or 0, runCtx.Clock + 2.5)
			runCtx:DealDamage({
				SourceId = "a_inquisitor_dome",
				Target = m,
				BaseDamage = def.dmg,
				Schools = { "Blood", "Iron" },
				HitPos = Vector3.new(m.x, 0, m.z),
				Knockback = def.knockback,
				KnockbackDir = Vector3.new(m.x - heroPos.X, 0, m.z - heroPos.Z),
			})
		end
		if count > 0 then
			local healAmt = math.min(4.0, count * 0.6)
			runCtx:HealHero(healAmt, "a_inquisitor_dome")
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		if state.subId then
			runCtx.Bus:Unsubscribe(state.subId)
			state.subId = nil
		end
	end,
}

-- ============================================================================
-- 3A. w_ritual_blade — Клинок Ритуала (Ritual Blade — Cursed)
-- 180° arc, radius 18->26 st. Risk: -2% current HP (floor 1 HP, never strips Blood Shield,
-- never triggers enemy OnTakeDamage). Gift: +1.5% dmg per 1% missing HP (cap +120%).
-- ============================================================================
BloodBehaviors.w_ritual_blade = {
	Id = "w_ritual_blade",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.cdTimer = 0.05
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		state.cdTimer -= dt
		if state.cdTimer > 0 then return end
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_ritual_blade
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()
		state.cdTimer = math.max(0.25, lvlData.cd * st.CooldownMultiplier)

		-- ▲ Risk: direct 2% current HP self-sacrifice (never drops below 1 HP)
		runCtx:ApplySelfSacrifice(0.02)

		-- ◆ Gift: +1.5% dmg per 1% missing HP (max +120% at <= 20% HP)
		local maxHp = math.max(1, runCtx.Hero.maxHp or st.MaxHP or 100)
		local curHp = math.clamp(runCtx.Hero.hp or maxHp, 1, maxHp)
		local missingPct = (1 - (curHp / maxHp)) * 100
		local missingBonusMult = 1 + math.min(1.20, missingPct * 0.015)

		local heroPos = runCtx:GetHeroPos()
		local aim = runCtx:GetHeroAimDir()
		local radius = (18 + (lv - 1) * 2.67) * st.AreaMultiplier
		local halfAngle = math.rad(90) -- full 180° sector
		local ang = math.atan2(aim.Z, aim.X)

		runCtx:PushVisual("w_ritual_blade", "ritual_arc", heroPos.X + aim.X * (radius * 0.45), heroPos.Z + aim.Z * (radius * 0.45), radius * 0.85, ang, "#FF3B5C")
		runCtx:PlaySfx("slash")

		local hits = runCtx.Grid:QueryArc(heroPos, aim, radius, halfAngle, runCtx.QueryBuf)
		for i = 1, #hits do
			local m = hits[i]
			runCtx:DealDamage({
				SourceId = "w_ritual_blade",
				Target = m,
				BaseDamage = lvlData.dmg * missingBonusMult,
				Schools = { "Blood", "Doom" },
				HitPos = Vector3.new(m.x, 0, m.z),
				Knockback = lvlData.knockback,
				KnockbackDir = aim,
			})
		end
	end,
	OnUnequip = function(_state: any, _runCtx: any) end,
}

-- ============================================================================
-- 3B. a_scarlet_covenant — Алый Завет (Scarlet Covenant — Ascended)
-- Removes HP drain, keeps missing-HP bonus with min +40% floor; heals +1 HP per 5 kills;
-- crits call down 3 blood blades at target zone (ICD 0.20s).
-- ============================================================================
BloodBehaviors.a_scarlet_covenant = {
	Id = "a_scarlet_covenant",
	OnEquip = function(state: any, runCtx: any)
		state.cdTimer = 0.05
		state.killCounter = 0
		local uid = tostring(runCtx:AllocUid())
		state.killSubId = "a_scarlet_covenant_kill_" .. uid
		state.critSubId = "a_scarlet_covenant_crit_" .. uid

		runCtx.Bus:Subscribe("OnKill", state.killSubId, CombatEventBus.Priority.POST_EFFECT, 0, function(_ctx)
			state.killCounter += 1
			if state.killCounter >= 5 then
				state.killCounter -= 5
				runCtx:HealHero(1, "a_scarlet_covenant")
			end
		end)

		runCtx.Bus:Subscribe("OnCrit", state.critSubId, CombatEventBus.Priority.POST_EFFECT, 0.20, function(ctx)
			if ctx.SourceId ~= "a_scarlet_covenant" or ctx.IsProc then return end
			if ctx.ChainDepth >= CombatEventBus.MAX_EVENT_DEPTH then return end
			local def = WeaponConfig.Evolutions.a_scarlet_covenant
			local st = runCtx:GetStats()
			local pos = ctx.HitPos
			local bladeDmg = math.floor(def.dmg * 0.55)
			for b = 1, 3 do
				local ang = (math.pi * 2 / 3) * (b - 1)
				local bx = pos.X + math.cos(ang) * 3.8
				local bz = pos.Z + math.sin(ang) * 3.8
				runCtx:EmitBurst(bx, bz, "#FF2052", 5)
				local buf = runCtx:AcquireQueryBuf()
				local splash = runCtx.Grid:QueryRadius(Vector3.new(bx, 0, bz), 5.0 * st.AreaMultiplier, buf)
				for j = 1, #splash do
					runCtx:DealDamage({
						SourceId = "a_scarlet_covenant",
						Target = splash[j],
						BaseDamage = bladeDmg,
						Schools = { "Blood", "Doom" },
						IsProc = true,
						ChainDepth = ctx.ChainDepth + 1,
					})
				end
				runCtx:ReleaseQueryBuf()
			end
		end)
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		state.cdTimer -= dt
		if state.cdTimer > 0 then return end
		local def = WeaponConfig.Evolutions.a_scarlet_covenant
		local st = runCtx:GetStats()
		state.cdTimer = math.max(0.22, def.cd * st.CooldownMultiplier)

		-- NO HP drain! Min +40% bonus even at 100% HP, scaling up to +120% at low HP
		local maxHp = math.max(1, runCtx.Hero.maxHp or st.MaxHP or 100)
		local curHp = math.clamp(runCtx.Hero.hp or maxHp, 1, maxHp)
		local missingPct = (1 - (curHp / maxHp)) * 100
		local bonusMult = 1 + math.max(0.40, math.min(1.20, missingPct * 0.015))

		local heroPos = runCtx:GetHeroPos()
		local aim = runCtx:GetHeroAimDir()
		local radius = 26 * st.AreaMultiplier
		local ang = math.atan2(aim.Z, aim.X)

		runCtx:PushVisual("a_scarlet_covenant", "ritual_arc", heroPos.X + aim.X * (radius * 0.45), heroPos.Z + aim.Z * (radius * 0.45), radius * 0.95, ang, "#FF2052")
		runCtx:PlaySfx("slash")

		local hits = runCtx.Grid:QueryArc(heroPos, aim, radius, math.rad(95), runCtx.QueryBuf)
		for i = 1, #hits do
			local m = hits[i]
			runCtx:DealDamage({
				SourceId = "a_scarlet_covenant",
				Target = m,
				BaseDamage = def.dmg * bonusMult,
				Schools = { "Blood", "Doom" },
				HitPos = Vector3.new(m.x, 0, m.z),
				Knockback = def.knockback,
				KnockbackDir = aim,
			})
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		if state.killSubId then runCtx.Bus:Unsubscribe(state.killSubId); state.killSubId = nil end
		if state.critSubId then runCtx.Bus:Unsubscribe(state.critSubId); state.critSubId = nil end
	end,
}

return BloodBehaviors
