--!strict
-- EntitySpriteRegistry.luau
-- Single Source of Truth for ALL 10 Vigil Warden Heroes & ALL Enemy / Boss Archetypes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SkinRegistry = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("SkinRegistry"))

local EntitySpriteRegistry = {}

export type AnimDef = { row: number, frames: number, fps: number, loop: boolean }

export type EntitySpriteSpec = {
	id: string, kind: string, archetype: string, BaseSheetId: string, EmissiveSheetId: string,
	FrameWidth: number, FrameHeight: number, GridCols: number, GridRows: number, Pivot: Vector2,
	Scale: number, WidthRatio: number, FloatHeight: number,
	AccentColor: Color3, AccentHex: string, SecondaryHex: string,
	BodyBrightHex: string, BodyMidHex: string, BodyDarkHex: string, GlowBrightness: number,
	Animations: { [string]: AnimDef },
}

local HERO_ANIMS: { [string]: AnimDef } = {
	Idle = { row = 0, frames = 4, fps = 6, loop = true },
	Run = { row = 1, frames = 6, fps = 12, loop = true },
	Dash = { row = 2, frames = 2, fps = 14, loop = false },
	Attack = { row = 3, frames = 4, fps = 14, loop = false },
	Hit = { row = 4, frames = 2, fps = 16, loop = false },
	Death = { row = 5, frames = 5, fps = 10, loop = false },
}

local MOB_ANIMS: { [string]: AnimDef } = {
	Idle = { row = 0, frames = 4, fps = 6, loop = true },
	Run = { row = 1, frames = 4, fps = 10, loop = true },
	Telegraph = { row = 2, frames = 3, fps = 10, loop = true },
	Attack = { row = 3, frames = 3, fps = 12, loop = false },
	Hit = { row = 4, frames = 2, fps = 16, loop = false },
	Death = { row = 5, frames = 4, fps = 12, loop = false },
}

local function makeHeroSpec(id: string, scale: number, floatH: number, accentC3: Color3, accentHex: string, secondaryHex: string, brightHex: string, midHex: string, darkHex: string, glowBr: number): EntitySpriteSpec
	return {
		id = id, kind = "hero", archetype = id, BaseSheetId = "", EmissiveSheetId = "",
		FrameWidth = 64, FrameHeight = 64, GridCols = 6, GridRows = 6, Pivot = Vector2.new(0.5, 0.90),
		Scale = scale, WidthRatio = 0.88, FloatHeight = floatH,
		AccentColor = accentC3, AccentHex = accentHex, SecondaryHex = secondaryHex,
		BodyBrightHex = brightHex, BodyMidHex = midHex, BodyDarkHex = darkHex, GlowBrightness = glowBr,
		Animations = HERO_ANIMS,
	}
end

local function makeMobSpec(id: string, archetype: string, frameSz: number, scale: number, widthRatio: number, floatH: number, accentC3: Color3, accentHex: string, secondaryHex: string, brightHex: string, midHex: string, darkHex: string, glowBr: number): EntitySpriteSpec
	return {
		id = id, kind = "mob", archetype = archetype, BaseSheetId = "", EmissiveSheetId = "",
		FrameWidth = frameSz, FrameHeight = frameSz, GridCols = 4, GridRows = 6, Pivot = Vector2.new(0.5, 0.90),
		Scale = scale, WidthRatio = widthRatio, FloatHeight = floatH,
		AccentColor = accentC3, AccentHex = accentHex, SecondaryHex = secondaryHex,
		BodyBrightHex = brightHex, BodyMidHex = midHex, BodyDarkHex = darkHex, GlowBrightness = glowBr,
		Animations = MOB_ANIMS,
	}
end

local HERO_ALIASES: { [string]: string } = {
	antonio = "hero_cassian", imelda = "hero_celeste", pasqualina = "hero_aurelia",
	gennaro = "hero_corvin", dracul = "hero_dracul", architect = "hero_seraph",
}

