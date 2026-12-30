--!strict
-- LeaderboardService.luau
-- Global OrderedDataStore Leaderboards (Best Time, Total Kills, Max Wave) with Studio-safe session fallback & 30s cache.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local LeaderboardService = {}

export type BoardKind = "time" | "kills" | "wave"
export type BoardRow = { rank: number, userId: number, name: string, value: number }

local STORE_NAMES: { [BoardKind]: string } = {
	time = "CinderVigil_LB_BestTime_v1",
	kills = "CinderVigil_LB_Kills_v1",
	wave = "CinderVigil_LB_MaxWave_v1",
}

local stores: { [BoardKind]: OrderedDataStore? } = {}
local sessionScores: { [BoardKind]: { [number]: { name: string, value: number } } } = {
	time = {},
	kills = {},
	wave = {},
}
local nameCache: { [number]: string } = {}
local boardCache: { [BoardKind]: { rows: { BoardRow }, fetchedAt: number } } = {}
local CACHE_TTL_SEC = 28

local function resolveUserName(userId: number): string
	if nameCache[userId] then
		return nameCache[userId]
	end
	local p = Players:GetPlayerByUserId(userId)
	if p then
		nameCache[userId] = p.DisplayName ~= "" and p.DisplayName or p.Name
		return nameCache[userId]
	end
	if userId <= 0 then
		return "Warden_" .. tostring(math.abs(userId))
	end
	local ok, nm = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local resolved = if ok and type(nm) == "string" and nm ~= "" then nm else ("Warden #" .. tostring(userId))
	nameCache[userId] = resolved
	return resolved
end

function LeaderboardService.init()
	for kind, storeName in pairs(STORE_NAMES) do
		local ok, ods = pcall(function()
			return DataStoreService:GetOrderedDataStore(storeName)
		end)
		if ok and ods then
			stores[kind] = ods
		end
	end
end

function LeaderboardService.recordPlayerStats(player: Player, bestTimeSec: number, totalKills: number, maxWave: number)
	local uid = player.UserId
	local display = if player.DisplayName ~= "" then player.DisplayName else player.Name
	nameCache[uid] = display

	local vals: { [BoardKind]: number } = {
		time = math.max(0, math.floor(bestTimeSec or 0)),
		kills = math.max(0, math.floor(totalKills or 0)),
		wave = math.max(0, math.floor(maxWave or 0)),
	}

	for kind, val in pairs(vals) do
		if val > 0 then
			local prev = sessionScores[kind][uid]
			if not prev or val > prev.value then
				sessionScores[kind][uid] = { name = display, value = val }
			end
			local ods = stores[kind]
			if ods and uid > 0 then
				task.spawn(function()
					pcall(function()
						ods:UpdateAsync(tostring(uid), function(oldVal)
							local cur = tonumber(oldVal) or 0
							return math.max(cur, val)
						end)
					end)
				end)
			end
		end
	end
end

function LeaderboardService.getBoard(kindRaw: string?): { BoardRow }
	local kind: BoardKind = if kindRaw == "kills" then "kills" elseif kindRaw == "wave" then "wave" else "time"
	local now = os.clock()
	local cached = boardCache[kind]
	if cached and (now - cached.fetchedAt) < CACHE_TTL_SEC then
		return cached.rows
	end

	local merged: { [number]: { name: string, value: number } } = {}
	for uid, rec in pairs(sessionScores[kind]) do
		merged[uid] = { name = rec.name, value = rec.value }
	end

	local ods = stores[kind]
	if ods then
		local ok, pages = pcall(function()
			return ods:GetSortedAsync(false, 12)
		end)
		if ok and pages then
			local okPage, list = pcall(function()
				return pages:GetCurrentPage()
			end)
			if okPage and type(list) == "table" then
				for _, entry in ipairs(list) do
					local uid = tonumber(entry.key)
					local val = math.floor(tonumber(entry.value) or 0)
					if uid and val > 0 then
						local prev = merged[uid]
						if not prev or val > prev.value then
							merged[uid] = { name = resolveUserName(uid), value = val }
						end
					end
				end
			end
		end
	end

	local rows: { BoardRow } = {}
	for uid, rec in pairs(merged) do
		table.insert(rows, { rank = 0, userId = uid, name = rec.name, value = rec.value })
	end
	table.sort(rows, function(a, b)
		if a.value ~= b.value then
			return a.value > b.value
		end
		return a.userId < b.userId
	end)
	while #rows > 10 do
		table.remove(rows)
	end
	for i, r in ipairs(rows) do
		r.rank = i
	end

	boardCache[kind] = { rows = rows, fetchedAt = now }
	return rows
end

return LeaderboardService
