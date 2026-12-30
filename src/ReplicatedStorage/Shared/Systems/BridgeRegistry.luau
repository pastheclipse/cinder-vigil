--!strict
--!optimize 2
-- BridgeRegistry.luau
-- Single Source of Truth for all bridges in Cinder Vigil (Stage 3 Overhaul).
-- Supports arbitrary bridge angles via local-space transforms (toBridgeLocal),
-- +2.0 stud bank RampPadding on both ends, 14.0-stud tactical width (5.2x hero width),
-- and European Dark-Gothic styles ("StoneArch" | "IronTimber").

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local VigilWorld = GameConfig.VigilWorld

local BridgeRegistry = {}

export type BridgeStyle = "StoneArch" | "IronTimber"

export type BridgeDef = {
	Id: string,
	Center: Vector2,
	Length: number,
	Width: number,
	AngleRad: number,
	EntryA: Vector2,
	EntryB: Vector2,
	Style: BridgeStyle,
	-- Precomputed fast local-space unit axes & margins (zero trig in hot loops!)
	AxisX: number,
	AxisY: number,
	PerpX: number,
	PerpY: number,
	HalfLength: number,
	HalfWidth: number,
	RampPadding: number,
	RailingMargin: number,
}

local RAMP_PADDING = 2.0 -- +2.0 stud overlap with dry banks on BOTH ends (eliminates 1px shoreline water gap!)
local RAILING_MARGIN = 0.85 -- Curb/railing thickness on each side (walkable interior width = 12.3 studs = ~4.6x hero width)
local TACTICAL_WIDTH = 14.0 -- Full structural width (parapets at ±7.0, 5.2x hero diameter)
local BRIDGE_LENGTH = 18.0 -- Spans full Reedwater River (river half-width 7.2 -> full 14.4) + bank abutments

local function makeBridge(id: string, cx: number, cz: number, length: number, width: number, angleRad: number, style: BridgeStyle): BridgeDef
	local ax = math.cos(angleRad)
	local ay = math.sin(angleRad)
	local px = -ay
	local py = ax
	local halfL = length * 0.5
	local approachDist = halfL + RAMP_PADDING + 1.4
	local center = Vector2.new(cx, cz)
	return {
		Id = id,
		Center = center,
		Length = length,
		Width = width,
		AngleRad = angleRad,
		EntryA = Vector2.new(cx - ax * approachDist, cz - ay * approachDist),
		EntryB = Vector2.new(cx + ax * approachDist, cz + ay * approachDist),
		Style = style,
		AxisX = ax,
		AxisY = ay,
		PerpX = px,
		PerpY = py,
		HalfLength = halfL,
		HalfWidth = width * 0.5,
		RampPadding = RAMP_PADDING,
		RailingMargin = RAILING_MARGIN,
	}
end

local STAGE1_BRIDGES: { BridgeDef } = {
	makeBridge("bridge_west_outer", -168, VigilWorld.riverZ(-168), BRIDGE_LENGTH, TACTICAL_WIDTH, math.pi * 0.5, "IronTimber"),
	makeBridge("bridge_west_mill", -78, VigilWorld.riverZ(-78), BRIDGE_LENGTH, TACTICAL_WIDTH, math.pi * 0.5, "IronTimber"),
	makeBridge("bridge_center", -8, VigilWorld.riverZ(-8), BRIDGE_LENGTH, TACTICAL_WIDTH, math.pi * 0.5, "StoneArch"),
	makeBridge("bridge_east_market", 66, VigilWorld.riverZ(66), BRIDGE_LENGTH, TACTICAL_WIDTH, math.pi * 0.5, "StoneArch"),
	makeBridge("bridge_east_outer", 168, VigilWorld.riverZ(168), BRIDGE_LENGTH, TACTICAL_WIDTH, math.pi * 0.5, "StoneArch"),
}

local EMPTY_BRIDGES: { BridgeDef } = {}

local BRIDGES_BY_ID: { [string]: BridgeDef } = {}
for i = 1, #STAGE1_BRIDGES do
	BRIDGES_BY_ID[STAGE1_BRIDGES[i].Id] = STAGE1_BRIDGES[i]
