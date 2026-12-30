--!strict
--!optimize 2
-- EnemySteering.luau
-- CPU-friendly bridge waypoint navigation & water-avoidance steering for 100+ enemies (Stage 3 Overhaul).
--   * Flying mobs (IsFlying == true: bats, tomes, gargoyles, astral sigil rings, seraphs, reapers, eclipse lords)
--     ignore water colliders and fly directly toward the hero.
--   * Ground mobs evaluate water intersection every 0.20s (staggered by uid % 10), pick the optimal bridge via
--     BridgeRegistry.FindNearestBridge, apply per-mob lateral spread ±(Width * 0.28) so hordes cross organically
--     without single-file queuing, cross to the opposite Exit, and slide smoothly along shorelines/railings.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Systems = Shared:WaitForChild("Systems")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local BridgeRegistry = require(Systems:WaitForChild("BridgeRegistry"))
local TerrainCollision = require(Systems:WaitForChild("TerrainCollision"))

local VigilWorld = GameConfig.VigilWorld

local EnemySteering = {}

local STEER_INTERVAL = 0.20

function EnemySteering.IsFlying(mobId: string): boolean
	local cfg = GameConfig.Mobs[mobId]
	if cfg and cfg.isFlying == true then
		return true
	end
	return false
end

-- Effective collision radius for bridge passage (clamped so even large bosses cross 14-stud tactical bridges smoothly)
function EnemySteering.GetCollisionRadius(mob: any): number
	return math.clamp((mob.radius or 2.0) * 0.50, 0.85, 1.85)
end

local function getLaneFraction(uid: number): number
	local h = ((uid * 2654435761) % 1000) / 1000
	return h * 2.0 - 1.0 -- deterministic -1.0 .. +1.0 per mob
end

local function segmentCrossesWater(ax: number, az: number, bx: number, bz: number, stageId: string): boolean
	for k = 1, 3 do
		local t = k * 0.25
		local sx = ax + (bx - ax) * t
		local sz = az + (bz - az) * t
		if TerrainCollision.IsWaterXY(sx, sz, stageId, 0) and not BridgeRegistry.IsOnBridgeXY(sx, sz, stageId, 0) then
			return true
		end
	end
	return false
end