EntitySpriteRegistry.Heroes = {
	hero_cassian = makeHeroSpec("hero_cassian", 9.2, 0.0, Color3.fromRGB(58, 242, 200), "#3AF2C8", "#D6FFF6", "#F6FAFF", "#BAC8DC", "#56647A", 4.8),
	hero_celeste = makeHeroSpec("hero_celeste", 9.0, 0.0, Color3.fromRGB(75, 163, 255), "#4BA3FF", "#DAF0FF", "#F0F6FF", "#AEC0DE", "#4A5C7C", 4.8),
	hero_aurelia = makeHeroSpec("hero_aurelia", 9.2, 0.0, Color3.fromRGB(245, 185, 66), "#F5B942", "#FFF6CC", "#FAF5EC", "#C6B8A2", "#5D5246", 5.0),
	hero_corvin = makeHeroSpec("hero_corvin", 9.0, 0.0, Color3.fromRGB(255, 59, 92), "#FF3B5C", "#FFD6DF", "#F8FAFF", "#B6C2D4", "#4A5364", 5.2),
	hero_veyla = makeHeroSpec("hero_veyla", 9.1, 0.25, Color3.fromRGB(86, 194, 230), "#56C2E6", "#E0FAFF", "#F0FAFF", "#96BCD4", "#364E68", 5.0),
	hero_mordecai = makeHeroSpec("hero_mordecai", 9.2, 0.0, Color3.fromRGB(127, 176, 105), "#7FB069", "#D8FFD0", "#E8F0E4", "#8FA088", "#344432", 4.8),
	hero_brand = makeHeroSpec("hero_brand", 9.6, 0.0, Color3.fromRGB(200, 164, 100), "#C8A464", "#FFF0C4", "#EAE4D8", "#9E9484", "#443E36", 4.9),
	hero_soren = makeHeroSpec("hero_soren", 9.2, 0.0, Color3.fromRGB(242, 140, 56), "#F28C38", "#FFE6B8", "#F8ECE0", "#B88C68", "#4E2E1E", 5.2),
	hero_dracul = makeHeroSpec("hero_dracul", 9.5, 0.0, Color3.fromRGB(255, 30, 56), "#FF1E38", "#FFB8C2", "#F6F0F4", "#A68E9E", "#522A38", 5.2),
	hero_seraph = makeHeroSpec("hero_seraph", 9.6, 1.35, Color3.fromRGB(181, 107, 255), "#B56BFF", "#F6ECFF", "#FFFFFF", "#D2C2EE", "#644F8C", 5.4),
} :: { [string]: EntitySpriteSpec }

