--!strict
--!optimize 2
-- DuskBehaviors.luau
-- Stage 4 (Batch C — School 5: Dusk):
--   13) w_dusk_stilettos   -> a_wraith_barrage
--   14) w_reapers_crescent -> a_ossuary_scythe
--   15) w_assassins_shade  -> a_legion_shades
-- Zero linear mob scans (SpatialGrid only), ObjectPool reuse, clean OnUnequip.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")

local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local CombatEventBus = require(Systems:WaitForChild("CombatEventBus"))

local DuskBehaviors = {}

local function releaseList(list: { any }?, pool: any)
	if not list then return end
	for i = #list, 1, -1 do
		pool:Release(list[i])
		list[i] = nil
	end
end

local function spawnStiletto(
	runCtx: any, list: { any }, weaponId: string, asciiId: string,
	x: number, z: number, ang: number, speed: number, dmg: number, pierce: number,
	life: number, kb: number, ricochetsLeft: number, isProc: boolean, chainDepth: number
)
	if #list >= 88 then return end
	local p = runCtx.ProjPool:Acquire()
	p.weaponId = weaponId
	p.asciiId = asciiId
	p.x = x
	p.z = z
	p.vx = math.cos(ang) * speed
	p.vz = math.sin(ang) * speed
	p.ang = ang
	p.speed = speed
	p.age = 0
	p.life = life
	p.dmg = dmg
	p.pierce = pierce
	p.kb = kb
	p.ricochetsLeft = ricochetsLeft
	p.bounceMult = 1.0
	p.isProc = isProc
	p.chainDepth = chainDepth
	p.hitSet = p.hitSet or {}
	table.clear(p.hitSet)
	list[#list + 1] = p
end

local function stepStilettos(list: { any }, dt: number, runCtx: any, colorHex: string)
	local st = runCtx:GetStats()
	local rad = 2.0 * st.AreaMultiplier
	for i = #list, 1, -1 do
		local p = list[i]
		p.age += dt
		p.x += p.vx * dt
		p.z += p.vz * dt
		if p.age >= p.life or p.pierce <= 0 then
			runCtx.ProjPool:Release(p)
			table.remove(list, i)
		else
			runCtx:PushVisual(p.weaponId, p.asciiId, p.x, p.z, rad, p.ang, colorHex)
			local hits = runCtx.Grid:QueryRadius(Vector3.new(p.x, 0, p.z), rad, runCtx.QueryBuf)
			for h = 1, #hits do
				local m = hits[h]
				local k = m.uid or m
				if not p.hitSet[k] then
					p.hitSet[k] = true
					local res = runCtx:DealDamage({
						SourceId = p.weaponId,
						Target = m,
						BaseDamage = p.dmg * p.bounceMult,
						Schools = { "Dusk" },
						HitPos = Vector3.new(m.x, 0, m.z),
						IsProc = p.isProc,
						ChainDepth = p.chainDepth,
						Knockback = p.kb,
						KnockbackDir = Vector3.new(p.vx, 0, p.vz),
					})
					-- Wraith Barrage crit ricochet: up to 2 bounces, +15% dmg per bounce!
					if res.IsCrit and p.ricochetsLeft > 0 then
						local nextTarget = runCtx.Grid:QueryNearest(Vector3.new(m.x, 0, m.z), 28, p.hitSet)
						if nextTarget then
							p.ricochetsLeft -= 1
							p.bounceMult += 0.15
							local ang = math.atan2(nextTarget.z - p.z, nextTarget.x - p.x)
							p.ang = ang
							p.vx = math.cos(ang) * p.speed
							p.vz = math.sin(ang) * p.speed
							p.life = math.max(p.life, p.age + 0.65)
							runCtx:EmitBurst(m.x, m.z, "#C490FF", 4)
							break
						end
					end
					p.pierce -= 1
					if p.pierce <= 0 then break end
				end
			end
		end
	end
end

-- ============================================================================
-- 13A. w_dusk_stilettos — Стилеты Сумерек (Dusk Stilettos)
-- Rapid stream of 1->6 slender stilettos strictly along hero's facing/aim vector.
-- ============================================================================
DuskBehaviors.w_dusk_stilettos = {
	Id = "w_dusk_stilettos",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.cdTimer = 0.05
		state.queueRemaining = 0
		state.queueDelay = 0
		state.blades = {}
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_dusk_stilettos
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.16, lvlData.cd * st.CooldownMultiplier)
			state.queueRemaining = math.max(1, lvlData.amount + st.BonusProjectiles)
			state.queueDelay = 0
		end

		if state.queueRemaining > 0 then
			state.queueDelay -= dt
			if state.queueDelay <= 0 then
				state.queueDelay = 0.055
				state.queueRemaining -= 1
				local heroPos = runCtx:GetHeroPos()
				local aim = runCtx:GetHeroAimDir()
				local ang = math.atan2(aim.Z, aim.X) + (math.random() - 0.5) * 0.06
				spawnStiletto(
					runCtx, state.blades, "w_dusk_stilettos", "knife",
					heroPos.X, heroPos.Z, ang,
					lvlData.speed * st.ProjectileSpeedMult,
					lvlData.dmg, lvlData.pierce + st.PierceBonus,
					lvlData.duration * st.DurationMultiplier, lvlData.knockback,
					0, false, 0
				)
				runCtx:PlaySfx("slash")
			end
		end

		stepStilettos(state.blades, dt, runCtx, "#A76BFF")
	end,
	OnUnequip = function(state: any, runCtx: any)
		state.queueRemaining = 0
		releaseList(state.blades, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 13B. a_wraith_barrage — Шквал Призраков (Wraith Barrage — Ascended)
-- Relentless stream (0.18s CD); critical hits ricochet up to 2 times (+15%/bounce)!
-- ============================================================================
DuskBehaviors.a_wraith_barrage = {
	Id = "a_wraith_barrage",
	OnEquip = function(state: any, _runCtx: any)
		state.cdTimer = 0.04
		state.blades = {}
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_wraith_barrage
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.08, 0.18 * st.CooldownMultiplier)
			local count = math.max(1, def.amount + math.min(3, st.BonusProjectiles))
			local heroPos = runCtx:GetHeroPos()
			local aim = runCtx:GetHeroAimDir()
			local baseAng = math.atan2(aim.Z, aim.X)
			local spd = def.speed * st.ProjectileSpeedMult
			local life = def.duration * st.DurationMultiplier
			local pierce = def.pierce + st.PierceBonus

			for i = 1, count do
				local ang = baseAng + (i - (count + 1) * 0.5) * 0.08
				spawnStiletto(runCtx, state.blades, "a_wraith_barrage", "thousand_edge", heroPos.X, heroPos.Z, ang, spd, def.dmg, pierce, life, def.knockback, 2, false, 0)
			end
			runCtx:PlaySfx("slash")
		end

		stepStilettos(state.blades, dt, runCtx, "#C490FF")
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.blades, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 14A. w_reapers_crescent — Серп Жнеца (Reaper's Crescent)
-- Infinite pierce; 3-phase trajectory:
--   Phase 1: Fly forward 26 studs -> Phase 2: Hover 0.45s (3 rapid ticks) ->
--   Phase 3: Boomerang back through hero and continue behind hero!
-- ============================================================================
DuskBehaviors.w_reapers_crescent = {
	Id = "w_reapers_crescent",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.cdTimer = 0.05
		state.scythes = {}
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_reapers_crescent
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.35, lvlData.cd * st.CooldownMultiplier)
			local count = math.max(1, lvlData.amount + st.BonusProjectiles)
			local heroPos = runCtx:GetHeroPos()
			local nearest = runCtx.Grid:QueryNearest(heroPos, 48)
			local baseAng = if nearest then math.atan2(nearest.z - heroPos.Z, nearest.x - heroPos.X) else math.atan2(runCtx:GetHeroAimDir().Z, runCtx:GetHeroAimDir().X)
			local spd = lvlData.speed * st.ProjectileSpeedMult

			for i = 1, count do
				local ang = baseAng + (i - (count + 1) * 0.5) * 0.34
				local sc = runCtx.ProjPool:Acquire()
				sc.x = heroPos.X
				sc.z = heroPos.Z
				sc.dirX = math.cos(ang)
				sc.dirZ = math.sin(ang)
				sc.speed = spd
				sc.phase = 1 -- 1=outbound(26st), 2=hover(0.45s), 3=return past hero
				sc.traveled = 0
				sc.hoverTimer = 0.45
				sc.returnTimer = 1.6 * st.DurationMultiplier
				sc.hitCdMap = sc.hitCdMap or {}
				table.clear(sc.hitCdMap)
				sc.age = 0
				sc.radius = 3.2 * lvlData.area * st.AreaMultiplier
				sc.dmg = lvlData.dmg
				sc.kb = lvlData.knockback
				state.scythes[#state.scythes + 1] = sc
			end
			runCtx:PlaySfx("slash")
		end

		local scythes = state.scythes
		for i = #scythes, 1, -1 do
			local sc = scythes[i]
			sc.age += dt
			local expired = false

			if sc.phase == 1 then
				local step = sc.speed * dt
				sc.x += sc.dirX * step
				sc.z += sc.dirZ * step
				sc.traveled += step
				if sc.traveled >= 26 then
					sc.phase = 2
					sc.hoverTimer = 0.45
					table.clear(sc.hitCdMap)
				end
			elseif sc.phase == 2 then
				sc.hoverTimer -= dt
				if sc.hoverTimer <= 0 then
					sc.phase = 3
					local hp = runCtx:GetHeroPos()
					local dx, dz = hp.X - sc.x, hp.Z - sc.z
					local d = math.sqrt(dx * dx + dz * dz)
					if d > 0.1 then
						sc.dirX = dx / d
						sc.dirZ = dz / d
					else
						sc.dirX = -sc.dirX
						sc.dirZ = -sc.dirZ
					end
					table.clear(sc.hitCdMap)
				end
			else
				local step = sc.speed * 1.35 * dt
				sc.x += sc.dirX * step
				sc.z += sc.dirZ * step
				sc.returnTimer -= dt
				if sc.returnTimer <= 0 then
					expired = true
				end
			end

			if expired then
				runCtx.ProjPool:Release(sc)
				table.remove(scythes, i)
			else
				runCtx:PushVisual("w_reapers_crescent", "cross", sc.x, sc.z, sc.radius, sc.age * 16, "#A76BFF")
				local tickCd = if sc.phase == 2 then 0.15 else 0.35
				local hits = runCtx.Grid:QueryRadius(Vector3.new(sc.x, 0, sc.z), sc.radius, runCtx.QueryBuf)
				for h = 1, #hits do
					local m = hits[h]
					local k = m.uid or m
					if sc.age >= (sc.hitCdMap[k] or 0) then
						sc.hitCdMap[k] = sc.age + tickCd
						runCtx:DealDamage({
							SourceId = "w_reapers_crescent",
							Target = m,
							BaseDamage = sc.dmg,
							Schools = { "Dusk", "Crypt" },
							HitPos = Vector3.new(m.x, 0, m.z),
							Knockback = sc.kb,
							KnockbackDir = Vector3.new(sc.dirX, 0, sc.dirZ),
						})
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.scythes, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 14B. a_ossuary_scythe — Вихрь Костей (Ossuary Scythe — Ascended)
-- Giant spectral scythes expand outward along an Archimedean spiral across screen!
-- ============================================================================
DuskBehaviors.a_ossuary_scythe = {
	Id = "a_ossuary_scythe",
	OnEquip = function(state: any, _runCtx: any)
		state.cdTimer = 0.05
		state.scythes = {}
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_ossuary_scythe
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.30, def.cd * st.CooldownMultiplier)
			local count = math.max(2, def.amount + st.BonusProjectiles)
			local heroPos = runCtx:GetHeroPos()
			local life = def.duration * st.DurationMultiplier
			for i = 1, count do
				if #state.scythes >= 18 then break end
				local sc = runCtx.ProjPool:Acquire()
				sc.originX = heroPos.X
				sc.originZ = heroPos.Z
				sc.baseAngle = (math.pi * 2 / count) * (i - 1) + runCtx.Clock
				sc.theta = 0
				sc.age = 0
				sc.life = life
				sc.radius = 4.6 * st.AreaMultiplier
				sc.hitCdMap = sc.hitCdMap or {}
				table.clear(sc.hitCdMap)
				state.scythes[#state.scythes + 1] = sc
			end
			runCtx:PlaySfx("slash")
		end

		local scythes = state.scythes
		local angSpeed = 5.2 * st.ProjectileSpeedMult
		for i = #scythes, 1, -1 do
			local sc = scythes[i]
			sc.age += dt
			sc.theta += angSpeed * dt
			if sc.age >= sc.life then
				runCtx.ProjPool:Release(sc)
				table.remove(scythes, i)
			else
				-- Archimedean spiral: r = 3 + 3.2 * theta
				local rSpiral = (3.0 + 3.2 * sc.theta) * math.min(1.5, st.AreaMultiplier)
				local ang = sc.baseAngle + sc.theta
				local sx = sc.originX + math.cos(ang) * rSpiral
				local sz = sc.originZ + math.sin(ang) * rSpiral
				runCtx:PushVisual("a_ossuary_scythe", "heaven_sword", sx, sz, sc.radius, sc.age * 18, "#DFBFFF")
				local hits = runCtx.Grid:QueryRadius(Vector3.new(sx, 0, sz), sc.radius, runCtx.QueryBuf)
				for h = 1, #hits do
					local m = hits[h]
					local k = m.uid or m
					if sc.age >= (sc.hitCdMap[k] or 0) then
						sc.hitCdMap[k] = sc.age + 0.28
						runCtx:DealDamage({
							SourceId = "a_ossuary_scythe",
							Target = m,
							BaseDamage = def.dmg,
							BonusCritChance = def.bonusCrit or 0.30,
							Schools = { "Dusk", "Crypt" },
							HitPos = Vector3.new(m.x, 0, m.z),
							Knockback = def.knockback,
							KnockbackDir = Vector3.new(sx - sc.originX, 0, sz - sc.originZ),
						})
					end
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		releaseList(state.scythes, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 15A. w_assassins_shade — Тень Убийцы (Assassin's Shade — Mythic)
-- Max doubles 1->2, life 3.0->4.5s, 55%->80% of hero's primary weapon damage.
-- Spawns on OnDash(Start) OR automatically every 4.0s (safe when Dash is disabled!).
-- ============================================================================
local function getPrimaryWeaponBaseDmg(runCtx: any): number
	local hero = runCtx.Hero
	if hero and hero.weapons and #hero.weapons > 0 then
		for _, ws in ipairs(hero.weapons) do
			if ws.id ~= "w_assassins_shade" and ws.id ~= "a_legion_shades" then
				local def = WeaponConfig.getWeaponDef(ws.id)
				if def then
					local ld = (def.levels and def.levels[ws.lv or 1]) or def
					return math.max(20, ld.dmg or 35)
				end
			end
		end
	end
	return 45
end

DuskBehaviors.w_assassins_shade = {
	Id = "w_assassins_shade",
	OnEquip = function(state: any, runCtx: any)
		state.level = state.lv or 1
		state.autoTimer = 4.0
		state.shades = {}
		state.subId = "w_assassins_shade_dash_" .. tostring(runCtx:AllocUid())

		local function spawnOneShade(x: number, z: number)
			local lv = state.level or state.lv or 1
			local st = runCtx:GetStats()
			local maxShades = (if lv >= 3 then 2 else 1) + (st.ExtraSummons or 0)
			while #state.shades >= maxShades do
				runCtx.ProjPool:Release(state.shades[1])
				table.remove(state.shades, 1)
			end
			local sh = runCtx.ProjPool:Acquire()
			sh.x = x
			sh.z = z
			sh.age = 0
			sh.life = (3.0 + (lv - 1) * 0.5) * st.DurationMultiplier * (st.SummonDurationMult or 1.0)
			sh.attackTimer = 0.15
			state.shades[#state.shades + 1] = sh
			runCtx:EmitBurst(x, z, "#A76BFF", 5)
		end
		state._spawnOneShade = spawnOneShade

		runCtx.Bus:Subscribe("OnDash", state.subId, CombatEventBus.Priority.POST_EFFECT, 0, function(ctx)
			if ctx.Phase == "Start" then
				spawnOneShade(ctx.StartPos.X, ctx.StartPos.Z)
			end
		end)
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local st = runCtx:GetStats()
		local copyPct = 0.55 + (lv - 1) * 0.0833 -- 55% -> 80%
		local atkDmg = getPrimaryWeaponBaseDmg(runCtx) * copyPct * (st.SummonDamageMult or 1.0)

		-- Step existing shades first so newly spawned shades never expire on their spawn tick
		local shades = state.shades
		for i = #shades, 1, -1 do
			local sh = shades[i]
			sh.age += dt
			if sh.age >= sh.life then
				runCtx.ProjPool:Release(sh)
				table.remove(shades, i)
			else
				runCtx:PushVisual("w_assassins_shade", "shadow_clone", sh.x, sh.z, 3.6, 0, "#A76BFF")
				sh.attackTimer -= dt
				if sh.attackTimer <= 0 then
					sh.attackTimer = math.max(0.22, 0.65 * st.CooldownMultiplier)
					local target = runCtx.Grid:QueryNearest(Vector3.new(sh.x, 0, sh.z), 24)
					if target then
						local dir = Vector3.new(target.x - sh.x, 0, target.z - sh.z)
						local ang = math.atan2(dir.Z, dir.X)
						runCtx:PushVisual("w_assassins_shade", "whip", sh.x + math.cos(ang) * 5, sh.z + math.sin(ang) * 5, 6.5, ang, "#A76BFF")
						local hits = runCtx.Grid:QueryArc(Vector3.new(sh.x, 0, sh.z), dir, 12 * st.AreaMultiplier, math.rad(55), runCtx.QueryBuf)
						for h = 1, #hits do
							runCtx:DealDamage({
								SourceId = "w_assassins_shade",
								Target = hits[h],
								BaseDamage = atkDmg,
								Schools = { "Dusk", "Blood" },
								HitPos = Vector3.new(hits[h].x, 0, hits[h].z),
								CanCritOverride = if st.SummonsInheritCrit then nil else false,
							})
						end
					end
				end
			end
		end

		-- Auto-spawn fallback every 4.0s (guaranteed to work even with v_immovable_bastion!)
		state.autoTimer -= dt
		if state.autoTimer <= 0 then
			state.autoTimer = 4.0
			local hp = runCtx:GetHeroPos()
			state._spawnOneShade(hp.X - (runCtx.Hero.facing or 1) * 4, hp.Z)
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		if state.subId then runCtx.Bus:Unsubscribe(state.subId); state.subId = nil end
		releaseList(state.shades, runCtx.ProjPool)
	end,
}

-- ============================================================================
-- 15B. a_legion_shades — Легион Теней (Legion of Shades — Ascended)
-- Up to 3 active doubles (85% dmg); on expiry each explodes into 8 shadow stilettos!
-- ============================================================================
DuskBehaviors.a_legion_shades = {
	Id = "a_legion_shades",
	OnEquip = function(state: any, runCtx: any)
		state.autoTimer = 3.0
		state.shades = {}
		state.burstBlades = {}
		state.subId = "a_legion_shades_dash_" .. tostring(runCtx:AllocUid())

		local function explodeShade(x: number, z: number)
			local st = runCtx:GetStats()
			local dmg = getPrimaryWeaponBaseDmg(runCtx) * 0.85 * (st.SummonDamageMult or 1.0)
			runCtx:EmitBurst(x, z, "#C490FF", 8)
			for k = 1, 8 do
				local ang = (math.pi * 2 / 8) * (k - 1)
				spawnStiletto(runCtx, state.burstBlades, "a_legion_shades", "thousand_edge", x, z, ang, 62 * st.ProjectileSpeedMult, dmg, 3 + st.PierceBonus, 1.3, 5.0, 0, true, 1)
			end
		end
		state._explodeShade = explodeShade

		local function spawnShade(x: number, z: number)
			local st = runCtx:GetStats()
			local maxShades = 3 + (st.ExtraSummons or 0)
			while #state.shades >= maxShades do
				local old = state.shades[1]
				explodeShade(old.x, old.z)
				runCtx.ProjPool:Release(old)
				table.remove(state.shades, 1)
			end
			local sh = runCtx.ProjPool:Acquire()
			sh.x = x
			sh.z = z
			sh.age = 0
			sh.life = 5.0 * st.DurationMultiplier * (st.SummonDurationMult or 1.0)
			sh.attackTimer = 0.12
			state.shades[#state.shades + 1] = sh
		end
		state._spawnShade = spawnShade

		runCtx.Bus:Subscribe("OnDash", state.subId, CombatEventBus.Priority.POST_EFFECT, 0, function(ctx)
			if ctx.Phase == "Start" then
				spawnShade(ctx.StartPos.X, ctx.StartPos.Z)
			end
		end)
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local st = runCtx:GetStats()
		local atkDmg = getPrimaryWeaponBaseDmg(runCtx) * 0.85 * (st.SummonDamageMult or 1.0)

		-- Step existing burst blades first so freshly burst stilettos survive their spawn frame
		stepStilettos(state.burstBlades, dt, runCtx, "#C490FF")

		local shades = state.shades
		for i = #shades, 1, -1 do
			local sh = shades[i]
			sh.age += dt
			if sh.age >= sh.life then
				state._explodeShade(sh.x, sh.z)
				runCtx.ProjPool:Release(sh)
				table.remove(shades, i)
			else
				runCtx:PushVisual("a_legion_shades", "shadow_clone", sh.x, sh.z, 4.2, 0, "#C490FF")
				sh.attackTimer -= dt
				if sh.attackTimer <= 0 then
					sh.attackTimer = math.max(0.20, 0.55 * st.CooldownMultiplier)
					local target = runCtx.Grid:QueryNearest(Vector3.new(sh.x, 0, sh.z), 26)
					if target then
						local dir = Vector3.new(target.x - sh.x, 0, target.z - sh.z)
						local hits = runCtx.Grid:QueryArc(Vector3.new(sh.x, 0, sh.z), dir, 14 * st.AreaMultiplier, math.rad(65), runCtx.QueryBuf)
						for h = 1, #hits do
							runCtx:DealDamage({
								SourceId = "a_legion_shades",
								Target = hits[h],
								BaseDamage = atkDmg,
								Schools = { "Dusk", "Blood" },
								HitPos = Vector3.new(hits[h].x, 0, hits[h].z),
								CanCritOverride = if st.SummonsInheritCrit then nil else false,
							})
						end
					end
				end
			end
		end

		state.autoTimer -= dt
		if state.autoTimer <= 0 then
			state.autoTimer = 3.0
			local hp = runCtx:GetHeroPos()
			state._spawnShade(hp.X - (runCtx.Hero.facing or 1) * 5, hp.Z + (math.random() - 0.5) * 4)
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		if state.subId then runCtx.Bus:Unsubscribe(state.subId); state.subId = nil end
		releaseList(state.shades, runCtx.ProjPool)
		releaseList(state.burstBlades, runCtx.ProjPool)
	end,
}

return DuskBehaviors
