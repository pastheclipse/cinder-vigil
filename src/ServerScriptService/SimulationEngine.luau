--!strict
-- SimulationEngine: High-performance Data-Oriented SpatialGrid Vampire Survivors simulation

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Systems = Shared:WaitForChild("Systems")
local Combat = Shared:WaitForChild("Combat")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local ItemRegistry = require(Config:WaitForChild("ItemRegistry"))
local FusionRegistry = require(Config:WaitForChild("FusionRegistry"))
local VowRegistry = require(Config:WaitForChild("VowRegistry"))
local SchoolConfig = require(Config:WaitForChild("SchoolConfig"))
local SchoolSynergies = require(Systems:WaitForChild("SchoolSynergies"))
local LootTableDirector = require(Systems:WaitForChild("LootTableDirector"))
local WorldPOIDirector = require(Systems:WaitForChild("WorldPOIDirector"))
local TerrainCollision = require(Systems:WaitForChild("TerrainCollision"))
local BridgeRegistry = require(Systems:WaitForChild("BridgeRegistry"))
local EnemySteering = require(Systems:WaitForChild("EnemySteering"))
local SpatialGrid = require(Combat:WaitForChild("SpatialGrid"))
local CombatRunContext = require(Combat:WaitForChild("CombatRunContext"))
local WeaponBehaviorRegistry = require(Combat:WaitForChild("WeaponBehaviors"):WaitForChild("WeaponBehaviorRegistry"))
local RelicBehaviors = require(Combat:WaitForChild("RelicBehaviors"))
local VowBehaviors = require(Combat:WaitForChild("VowBehaviors"))
local UrnProgressService = require(script.Parent:WaitForChild("UrnProgressService"))
local LeaderboardService = require(script.Parent:WaitForChild("LeaderboardService"))
local BadgeManager = require(script.Parent:WaitForChild("BadgeManager"))
local VigilWorld = GameConfig.VigilWorld

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local GameEvent = Remotes:WaitForChild("GameEvent") :: RemoteEvent

local SimulationEngine = {}
local DataManager: any = nil

local CELL_SIZE = 16
local SYNC_INTERVAL = 0.05
local MAX_XP_GEMS = 200

local nextUid = 1
local function allocUid(): number
	nextUid += 1
	return nextUid
end

local arenas: { [number]: any } = {}
local playerArena: { [number]: any } = {}
local nextArenaId = 1
local nextSoloSlot = 1

local function gridKey(cx: number, cz: number): number
	return cx * 10000 + cz
end

local function rebuildGrid(arena: any)
	local g = {}
	for _, m in ipairs(arena.mobs) do
		local k = gridKey(math.floor(m.x / CELL_SIZE), math.floor(m.z / CELL_SIZE))
		local b = g[k]
		if not b then b = {}; g[k] = b end
		table.insert(b, m)
	end
	arena.grid = g
end

local function queryMobsInRadius(arena: any, x: number, z: number, r: number, out: { any })
	local minCX, maxCX = math.floor((x - r) / CELL_SIZE), math.floor((x + r) / CELL_SIZE)
	local minCZ, maxCZ = math.floor((z - r) / CELL_SIZE), math.floor((z + r) / CELL_SIZE)
	for cx = minCX, maxCX do
		for cz = minCZ, maxCZ do
			local b = arena.grid[gridKey(cx, cz)]
			if b then
				for _, m in ipairs(b) do
					local dx, dz = m.x - x, m.z - z
					local rr = r + m.radius
					if dx * dx + dz * dz <= rr * rr then table.insert(out, m) end
				end
			end
		end
	end
end

local function findNearestMob(arena: any, x: number, z: number, maxDist: number): any
	local best, bestD2 = nil, maxDist * maxDist
	for _, m in ipairs(arena.mobs) do
		local d2 = (m.x - x) ^ 2 + (m.z - z) ^ 2
		if d2 < bestD2 then bestD2 = d2; best = m end
	end
	return best
end

