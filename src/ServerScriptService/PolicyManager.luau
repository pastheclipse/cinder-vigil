--!strict
-- PolicyManager.luau
local PolicyService = game:GetService("PolicyService")
local PolicyManager = {}
local cache: { [number]: boolean } = {}

function PolicyManager.LoadForPlayer(player: Player): boolean
	local ok, info = pcall(function() return PolicyService:GetPolicyInfoForPlayerAsync(player) end)
	local restricted = true
	if ok and type(info) == "table" then restricted = (info.ArePaidRandomItemsRestricted == true) end
	cache[player.UserId] = restricted
	return restricted
end

function PolicyManager.IsPaidRandomRestricted(player: Player): boolean
	local cached = cache[player.UserId]
	if cached ~= nil then return cached end
	return PolicyManager.LoadForPlayer(player)
end

function PolicyManager.SetOverrideForTesting(userId: number, restricted: boolean?) cache[userId] = restricted :: any end
function PolicyManager.OnPlayerRemoving(player: Player) cache[player.UserId] = nil end
return PolicyManager