--!strict
-- WeaponBehaviorRegistry.luau
-- Central registry of modular WeaponBehaviors (Batches A..D + 4 Hybrid Fusions).

local folder = script.Parent
local BloodBehaviors = require(folder:WaitForChild("BloodBehaviors"))
local AshBehaviors = require(folder:WaitForChild("AshBehaviors"))
local FrostBehaviors = require(folder:WaitForChild("FrostBehaviors"))
local StormBehaviors = require(folder:WaitForChild("StormBehaviors"))
local DuskBehaviors = require(folder:WaitForChild("DuskBehaviors"))
local DoomBehaviors = require(folder:WaitForChild("DoomBehaviors"))
local CryptBehaviors = require(folder:WaitForChild("CryptBehaviors"))
local IronBehaviors = require(folder:WaitForChild("IronBehaviors"))
local FusionBehaviors = require(folder:WaitForChild("FusionBehaviors"))

local WeaponBehaviorRegistry = {}
WeaponBehaviorRegistry.Behaviors = {} :: { [string]: any }

local function registerBatch(batch: { [string]: any })
	for id, behavior in pairs(batch) do
		WeaponBehaviorRegistry.Behaviors[id] = behavior
	end
end

registerBatch(BloodBehaviors)
registerBatch(AshBehaviors)
registerBatch(FrostBehaviors)
registerBatch(StormBehaviors)
registerBatch(DuskBehaviors)
registerBatch(DoomBehaviors)
registerBatch(CryptBehaviors)
registerBatch(IronBehaviors)
registerBatch(FusionBehaviors)

function WeaponBehaviorRegistry.Register(id: string, behavior: any)
	WeaponBehaviorRegistry.Behaviors[id] = behavior
end

function WeaponBehaviorRegistry.Get(id: string): any?
	return WeaponBehaviorRegistry.Behaviors[id]
end

function WeaponBehaviorRegistry.Has(id: string): boolean
	return WeaponBehaviorRegistry.Behaviors[id] ~= nil
end

function WeaponBehaviorRegistry.GetRegisteredCount(): number
	local n = 0
	for _ in pairs(WeaponBehaviorRegistry.Behaviors) do n += 1 end
	return n
end

return WeaponBehaviorRegistry
