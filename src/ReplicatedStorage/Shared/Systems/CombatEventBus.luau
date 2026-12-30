--!strict
--!optimize 2
local CombatEventBus = {}
CombatEventBus.__index = CombatEventBus
CombatEventBus.Priority = { PRE_CALC = 10, MODIFY = 20, ON_APPLY = 30, POST_EFFECT = 40 }
CombatEventBus.MAX_EVENT_DEPTH = 3

export type EventName = "OnHit" | "OnCrit" | "OnKill" | "OnDash" | "OnStandStill" | "OnHeal" | "OnTakeDamage" | "OnPickupXP" | "OnPickupGold" | "OnStatusApplied" | "OnWaveStart"
export type HitContext = { SourceId: string, Target: any, BaseDamage: number, FinalDamage: number, IsCrit: boolean, CanCrit: boolean?, CritChance: number?, Schools: { string }, HitPos: Vector3, IsProc: boolean, ChainDepth: number, IgnoreArmorPercent: number?, BonusDamageMult: number? }
export type KillContext = { Target: any, KillPos: Vector3, MaxHP: number, IsElite: boolean, IsBoss: boolean, ActiveStatuses: { [string]: number }, KillerSourceId: string, ChainDepth: number }
export type DashContext = { Phase: "Start" | "End", StartPos: Vector3, EndPos: Vector3, Dir: Vector3 }
export type StandStillContext = { DeltaTime: number, TotalStandTime: number, IsAnchored: boolean }
export type HealContext = { Requested: number, ActualHealed: number, Overflow: number, SourceId: string }
export type TakeDamageContext = { RawDamage: number, MitigatedDamage: number, BlockedByShield: number, Attacker: any, Survived: boolean, IsSelfDamage: boolean? }
export type PickupContext = { Amount: number, Pos: Vector3 }
export type StatusContext = { Target: any, Status: "Burn" | "Chill" | "Freeze" | "Bleed" | "Doom" | "Shock" | "Plague", Stacks: number, Duration: number, IsProc: boolean?, ChainDepth: number? }
export type WaveContext = { Wave: number, Phase: number, ElapsedSec: number }
type Subscription = { id: string, eventName: string, priority: number, icdSec: number, callback: (any) -> (), removed: boolean }
export type BusInstance = {
	_subsByEvent: { [string]: { Subscription } }, _subById: { [string]: Subscription }, _lastFired: { [string]: number }, _dirtySort: { [string]: boolean }, _emitDepth: number,
	Subscribe: (self: BusInstance, eventName: EventName, id: string, priority: number, icdSec: number, callback: (any) -> ()) -> () -> (),
	Unsubscribe: (self: BusInstance, id: string) -> (),
	Emit: (self: BusInstance, eventName: EventName, ctx: any, bucketFilter: number?) -> (),
	ResetAll: (self: BusInstance) -> (),
	GetSubscriberCount: (self: BusInstance) -> number,
}

function CombatEventBus.new(): BusInstance
	local self = setmetatable({
		_subsByEvent = {} :: { [string]: { Subscription } },
		_subById = {} :: { [string]: Subscription },
		_lastFired = {} :: { [string]: number },
		_dirtySort = {} :: { [string]: boolean },
		_emitDepth = 0,
	}, CombatEventBus)
	return (self :: any) :: BusInstance
end

function CombatEventBus.Subscribe(self: BusInstance, eventName: EventName, id: string, priority: number, icdSec: number, callback: (any) -> ()): () -> ()
	if self._subById[id] then self:Unsubscribe(id) end
	local list = self._subsByEvent[eventName]
	if not list then list = {}; self._subsByEvent[eventName] = list end
	local sub: Subscription = { id = id, eventName = eventName, priority = priority or 40, icdSec = math.max(0, icdSec or 0), callback = callback, removed = false }
	table.insert(list, sub)
	self._subById[id] = sub
	self._dirtySort[eventName] = true
	return function() self:Unsubscribe(id) end
end

function CombatEventBus.Unsubscribe(self: BusInstance, id: string)
	local sub = self._subById[id]
	if not sub then return end
	sub.removed = true
	self._subById[id] = nil
	self._lastFired[id] = nil
	local list = self._subsByEvent[sub.eventName]
	if list then
		for i = #list, 1, -1 do
			if list[i] == sub then table.remove(list, i); break end
		end
	end
end

function CombatEventBus.Emit(self: BusInstance, eventName: EventName, ctx: any, bucketFilter: number?)
	local list = self._subsByEvent[eventName]
	if not list or #list == 0 then return end
	local chainDepth = if type(ctx) == "table" and type(ctx.ChainDepth) == "number" then ctx.ChainDepth else 0
	local effectiveDepth = math.max(chainDepth, self._emitDepth)
	if self._dirtySort[eventName] then
		self._dirtySort[eventName] = false
		table.sort(list, function(a, b)
			if a.priority ~= b.priority then return a.priority < b.priority end
			return a.id < b.id
		end)
	end
	local now = os.clock()
	self._emitDepth += 1
	local i = 1
	while i <= #list do
		local sub = list[i]
		i += 1
		if not sub or sub.removed then continue end
		if bucketFilter and sub.priority ~= bucketFilter then continue end
		if sub.priority >= CombatEventBus.Priority.POST_EFFECT and effectiveDepth > CombatEventBus.MAX_EVENT_DEPTH then continue end
		if sub.icdSec > 0 then
			local prev = self._lastFired[sub.id]
			if prev and (now - prev) < sub.icdSec then continue end
			self._lastFired[sub.id] = now
		end
		sub.callback(ctx)
	end
	self._emitDepth -= 1
end

function CombatEventBus.ResetAll(self: BusInstance)
	for _, list in pairs(self._subsByEvent) do
		for i = 1, #list do list[i].removed = true end
		table.clear(list)
	end
	table.clear(self._subsByEvent)
	table.clear(self._subById)
	table.clear(self._lastFired)
	table.clear(self._dirtySort)
	self._emitDepth = 0
end

function CombatEventBus.GetSubscriberCount(self: BusInstance): number
	local count = 0
	for _ in pairs(self._subById) do count += 1 end
	return count
end

local defaultBus = CombatEventBus.new()
function CombatEventBus.GetDefault(): BusInstance return defaultBus end
return CombatEventBus