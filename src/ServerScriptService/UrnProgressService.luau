--!strict
-- UrnProgressService.luau
-- Stage 6: Server-authoritative "Пепел Урны" (UrnCharge 0..100 -> Free Ash Urn Keys)
-- and 3 UTC 24h Rotating Daily Watch Trials ("Испытания Дозора") with 3/3 Bonus (+1 Ash Key + 15 Crystals).

local UrnProgressService = {}

export type DailyTrialEntry = {
	id: string,
	kind: "beacons" | "kills" | "evolutions" | "waves" | "elites" | "runs",
	titleRU: string,
	titleEN: string,
	target: number,
	progress: number,
	rewardGold: number,
	rewardUrn: number,
	claimed: boolean,
}

export type DailyTrialsState = {
	DayKey: string,
	Items: { DailyTrialEntry },
	BonusClaimed: boolean,
}

export type RunTelemetry = {
	wavesSurvived: number,
	beaconsLit: number,
	elitesKilled: number,
	bossKilled: boolean,
	kills: number,
	evolutionsDone: number,
}

UrnProgressService.WAVE_URN_PTS = 4
UrnProgressService.BEACON_URN_PTS = 6
UrnProgressService.ELITE_URN_PTS = 5
UrnProgressService.BOSS_URN_PTS = 25
UrnProgressService.BONUS_KEYS = 1
UrnProgressService.BONUS_CRYSTALS = 15

-- 3 distinct slot buckets so every UTC day offers 3 complementary Watch objectives
local TRIAL_BUCKETS: { { { id: string, kind: "beacons" | "kills" | "evolutions" | "waves" | "elites" | "runs", titleRU: string, titleEN: string, target: number, rewardGold: number, rewardUrn: number } } } = {
	{
		{ id = "trial_beacons_3", kind = "beacons", titleRU = "Зажечь 3 Маяка Дозора", titleEN = "Kindle 3 Watch Beacons", target = 3, rewardGold = 450, rewardUrn = 35 },
		{ id = "trial_waves_6", kind = "waves", titleRU = "Пережить 6 волн натиска", titleEN = "Survive 6 Assault Waves", target = 6, rewardGold = 420, rewardUrn = 35 },
	},
	{
		{ id = "trial_kills_400", kind = "kills", titleRU = "Истребить 400 врагов", titleEN = "Slay 400 Enemies", target = 400, rewardGold = 500, rewardUrn = 35 },
		{ id = "trial_elites_4", kind = "elites", titleRU = "Одолеть 4 элитных стражей", titleEN = "Slay 4 Elite Wardens", target = 4, rewardGold = 520, rewardUrn = 35 },
	},
	{
		{ id = "trial_evo_1", kind = "evolutions", titleRU = "Собрать 1 Возвышение", titleEN = "Forge 1 Ascension", target = 1, rewardGold = 550, rewardUrn = 40 },
		{ id = "trial_runs_2", kind = "runs", titleRU = "Завершить 2 вылазки Дозора", titleEN = "Complete 2 Watch Runs", target = 2, rewardGold = 400, rewardUrn = 30 },
	},
}

function UrnProgressService.GetUtcDayKey(timestamp: number?): string
	local t = timestamp or os.time()
	return os.date("!%Y-%m-%d", t)
end

