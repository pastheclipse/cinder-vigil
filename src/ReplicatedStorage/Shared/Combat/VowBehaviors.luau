--!strict
--!optimize 2
-- VowBehaviors.luau
-- Stage 6 — Complete runtime implementation of all 18 Vigil Vows + Edge-Case Conflict Matrix!

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")
local Config = Shared:WaitForChild("Config")

local CombatEventBus = require(Systems:WaitForChild("CombatEventBus"))
local StatAggregator = require(Systems:WaitForChild("StatAggregator"))
local VowRegistry = require(Config:WaitForChild("VowRegistry"))
local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))

local VowBehaviors = {}
VowBehaviors.__index = VowBehaviors

local ZONE_ASCII_IDS: { [string]: boolean } = {
	garlic = true, soul_eater = true, water = true, la_borra = true,
	fire_furrow = true, frost_pool = true, sepulcher_pillar = true,
}

local RICOCHET_LIST_KEYS: { string } = {
	"projs", "bolts", "blades", "meteors", "thorns", "spears", "spheres", "burstBlades",
}
local SCREEN_HALF_W = 42
local SCREEN_HALF_H = 28

export type VowRuntime = {
	_runCtx: any,
	_subIds: { string },
	_ownedVows: { [string]: boolean },
	_livingBloodAccum: number,
	_lastLivingBloodLance: number,
	_thunderlordUntil: number,
	_thunderlordTick: number,
	_lastBreathUntil: number,
	_lastBreathReadyAt: number,
	_necroShades: { any },
	_excludeScratch: { [any]: boolean },
	SyncVows: (self: VowRuntime, ownedVows: { [string]: boolean }, weaponCount: number, runGold: number) -> (),
	Step: (self: VowRuntime, dt: number) -> (),
	GetEnemySpeedMult: (self: VowRuntime) -> number,
	ApplyScreenRicochet: (self: VowRuntime, weapons: { any }?, legacyProjs: { any }?) -> number,
	RollBlackMirror: (self: VowRuntime, isAlreadyMirror: boolean?) -> boolean,
	ApplyReforge: (self: VowRuntime, hero: any, upgradeWeaponFn: ((string) -> ())?, upgradePassiveFn: ((string) -> ())?) -> number,
	Reset: (self: VowRuntime) -> (),
}

function VowBehaviors.new(runCtx: any): VowRuntime
	local self = setmetatable({
		_runCtx = runCtx,
		_subIds = {} :: { string },
		_ownedVows = {} :: { [string]: boolean },
		_livingBloodAccum = 0,
		_lastLivingBloodLance = -10,
		_thunderlordUntil = -10,
		_thunderlordTick = 0,
		_lastBreathUntil = -10,
		_lastBreathReadyAt = -999,
		_necroShades = {} :: { any },
		_excludeScratch = {} :: { [any]: boolean },
	}, VowBehaviors)
	return (self :: any) :: VowRuntime
end

local function clearSubs(self: VowRuntime)
	local bus = self._runCtx.Bus
	for i = 1, #self._subIds do
		bus:Unsubscribe(self._subIds[i])
	end
	table.clear(self._subIds)
end

local function addSub(self: VowRuntime, ev: CombatEventBus.EventName, id: string, prio: number, icd: number, cb: (any) -> ())
	self._runCtx.Bus:Subscribe(ev, id, prio, icd, cb)
	table.insert(self._subIds, id)
end