end

function BridgeRegistry.GetBridges(stageId: string?): { BridgeDef }
	if VigilWorld.hasRiver(stageId) then
		return STAGE1_BRIDGES
	end
	return EMPTY_BRIDGES
end

function BridgeRegistry.HasBridges(stageId: string?): boolean
	return VigilWorld.hasRiver(stageId)
end

function BridgeRegistry.GetById(id: string): BridgeDef?
	return BRIDGES_BY_ID[id]
end

-- Transform a 2D arena coordinate (x, z) into bridge local space:
--   localX = signed distance along crossing axis (-HalfLength = EntryA side, +HalfLength = EntryB side)
--   localY = signed lateral distance across deck width (0 = centerline, ±HalfWidth = parapets)
function BridgeRegistry.ToBridgeLocal(worldPos: Vector2, bridge: BridgeDef): (number, number)
	local dx = worldPos.X - bridge.Center.X
	local dy = worldPos.Y - bridge.Center.Y
	local localX = dx * bridge.AxisX + dy * bridge.AxisY
	local localY = dx * bridge.PerpX + dy * bridge.PerpY
	return localX, localY
end

function BridgeRegistry.ToBridgeLocalXY(wx: number, wz: number, bridge: BridgeDef): (number, number)
	local dx = wx - bridge.Center.X
	local dy = wz - bridge.Center.Y
	local localX = dx * bridge.AxisX + dy * bridge.AxisY
	local localY = dx * bridge.PerpX + dy * bridge.PerpY
	return localX, localY
end

function BridgeRegistry.LocalToWorld(localX: number, localY: number, bridge: BridgeDef): Vector2
	return Vector2.new(
		bridge.Center.X + bridge.AxisX * localX + bridge.PerpX * localY,
		bridge.Center.Y + bridge.AxisY * localX + bridge.PerpY * localY
	)
end

-- Zero-allocation fast-path bridge check with AABB early reject (for 100+ mob simulation ticks!)
function BridgeRegistry.IsOnBridgeXY(wx: number, wz: number, stageId: string?, entityRadius: number?): (boolean, BridgeDef?, number, number)
	local bridges = BridgeRegistry.GetBridges(stageId)
	local r = entityRadius or 0
	for i = 1, #bridges do
		local br = bridges[i]
		local dx = wx - br.Center.X
		local dz = wz - br.Center.Y
		local maxSpan = br.HalfLength + br.RampPadding + br.HalfWidth
		if math.abs(dx) <= maxSpan and math.abs(dz) <= maxSpan then
			local lx = dx * br.AxisX + dz * br.AxisY
			if math.abs(lx) <= (br.HalfLength + br.RampPadding) then
				local ly = dx * br.PerpX + dz * br.PerpY
				if math.abs(ly) <= (br.HalfWidth - br.RailingMargin - r) then
					return true, br, lx, ly
				end
			end
		end
	end
	return false, nil, 0, 0
end

function BridgeRegistry.IsInBridgeRailingXY(wx: number, wz: number, stageId: string?, entityRadius: number?): (boolean, BridgeDef?, number, number)
	local bridges = BridgeRegistry.GetBridges(stageId)
	local r = entityRadius or 0
	for i = 1, #bridges do
		local br = bridges[i]
		local dx = wx - br.Center.X
		local dz = wz - br.Center.Y
		local maxSpan = br.HalfLength + br.HalfWidth + 2.0
		if math.abs(dx) <= maxSpan and math.abs(dz) <= maxSpan then
			local lx = dx * br.AxisX + dz * br.AxisY
			if math.abs(lx) <= (br.HalfLength + 0.6) then
				local ly = dx * br.PerpX + dz * br.PerpY
				local innerEdge = br.HalfWidth - br.RailingMargin - r
				local outerEdge = br.HalfWidth + 0.55 + r
				local aly = math.abs(ly)
				if aly > innerEdge and aly <= outerEdge then
					return true, br, lx, ly
				end
			end
		end
	end
	return false, nil, 0, 0
end