EntitySpriteRegistry.Mobs = {
	bat = makeMobSpec("bat", "swarmer", 32, 4.6, 1.25, 1.4, Color3.fromRGB(255, 72, 104), "#FF4868", "#B688FF", "#9686B0", "#5B4E72", "#261E34", 4.4),
	bug = makeMobSpec("bug", "swarmer", 32, 4.6, 1.20, 0.9, Color3.fromRGB(72, 255, 176), "#48FFB0", "#C4FFE8", "#88B4A2", "#466E60", "#1A2E28", 4.4),
	tome = makeMobSpec("tome", "anomaly", 48, 5.4, 1.05, 1.5, Color3.fromRGB(255, 210, 76), "#FFD24C", "#FFF2B2", "#D8B872", "#8E6E36", "#3A2914", 4.6),
	skeleton = makeMobSpec("skeleton", "infantry", 48, 6.2, 0.85, 0.0, Color3.fromRGB(255, 68, 88), "#FF4458", "#FFB8C0", "#E4E8EE", "#9AA2AE", "#383E4A", 4.2),
	ghoul = makeMobSpec("ghoul", "infantry", 48, 6.4, 0.90, 0.0, Color3.fromRGB(98, 242, 134), "#62F286", "#C8FFD6", "#B6CEBC", "#64826C", "#243628", 4.4),
	worm = makeMobSpec("worm", "infantry", 48, 6.0, 0.95, 0.0, Color3.fromRGB(255, 172, 66), "#FFAC42", "#FFE0A8", "#C8A476", "#7E5E38", "#322214", 4.4),
	scholar = makeMobSpec("scholar", "caster", 48, 6.6, 0.85, 0.0, Color3.fromRGB(92, 198, 255), "#5CC6FF", "#CCF0FF", "#BCCCE0", "#6B7E98", "#243044", 4.6),
	cultist = makeMobSpec("cultist", "caster", 48, 6.6, 0.85, 0.0, Color3.fromRGB(214, 108, 255), "#D66CFF", "#F2CEFF", "#CAB4DA", "#765C8E", "#2C1D3A", 4.6),
	drone = makeMobSpec("drone", "anomaly", 48, 6.2, 1.05, 1.4, Color3.fromRGB(56, 238, 255), "#38EEFF", "#D2FCFF", "#A2D8E6", "#50889C", "#1B3442", 4.8),
	seraph = makeMobSpec("seraph", "anomaly", 48, 7.2, 1.10, 1.6, Color3.fromRGB(255, 220, 86), "#FFDC56", "#FFF5C4", "#EFE2B6", "#9E8A54", "#3E321C", 4.8),
	reaper = makeMobSpec("reaper", "caster", 48, 7.0, 0.92, 0.5, Color3.fromRGB(255, 74, 132), "#FF4A84", "#FFC4D8", "#D4BCC6", "#785A6A", "#2C1B24", 4.8),
	werewolf = makeMobSpec("werewolf", "tank", 64, 8.2, 1.02, 0.0, Color3.fromRGB(255, 118, 64), "#FF7640", "#FFD2B4", "#CFAEA0", "#7E5E52", "#32221E", 4.6),
	gargoyle = makeMobSpec("gargoyle", "tank", 64, 8.0, 1.05, 0.6, Color3.fromRGB(182, 148, 255), "#B694FF", "#E6DAFF", "#C2B8D8", "#746A8E", "#2C263B", 4.6),
	armor = makeMobSpec("armor", "tank", 64, 8.6, 0.98, 0.0, Color3.fromRGB(78, 224, 255), "#4EE0FF", "#FF4262", "#CEDCEB", "#7A8CA4", "#293342", 4.8),
	golem = makeMobSpec("golem", "tank", 64, 9.0, 1.05, 0.0, Color3.fromRGB(82, 188, 255), "#52BCFF", "#D2F0FF", "#B8CCE0", "#647C98", "#202D3E", 4.8),
	vampire_knight = makeMobSpec("vampire_knight", "tank", 64, 8.8, 0.98, 0.0, Color3.fromRGB(255, 42, 76), "#FF2A4C", "#FFB4C2", "#DFCDD2", "#84626C", "#321A22", 4.8),
	donate_goblin = makeMobSpec("donate_goblin", "goblin", 48, 6.2, 0.95, 0.0, Color3.fromRGB(255, 215, 0), "#FFD700", "#FFF6B8", "#F4DF88", "#B49236", "#463512", 5.0),
	donate_mimic = makeMobSpec("donate_mimic", "mimic", 64, 8.0, 1.12, 0.0, Color3.fromRGB(255, 170, 34), "#FFAA22", "#FF4258", "#E6BA72", "#9A6C2E", "#3E2610", 4.8),
	boss_ent = makeMobSpec("boss_ent", "boss", 96, 13.5, 1.05, 0.0, Color3.fromRGB(88, 255, 132), "#58FF84", "#D8FFE2", "#AED8BA", "#568264", "#1C3224", 5.2),
	boss_librarian = makeMobSpec("boss_librarian", "boss", 96, 13.5, 1.00, 0.8, Color3.fromRGB(255, 206, 66), "#FFCE42", "#FFF4C2", "#E8D8B2", "#988258", "#3B2E1C", 5.2),
	boss_kernel = makeMobSpec("boss_kernel", "boss", 96, 14.0, 1.08, 1.2, Color3.fromRGB(0, 238, 255), "#00EEFF", "#FF4284", "#B8E8F4", "#5890A8", "#1A3242", 5.4),
	boss_overlord = makeMobSpec("boss_overlord", "boss", 96, 14.8, 1.10, 1.0, Color3.fromRGB(238, 68, 255), "#EE44FF", "#FF385C", "#E2C4EC", "#885C9E", "#2E1A3B", 5.4),
	donate_chaos_boss = makeMobSpec("donate_chaos_boss", "boss", 96, 14.2, 1.08, 1.2, Color3.fromRGB(255, 186, 56), "#FFBA38", "#FF3864", "#F4DFB4", "#A48050", "#3E2A16", 5.4),
} :: { [string]: EntitySpriteSpec }

function EntitySpriteRegistry.getHero(heroId: string?, skinId: string?): EntitySpriteSpec
	local base = EntitySpriteRegistry.Heroes.hero_cassian
	if heroId then
		local resolved = HERO_ALIASES[heroId] or heroId
		if EntitySpriteRegistry.Heroes[resolved] then base = EntitySpriteRegistry.Heroes[resolved] end
	end
	if skinId and skinId ~= "" then
		local sk = SkinRegistry.Get(skinId)
		if sk and sk.HeroId == base.id then
			local clone = table.clone(base)
			clone.AccentColor = sk.AccentColor
			clone.AccentHex = sk.AccentHex
			clone.SecondaryHex = sk.SecondaryHex
			clone.BodyBrightHex = sk.BodyBrightHex
			clone.BodyMidHex = sk.BodyMidHex
			clone.BodyDarkHex = sk.BodyDarkHex
			;(clone :: any).SkinId = sk.Id
			;(clone :: any).SkinVisual = sk.Visual
			if sk.BaseSheetId ~= "" then clone.BaseSheetId = sk.BaseSheetId end
			if sk.EmissiveSheetId ~= "" then clone.EmissiveSheetId = sk.EmissiveSheetId end
			return clone
		end
	end
	return base
end

function EntitySpriteRegistry.getMob(mobId: string?): EntitySpriteSpec
	if mobId and EntitySpriteRegistry.Mobs[mobId] then return EntitySpriteRegistry.Mobs[mobId] end
	return EntitySpriteRegistry.Mobs.skeleton
end

return EntitySpriteRegistry