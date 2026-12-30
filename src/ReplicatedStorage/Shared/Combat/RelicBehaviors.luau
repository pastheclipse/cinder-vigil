--!strict
--!optimize 2
-- RelicBehaviors.luau
-- Passive stat compilation + reactive CombatEventBus triggers for all Relics.
-- Stage 2 (Batch A) fully implements all 6 Blood + Ash pair relics:
--   r_martyr_heart, r_crimson_chalice, r_vigil_candle, r_bell_clapper, r_cursed_ossuary, r_ash_pact
-- plus clean generic StatAggregator compilation for all 24 relics in WeaponConfig.Passives.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")

local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local CombatEventBus = require(Systems:WaitForChild("CombatEventBus"))
local StatAggregator = require(Systems:WaitForChild("StatAggregator"))

local RelicBehaviors = {}
RelicBehaviors.__index = RelicBehaviors

export type RelicRuntime = {
	_runCtx: any,
	_subIds: { string },
	_ashPactReviveGranted: boolean,
	_frozenHeartStacks: number,
	_frozenHeartUntil: number,
	_frostPendulumCritCharged: boolean,
	_inquisitionHitCount: number,
	_lastInquisitionBolt: number,
	_facelessVeilCritUntil: number,
	_lastSanguineFangHeal: number,
	_burialKillCount: number,
	_scribesStacks: number,
	_scribesUntil: number,
	_anvilActiveUntil: number,
	_anvilLv: number,
	_hazardStrips: { any },
	_excludeScratch: { [any]: boolean },
	SyncRelics: (self: RelicRuntime, passiveMap: { [string]: number }) -> (),
	Step: (self: RelicRuntime, dt: number) -> (),
	GetEnemyDifficultyModifiers: (self: RelicRuntime, passiveMap: { [string]: number }) -> (number, number),
	Reset: (self: RelicRuntime) -> (),
}

function RelicBehaviors.new(runCtx: any): RelicRuntime
	local self = setmetatable({
		_runCtx = runCtx,
		_subIds = {} :: { string },
		_ashPactReviveGranted = false,
		_frozenHeartStacks = 0,
		_frozenHeartUntil = 0,
		_frostPendulumCritCharged = false,
		_inquisitionHitCount = 0,
		_lastInquisitionBolt = -10,
		_facelessVeilCritUntil = -10,
		_lastSanguineFangHeal = -10,
		_burialKillCount = 0,
		_scribesStacks = 0,
		_scribesUntil = -10,
		_anvilActiveUntil = -10,
		_anvilLv = 0,
		_hazardStrips = {} :: { any },
		_excludeScratch = {} :: { [any]: boolean },
	}, RelicBehaviors)
	return (self :: any) :: RelicRuntime
end

local function clearSubs(self: RelicRuntime)
	local bus = self._runCtx.Bus
	for i = 1, #self._subIds do
		bus:Unsubscribe(self._subIds[i])
	end
	table.clear(self._subIds)
end

local function addSub(self: RelicRuntime, eventName: CombatEventBus.EventName, id: string, priority: number, icd: number, cb: (any) -> ())
	self._runCtx.Bus:Subscribe(eventName, id, priority, icd, cb)
	table.insert(self._subIds, id)
end

