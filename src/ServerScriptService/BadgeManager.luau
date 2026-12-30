--!strict
-- BadgeManager.luau
-- Centralized Roblox BadgeService awards + profile tracking + RU/EN gothic unlock notifications.
-- Drop real Roblox Creator Hub Badge IDs into BADGE_IDS upon release (0 = local profile & toast preview in Studio).

local BadgeService = game:GetService("BadgeService")

local BadgeManager = {}

export type BadgeDef = {
	Key: string,
	BadgeId: number,
	TitleRU: string,
	TitleEN: string,
	DescRU: string,
	DescEN: string,
	IconKey: string,
	ColorHex: string,
}

BadgeManager.Order = {
	"first_beacon",
	"first_evolution",
	"bell_warden",
	"clear_stage_01",
	"clear_stage_02",
	"clear_stage_04",
}

-- Replace 0 with published Roblox BadgeId from Creator Hub!
BadgeManager.Defs = {
	first_beacon = {
		Key = "first_beacon", BadgeId = 0,
		TitleRU = "Хранитель Огня", TitleEN = "Keeper of the Flame",
		DescRU = "Зажгите первый Маяк Дозора во время забега.", DescEN = "Kindle your first Vigil Beacon during a run.",
		IconKey = "beacon", ColorHex = "#F5B942",
	},
	first_evolution = {
		Key = "first_evolution", BadgeId = 0,
		TitleRU = "Алхимик Возвышения", TitleEN = "Alchemist of Ascension",
		DescRU = "Создайте первое Возвышение или Слияние оружия.", DescEN = "Forge your first Weapon Ascension or Hybrid Fusion.",
		IconKey = "slash", ColorHex = "#B56BFF",
	},
	bell_warden = {
		Key = "bell_warden", BadgeId = 0,
		TitleRU = "Убийца Стража Колокола", TitleEN = "Bell Warden Slayer",
		DescRU = "Одолейте Стража Колокола после звона Ратуши.", DescEN = "Defeat the Bell Warden after tolling the Watchhouse Bell.",
		IconKey = "crown", ColorHex = "#FF5E78",
	},
	clear_stage_01 = {
		Key = "clear_stage_01", BadgeId = 0,
		TitleRU = "Освободитель Чащи", TitleEN = "Thicket Liberator",
		DescRU = "Завершите победой округ [01] Проклятая Чаща.", DescEN = "Clear District [01] Cursed Thicket.",
		IconKey = "stage_01", ColorHex = "#52C6AE",
	},
	clear_stage_02 = {
		Key = "clear_stage_02", BadgeId = 0,
		TitleRU = "Хранитель Скриптория", TitleEN = "Scriptorium Archivist",
		DescRU = "Завершите победой округ [02] Забытый Скрипторий.", DescEN = "Clear District [02] Forgotten Scriptorium.",
		IconKey = "stage_02", ColorHex = "#E5C07B",
	},
	clear_stage_04 = {
		Key = "clear_stage_04", BadgeId = 0,
		TitleRU = "Победитель Затмения", TitleEN = "Eclipse Vanquisher",
		DescRU = "Одолейте Владыку Затмения в [04] Капелле Пепла.", DescEN = "Vanquish the Lord of the Eclipse in [04] Chapel of Ash.",
		IconKey = "stage_04", ColorHex = "#FF3B5C",
	},
} :: { [string]: BadgeDef }

local DataManager: any = nil

function BadgeManager.init(dm: any)
	DataManager = dm
end

function BadgeManager.award(player: Player, badgeKey: string)
	local def = BadgeManager.Defs[badgeKey]
	if not def or not player or not player.Parent then
		return
	end
	local prof = if DataManager then DataManager.getProfile(player) else nil
	if prof then
		if type(prof.EarnedBadges) ~= "table" then
			prof.EarnedBadges = {}
		end
		if prof.EarnedBadges[badgeKey] == true then
			return
		end
		prof.EarnedBadges[badgeKey] = true
		DataManager.markDirty(player)
		DataManager.sendToast(
			player,
			"✦ Знак Дозора получен: " .. def.TitleRU,
			"✦ Watch Badge Earned: " .. def.TitleEN,
			def.ColorHex
		)
	end

	if def.BadgeId > 0 and player.UserId > 0 then
		task.spawn(function()
			local okHas, has = pcall(function()
				return BadgeService:UserHasBadgeAsync(player.UserId, def.BadgeId)
			end)
			if okHas and not has then
				pcall(function()
					BadgeService:AwardBadge(player.UserId, def.BadgeId)
				end)
			end
		end)
	end
end

return BadgeManager
