--!strict
local LocaleRegistry = require(script.Parent:WaitForChild("LocaleRegistry"))

local SchoolConfig = {}
export type SchoolId = "Blood" | "Ash" | "Frost" | "Storm" | "Dusk" | "Doom" | "Crypt" | "Iron"
export type SchoolThreshold = { Count: number, DescKey: string, ICD: number? }
export type SchoolDef = { Id: SchoolId, Order: number, ColorHex: string, Color: Color3, NameKey: string, IconKey: string, Thresholds: { SchoolThreshold } }
SchoolConfig.MaxSealedSchools = 2
SchoolConfig.Thresholds = { 2, 4, 6 }
SchoolConfig.Order = { "Blood", "Ash", "Frost", "Storm", "Dusk", "Doom", "Crypt", "Iron" } :: { SchoolId }
SchoolConfig.Schools = {
	Blood = { Id = "Blood", Order = 1, ColorHex = "#D93848", Color = Color3.fromRGB(217, 56, 72), NameKey = "SCHOOL_BLOOD", IconKey = "school_blood", Thresholds = { { Count = 2, DescKey = "SCHOOL_BLOOD_T2" }, { Count = 4, DescKey = "SCHOOL_BLOOD_T4" }, { Count = 6, DescKey = "SCHOOL_BLOOD_T6", ICD = 1.5 } } },
	Ash = { Id = "Ash", Order = 2, ColorHex = "#F28C38", Color = Color3.fromRGB(242, 140, 56), NameKey = "SCHOOL_ASH", IconKey = "school_ash", Thresholds = { { Count = 2, DescKey = "SCHOOL_ASH_T2" }, { Count = 4, DescKey = "SCHOOL_ASH_T4", ICD = 0.08 }, { Count = 6, DescKey = "SCHOOL_ASH_T6", ICD = 0.08 } } },
	Frost = { Id = "Frost", Order = 3, ColorHex = "#56C2E6", Color = Color3.fromRGB(86, 194, 230), NameKey = "SCHOOL_FROST", IconKey = "school_frost", Thresholds = { { Count = 2, DescKey = "SCHOOL_FROST_T2" }, { Count = 4, DescKey = "SCHOOL_FROST_T4" }, { Count = 6, DescKey = "SCHOOL_FROST_T6", ICD = 0.12 } } },
	Storm = { Id = "Storm", Order = 4, ColorHex = "#6B8CFF", Color = Color3.fromRGB(107, 140, 255), NameKey = "SCHOOL_STORM", IconKey = "school_storm", Thresholds = { { Count = 2, DescKey = "SCHOOL_STORM_T2" }, { Count = 4, DescKey = "SCHOOL_STORM_T4" }, { Count = 6, DescKey = "SCHOOL_STORM_T6", ICD = 0.25 } } },
	Dusk = { Id = "Dusk", Order = 5, ColorHex = "#A76BFF", Color = Color3.fromRGB(167, 107, 255), NameKey = "SCHOOL_DUSK", IconKey = "school_dusk", Thresholds = { { Count = 2, DescKey = "SCHOOL_DUSK_T2" }, { Count = 4, DescKey = "SCHOOL_DUSK_T4", ICD = 0.15 }, { Count = 6, DescKey = "SCHOOL_DUSK_T6" } } },
	Doom = { Id = "Doom", Order = 6, ColorHex = "#7FB069", Color = Color3.fromRGB(127, 176, 105), NameKey = "SCHOOL_DOOM", IconKey = "school_doom", Thresholds = { { Count = 2, DescKey = "SCHOOL_DOOM_T2" }, { Count = 4, DescKey = "SCHOOL_DOOM_T4" }, { Count = 6, DescKey = "SCHOOL_DOOM_T6", ICD = 0.15 } } },
	Crypt = { Id = "Crypt", Order = 7, ColorHex = "#4CC9B0", Color = Color3.fromRGB(76, 201, 176), NameKey = "SCHOOL_CRYPT", IconKey = "school_crypt", Thresholds = { { Count = 2, DescKey = "SCHOOL_CRYPT_T2" }, { Count = 4, DescKey = "SCHOOL_CRYPT_T4" }, { Count = 6, DescKey = "SCHOOL_CRYPT_T6" } } },
	Iron = { Id = "Iron", Order = 8, ColorHex = "#9AA5B4", Color = Color3.fromRGB(154, 165, 180), NameKey = "SCHOOL_IRON", IconKey = "school_iron", Thresholds = { { Count = 2, DescKey = "SCHOOL_IRON_T2" }, { Count = 4, DescKey = "SCHOOL_IRON_T4", ICD = 0.60 }, { Count = 6, DescKey = "SCHOOL_IRON_T6" } } },
} :: { [string]: SchoolDef }
function SchoolConfig.Get(id: string): SchoolDef? return SchoolConfig.Schools[id] end
function SchoolConfig.IsValid(id: string): boolean return SchoolConfig.Schools[id] ~= nil end
function SchoolConfig.GetActiveTier(points: number): number
	if points >= 6 then return 6 elseif points >= 4 then return 4 elseif points >= 2 then return 2 end
	return 0
end
function SchoolConfig.GetName(id: string, lang: string?): string
	local def = SchoolConfig.Schools[id]
	if not def then return id end
	return LocaleRegistry.Get(def.NameKey, lang :: any)
end

function SchoolConfig.GetTierDesc(id: string, tier: number, lang: string?): string
	local def = SchoolConfig.Schools[id]
	if not def then return "" end
	for _, th in ipairs(def.Thresholds) do
		if th.Count == tier then
			return LocaleRegistry.Get(th.DescKey, lang :: any)
		end
	end
	return ""
end

return SchoolConfig