function VowBehaviors.SyncVows(self: VowRuntime, ownedVows: { [string]: boolean }, weaponCount: number, runGold: number)
	clearSubs(self)
	self._ownedVows = ownedVows or {}
	local mods: { StatAggregator.StatModifier } = {}
	local flags: { [string]: any } = {}
	local P = CombatEventBus.Priority

	-- 1. v_lone_blade: Dynamic! Active iff weaponCount <= 2 (+90% dmg & +90% attack speed)
	if ownedVows.v_lone_blade and weaponCount <= 2 then
		table.insert(mods, { Stat = "DamageMult", AddPct = 0.90 })
		table.insert(mods, { Stat = "AttackSpeedMult", AddPct = 0.90 })
	end

	-- 2. v_immovable_bastion: DashDisabled = true, +6 Armor, +45% Area
	if ownedVows.v_immovable_bastion then
		flags.DashDisabled = true
		table.insert(mods, { Stat = "Armor", Flat = 6 })
		table.insert(mods, { Stat = "AreaMultiplier", AddPct = 0.45 })
	end

	-- 3. v_blood_reaper: CanCrit = false (ALWAYS wins over CritChance=1.0 via late PRE_CALC!), +65% dmg, direct hits Bleed
	if ownedVows.v_blood_reaper then
		flags.CanCrit = false
		table.insert(mods, { Stat = "DamageMult", AddPct = 0.65 })
		-- Lexicographically late ID ("zzz_...") guarantees execution AFTER dusk6_crit_window / relic_frost_pendulum_crit!
		addSub(self, "OnHit", "zzz_vow_blood_reaper_nocrit", P.PRE_CALC, 0, function(ctx)
			ctx.CanCrit = false
		end)
		addSub(self, "OnHit", "vow_blood_reaper_bleed", P.POST_EFFECT, 0, function(ctx)
			if not ctx.IsProc and not ctx.IsDoT and ctx.Target and not ctx.Target.isDead and not ctx.Target.IsDead then
				self._runCtx:ApplyStatus({
					Target = ctx.Target,
					Status = "Bleed",
					Stacks = 1,
					BaseHitDamage = ctx.BaseDamage or 20,
					SourceId = "v_blood_reaper",
					IsProc = true,
					ChainDepth = math.min(CombatEventBus.MAX_EVENT_DEPTH, (ctx.ChainDepth or 0) + 1),
				})
			end
		end)
	end

	-- 4. v_ricochet: projectiles bounce off screen edges up to 2 times
	if ownedVows.v_ricochet and self._runCtx.Hero then
		self._runCtx.Hero.screenRicochet = 2
	elseif self._runCtx.Hero then
		self._runCtx.Hero.screenRicochet = 0
	end

	-- 5. v_eclipse: OnStatusApplied(Chill/Freeze) applies 1 stack Burn (ChainDepth + 1 <= MAX_EVENT_DEPTH = 3!)
	if ownedVows.v_eclipse then
		addSub(self, "OnStatusApplied", "vow_eclipse_burn", P.POST_EFFECT, 0, function(ctx)
			if ctx.Status ~= "Chill" and ctx.Status ~= "Freeze" then return end
			local depth = ctx.ChainDepth or 0
			if depth >= CombatEventBus.MAX_EVENT_DEPTH then return end
			if ctx.Target and not ctx.Target.isDead and not ctx.Target.IsDead then
				self._runCtx:ApplyStatus({
					Target = ctx.Target,
					Status = "Burn",
					Stacks = 1,
					BaseHitDamage = 30,
					SourceId = "v_eclipse",
					IsProc = true,
					ChainDepth = depth + 1,
				})
			end
		end)
	end

	-- 6. v_living_blood: every 10 HP healed (including overflow) fires blood lance (80 base dmg, ICD 0.15s)
	if ownedVows.v_living_blood then
		addSub(self, "OnHeal", "vow_living_blood_lance", P.POST_EFFECT, 0, function(ctx)
			local total = (ctx.ActualHealed or 0) + (ctx.Overflow or 0)
			if total <= 0 then return end
			self._livingBloodAccum += total
			local runCtx = self._runCtx
			if self._livingBloodAccum >= 10 and (runCtx.Clock - self._lastLivingBloodLance) >= 0.15 then
				self._livingBloodAccum -= 10
				self._lastLivingBloodLance = runCtx.Clock
				local tgt = runCtx.Grid:QueryNearest(runCtx:GetHeroPos(), 55)
				if tgt then
					runCtx:EmitBurst(tgt.x, tgt.z, "#D93848", 5)
					runCtx:DealDamage({
						SourceId = "v_living_blood",
						Target = tgt,
						BaseDamage = 80,
						Schools = { "Blood" },
						HitPos = Vector3.new(tgt.x, 0, tgt.z),
						IsProc = true,
						ChainDepth = 1,
					})
				end
			end
		end)
	end

	-- 7. v_avarice: +3% dmg per 100 run gold (cap +90%); enemies +10% faster
	if ownedVows.v_avarice then
		local bonus = math.min(0.90, math.floor(math.max(0, runGold) / 100) * 0.03)
		if bonus > 0 then
			table.insert(mods, { Stat = "DamageMult", AddPct = bonus })
		end
		addSub(self, "OnPickupGold", "vow_avarice_gold", P.POST_EFFECT, 0, function(_ctx)
			local hero = self._runCtx.Hero
			local g = if hero then (hero.runGold or 0) else 0
			local b = math.min(0.90, math.floor(math.max(0, g) / 100) * 0.03)
			self._runCtx.StatsAgg:SetSource("vow_avarice_dynamic", { { Stat = "DamageMult", AddPct = b } })
		end)
	else
		self._runCtx.StatsAgg:RemoveSource("vow_avarice_dynamic")
	end

	-- 8. v_glass_cannon: MaxHP x0.5 (MIN_MAX_HP = 25 enforced by StatAggregator!), +85% dmg, +15% crit
	if ownedVows.v_glass_cannon then
		table.insert(mods, { Stat = "MaxHP", Mult = 0.50 })
		table.insert(mods, { Stat = "DamageMult", AddPct = 0.85 })
		table.insert(mods, { Stat = "CritChance", Flat = 0.15 })
	end

	-- 9. v_necromancer: OnKill(Elite) raises spectral elite shade for 15s (cap 3 active)
	if ownedVows.v_necromancer then
		addSub(self, "OnKill", "vow_necromancer_raise", P.POST_EFFECT, 0, function(ctx)
			if not ctx.IsElite then return end
			local runCtx = self._runCtx
			while #self._necroShades >= 3 do
				runCtx.ProjPool:Release(self._necroShades[1])
				table.remove(self._necroShades, 1)
			end
			local sh = runCtx.ProjPool:Acquire()
			sh.x = ctx.KillPos.X
			sh.z = ctx.KillPos.Z
			sh.age = 0
			sh.life = 15.0 * (runCtx:GetStats().SummonDurationMult or 1.0)
			sh.atkTimer = 0.25
			sh.dmg = math.max(55, math.floor((ctx.MaxHP or 200) * 0.12))
			self._necroShades[#self._necroShades + 1] = sh
			runCtx:EmitBurst(sh.x, sh.z, "#4CC9B0", 8)
		end)
	end

	-- 10. v_thunderlord: OnDash(End) charges hero 3.0s -> zaps random enemy every 0.35s (45 dmg + Shock)
	if ownedVows.v_thunderlord then
		addSub(self, "OnDash", "vow_thunderlord_dash", P.POST_EFFECT, 0, function(ctx)
			if ctx.Phase == "End" then
				self._thunderlordUntil = self._runCtx.Clock + 3.0
				self._thunderlordTick = 0.05
			end
		end)
	end

	-- 11. v_thorn_martyr: thorns/retaliation hits (synergy_iron_4, w_briar_bulwark, a_iron_maiden) can crit & apply Doom
	if ownedVows.v_thorn_martyr then
		addSub(self, "OnHit", "vow_thorn_martyr_crit", P.PRE_CALC, 0, function(ctx)
			if ctx.SourceId == "synergy_iron_4" or ctx.SourceId == "w_briar_bulwark" or ctx.SourceId == "a_iron_maiden" then
				if self._runCtx:GetStats().CanCrit then
					ctx.CanCrit = true
				end
			end
		end)
		addSub(self, "OnHit", "vow_thorn_martyr_doom", P.POST_EFFECT, 0, function(ctx)
			if (ctx.SourceId == "synergy_iron_4" or ctx.SourceId == "w_briar_bulwark" or ctx.SourceId == "a_iron_maiden") and ctx.Target and not ctx.Target.isDead then
				self._runCtx:ApplyStatus({ Target = ctx.Target, Status = "Doom", Stacks = 1, Duration = 5.0, BaseHitDamage = ctx.BaseDamage or 30, SourceId = "v_thorn_martyr", IsProc = true, ChainDepth = math.min(3, (ctx.ChainDepth or 0) + 1) })
			end
		end)
	end

	-- 12. v_ephemerality: -35% duration/summon duration, +80% DoT/pool/summon tick rate
	if ownedVows.v_ephemerality then
		table.insert(mods, { Stat = "DurationMultiplier", AddPct = -0.35 })
		table.insert(mods, { Stat = "SummonDurationMult", AddPct = -0.35 })
		table.insert(mods, { Stat = "DoTTickRateMult", AddPct = 0.80 })
	end

	-- 13. v_chain_plague: OnKill spreads active Burn/Bleed/Plague to 2 nearest enemies within 12 st (ICD 0.08s, ChainDepth <= 3)
	if ownedVows.v_chain_plague then
		addSub(self, "OnKill", "vow_chain_plague_spread", P.POST_EFFECT, 0.08, function(ctx)
			if ctx.ChainDepth >= CombatEventBus.MAX_EVENT_DEPTH then return end
			local act = ctx.ActiveStatuses
			if not act then return end
			local burnS = act.Burn or 0
			local bleedS = act.Bleed or 0
			local plagueS = act.Plague or 0
			if burnS == 0 and bleedS == 0 and plagueS == 0 then return end

			local runCtx = self._runCtx
			table.clear(self._excludeScratch)
			if ctx.Target then self._excludeScratch[ctx.Target] = true end
			for _ = 1, 2 do
				local nxt = runCtx.Grid:QueryNearest(ctx.KillPos, 12, self._excludeScratch)
				if not nxt then break end
				self._excludeScratch[nxt] = true
				if burnS > 0 then runCtx:ApplyStatus({ Target = nxt, Status = "Burn", Stacks = burnS, SourceId = "v_chain_plague", IsProc = true, ChainDepth = ctx.ChainDepth + 1 }) end
				if bleedS > 0 then runCtx:ApplyStatus({ Target = nxt, Status = "Bleed", Stacks = bleedS, SourceId = "v_chain_plague", IsProc = true, ChainDepth = ctx.ChainDepth + 1 }) end
				if plagueS > 0 then runCtx:ApplyStatus({ Target = nxt, Status = "Plague", Stacks = plagueS, SourceId = "v_chain_plague", IsProc = true, ChainDepth = ctx.ChainDepth + 1 }) end
			end
		end)
	end

	-- 16. v_night_hunter: projectiles gain up to +75% dmg scaled by distance traveled (max at 38 st)
	if ownedVows.v_night_hunter then
		addSub(self, "OnHit", "vow_night_hunter_dist", P.MODIFY, 0, function(ctx)
			if ctx.IsDoT or not ctx.HitPos then return end
			local hp = self._runCtx:GetHeroPos()
			local dx, dz = ctx.HitPos.X - hp.X, ctx.HitPos.Z - hp.Z
			local dist = math.sqrt(dx * dx + dz * dz)
			local frac = math.clamp(dist / 38, 0, 1)
			ctx.BonusDamageMult = (ctx.BonusDamageMult or 1.0) * (1 + 0.75 * frac)
		end)
	end

	-- 17. v_last_breath: OnTakeDamage dropping below 30% HP slows enemies/shots -35% for 4.0s & halves CD (ICD 45s)
	if ownedVows.v_last_breath then
		addSub(self, "OnTakeDamage", "vow_last_breath_trigger", P.POST_EFFECT, 0, function(ctx)
			if ctx.IsSelfDamage then return end
			local runCtx = self._runCtx
			local hero = runCtx.Hero
			if not hero or runCtx.Clock < self._lastBreathReadyAt then return end
			local maxHp = math.max(1, hero.maxHp or 100)
			if (hero.hp or maxHp) / maxHp < 0.30 then
				self._lastBreathReadyAt = runCtx.Clock + 45.0
				self._lastBreathUntil = runCtx.Clock + 4.0
				runCtx.StatsAgg:SetSource("vow_last_breath_haste", { { Stat = "CooldownMultiplier", Mult = 0.50 } })
				runCtx:EmitBurst(hero.x or 0, hero.z or 0, "#56C2E6", 12)
			end
		end)
	end

	self._runCtx.StatsAgg:SetSource("vigil_vows", mods, flags)
end

function VowBehaviors.Step(self: VowRuntime, dt: number)
	local runCtx = self._runCtx
	local now = runCtx.Clock

	-- 10. v_thunderlord active window
	if self._ownedVows.v_thunderlord and now <= self._thunderlordUntil then
		self._thunderlordTick -= dt
		if self._thunderlordTick <= 0 then
			self._thunderlordTick = 0.35
			local cands = runCtx.Grid:QueryRadius(runCtx:GetHeroPos(), 26, runCtx.AuxQueryBuf)
			if #cands > 0 then
				local m = cands[math.random(1, #cands)]
				runCtx:PushVisual("w_tempest_signet", "lightning", m.x, m.z, 5.5, 0, "#6B8CFF")
				runCtx:DealDamage({
					SourceId = "v_thunderlord",
					Target = m,
					BaseDamage = 45,
					Schools = { "Storm" },
					HitPos = Vector3.new(m.x, 0, m.z),
					IsProc = true,
					ChainDepth = 1,
					StatusToApply = { { Status = "Shock", Duration = 0.25 } },
				})
			end
		end
	end

	-- 15. v_templar: regenerate +2.5 HP/s while standing inside own aura/pool/pillar zone
	if self._ownedVows.v_templar and runCtx.Hero and runCtx.Visuals then
		local hx, hz = runCtx.Hero.x or 0, runCtx.Hero.z or 0
		local inZone = false
		for i = 1, #runCtx.Visuals do
			local v = runCtx.Visuals[i]
			if ZONE_ASCII_IDS[v.asciiId] then
				local dx, dz = hx - v.x, hz - v.z
				local r = math.max(4, v.radius)
				if dx * dx + dz * dz <= r * r then
					inZone = true
					break
				end
			end
		end
		if inZone then
			runCtx:HealHero(2.5 * dt, "v_templar")
		end
	end

	-- 17. v_last_breath expiry
	if self._lastBreathUntil > 0 and now > self._lastBreathUntil then
		self._lastBreathUntil = -10
		runCtx.StatsAgg:RemoveSource("vow_last_breath_haste")
	end

	-- 9. v_necromancer shades AI
	local shades = self._necroShades
	local heroPos = runCtx:GetHeroPos()
	for i = #shades, 1, -1 do
		local sh = shades[i]
		sh.age += dt
		if sh.age >= sh.life then
			runCtx.ProjPool:Release(sh)
			table.remove(shades, i)
		else
			local tgt = runCtx.Grid:QueryNearest(Vector3.new(sh.x, 0, sh.z), 30)
			local dx, dz = (if tgt then tgt.x else heroPos.X) - sh.x, (if tgt then tgt.z else heroPos.Z) - sh.z
			local d = math.sqrt(dx * dx + dz * dz)
			if d > 2.4 then
				local step = math.min(d - 2.0, 22 * dt)
				sh.x += (dx / d) * step
				sh.z += (dz / d) * step
			end
			runCtx:PushVisual("w_ossuary_choir", "shadow_clone", sh.x, sh.z, 4.2, math.atan2(dz, dx), "#4CC9B0")
			sh.atkTimer -= dt
			if sh.atkTimer <= 0 and tgt and d <= 6.0 then
				sh.atkTimer = 0.85
				runCtx:DealDamage({
					SourceId = "v_necromancer",
					Target = tgt,
					BaseDamage = sh.dmg * (runCtx:GetStats().SummonDamageMult or 1.0),
					Schools = { "Crypt" },
					HitPos = Vector3.new(tgt.x, 0, tgt.z),
					IsProc = true,
					ChainDepth = 1,
				})
			end
		end
	end
end

function VowBehaviors.GetEnemySpeedMult(self: VowRuntime): number
	local mult = 1.0
	if self._ownedVows.v_avarice then
		mult *= 1.10
	end
	if self._lastBreathUntil > 0 and self._runCtx.Clock <= self._lastBreathUntil then
		mult *= 0.65 -- -35% enemy speed!
	end
	return mult
end

-- 4. v_ricochet: flying projectiles bounce off visible screen edges up to 2 times
function VowBehaviors.ApplyScreenRicochet(self: VowRuntime, weapons: { any }?, legacyProjs: { any }?): number
	if not self._ownedVows.v_ricochet then return 0 end
	local runCtx = self._runCtx
	local heroPos = runCtx:GetHeroPos()
	local minX, maxX = heroPos.X - SCREEN_HALF_W, heroPos.X + SCREEN_HALF_W
	local minZ, maxZ = heroPos.Z - SCREEN_HALF_H, heroPos.Z + SCREEN_HALF_H
	local totalBounces = 0

	local function bounceList(list: { any }?)
		if type(list) ~= "table" then return end
		for i = 1, #list do
			local p = list[i]
			if type(p) == "table" and type(p.x) == "number" and type(p.z) == "number" and type(p.vx) == "number" and type(p.vz) == "number" then
				if math.abs(p.vx) + math.abs(p.vz) > 0.1 then
					local b = p.bounces or 0
					if b < 2 then
						local bounced = false
						if p.x <= minX and p.vx < 0 then
							p.x = minX + 0.5
							p.vx = -p.vx
							bounced = true
						elseif p.x >= maxX and p.vx > 0 then
							p.x = maxX - 0.5
							p.vx = -p.vx
							bounced = true
						end
						if p.z <= minZ and p.vz < 0 then
							p.z = minZ + 0.5
							p.vz = -p.vz
							bounced = true
						elseif p.z >= maxZ and p.vz > 0 then
							p.z = maxZ - 0.5
							p.vz = -p.vz
							bounced = true
						end
						if bounced then
							p.bounces = b + 1
							local newAng = math.atan2(p.vz, p.vx)
							if p.ang ~= nil then p.ang = newAng end
							if p.rot ~= nil then p.rot = newAng end
							if type(p.hitSet) == "table" then table.clear(p.hitSet) end
							if type(p.hitList) == "table" then table.clear(p.hitList) end
							runCtx:EmitBurst(p.x, p.z, "#B56BFF", 3)
							totalBounces += 1
						end
					end
				end
			end
		end
	end

	if weapons then
		for w = 1, #weapons do
			local ws = weapons[w]
			for k = 1, #RICOCHET_LIST_KEYS do
				local lst = ws[RICOCHET_LIST_KEYS[k]]
				if lst then bounceList(lst) end
			end
		end
	end
	if legacyProjs then
		bounceList(legacyProjs)
	end
	return totalBounces
end

-- 14. v_black_mirror: 15% chance for weapon activation to trigger twice (never recurses on itself!)
function VowBehaviors.RollBlackMirror(self: VowRuntime, isAlreadyMirror: boolean?): boolean
	if isAlreadyMirror or not self._ownedVows.v_black_mirror then
		return false
	end
	return math.random() < 0.15
end

-- 18. v_reforge: instantly grants +1 level to 2 random non-maxed items + +2 Rerolls & +2 Banishes
function VowBehaviors.ApplyReforge(
	_self: VowRuntime,
	hero: any,
	upgradeWeaponFn: ((string) -> ())?,
	upgradePassiveFn: ((string) -> ())?
): number
	if not hero then return 0 end
	hero.rerolls = (hero.rerolls or 0) + 2
	hero.banishes = (hero.banishes or 0) + 2

	local cands: { { kind: string, id: string } } = {}
	for _, ws in ipairs(hero.weapons or {}) do
		if not ws.evolved then
			local wDef = WeaponConfig.Weapons[ws.id]
			if wDef and (ws.lv or 1) < (wDef.maxLevel or 8) then
				table.insert(cands, { kind = "weapon", id = ws.id })
			end
		end
	end
	for rId, lv in pairs(hero.passiveMap or {}) do
		local pDef = WeaponConfig.Passives[rId]
		if pDef and lv > 0 and lv < (pDef.maxLevel or 5) then
			table.insert(cands, { kind = "passive", id = rId })
		end
	end

	local upgraded = 0
	for _ = 1, 2 do
		if #cands == 0 then break end
		local idx = math.random(1, #cands)
		local pick = cands[idx]
		table.remove(cands, idx)
		if pick.kind == "weapon" and upgradeWeaponFn then
			upgradeWeaponFn(pick.id)
			upgraded += 1
		elseif pick.kind == "passive" and upgradePassiveFn then
			upgradePassiveFn(pick.id)
			upgraded += 1
		end
	end
	return upgraded
end

function VowBehaviors.Reset(self: VowRuntime)
	clearSubs(self)
	self._ownedVows = {}
	self._livingBloodAccum = 0
	self._lastLivingBloodLance = -10
	self._thunderlordUntil = -10
	self._thunderlordTick = 0
	self._lastBreathUntil = -10
	self._lastBreathReadyAt = -999
	for i = #self._necroShades, 1, -1 do
		self._runCtx.ProjPool:Release(self._necroShades[i])
		self._necroShades[i] = nil
	end
	table.clear(self._excludeScratch)
	self._runCtx.StatsAgg:RemoveSource("vigil_vows")
	self._runCtx.StatsAgg:RemoveSource("vow_avarice_dynamic")
	self._runCtx.StatsAgg:RemoveSource("vow_last_breath_haste")
end

return VowBehaviors
