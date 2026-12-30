--!strict
--!optimize 2
-- DoomBehaviors.luau
-- Stage 4 (Batch C — School 6: Doom):
--   16) w_vial_pestilence -> a_miasma_font
--   17) w_vespers_bell    -> a_requiem_toll
--   18) w_heretics_chains -> a_abyssal_fetters
-- Zero linear mob scans (SpatialGrid only), ObjectPool reuse, strict loop-free chains & Doom spread.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")

local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local CombatEventBus = require(Systems:WaitForChild("CombatEventBus"))

local DoomBehaviors = {}

local function releaseList(list: { any }?, pool: any)
	if not list then return end
	for i = #list, 1, -1 do
		pool:Release(list[i])
		list[i] = nil
	end
end

-- ============================================================================
-- 16A. w_vial_pestilence — Фиал Мора (Vial of Pestilence)
-- Throws 1->5 flasks creating bubbling Plague pools (radius 8->13 st, dur 3.5->5.0s, tick 0.4s).
-- ============================================================================
DoomBehaviors.w_vial_pestilence = {
	Id = "w_vial_pestilence",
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
		local def = WeaponConfig.Weapons.w_vial_pestilence
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.45, lvlData.cd * st.CooldownMultiplier)
			local count = math.max(1, lvlData.amount + st.BonusProjectiles)
			local heroPos = runCtx:GetHeroPos()
			local poolRadius = (8 + (lv - 1) * 0.71) * st.AreaMultiplier
			local poolLife = lvlData.duration * st.DurationMultiplier

			for i = 1, count do
				if #state.pools >= 28 then break end
				local ang = (math.pi * 2 / count) * (i - 1) + runCtx.Clock * 0.7
				local dist = 10 + (i % 3) * 5
				local p = runCtx.ProjPool:Acquire()
				p.x = heroPos.X + math.cos(ang) * dist
				p.z = heroPos.Z + math.sin(ang) * dist
				p.radius = poolRadius
				p.age = 0
				p.life = poolLife
				p.tickTimer = 0.05
				p.dmg = lvlData.dmg
				state.pools[#state.pools + 1] = p
				runCtx:EmitBurst(p.x, p.z, "#7FB069", 4)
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
				runCtx:PushVisual("w_vial_pestilence", "water", p.x, p.z, p.radius, 0, "#7FB069")
				p.tickTimer -= dt * (st.DoTTickRateMult or 1.0)
				if p.tickTimer <= 0 then
					p.tickTimer = 0.40
					local hits = runCtx.Grid:QueryRadius(Vector3.new(p.x, 0, p.z), p.radius, runCtx.QueryBuf)
					for h = 1, #hits do
						runCtx:DealDamage({
							SourceId = "w_vial_pestilence",
							Target = hits[h],
							BaseDamage = p.dmg,
							Schools = { "Doom" },
							HitPos = Vector3.new(hits[h].x, 0, hits[h].z),
							StatusToApply = { { Status = "Plague", Stacks = 1 } },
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
-- 16B. a_miasma_font — Купель Миазмов (Miasma Font — Ascended)
-- +45% wider pools, drift toward hero at 40% hero speed, gently pull regular foes
-- inward, and shred -25% armor!
-- ============================================================================
DoomBehaviors.a_miasma_font = {
	Id = "a_miasma_font",
	OnEquip = function(state: any, _runCtx: any)
		state.cdTimer = 0.05
		state.pools = {}
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_miasma_font
		local st = runCtx:GetStats()
		local heroPos = runCtx:GetHeroPos()

		state.cdTimer -= dt
		if state.cdTimer <= 0 then
			state.cdTimer = math.max(0.40, def.cd * st.CooldownMultiplier)
			local count = math.max(2, def.amount + st.BonusProjectiles)
			local poolR = 13 * 1.45 * st.AreaMultiplier
			local poolLife = def.duration * st.DurationMultiplier
			for i = 1, count do
				if #state.pools >= 24 then break end
				local ang = (math.pi * 2 / count) * (i - 1) + runCtx.Clock * 0.5
				local p = runCtx.ProjPool:Acquire()
				p.x = heroPos.X + math.cos(ang) * 16
				p.z = heroPos.Z + math.sin(ang) * 16
				p.radius = poolR
				p.age = 0
				p.life = poolLife
				p.tickTimer = 0.05
				state.pools[#state.pools + 1] = p
			end
			runCtx:PlaySfx("spellcast")
		end

		local driftSpeed = 24 * st.MoveSpeedMultiplier * 0.40
		local pools = state.pools
		for i = #pools, 1, -1 do
			local p = pools[i]
			p.age += dt
			if p.age >= p.life then
				runCtx.ProjPool:Release(p)
				table.remove(pools, i)
			else
				-- Follow hero smoothly at 40% hero speed
				local hdx, hdz = heroPos.X - p.x, heroPos.Z - p.z
				local hd = math.sqrt(hdx * hdx + hdz * hdz)
				if hd > 4.0 then
					p.x += (hdx / hd) * driftSpeed * dt
					p.z += (hdz / hd) * driftSpeed * dt
				end
				runCtx:PushVisual("a_miasma_font", "la_borra", p.x, p.z, p.radius, 0, "#4CC9B0")

				local hits = runCtx.Grid:QueryRadius(Vector3.new(p.x, 0, p.z), p.radius, runCtx.QueryBuf)
				-- Gentle inward pull for regular mobs
				for h = 1, #hits do
					local m = hits[h]
					if not m.isBoss and not m.IsBoss and m.flags ~= 2 then
						local dx, dz = p.x - m.x, p.z - m.z
						local d = math.sqrt(dx * dx + dz * dz)
						if d > 1.2 then
							local pull = math.min(d - 0.8, 7.5 * dt)
							m.x += (dx / d) * pull
							m.z += (dz / d) * pull
						end
					end
				end

				p.tickTimer -= dt * (st.DoTTickRateMult or 1.0)
				if p.tickTimer <= 0 then
					p.tickTimer = 0.38
					for h = 1, #hits do
						runCtx:DealDamage({
							SourceId = "a_miasma_font",
							Target = hits[h],
							BaseDamage = def.dmg,
							IgnoreArmorPercent = 0.25,
							Schools = { "Doom" },
							HitPos = Vector3.new(hits[h].x, 0, hits[h].z),
							StatusToApply = { { Status = "Plague", Stacks = 2 } },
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
-- 17A. w_vespers_bell — Колокол Заупокоя (Vespers Bell)
-- Expanding toll wave (24->36 st, 20->52 dmg) afflicting Doom (+20% dmg + 25% MaxHP blast).
-- ============================================================================
DoomBehaviors.w_vespers_bell = {
	Id = "w_vespers_bell",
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
		local def = WeaponConfig.Weapons.w_vespers_bell
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()
		state.cdTimer = math.max(0.65, lvlData.cd * st.CooldownMultiplier)

		local heroPos = runCtx:GetHeroPos()
		local radius = (24 + (lv - 1) * 2.4) * st.AreaMultiplier
		runCtx:PushVisual("w_vespers_bell", "bell_wave", heroPos.X, heroPos.Z, radius, 0, "#F5B942")
		runCtx:EmitBurst(heroPos.X, heroPos.Z, "#F5B942", 8)
		runCtx:PlaySfx("chestJackpot")

		local hits = runCtx.Grid:QueryRadius(heroPos, radius, runCtx.QueryBuf)
		for i = 1, #hits do
			local m = hits[i]
			runCtx:DealDamage({
				SourceId = "w_vespers_bell",
				Target = m,
				BaseDamage = lvlData.dmg,
				Schools = { "Doom", "Crypt" },
				HitPos = Vector3.new(m.x, 0, m.z),
				Knockback = lvlData.knockback,
				KnockbackDir = Vector3.new(m.x - heroPos.X, 0, m.z - heroPos.Z),
				StatusToApply = { { Status = "Doom", Stacks = 1, Duration = 5.0 } },
			})
		end
	end,
	OnUnequip = function(_state: any, _runCtx: any) end,
}

-- ============================================================================
-- 17B. a_requiem_toll — Набат Конца (Requiem Toll — Ascended)
-- Any doomed foe's death spreads Doom to all survivors within blast radius (ChainDepth <= 3)!
-- ============================================================================
DoomBehaviors.a_requiem_toll = {
	Id = "a_requiem_toll",
	OnEquip = function(state: any, runCtx: any)
		state.cdTimer = 0.05
		state.subId = "a_requiem_toll_spread_" .. tostring(runCtx:AllocUid())

		runCtx.Bus:Subscribe("OnKill", state.subId, CombatEventBus.Priority.POST_EFFECT, 0.06, function(ctx)
			if not ctx.ActiveStatuses or (ctx.ActiveStatuses.Doom or 0) <= 0 then return end
			if ctx.ChainDepth >= CombatEventBus.MAX_EVENT_DEPTH then return end
			local def = WeaponConfig.Evolutions.a_requiem_toll
			local st = runCtx:GetStats()
			local spreadR = 12 * st.AreaMultiplier
			local buf = runCtx:AcquireQueryBuf()
			local survivors = runCtx.Grid:QueryRadius(ctx.KillPos, spreadR, buf)
			for i = 1, #survivors do
				runCtx:ApplyStatus({
					Target = survivors[i],
					Status = "Doom",
					Stacks = 1,
					Duration = 5.0,
					BaseHitDamage = def.dmg,
					SourceId = "a_requiem_toll",
					IsProc = true,
					ChainDepth = ctx.ChainDepth + 1,
				})
			end
			runCtx:ReleaseQueryBuf()
		end)
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		state.cdTimer -= dt
		if state.cdTimer > 0 then return end
		local def = WeaponConfig.Evolutions.a_requiem_toll
		local st = runCtx:GetStats()
		state.cdTimer = math.max(0.55, def.cd * st.CooldownMultiplier)

		local heroPos = runCtx:GetHeroPos()
		local radius = 38 * st.AreaMultiplier
		runCtx:PushVisual("a_requiem_toll", "bell_wave", heroPos.X, heroPos.Z, radius, 0, "#FFE49E")
		runCtx:EmitBurst(heroPos.X, heroPos.Z, "#FFE49E", 10)
		runCtx:PlaySfx("chestJackpot")

		local hits = runCtx.Grid:QueryRadius(heroPos, radius, runCtx.QueryBuf)
		for i = 1, #hits do
			local m = hits[i]
			runCtx:DealDamage({
				SourceId = "a_requiem_toll",
				Target = m,
				BaseDamage = def.dmg,
				Schools = { "Doom", "Crypt" },
				HitPos = Vector3.new(m.x, 0, m.z),
				Knockback = def.knockback,
				KnockbackDir = Vector3.new(m.x - heroPos.X, 0, m.z - heroPos.Z),
				StatusToApply = { { Status = "Doom", Stacks = 1, Duration = 5.0 } },
			})
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		if state.subId then runCtx.Bus:Unsubscribe(state.subId); state.subId = nil end
	end,
}

-- ============================================================================
-- 18A. w_heretics_chains — Цепи Еретика (Heretic's Chains)
-- Tethers 2->5 foes within 22 st (tick 0.35s, 14->38 dmg, -25% slow).
-- Snap (>28 st via Dash/move) or target death detonates chain for x3.0 tick AoE!
-- ============================================================================
local function detonateChain(runCtx: any, sourceId: string, x: number, z: number, snapDmg: number)
	local st = runCtx:GetStats()
	runCtx:EmitBurst(x, z, "#D93848", 6)
	local hits = runCtx.Grid:QueryRadius(Vector3.new(x, 0, z), 9.5 * st.AreaMultiplier, runCtx.AuxQueryBuf)
	for i = 1, #hits do
		runCtx:DealDamage({
			SourceId = sourceId,
			Target = hits[i],
			BaseDamage = snapDmg,
			Schools = { "Doom", "Blood" },
			IsProc = true,
			ChainDepth = 1,
		})
	end
end

DoomBehaviors.w_heretics_chains = {
	Id = "w_heretics_chains",
	OnEquip = function(state: any, _runCtx: any)
		state.level = state.lv or 1
		state.tickTimer = 0.10
		state.tethers = {}
		state.tetherMap = {}
	end,
	OnUpgrade = function(state: any, newLevel: number, _runCtx: any)
		state.level = newLevel
	end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local lv = state.level or state.lv or 1
		local def = WeaponConfig.Weapons.w_heretics_chains
		local lvlData = def.levels[math.clamp(lv, 1, def.maxLevel)]
		local st = runCtx:GetStats()
		local heroPos = runCtx:GetHeroPos()
		local maxChains = math.max(2, lvlData.amount + st.BonusProjectiles)
		local attachR = 22 * st.AreaMultiplier
		local snapR2 = (28 * st.AreaMultiplier) ^ 2
		local tickDmg = lvlData.dmg

		-- Validate existing chains (check death or snap > 28 studs!)
		local tethers = state.tethers
		for i = #tethers, 1, -1 do
			local m = tethers[i]
			local dead = m.isDead or m.IsDead or (m.hp ~= nil and m.hp <= 0)
			local dx, dz = m.x - heroPos.X, m.z - heroPos.Z
			local snapped = (dx * dx + dz * dz) > snapR2
			if dead or snapped then
				state.tetherMap[m] = nil
				table.remove(tethers, i)
				detonateChain(runCtx, "w_heretics_chains", m.x, m.z, tickDmg * 3.0)
			else
				runCtx:PushVisual("w_heretics_chains", "blood_chain", (heroPos.X + m.x) * 0.5, (heroPos.Z + m.z) * 0.5, math.sqrt(dx * dx + dz * dz) * 0.5, math.atan2(dz, dx), "#D93848")
			end
		end

		-- Acquire new targets up to maxChains
		while #tethers < maxChains do
			local cand = runCtx.Grid:QueryNearest(heroPos, attachR, state.tetherMap)
			if not cand then break end
			state.tetherMap[cand] = true
			tethers[#tethers + 1] = cand
		end

		-- Tick damage & -25% slow every 0.35s
		state.tickTimer -= dt * (st.DoTTickRateMult or 1.0)
		if state.tickTimer <= 0 then
			state.tickTimer = 0.35
			for i = #tethers, 1, -1 do
				local m = tethers[i]
				if not m.isDead and not m.IsDead then
					m.chainSlowUntil = math.max(m.chainSlowUntil or 0, runCtx.Clock + 0.50)
					runCtx:DealDamage({
						SourceId = "w_heretics_chains",
						Target = m,
						BaseDamage = tickDmg,
						Schools = { "Doom", "Blood" },
						HitPos = Vector3.new(m.x, 0, m.z),
					})
				end
			end
		end
	end,
	OnUnequip = function(state: any, _runCtx: any)
		if state.tethers then table.clear(state.tethers) end
		if state.tetherMap then table.clear(state.tetherMap) end
	end,
}

-- ============================================================================
-- 18B. a_abyssal_fetters — Кандалы Бездны (Abyssal Fetters — Ascended)
-- Up to 8 chains simultaneously; via OnHit subscription, 30% of ANY direct damage
-- dealt to one chained enemy is instantaneously echoed to ALL other chained foes
-- (IsProc = true, strictly NO infinite loop!).
-- ============================================================================
DoomBehaviors.a_abyssal_fetters = {
	Id = "a_abyssal_fetters",
	OnEquip = function(state: any, runCtx: any)
		state.tickTimer = 0.10
		state.tethers = {}
		state.tetherMap = {}
		state.subId = "a_abyssal_fetters_share_" .. tostring(runCtx:AllocUid())

		runCtx.Bus:Subscribe("OnHit", state.subId, CombatEventBus.Priority.POST_EFFECT, 0, function(ctx)
			-- Strict anti-loop guard: never echo proc/echo hits or exceed MAX_EVENT_DEPTH!
			if ctx.IsProc or ctx.IsDoT or ctx.ChainDepth >= CombatEventBus.MAX_EVENT_DEPTH then return end
			local victim = ctx.Target
			if not victim or not state.tetherMap[victim] then return end
			local echoDmg = math.max(1, math.floor((ctx.FinalDamage or ctx.BaseDamage or 0) * 0.30 + 0.5))
			local list = state.tethers
			for i = 1, #list do
				local other = list[i]
				if other ~= victim and not other.isDead and not other.IsDead and (other.hp or 0) > 0 then
					runCtx:DealDamage({
						SourceId = "a_abyssal_fetters",
						Target = other,
						BaseDamage = echoDmg,
						Schools = { "Doom", "Blood" },
						HitPos = Vector3.new(other.x, 0, other.z),
						IsProc = true,
						ChainDepth = ctx.ChainDepth + 1,
					})
				end
			end
		end)
	end,
	OnUpgrade = function(_state: any, _newLevel: number, _runCtx: any) end,
	OnTick = function(state: any, dt: number, runCtx: any)
		local def = WeaponConfig.Evolutions.a_abyssal_fetters
		local st = runCtx:GetStats()
		local heroPos = runCtx:GetHeroPos()
		local maxChains = 8 + math.min(4, st.BonusProjectiles)
		local attachR = 26 * st.AreaMultiplier
		local snapR2 = (32 * st.AreaMultiplier) ^ 2

		local tethers = state.tethers
		for i = #tethers, 1, -1 do
			local m = tethers[i]
			local dead = m.isDead or m.IsDead or (m.hp ~= nil and m.hp <= 0)
			local dx, dz = m.x - heroPos.X, m.z - heroPos.Z
			local snapped = (dx * dx + dz * dz) > snapR2
			if dead or snapped then
				state.tetherMap[m] = nil
				table.remove(tethers, i)
				detonateChain(runCtx, "a_abyssal_fetters", m.x, m.z, def.dmg * 3.0)
			else
				runCtx:PushVisual("a_abyssal_fetters", "blood_chain", (heroPos.X + m.x) * 0.5, (heroPos.Z + m.z) * 0.5, math.sqrt(dx * dx + dz * dz) * 0.5, math.atan2(dz, dx), "#B56BFF")
			end
		end

		while #tethers < maxChains do
			local cand = runCtx.Grid:QueryNearest(heroPos, attachR, state.tetherMap)
			if not cand then break end
			state.tetherMap[cand] = true
			tethers[#tethers + 1] = cand
		end

		state.tickTimer -= dt * (st.DoTTickRateMult or 1.0)
		if state.tickTimer <= 0 then
			state.tickTimer = 0.30
			for i = #tethers, 1, -1 do
				local m = tethers[i]
				if not m.isDead and not m.IsDead then
					m.chainSlowUntil = math.max(m.chainSlowUntil or 0, runCtx.Clock + 0.50)
					runCtx:DealDamage({
						SourceId = "a_abyssal_fetters",
						Target = m,
						BaseDamage = def.dmg,
						Schools = { "Doom", "Blood" },
						HitPos = Vector3.new(m.x, 0, m.z),
						IsProc = true, -- tick itself doesn't trigger self-echo storm
						ChainDepth = 1,
					})
				end
			end
		end
	end,
	OnUnequip = function(state: any, runCtx: any)
		if state.subId then runCtx.Bus:Unsubscribe(state.subId); state.subId = nil end
		if state.tethers then table.clear(state.tethers) end
		if state.tetherMap then table.clear(state.tetherMap) end
	end,
}

return DoomBehaviors