-- Strict walkable bridge deck check with +2.0 RampPadding at both ends and RailingMargin on both sides.
function BridgeRegistry.IsOnBridge(worldPos: Vector2, stageId: string?, entityRadius: number?): (boolean, BridgeDef?, number, number)
	return BridgeRegistry.IsOnBridgeXY(worldPos.X, worldPos.Y, stageId, entityRadius)
end

-- Checks if point lies inside the lateral railing/parapet band along the bridge span (prevents falling off sides!).
function BridgeRegistry.IsInBridgeRailing(worldPos: Vector2, stageId: string?, entityRadius: number?): (boolean, BridgeDef?, number, number)
	return BridgeRegistry.IsInBridgeRailingXY(worldPos.X, worldPos.Y, stageId, entityRadius)
end

-- Finds the optimal bridge minimizing travel path: dist(mobPos -> Entry) + dist(Exit -> heroPos).
function BridgeRegistry.FindNearestBridge(mobPos: Vector2, heroPos: Vector2?, stageId: string?): (BridgeDef?, Vector2?, Vector2?)
	local bridges = BridgeRegistry.GetBridges(stageId)
	if #bridges == 0 then
		return nil, nil, nil
	end
	local bestBr: BridgeDef? = nil
	local bestEntry: Vector2? = nil
	local bestExit: Vector2? = nil
	local bestCost = math.huge

	for i = 1, #bridges do
		local br = bridges[i]
		local dA = (mobPos - br.EntryA).Magnitude
		local dB = (mobPos - br.EntryB).Magnitude
		local entry = if dA <= dB then br.EntryA else br.EntryB
		local exitPt = if dA <= dB then br.EntryB else br.EntryA
		local cost = math.min(dA, dB)
		if heroPos then
			cost += (heroPos - exitPt).Magnitude
		end
		if cost < bestCost then
			bestCost = cost
			bestBr = br
			bestEntry = entry
			bestExit = exitPt
		end
	end
	return bestBr, bestEntry, bestExit
end

function BridgeRegistry.IsNearAnyBridgeDeck(wx: number, wz: number, stageId: string?, extraLat: number?, extraLen: number?): boolean
	local bridges = BridgeRegistry.GetBridges(stageId)
	local padLat = extraLat or 0.6
	local padLen = extraLen or 0.8
	for i = 1, #bridges do
		local br = bridges[i]
		local lx, ly = BridgeRegistry.ToBridgeLocalXY(wx, wz, br)
		if math.abs(lx) <= (br.HalfLength + padLen) and math.abs(ly) <= (br.HalfWidth + padLat) then
			return true
		end
	end
	return false
end

-- Smooth deck surface elevation offset (0 on ground -> +0.38 on elevated 3D Gothic bridge deck, ramping over ±2.4 stud approaches).
local BRIDGE_DECK_LIFT = 0.38
local BRIDGE_RAMP_LEN = 2.4

function BridgeRegistry.GetBridgeLiftXY(localX: number, wz: number, stageId: string?): number
	local bridges = BridgeRegistry.GetBridges(stageId)
	local n = #bridges
	if n == 0 then
		return 0
	end
	for i = 1, n do
		local br = bridges[i]
		local dx = localX - br.Center.X
		local dz = wz - br.Center.Y
		local maxSpan = br.HalfLength + BRIDGE_RAMP_LEN + br.HalfWidth + 1.0
		if math.abs(dx) <= maxSpan and math.abs(dz) <= maxSpan then
			local ly = math.abs(dx * br.PerpX + dz * br.PerpY)
			if ly <= (br.HalfWidth + 0.6) then
				local lx = math.abs(dx * br.AxisX + dz * br.AxisY)
				if lx <= (br.HalfLength + 0.35) then
					return BRIDGE_DECK_LIFT
				elseif lx < (br.HalfLength + 0.35 + BRIDGE_RAMP_LEN) then
					local t = 1.0 - (lx - (br.HalfLength + 0.35)) / BRIDGE_RAMP_LEN
					return BRIDGE_DECK_LIFT * t * t * (3.0 - 2.0 * t)
				end
			end
		end
	end
	return 0
end

return BridgeRegistry