-- Compiles all owned relics into StatAggregator source "relics" + binds reactive triggers
function RelicBehaviors.SyncRelics(self: RelicRuntime, passiveMap: { [string]: number })
	clearSubs(self)
	local mods: { StatAggregator.StatModifier } = {}
	local P = CombatEventBus.Priority

	for rId, lv in pairs(passiveMap) do
		if lv <= 0 then continue end
		local def = WeaponConfig.Passives[rId]
		if not def then continue end
		local bn = def.bonuses
		if bn then
			if bn.maxHpPct then table.insert(mods, { Stat = "MaxHP", AddPct = bn.maxHpPct * lv }) end
			if bn.regen then table.insert(mods, { Stat = "Regen", Flat = bn.regen * lv }) end
			if bn.healPower then table.insert(mods, { Stat = "HealPower", AddPct = bn.healPower * lv }) end
			if bn.might then table.insert(mods, { Stat = "DamageMult", AddPct = bn.might * lv }) end
			if bn.eliteDamage then table.insert(mods, { Stat = "EliteDamageMult", AddPct = bn.eliteDamage * lv }) end
			if bn.cooldown then table.insert(mods, { Stat = "CooldownMultiplier", AddPct = -bn.cooldown * lv }) end
			if bn.area then table.insert(mods, { Stat = "AreaMultiplier", AddPct = bn.area * lv }) end
			if bn.duration then table.insert(mods, { Stat = "DurationMultiplier", AddPct = bn.duration * lv }) end
			if bn.projSpeed then table.insert(mods, { Stat = "ProjectileSpeedMult", AddPct = bn.projSpeed * lv }) end
			if bn.amount then table.insert(mods, { Stat = "BonusProjectiles", Flat = bn.amount * lv }) end
			if bn.moveSpeed then table.insert(mods, { Stat = "MoveSpeedMultiplier", AddPct = bn.moveSpeed * lv }) end
			if bn.dashCooldown then table.insert(mods, { Stat = "DashCooldownMult", AddPct = -bn.dashCooldown * lv }) end
			if bn.magnet then table.insert(mods, { Stat = "PickupRadiusMult", AddPct = bn.magnet * lv }) end
			if bn.luck then table.insert(mods, { Stat = "Luck", Flat = bn.luck * lv }) end
			if bn.greed then table.insert(mods, { Stat = "GoldMult", AddPct = bn.greed * lv }) end
			if bn.growth then table.insert(mods, { Stat = "XPMult", AddPct = bn.growth * lv }) end
			if bn.armor then table.insert(mods, { Stat = "Armor", Flat = bn.armor * lv }) end
			if bn.critChance then table.insert(mods, { Stat = "CritChance", Flat = bn.critChance * lv }) end
			if bn.critMult then table.insert(mods, { Stat = "CritDamage", Flat = bn.critMult * lv }) end
			if bn.dotTickRate then table.insert(mods, { Stat = "DoTTickRateMult", AddPct = bn.dotTickRate * lv }) end
			if bn.knockback then table.insert(mods, { Stat = "KnockbackMult", AddPct = bn.knockback * lv }) end
			if bn.summonDamage then table.insert(mods, { Stat = "SummonDamageMult", AddPct = bn.summonDamage * lv }) end
			if bn.controlDuration then table.insert(mods, { Stat = "ControlDurationMult", AddPct = bn.controlDuration * lv }) end
			if bn.bloodShieldCap then table.insert(mods, { Stat = "BloodShieldCapPct", Flat = bn.bloodShieldCap }) end
		end

		-- Batch A Reactive Relic: r_ash_pact (Пакт Пепла)
		-- ▲ Risk: -10% MaxHP/lv (already in mods, MIN_MAX_HP = 25 enforced by StatAggregator!)
		-- ◆ Gift: +30% damage while HP < 60% AND +1 Revival charge at Lv.3!
		if rId == "r_ash_pact" then
			if lv >= 3 then
				table.insert(mods, { Stat = "BonusRevives", Flat = 1 })
				if not self._ashPactReviveGranted and self._runCtx.Hero then
					self._ashPactReviveGranted = true
					self._runCtx.Hero.revives = (self._runCtx.Hero.revives or 0) + 1
				end
			end
			addSub(self, "OnHit", "relic_ash_pact_lowhp", P.MODIFY, 0, function(ctx)
				local hero = self._runCtx.Hero
				if not hero then return end
				local maxHp = math.max(1, hero.maxHp or 100)
				if (hero.hp or maxHp) / maxHp < 0.60 then
					ctx.BonusDamageMult = (ctx.BonusDamageMult or 1.0) * (1 + 0.30 * lv)
				end
			end)

		-- Batch B Reactive Relic: r_frozen_heart (Оледеневшее Сердце)
		-- OnTakeDamage (ICD 5.0s): freezes foes in 14 st for 1.5s;
		-- OnKill(Freeze): +10% damage for 4.0s (up to 1 + Lv stacks)
		elseif rId == "r_frozen_heart" then
			addSub(self, "OnTakeDamage", "relic_frozen_heart_nova", P.POST_EFFECT, 5.0, function(ctx)
				if ctx.IsSelfDamage then return end
				local runCtx = self._runCtx
				local pos = runCtx:GetHeroPos()
				runCtx:EmitBurst(pos.X, pos.Z, "#56C2E6", 10)
				local buf = runCtx:AcquireQueryBuf()
				local hits = runCtx.Grid:QueryRadius(pos, 14, buf)
				for i = 1, #hits do
					runCtx:ApplyStatus({
						Target = hits[i],
						Status = "Freeze",
						Duration = 1.5,
						SourceId = "r_frozen_heart",
						IsProc = true,
						ChainDepth = 1,
					})
				end
				runCtx:ReleaseQueryBuf()
			end)
			addSub(self, "OnKill", "relic_frozen_heart_kill", P.POST_EFFECT, 0, function(ctx)
				if ctx.ActiveStatuses and (ctx.ActiveStatuses.Freeze or 0) > 0 then
					local cap = 1 + lv
					if self._runCtx.Clock > self._frozenHeartUntil then
						self._frozenHeartStacks = 1
					else
						self._frozenHeartStacks = math.min(cap, self._frozenHeartStacks + 1)
					end
					self._frozenHeartUntil = self._runCtx.Clock + 4.0
				end
			end)
			addSub(self, "OnHit", "relic_frozen_heart_dmg", P.MODIFY, 0, function(ctx)
				if self._frozenHeartStacks > 0 and self._runCtx.Clock <= self._frozenHeartUntil then
					ctx.BonusDamageMult = (ctx.BonusDamageMult or 1.0) * (1 + 0.10 * self._frozenHeartStacks)
				end
			end)

		-- Batch B Reactive Relic: r_frost_pendulum (Маятник Стужи)
		-- OnDash: leaves ice strip (2 Chill stacks, 2+Lv sec) + charges 100% Crit on next attack
		elseif rId == "r_frost_pendulum" then
			addSub(self, "OnDash", "relic_frost_pendulum_dash", P.POST_EFFECT, 0, function(ctx)
				if ctx.Phase ~= "Start" then return end
				self._frostPendulumCritCharged = true
				local runCtx = self._runCtx
				if #self._hazardStrips < 20 then
					local strip = runCtx.ProjPool:Acquire()
					strip.kind = "frost_strip"
					strip.x = ctx.StartPos.X
					strip.z = ctx.StartPos.Z
					strip.radius = 6.5 * runCtx:GetStats().AreaMultiplier
					strip.age = 0
					strip.life = 2.0 + lv
					strip.tickTimer = 0.05
					strip.sourceId = "r_frost_pendulum"
					self._hazardStrips[#self._hazardStrips + 1] = strip
				end
			end)
			addSub(self, "OnHit", "relic_frost_pendulum_crit", P.PRE_CALC, 0, function(ctx)
				if self._frostPendulumCritCharged and not ctx.IsProc and not ctx.IsDoT then
					self._frostPendulumCritCharged = false
					ctx.CritChance = math.max(ctx.CritChance or 0, 1.0)
				end
			end)

		-- Batch B Reactive Relic: r_inquisition_rod (Громоотвод Инквизиции)
		-- OnHit (non-proc; every 14 - Lv*2 hits, ICD 0.2s on bolt proc): free chain lightning across 3+Lv (+Storm 4) targets (35*Lv dmg)
		elseif rId == "r_inquisition_rod" then
			local threshold = math.max(4, 14 - lv * 2)
			addSub(self, "OnHit", "relic_inquisition_rod_chain", P.POST_EFFECT, 0, function(ctx)
				if ctx.IsProc or ctx.IsDoT or ctx.ChainDepth >= CombatEventBus.MAX_EVENT_DEPTH then return end
				self._inquisitionHitCount += 1
				local runCtx = self._runCtx
				if self._inquisitionHitCount >= threshold and (runCtx.Clock - self._lastInquisitionBolt) >= 0.20 then
					self._inquisitionHitCount = 0
					self._lastInquisitionBolt = runCtx.Clock
					local st = runCtx:GetStats()
					local jumps = 3 + lv + (st.ChainTargetsBonus or 0)
					local dmg = 35 * lv
					local curPos = ctx.HitPos
					table.clear(self._excludeScratch)
					if ctx.Target then self._excludeScratch[ctx.Target] = true end
					runCtx:EmitBurst(curPos.X, curPos.Z, "#6B8CFF", 5)
					for _ = 1, jumps do
						local nextMob = runCtx.Grid:QueryNearest(curPos, 20, self._excludeScratch)
						if not nextMob then break end
						self._excludeScratch[nextMob] = true
						local nPos = Vector3.new(nextMob.x, 0, nextMob.z)
						runCtx:PushVisual("w_tempest_spire", "storm_arc", (curPos.X + nPos.X) * 0.5, (curPos.Z + nPos.Z) * 0.5, (nPos - curPos).Magnitude * 0.5, math.atan2(nPos.Z - curPos.Z, nPos.X - curPos.X), "#6B8CFF")
						runCtx:DealDamage({
							SourceId = "r_inquisition_rod",
							Target = nextMob,
							BaseDamage = dmg,
							Schools = { "Storm" },
							HitPos = nPos,
							IsProc = true,
							ChainDepth = ctx.ChainDepth + 1,
							StatusToApply = { { Status = "Shock", Duration = 0.25 } },
						})
						curPos = nPos
					end
				end
			end)

		-- Batch C Reactive Relic: r_horsemen_spurs (Шпоры Всадника)
		-- OnDash: leaves 2.5s burning ash trail (18*Lv dmg/sec, applies Burn)
		elseif rId == "r_horsemen_spurs" then
			addSub(self, "OnDash", "relic_horsemen_spurs_trail", P.POST_EFFECT, 0, function(ctx)
				if ctx.Phase ~= "Start" then return end
				local runCtx = self._runCtx
				if #self._hazardStrips < 24 then
					local strip = runCtx.ProjPool:Acquire()
					strip.kind = "ash_trail"
					strip.x = ctx.StartPos.X
					strip.z = ctx.StartPos.Z
					strip.radius = 6.0 * runCtx:GetStats().AreaMultiplier
					strip.age = 0
					strip.life = 2.5
					strip.tickTimer = 0.05
					strip.dmgPerTick = 18 * lv * 0.40 -- 0.40s tick interval => 18*Lv/sec
					strip.sourceId = "r_horsemen_spurs"
					self._hazardStrips[#self._hazardStrips + 1] = strip
				end
			end)

		-- Batch C Reactive Relic: r_sanguine_fang (Кровавый Клык)
		-- OnCrit (0.15s ICD): +2%*Lv lifesteal (cap 5 HP/proc); BloodShieldCapPct +20% (already in mods -> stacks w/ Blood 4 to 50%)
		elseif rId == "r_sanguine_fang" then
			addSub(self, "OnCrit", "relic_sanguine_fang_leech", P.POST_EFFECT, 0, function(ctx)
				local runCtx = self._runCtx
				if (runCtx.Clock - self._lastSanguineFangHeal) < 0.15 then return end
				self._lastSanguineFangHeal = runCtx.Clock
				local leech = math.min(5.0, (ctx.FinalDamage or 0) * (0.02 * lv))
				if leech > 0 then
					runCtx:HealHero(leech, "r_sanguine_fang")
				end
			end)

		-- Batch C Reactive Relic: r_faceless_veil (Вуаль Безликого — Mythic)
		-- OnDash: 0.8 + 0.35*Lv sec invulnerability, phase through foes, +40% Crit Damage for 2.5s
		elseif rId == "r_faceless_veil" then
			addSub(self, "OnDash", "relic_faceless_veil_phase", P.POST_EFFECT, 0, function(ctx)
				if ctx.Phase ~= "Start" then return end
				local runCtx = self._runCtx
				local invDur = 0.8 + 0.35 * lv
				if runCtx.Hero then
					runCtx.Hero.invulnTimer = math.max(runCtx.Hero.invulnTimer or 0, invDur)
					runCtx.Hero.phaseThroughUntil = math.max(runCtx.Hero.phaseThroughUntil or 0, runCtx.Clock + invDur)
				end
				self._facelessVeilCritUntil = runCtx.Clock + 2.5
				runCtx.StatsAgg:SetSource("relic_faceless_veil_buff", { { Stat = "CritDamage", Flat = 0.40 } })
			end)

		-- Batch D Reactive Relic: r_burial_whistle (Погребальный Свисток)
		-- OnKill (every max(8, 18 - Lv*2) kills): launches homing flaming skull (60*Lv AoE)
		elseif rId == "r_burial_whistle" then
			local killReq = math.max(8, 18 - lv * 2)
			addSub(self, "OnKill", "relic_burial_whistle_skull", P.POST_EFFECT, 0, function(ctx)
				if ctx.ChainDepth >= CombatEventBus.MAX_EVENT_DEPTH then return end
				self._burialKillCount += 1
				if self._burialKillCount >= killReq then
					self._burialKillCount = 0
					local runCtx = self._runCtx
					local target = runCtx.Grid:QueryNearest(runCtx:GetHeroPos(), 55)
					if target then
						runCtx:EmitBurst(target.x, target.z, "#F28C38", 7)
						local buf = runCtx:AcquireQueryBuf()
						local blast = runCtx.Grid:QueryRadius(Vector3.new(target.x, 0, target.z), 8.5 * runCtx:GetStats().AreaMultiplier, buf)
						local dmg = 60 * lv * (runCtx:GetStats().SummonDamageMult or 1.0)
						for i = 1, #blast do
							runCtx:DealDamage({
								SourceId = "r_burial_whistle",
								Target = blast[i],
								BaseDamage = dmg,
								Schools = { "Crypt", "Ash" },
								IsProc = true,
								ChainDepth = ctx.ChainDepth + 1,
								StatusToApply = { { Status = "Burn", Stacks = 1 } },
							})
						end
						runCtx:ReleaseQueryBuf()
					end
				end
			end)

		-- Batch D Reactive Relic: r_scribes_crown (Корона Книжника)
		-- OnPickupXP: +2% Attack Speed for 3.5s (up to 5*Lv stacks, refreshed on pickup)
		elseif rId == "r_scribes_crown" then
			local maxStacks = 5 * lv
			addSub(self, "OnPickupXP", "relic_scribes_crown_haste", P.POST_EFFECT, 0, function(_ctx)
				local runCtx = self._runCtx
				if runCtx.Clock > self._scribesUntil then
					self._scribesStacks = 1
				else
					self._scribesStacks = math.min(maxStacks, self._scribesStacks + 1)
				end
				self._scribesUntil = runCtx.Clock + 3.5
				runCtx.StatsAgg:SetSource("relic_scribes_crown_haste", {
					{ Stat = "AttackSpeedMult", AddPct = self._scribesStacks * 0.02 },
				})
			end)

		-- Batch D Reactive Relic: r_anvil_resolve (Наковальня Стойкости)
		-- OnStandStill(IsAnchored): +3*Lv Armor and +22%*Lv Attack Speed (lingers 0.60s after moving!)
		elseif rId == "r_anvil_resolve" then
			self._anvilLv = lv
			addSub(self, "OnStandStill", "relic_anvil_resolve_anchor", P.POST_EFFECT, 0, function(ctx)
				if ctx.IsAnchored then
					local runCtx = self._runCtx
					local wasActive = (runCtx.Clock <= self._anvilActiveUntil)
					self._anvilActiveUntil = runCtx.Clock + 0.60
					if not wasActive then
						runCtx.StatsAgg:SetSource("relic_anvil_resolve_buff", {
							{ Stat = "Armor", Flat = 3 * lv },
							{ Stat = "AttackSpeedMult", AddPct = 0.22 * lv },
						})
					end
				end
			end)

		-- Batch D Reactive Relic: r_executioner_brand (Клеймо Палача)
		-- OnCrit vs target < 30% HP: +40% bonus damage multiplier!
		elseif rId == "r_executioner_brand" then
			addSub(self, "OnHit", "relic_executioner_brand_lowhp", P.MODIFY, 0, function(ctx)
				if ctx.IsCrit and ctx.Target then
					local t = ctx.Target
					local maxHp = math.max(1, t.maxHp or t.hp or 1)
					if (t.hp or maxHp) / maxHp < 0.30 then
						ctx.BonusDamageMult = (ctx.BonusDamageMult or 1.0) * 1.40
					end
				end
			end)
		end
	end

	self._runCtx.StatsAgg:SetSource("relics", mods)
end

function RelicBehaviors.Step(self: RelicRuntime, dt: number)
	local runCtx = self._runCtx
	if self._frozenHeartStacks > 0 and runCtx.Clock > self._frozenHeartUntil then
		self._frozenHeartStacks = 0
	end
	if self._facelessVeilCritUntil > 0 and runCtx.Clock > self._facelessVeilCritUntil then
		self._facelessVeilCritUntil = -10
		runCtx.StatsAgg:RemoveSource("relic_faceless_veil_buff")
	end
	if self._scribesStacks > 0 and runCtx.Clock > self._scribesUntil then
		self._scribesStacks = 0
		self._scribesUntil = -10
		runCtx.StatsAgg:RemoveSource("relic_scribes_crown_haste")
	end
	if self._anvilActiveUntil > 0 and runCtx.Clock > self._anvilActiveUntil then
		self._anvilActiveUntil = -10
		runCtx.StatsAgg:RemoveSource("relic_anvil_resolve_buff")
	end
	local strips = self._hazardStrips
	for i = #strips, 1, -1 do
		local s = strips[i]
		s.age += dt
		if s.age >= s.life then
			runCtx.ProjPool:Release(s)
			table.remove(strips, i)
		else
			if s.kind == "frost_strip" then
				runCtx:PushVisual("w_frost_crown", "frost_pool", s.x, s.z, s.radius, 0, "#56C2E6")
				s.tickTimer -= dt
				if s.tickTimer <= 0 then
					s.tickTimer = 0.45
					local hits = runCtx.Grid:QueryRadius(Vector3.new(s.x, 0, s.z), s.radius, runCtx.AuxQueryBuf)
					for h = 1, #hits do
						runCtx:ApplyStatus({
							Target = hits[h],
							Status = "Chill",
							Stacks = 2,
							SourceId = s.sourceId,
							IsProc = true,
							ChainDepth = 1,
						})
					end
				end
			elseif s.kind == "ash_trail" then
				runCtx:PushVisual("w_cinder_censer", "fire_furrow", s.x, s.z, s.radius, 0, "#F28C38")
				s.tickTimer -= dt
				if s.tickTimer <= 0 then
					s.tickTimer = 0.40
					local hits = runCtx.Grid:QueryRadius(Vector3.new(s.x, 0, s.z), s.radius, runCtx.AuxQueryBuf)
					for h = 1, #hits do
						runCtx:DealDamage({
							SourceId = s.sourceId,
							Target = hits[h],
							BaseDamage = s.dmgPerTick,
							Schools = { "Ash", "Dusk" },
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

-- Returns (enemyCountMult, enemySpeedMult) for Cursed relics like r_cursed_ossuary (+20% count, +10% speed per lv)
function RelicBehaviors.GetEnemyDifficultyModifiers(_self: RelicRuntime, passiveMap: { [string]: number }): (number, number)
	local countMult, speedMult = 1.0, 1.0
	local ossuaryLv = passiveMap.r_cursed_ossuary or 0
	if ossuaryLv > 0 then
		countMult += 0.20 * ossuaryLv
		speedMult += 0.10 * ossuaryLv
	end
	return countMult, speedMult
end

function RelicBehaviors.Reset(self: RelicRuntime)
	clearSubs(self)
	self._ashPactReviveGranted = false
	self._frozenHeartStacks = 0
	self._frozenHeartUntil = 0
	self._frostPendulumCritCharged = false
	self._inquisitionHitCount = 0
	self._lastInquisitionBolt = -10
	self._facelessVeilCritUntil = -10
	self._lastSanguineFangHeal = -10
	self._burialKillCount = 0
	self._scribesStacks = 0
	self._scribesUntil = -10
	self._anvilActiveUntil = -10
	self._anvilLv = 0
	self._runCtx.StatsAgg:RemoveSource("relic_faceless_veil_buff")
	self._runCtx.StatsAgg:RemoveSource("relic_scribes_crown_haste")
	self._runCtx.StatsAgg:RemoveSource("relic_anvil_resolve_buff")
	for i = #self._hazardStrips, 1, -1 do
		self._runCtx.ProjPool:Release(self._hazardStrips[i])
		self._hazardStrips[i] = nil
	end
	table.clear(self._excludeScratch)
	self._runCtx.StatsAgg:RemoveSource("relics")
end

return RelicBehaviors