local function generateTrialsForUtcDay(timestamp: number?): DailyTrialsState
	local t = timestamp or os.time()
	local dayIdx = math.floor(t / 86400)
	local dayKey = UrnProgressService.GetUtcDayKey(t)
	local items: { DailyTrialEntry } = {}
	for bIdx, bucket in ipairs(TRIAL_BUCKETS) do
		local pick = bucket[((dayIdx + bIdx - 1) % #bucket) + 1]
		table.insert(items, {
			id = pick.id,
			kind = pick.kind,
			titleRU = pick.titleRU,
			titleEN = pick.titleEN,
			target = pick.target,
			progress = 0,
			rewardGold = pick.rewardGold,
			rewardUrn = pick.rewardUrn,
			claimed = false,
		})
	end
	return {
		DayKey = dayKey,
		Items = items,
		BonusClaimed = false,
	}
end

function UrnProgressService.NormalizeDailyTrials(raw: any, timestamp: number?): DailyTrialsState
	local todayKey = UrnProgressService.GetUtcDayKey(timestamp)
	if type(raw) ~= "table" or raw.DayKey ~= todayKey or type(raw.Items) ~= "table" or #raw.Items ~= 3 then
		return generateTrialsForUtcDay(timestamp)
	end
	local items: { DailyTrialEntry } = {}
	for i = 1, 3 do
		local it = raw.Items[i]
		if type(it) ~= "table" or type(it.id) ~= "string" or type(it.kind) ~= "string" then
			return generateTrialsForUtcDay(timestamp)
		end
		local tgt = math.max(1, math.floor(tonumber(it.target) or 1))
		table.insert(items, {
			id = it.id,
			kind = it.kind,
			titleRU = tostring(it.titleRU or it.id),
			titleEN = tostring(it.titleEN or it.id),
			target = tgt,
			progress = math.clamp(math.floor(tonumber(it.progress) or 0), 0, tgt),
			rewardGold = math.max(0, math.floor(tonumber(it.rewardGold) or 400)),
			rewardUrn = math.max(0, math.floor(tonumber(it.rewardUrn) or 30)),
			claimed = (it.claimed == true),
		})
	end
	return {
		DayKey = todayKey,
		Items = items,
		BonusClaimed = (raw.BonusClaimed == true),
	}
end

function UrnProgressService.EnsureDailyTrials(prof: any, timestamp: number?): boolean
	local todayKey = UrnProgressService.GetUtcDayKey(timestamp)
	if type(prof.DailyTrials) ~= "table" or prof.DailyTrials.DayKey ~= todayKey or type(prof.DailyTrials.Items) ~= "table" or #prof.DailyTrials.Items ~= 3 then
		prof.DailyTrials = generateTrialsForUtcDay(timestamp)
		return true
	end
	return false
end

function UrnProgressService.AddUrnCharge(prof: any, addAmount: number): { beforeCharge: number, afterCharge: number, addedCharge: number, keysGained: number, totalAshKeys: number }
	local add = math.max(0, math.floor(tonumber(addAmount) or 0))
	local before = math.clamp(math.floor(tonumber(prof.UrnCharge) or 0), 0, 99)
	local total = before + add
	local keysGained = math.floor(total / 100)
	local after = total % 100
	prof.UrnCharge = after
	prof.Keys = prof.Keys or { AshUrn = 0, Eclipse = 0 }
	prof.Keys.AshUrn = math.max(0, math.floor(tonumber(prof.Keys.AshUrn) or 0)) + keysGained
	return {
		beforeCharge = before,
		afterCharge = after,
		addedCharge = add,
		keysGained = keysGained,
		totalAshKeys = prof.Keys.AshUrn,
	}
end

function UrnProgressService.ApplyRunSummary(prof: any, stats: RunTelemetry)
	UrnProgressService.EnsureDailyTrials(prof)

	local waves = math.max(0, math.floor(stats.wavesSurvived or 0))
	local beacons = math.max(0, math.floor(stats.beaconsLit or 0))
	local elites = math.max(0, math.floor(stats.elitesKilled or 0))
	local bossKilled = (stats.bossKilled == true)
	local kills = math.max(0, math.floor(stats.kills or 0))
	local evos = math.max(0, math.floor(stats.evolutionsDone or 0))

	local wavePts = waves * UrnProgressService.WAVE_URN_PTS
	local beaconPts = beacons * UrnProgressService.BEACON_URN_PTS
	local elitePts = elites * UrnProgressService.ELITE_URN_PTS
	local bossPts = if bossKilled then UrnProgressService.BOSS_URN_PTS else 0
	local totalPts = wavePts + beaconPts + elitePts + bossPts

	local urnRes = UrnProgressService.AddUrnCharge(prof, totalPts)

	-- Advance Daily Watch Trials progress
	local completedNow = 0
	for _, tr in ipairs(prof.DailyTrials.Items) do
		local delta = 0
		if tr.kind == "beacons" then delta = beacons
		elseif tr.kind == "kills" then delta = kills
		elseif tr.kind == "evolutions" then delta = evos
		elseif tr.kind == "waves" then delta = waves
		elseif tr.kind == "elites" then delta = elites
		elseif tr.kind == "runs" then delta = 1 end
		if delta > 0 and tr.progress < tr.target then
			local wasDone = (tr.progress >= tr.target)
			tr.progress = math.min(tr.target, tr.progress + delta)
			if not wasDone and tr.progress >= tr.target then
				completedNow += 1
			end
		end
	end

	return {
		beforeCharge = urnRes.beforeCharge,
		afterCharge = urnRes.afterCharge,
		addedCharge = urnRes.addedCharge,
		keysGained = urnRes.keysGained,
		totalAshKeys = urnRes.totalAshKeys,
		breakdown = {
			waves = wavePts,
			beacons = beaconPts,
			elites = elitePts,
			boss = bossPts,
		},
		trialsCompletedNow = completedNow,
		trials = prof.DailyTrials,
	}
end

function UrnProgressService.ClaimTrial(prof: any, trialId: string): (boolean, any)
	UrnProgressService.EnsureDailyTrials(prof)
	for _, tr in ipairs(prof.DailyTrials.Items) do
		if tr.id == trialId then
			if tr.claimed then
				return false, "ALREADY_CLAIMED"
			end
			if tr.progress < tr.target then
				return false, "NOT_COMPLETED"
			end
			tr.claimed = true
			prof.Gold = (prof.Gold or 0) + tr.rewardGold
			if prof.Stats then
				prof.Stats.TotalGoldEarned = (prof.Stats.TotalGoldEarned or 0) + tr.rewardGold
			end
			local urnRes = UrnProgressService.AddUrnCharge(prof, tr.rewardUrn)
			return true, {
				trial = tr,
				gold = tr.rewardGold,
				urnAdded = tr.rewardUrn,
				keysGained = urnRes.keysGained,
			}
		end
	end
	return false, "NOT_FOUND"
end

function UrnProgressService.ClaimAllTrialsBonus(prof: any): (boolean, any)
	UrnProgressService.EnsureDailyTrials(prof)
	if prof.DailyTrials.BonusClaimed then
		return false, "ALREADY_CLAIMED"
	end
	for _, tr in ipairs(prof.DailyTrials.Items) do
		if tr.progress < tr.target then
			return false, "INCOMPLETE"
		end
	end
	prof.DailyTrials.BonusClaimed = true
	prof.Keys = prof.Keys or { AshUrn = 0, Eclipse = 0 }
	prof.Keys.AshUrn = (prof.Keys.AshUrn or 0) + UrnProgressService.BONUS_KEYS
	prof.Crystals = (prof.Crystals or 0) + UrnProgressService.BONUS_CRYSTALS
	return true, {
		keysGained = UrnProgressService.BONUS_KEYS,
		crystals = UrnProgressService.BONUS_CRYSTALS,
	}
end

return UrnProgressService