-- Computes normalized movement direction (dirX, dirZ) for a mob toward hero (heroX, heroZ).
function EnemySteering.ComputeDirection(mob: any, heroX: number, heroZ: number, stageId: string, dt: number): (number, number)
	local dxDirect = heroX - mob.x
	local dzDirect = heroZ - mob.z
	local distDirect = math.sqrt(dxDirect * dxDirect + dzDirect * dzDirect)
	if distDirect < 0.05 then
		return 0, 0
	end

	-- Flying mobs & bridge-less stages chase directly with zero steering overhead!
	if mob.isFlying or not BridgeRegistry.HasBridges(stageId) then
		return dxDirect / distDirect, dzDirect / distDirect
	end

	-- Staggered 0.20s waypoint re-evaluation (spreads CPU across 10 buckets)
	if mob.steerTimer == nil then
		mob.steerTimer = ((mob.uid or 1) % 10) * 0.02
		mob.steerMode = "direct"
		mob.steerTargetX = heroX
		mob.steerTargetZ = heroZ
	end
	mob.steerTimer -= dt

	if mob.steerTimer <= 0 then
		mob.steerTimer = STEER_INTERVAL
		local mobPos = Vector2.new(mob.x, mob.z)
		local heroPos = Vector2.new(heroX, heroZ)
		local laneFrac = getLaneFraction(mob.uid or 1)

		local onBr, curBr = BridgeRegistry.IsOnBridge(mobPos, stageId, 0)
		local mobBank = mob.z - VigilWorld.riverZ(mob.x)
		local heroBank = heroZ - VigilWorld.riverZ(heroX)
		local oppositeRiverSides = (mobBank * heroBank < 0) and (math.abs(mobBank) > 2.2) and (math.abs(heroBank) > 2.2)
		local hitsWater = oppositeRiverSides or segmentCrossesWater(mob.x, mob.z, heroX, heroZ, stageId)

		if onBr and curBr then
			-- Already on a bridge: if hero is across or line hits water, continue cleanly to the hero-side Exit!
			local heroOnSameBr = false
			local hOnBr, hBr = BridgeRegistry.IsOnBridge(heroPos, stageId, 0)
			if hOnBr and hBr == curBr then
				heroOnSameBr = true
			end

			if heroOnSameBr or not hitsWater then
				mob.steerMode = "direct"
				mob.steerBridgeId = nil
			else
				local dHeroA = (heroPos - curBr.EntryA).Magnitude
				local dHeroB = (heroPos - curBr.EntryB).Magnitude
				local exitPt = if dHeroA <= dHeroB then curBr.EntryA else curBr.EntryB
				local laneOff = laneFrac * (curBr.Width * 0.28)
				mob.steerMode = "crossing"
				mob.steerBridgeId = curBr.Id
				mob.steerTargetX = exitPt.X + curBr.PerpX * laneOff
				mob.steerTargetZ = exitPt.Y + curBr.PerpY * laneOff
			end
		elseif hitsWater then
			-- Check if the obstacle between mob and hero is the Moon Pool (both on North bank) vs Reedwater River
			local heroOnBr = BridgeRegistry.IsOnBridge(heroPos, stageId, 0)
			if oppositeRiverSides or heroOnBr or math.abs(mobBank) < 12 or math.abs(heroBank) < 12 then
				local bestBr, entryPt, exitPt = BridgeRegistry.FindNearestBridge(mobPos, heroPos, stageId)
				if bestBr and entryPt and exitPt then
					local laneOff = laneFrac * (bestBr.Width * 0.28)
					local targetPt = entryPt
					-- If mob is already very close to Entry, aim through the bridge center/Exit so it never hesitates!
					if (mobPos - entryPt).Magnitude < 4.5 then
						targetPt = exitPt
						mob.steerMode = "crossing"
					else
						mob.steerMode = "toEntry"
					end
					mob.steerBridgeId = bestBr.Id
					mob.steerTargetX = targetPt.X + bestBr.PerpX * laneOff
					mob.steerTargetZ = targetPt.Y + bestBr.PerpY * laneOff
				else
					mob.steerMode = "direct"
				end
			else
				-- Both on north bank with Moon Pool between them: arc cleanly around the closer north/south pool edge!
				local pool = VigilWorld.MoonPool
				if pool then
					local goNorth = (mob.z + heroZ) * 0.5 <= pool.z
					local bypassZ = if goNorth then (pool.z - pool.rz - 2.6) else (pool.z + pool.rz + 2.6)
					mob.steerMode = "poolBypass"
					mob.steerTargetX = pool.x + laneFrac * 3.0
					mob.steerTargetZ = bypassZ
				else
					mob.steerMode = "direct"
				end
			end
		else
			mob.steerMode = "direct"
			mob.steerBridgeId = nil
		end
	end

	if mob.steerMode and mob.steerMode ~= "direct" then
		local tx = mob.steerTargetX or heroX
		local tz = mob.steerTargetZ or heroZ
		local sx, sz = tx - mob.x, tz - mob.z
		local sd = math.sqrt(sx * sx + sz * sz)
		if sd > 0.5 then
			return sx / sd, sz / sd
		end
		-- Reached intermediate waypoint: trigger immediate re-eval next tick
		mob.steerTimer = 0
	end

	return dxDirect / distDirect, dzDirect / distDirect
end

-- Moves a mob for one simulation tick respecting flying vs ground water/bridge/obstacle collision.
function EnemySteering.StepMove(
	mob: any,
	dirX: number,
	dirZ: number,
	speed: number,
	dt: number,
	stageId: string,
	bounds: TerrainCollision.Bounds2D
)
	local stepX = dirX * speed * dt
	local stepZ = dirZ * speed * dt

	if mob.isFlying or not BridgeRegistry.HasBridges(stageId) then
		mob.x = math.clamp(mob.x + stepX, bounds.minX + 5, bounds.maxX - 5)
		mob.z = math.clamp(mob.z + stepZ, bounds.minZ + 5, bounds.maxZ - 5)
		return
	end

	local colR = EnemySteering.GetCollisionRadius(mob)
	local nx, nz, hitObstacle = TerrainCollision.MoveWithSlideXY(
		mob.x,
		mob.z,
		stepX,
		stepZ,
		colR,
		stageId,
		0,
		false,
		bounds
	)
	mob.x = nx
	mob.z = nz

	-- If mob hit shoreline or bridge railing while not already actively steering, force quick re-eval toward nearest Entry!
	if hitObstacle and (mob.steerTimer or 0) > 0.04 then
		mob.steerTimer = 0.02
	end
end

-- Safe knockback / spawn clamp so non-flying mobs never end up trapped in the river!
function EnemySteering.ClampGroundSafe(mob: any, stageId: string, bounds: TerrainCollision.Bounds2D)
	if mob.isFlying or not BridgeRegistry.HasBridges(stageId) then
		mob.x = math.clamp(mob.x, bounds.minX + 5, bounds.maxX - 5)
		mob.z = math.clamp(mob.z, bounds.minZ + 5, bounds.maxZ - 5)
		return
	end
	local colR = EnemySteering.GetCollisionRadius(mob)
	if TerrainCollision.IsWalkableXY(mob.x, mob.z, colR, stageId, 0, false) then
		return
	end
	local safePos = TerrainCollision.EnsureSafePosition(Vector2.new(mob.x, mob.z), colR, stageId, false, bounds, nil)
	mob.x = safePos.X
	mob.z = safePos.Y
end

return EnemySteering