local function recalcHeroStats(hero: any)
	local prof = DataManager.getProfile(hero.player)
	local hCfg = GameConfig.Heroes[hero.id] or GameConfig.Heroes.hero_cassian
	local gu, cu, passes = prof.GoldUpgrades or {}, prof.CrystalUpgrades or {}, prof.OwnedPasses or {}
	local stats = {
		might = 1.0, armor = 0.0, maxHpPct = 1.0, regen = 0.0, cooldown = 1.0,
		area = 1.0, projSpeed = 1.0, duration = 1.0, amount = 0, moveSpeed = 1.0,
		magnet = 1.0, luck = 1.0, greed = 1.0, growth = 1.0, critChance = 0.05,
		critMult = 1.75, lifesteal = 0.0,
	}
	local b = hCfg.bonus or {}
	if b.might then stats.might += b.might end
	if b.mightPer5Lv then stats.might += math.floor(hero.lv / 5) * b.mightPer5Lv end
	if b.growth then stats.growth += b.growth end
	if b.projSpeed then stats.projSpeed += b.projSpeed end
	if b.duration then stats.duration += b.duration end
	if b.amount then stats.amount += b.amount end
	if b.lifesteal then stats.lifesteal += b.lifesteal end
	if b.cooldown then stats.cooldown -= b.cooldown end
	if b.luck then stats.luck += b.luck end
	if b.area then stats.area += b.area end
	if b.armor then stats.armor += b.armor end
	if b.regen then stats.regen += b.regen end
	if b.critChance then stats.critChance += b.critChance end
	if b.critMult then stats.critMult += b.critMult end
	if b.moveSpeed then stats.moveSpeed += b.moveSpeed end
	if b.magnet then stats.magnet += b.magnet end
	if b.greed then stats.greed += b.greed end

	stats.might += (gu.might or 0) * 0.06
	stats.armor += (gu.armor or 0) * 1.5
	stats.maxHpPct += (gu.max_hp or 0) * 0.12
	stats.regen += (gu.regen or 0) * 0.35
	stats.cooldown -= (gu.cooldown or 0) * 0.04
	stats.area += (gu.area or 0) * 0.07
	stats.projSpeed += (gu.proj_speed or 0) * 0.10
	stats.duration += (gu.duration or 0) * 0.12
	stats.amount += (gu.amount or 0)
	stats.moveSpeed += (gu.move_speed or 0) * 0.06
	stats.magnet += (gu.magnet or 0) * 0.25
	stats.luck += (gu.luck or 0) * 0.10
	stats.greed += (gu.greed or 0) * 0.12
	stats.growth += (gu.growth or 0) * 0.08

	stats.critMult += (cu.crit_overclock or 0) * 0.25
	stats.critChance += (cu.crit_overclock or 0) * 0.05

	if passes.pass_vip then stats.greed *= 2.0 end
	if passes.pass_x2_xp then stats.growth *= 2.0 end
	if passes.pass_magnet then stats.magnet += 1.0 end

	local metaSnap = table.clone(stats)

	for _, p in ipairs(hero.passives) do
		local pCfg = WeaponConfig.Passives[p.id]
		if pCfg and pCfg.bonuses then
			local lv, bn = p.lv, pCfg.bonuses
			if bn.might then stats.might += bn.might * lv end
			if bn.cooldown then stats.cooldown -= bn.cooldown * lv end
			if bn.maxHpPct then stats.maxHpPct += bn.maxHpPct * lv end
			if bn.regen then stats.regen += bn.regen * lv end
			if bn.duration then stats.duration += bn.duration * lv end
			if bn.area then stats.area += bn.area * lv end
			if bn.projSpeed then stats.projSpeed += bn.projSpeed * lv end
			if bn.amount then stats.amount += bn.amount * lv end
			if bn.magnet then stats.magnet += bn.magnet * lv end
			if bn.luck then stats.luck += bn.luck * lv end
			if bn.critChance then stats.critChance += bn.critChance * lv end
			if bn.critMult then stats.critMult += bn.critMult * lv end
			if bn.greed then stats.greed += bn.greed * lv end
			if bn.growth then stats.growth += bn.growth * lv end
			if bn.armor then stats.armor += bn.armor * lv end
			if bn.lifesteal then stats.lifesteal += bn.lifesteal * lv end
			if bn.moveSpeed then stats.moveSpeed += bn.moveSpeed * lv end
		end
	end

	-- Limit Break & Vigil Vow bonuses
	if hero.limitBreakBonuses then
		local lb = hero.limitBreakBonuses
		stats.might += (lb.might or 0)
		stats.area += (lb.area or 0)
		stats.critMult += (lb.critMult or 0)
		stats.cooldown -= (lb.cooldown or 0)
	end
	local maxHpMult = 1.0
	if hero.vows then
		for vId in pairs(hero.vows) do
			local vDef = VowRegistry.Get(vId)
			if vDef and vDef.Bonuses then
				local vb = vDef.Bonuses
				if vb.might then stats.might += vb.might end
				if vb.armor then stats.armor += vb.armor end
				if vb.maxHpPct then stats.maxHpPct += vb.maxHpPct end
				if vb.maxHpMult then maxHpMult *= vb.maxHpMult end
				if vb.regen then stats.regen += vb.regen end
				if vb.cooldown then stats.cooldown -= vb.cooldown end
				if vb.area then stats.area += vb.area end
				if vb.projSpeed then stats.projSpeed += vb.projSpeed end
				if vb.duration then stats.duration += vb.duration end
				if vb.amount then stats.amount += vb.amount end
				if vb.moveSpeed then stats.moveSpeed += vb.moveSpeed end
				if vb.magnet then stats.magnet += vb.magnet end
				if vb.luck then stats.luck += vb.luck end
				if vb.greed then stats.greed += vb.greed end
				if vb.growth then stats.growth += vb.growth end
				if vb.critChance then stats.critChance += vb.critChance end
				if vb.critMult then stats.critMult += vb.critMult end
				if vb.lifesteal then stats.lifesteal += vb.lifesteal end
			end
		end
	end

	-- Compute 8 Gothic School synergy counts & apply active passive tiers
	local stubs: { SchoolSynergies.InventoryItemStub } = {}
	for _, ws in ipairs(hero.weapons) do
		local def = ItemRegistry.Get(ws.id)
		if def then table.insert(stubs, { Id = def.Id, Category = def.Category, Schools = def.Schools }) end
	end
	for rId, lv in pairs(hero.passiveMap) do
		if lv > 0 then
			local def = ItemRegistry.Get(rId)
			if def then table.insert(stubs, { Id = def.Id, Category = def.Category, Schools = def.Schools }) end
		end
	end
	local sCounts = SchoolSynergies.ComputeCounts(stubs)
	hero.schoolCounts = sCounts
	if SchoolConfig.GetActiveTier(sCounts.Storm or 0) >= 2 then stats.cooldown -= 0.12 end
	if SchoolConfig.GetActiveTier(sCounts.Dusk or 0) >= 2 then stats.critChance += 0.10 end
	if SchoolConfig.GetActiveTier(sCounts.Iron or 0) >= 2 then stats.armor += 3 end
	if SchoolConfig.GetActiveTier(sCounts.Iron or 0) >= 6 then stats.might += math.max(0, stats.armor) * 0.04 end

	stats.might += (hero.vigilBonusMight or 0)
	stats.cooldown -= (hero.vigilBonusCooldown or 0)
	stats.moveSpeed += (hero.vigilBonusSpeed or 0)
	stats.area += (hero.vigilBonusArea or 0)
	stats.critChance += (hero.vigilBonusCrit or 0)
	stats.amount += (hero.vigilBonusAmount or 0)

	-- Strict Hard Caps (matching StatAggregator)
	stats.cooldown = math.max(0.25, stats.cooldown)
	if stats.critChance > 1.0 then
		stats.critMult += (stats.critChance - 1.0) * 0.5
		stats.critChance = 1.0
	elseif stats.critChance < 0 then
		stats.critChance = 0
	end
	stats.moveSpeed = math.clamp(stats.moveSpeed, 0.5, 2.4)
	stats.area = math.clamp(stats.area, 0.5, 3.0)
	stats.amount = math.clamp(math.floor(stats.amount), 0, 10)

	local oldMax = hero.maxHp
	local hpScale = math.max(0.15, stats.maxHpPct - (hero.altarHpPenaltyPct or 0))
	hero.maxHp = math.max(25, math.floor(((hCfg.maxHp or 100) + (hero.vigilBonusHp or 0)) * hpScale * maxHpMult))
	if hero.maxHp > oldMax then hero.hp += (hero.maxHp - oldMax) end
	hero.hp = math.min(hero.hp, hero.maxHp)
	hero.maxWeaponSlots = if passes.pass_slot7 then GameConfig.OverclockMaxWeaponSlots else GameConfig.DefaultMaxWeaponSlots
	hero.stats = stats

	-- Refresh effective class Dash & LMB Hand-Strike max cooldowns for HUD & action gating
	local dashCdMult = if hero.combatCtx then (hero.combatCtx:GetStats().DashCooldownMult or 1.0) else 1.0
	hero.dashMaxCooldown = math.max(1.2, (hCfg.dashCooldown or 4.0) * dashCdMult)
	hero.slashMaxCooldown = math.max(0.9, (hCfg.slashCooldown or 3.0) * math.clamp(stats.cooldown or 1.0, 0.55, 1.15))

	-- Sync modular CombatRunContext (zero double-counting: hero_meta + relics + school_synergies)
	if hero.combatCtx then
		local agg = hero.combatCtx.StatsAgg
		local baseHp = math.max(25, math.floor((hCfg.maxHp or 100) + (hero.vigilBonusHp or 0)))
		agg:SetBase("MaxHP", baseHp)
		local lb = hero.limitBreakBonuses or { might = 0, area = 0, critMult = 0, cooldown = 0 }
		agg:SetSource("hero_meta", {
			{ Stat = "MaxHP", AddPct = math.max(-0.85, (metaSnap.maxHpPct - 1.0) - (hero.altarHpPenaltyPct or 0)) },
			{ Stat = "DamageMult", AddPct = (metaSnap.might - 1.0) + (hero.vigilBonusMight or 0) + (lb.might or 0) },
			{ Stat = "Armor", Flat = metaSnap.armor },
			{ Stat = "Regen", Flat = metaSnap.regen },
			{ Stat = "CooldownMultiplier", AddPct = (metaSnap.cooldown - 1.0) - (hero.vigilBonusCooldown or 0) - (lb.cooldown or 0) },
			{ Stat = "AreaMultiplier", AddPct = (metaSnap.area - 1.0) + (hero.vigilBonusArea or 0) + (lb.area or 0) },
			{ Stat = "ProjectileSpeedMult", AddPct = metaSnap.projSpeed - 1.0 },
			{ Stat = "DurationMultiplier", AddPct = metaSnap.duration - 1.0 },
			{ Stat = "BonusProjectiles", Flat = metaSnap.amount + (hero.vigilBonusAmount or 0) },
			{ Stat = "MoveSpeedMultiplier", AddPct = (metaSnap.moveSpeed - 1.0) + (hero.vigilBonusSpeed or 0) },
			{ Stat = "PickupRadiusMult", AddPct = metaSnap.magnet - 1.0 },
			{ Stat = "Luck", Flat = math.max(0, metaSnap.luck - 1.0) },
			{ Stat = "GoldMult", Mult = metaSnap.greed },
			{ Stat = "XPMult", Mult = metaSnap.growth },
			{ Stat = "CritChance", Flat = math.max(0, metaSnap.critChance - 0.05) + (hero.vigilBonusCrit or 0) },
			{ Stat = "CritDamage", Flat = math.max(0, metaSnap.critMult - 1.75) + (lb.critMult or 0) },
		})
		if hero.relicRuntime then
			hero.relicRuntime:SyncRelics(hero.passiveMap)
			local cntM, spdM = hero.relicRuntime:GetEnemyDifficultyModifiers(hero.passiveMap)
			hero.enemyCountMult = cntM
			hero.enemySpeedMult = spdM
		end
		if hero.vowRuntime then
			hero.vowRuntime:SyncVows(hero.vows or {}, #hero.weapons, hero.runGold or 0)
		end
		hero.combatCtx.Synergies:Recalculate(stubs)
	end
end

local function queueFxHit(arena: any, x: number, z: number, dmg: number, crit: boolean)
	if #arena.fxHits < 16 then
		table.insert(arena.fxHits, { x = math.floor(x * 10) / 10, z = math.floor(z * 10) / 10, dmg = math.floor(dmg), crit = crit })
	end
end

local function queueFxBurst(arena: any, x: number, z: number, colorHex: string, count: number)
	if #arena.fxBursts < 8 then
		table.insert(arena.fxBursts, { x = math.floor(x * 10) / 10, z = math.floor(z * 10) / 10, colorHex = colorHex, count = count })
	end
end

local function queueSfx(arena: any, sfx: string)
	if not arena.fxSfx then arena.fxSfx = sfx end
end

local function broadcastWaveBanner(arena: any, textRU: string, textEN: string, colorHex: string, sfx: string?)
	for _, hero in pairs(arena.heroes) do
		GameEvent:FireClient(hero.player, "WaveBanner", {
			textRU = textRU, textEN = textEN, rawText = textRU,
			colorHex = colorHex or "#FFCC44", sfx = sfx or "bossAlert",
		})
	end
end

local function giveWeapon(hero: any, weaponId: string)
	local resolvedId = WeaponConfig.resolveId(weaponId)
	local existing = hero.weaponOrderMap[resolvedId]
	if existing then
		local def = WeaponConfig.getWeaponDef(resolvedId)
		if def and not existing.evolved then
			existing.lv = math.min(def.maxLevel or 8, existing.lv + 1)
			local beh = WeaponBehaviorRegistry.Get(resolvedId)
			if beh and hero.combatCtx then beh.OnUpgrade(existing, existing.lv, hero.combatCtx) end
		end
		return
	end
	local ws = { id = resolvedId, lv = 1, evolved = false, timer = 0.05, totalDamage = 0 }
	table.insert(hero.weapons, ws)
	hero.weaponOrderMap[resolvedId] = ws
	local beh = WeaponBehaviorRegistry.Get(resolvedId)
	if beh and hero.combatCtx then beh.OnEquip(ws, hero.combatCtx) end
	recalcHeroStats(hero)
end

local function givePassive(hero: any, passiveId: string)
	local cfg = WeaponConfig.Passives[passiveId]
	if not cfg then return end
	local cur = hero.passiveMap[passiveId]
	if cur then
		local nextLv = math.min(cfg.maxLevel or 5, cur + 1)
		hero.passiveMap[passiveId] = nextLv
		for _, p in ipairs(hero.passives) do
			if p.id == passiveId then p.lv = nextLv; break end
		end
	else
		hero.passiveMap[passiveId] = 1
		table.insert(hero.passives, { id = passiveId, lv = 1 })
	end
	recalcHeroStats(hero)
end

local function pickWeightedXpKind(val: number): string
	if val >= 60 then return "xp4" end
	if val >= 20 then return "xp3" end
	if val >= 7 then return "xp2" end
	return "xp1"
end

local function spawnPickup(arena: any, kind: string, x: number, z: number, extra: any)
	if kind == "xp1" or kind == "xp2" or kind == "xp3" or kind == "xp4" then
		local xpCount, farthestIdx, farthestD2 = 0, nil, -1
		local refHero = nil
		for _, h in pairs(arena.heroes) do refHero = h; break end
		for i, pk in ipairs(arena.pickups) do
			if pk.kind == "xp1" or pk.kind == "xp2" or pk.kind == "xp3" or pk.kind == "xp4" then
				xpCount += 1
				if refHero and not pk.magnetized then
					local d2 = (pk.x - refHero.x) ^ 2 + (pk.z - refHero.z) ^ 2
					if d2 > farthestD2 then farthestD2 = d2; farthestIdx = i end
				end
			end
		end
		if xpCount >= MAX_XP_GEMS and farthestIdx then
			local old = arena.pickups[farthestIdx]
			local sumXp = (tonumber(old.extra) or 3) + (tonumber(extra) or 3)
			old.extra = sumXp
			old.kind = pickWeightedXpKind(sumXp)
			return
		end
	end
	table.insert(arena.pickups, {
		uid = allocUid(), kind = kind,
		x = math.clamp(x, arena.stage.bounds.minX + 6, arena.stage.bounds.maxX - 6),
		z = math.clamp(z, arena.stage.bounds.minZ + 6, arena.stage.bounds.maxZ - 6),
		extra = extra, magnetized = false, owner = nil,
	})
end

-- Guaranteed dry, off-bridge, obstacle-free ground spot for breakables & milestone bosses!
local function findSafeDrySpot(arena: any, originX: number, originZ: number, minR: number, maxR: number): (number, number)
	local bounds = arena.stage.bounds
	local stageId = arena.stageId
	local margin = 12
	for _ = 1, 24 do
		local ang = math.random() * math.pi * 2
		local dist = minR + math.random() * math.max(1, maxR - minR)
		local cx = math.clamp(originX + math.cos(ang) * dist, bounds.minX + margin, bounds.maxX - margin)
		local cz = math.clamp(originZ + math.sin(ang) * dist, bounds.minZ + margin, bounds.maxZ - margin)
		local onWater = VigilWorld.hasRiver(stageId) and VigilWorld.isBlockedByRiver(cx, cz, 0, false)
		local nearBridge = BridgeRegistry.IsNearAnyBridgeDeck(cx, cz, stageId, 4.2, 5.2)
		local blocked = VigilWorld.isBlocked(cx, cz, 0, false, stageId)
		if (not onWater) and (not nearBridge) and (not blocked) then
			if VigilWorld.hasRiver(stageId) then
				-- Keep clean clearance away from Reedwater shoreline & Watchhouse south fence!
				local rz = VigilWorld.riverZ(cx)
				if math.abs(cz - rz) < 11.2 then
					continue
				end
				if math.abs(cz - 10) < 3.0 and cx >= -64 and cx <= 24 then
					continue
				end
			end
			return cx, cz
		end
	end
	local safe = TerrainCollision.EnsureSafePosition(Vector2.new(originX, originZ - 14), 2.4, stageId, false, bounds, nil)
	return safe.X, safe.Y
end

local function spawnMob(arena: any, mobId: string, x: number, z: number, flags: number, hpMult: number, isStageBoss: boolean): any
	local cfg = GameConfig.Mobs[mobId]
	if not cfg then return nil end
	local diff = (arena.stage.difficultyMult or 1.0) * hpMult
	if flags == 1 then diff *= 4.5 end
	local isFlying = EnemySteering.IsFlying(cfg.id)
	local sx = math.clamp(x, arena.stage.bounds.minX + 5, arena.stage.bounds.maxX - 5)
	local sz = math.clamp(z, arena.stage.bounds.minZ + 5, arena.stage.bounds.maxZ - 5)
	if not isFlying then
		local colR = math.clamp((cfg.radius or 2.0) * 0.50, 0.85, 1.85)
		local safePos = TerrainCollision.EnsureSafePosition(Vector2.new(sx, sz), colR, arena.stageId, false, arena.stage.bounds, nil)
		sx, sz = safePos.X, safePos.Y
	end
	local mob = {
		uid = allocUid(), id = cfg.id, asciiId = cfg.asciiId or cfg.id,
		isFlying = isFlying,
		x = sx,
		z = sz,
		hp = math.floor(cfg.hp * diff), maxHp = math.floor(cfg.hp * diff),
		dmg = math.floor(cfg.dmg * math.max(1, arena.stage.difficultyMult * 0.85)),
		speed = cfg.speed * (if flags == 1 then 1.08 else 1.0),
		xp = cfg.xp * (if flags == 1 then 4 else 1),
		radius = cfg.radius * (if flags == 1 then 1.3 else 1.0),
		kbMult = cfg.kbMult or 1.0, flags = flags, facing = 1,
		isElite = (flags == 1), isBoss = (flags == 2 or isStageBoss == true),
		goldDrop = cfg.goldDrop or (if flags == 1 then 30 else 0),
		crystalDrop = cfg.crystalDrop or 0,
		guaranteedChest = cfg.guaranteedChest == true or flags == 1,
		isStageBoss = isStageBoss,
		isBellWarden = false,
		aiState = "chase",
		aiTimer = 0,
		aiCooldown = 1.2 + math.random() * 1.4,
		aiAimX = 1,
		aiAimZ = 0,
		ringHitMap = {},
		bossPhase2 = false,
		bossAttackKind = "ring",
		bossAttackIdx = 0,
		bossSlamX = sx,
		bossSlamZ = sz,
		bossSlamR = 11.0,
		bossWindupDur = 0.90,
		bossSlamsLeft = 0,
	}
	table.insert(arena.mobs, mob)
	return mob
end

local function spawnMilestoneBoss(arena: any, anchorHero: any, milestoneLv: number)
	if not arena.triggeredBossLevels then
		arena.triggeredBossLevels = {}
	end
	if arena.triggeredBossLevels[milestoneLv] then
		return
	end
	arena.triggeredBossLevels[milestoneLv] = true

	local stagePool = GameConfig.MilestoneBosses and (GameConfig.MilestoneBosses[arena.stageId] or GameConfig.MilestoneBosses.stage_01)
	if not stagePool then return end

	local def = stagePool[milestoneLv]
	local titleRU: string
	local titleEN: string
	local hpMult: number
	local dmgMult: number
	local goldDrop: number
	local crysDrop: number
	local isBM: boolean
	if def then
		titleRU = def.titleRU
		titleEN = def.titleEN
		hpMult = def.hpMult
		dmgMult = def.dmgMult
		goldDrop = def.gold
		crysDrop = def.crystals
		isBM = (def.isBloodMoon == true)
	else
		-- Endless apex echo every +15 levels past Lv. 50 (65, 80, 95...)
		def = stagePool[50] or stagePool[40] or stagePool[10]
		if not def then return end
		local stepIdx = math.max(1, math.floor((milestoneLv - 50) / 15))
		titleRU = def.titleRU .. " · ЭХО"
		titleEN = def.titleEN .. " · ECHO"
		hpMult = (def.hpMult or 1.48) + stepIdx * 0.62
		dmgMult = (def.dmgMult or 1.22) + stepIdx * 0.16
		goldDrop = math.floor((def.gold or 380) * (1 + stepIdx * 0.35))
		crysDrop = (def.crystals or 6) + stepIdx * 2
		isBM = true
	end

	local sx, sz = findSafeDrySpot(arena, anchorHero.x, anchorHero.z, 30, 38)
	local mob = spawnMob(arena, def.baseMob or arena.stage.bossId, sx, sz, 2, hpMult, false)
	if not mob then return end
	mob.asciiId = def.id
	mob.dmg = math.max(12, math.floor(mob.dmg * (dmgMult or 1.0)))
	mob.speed = mob.speed * (def.speedMult or 1.0)
	mob.goldDrop = goldDrop
	mob.crystalDrop = crysDrop
	mob.guaranteedChest = true
	mob.milestoneLv = milestoneLv
	mob.customTitleRU = titleRU
	mob.customTitleEN = titleEN
	mob.bossPattern = def.pattern
	mob.isBloodMoon = isBM

	queueFxBurst(arena, sx, sz, if isBM then "#FF3858" else "#E5C07B", 16)
	queueSfx(arena, "bossAlert")
	for _, h in pairs(arena.heroes) do
		GameEvent:FireClient(h.player, "BossAnnouncement", {
			nameRU = titleRU,
			nameEN = titleEN,
			milestoneLv = milestoneLv,
			isBloodMoon = isBM,
		})
	end
end

local function checkMilestoneBossSpawn(arena: any, hero: any)
	if not arena or not hero then return end
	if not arena.triggeredBossLevels then arena.triggeredBossLevels = {} end
	local lv = hero.lv or 1
	local levels = GameConfig.MilestoneBossLevels or { 10, 25, 35, 40, 50 }
	for _, reqLv in ipairs(levels) do
		if lv >= reqLv and not arena.triggeredBossLevels[reqLv] then
			spawnMilestoneBoss(arena, hero, reqLv)
			return
		end
	end
	if lv >= 65 then
		local apexLv = 50 + math.floor((lv - 50) / 15) * 15
		if apexLv >= 65 and not arena.triggeredBossLevels[apexLv] then
			spawnMilestoneBoss(arena, hero, apexLv)
		end
	end
end

local function buildWeaponDamageSummary(hero: any): { any }
	local out = {}
	local arena = playerArena[hero.player.UserId]
	local elapsed = math.max(1, arena and arena.t or 1)
	if (hero.vigilBladeDamage or 0) > 0 then
		table.insert(out, {
			id = "vigil_blade",
			titleRU = "Клинок Дозора [ЛКМ]",
			titleEN = "Vigil Blade [LMB]",
			damage = math.floor(hero.vigilBladeDamage),
			dps = math.floor(hero.vigilBladeDamage / elapsed * 10) / 10,
			evolved = false,
		})
	end
	for _, ws in ipairs(hero.weapons) do
		local def = WeaponConfig.getWeaponDef(ws.id)
		table.insert(out, {
			id = ws.id, titleRU = def and def.titleRU or ws.id, titleEN = def and def.titleEN or ws.id,
			damage = math.floor(ws.totalDamage), dps = math.floor(ws.totalDamage / elapsed * 10) / 10, evolved = ws.evolved,
		})
	end
	table.sort(out, function(a, b) return a.damage > b.damage end)
	return out
end

local function openTreasureChest(arena: any, hero: any)
	local prof = DataManager.getProfile(hero.player)
	local cu = prof.CrystalUpgrades or {}
	local currentWave = math.max(1, math.floor(arena.t / 90) + 1)
	local reward = WorldPOIDirector.RollBossCofferRewards(hero, currentWave, arena.stage.goldMult or 1.0, cu.double_chest or 0)

	for _, it in ipairs(reward.Items) do
		if it.Kind == "fusion" then
			local pair = it.FusionPair
			if pair then
				for i = #hero.weapons, 1, -1 do
					local wid = hero.weapons[i].id
					if wid == pair[1] or wid == pair[2] then
						local oldBeh = WeaponBehaviorRegistry.Get(wid)
						if oldBeh and hero.combatCtx then oldBeh.OnUnequip(hero.weapons[i], hero.combatCtx) end
						hero.weaponOrderMap[wid] = nil
						table.remove(hero.weapons, i)
					end
				end
			end
			local ws = { id = it.Id, lv = 1, evolved = true, timer = 0.05, totalDamage = 0 }
			table.insert(hero.weapons, ws); hero.weaponOrderMap[it.Id] = ws
			local fBeh = WeaponBehaviorRegistry.Get(it.Id)
			if fBeh and hero.combatCtx then fBeh.OnEquip(ws, hero.combatCtx) end
			prof.DiscoveredItems[it.Id] = true; prof.Stats.EvolutionsDone += 1; hero.evolutionsInRun = (hero.evolutionsInRun or 0) + 1; DataManager.markDirty(hero.player)
			BadgeManager.award(hero.player, "first_evolution")
		elseif it.Kind == "ascended" then
			local baseId = it.BaseWeaponId
			local replaced = false
			for _, ws in ipairs(hero.weapons) do
				if ws.id == baseId then
					local oldBeh = WeaponBehaviorRegistry.Get(ws.id)
					if oldBeh and hero.combatCtx then oldBeh.OnUnequip(ws, hero.combatCtx) end
					hero.weaponOrderMap[ws.id] = nil
					ws.id = it.Id; ws.lv = 1; ws.evolved = true; ws.timer = 0.05
					hero.weaponOrderMap[it.Id] = ws
					local newBeh = WeaponBehaviorRegistry.Get(it.Id)
					if newBeh and hero.combatCtx then newBeh.OnEquip(ws, hero.combatCtx) end
					replaced = true; break
				end
			end
			if not replaced then
				local ws = { id = it.Id, lv = 1, evolved = true, timer = 0.05, totalDamage = 0 }
				table.insert(hero.weapons, ws); hero.weaponOrderMap[it.Id] = ws
				local newBeh = WeaponBehaviorRegistry.Get(it.Id)
				if newBeh and hero.combatCtx then newBeh.OnEquip(ws, hero.combatCtx) end
			end
			prof.DiscoveredItems[it.Id] = true; prof.Stats.EvolutionsDone += 1; DataManager.markDirty(hero.player)
			BadgeManager.award(hero.player, "first_evolution")
		elseif it.Kind == "weapon" then
			giveWeapon(hero, it.Id); prof.DiscoveredItems[it.Id] = true
		elseif it.Kind == "passive" then
			givePassive(hero, it.Id); prof.DiscoveredItems[it.Id] = true
		end
	end

	recalcHeroStats(hero)
	hero.runGold += reward.BonusGold
	hero.awaitingPOI = true
	local isSpecial = (reward.PriorityKind == "Fusion" or reward.PriorityKind == "Ascended")
	queueSfx(arena, if isSpecial then "evolution" else "chestJackpot")
	GameEvent:FireClient(hero.player, "OpenPOIModal", {
		kind = "Coffer",
		priorityKind = reward.PriorityKind,
		items = reward.Items,
		bonusGold = reward.BonusGold,
		rarityHex = reward.RarityHex,
	})
end

local function promptNextLevelUp(hero: any, isReroll: boolean?)
	if hero.pendingLevelUps <= 0 then
		hero.awaitingLevelUp = false; hero.currentChoices = nil; return
	end
	hero.awaitingLevelUp = true
	local arena = playerArena[hero.player.UserId]
	local prof = DataManager.getProfile(hero.player)
	local currentWave = if arena then math.max(1, math.floor(arena.t / 90) + 1) else 1
	local luckPts = math.floor(math.max(0, ((hero.stats and hero.stats.luck or 1.0) - 1.0) * 100))

	local excludeIds: { [string]: boolean }? = nil
	if isReroll and hero.lastOfferedIds then
		excludeIds = {}
		for _, oldId in ipairs(hero.lastOfferedIds) do
			(excludeIds :: { [string]: boolean })[oldId] = true
		end
	end

	local choices, schoolCounts, hitRarePlus = LootTableDirector.RollLevelUpChoices({
		CurrentWave = currentWave,
		HeroLevel = hero.lv,
		Weapons = hero.weapons,
		PassiveMap = hero.passiveMap,
		MaxWeaponSlots = hero.maxWeaponSlots,
		MaxPassiveSlots = GameConfig.MaxPassiveSlots,
		BanishedIds = hero.banished,
		SealedSchools = prof.SealedSchools or {},
		OwnedVows = hero.vows,
		LuckPoints = luckPts,
		LevelsSinceRarePlus = hero.levelsSinceRarePlus or 0,
		ExcludeIds = excludeIds,
		FromBossCoffer = false,
	}, 4)

	if hitRarePlus then
		hero.levelsSinceRarePlus = 0
	else
		hero.levelsSinceRarePlus = (hero.levelsSinceRarePlus or 0) + 1
	end
	hero.schoolCounts = schoolCounts
	hero.currentChoices = choices
	hero.lastOfferedIds = {}
	for _, c in ipairs(choices) do
		table.insert(hero.lastOfferedIds, c.Id)
	end

	if arena then queueSfx(arena, "levelUp") end
	GameEvent:FireClient(hero.player, "LevelUpChoices", {
		level = hero.lv,
		choices = choices,
		schoolCounts = schoolCounts,
		rerolls = hero.rerolls,
		skips = hero.skips,
		banishes = hero.banishes,
	})
end

local function grantXp(arena: any, hero: any, amount: number)
	hero.xp += amount * hero.stats.growth * (arena.stage.xpMult or 1.0)
	while hero.xp >= hero.nextXp do
		hero.xp -= hero.nextXp
		hero.lv += 1
		hero.nextXp = GameConfig.getXpForLevel(hero.lv)
		recalcHeroStats(hero)
		hero.pendingLevelUps += 1
		checkMilestoneBossSpawn(arena, hero)
	end
	if hero.pendingLevelUps > 0 and not hero.awaitingLevelUp and not hero.awaitingRevive then
		promptNextLevelUp(hero)
	end
end

local function triggerNuke(arena: any, hero: any)
	queueSfx(arena, "nuke"); queueFxBurst(arena, hero.x, hero.z, "#FFEE44", 10)
	for i = #arena.mobs, 1, -1 do
		local m = arena.mobs[i]
		if m.flags == 2 then m.hp -= m.maxHp * 0.15
		else
			hero.kills += 1
			if m.flags == 1 then hero.elitesKilled = (hero.elitesKilled or 0) + 1 end
			spawnPickup(arena, pickWeightedXpKind(m.xp), m.x, m.z, m.xp)
			if m.goldDrop > 0 then spawnPickup(arena, "gold", m.x + 1, m.z, m.goldDrop) end
			if m.guaranteedChest then spawnPickup(arena, "chest", m.x, m.z, 1) end
			table.remove(arena.mobs, i)
		end
	end
end

local function triggerMagnet(arena: any, hero: any)
	queueSfx(arena, "heal")
	for _, pk in ipairs(arena.pickups) do
		if pk.kind == "xp1" or pk.kind == "xp2" or pk.kind == "xp3" or pk.kind == "xp4" or pk.kind == "gold" or pk.kind == "crystal" then
			pk.magnetized = true; pk.owner = hero
		end
	end
end

local function finalizeHeroRun(arena: any, hero: any, victory: boolean)
	local prof = DataManager.getProfile(hero.player)
	local goldTotal = math.floor(hero.runGold + (if victory then 200 * arena.stage.goldMult else 0))
	local crysTotal = math.floor(hero.runCrystals + (if victory then 10 else 0))
	prof.Gold += goldTotal
	prof.Stats.TotalGoldEarned += goldTotal
	prof.Crystals += crysTotal
	prof.Stats.TotalKills += hero.kills
	prof.Stats.RunsCompleted += 1
	local survived = math.floor(arena.t)
	if survived > prof.Stats.BestTimeSec then prof.Stats.BestTimeSec = survived end
	if victory then
		prof.StagesCleared[arena.stageId] = true
		if prof.DailyState and not prof.DailyState.DailyBossUrnClaimed then
			prof.DailyState.DailyBossUrnClaimed = true
			prof.Keys.AshUrn += 1
		end
	end

	-- Stage 6: Server-authoritative "Пепел Урны" (UrnCharge 0..100) + Daily Watch Trials progress
	local wavesSurvived = if survived >= 10 or victory then (math.floor(survived / 60) + 1) else 0
	if wavesSurvived > (prof.MaxWave or 1) then
		prof.MaxWave = wavesSurvived
	end
	local poiBeaconsLit = 0
	if arena.poiState and arena.poiState.Beacons then
		for _, b in ipairs(arena.poiState.Beacons) do
			if b.State == "Lit" or b.State == "Claimed" then
				poiBeaconsLit += 1
			end
		end
	end
	local beaconsLit = math.max(poiBeaconsLit, arena.vigilFiresLitCount or 0)
	if beaconsLit >= 1 then
		BadgeManager.award(hero.player, "first_beacon")
	end
	if arena.vigilWardenDefeated then
		BadgeManager.award(hero.player, "bell_warden")
	end
	if victory then
		if arena.stageId == "stage_01" then BadgeManager.award(hero.player, "clear_stage_01")
		elseif arena.stageId == "stage_02" then BadgeManager.award(hero.player, "clear_stage_02")
		elseif arena.stageId == "stage_04" then BadgeManager.award(hero.player, "clear_stage_04") end
	end
	LeaderboardService.recordPlayerStats(hero.player, prof.Stats.BestTimeSec, prof.Stats.TotalKills, prof.MaxWave or 1)
	local urnSummary = UrnProgressService.ApplyRunSummary(prof, {
		wavesSurvived = wavesSurvived,
		beaconsLit = beaconsLit,
		elitesKilled = hero.elitesKilled or 0,
		bossKilled = victory or ((hero.bossesKilled or 0) > 0),
		kills = hero.kills or 0,
		evolutionsDone = hero.evolutionsInRun or 0,
	})

	DataManager.markDirty(hero.player); DataManager.syncProfileToClient(hero.player)
	GameEvent:FireClient(hero.player, "RunEnded", {
		victory = victory, timeSurvived = survived, level = hero.lv, kills = hero.kills,
		goldEarned = goldTotal, crystalsEarned = crysTotal, canReviveFree = false, reviveCrystalCost = 20,
		finalized = true, weaponDamage = buildWeaponDamageSummary(hero),
		urnProgress = urnSummary,
	})
	task.spawn(DataManager.saveProfile, hero.player)
end

local function removeHeroFromArena(player: Player, finalize: boolean, victory: boolean)
	local userId = player.UserId
	local arena = playerArena[userId]
	if not arena then return end
	local hero = arena.heroes[userId]
	if hero and finalize then finalizeHeroRun(arena, hero, victory) end
	arena.heroes[userId] = nil; playerArena[userId] = nil
	local remaining = 0; for _ in pairs(arena.heroes) do remaining += 1 end
	if remaining == 0 then arenas[arena.id] = nil end
end

local function damageMob(arena: any, mob: any, rawDmg: number, hero: any, ws: any, kb: number, fromX: number, fromZ: number, bonusCrit: number?, lifesteal: boolean?)
	local isCrit = math.random() < (hero.stats.critChance + (bonusCrit or 0))
	local dmg = rawDmg * hero.stats.might * (if isCrit then hero.stats.critMult else 1.0)
	if ws and (ws.id == "a_inquisitor_dome" or ws.id == "soul_eater") then dmg += hero.soulEaterBonus end
	mob.hp -= dmg
	if ws then ws.totalDamage += dmg end
	if kb > 0 and mob.kbMult > 0 then
		local dx, dz = mob.x - fromX, mob.z - fromZ
		local d = math.sqrt(dx * dx + dz * dz)
		if d > 0.01 then
			local push = kb * mob.kbMult * 0.28
			mob.x += (dx / d) * push
			mob.z += (dz / d) * push
			EnemySteering.ClampGroundSafe(mob, arena.stageId, arena.stage.bounds)
		end
	end
	if lifesteal and hero.hp < hero.maxHp then hero.hp = math.min(hero.maxHp, hero.hp + 1.5)
	elseif hero.stats.lifesteal > 0 and math.random() < hero.stats.lifesteal then hero.hp = math.min(hero.maxHp, hero.hp + 1) end
	queueFxHit(arena, mob.x, mob.z, dmg, isCrit)
end

local function fireWeapon(arena: any, hero: any, ws: any)
	local def = WeaponConfig.getWeaponDef(ws.id)
	if not def then return end
	local lvlData = (def.levels and def.levels[ws.lv]) or def
	local amt = math.max(1, (lvlData.amount or 1) + hero.stats.amount)
	local area = (lvlData.area or 1.0) * hero.stats.area
	local speed = (lvlData.speed or 0) * hero.stats.projSpeed
	local dur = (lvlData.duration or 0.3) * hero.stats.duration
	local dmg, pierce, kb, col = lvlData.dmg or 15, lvlData.pierce or 1, lvlData.knockback or 5, def.colorHex or "#66FFCC"

	local wKind = def.asciiId or ws.id

	if wKind == "whip" or wKind == "bloody_stream" then
		local isEvo = (wKind == "bloody_stream")
		for i = 1, amt do
			local side = if (i % 2 == 1) then hero.facing else -hero.facing
			local offsetZ = (math.floor((i - 1) / 2)) * 3.8 * (if i % 4 >= 2 then 1 else -1)
			local r = 7.5 * area
			table.insert(arena.projs, { uid = allocUid(), owner = hero, weaponId = ws.id, asciiId = wKind, kind = "slash", x = hero.x + side * (r * 0.85), z = hero.z + offsetZ, vx = 0, vz = 0, radius = r, dmg = dmg, pierce = 999, age = 0, life = dur, knockback = kb, rot = 0, colorHex = col, hitList = {}, lifesteal = isEvo, bonusCrit = if isEvo then 0.25 else 0 })
		end
		queueSfx(arena, "slash" .. tostring(step))
	elseif wKind == "wand" or wKind == "holy_compiler" then
		local target = findNearestMob(arena, hero.x, hero.z, 95)
		local dirX, dirZ = hero.aimX, hero.aimZ
		if target then
			local dx, dz = target.x - hero.x, target.z - hero.z
			local d = math.sqrt(dx * dx + dz * dz)
			if d > 0.01 then dirX, dirZ = dx / d, dz / d end
		end
		local baseAng = math.atan2(dirZ, dirX)
		for i = 1, amt do
			local ang = baseAng + (i - (amt + 1) * 0.5) * 0.14
			table.insert(arena.projs, { uid = allocUid(), owner = hero, weaponId = ws.id, asciiId = wKind, kind = "bullet", x = hero.x, z = hero.z, vx = math.cos(ang) * speed, vz = math.sin(ang) * speed, radius = 2.0 * area, dmg = dmg, pierce = pierce, age = 0, life = dur, knockback = kb, rot = ang, colorHex = col, hitList = {} })
		end
		queueSfx(arena, "laserZap")
	elseif wKind == "garlic" or wKind == "soul_eater" then
		table.insert(arena.projs, { uid = allocUid(), owner = hero, weaponId = ws.id, asciiId = wKind, kind = "aura", x = hero.x, z = hero.z, vx = 0, vz = 0, radius = 7.2 * area, dmg = dmg, pierce = 999, age = 0, life = math.max(0.28, dur), knockback = kb, rot = 0, colorHex = col, hitList = {}, tickInterval = 0.35, lifesteal = (wKind == "soul_eater") })
	elseif wKind == "bible" or wKind == "unholy_vespers" then
		local oLife = if wKind == "unholy_vespers" then 9999 else dur
		for i = #arena.projs, 1, -1 do if arena.projs[i].owner == hero and arena.projs[i].weaponId == ws.id then table.remove(arena.projs, i) end end
		local orbitR = 11.5 * area
		for i = 1, amt do
			local ang = (math.pi * 2 / amt) * (i - 1)
			table.insert(arena.projs, { uid = allocUid(), owner = hero, weaponId = ws.id, asciiId = wKind, kind = "orbit", x = hero.x + math.cos(ang) * orbitR, z = hero.z + math.sin(ang) * orbitR, vx = 0, vz = 0, radius = 2.6 * math.max(1, area * 0.85), dmg = dmg, pierce = 999, age = 0, life = oLife, knockback = kb, rot = 0, colorHex = col, hitList = {}, orbitAngle = ang, orbitRadius = orbitR, orbitSpeed = math.max(2.5, speed * 0.7), tickInterval = 0.35 })
		end
		queueSfx(arena, "spellcast")
	elseif wKind == "knife" or wKind == "thousand_edge" then
		local baseAng = math.atan2(hero.aimZ, hero.aimX)
		for i = 1, amt do
			local ang = baseAng + (i - (amt + 1) * 0.5) * 0.09
			table.insert(arena.projs, { uid = allocUid(), owner = hero, weaponId = ws.id, asciiId = wKind, kind = "bullet", x = hero.x, z = hero.z, vx = math.cos(ang) * speed, vz = math.sin(ang) * speed, radius = 1.9 * area, dmg = dmg, pierce = pierce, age = 0, life = dur, knockback = kb, rot = ang, colorHex = col, hitList = {} })
		end
		queueSfx(arena, "slash")
	elseif wKind == "lightning" or wKind == "storm_loop" then
		local cands = {}
		for _, m in ipairs(arena.mobs) do if (m.x - hero.x) ^ 2 + (m.z - hero.z) ^ 2 <= 62 * 62 then table.insert(cands, m) end end
		for _ = 1, amt do
			local tx, tz = hero.x + (math.random() - 0.5) * 44, hero.z + (math.random() - 0.5) * 34
			if #cands > 0 then local m = cands[math.random(1, #cands)]; tx, tz = m.x, m.z end
			table.insert(arena.projs, { uid = allocUid(), owner = hero, weaponId = ws.id, asciiId = wKind, kind = "strike", x = tx, z = tz, vx = 0, vz = 0, radius = 4.6 * area, dmg = dmg, pierce = 999, age = 0, life = dur, knockback = kb, rot = 0, colorHex = col, hitList = {}, isDoubleLightning = (wKind == "storm_loop"), doubleStruck = false })
			queueFxBurst(arena, tx, tz, col, 4)
		end
		queueSfx(arena, "lightning")
	elseif wKind == "water" or wKind == "la_borra" then
		for _ = 1, amt do
			local ang, dist = math.random() * math.pi * 2, 10 + math.random() * 20
			table.insert(arena.projs, { uid = allocUid(), owner = hero, weaponId = ws.id, asciiId = wKind, kind = "pool", x = hero.x + math.cos(ang) * dist, z = hero.z + math.sin(ang) * dist, vx = 0, vz = 0, radius = 5.5 * area, dmg = dmg, pierce = 999, age = 0, life = dur, knockback = kb, rot = 0, colorHex = col, hitList = {}, tickInterval = 0.45, creeping = (wKind == "la_borra") })
		end
		queueSfx(arena, "spellcast")
	elseif wKind == "cross" or wKind == "heaven_sword" then
		local isEvo = (wKind == "heaven_sword")
		local target = findNearestMob(arena, hero.x, hero.z, 80)
		local baseAng = if target then math.atan2(target.z - hero.z, target.x - hero.x) else math.atan2(hero.aimZ, hero.aimX)
		for i = 1, amt do
			local ang = baseAng + (i - (amt + 1) * 0.5) * 0.35
			table.insert(arena.projs, { uid = allocUid(), owner = hero, weaponId = ws.id, asciiId = wKind, kind = "boomerang", x = hero.x, z = hero.z, vx = math.cos(ang) * speed, vz = math.sin(ang) * speed, radius = (if isEvo then 3.8 else 2.6) * area, dmg = dmg, pierce = 999, age = 0, life = dur, knockback = kb, rot = 0, colorHex = col, hitList = {}, tickInterval = 0.25, bonusCrit = if isEvo then 0.45 else 0 })
		end
		queueSfx(arena, "slash")
	end
end

local function stepArena(arena: any, realDt: number)
	local heroList, anyRunning = {}, false
	for _, hero in pairs(arena.heroes) do
		table.insert(heroList, hero)
		if not hero.awaitingLevelUp and not hero.awaitingPOI and not hero.awaitingRevive and hero.alive then anyRunning = true end
	end
	if #heroList == 0 then return end
	local soloPaused = (not arena.isCoop) and (not anyRunning)
	local clockMult = if arena.hyper then (GameConfig.HyperClockMult or 1.8) else 1.0
	local dt = if soloPaused then 0 else realDt

	if dt > 0 then
		arena.t += dt * clockMult
		if arena.poiState then
			local curWave = math.max(1, math.floor(arena.t / 90) + 1)
			WorldPOIDirector.Step(arena.poiState, heroList, curWave, dt, {
				OnSpawnPressureWave = function(b)
					local wDef = arena.stage.waves[math.min(#arena.stage.waves, curWave)] or arena.stage.waves[1]
					local mobId = (wDef and wDef.mobs and wDef.mobs[math.random(1, #wDef.mobs)]) or "skeleton"
					for i = 1, 3 do
						local ang = math.random() * math.pi * 2
						local r = 22 + math.random() * 6
						spawnMob(arena, mobId, b.X + math.cos(ang) * r, b.Z + math.sin(ang) * r, 0, arena.enemyHpMult or 1.0, false)
					end
					queueFxBurst(arena, b.X, b.Z, "#E5C07B", 5)
				end,
				OnBeaconLit = function(b, activatorHero)
					arena.vigilFires[b.Id] = true
					arena.vigilFiresLitCount = arena.poiState.BeaconsLitCount
					for _, h in pairs(arena.heroes) do
						h.vigilBonusMight += 0.12
						h.runGold += 50
						recalcHeroStats(h)
						grantXp(arena, h, 20)
					end
					queueFxBurst(arena, b.X, b.Z, "#FFE28A", 12)
					queueSfx(arena, "chestJackpot")
					if arena.vigilFiresLitCount >= 3 then
						broadcastWaveBanner(arena, "🔥 ВСЕ 3 МАЯКА ЗАЖЖЕНЫ! УДАРЬТЕ В КОЛОКОЛ РАТУШИ [E]! 🔥", "🔥 ALL 3 BEACONS LIT! SOUND THE WATCHHOUSE BELL [E]! 🔥", "#FFB86C", "evolution")
					else
						broadcastWaveBanner(arena, string.format("🔥 %s ЗАЖЖЁН (%d / 3) · +12%% УРОНА И +50 G! 🔥", string.upper(b.NameRU), arena.vigilFiresLitCount), string.format("🔥 %s LIT (%d / 3) · +12%% MIGHT & +50 G! 🔥", string.upper(b.NameEN), arena.vigilFiresLitCount), "#EDAE60", "levelUp")
					end
					activatorHero.awaitingPOI = true
					GameEvent:FireClient(activatorHero.player, "OpenPOIModal", {
						kind = "Vow",
						beaconId = b.Id,
						vows = b.OfferedVows or VowRegistry.RollThree(activatorHero.vows, activatorHero.passiveMap),
					})
				end,
				OnMerchantRestocked = function(_m)
					for _, h in ipairs(heroList) do
						DataManager.sendToast(h.player, "Странствующий Торговец обновил лавку!", "Wandering Merchant restocked his wares!", "#E5C07B")
					end
				end,
				OnAltarAwakened = function(_a)
					broadcastWaveBanner(arena, "▲ ПРОКЛЯТЫЕ АЛТАРИ ПРОБУДИЛИСЬ ▲", "▲ CURSED ALTARS HAVE AWAKENED ▲", "#FF3B5C", "boss")
				end,
			})
		end
		local bounds = arena.stage.bounds
		for _, hero in ipairs(heroList) do
			if hero.alive and not hero.awaitingRevive then
				if hero.invulnTimer > 0 then hero.invulnTimer = math.max(0, hero.invulnTimer - dt) end
				if hero.lastHitCooldown > 0 then hero.lastHitCooldown = math.max(0, hero.lastHitCooldown - dt) end
				if hero.stats.regen > 0 then
					hero._regenAccum = (hero._regenAccum or 0) + hero.stats.regen * dt
					hero._regenTimer = (hero._regenTimer or 0) + dt
					if hero._regenTimer >= 0.25 or hero._regenAccum >= 1.0 then
						local healAmt = hero._regenAccum
						hero._regenAccum = 0
						hero._regenTimer = 0
						if hero.combatCtx then
							hero.combatCtx:HealHero(healAmt, "passive_regen")
						elseif hero.hp < hero.maxHp then
							hero.hp = math.min(hero.maxHp, hero.hp + healAmt)
						end
					end
				end
				local cu = DataManager.getProfile(hero.player).CrystalUpgrades or {}
				if (cu.terminal_shield or 0) > 0 and not hero.shield then
					hero.shieldTimer -= dt
					if hero.shieldTimer <= 0 then hero.shield = true; hero.shieldTimer = if cu.terminal_shield >= 2 then 18 else 25 end
				end
				if (cu.soul_magnet or 0) > 0 then
					hero.magnetTimer -= dt
					if hero.magnetTimer <= 0 then hero.magnetTimer = if cu.soul_magnet >= 2 then 30 else 45; triggerMagnet(arena, hero) end
				end
				if not hero.awaitingLevelUp then
					if hero.dashCooldown > 0 then hero.dashCooldown = math.max(0, hero.dashCooldown - dt) end
					if hero.jumpCooldown > 0 then hero.jumpCooldown = math.max(0, hero.jumpCooldown - dt) end
					if hero.slashCooldown > 0 then hero.slashCooldown = math.max(0, hero.slashCooldown - dt) end
					if hero.slashComboWindow > 0 then hero.slashComboWindow = math.max(0, hero.slashComboWindow - dt) end

					if hero.jumpTimer > 0 then
						hero.jumpTimer = math.max(0, hero.jumpTimer - dt)
						local u = 1 - (hero.jumpTimer / 0.68)
						hero.yHeight = 4 * 4.2 * u * (1 - u)
						local curPos = Vector2.new(hero.x, hero.z)
						if TerrainCollision.IsWalkable(curPos, TerrainCollision.HERO_RADIUS, arena.stageId, 0, false) then
							hero.safeX, hero.safeZ = hero.x, hero.z
						end
						if hero.jumpTimer <= 0 then
							hero.yHeight = 0; hero.jumpCooldown = 0.16
							if not TerrainCollision.IsWalkable(curPos, TerrainCollision.HERO_RADIUS, arena.stageId, 0, false) then
								local safePos = TerrainCollision.EnsureSafePosition(
									curPos,
									TerrainCollision.HERO_RADIUS,
									arena.stageId,
									false,
									bounds,
									Vector2.new(hero.safeX, hero.safeZ)
								)
								hero.x, hero.z = safePos.X, safePos.Y
								DataManager.sendToast(hero.player, "Короткий прыжок — переходите реку по мосту или обходите препятствия.", "Short landing — cross the river via a bridge or clear the obstacle.", "#D6B482")
							else
								queueFxBurst(arena, hero.x, hero.z, "#C6B99B", 3)
							end
						end
					else hero.yHeight = 0 end

					if hero.slashTimer > 0 then
						hero.slashTimer = math.max(0, hero.slashTimer - dt)
						if hero.slashTimer <= 0 then
							hero.isLunging = false
						end
					end

					local baseSpd = ((GameConfig.Heroes[hero.id] or GameConfig.Heroes.hero_cassian).moveSpeed or 24) * hero.stats.moveSpeed * (if arena.hyper then 1.15 else 1.0)
					local isDashing = hero.dashTimer > 0
					if isDashing then
						hero.dashTimer = math.max(0, hero.dashTimer - dt)
						hero.vx, hero.vz = hero.dashDirX * 76, hero.dashDirZ * 76
						if hero.dashTimer <= 0 and hero.combatCtx then
							hero.combatCtx.Bus:Emit("OnDash", {
								Phase = "End",
								StartPos = Vector3.new(hero.dashStartX or hero.x, 0, hero.dashStartZ or hero.z),
								EndPos = Vector3.new(hero.x, 0, hero.z),
								Dir = Vector3.new(hero.dashDirX, 0, hero.dashDirZ),
							})
						end
					elseif hero.slashTimer > 0 and hero.isLunging then
						hero.vx, hero.vz = hero.aimX * (baseSpd * 1.35), hero.aimZ * (baseSpd * 1.35)
					else
						hero.vx, hero.vz = hero.moveX * baseSpd, hero.moveZ * baseSpd
					end

					-- Swept movement & Dash Safety (step = entityRadius * 0.5) + Bridge Override > Water Block + Railing Slide!
					local movedPos = TerrainCollision.MoveWithSlide(
						Vector2.new(hero.x, hero.z),
						Vector2.new(hero.vx * dt, hero.vz * dt),
						TerrainCollision.HERO_RADIUS,
						arena.stageId,
						hero.yHeight,
						false,
						bounds
					)
					hero.x, hero.z = movedPos.X, movedPos.Y

					-- Emergency 1-frame Unstuck Guard (if knockback or edge overlap ever pushes hero into water/railing)
					if hero.yHeight <= 0.1 then
						local safePos, rescued = TerrainCollision.EnsureSafePosition(
							Vector2.new(hero.x, hero.z),
							TerrainCollision.HERO_RADIUS,
							arena.stageId,
							false,
							bounds,
							Vector2.new(hero.safeX, hero.safeZ)
						)
						if rescued then
							hero.x, hero.z = safePos.X, safePos.Y
						else
							hero.safeX, hero.safeZ = hero.x, hero.z
						end
					end

					if isDashing then
						if math.abs(hero.dashDirX) > 0.05 then hero.facing = if hero.dashDirX >= 0 then 1 else -1 end
					elseif math.abs(hero.moveX) > 0.05 then hero.facing = if hero.moveX >= 0 then 1 else -1 end

					-- StandStill anchor detection for OnStandStill (Anvil of Resolve, etc.)
					local speedMag = math.abs(hero.vx) + math.abs(hero.vz)
					if speedMag < 0.5 and not isDashing then
						hero.standStillTime = (hero.standStillTime or 0) + dt
						if hero.combatCtx then
							hero.combatCtx.Bus:Emit("OnStandStill", {
								DeltaTime = dt,
								TotalStandTime = hero.standStillTime,
								IsAnchored = hero.standStillTime >= 0.40,
							})
						end
					else
						hero.standStillTime = 0
					end

					if arena.spatialGrid then
						arena.spatialGrid:Rebuild(arena.mobs)
					end
					if hero.combatCtx then
						hero.combatCtx:ClearVisuals()
						hero.combatCtx:Step(dt)
						if hero.relicRuntime then hero.relicRuntime:Step(dt) end
					end
					for _, ws in ipairs(hero.weapons) do
						local beh = WeaponBehaviorRegistry.Get(ws.id)
						if beh and hero.combatCtx then
							if ws.mirrorDelay ~= nil then
								ws.mirrorDelay -= dt
								if ws.mirrorDelay <= 0 then
									ws.mirrorDelay = nil
									local savedCd = ws.cdTimer
									if savedCd ~= nil then ws.cdTimer = 0 end
									hero.combatCtx._blackMirrorProc = true
									beh.OnTick(ws, 0.001, hero.combatCtx)
									hero.combatCtx._blackMirrorProc = false
									if savedCd ~= nil then ws.cdTimer = savedCd end
								end
							end
							local prevCd = ws.cdTimer
							beh.OnTick(ws, dt, hero.combatCtx)
							if prevCd ~= nil and ws.cdTimer ~= nil and ws.cdTimer > prevCd + 0.05 and ws.mirrorDelay == nil and hero.vowRuntime then
								if hero.vowRuntime:RollBlackMirror(false) then
									ws.mirrorDelay = 0.15
								end
							end
						else
							ws.timer -= dt
							if ws.timer <= 0 then
								local def = WeaponConfig.getWeaponDef(ws.id)
								local lvlData = def and ((def.levels and def.levels[ws.lv]) or def)
								ws.timer = math.max(0.08, (lvlData and lvlData.cd or 1.0) * hero.stats.cooldown)
								fireWeapon(arena, hero, ws)
								if hero.vowRuntime and hero.vowRuntime:RollBlackMirror(false) then
									fireWeapon(arena, hero, ws)
								end
							end
						end
					end
					if hero.vowRuntime then
						hero.vowRuntime:ApplyScreenRicochet(hero.weapons, arena.projs)
						hero.vowRuntime:Step(dt)
					end
				end
			end
		end

		local waves = arena.stage.waves
		local curWave, waveIdx = waves[#waves], #waves
		for i, w in ipairs(waves) do if arena.t >= w.startSec and arena.t < w.endSec then curWave = w; waveIdx = i; break end end
		local endlessScale = if arena.t > arena.stage.durationSec then (1 + (arena.t - arena.stage.durationSec) / 90) else 1.0
		local hpScale = (1 + (waveIdx - 1) * 0.45 + math.min(2.5, arena.t / 300)) * endlessScale

		arena.spawnTimer -= dt * clockMult
		if arena.spawnTimer <= 0 and #arena.mobs < (curWave.maxMobs or 120) then
			arena.spawnTimer = math.max(0.32, curWave.spawnInterval or 0.9)
			local anchor = heroList[math.random(1, #heroList)]
			for _ = 1, (curWave.batchSize or 3) do
				if #arena.mobs >= 165 then break end
				local ang, dist = math.random() * math.pi * 2, 36 + math.random() * 14
				spawnMob(arena, curWave.mobs[math.random(1, #curWave.mobs)], anchor.x + math.cos(ang) * dist, anchor.z + math.sin(ang) * dist, 0, hpScale, false)
			end
		end
		arena.swarmTimer -= dt * clockMult
		if arena.swarmTimer <= 0 then
			arena.swarmTimer = 90
			local anchor = heroList[1]
			broadcastWaveBanner(arena, "⚠ ВОЛНА ОКРУЖЕНИЯ! ⚠", "⚠ SWARM ENCIRCLEMENT! ⚠", "#FF8844", "bossAlert")
			for i = 1, 16 do
				if #arena.mobs >= 175 then break end
				local ang = (math.pi * 2 / 16) * i
				spawnMob(arena, curWave.mobs[1], anchor.x + math.cos(ang) * 38, anchor.z + math.sin(ang) * 30, 0, hpScale * 0.85, false)
			end
		end
		arena.eliteTimer -= dt * clockMult
		if arena.eliteTimer <= 0 then
			arena.eliteTimer = 140
			local anchor, ang = heroList[1], math.random() * math.pi * 2
			spawnMob(arena, curWave.eliteId or curWave.mobs[1], anchor.x + math.cos(ang) * 40, anchor.z + math.sin(ang) * 32, 1, hpScale, false)
			broadcastWaveBanner(arena, "★ ЭЛИТНЫЙ СТРАЖ (НЕСЁТ СУНДУК)! ★", "★ ELITE GUARDIAN (CARRIES CHEST)! ★", "#FFCC33", "bossAlert")
		end
		if arena.t >= arena.stage.durationSec and not arena.stageBossSpawned then
			arena.stageBossSpawned = true
			local bx, bz = findSafeDrySpot(arena, heroList[1].x, heroList[1].z, 32, 40)
			spawnMob(arena, arena.stage.bossId, bx, bz, 2, 1.0, true)
			local sbCfg = GameConfig.Mobs[arena.stage.bossId]
			for _, h in pairs(arena.heroes) do
				GameEvent:FireClient(h.player, "BossAnnouncement", {
					nameRU = sbCfg and sbCfg.titleRU or "ВЛАДЫКА ОКРУГА",
					nameEN = sbCfg and sbCfg.titleEN or "DISTRICT LORD",
					milestoneLv = nil,
					isBloodMoon = true,
				})
			end
			broadcastWaveBanner(arena, "☠ ФИНАЛЬНЫЙ БОСС СЕКТОРА ПРИБЫЛ! ☠", "☠ STAGE BOSS HAS ARRIVED! ☠", "#FF3366", "bossAlert")
		end
		arena.breakableTimer -= dt
		if arena.breakableTimer <= 0 and #arena.breakables < 18 then
			arena.breakableTimer = 8
			local anchor = heroList[1]
			local bx, bz = findSafeDrySpot(arena, anchor.x, anchor.z, 26, 54)
			table.insert(arena.breakables, { uid = allocUid(), asciiId = arena.stage.breakableId or "torch", x = bx, z = bz, hp = 10 })
		end
		local function hurtHero(target: any, rawDmg: number, customInvuln: number?)
			if not target.alive or target.awaitingRevive or target.invulnTimer > 0 or target.lastHitCooldown > 0 then return end
			local mitigated = math.max(1, math.floor(rawDmg - target.stats.armor + 0.5))
			local blockedByShield = 0
			if target.shield then
				target.shield = false; target.invulnTimer = 1.0; blockedByShield = mitigated
				queueFxBurst(arena, target.x, target.z, "#44EEFF", 8); queueSfx(arena, "explosion")
			else
				if (target.bloodShield or 0) > 0 then
					local absorbed = math.min(target.bloodShield, mitigated)
					target.bloodShield -= absorbed
					blockedByShield = absorbed
					mitigated -= absorbed
				end
				if mitigated > 0 then
					target.hp -= mitigated
				end
				target.lastHitCooldown = 0.45
				if customInvuln and customInvuln > 0 then
					target.invulnTimer = math.max(target.invulnTimer, customInvuln)
				end
				queueSfx(arena, "playerHit")
				if target.hp <= 0 then
					target.hp = 0; target.awaitingRevive = true
					GameEvent:FireClient(target.player, "RunEnded", { victory = false, timeSurvived = math.floor(arena.t), level = target.lv, kills = target.kills, goldEarned = math.floor(target.runGold), crystalsEarned = math.floor(target.runCrystals), canReviveFree = (target.revives > 0), reviveCrystalCost = 20, finalized = false, weaponDamage = buildWeaponDamageSummary(target) })
				end
			end
			if target.combatCtx then
				target.combatCtx.Bus:Emit("OnTakeDamage", {
					RawDamage = rawDmg,
					MitigatedDamage = mitigated,
					BlockedByShield = blockedByShield,
					Attacker = nil,
					Survived = (target.hp > 0),
					IsSelfDamage = false,
				})
			end
		end

		if arena.stage.hasLaserHazard then
			arena.laserTimer -= dt
			if arena.laserTimer <= 0 then
				arena.laserTimer = 11
				table.insert(arena.hazards, { kind = "laser_h", z = math.clamp(heroList[1].z + (math.random() - 0.5) * 28, bounds.minZ + 12, bounds.maxZ - 12), warn = true, timer = 1.9, hitCooldown = 0 })
			end
			for i = #arena.hazards, 1, -1 do
				local hz = arena.hazards[i]; hz.timer -= dt
				if hz.warn and hz.timer <= 0 then hz.warn = false; hz.timer = 0.85; queueSfx(arena, "laserZap")
				elseif not hz.warn then
					if hz.timer <= 0 then table.remove(arena.hazards, i)
					else
						hz.hitCooldown -= dt
						if hz.hitCooldown <= 0 then
							hz.hitCooldown = 0.3
							for _, hero in ipairs(heroList) do
								if hero.alive and hero.yHeight < 1.2 and math.abs(hero.z - hz.z) < 4.5 and hero.invulnTimer <= 0 then
									hurtHero(hero, 16, 0.55)
								end
							end
						end
					end
				end
			end
		end

		rebuildGrid(arena)
		local queryBuf = {}
		for i = #arena.projs, 1, -1 do
			local p = arena.projs[i]; p.age += dt
			if p.age >= p.life or not p.owner.alive then table.remove(arena.projs, i)
			else
				if p.kind == "aura" then p.x, p.z = p.owner.x, p.owner.z
				elseif p.kind == "orbit" then
					p.orbitAngle = (p.orbitAngle or 0) + (p.orbitSpeed or 4) * dt
					p.x = p.owner.x + math.cos(p.orbitAngle) * (p.orbitRadius or 11)
					p.z = p.owner.z + math.sin(p.orbitAngle) * (p.orbitRadius or 11)
				elseif p.kind == "boomerang" then
					p.rot += dt * 14
					local px, pz = p.owner.x - p.x, p.owner.z - p.z
					local d = math.sqrt(px * px + pz * pz)
					if d > 0.1 and p.age > 0.35 then p.vx += (px / d) * 120 * dt; p.vz += (pz / d) * 120 * dt end
					p.x += p.vx * dt; p.z += p.vz * dt
				elseif p.kind == "pool" and p.creeping then
					local dx, dz = p.owner.x - p.x, p.owner.z - p.z; local d = math.sqrt(dx * dx + dz * dz)
					if d > 1.5 then p.x += (dx / d) * 7.5 * dt; p.z += (dz / d) * 7.5 * dt end
				elseif p.kind == "strike" then
					if p.isDoubleLightning and not p.doubleStruck and p.age >= p.life * 0.5 then p.doubleStruck = true; table.clear(p.hitList); queueFxBurst(arena, p.x, p.z, p.colorHex, 5) end
				else
					p.x += p.vx * dt; p.z += p.vz * dt
				end
				table.clear(queryBuf); queryMobsInRadius(arena, p.x, p.z, p.radius, queryBuf)
				local ws = p.owner.weaponOrderMap[p.weaponId]
				local dead = false
				for _, m in ipairs(queryBuf) do
					if p.age >= (p.hitList[m.uid] or 0) then
						p.hitList[m.uid] = p.age + (p.tickInterval or 999)
						damageMob(arena, m, p.dmg, p.owner, ws, p.knockback, p.x, p.z, p.bonusCrit, p.lifesteal)
						p.pierce -= 1; if p.pierce <= 0 then dead = true; break end
					end
				end
				if not dead then
					for bi = #arena.breakables, 1, -1 do
						local br = arena.breakables[bi]
						if (br.x - p.x) ^ 2 + (br.z - p.z) ^ 2 <= (p.radius + 2.4) ^ 2 then
							br.hp -= p.dmg
							if br.hp <= 0 then
								local roll = math.random()
								spawnPickup(arena, if roll < 0.5 then "gold" elseif roll < 0.78 then "chicken" elseif roll < 0.91 then "magnet" else "nuke", br.x, br.z, if roll < 0.5 then 25 elseif roll < 0.78 then 35 else 1)
								queueFxBurst(arena, br.x, br.z, "#FFAA44", 5); table.remove(arena.breakables, bi)
							end
						end
					end
				end
				if dead then table.remove(arena.projs, i) end
			end
		end

		for i = #arena.mobs, 1, -1 do
			local m = arena.mobs[i]
			if m.hp <= 0 then
				local killer = heroList[1]; killer.kills += 1
				if m.flags == 1 then killer.elitesKilled = (killer.elitesKilled or 0) + 1 end
				if m.flags == 2 or m.isStageBoss then
					killer.bossesKilled = (killer.bossesKilled or 0) + 1
					local bCfg = GameConfig.Mobs[m.id]
					local bRU = m.customTitleRU or (if m.isBellWarden then "СТРАЖ КОЛОКОЛА" else (bCfg and bCfg.titleRU or "СТРАЖ"))
					local bEN = m.customTitleEN or (if m.isBellWarden then "THE BELL WARDEN" else (bCfg and bCfg.titleEN or "WARDEN"))
					for _, h in pairs(arena.heroes) do
						GameEvent:FireClient(h.player, "BossDefeated", {
							nameRU = bRU,
							nameEN = bEN,
							milestoneLv = m.milestoneLv,
						})
					end
				end
				if killer.weaponOrderMap.a_inquisitor_dome then killer.soulEaterBonus = math.min(65, killer.soulEaterBonus + 0.08) end
				spawnPickup(arena, pickWeightedXpKind(m.xp), m.x, m.z, m.xp)
				if m.goldDrop > 0 then spawnPickup(arena, "gold", m.x + (math.random() - 0.5) * 2, m.z + (math.random() - 0.5) * 2, m.goldDrop) end
				if m.crystalDrop > 0 then
					local bounty = if m.isStageBoss then (DataManager.getProfile(killer.player).CrystalUpgrades.bounty_hunter or 0) else 0
					spawnPickup(arena, "crystal", m.x, m.z, m.crystalDrop + bounty)
				end
				if m.guaranteedChest then spawnPickup(arena, "chest", m.x, m.z, 1) end
				if m.isBellWarden and not arena.vigilWardenDefeated then
					arena.vigilWardenDefeated = true
					broadcastWaveBanner(arena, "★ СТРАЖ КОЛОКОЛА ПОВЕРЖЕН! ПЕРЕПРАВА СВОБОДНА! ★", "★ BELL WARDEN DEFEATED! THE CROSSING IS CLEAR! ★", "#F0C987", "victory")
				end
				if m.isStageBoss and not arena.victoryTriggered then
					arena.victoryTriggered = true
					if arena.endless then broadcastWaveBanner(arena, "★ БОСС ПОВЕРЖЕН! БЕСКОНЕЧНЫЙ РЕЖИМ! ★", "★ BOSS DEFEATED! ENDLESS CONTINUES! ★", "#66FF99", "victory")
					else
						broadcastWaveBanner(arena, "★ ПОБЕДА! БОСС УНИЧТОЖЕН! ★", "★ VICTORY! STAGE BOSS DEFEATED! ★", "#FFEE55", "victory")
						for _, h in ipairs(heroList) do removeHeroFromArena(h.player, true, true) end
						return
					end
				end
				table.remove(arena.mobs, i)
			end
		end

		local CHARGER_IDS = { werewolf = true, reaper = true, vampire_knight = true }
		local RANGED_IDS = { scholar = true, drone = true, cultist = true, seraph = true }

		for _, m in ipairs(arena.mobs) do
			EnemySteering.ClampGroundSafe(m, arena.stageId, bounds)
			if m.aiCooldown > 0 then m.aiCooldown = math.max(0, m.aiCooldown - dt) end
			local target, bestD2 = nil, math.huge
			for _, h in ipairs(heroList) do
				if h.alive and not h.awaitingRevive then
					local d2 = (h.x - m.x) ^ 2 + (h.z - m.z) ^ 2
					if d2 < bestD2 then bestD2 = d2; target = h end
				end
			end
			if target then
				local dx, dz, dist = target.x - m.x, target.z - m.z, math.sqrt(bestD2)
				local isBossRing = (m.flags == 2)
				local isCharger = (not isBossRing) and CHARGER_IDS[m.id] == true
				local isRanged = (not isBossRing) and RANGED_IDS[m.id] == true

				-- Boss Phase-2 Rage transition at 50% HP (unique 4-district cinematic awakening!)
				if isBossRing and not m.bossPhase2 and m.hp > 0 and m.hp <= m.maxHp * 0.50 then
					m.bossPhase2 = true
					m.speed = m.speed * 1.22
					m.dmg = math.floor(m.dmg * 1.15)
					m.aiCooldown = math.min(m.aiCooldown, 0.75)
					queueFxBurst(arena, m.x, m.z, "#FF3366", 14)
					local bCfg = GameConfig.Mobs[m.id]
					local bRU = m.customTitleRU or (if m.isBellWarden then "СТРАЖ КОЛОКОЛА" else (bCfg and bCfg.titleRU or "БОСС"))
					local bEN = m.customTitleEN or (if m.isBellWarden then "THE BELL WARDEN" else (bCfg and bCfg.titleEN or "BOSS"))
					broadcastWaveBanner(arena, "✦ ФАЗА II · " .. bRU .. " ВПАДАЕТ В ЯРОСТЬ! ✦", "✦ PHASE II · " .. bEN .. " ENRAGES! ✦", "#FF4C68", "bossAlert")
				end

				if m.aiState == "windup" then
					m.aiTimer -= dt
					if m.aiTimer <= 0 then
						if isBossRing then
							local atk = m.bossAttackKind or "ring"
							if atk == "slam" then
								-- Detonate telegraphed ground AoE slam!
								local sx, sz, sr = m.bossSlamX, m.bossSlamZ, m.bossSlamR or 11.0
								local slamCol = if m.id == "boss_kernel" then "#55CCFF" elseif m.id == "boss_overlord" or m.id == "donate_chaos_boss" then "#FF3366" else "#FFB830"
								queueFxBurst(arena, sx, sz, slamCol, 12)
								queueSfx(arena, "explosion")
								for _, h in ipairs(heroList) do
									if h.alive and h.invulnTimer <= 0 then
										local hdx, hdz = h.x - sx, h.z - sz
										if hdx * hdx + hdz * hdz <= (sr + 1.2) * (sr + 1.2) then
											hurtHero(h, math.max(10, math.floor(m.dmg * 0.95)))
										end
									end
								end
								-- Overlord Solar Nova also emits a radial bolt ring!
								if m.id == "boss_overlord" or m.id == "donate_chaos_boss" then
									local nBolts = if m.bossPhase2 then 12 else 8
									for k = 1, nBolts do
										if #arena.enemyBolts < 42 then
											local ang = (math.pi * 2 / nBolts) * k + arena.t * 0.4
											table.insert(arena.enemyBolts, { uid = allocUid(), x = sx, z = sz, vx = math.cos(ang) * 28, vz = math.sin(ang) * 28, dmg = math.max(8, math.floor(m.dmg * 0.65)), life = 2.4 })
										end
									end
								end
								if (m.bossSlamsLeft or 0) > 1 then
									m.bossSlamsLeft -= 1
									m.aiState = "windup"
									m.bossWindupDur = if m.bossPhase2 then 0.68 else 0.78
									m.aiTimer = m.bossWindupDur
									m.bossSlamX = target.x + (target.vx or 0) * 0.35
									m.bossSlamZ = target.z + (target.vz or 0) * 0.35
								else
									m.aiState = "chase"
									m.aiCooldown = if m.bossPhase2 then 2.6 else 3.6
								end
							elseif atk == "dash" then
								m.aiState = "boss_dash"
								m.aiTimer = if m.bossPhase2 then 0.56 else 0.52
								queueSfx(arena, "dashWhoosh")
								queueFxBurst(arena, m.x, m.z, "#FF3366", 7)
							elseif atk == "volley" then
								m.aiState = "chase"
								m.aiCooldown = if m.bossPhase2 then 2.8 else 3.8
								queueSfx(arena, "explosion")
								queueFxBurst(arena, m.x, m.z, "#55CCFF", 9)
								local baseAng = math.atan2(m.aiAimZ, m.aiAimX)
								local isSpiral = (m.id == "boss_librarian")
								local count = if isSpiral then (if m.bossPhase2 then 12 else 8) else (if m.bossPhase2 then 7 else 5)
								for k = 1, count do
									if #arena.enemyBolts < 42 then
										local ang = if isSpiral then (baseAng + (math.pi * 2 / count) * k) else (baseAng + (k - (count + 1) * 0.5) * 0.22)
										local spd = if m.bossPhase2 then 33 else 28
										table.insert(arena.enemyBolts, { uid = allocUid(), x = m.x, z = m.z, vx = math.cos(ang) * spd, vz = math.sin(ang) * spd, dmg = math.max(8, math.floor(m.dmg * 0.72)), life = 2.5 })
									end
								end
							else
								m.aiState = "ring"; m.aiTimer = 1.05; table.clear(m.ringHitMap); queueSfx(arena, "explosion")
							end
						elseif isRanged then
							m.aiState = "chase"; m.aiCooldown = 2.9
							if #arena.enemyBolts < 32 then
								table.insert(arena.enemyBolts, { uid = allocUid(), x = m.x, z = m.z, vx = m.aiAimX * 32, vz = m.aiAimZ * 32, dmg = math.max(6, math.floor(m.dmg * 0.85)), life = 2.2 })
							end
						else
							m.aiState = "lunge"; m.aiTimer = 0.36
						end
					end
				elseif m.aiState == "boss_dash" then
					m.aiTimer -= dt
					EnemySteering.StepMove(m, m.aiAimX, m.aiAimZ, m.speed * (if m.bossPhase2 then 3.55 else 3.15), dt, arena.stageId, bounds)
					if m.id == "boss_kernel" and math.random() < dt * 7 and #arena.enemyBolts < 42 then
						table.insert(arena.enemyBolts, { uid = allocUid(), x = m.x, z = m.z, vx = -m.aiAimZ * 20, vz = m.aiAimX * 20, dmg = math.max(7, math.floor(m.dmg * 0.6)), life = 1.8 })
						table.insert(arena.enemyBolts, { uid = allocUid(), x = m.x, z = m.z, vx = m.aiAimZ * 20, vz = -m.aiAimX * 20, dmg = math.max(7, math.floor(m.dmg * 0.6)), life = 1.8 })
					end
					if m.aiTimer <= 0 then
						queueFxBurst(arena, m.x, m.z, "#FF3366", 9)
						m.aiState = "chase"
						m.aiCooldown = if m.bossPhase2 then 2.5 else 3.5
					end
				elseif m.aiState == "lunge" then
					m.aiTimer -= dt
					EnemySteering.StepMove(m, m.aiAimX, m.aiAimZ, m.speed * 2.85, dt, arena.stageId, bounds)
					if m.aiTimer <= 0 then m.aiState = "chase"; m.aiCooldown = 2.4 end
				elseif m.aiState == "ring" then
					m.aiTimer -= dt
					local progress = math.clamp(1 - (m.aiTimer / 1.05), 0, 1)
					local ringR = 4 + progress * 30
					for _, h in ipairs(heroList) do
						if h.alive and not m.ringHitMap[h.player.UserId] and h.yHeight <= 1.15 and h.invulnTimer <= 0 then
							local hd = math.sqrt((h.x - m.x) ^ 2 + (h.z - m.z) ^ 2)
							if math.abs(hd - ringR) <= 2.4 then
								m.ringHitMap[h.player.UserId] = true
								hurtHero(h, math.max(8, math.floor(m.dmg * 0.80)))
							end
						end
					end
					if m.aiTimer <= 0 then m.aiState = "chase"; m.aiCooldown = if m.bossPhase2 then 3.2 else 4.4 end
				else
					if isBossRing and dist <= 40 and m.aiCooldown <= 0 then
						m.bossAttackIdx = (m.bossAttackIdx or 0) + 1
						m.aiAimX = if dist > 0.1 then dx / dist else 1
						m.aiAimZ = if dist > 0.1 then dz / dist else 0
						m.facing = if dx >= 0 then 1 else -1

						-- Select boss-specific or district-specific attack pattern!
						local chosen = "ring"
						if type(m.bossPattern) == "table" and #m.bossPattern > 0 then
							chosen = m.bossPattern[((m.bossAttackIdx - 1) % #m.bossPattern) + 1]
						elseif m.id == "boss_librarian" then
							local cycle = { "volley", "slam", "ring" }
							chosen = cycle[((m.bossAttackIdx - 1) % #cycle) + 1]
						elseif m.id == "boss_kernel" then
							local cycle = if m.bossPhase2 then { "dash", "slam", "ring" } else { "dash", "ring" }
							chosen = cycle[((m.bossAttackIdx - 1) % #cycle) + 1]
						elseif m.id == "boss_overlord" or m.id == "donate_chaos_boss" then
							local cycle = { "dash", "slam", "ring" }
							chosen = cycle[((m.bossAttackIdx - 1) % #cycle) + 1]
						else
							-- boss_ent / Bell Warden (Stage 1)
							local cycle = if m.bossPhase2 then { "slam", "ring", "volley" } else { "slam", "ring" }
							chosen = cycle[((m.bossAttackIdx - 1) % #cycle) + 1]
						end

						m.bossAttackKind = chosen
						m.aiState = "windup"
						if chosen == "slam" then
							m.bossWindupDur = if m.bossPhase2 then 0.82 else 0.96
							m.bossSlamX = target.x + (target.vx or 0) * 0.30
							m.bossSlamZ = target.z + (target.vz or 0) * 0.30
							m.bossSlamR = if m.id == "boss_overlord" then 12.5 else 10.8
							m.bossSlamsLeft = if m.bossPhase2 then 2 else 1
						elseif chosen == "dash" then
							m.bossWindupDur = if m.bossPhase2 then 0.72 else 0.84
						elseif chosen == "volley" then
							m.bossWindupDur = if m.bossPhase2 then 0.74 else 0.86
						else
							m.bossWindupDur = if m.bossPhase2 then 0.78 else 0.90
						end
						m.aiTimer = m.bossWindupDur
					elseif isCharger and dist <= 23 and dist >= 7 and m.aiCooldown <= 0 then
						m.aiState = "windup"; m.aiTimer = 0.62; m.aiAimX = dx / dist; m.aiAimZ = dz / dist; m.facing = if dx >= 0 then 1 else -1
					elseif isRanged and dist <= 34 and m.aiCooldown <= 0 then
						m.aiState = "windup"; m.aiTimer = 0.72; m.aiAimX = if dist > 0.1 then dx / dist else 1; m.aiAimZ = if dist > 0.1 then dz / dist else 0; m.facing = if dx >= 0 then 1 else -1
					elseif isRanged and dist < 13 and dist > 0.1 then
						EnemySteering.StepMove(m, -(dx / dist), -(dz / dist), m.speed * 0.65, dt, arena.stageId, bounds)
						m.facing = if dx >= 0 then 1 else -1
					elseif dist > 0.1 then
						local statusSpd = if target.combatCtx then target.combatCtx.Statuses:GetMoveSpeedMult(m) else 1.0
						local chainSlow = if target.combatCtx and m.chainSlowUntil and target.combatCtx.Clock < m.chainSlowUntil then 0.75 else 1.0
						local cursedSpd = target.enemySpeedMult or 1.0
						local vowSpd = if target.vowRuntime then target.vowRuntime:GetEnemySpeedMult() else 1.0
						local effSpd = m.speed * statusSpd * chainSlow * cursedSpd * vowSpd
						local steerX, steerZ = EnemySteering.ComputeDirection(m, target.x, target.z, arena.stageId, dt)
						EnemySteering.StepMove(m, steerX, steerZ, effSpd, dt, arena.stageId, bounds)
						if math.abs(steerX) > 0.05 then
							m.facing = if steerX >= 0 then 1 else -1
						end
					end
				end

				if dist <= m.radius + 1.8 and (m.flags == 2 or target.yHeight < 2.2) then hurtHero(target, m.dmg) end
			end
		end

		local boltSpdMult = 1.0
		for _, h in ipairs(heroList) do
			if h.vowRuntime then
				local vm = h.vowRuntime:GetEnemySpeedMult()
				if vm < boltSpdMult then boltSpdMult = vm end
			end
		end
		for bi = #arena.enemyBolts, 1, -1 do
			local eb = arena.enemyBolts[bi]; eb.life -= dt; eb.x += eb.vx * boltSpdMult * dt; eb.z += eb.vz * boltSpdMult * dt
			local hitSomeone = false
			if eb.life > 0 then
				for _, h in ipairs(heroList) do
					if h.alive and h.yHeight < 2.2 and ((h.x - eb.x) ^ 2 + (h.z - eb.z) ^ 2 <= 2.3 * 2.3) then
						hitSomeone = true; hurtHero(h, eb.dmg); break
					end
				end
			end
			if eb.life <= 0 or hitSomeone then table.remove(arena.enemyBolts, bi) end
		end

		for i = #arena.pickups, 1, -1 do
			local pk = arena.pickups[i]
			local col = pk.owner
			if not col or not col.alive then
				local bestD2 = math.huge
				for _, h in ipairs(heroList) do
					if h.alive and not h.awaitingRevive then
						local d2, magR = (h.x - pk.x) ^ 2 + (h.z - pk.z) ^ 2, 11 * h.stats.magnet
						if (pk.magnetized or d2 <= magR * magR) and d2 < bestD2 then bestD2 = d2; col = h end
					end
				end
			end
			if col then
				local dx, dz = col.x - pk.x, col.z - pk.z; local d = math.sqrt(dx * dx + dz * dz)
				if pk.kind == "xp1" or pk.kind == "xp2" or pk.kind == "xp3" or pk.kind == "xp4" or pk.kind == "gold" or pk.kind == "crystal" then
					pk.magnetized = true; pk.owner = col
					if d > 0.1 then local s = if d < 6 then 46 else 36; pk.x += (dx / d) * s * dt; pk.z += (dz / d) * s * dt end
				end
				if d <= 2.8 then
					if pk.kind == "xp1" or pk.kind == "xp2" or pk.kind == "xp3" or pk.kind == "xp4" then
						local xpVal = tonumber(pk.extra) or 3
						grantXp(arena, col, xpVal); queueSfx(arena, "xpPickup")
						if col.combatCtx then col.combatCtx.Bus:Emit("OnPickupXP", { Amount = xpVal, Pos = Vector3.new(pk.x, 0, pk.z) }) end
					elseif pk.kind == "gold" then
						local gVal = math.floor((tonumber(pk.extra) or 10) * col.stats.greed * arena.stage.goldMult * (if arena.hyper then 1.5 else 1.0))
						col.runGold += gVal; queueSfx(arena, "goldPickup")
						if col.combatCtx then col.combatCtx.Bus:Emit("OnPickupGold", { Amount = gVal, Pos = Vector3.new(pk.x, 0, pk.z) }) end
					elseif pk.kind == "crystal" then col.runCrystals += math.floor(tonumber(pk.extra) or 1); queueSfx(arena, "goldPickup")
					elseif pk.kind == "chicken" then col.hp = math.min(col.maxHp, col.hp + (tonumber(pk.extra) or 35)); queueSfx(arena, "heal")
					elseif pk.kind == "magnet" then triggerMagnet(arena, col)
					elseif pk.kind == "nuke" then triggerNuke(arena, col)
					elseif pk.kind == "chest" then openTreasureChest(arena, col)
					elseif pk.kind == "floor_passive" and type(pk.extra) == "string" then givePassive(col, pk.extra); queueSfx(arena, "chestJackpot"); DataManager.sendToast(col.player, "Реликвия: " .. pk.extra, "Relic: " .. pk.extra, "#FFEE66") end
					table.remove(arena.pickups, i)
				end
			end
		end
	end

	arena.syncAccum += realDt
	if arena.syncAccum >= SYNC_INTERVAL then
		arena.syncAccum = 0
		local mobsSnap, telegraphsSnap, bossSnap = {}, {}, nil
		for _, m in ipairs(arena.mobs) do
			local isW = if m.aiState == "windup" then 1 else 0
			local statusBits = 0
			for _, h in ipairs(heroList) do
				local stMgr = h.combatCtx and h.combatCtx.Statuses
				local stRec = stMgr and (stMgr :: any)._states and (stMgr :: any)._states[m]
				if stRec and stRec.Effects then
					local ef = stRec.Effects
					if ef.Bleed and ef.Bleed.Stacks > 0 then statusBits = bit32.bor(statusBits, 1) end
					if ef.Burn and ef.Burn.Stacks > 0 then statusBits = bit32.bor(statusBits, 2) end
					if ef.Chill and ef.Chill.Stacks > 0 then statusBits = bit32.bor(statusBits, 4) end
					if ef.Freeze and ef.Freeze.Stacks > 0 then statusBits = bit32.bor(statusBits, 8) end
					if ef.Shock and ef.Shock.Stacks > 0 then statusBits = bit32.bor(statusBits, 16) end
					if ef.Doom and ef.Doom.Stacks > 0 then statusBits = bit32.bor(statusBits, 32) end
					if ef.Plague and ef.Plague.Stacks > 0 then statusBits = bit32.bor(statusBits, 64) end
				end
			end
			table.insert(mobsSnap, { m.uid, m.asciiId, math.floor(m.x * 10) / 10, math.floor(m.z * 10) / 10, math.clamp(math.floor((m.hp / math.max(1, m.maxHp)) * 100), 0, 100), m.facing, m.flags, isW, statusBits })
			if m.aiState == "windup" and #telegraphsSnap < 16 then
				if m.flags == 2 then
					local atk = m.bossAttackKind or "ring"
					local prog = math.clamp(1 - (m.aiTimer / math.max(0.1, m.bossWindupDur or 0.9)), 0, 1)
					if atk == "slam" then
						table.insert(telegraphsSnap, { kind = "slam", x = math.floor((m.bossSlamX or m.x) * 10) / 10, z = math.floor((m.bossSlamZ or m.z) * 10) / 10, r = math.floor((m.bossSlamR or 11.0) * 10) / 10, prog = math.floor(prog * 100) / 100 })
					elseif atk == "dash" then
						table.insert(telegraphsSnap, { kind = "dash", x = math.floor(m.x * 10) / 10, z = math.floor(m.z * 10) / 10, dx = math.floor(m.aiAimX * 100) / 100, dz = math.floor(m.aiAimZ * 100) / 100, len = 34, prog = math.floor(prog * 100) / 100 })
					elseif atk == "volley" then
						table.insert(telegraphsSnap, { kind = "volley", x = math.floor(m.x * 10) / 10, z = math.floor(m.z * 10) / 10, r = 8.0, prog = math.floor(prog * 100) / 100 })
					else
						table.insert(telegraphsSnap, { kind = "ring", x = math.floor(m.x * 10) / 10, z = math.floor(m.z * 10) / 10, r = 5.5 + prog * 3.0 })
					end
				else
					local isBolt = (m.id == "scholar" or m.id == "drone" or m.id == "cultist" or m.id == "seraph")
					table.insert(telegraphsSnap, { kind = if isBolt then "bolt" else "lunge", x = math.floor(m.x * 10) / 10, z = math.floor(m.z * 10) / 10, dx = math.floor(m.aiAimX * 100) / 100, dz = math.floor(m.aiAimZ * 100) / 100, len = if isBolt then 24 else 17 })
				end
			elseif m.aiState == "ring" then
				local progress = math.clamp(1 - (m.aiTimer / 1.05), 0, 1)
				table.insert(telegraphsSnap, { kind = "ring", x = math.floor(m.x * 10) / 10, z = math.floor(m.z * 10) / 10, r = math.floor((4 + progress * 30) * 10) / 10 })
			end
			if m.flags == 2 and (not bossSnap or m.isStageBoss) then
				local bCfg = GameConfig.Mobs[m.id]
				local tRU = m.customTitleRU or (if m.isBellWarden then "СТРАЖ КОЛОКОЛА [ДОЗОР]" else (bCfg and bCfg.titleRU or m.id))
				local tEN = m.customTitleEN or (if m.isBellWarden then "THE BELL WARDEN [WATCH]" else (bCfg and bCfg.titleEN or m.id))
				if m.milestoneLv then
					tRU = string.format("%s [УР.%d]", tRU, m.milestoneLv)
					tEN = string.format("%s [LV.%d]", tEN, m.milestoneLv)
				end
				bossSnap = { nameKey = tRU, titleRU = tRU, titleEN = tEN, asciiId = m.asciiId, hp = math.max(0, math.floor(m.hp)), maxHp = math.floor(m.maxHp), x = math.floor(m.x * 10) / 10, z = math.floor(m.z * 10) / 10, phase = if m.bossPhase2 then 2 else 1, milestoneLv = m.milestoneLv, isBloodMoon = m.isBloodMoon, isStageBoss = m.isStageBoss }
			end
		end
		local boltsSnap = {}; for _, eb in ipairs(arena.enemyBolts) do table.insert(boltsSnap, { eb.uid, math.floor(eb.x * 10) / 10, math.floor(eb.z * 10) / 10 }) end
		local projsSnap = {}; for _, p in ipairs(arena.projs) do table.insert(projsSnap, { p.uid, p.asciiId, math.floor(p.x * 10) / 10, math.floor(p.z * 10) / 10, math.floor(p.radius * 10) / 10, math.floor(p.rot * 100) / 100, p.colorHex }) end
		for _, h in ipairs(heroList) do
			if h.combatCtx and h.combatCtx.Visuals then
				for _, v in ipairs(h.combatCtx.Visuals) do
					table.insert(projsSnap, { v.uid, v.asciiId, math.floor(v.x * 10) / 10, math.floor(v.z * 10) / 10, math.floor(v.radius * 10) / 10, math.floor(v.rot * 100) / 100, v.colorHex })
				end
			end
		end
		local pickupsSnap = {}; for _, pk in ipairs(arena.pickups) do table.insert(pickupsSnap, { pk.uid, pk.kind, math.floor(pk.x * 10) / 10, math.floor(pk.z * 10) / 10, pk.extra }) end
		local brSnap = {}; for _, br in ipairs(arena.breakables) do table.insert(brSnap, { br.uid, br.asciiId, math.floor(br.x * 10) / 10, math.floor(br.z * 10) / 10 }) end
		local hzSnap = {}; for _, hz in ipairs(arena.hazards) do table.insert(hzSnap, { kind = hz.kind, z = hz.z, warn = hz.warn }) end
		local hasFx = (#arena.fxHits > 0 or #arena.fxBursts > 0 or #arena.fxSlashes > 0 or arena.fxSfx ~= nil)
		local vigilSnap = { fires = arena.vigilFires, firesLit = arena.vigilFiresLitCount, stations = arena.vigilStations, stationsCount = arena.vigilStationsCount, chartBound = arena.vigilChartBound, hearth = arena.vigilHearthLit, bell = arena.vigilBellTolled, wardenDone = arena.vigilWardenDefeated }

		for _, hero in ipairs(heroList) do
			local heroAct = if hero.jumpTimer > 0 then "jump" elseif hero.dashTimer > 0 then "dash" elseif hero.slashTimer > 0 then ("slash" .. tostring(math.clamp(hero.slashComboStep or 1, 1, 3))) elseif (math.abs(hero.vx) + math.abs(hero.vz)) > 0.6 then "walk" else "idle"
			local wSnap = {}; for _, ws in ipairs(hero.weapons) do table.insert(wSnap, { id = ws.id, lv = ws.lv, evolved = ws.evolved }) end
			local pSnap = {}; for _, p in ipairs(hero.passives) do table.insert(pSnap, { id = p.id, lv = p.lv }) end
			local allies = {}
			if arena.isCoop then
				for _, other in ipairs(heroList) do
					if other ~= hero then
						table.insert(allies, { uid = other.player.UserId, name = other.player.DisplayName, id = other.id, skinId = other.skinId, x = math.floor(other.x * 10) / 10, z = math.floor(other.z * 10) / 10, vx = math.floor(other.vx * 10) / 10, vz = math.floor(other.vz * 10) / 10, aimX = math.floor(other.aimX * 100) / 100, aimZ = math.floor(other.aimZ * 100) / 100, facing = other.facing, hp = math.floor(other.hp), maxHp = math.floor(other.maxHp) })
					end
				end
			end
			local bsCapPct = if hero.combatCtx then (hero.combatCtx:GetStats().BloodShieldCapPct or 0) else 0
			local maxBloodShield = math.floor((hero.maxHp or 100) * math.max(0, bsCapPct))
			local curBloodShield = math.floor(hero.bloodShield or 0)
			local hCfgSync = GameConfig.Heroes[hero.id] or GameConfig.Heroes.hero_cassian
			local effDashMax = math.max(0.5, hero.dashMaxCooldown or hCfgSync.dashCooldown or 4.0)
			local effSlashMax = math.max(0.5, hero.slashMaxCooldown or hCfgSync.slashCooldown or 3.0)
			local nextComboStep = ((hero.slashComboStep or 0) % 3) + 1
			StateSync:FireClient(hero.player, {
				t = math.floor(arena.t * 10) / 10, stageId = arena.stageId, hyper = arena.hyper, endless = arena.endless,
				paused = hero.awaitingLevelUp or hero.awaitingPOI or hero.awaitingRevive,
				hero = { id = hero.id, skinId = hero.skinId, x = math.floor(hero.x * 10) / 10, y = math.floor(hero.yHeight * 100) / 100, z = math.floor(hero.z * 10) / 10, vx = math.floor(hero.vx * 10) / 10, vz = math.floor(hero.vz * 10) / 10, aimX = math.floor(hero.aimX * 100) / 100, aimZ = math.floor(hero.aimZ * 100) / 100, facing = hero.facing, action = heroAct, dashCd = math.floor(math.max(0, hero.dashCooldown) * 100) / 100, dashMax = math.floor(effDashMax * 100) / 100, slashCd = math.floor(math.max(0, hero.slashCooldown) * 100) / 100, slashMax = math.floor(effSlashMax * 100) / 100, slashNextStep = nextComboStep, hp = math.floor(hero.hp), maxHp = math.floor(hero.maxHp), bloodShield = curBloodShield, maxBloodShield = maxBloodShield, shield = hero.shield, invuln = hero.invulnTimer > 0, lv = hero.lv, xp = math.floor(hero.xp), nextXp = hero.nextXp, kills = hero.kills, runGold = math.floor(hero.runGold), runCrystals = math.floor(hero.runCrystals), rerolls = hero.rerolls, skips = hero.skips, banishes = hero.banishes, revives = hero.revives, weapons = wSnap, passives = pSnap, vows = hero.vows, maxWeaponSlots = hero.maxWeaponSlots, schoolCounts = hero.schoolCounts },
				vigil = vigilSnap, poi = if arena.poiState then WorldPOIDirector.BuildSnapshot(arena.poiState) else nil, telegraphs = telegraphsSnap, enemyBolts = boltsSnap,
				allies = allies, boss = bossSnap, mobs = mobsSnap, projs = projsSnap, pickups = pickupsSnap, breakables = brSnap, hazards = hzSnap,
			})
			if hasFx then GameEvent:FireClient(hero.player, "CombatFX", { hits = arena.fxHits, bursts = arena.fxBursts, slashes = arena.fxSlashes, sfx = arena.fxSfx }) end
		end
		table.clear(arena.fxHits); table.clear(arena.fxBursts); table.clear(arena.fxSlashes); arena.fxSfx = nil
	end
end

function SimulationEngine.init(dataMgr: any) DataManager = dataMgr end
function SimulationEngine.isPlayerInRun(player: Player): boolean return playerArena[player.UserId] ~= nil end

function SimulationEngine.startRun(player: Player, opts: any)
	opts = opts or {}
	local prof = DataManager.getProfile(player)
	local reqHero = GameConfig.resolveHeroId(opts.heroId)
	local reqStage = GameConfig.resolveStageId(opts.stageId)
	local heroId = if GameConfig.Heroes[reqHero] and prof.UnlockedHeroes[reqHero] then reqHero else "hero_cassian"
	local stageId = if GameConfig.Stages[reqStage] and prof.UnlockedStages[reqStage] then reqStage else "stage_01"
	if playerArena[player.UserId] then removeHeroFromArena(player, false, false) end
	local stage, isCoop, arena = GameConfig.Stages[stageId], (opts.coop == true), nil
	if isCoop then for _, a in pairs(arenas) do if a.isCoop and a.stageId == stageId then arena = a; break end end end
	if not arena then
		local slotIdx = if isCoop then 0 else nextSoloSlot
		if not isCoop then nextSoloSlot += 1 end
		arena = { id = nextArenaId, slotIndex = slotIdx, originX = slotIdx * (GameConfig.ArenaSpacing or 900), isCoop = isCoop, stageId = stageId, stage = stage, hyper = (opts.hyper == true), endless = (opts.endless == true), t = 0, enemyHpMult = 1.0, spatialGrid = SpatialGrid.new(16), poiState = WorldPOIDirector.CreateArenaPOIs(stage.bounds), spawnTimer = 0.25, eliteTimer = 75, swarmTimer = 90, breakableTimer = 2, laserTimer = 6, stageBossSpawned = false, triggeredBossLevels = {}, victoryTriggered = false, heroes = {}, mobs = {}, projs = {}, pickups = {}, breakables = {}, hazards = {}, grid = {}, enemyBolts = {}, vigilFires = {}, vigilFiresLitCount = 0, vigilStations = {}, vigilStationsCount = 0, vigilChartBound = false, vigilHearthLit = false, vigilBellTolled = false, vigilWardenDefeated = false, fxHits = {}, fxBursts = {}, fxSlashes = {}, fxSfx = nil, syncAccum = 0 }
		nextArenaId += 1; arenas[arena.id] = arena
		if stage.floorPassives then for _, fp in ipairs(stage.floorPassives) do spawnPickup(arena, "floor_passive", fp.x, fp.z, fp.id) end end
		for i = 1, 6 do
			local bx, bz = findSafeDrySpot(arena, 0, -6, 22, 46)
			table.insert(arena.breakables, { uid = allocUid(), asciiId = stage.breakableId or "torch", x = bx, z = bz, hp = 10 })
		end
	end
	local hCfg, gu, cu, passes = GameConfig.Heroes[heroId], prof.GoldUpgrades or {}, prof.CrystalUpgrades or {}, prof.OwnedPasses or {}
	local rb = 1 + (gu.rerolls or 0) + (if passes.pass_vip then 2 else 0)
	local rawEqSkin = if prof.EquippedSkins then prof.EquippedSkins[heroId] else nil
	local validSkinId: string? = nil
	if type(rawEqSkin) == "string" and rawEqSkin ~= "" and rawEqSkin ~= "default" and prof.UnlockedSkins and prof.UnlockedSkins[rawEqSkin] == true then
		validSkinId = rawEqSkin
	end
	local hero = {
		player = player, id = heroId, skinId = validSkinId, x = 0, z = 0, vx = 0, vz = 0, moveX = 0, moveZ = 0, aimX = 1, aimZ = 0, facing = 1,
		hp = hCfg.maxHp or 100, maxHp = hCfg.maxHp or 100, shield = (cu.terminal_shield or 0) > 0,
		shieldTimer = if (cu.terminal_shield or 0) >= 2 then 18 else 25, magnetTimer = if (cu.soul_magnet or 0) >= 2 then 30 else 45,
		invulnTimer = 1.5, lv = 1, xp = 0, nextXp = GameConfig.getXpForLevel(1), kills = 0, elitesKilled = 0, bossesKilled = 0, evolutionsInRun = 0, runGold = 0, runCrystals = 0,
		rerolls = rb, skips = rb, banishes = 1 + (gu.rerolls or 0), revives = gu.revival or 0,
		weapons = {}, weaponOrderMap = {}, passives = {}, passiveMap = {}, banished = {}, maxWeaponSlots = 6, stats = {},
		levelsSinceRarePlus = 0, lastOfferedIds = {}, limitBreakBonuses = { might = 0, area = 0, critMult = 0, cooldown = 0 }, schoolCounts = {}, vows = {},
		soulEaterBonus = 0, awaitingLevelUp = false, awaitingPOI = false, altarHpPenaltyPct = 0, pendingLevelUps = 0, currentChoices = nil, awaitingRevive = false, alive = true, lastHitCooldown = 0,
		yHeight = 0, jumpTimer = 0, jumpCooldown = 0, safeX = 0, safeZ = 0,
		dashTimer = 0, dashCooldown = 0, dashMaxCooldown = hCfg.dashCooldown or 4.0, dashDirX = 1, dashDirZ = 0,
		slashTimer = 0, slashCooldown = 0, slashMaxCooldown = hCfg.slashCooldown or 3.0, slashComboWindow = 0, slashComboStep = 0, slashQueuedLunge = false, isLunging = false,
		vigilBladeDamage = 0,
		vigilBonusMight = (arena.vigilFiresLitCount or 0) * 0.12,
		vigilBonusCooldown = if arena.vigilStations and arena.vigilStations["mill"] then 0.10 else 0,
		vigilBonusSpeed = if arena.vigilStations and arena.vigilStations["mill"] then 0.10 else 0,
		vigilBonusArea = if arena.vigilStations and arena.vigilStations["stars"] then 0.16 else 0,
		vigilBonusCrit = if arena.vigilStations and arena.vigilStations["stars"] then 0.10 else 0,
		vigilBonusAmount = if arena.vigilStations and arena.vigilStations["beacon"] then 1 else 0,
		vigilBonusHp = if arena.vigilHearthLit then 25 else 0,
	}
	hero.combatCtx = CombatRunContext.new(hero, arena.spatialGrid, {
		AllocUid = allocUid,
		QueueFxHit = function(x, z, dmg, isCrit) queueFxHit(arena, x, z, dmg, isCrit) end,
		QueueFxBurst = function(x, z, hex, cnt) queueFxBurst(arena, x, z, hex, cnt) end,
		QueueSfx = function(sfx) queueSfx(arena, sfx) end,
		GetEnemyBolts = function() return arena.enemyBolts end,
		GetPickups = function() return arena.pickups end,
		OnWeaponDamage = function(weaponId, amount)
			local ws = hero.weaponOrderMap[weaponId]
			if ws then ws.totalDamage = (ws.totalDamage or 0) + amount end
		end,
	})
	hero.relicRuntime = RelicBehaviors.new(hero.combatCtx)
	hero.vowRuntime = VowBehaviors.new(hero.combatCtx)
	recalcHeroStats(hero); hero.hp = hero.maxHp; giveWeapon(hero, hCfg.startWeapon or "w_cinder_lash")
	arena.heroes[player.UserId] = hero; playerArena[player.UserId] = arena
	local fw = stage.waves[1]; if fw then for i = 1, 6 do local ang = (math.pi * 2 / 6) * i; spawnMob(arena, fw.mobs[1], math.cos(ang) * 28, math.sin(ang) * 22, 0, 1.0, false) end end
	GameEvent:FireClient(player, "RunStarted", { stageId = stageId, heroId = heroId, skinId = hero.skinId, arenaOriginX = arena.originX, arenaBounds = stage.bounds })
	if (cu.start_level or 0) > 0 then hero.pendingLevelUps += cu.start_level; hero.lv += cu.start_level; hero.nextXp = GameConfig.getXpForLevel(hero.lv); promptNextLevelUp(hero) end
end

function SimulationEngine.endRun(player: Player, _evacuate: boolean?) removeHeroFromArena(player, true, false) end

local function safeFinite(raw: any, fallback: number): number
	local n = tonumber(raw)
	if n == nil or n ~= n or math.abs(n) == math.huge then
		return fallback
	end
	return n
end

function SimulationEngine.onPlayerInput(player: Player, moveX: number, moveZ: number, aimX: number, aimZ: number)
	local arena = playerArena[player.UserId]; local hero = arena and arena.heroes[player.UserId]; if not hero then return end
	local mx = math.clamp(safeFinite(moveX, 0), -1, 1)
	local mz = math.clamp(safeFinite(moveZ, 0), -1, 1)
	local mag = math.sqrt(mx * mx + mz * mz); if mag > 1 then mx /= mag; mz /= mag end
	hero.moveX, hero.moveZ = mx, mz
	if mag > 0.1 then hero.aimX, hero.aimZ = mx / mag, mz / mag
	else
		local ax, az = safeFinite(aimX, 0), safeFinite(aimZ, 0)
		local am = math.sqrt(ax * ax + az * az)
		if am > 0.1 and am < math.huge then hero.aimX, hero.aimZ = ax / am, az / am end
	end
end

function SimulationEngine.onSelectLevelUp(player: Player, choiceIndex: number)
	local arena = playerArena[player.UserId]; local hero = arena and arena.heroes[player.UserId]
	if not hero or not hero.awaitingLevelUp or not hero.currentChoices then return end
	local c = hero.currentChoices[choiceIndex]; if not c then return end
	local prof = DataManager.getProfile(player)
	local kind = c.Kind or c.kind
	local itemId = c.Id or c.id

	if kind == "weapon" then
		giveWeapon(hero, itemId)
		prof.DiscoveredItems[itemId] = true
	elseif kind == "passive" then
		givePassive(hero, itemId)
		prof.DiscoveredItems[itemId] = true
	elseif kind == "ascended" then
		local baseId = c.BaseWeaponId
		local replaced = false
		for _, ws in ipairs(hero.weapons) do
			if ws.id == baseId then
				local oldBeh = WeaponBehaviorRegistry.Get(ws.id)
				if oldBeh and hero.combatCtx then oldBeh.OnUnequip(ws, hero.combatCtx) end
				hero.weaponOrderMap[ws.id] = nil
				ws.id = itemId; ws.lv = 1; ws.evolved = true; ws.timer = 0.05
				hero.weaponOrderMap[itemId] = ws
				local newBeh = WeaponBehaviorRegistry.Get(itemId)
				if newBeh and hero.combatCtx then newBeh.OnEquip(ws, hero.combatCtx) end
				replaced = true
				break
			end
		end
		if not replaced then
			local ws = { id = itemId, lv = 1, evolved = true, timer = 0.05, totalDamage = 0 }
			table.insert(hero.weapons, ws); hero.weaponOrderMap[itemId] = ws
			local newBeh = WeaponBehaviorRegistry.Get(itemId)
			if newBeh and hero.combatCtx then newBeh.OnEquip(ws, hero.combatCtx) end
		end
		prof.DiscoveredItems[itemId] = true
		prof.Stats.EvolutionsDone += 1
		hero.evolutionsInRun = (hero.evolutionsInRun or 0) + 1
		DataManager.markDirty(player)
		recalcHeroStats(hero)
	elseif kind == "fusion" then
		local pair = c.FusionPair
		if pair then
			for i = #hero.weapons, 1, -1 do
				local wid = hero.weapons[i].id
				if wid == pair[1] or wid == pair[2] then
					local oldBeh = WeaponBehaviorRegistry.Get(wid)
					if oldBeh and hero.combatCtx then oldBeh.OnUnequip(hero.weapons[i], hero.combatCtx) end
					hero.weaponOrderMap[wid] = nil
					table.remove(hero.weapons, i)
				end
			end
		end
		local ws = { id = itemId, lv = 1, evolved = true, timer = 0.05, totalDamage = 0 }
		table.insert(hero.weapons, ws); hero.weaponOrderMap[itemId] = ws
		local fBeh = WeaponBehaviorRegistry.Get(itemId)
		if fBeh and hero.combatCtx then fBeh.OnEquip(ws, hero.combatCtx) end
		prof.DiscoveredItems[itemId] = true
		prof.Stats.EvolutionsDone += 1
		hero.evolutionsInRun = (hero.evolutionsInRun or 0) + 1
		DataManager.markDirty(player)
		recalcHeroStats(hero)
	elseif kind == "limit_break" then
		local stKey = c.LimitBreakStat or "might"
		hero.limitBreakBonuses = hero.limitBreakBonuses or { might = 0, area = 0, critMult = 0, cooldown = 0 }
		if stKey == "might" then hero.limitBreakBonuses.might += 0.06
		elseif stKey == "area" then hero.limitBreakBonuses.area += 0.04
		elseif stKey == "critMult" then hero.limitBreakBonuses.critMult += 0.05
		elseif stKey == "cooldown" then hero.limitBreakBonuses.cooldown += 0.03 end
		recalcHeroStats(hero)
	elseif kind == "gold" or kind == "bonus_gold" then
		hero.runGold += 250
	elseif kind == "heal" or kind == "bonus_heal" then
		hero.hp = math.min(hero.maxHp, hero.hp + math.floor(hero.maxHp * 0.35))
	end

	recalcHeroStats(hero)
	hero.pendingLevelUps = math.max(0, hero.pendingLevelUps - 1)
	promptNextLevelUp(hero, false)
end

function SimulationEngine.onLevelUpUtility(player: Player, kind: string, banishIndex: number?)
	local arena = playerArena[player.UserId]; local hero = arena and arena.heroes[player.UserId]
	if not hero or not hero.awaitingLevelUp then return end
	if kind == "reroll" and hero.rerolls > 0 then
		hero.rerolls -= 1
		promptNextLevelUp(hero, true)
	elseif kind == "skip" and hero.skips > 0 then
		hero.skips -= 1
		hero.pendingLevelUps = math.max(0, hero.pendingLevelUps - 1)
		hero.xp += math.floor(hero.nextXp * 0.25)
		promptNextLevelUp(hero, false)
	elseif kind == "banish" and hero.banishes > 0 and hero.currentChoices and banishIndex then
		local t = hero.currentChoices[banishIndex]
		local banId = t and (t.Id or t.id)
		if banId then
			hero.banishes -= 1
			hero.banished[banId] = true
			hero.pendingLevelUps = math.max(0, hero.pendingLevelUps - 1)
			hero.xp += math.floor(hero.nextXp * 0.10)
			promptNextLevelUp(hero, false)
		end
	end
end

function SimulationEngine.onUseRevive(player: Player, source: string, fromServerSupplyDrop: boolean?)
	local arena = playerArena[player.UserId]; local hero = arena and arena.heroes[player.UserId]
	if not hero or not hero.awaitingRevive then return end
	local ok = false
	if source == "free" and hero.revives > 0 then hero.revives -= 1; ok = true
	elseif source == "crystal" then
		local prof = DataManager.getProfile(player)
		if prof.Crystals >= 20 then prof.Crystals -= 20; DataManager.markDirty(player); DataManager.syncProfileToClient(player); ok = true
		else DataManager.sendToast(player, "Недостаточно кристаллов (нужно 20 ❖)!", "Not enough Crystals (20 ❖)!", "#E05A5A") end
	elseif source == "donate" and fromServerSupplyDrop == true then ok = true end
	if ok then hero.awaitingRevive = false; hero.hp = hero.maxHp; hero.invulnTimer = 3.0; triggerNuke(arena, hero); broadcastWaveBanner(arena, "✚ ВОЗРОЖДЕНИЕ ДОЗОРА! (100% ОЗ) ✚", "✚ VIGIL REVIVAL! (100% HP) ✚", "#4CC9B0", "heal") end
end

function SimulationEngine.triggerSupplyDrop(player: Player, dropSkuId: string): boolean
	local arena = playerArena[player.UserId]; local hero = arena and arena.heroes[player.UserId]; if not arena or not hero then return false end
	if dropSkuId == "drop_evo_chest" then spawnPickup(arena, "chest", hero.x + 5, hero.z, 1); queueFxBurst(arena, hero.x + 5, hero.z, "#FFD700", 8); queueSfx(arena, "chestJackpot"); return true
	elseif dropSkuId == "drop_nuke_magnet" then triggerNuke(arena, hero); triggerMagnet(arena, hero); return true
	elseif dropSkuId == "drop_revive" then
		if hero.awaitingRevive then SimulationEngine.onUseRevive(player, "donate", true) else hero.hp = hero.maxHp; hero.revives += 1; hero.invulnTimer = 2.0; queueFxBurst(arena, hero.x, hero.z, "#66FF88", 8); queueSfx(arena, "heal") end
		return true
	end
	return false
end

function SimulationEngine.triggerMobDonation(player: Player, mobSkuId: string): boolean
	local arena = playerArena[player.UserId]; local hero = arena and arena.heroes[player.UserId]; if not arena or not hero then return false end
	if mobSkuId == "mob_goblin_rush" then
		broadcastWaveBanner(arena, "[$] ДОНАТ: ЗОЛОТАЯ ЛИХОРАДКА (10 ГОБЛИНОВ)! [$]", "[$] DONATE: GOLD RUSH (10 GOBLINS)! [$]", "#FFD700", "bossAlert")
		for i = 1, 10 do local ang = (math.pi * 2 / 10) * i; spawnMob(arena, "donate_goblin", hero.x + math.cos(ang) * 26, hero.z + math.sin(ang) * 20, 3, 1.0, false) end
		return true
	elseif mobSkuId == "mob_mimic" then
		broadcastWaveBanner(arena, "[M] ДОНАТ: ПРИЗВАН АЛЧНЫЙ МИМИК! [M]", "[M] DONATE: GREEDY MIMIC SUMMONED! [M]", "#FFAA22", "bossAlert")
		spawnMob(arena, "donate_mimic", hero.x + 28, hero.z, 4, 1.0, false); return true
	elseif mobSkuId == "mob_chaos_boss" then
		broadcastWaveBanner(arena, "[Ω] ДОНАТ: РЕЙД-БОСС АРХИТЕКТОР ХАОСА! [Ω]", "[Ω] DONATE: CHAOS ARCHITECT RAID BOSS! [Ω]", "#FF44FF", "bossAlert")
		spawnMob(arena, "donate_chaos_boss", hero.x + 34, hero.z, 2, 1.0, false); return true
	end
	return false
end

function SimulationEngine.onPOIAction(player: Player, payload: any)
	local arena = playerArena[player.UserId]
	local hero = arena and arena.heroes[player.UserId]
	if not arena or not hero or type(payload) ~= "table" then return end
	local act = tostring(payload.action or "")
	local prof = DataManager.getProfile(player)

	if act == "CloseModal" or act == "ClaimCoffer" then
		hero.awaitingPOI = false
		return

	elseif act == "SelectVow" then
		local beaconId = tostring(payload.beaconId or "")
		local vowId = tostring(payload.vowId or "")
		-- Server authority check: Beacon MUST exist in Lit state (prevents remote vow-stacking exploit!)
		local targetBeacon: any = nil
		if arena.poiState and arena.poiState.Beacons then
			for _, b in ipairs(arena.poiState.Beacons) do
				if b.Id == beaconId then targetBeacon = b; break end
			end
		end
		if not targetBeacon or targetBeacon.State ~= "Lit" then
			hero.awaitingPOI = false
			return
		end
		-- Verify vowId was offered by this beacon (if OfferedVows populated) and not already owned
		if type(targetBeacon.OfferedVows) == "table" and #targetBeacon.OfferedVows > 0 then
			local offered = false
			for _, ov in ipairs(targetBeacon.OfferedVows) do
				if ov.Id == vowId then offered = true; break end
			end
			if not offered then
				return
			end
		end
		hero.vows = hero.vows or {}
		if hero.vows[vowId] then
			targetBeacon.State = "Claimed"
			hero.awaitingPOI = false
			return
		end
		local vDef = VowRegistry.Get(vowId)
		if vDef then
			hero.vows[vowId] = true
			if vDef.Bonuses then
				if vDef.Bonuses.revives then hero.revives += vDef.Bonuses.revives end
				if vDef.Bonuses.instantHealPct then hero.hp = hero.maxHp end
			end
			if vowId == "v_reforge" and hero.vowRuntime then
				hero.vowRuntime:ApplyReforge(
					hero,
					function(wId) giveWeapon(hero, wId) end,
					function(rId) givePassive(hero, rId) end
				)
			end
			recalcHeroStats(hero)
			if vDef.Bonuses and vDef.Bonuses.instantHealPct then hero.hp = hero.maxHp end
			DataManager.sendToast(player, "Обет принят: " .. vDef.TitleRU, "Vow sworn: " .. vDef.TitleEN, vDef.ColorHex or "#E5C07B")
		end
		targetBeacon.State = "Claimed"
		hero.awaitingPOI = false
		return

	elseif act == "MerchantBuy" then
		local mId = tostring(payload.merchantId or "")
		local slotIdx = tonumber(payload.slotIndex) or 0
		if not arena.poiState then return end
		local targetMerchant: any = nil
		for _, m in ipairs(arena.poiState.Merchants) do
			if m.Id == mId then targetMerchant = m; break end
		end
		if not targetMerchant then return end
		-- Proximity check (prevents remote shopping from across the map)
		local maxR = WorldPOIDirector.INTERACT_RADIUS + 10
		if (hero.x - targetMerchant.X) ^ 2 + (hero.z - targetMerchant.Z) ^ 2 > maxR * maxR then return end
		local slot: any = nil
		for _, s in ipairs(targetMerchant.Stock) do
			if s.SlotIndex == slotIdx then slot = s; break end
		end
		if not slot or slot.Sold then return end
		if hero.runGold < slot.Price then
			DataManager.sendToast(player, "Недостаточно золота забега!", "Not enough Run Gold!", "#E05A5A")
			return
		end
		hero.runGold -= slot.Price
		slot.Sold = true
		if slot.Kind == "relic" and slot.ItemId then
			givePassive(hero, slot.ItemId)
			prof.DiscoveredItems[slot.ItemId] = true
		elseif slot.Kind == "heal" then
			hero.hp = math.min(hero.maxHp, hero.hp + math.floor(hero.maxHp * 0.50))
		elseif slot.Kind == "utility" then
			hero.rerolls += 1
			hero.banishes += 1
		end
		recalcHeroStats(hero)
		DataManager.sendToast(player, "Куплено: " .. slot.TitleRU, "Purchased: " .. slot.TitleEN, "#E5C07B")
		-- Re-send refreshed merchant modal
		GameEvent:FireClient(player, "OpenPOIModal", {
			kind = "Merchant",
			merchantId = targetMerchant.Id,
			runGold = math.floor(hero.runGold),
			restockSec = math.floor(targetMerchant.RestockTimer),
			stock = targetMerchant.Stock,
		})
		return

	elseif act == "AltarDeal" then
		local aId = tostring(payload.altarId or "")
		local dealType = tostring(payload.dealType or "")
		local pickId = tostring(payload.pickId or "")
		local targetAltar: any = nil
		if arena.poiState then
			for _, a in ipairs(arena.poiState.Altars) do
				if a.Id == aId then targetAltar = a; break end
			end
		end
		if not targetAltar or targetAltar.State ~= "Active" then
			hero.awaitingPOI = false
			return
		end
		local maxAltarR = WorldPOIDirector.INTERACT_RADIUS + 10
		if (hero.x - targetAltar.X) ^ 2 + (hero.z - targetAltar.Z) ^ 2 > maxAltarR * maxAltarR then
			hero.awaitingPOI = false
			return
		end
		if dealType == "cursed_item" then
			local validPick = false
			if type(targetAltar.CursedChoices) == "table" then
				for _, cc in ipairs(targetAltar.CursedChoices) do
					if cc.Id == pickId then validPick = true; break end
				end
			end
			if not validPick then return end
			local cDef = ItemRegistry.Get(pickId)
			if cDef then
				givePassive(hero, cDef.Id)
				prof.DiscoveredItems[cDef.Id] = true
				DataManager.sendToast(player, "Проклятый дар принят: " .. cDef.TitleRU, "Cursed Relic claimed: " .. cDef.TitleEN, "#FF3B5C")
			end
		elseif dealType == "contract" then
			if pickId == "contract_hp_for_mythic" then
				hero.altarHpPenaltyPct = (hero.altarHpPenaltyPct or 0) + 0.25
				local mythicPool = {}
				for _, rDef in ipairs(ItemRegistry.GetAllByCategory("Relic")) do
					if rDef.Rarity == "Mythic" then table.insert(mythicPool, rDef) end
				end
				if #mythicPool > 0 then
					local pick = mythicPool[math.random(1, #mythicPool)]
					givePassive(hero, pick.Id); prof.DiscoveredItems[pick.Id] = true
					DataManager.sendToast(player, "Клятва Плоти: получен " .. pick.TitleRU, "Pact of Flesh: gained " .. pick.TitleEN, "#F5B942")
				end
			elseif pickId == "contract_foes_for_levels" then
				arena.enemyHpMult = (arena.enemyHpMult or 1.0) + 0.20
				local upgraded = 0
				for _, p in ipairs(hero.passives) do
					local pDef = WeaponConfig.Passives[p.id]
					if pDef and p.lv < (pDef.maxLevel or 5) and upgraded < 2 then
						p.lv = math.min(pDef.maxLevel or 5, p.lv + 2)
						hero.passiveMap[p.id] = p.lv
						upgraded += 1
					end
				end
				if upgraded == 0 then hero.runGold += 300 end
				DataManager.sendToast(player, "Клятва Безумия принята! (+2 ур. реликвий)", "Pact of Frenzy sealed! (+2 Relic levels)", "#FF3B5C")
			end
		end
		targetAltar.State = "Shattered"
		queueFxBurst(arena, targetAltar.X, targetAltar.Z, "#FF3B5C", 10)
		for _, h in pairs(arena.heroes) do
			GameEvent:FireClient(h.player, "BloodMoonPulse", { duration = 18, intensity = 0.92 })
		end
		recalcHeroStats(hero)
		hero.awaitingPOI = false
		return
	end
end

function SimulationEngine.onPlayerRemoving(player: Player) removeHeroFromArena(player, true, false) end

function SimulationEngine.onHeroAction(player: Player, kind: string, payload: any?)
	local arena = playerArena[player.UserId]
	local hero = arena and arena.heroes[player.UserId]
	if not arena or not hero or not hero.alive or hero.awaitingRevive or hero.awaitingLevelUp or hero.awaitingPOI then return end
	local data = if type(payload) == "table" then payload else {}

	if kind == "Dash" then
		if hero.combatCtx and hero.combatCtx:GetStats().DashDisabled then return end
		if hero.dashCooldown > 0 or hero.dashTimer > 0 then return end
		local dx, dz = safeFinite(data.dirX, hero.moveX), safeFinite(data.dirZ, hero.moveZ)
		local mag = math.sqrt(dx * dx + dz * dz)
		if mag < 0.08 then dx, dz = hero.aimX, hero.aimZ; mag = math.sqrt(dx * dx + dz * dz) end
		if mag < 0.01 then dx, dz, mag = hero.facing, 0, 1 end
		hero.dashDirX, hero.dashDirZ = dx / mag, dz / mag
		hero.dashStartX, hero.dashStartZ = hero.x, hero.z
		hero.facing = if hero.dashDirX >= 0 then 1 else -1
		local hCfgAct = GameConfig.Heroes[hero.id] or GameConfig.Heroes.hero_cassian
		local baseDashCd = hCfgAct.dashCooldown or 4.0
		local dashCdMult = if hero.combatCtx then (hero.combatCtx:GetStats().DashCooldownMult or 1.0) else 1.0
		local effDashCd = math.max(1.2, baseDashCd * dashCdMult)
		hero.dashTimer = 0.24; hero.dashCooldown = effDashCd; hero.dashMaxCooldown = effDashCd; hero.invulnTimer = math.max(hero.invulnTimer, 0.34)
		hero.slashTimer = 0; hero.slashQueuedLunge = false
		if hero.combatCtx then
			hero.combatCtx.Bus:Emit("OnDash", {
				Phase = "Start",
				StartPos = Vector3.new(hero.x, 0, hero.z),
				EndPos = Vector3.new(hero.x + hero.dashDirX * 16, 0, hero.z + hero.dashDirZ * 16),
				Dir = Vector3.new(hero.dashDirX, 0, hero.dashDirZ),
			})
		end
		queueFxBurst(arena, hero.x, hero.z, "#E4BF8D", 6); queueSfx(arena, "dashWhoosh")

	elseif kind == "Jump" then
		if hero.jumpTimer > 0 or hero.jumpCooldown > 0 or hero.dashTimer > 0 then return end
		hero.jumpTimer = 0.68; hero.safeX, hero.safeZ = hero.x, hero.z; queueSfx(arena, "uiClick")

	elseif kind == "Slash" then
		-- Strict per-hero LMB hand-strike cooldown gate (zero spam!)
		if hero.dashTimer > 0 or hero.slashTimer > 0 or hero.slashCooldown > 0 then return end
		local ax, az = safeFinite(data.aimX, hero.aimX), safeFinite(data.aimZ, hero.aimZ)
		local mag = math.sqrt(ax * ax + az * az)
		if mag > 0.05 then
			hero.aimX, hero.aimZ = ax / mag, az / mag
			if math.abs(hero.aimX) > 0.08 then hero.facing = if hero.aimX >= 0 then 1 else -1 end
		end

		local hCfgAct = GameConfig.Heroes[hero.id] or GameConfig.Heroes.hero_cassian
		local step = ((hero.slashComboStep or 0) % 3) + 1
		hero.slashComboStep = step
		local isFinisher = (step == 3)
		hero.isLunging = isFinisher
		hero.slashTimer = if isFinisher then 0.34 elseif step == 2 then 0.24 else 0.22
		local baseSlashCd = hCfgAct.slashCooldown or 3.0
		local effSlashCd = math.max(0.9, baseSlashCd * math.clamp(hero.stats.cooldown or 1.0, 0.55, 1.15))
		hero.slashCooldown = effSlashCd
		hero.slashMaxCooldown = effSlashCd
		hero.slashComboWindow = 0

		local aimAng = math.atan2(hero.aimZ, hero.aimX)
		local reachMult = (if isFinisher then 13.8 elseif step == 2 then 11.4 else 10.6) * (hCfgAct.slashReachMult or 1.0)
		local reach = reachMult * hero.stats.area
		local stepDmgMult = if isFinisher then 1.85 elseif step == 2 then 1.25 else 1.0
		local rawBase = (34 + hero.lv * 5.5) * (hCfgAct.slashDmgMult or 1.0) * stepDmgMult
		local cosHalfArc = if isFinisher then -1.0 elseif step == 2 then -0.10 else 0.05
		local bonusCrit = if isFinisher then 0.32 elseif step == 2 then 0.18 else 0.12
		local kbForce = if isFinisher then 13.5 elseif step == 2 then 9.0 else 7.5

		if #arena.fxSlashes < 8 then
			table.insert(arena.fxSlashes, {
				x = math.floor(hero.x * 10) / 10,
				z = math.floor(hero.z * 10) / 10,
				ang = math.floor(aimAng * 100) / 100,
				lunge = isFinisher,
				combo = step,
			})
		end
		queueSfx(arena, "slash")

		local hitBuf, hitAny = {}, false
		queryMobsInRadius(arena, hero.x, hero.z, reach, hitBuf)
		for _, m in ipairs(hitBuf) do
			local dx, dz = m.x - hero.x, m.z - hero.z
			local d = math.sqrt(dx * dx + dz * dz)
			if isFinisher or d < 3.0 or ((dx * hero.aimX + dz * hero.aimZ) / math.max(0.1, d) >= cosHalfArc) then
				hitAny = true
				if hero.combatCtx then
					local res = hero.combatCtx:DealDamage({
						SourceId = "vigil_blade",
						Target = m,
						BaseDamage = rawBase,
						BonusCritChance = bonusCrit,
						Schools = { "Iron" },
						HitPos = Vector3.new(m.x, 0, m.z),
						Knockback = kbForce,
						KnockbackDir = Vector3.new(dx, 0, dz),
					})
					if res.Applied then
						hero.vigilBladeDamage += res.FinalDamage
						if isFinisher then
							hero.combatCtx:HealHero(2.0, "vigil_blade")
						end
					end
				else
					local beforeHp = m.hp
					damageMob(arena, m, rawBase, hero, nil, kbForce, hero.x, hero.z, bonusCrit, isFinisher)
					hero.vigilBladeDamage += math.max(0, beforeHp - m.hp)
				end
			end
		end
		if hitAny then
			queueFxBurst(arena, hero.x + hero.aimX * 5.5, hero.z + hero.aimZ * 5.5, if isFinisher then "#FF4268" elseif step == 2 then "#FFC985" else "#F4CD9E", if isFinisher then 8 elseif step == 2 then 5 else 4)
			queueSfx(arena, if isFinisher then "critImpact" else "hitImpact")
		end

		for bi = #arena.breakables, 1, -1 do
			local br = arena.breakables[bi]
			if (br.x - hero.x) ^ 2 + (br.z - hero.z) ^ 2 <= reach * reach then
				br.hp -= rawBase
				if br.hp <= 0 then
					local roll = math.random()
					spawnPickup(arena, if roll < 0.5 then "gold" elseif roll < 0.8 then "chicken" else "magnet", br.x, br.z, if roll < 0.5 then 25 elseif roll < 0.8 then 35 else 1)
					queueFxBurst(arena, br.x, br.z, "#FFAA44", 5); table.remove(arena.breakables, bi)
				end
			end
		end

	elseif kind == "Interact" then
		-- Priority 1: Stage 4 World POIs (Wandering Merchants & Cursed Altars)
		if arena.poiState then
			local curWave = math.max(1, math.floor(arena.t / 90) + 1)
			local rSq = WorldPOIDirector.INTERACT_RADIUS * WorldPOIDirector.INTERACT_RADIUS
			for _, m in ipairs(arena.poiState.Merchants) do
				if (hero.x - m.X) ^ 2 + (hero.z - m.Z) ^ 2 <= rSq then
					if #m.Stock == 0 then
						WorldPOIDirector.BuildMerchantStock(m, hero, curWave)
					end
					hero.awaitingPOI = true
					GameEvent:FireClient(player, "OpenPOIModal", {
						kind = "Merchant",
						merchantId = m.Id,
						runGold = math.floor(hero.runGold),
						restockSec = math.floor(m.RestockTimer),
						stock = m.Stock,
					})
					return
				end
			end
			for _, a in ipairs(arena.poiState.Altars) do
				if (hero.x - a.X) ^ 2 + (hero.z - a.Z) ^ 2 <= rSq then
					if a.State == "Shattered" then
						DataManager.sendToast(player, "Алтарь расколот и угас.", "This altar is shattered.", "#9AA5B4")
						return
					elseif a.State == "Dormant" then
						DataManager.sendToast(player, "Проклятый Алтарь пробудится на Волне 4.", "Cursed Altar awakens at Wave 4.", "#E05A5A")
						return
					else
						WorldPOIDirector.PrepareAltarOffers(a)
						hero.awaitingPOI = true
						GameEvent:FireClient(player, "OpenPOIModal", {
							kind = "Altar",
							altarId = a.Id,
							cursedChoices = a.CursedChoices,
							contracts = a.Contracts,
						})
						return
					end
				end
			end
		end

		local bMinZ, bMaxZ = arena.stage.bounds.minZ or -240, arena.stage.bounds.maxZ or 240
		local function clampLZ(z: number): number return math.clamp(z, bMinZ + 12, bMaxZ - 12) end

		for _, wf in ipairs(VigilWorld.Watchfires) do
			local wz = clampLZ(wf.z)
			if not arena.vigilFires[wf.id] and ((hero.x - wf.x) ^ 2 + (hero.z - wz) ^ 2 <= 15 * 15) then
				DataManager.sendToast(player, "Удерживайте круг Маяка 15 сек, чтобы зажечь его и пробудить Обет Дозора!", "Hold inside the Beacon circle for 15s to kindle it and awaken a Vigil Vow!", "#E5C07B")
				return
			end
		end

		local bell, bellZ = VigilWorld.SanctuaryBell, clampLZ(VigilWorld.SanctuaryBell.z)
		if (hero.x - bell.x) ^ 2 + (hero.z - bellZ) ^ 2 <= 16 * 16 then
			if arena.vigilFiresLitCount < 3 then
				DataManager.sendToast(player, string.format("Колокол безмолвен — зажгите все 3 костра (%d / 3).", arena.vigilFiresLitCount), string.format("The Bell waits for all 3 watchfires (%d / 3 lit).", arena.vigilFiresLitCount), "#E6B472"); return
			end
			if not arena.vigilBellTolled then
				arena.vigilBellTolled = true
				for _, h in pairs(arena.heroes) do h.hp = h.maxHp end
				spawnPickup(arena, "chest", bell.x, bellZ + 7, 1); queueFxBurst(arena, bell.x, bellZ, "#FFE09E", 12)
				local warden = spawnMob(arena, arena.stage.bossId or "boss_ent", bell.x + 22, bellZ + 14, 2, 0.55, false)
				if warden then warden.isBellWarden = true; warden.guaranteedChest = true; warden.goldDrop = 160; warden.crystalDrop = 4 end
				broadcastWaveBanner(arena, "✦ КОЛОКОЛ ПРОЗВУЧАЛ! СТРАЖ КОЛОКОЛА ВЫШЕЛ НА ДОЗОР! ✦", "✦ THE BELL TOLLS! BELL WARDEN RISES! ✦", "#FFD484", "bellToll")
			else
				DataManager.sendToast(player, "Колокол уже прозвучал. Откройте Атлас [G]!", "The Bell has sounded. Open the Atlas [G]!", "#C4D6CE")
			end
			return
		end

		for _, st in ipairs(VigilWorld.SurveyStations) do
			local sz = clampLZ(st.z)
			if (hero.x - st.x) ^ 2 + (hero.z - sz) ^ 2 <= 16 * 16 then
				if not arena.vigilStations[st.id] then
					arena.vigilStations[st.id] = true; arena.vigilStationsCount += 1
					if arena.vigilStationsCount >= 3 then arena.vigilChartBound = true end
					for _, h in pairs(arena.heroes) do
						if st.id == "mill" then h.vigilBonusCooldown += 0.10; h.vigilBonusSpeed += 0.10
						elseif st.id == "stars" then h.vigilBonusArea += 0.16; h.vigilBonusCrit += 0.10
						elseif st.id == "beacon" then h.vigilBonusAmount += 1; h.runGold += 80 end
						recalcHeroStats(h); grantXp(arena, h, 24)
					end
					queueFxBurst(arena, st.x, sz, "#A6DBC8", 10); queueSfx(arena, "evolution")
					broadcastWaveBanner(arena, string.format("✦ ОТКРЫТА СТАНЦИЯ: %s (%d/3) · %s!", string.upper(st.nameRU), arena.vigilStationsCount, st.bonusRU), string.format("✦ SURVEY RECORDED: %s (%d/3) · %s!", string.upper(st.nameEN), arena.vigilStationsCount, st.bonusEN), "#A6DBC8", "evolution")
				else
					GameEvent:FireClient(player, "OpenAtlas", { stationId = st.id })
				end
				return
			end
		end

		local hrth, hz = VigilWorld.WaysideHearth, clampLZ(VigilWorld.WaysideHearth.z)
		if (hero.x - hrth.x) ^ 2 + (hero.z - hz) ^ 2 <= 15 * 15 then
			if not arena.vigilHearthLit then
				arena.vigilHearthLit = true
				for _, h in pairs(arena.heroes) do h.vigilBonusHp += 25; recalcHeroStats(h); h.hp = h.maxHp end
				queueFxBurst(arena, hrth.x, hz, "#FFB26B", 9); queueSfx(arena, "heal")
				DataManager.sendToast(player, "Придорожный очаг зажжён: Здоровье восстановлено и +25 Макс. ОЗ!", "Wayside Hearth lit: Vitality restored & +25 Max HP!", "#FFB870")
			else
				hero.hp = math.min(hero.maxHp, hero.hp + 20); queueSfx(arena, "heal")
				DataManager.sendToast(player, "Тепло очага восстанавливает силы (+20 ОЗ).", "Warmth of the hearth restores +20 HP.", "#E8C396")
			end
			return
		end

		local desk, dz = VigilWorld.SurveyDesk, clampLZ(VigilWorld.SurveyDesk.z)
		if (hero.x - desk.x) ^ 2 + (hero.z - dz) ^ 2 <= 15 * 15 then
			if arena.vigilStationsCount >= 3 and not arena.vigilChartBound then arena.vigilChartBound = true; hero.runGold += 100 end
			GameEvent:FireClient(player, "OpenAtlas", { stationId = "desk" }); return
		end

		DataManager.sendToast(player, "Следуйте по компасу или откройте Атлас [G].", "Follow the compass bearing or open the Atlas [G].", "#C8BAA4")

	elseif kind == "FastTravel" then
		local stId = tostring(data.stationId or "")
		local destX, destZ, destNameRU, destNameEN = nil, nil, "", ""
		if stId == "desk" or stId == "bell" then destX, destZ, destNameRU, destNameEN = -18, -14, "Двор Фонарей", "Lantern Court"
		elseif arena.vigilStations[stId] then
			for _, st in ipairs(VigilWorld.SurveyStations) do if st.id == stId then destX, destZ, destNameRU, destNameEN = st.x, st.z + 7, st.nameRU, st.nameEN; break end end
		elseif stId == "hearth" and arena.vigilHearthLit then destX, destZ, destNameRU, destNameEN = VigilWorld.WaysideHearth.x, VigilWorld.WaysideHearth.z + 7, VigilWorld.WaysideHearth.nameRU, VigilWorld.WaysideHearth.nameEN end
		if destX and destZ then
			local b = arena.stage.bounds
			hero.x = math.clamp(destX, b.minX + 10, b.maxX - 10); hero.z = math.clamp(destZ, b.minZ + 12, b.maxZ - 12)
			hero.safeX, hero.safeZ = hero.x, hero.z; hero.invulnTimer = math.max(hero.invulnTimer, 1.4)
			queueFxBurst(arena, hero.x, hero.z, "#A6DBC8", 10); queueSfx(arena, "spellcast")
			DataManager.sendToast(player, "Перемещение: " .. destNameRU, "Fast traveled to " .. destNameEN, "#A6DBC8")
		else
			DataManager.sendToast(player, "Сначала откройте эту станцию пешком [E]!", "Discover this station on foot [E] first!", "#E6A662")
		end
	end
end
function SimulationEngine.step(dt: number) local c = math.min(dt, 0.08); for _, arena in pairs(arenas) do stepArena(arena, c) end end

return SimulationEngine
