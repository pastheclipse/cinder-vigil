--!strict
--!optimize 2
-- StormBehaviors.luau
-- Stage 3 (Batch B — School 4: Storm):
--   10) w_herald_bolt    -> a_astral_verdict
--   11) w_tempest_signet -> a_heavens_scourge
--   12) w_tempest_spire  -> a_thunder_vault
-- Zero linear mob scans (SpatialGrid only), pooled entities, Storm 4 ChainTargetsBonus integrated.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))

local StormBehaviors = {}

local function releaseList(list: { any }?, pool: any)
	if not list then return end
	for i = #list, 1, -1 do
		pool:Release(list[i])
		list[i] = nil
	end
end

-- ============================================================================
-- 10A. w_herald_bolt — Стрела Вестника (Herald's Bolt)
-- Targets QueryNearest; 1->4 moonlit bolts with heavy knockback.
-- ============================================================================
StormBehaviors.w_herald_bolt = {
	Id = "w_herald_bolt",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.cdTimer = 0.05
		state.bolts = {}
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_herald_bolt
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.16, lvlData.cd * st.CooldownMultiplier)
			local count = math.max(1, lvlData.amount + st.BonusProjectiles)
			local heroPos = runCtx:GetHeroPos()
			local nearest = runCtx.Grid:QueryNearest(heroPos, 70)
			local baseAng: number
			if nearest then
				baseAng = math.atan2(nearest.z - heroPos.Z, nearest.x - heroPos.X)
			else
				local aim = runCtx:GetHeroAimDir()
				baseAng = math.atan2(aim.Z, aim.X)
			end
			local spd = lvlData.speed * st.ProjectileSpeedMult
			local pierce = lvlData.pierce + st.PierceBonus
			local life = lvlData.duration * st.DurationMultiplier

			for i = 1, count do
				local ang = baseAng + (i - (count + 1) * 0.5) * 0.14
				local b = runCtx.ProjPool:Acquire()
				b.x = heroPos.X
				b.z = heroPos.Z
				b.vx = math.cos(ang) * spd
				b.vz = math.sin(ang) * spd
				b.ang = ang
				b.age = 0
				b.life = life
				b.dmg = lvlData.dmg
				b.pierce = pierce
				b.kb = lvlData.knockback
				b.hitSet = b.hitSet or {}
				table.clear(b.hitSet)
				state.bolts[#state.bolts + 1] = b
			end
			runCtx:PlaySfx("laserZap")
		end

		local bolts = state.bolts
		local rad = 2.2 * lvlData.area * st.AreaMultiplier
		for i = #bolts, 1, -1 do
			local b = bolts[i]
			b.age += dt
			b.x += b.vx * dt
			b.z += b.vz * dt
			if b.age >= b.life or b.pierce <= 0 then
				runCtx.ProjPool:Release(b)
				table.remove(bolts, i)
			else
				runCtx:PushVisual("w_herald_bolt", "wand", b.x, b.z, rad, b.ang, "#6B8CFF")
				local hits = runCtx.Grid:QueryRadius(Vector3.new(b.x, 0, b.z), rad, runCtx.QueryBuf)
				for h = 1, #hits do
					local m = hits[h]
					local k = m.uid or m
					if not b.hitSet[k] then
						b.hitSet[k] = true
						runCtx:DealDamage({
							SourceId = "w_herald_bolt",
							Target = m,
							BaseDamage = b.dmg,
							Schools = { "Storm", "Dusk" },
							HitPos = Vector3.new(m.x, 0, m.z),
							Knockback = b.kb,
							KnockbackDir = Vector3.new(b.vx, 0, b.vz),
						})
						b.pierce -= 1
						if b.pierce <= 0 then break end
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.bolts, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 10B. a_astral_verdict — Приговор Звёзд (Astral Verdict — Ascended)
-- Relentless machine-gun stream of 3 moonlit lances, each exploding in a 6-stud AoE!
-- ============================================================================
StormBehaviors.a_astral_verdict = {
	Id = "a_astral_verdict",
	OnEquip = function(state: any, _runCtx: any)
		state.cdTimer = 0.05
		state.bolts = {}
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_astral_verdict
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.10, def.cd * st.CooldownMultiplier)
			local count = math.max(3, def.amount + st.BonusProjectiles)
			local heroPos = runCtx:GetHeroPos()
			local nearest = runCtx.Grid:QueryNearest(heroPos, 75)
			local baseAng = if nearest then math.atan2(nearest.z - heroPos.Z, nearest.x - heroPos.X) else math.atan2(runCtx:GetHeroAimDir().Z, runCtx:GetHeroAimDir().X)
			local spd = def.speed * st.ProjectileSpeedMult
			local pierce = def.pierce + st.PierceBonus
			local life = def.duration * st.DurationMultiplier

			for i = 1, count do
				if #state.bolts >= 72 then break end
				local ang = baseAng + (i - (count + 1) * 0.5) * 0.12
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
				state.bolts[#state.bolts + 1] = b
			end
			runCtx:PlaySfx("laserZap")
		end

		local bolts = state.bolts
		local hitR = 2.6 * st.AreaMultiplier
		local aoeR = 6.0 * st.AreaMultiplier
		for i = #bolts, 1, -1 do
			local b = bolts[i]
			b.age += dt
			b.x += b.vx * dt
			b.z += b.vz * dt
			if b.age >= b.life or b.pierce <= 0 then
				runCtx.ProjPool:Release(b)
				table.remove(bolts, i)
			else
				runCtx:PushVisual("a_astral_verdict", "holy_compiler", b.x, b.z, hitR, b.ang, "#88A8FF")
				local hits = runCtx.Grid:QueryRadius(Vector3.new(b.x, 0, b.z), hitR, runCtx.QueryBuf)
				for h = 1, #hits do
					local m = hits[h]
					local k = m.uid or m
					if not b.hitSet[k] then
						b.hitSet[k] = true
						runCtx:DealDamage({
							SourceId = "a_astral_verdict",
							Target = m,
							BaseDamage = def.dmg,
							Schools = { "Storm", "Dusk" },
							HitPos = Vector3.new(m.x, 0, m.z),
							Knockback = def.knockback,
							KnockbackDir = Vector3.new(b.vx, 0, b.vz),
						})
						-- 6-stud moonlit AoE explosion on impact
						runCtx:EmitBurst(m.x, m.z, "#88A8FF", 4)
						local splash = runCtx.Grid:QueryRadius(Vector3.new(m.x, 0, m.z), aoeR, runCtx.AuxQueryBuf)
						for s = 1, #splash do
							if splash[s] ~= m then
								runCtx:DealDamage({
									SourceId = "a_astral_verdict",
									Target = splash[s],
									BaseDamage = math.floor(def.dmg * 0.55),
									Schools = { "Storm", "Dusk" },
									IsProc = true,
									ChainDepth = 1,
								})
							end
						end
						b.pierce -= 1
						if b.pierce <= 0 then break end
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.bolts, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 11A. w_tempest_signet — Перстень Грозы (Tempest Signet)
-- 2->6 branching lightning strikes (AoE 7->11 st, Shock 0.25s) + Storm 4 chains!
-- ============================================================================
local function executeChainJumps(runCtx: any, sourceId: string, startPos: Vector3, jumpCount: number, dmg: number, exclude: { [any]: boolean })
	local curPos = startPos
	for _ = 1, jumpCount do
		local nextMob = runCtx.Grid:QueryNearest(curPos, 20, exclude)
		if not nextMob then break end
		exclude[nextMob] = true
		local nPos = Vector3.new(nextMob.x, 0, nextMob.z)
		runCtx:PushVisual(sourceId, "storm_arc", (curPos.X + nPos.X) * 0.5, (curPos.Z + nPos.Z) * 0.5, (nPos - curPos).Magnitude * 0.5, math.atan2(nPos.Z - curPos.Z, nPos.X - curPos.X), "#80D8FF")
		runCtx:DealDamage({
			SourceId = sourceId,
			Target = nextMob,
			BaseDamage = dmg,
			Schools = { "Storm" },
			HitPos = nPos,
			IsProc = true,
			ChainDepth = 1,
			StatusToApply = { { Status = "Shock", Duration = 0.25 } },
		})
		curPos = nPos
	end
end

StormBehaviors.w_tempest_signet = {
	Id = "w_tempest_signet",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.cdTimer = 0.05
		state.excludeScratch = {}
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		state.cdTimer -= dt
		if state.cdTimer > 0 then return end
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_tempest_signet
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()
		state.cdTimer = math.max(0.35, lvlData.cd * st.CooldownMultiplier)

		local heroPos = runCtx:GetHeroPos()
		local cands = runCtx.Grid:QueryRadius(heroPos, 48, runCtx.AuxQueryBuf)
		local count = math.max(1, lvlData.amount + st.BonusProjectiles)
		local aoeR = (7 + (lv - 1) * 0.67) * st.AreaMultiplier

		for i = 1, count do
			local tx, tz: number, number
			if #cands > 0 then
				local pick = cands[math.random(1, #cands)]
				tx, tz = pick.x, pick.z
			else
				tx = heroPos.X + (math.random() - 0.5) * 40
				tz = heroPos.Z + (math.random() - 0.5) * 32
			end
			runCtx:PushVisual("w_tempest_signet", "lightning", tx, tz, aoeR, 0, "#6B8CFF")
			runCtx:EmitBurst(tx, tz, "#6B8CFF", 5)

			table.clear(state.excludeScratch)
			local hits = runCtx.Grid:QueryRadius(Vector3.new(tx, 0, tz), aoeR, runCtx.QueryBuf)
			for h = 1, #hits do
				local m = hits[h]
				state.excludeScratch[m] = true
				runCtx:DealDamage({
					SourceId = "w_tempest_signet",
					Target = m,
					BaseDamage = lvlData.dmg,
					Schools = { "Storm" },
					HitPos = Vector3.new(m.x, 0, m.z),
					Knockback = lvlData.knockback,
					KnockbackDir = Vector3.new(m.x - tx, 0, m.z - tz),
					StatusToApply = { { Status = "Shock", Duration = 0.25 } },
				})
			end
			if (st.ChainTargetsBonus or 0) > 0 then
				executeChainJumps(runCtx, "w_tempest_signet", Vector3.new(tx, 0, tz), st.ChainTargetsBonus, math.floor(lvlData.dmg * 0.65), state.excludeScratch)
			end
		end
		runCtx:PlaySfx("lightning")
	end,
	OnUnequip = function(state: any, _runCtx: any)
		if state.excludeScratch then table.clear(state.excludeScratch) end
	end,
}

-- ============================================================================
-- 11B. a_heavens_scourge — Кара Небес (Heaven's Scourge — Ascended)
-- Double lightning strike (+35% stronger 2nd hit after 0.30s delay) + chains
-- across 4 (+ ChainTargetsBonus) nearest targets!
-- ============================================================================
StormBehaviors.a_heavens_scourge = {
	Id = "a_heavens_scourge",
	OnEquip = function(state: any, _runCtx: any)
		state.cdTimer = 0.05
		state.pendingSeconds = {}
		state.excludeScratch = {}
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_heavens_scourge
		local st = runCtx:GetStats()
		local aoeR = 11.5 * st.AreaMultiplier
		local chainCount = 4 + (st.ChainTargetsBonus or 0)

		local function strikePoint(tx: number, tz: number, dmg: number, doChains: boolean)
			runCtx:PushVisual("a_heavens_scourge", "storm_loop", tx, tz, aoeR, 0, "#80D8FF")
			runCtx:EmitBurst(tx, tz, "#80D8FF", 6)
			table.clear(state.excludeScratch)
			local hits = runCtx.Grid:QueryRadius(Vector3.new(tx, 0, tz), aoeR, runCtx.QueryBuf)
			for h = 1, #hits do
				local m = hits[h]
				state.excludeScratch[m] = true
				runCtx:DealDamage({
					SourceId = "a_heavens_scourge",
					Target = m,
					BaseDamage = dmg,
					Schools = { "Storm" },
					HitPos = Vector3.new(m.x, 0, m.z),
					Knockback = def.knockback,
					KnockbackDir = Vector3.new(m.x - tx, 0, m.z - tz),
					StatusToApply = { { Status = "Shock", Duration = 0.30 } },
				})
			end
			if doChains and chainCount > 0 then
				executeChainJumps(runCtx, "a_heavens_scourge", Vector3.new(tx, 0, tz), chainCount, math.floor(dmg * 0.70), state.excludeScratch)
			end
		end

		-- Step delayed 0.30s second strikes (+35% damage!)
		local pend = state.pendingSeconds
		for i = #pend, 1, -1 do
			local p = pend[i]
			p.timer -= dt
			if p.timer <= 0 then
				strikePoint(p.x, p.z, math.floor(def.dmg * 1.35), true)
				runCtx.ProjPool:Release(p)
				table.remove(pend, i)
			end
		end

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.30, def.cd * st.CooldownMultiplier)
			local heroPos = runCtx:GetHeroPos()
			local cands = runCtx.Grid:QueryRadius(heroPos, 52, runCtx.AuxQueryBuf)
			local count = math.max(1, def.amount + st.BonusProjectiles)

			for _ = 1, count do
				local tx, tz: number, number
				if #cands > 0 then
					local pick = cands[math.random(1, #cands)]
					tx, tz = pick.x, pick.z
				else
					tx = heroPos.X + (math.random() - 0.5) * 44
					tz = heroPos.Z + (math.random() - 0.5) * 36
				end
				strikePoint(tx, tz, def.dmg, true)

				local sec = runCtx.ProjPool:Acquire()
				sec.x = tx
				sec.z = tz
				sec.timer = 0.30
				pend[#pend + 1] = sec
			end
			runCtx:PlaySfx("lightning")
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.pendingSeconds, runCtx.ProjPool)
		if state.excludeScratch then table.clear(state.excludeScratch) end
	end,
}

-- ============================================================================
-- 12A. w_tempest_spire — Шпиль Бури (Tempest Spire)
-- 1->3 slow ball lightning spheres (life 4.5s) arcing every 0.25s to 3 (+ChainTargetsBonus)
-- nearest foes within 12 studs (18->46 dmg).
-- ============================================================================
StormBehaviors.w_tempest_spire = {
	Id = "w_tempest_spire",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.cdTimer = 0.05
		state.spheres = {}
		state.excludeScratch = {}
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_tempest_spire
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.5, lvlData.cd * st.CooldownMultiplier)
			local count = math.max(1, lvlData.amount + st.BonusProjectiles)
			local heroPos = runCtx:GetHeroPos()
			local aim = runCtx:GetHeroAimDir()
			local baseAng = math.atan2(aim.Z, aim.X)
			local spd = lvlData.speed * st.ProjectileSpeedMult

			for i = 1, count do
				if #state.spheres >= 12 then break end
				local ang = baseAng + (i - (count + 1) * 0.5) * 0.55
				local s = runCtx.ProjPool:Acquire()
				s.x = heroPos.X
				s.z = heroPos.Z
				s.vx = math.cos(ang) * spd
				s.vz = math.sin(ang) * spd
				s.age = 0
				s.life = 4.5 * st.DurationMultiplier
				s.arcTimer = 0.05
				state.spheres[#state.spheres + 1] = s
			end
			runCtx:PlaySfx("lightning")
		end

		local spheres = state.spheres
		local arcR = 12 * st.AreaMultiplier
		local arcTargets = 3 + (st.ChainTargetsBonus or 0)
		for i = #spheres, 1, -1 do
			local s = spheres[i]
			s.age += dt
			s.x += s.vx * dt
			s.z += s.vz * dt
			if s.age >= s.life then
				runCtx.ProjPool:Release(s)
				table.remove(spheres, i)
			else
				runCtx:PushVisual("w_tempest_spire", "storm_sphere", s.x, s.z, 3.6 * st.AreaMultiplier, s.age * 4, "#6B8CFF")
				s.arcTimer -= dt * (st.DoTTickRateMult or 1.0)
				if s.arcTimer <= 0 then
					s.arcTimer = 0.25
					table.clear(state.excludeScratch)
					local sPos = Vector3.new(s.x, 0, s.z)
					for _ = 1, arcTargets do
						local m = runCtx.Grid:QueryNearest(sPos, arcR, state.excludeScratch)
						if not m then break end
						state.excludeScratch[m] = true
						runCtx:DealDamage({
							SourceId = "w_tempest_spire",
							Target = m,
							BaseDamage = lvlData.dmg,
							Schools = { "Storm", "Ash" },
							HitPos = Vector3.new(m.x, 0, m.z),
							StatusToApply = { { Status = "Shock", Duration = 0.25 } },
						})
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.spheres, runCtx.ProjPool)
		if state.excludeScratch then table.clear(state.excludeScratch) end
	end,
}

-- ============================================================================
-- 12B. a_thunder_vault — Громовой Свод (Thunder Vault — Ascended)
-- Active ball lightning spheres automatically link via giant cutting electric arcs
-- (QuerySegment) dealing double damage (x2.0) + Shock to all foes crossing the line!
-- ============================================================================
StormBehaviors.a_thunder_vault = {
	Id = "a_thunder_vault",
	OnEquip = function(state: any, _runCtx: any)
		state.cdTimer = 0.05
		state.linkTickTimer = 0.25
		state.spheres = {}
		state.excludeScratch = {}
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_thunder_vault
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.45, def.cd * st.CooldownMultiplier)
			local count = math.max(2, def.amount + st.BonusProjectiles)
			local heroPos = runCtx:GetHeroPos()
			local aim = runCtx:GetHeroAimDir()
			local baseAng = math.atan2(aim.Z, aim.X)
			local spd = def.speed * st.ProjectileSpeedMult

			for i = 1, count do
				if #state.spheres >= 12 then break end
				local ang = baseAng + (i - (count + 1) * 0.5) * 0.72
				local s = runCtx.ProjPool:Acquire()
				s.x = heroPos.X
				s.z = heroPos.Z
				s.vx = math.cos(ang) * spd
				s.vz = math.sin(ang) * spd
				s.age = 0
				s.life = def.duration * st.DurationMultiplier
				s.arcTimer = 0.05
				state.spheres[#state.spheres + 1] = s
			end
			runCtx:PlaySfx("lightning")
		end

		local spheres = state.spheres
		local arcR = 14 * st.AreaMultiplier
		local arcTargets = 3 + (st.ChainTargetsBonus or 0)
		for i = #spheres, 1, -1 do
			local s = spheres[i]
			s.age += dt
			s.x += s.vx * dt
			s.z += s.vz * dt
			if s.age >= s.life then
				runCtx.ProjPool:Release(s)
				table.remove(spheres, i)
			else
				runCtx:PushVisual("a_thunder_vault", "storm_sphere", s.x, s.z, 4.4 * st.AreaMultiplier, s.age * 5, "#90B4FF")
				s.arcTimer -= dt * (st.DoTTickRateMult or 1.0)
				if s.arcTimer <= 0 then
					s.arcTimer = 0.25
					table.clear(state.excludeScratch)
					local sPos = Vector3.new(s.x, 0, s.z)
					for _ = 1, arcTargets do
						local m = runCtx.Grid:QueryNearest(sPos, arcR, state.excludeScratch)
						if not m then break end
						state.excludeScratch[m] = true
						runCtx:DealDamage({
							SourceId = "a_thunder_vault",
							Target = m,
							BaseDamage = def.dmg,
							Schools = { "Storm", "Ash" },
							HitPos = Vector3.new(m.x, 0, m.z),
							StatusToApply = { { Status = "Shock", Duration = 0.30 } },
						})
					end
				end
			end
		end

		-- Giant cutting electric arcs connecting all active spheres (x2.0 damage + Shock!)
		state.linkTickTimer -= dt * (st.DoTTickRateMult or 1.0)
		local doLinkTick = (state.linkTickTimer <= 0)
		if doLinkTick then state.linkTickTimer = 0.25 end

		for i = 1, #spheres do
			local a = spheres[i]
			for j = i + 1, #spheres do
				local b = spheres[j]
				local dx, dz = b.x - a.x, b.z - a.z
				if dx * dx + dz * dz <= 48 * 48 then
					runCtx:PushVisual("a_thunder_vault", "storm_arc", (a.x + b.x) * 0.5, (a.z + b.z) * 0.5, math.sqrt(dx * dx + dz * dz) * 0.5, math.atan2(dz, dx), "#90B4FF")
					if doLinkTick then
						local hits = runCtx.Grid:QuerySegment(Vector3.new(a.x, 0, a.z), Vector3.new(b.x, 0, b.z), 4.0 * st.AreaMultiplier, runCtx.QueryBuf)
						for h = 1, #hits do
							runCtx:DealDamage({
								SourceId = "a_thunder_vault",
								Target = hits[h],
								BaseDamage = def.dmg * 2.0,
								Schools = { "Storm", "Ash" },
								IsProc = true,
								ChainDepth = 1,
								StatusToApply = { { Status = "Shock", Duration = 0.30 } },
							})
						end
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.spheres, runCtx.ProjPool)
		if state.excludeScratch then table.clear(state.excludeScratch) end
	end,
}

return StormBehaviors
