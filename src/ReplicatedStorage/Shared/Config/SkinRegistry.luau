--!strict
--!optimize 2
-- SkinRegistry.luau (Stage 5 Overhaul: 50 strictly cosmetic European dark-gothic skins across all 10 Wardens, 0% P2W!)
-- Every skin defines 5 real visual layers (ZERO lazy recolors!):
--   1. SilhouettePreset (3D Headgear, CloakStyle, BackAccessory, WeaponShape)
--   2. Palette (CloakLight/Mid/Shadow, ArmorAccent, EmissiveCore/Rim)
--   3. DashVFX (AfterimageColor, ParticleStyle, BurstOnEnd)
--   4. WeaponVFXTint (CoreColor, BloomColor for starting weapon attacks)
--   5. AuraVFX (Type, Color, IdleFloatingParticles)

local SkinRegistry = {}

export type SkinRarity = "Common" | "Rare" | "Epic" | "Mythic" | "Ascended"
export type ParticleStyle = "Ash" | "BloodDrops" | "Feathers" | "FrostShards" | "LightningArcs" | "GoldenEmbers" | "ShadowSmoke"
export type AuraType = "None" | "SubtleMotes" | "RunicRing" | "CinderFlames" | "BloodMist" | "EclipseCorona" | "StormArcs"

export type SkinVisualSpec = {
	SkinId: string,
	HeroId: string,
	Rarity: SkinRarity,
	BaseSheetId: string?,
	EmissiveSheetId: string?,
	SilhouettePreset: {
		Headgear: string,      -- "None" | "Hood" | "WideHat" | "IronMask" | "CrownSpikes" | "Horns" | "HaloEclipse" | "Veil" | "PlagueMask"
		CloakStyle: string,    -- "Standard" | "Tattered" | "HighCollar" | "LongScarf" | "WingedAsh" | "LayeredRobe"
		BackAccessory: string, -- "None" | "IronHalo" | "SunHalo" | "FloatingTome" | "ShadowWings" | "EclipseRing" | "CinderSpikes" | "BloodCrown" | "GlyphWings" | "FrostCrystals" | "GlacialAegis" | "PlagueCenserRings" | "BriarFortressHalo" | "ThroneFlames"
		WeaponShape: string,   -- "Standard" | "Runed" | "Blazing" | "Spiked" | "Crystalline" | "Eclipse"
	},
	Palette: {
		CloakLight: Color3,
		CloakMid: Color3,
		CloakShadow: Color3,
		ArmorAccent: Color3,
		EmissiveCore: Color3,
		EmissiveRim: Color3,
	},
	DashVFX: {
		AfterimageColor: Color3,
		ParticleStyle: ParticleStyle,
		BurstOnEnd: boolean,
	},
	WeaponVFXTint: {
		CoreColor: Color3,
		BloomColor: Color3,
		Enabled: boolean,
	},
	AuraVFX: {
		Type: AuraType,
		Color: Color3,
		IdleFloatingParticles: boolean,
	},
}

export type SkinDef = {
	Id: string,
	HeroId: string,
	Rarity: SkinRarity,
	TitleRU: string,
	TitleEN: string,
	LoreRU: string,
	LoreEN: string,
	BaseSheetId: string,
	EmissiveSheetId: string,
	AccentColor: Color3,
	AccentHex: string,
	SecondaryHex: string,
	BodyBrightHex: string,
	BodyMidHex: string,
	BodyDarkHex: string,
	DashTrailColor: Color3,
	AuraVFXId: string,
	CraftDustCost: number,
	DuplicateDustRefund: number,
	Visual: SkinVisualSpec,
}

SkinRegistry.DUPLICATE_DUST = { Common = 15, Rare = 45, Epic = 120, Mythic = 320, Ascended = 650 } :: { [SkinRarity]: number }
SkinRegistry.CRAFT_DUST = { Common = 60, Rare = 180, Epic = 480, Mythic = 1200, Ascended = 2400 } :: { [SkinRarity]: number }
SkinRegistry.RARITY_COLORS = { Common = "#9AA5B4", Rare = "#4BA3FF", Epic = "#B56BFF", Mythic = "#F5B942", Ascended = "#FFF1C1" } :: { [SkinRarity]: string }
SkinRegistry.Order = {} :: { string }
SkinRegistry.Skins = {} :: { [string]: SkinDef }
SkinRegistry.ByHero = {} :: { [string]: { SkinDef } }
SkinRegistry.ByRarity = { Common = {}, Rare = {}, Epic = {}, Mythic = {}, Ascended = {} } :: { [SkinRarity]: { SkinDef } }

type ExtraSpec = {
	head: string,
	cloak: string,
	back: string,
	wpn: string,
	dashStyle: ParticleStyle,
	auraType: AuraType,
	wpnCore: string?,
	wpnBloom: string?,
}

local function addSkin(
	id: string,
	heroId: string,
	rarity: SkinRarity,
	titleRU: string,
	titleEN: string,
	loreRU: string,
	loreEN: string,
	accentHex: string,
	secHex: string,
	brightHex: string,
	midHex: string,
	darkHex: string,
	auraId: string,
	ex: ExtraSpec
)
	local accC3 = Color3.fromHex(accentHex)
	local secC3 = Color3.fromHex(secHex)
	local brC3 = Color3.fromHex(brightHex)
	local midC3 = Color3.fromHex(midHex)
	local darkC3 = Color3.fromHex(darkHex)
	local wpnCoreC3 = if ex.wpnCore then Color3.fromHex(ex.wpnCore) else secC3
	local wpnBloomC3 = if ex.wpnBloom then Color3.fromHex(ex.wpnBloom) else accC3
	local isMythicPlus = (rarity == "Mythic" or rarity == "Ascended")
	local isRarePlus = (rarity ~= "Common")

	local visual: SkinVisualSpec = {
		SkinId = id,
		HeroId = heroId,
		Rarity = rarity,
		BaseSheetId = nil,
		EmissiveSheetId = nil,
		SilhouettePreset = {
			Headgear = ex.head,
			CloakStyle = ex.cloak,
			BackAccessory = ex.back,
			WeaponShape = ex.wpn,
		},
		Palette = {
			CloakLight = brC3,
			CloakMid = midC3,
			CloakShadow = darkC3,
			ArmorAccent = accC3:Lerp(brC3, 0.28),
			EmissiveCore = secC3,
			EmissiveRim = accC3,
		},
		DashVFX = {
			AfterimageColor = accC3,
			ParticleStyle = ex.dashStyle,
			BurstOnEnd = isMythicPlus,
		},
		WeaponVFXTint = {
			CoreColor = wpnCoreC3,
			BloomColor = wpnBloomC3,
			Enabled = isRarePlus,
		},
		AuraVFX = {
			Type = ex.auraType,
			Color = accC3,
			IdleFloatingParticles = (rarity == "Epic" or isMythicPlus),
		},
	}

	local def: SkinDef = {
		Id = id,
		HeroId = heroId,
		Rarity = rarity,
		TitleRU = titleRU,
		TitleEN = titleEN,
		LoreRU = loreRU,
		LoreEN = loreEN,
		BaseSheetId = "",
		EmissiveSheetId = "",
		AccentColor = accC3,
		AccentHex = accentHex,
		SecondaryHex = secHex,
		BodyBrightHex = brightHex,
		BodyMidHex = midHex,
		BodyDarkHex = darkHex,
		DashTrailColor = accC3,
		AuraVFXId = auraId,
		CraftDustCost = SkinRegistry.CRAFT_DUST[rarity],
		DuplicateDustRefund = SkinRegistry.DUPLICATE_DUST[rarity],
		Visual = visual,
	}
	table.insert(SkinRegistry.Order, id)
	SkinRegistry.Skins[id] = def
	if not SkinRegistry.ByHero[heroId] then
		SkinRegistry.ByHero[heroId] = {}
	end
	table.insert(SkinRegistry.ByHero[heroId], def)
	table.insert(SkinRegistry.ByRarity[rarity], def)
end

-- ============================================================================
-- 1. КАССИАН (CASSIAN) — 5-Tier Ladder -> Ascended: Воплощение Пепла
-- ============================================================================
addSkin("skin_cassian_ironwatch", "hero_cassian", "Common", "Железный Дозор", "Ironwatch Coat", "Пропитанный дождём плащ старого караула с кованой отделкой.", "Rain-soaked coat of the outer watch with iron trim.", "#7FA8B8", "#DCEAF0", "#DCE4EE", "#8A98AA", "#3C4654", "none",
	{ head = "None", cloak = "Standard", back = "None", wpn = "Standard", dashStyle = "Ash", auraType = "None" })
addSkin("skin_cassian_frostbound", "hero_cassian", "Rare", "Инеевый Следопыт", "Frostbound Stalker", "Широкополая шляпа охотника и ледяной хлыст северных склепов.", "Wide-brimmed hunter hat and hoarfrost lash of northern crypts.", "#56C2E6", "#DCF8FF", "#E8F6FF", "#8EB4CC", "#354B60", "frost_motes",
	{ head = "WideHat", cloak = "Standard", back = "None", wpn = "Crystalline", dashStyle = "FrostShards", auraType = "SubtleMotes", wpnCore = "#E2FCFF", wpnBloom = "#56C2E6" })
addSkin("skin_cassian_inquisitor", "hero_cassian", "Epic", "Багровый Инквизитор", "Crimson Inquisitor", "Рваный инквизиторский плащ, высокий воротник и рой алых искр при рывке.", "Tattered inquisitor cloak, high collar, and scarlet sparks on dash.", "#E0485C", "#FFD2DA", "#F2E2E6", "#A46B78", "#4A222E", "ember_sparks",
	{ head = "WideHat", cloak = "Tattered", back = "None", wpn = "Spiked", dashStyle = "BloodDrops", auraType = "SubtleMotes", wpnCore = "#FFD2DA", wpnBloom = "#E0485C" })
addSkin("skin_cassian_gilded", "hero_cassian", "Mythic", "Позолоченный Каратель", "Gilded Executioner", "Шипастая корона карателя, железный нимб и шлейф золотых углей.", "Spiked executioner crown, iron halo, and gilded ember trail.", "#F5B942", "#FFF6C8", "#FFF4DA", "#C8A464", "#543E1E", "gold_embers",
	{ head = "CrownSpikes", cloak = "HighCollar", back = "IronHalo", wpn = "Blazing", dashStyle = "GoldenEmbers", auraType = "RunicRing", wpnCore = "#FFF6C8", wpnBloom = "#F5B942" })
addSkin("skin_cassian_eclipse", "hero_cassian", "Ascended", "Воплощение Пепла", "Incarnation of Ash", "Раскалённый треснувший доспех, пылающие крылья пепла, углистое кольцо и огненно-белая Плеть.", "Molten cracked armor with white-hot seams, blazing ash wings, ember ring, and fiery-white Lash.", "#FF7E36", "#FFF8E4", "#FFFFFF", "#D8C2B8", "#3B2220", "eclipse_halo",
	{ head = "CrownSpikes", cloak = "WingedAsh", back = "CinderSpikes", wpn = "Blazing", dashStyle = "GoldenEmbers", auraType = "CinderFlames", wpnCore = "#FFFFFF", wpnBloom = "#FF8A38" })

-- ============================================================================
-- 2. СЕЛЕСТА (CELESTE) — 5-Tier Ladder -> Ascended: Лик Бледной Луны
-- ============================================================================
addSkin("skin_celeste_parchment", "hero_celeste", "Common", "Ряса Пергамента", "Parchment Habit", "Благородная пергаментная отделка плаща хранителей рукописей.", "Noble parchment trim of the ancient manuscript keepers.", "#C8B48A", "#F4EAD2", "#ECE4D4", "#A49880", "#4A4236", "none",
	{ head = "None", cloak = "Standard", back = "None", wpn = "Standard", dashStyle = "Ash", auraType = "None" })
addSkin("skin_celeste_cobalt", "hero_celeste", "Rare", "Кобальтовая Печать", "Cobalt Seal", "Капюшон астролога и сапфировое свечение древнего посоха.", "Astral hood and sapphire radiance of the scriptorium staff.", "#4B8BFF", "#D2E6FF", "#E8F0FF", "#8CA4CC", "#324468", "arcane_dust",
	{ head = "Hood", cloak = "Standard", back = "None", wpn = "Runed", dashStyle = "FrostShards", auraType = "SubtleMotes", wpnCore = "#DCEEFF", wpnBloom = "#4B8BFF" })
addSkin("skin_celeste_amethyst", "hero_celeste", "Epic", "Вечерня Аметиста", "Amethyst Vespers", "Развевающийся длинный шарф и фиолетовые звёздные осколки при рывке.", "Flowing long scarf and violet astral shards on every dash.", "#B56BFF", "#F2DCFF", "#F4EBFF", "#A286C2", "#462E60", "violet_runes",
	{ head = "Hood", cloak = "LongScarf", back = "None", wpn = "Runed", dashStyle = "ShadowSmoke", auraType = "SubtleMotes", wpnCore = "#F4DCFF", wpnBloom = "#B56BFF" })
addSkin("skin_celeste_lunar", "hero_celeste", "Mythic", "Лунный Оракул", "Lunar Oracle", "Лунная вуаль, парящие рунические кристаллы и ледяной шлейф бега.", "Lunar veil, floating runic crystals, and hoarfrost stride trail.", "#88F0FF", "#FFFFFF", "#F4FDFF", "#9AC8D8", "#345464", "lunar_ring",
	{ head = "Veil", cloak = "LayeredRobe", back = "FrostCrystals", wpn = "Crystalline", dashStyle = "FrostShards", auraType = "RunicRing", wpnCore = "#FFFFFF", wpnBloom = "#72E2FF" })
addSkin("skin_celeste_seraphic", "hero_celeste", "Ascended", "Лик Бледной Луны", "Visage of the Pale Moon", "Лунная вуаль, корона полумесяца, 3 парящих кристалла-фолианта и серебристо-лазурная аура.", "Lunar veil & crescent crown, 3 floating crystal-tomes, silver-azure runic aura, starry dash.", "#8ED8FF", "#FFFFFF", "#F8FDFF", "#B8D8EE", "#283E58", "dawn_glyphs",
	{ head = "Veil", cloak = "LayeredRobe", back = "FloatingTome", wpn = "Crystalline", dashStyle = "FrostShards", auraType = "RunicRing", wpnCore = "#FFFFFF", wpnBloom = "#86D4FF" })

-- ============================================================================
-- 3. АУРЕЛИЯ (AURELIA) — 5-Tier Ladder -> Ascended: Солнечный Инквизитор
-- ============================================================================
addSkin("skin_aurelia_moss", "hero_aurelia", "Common", "Болотная Ведунья", "Mire Seer", "Тёмно-зелёный балахон с серебристым шитьём лесных троп.", "Dark pine robe with silver embroidery of the thicket trails.", "#68B884", "#D8FFE6", "#DCECE2", "#7C9E88", "#2E4638", "none",
	{ head = "None", cloak = "Standard", back = "None", wpn = "Standard", dashStyle = "Ash", auraType = "None" })
addSkin("skin_aurelia_amber", "hero_aurelia", "Rare", "Янтарный Фонарь", "Amber Lantern", "Капюшон капеллы и тёплое янтарное сияние страниц Требника.", "Chapel hood and warm amber candlelight glowing from the Breviary.", "#F29C38", "#FFE8B8", "#FAF0E2", "#BA9874", "#543E2A", "candle_sparks",
	{ head = "Hood", cloak = "Standard", back = "None", wpn = "Runed", dashStyle = "GoldenEmbers", auraType = "SubtleMotes", wpnCore = "#FFF0C8", wpnBloom = "#F29C38" })
addSkin("skin_aurelia_plague", "hero_aurelia", "Epic", "Чумная Пророчица", "Blight Prophetess", "Многослойная мантия алхимика и изумрудный дымный шлейф рывка.", "Layered alchemist mantle and emerald smoke dash trail.", "#4CC9B0", "#CCFFF4", "#E6FAF6", "#78B2A6", "#284A44", "plague_mist",
	{ head = "Veil", cloak = "LayeredRobe", back = "None", wpn = "Runed", dashStyle = "ShadowSmoke", auraType = "SubtleMotes", wpnCore = "#CCFFF4", wpnBloom = "#4CC9B0" })
addSkin("skin_aurelia_crimson", "hero_aurelia", "Mythic", "Ведьма Кровавой Луны", "Bloodmoon Witch", "Багровый железный нимб, высокий воротник и алые руны Требника.", "Crimson iron halo, high collar, and scarlet Breviary runes.", "#FF3B5C", "#FFD2DC", "#FCECF0", "#B47A88", "#4E2230", "crimson_halo",
	{ head = "CrownSpikes", cloak = "HighCollar", back = "IronHalo", wpn = "Blazing", dashStyle = "BloodDrops", auraType = "BloodMist", wpnCore = "#FFD8E0", wpnBloom = "#FF3B5C" })
addSkin("skin_aurelia_solstice", "hero_aurelia", "Ascended", "Солнечный Инквизитор", "Solar Inquisitor", "Золотой многолучевой нимб, белая мантия с золотым пламенем по подолу и золотой Требник.", "Multi-rayed golden sun halo, white robe with golden flame hem, solar sparks, and golden Breviary.", "#FFD264", "#FFFFFF", "#FFFFFF", "#F0E2BE", "#644C22", "solar_crown",
	{ head = "HaloEclipse", cloak = "LayeredRobe", back = "SunHalo", wpn = "Blazing", dashStyle = "GoldenEmbers", auraType = "CinderFlames", wpnCore = "#FFFFFF", wpnBloom = "#FFD258" })

-- ============================================================================
-- 4. КОРВИН (CORVIN) — 5-Tier Ladder -> Ascended: Безликий Жнец
-- ============================================================================
addSkin("skin_corvin_slate", "hero_corvin", "Common", "Пепельный Клинок", "Slate Assassin", "Сдержанный сланцевый плащ и воронёные рукояти парных стилетов.", "Slate cloak and blackened hilts of twin night stilettos.", "#9AA5B4", "#E4ECF4", "#DCE2EC", "#848E9E", "#343A46", "none",
	{ head = "None", cloak = "Standard", back = "None", wpn = "Standard", dashStyle = "Ash", auraType = "None" })
addSkin("skin_corvin_venom", "hero_corvin", "Rare", "Изумрудное Жало", "Venom Fang", "Железная полумаска ассасина и ядовито-зелёная кромка стилетов.", "Iron assassin half-mask and venom-green stiletto edges.", "#5CE688", "#D4FFE2", "#E4F6EA", "#7AA88A", "#2A4434", "venom_trails",
	{ head = "IronMask", cloak = "Standard", back = "None", wpn = "Spiked", dashStyle = "ShadowSmoke", auraType = "SubtleMotes", wpnCore = "#D4FFE2", wpnBloom = "#5CE688" })
addSkin("skin_corvin_nightshade", "hero_corvin", "Epic", "Тень Белладонны", "Nightshade Phantom", "Длинный лиловый шарф и веер теневых перьев при каждом рывке.", "Long fluttering violet scarf and fan of shadow feathers on dash.", "#A76BFF", "#ECD8FF", "#F0E6FF", "#9478B8", "#3A2854", "dusk_wisps",
	{ head = "IronMask", cloak = "LongScarf", back = "None", wpn = "Spiked", dashStyle = "Feathers", auraType = "SubtleMotes", wpnCore = "#ECD8FF", wpnBloom = "#A76BFF" })
addSkin("skin_corvin_ember", "hero_corvin", "Mythic", "Клинки Горнила", "Crucible Twinblades", "Рваный плащ, шипастые наплечники горнила и раскалённые клинки.", "Tattered cloak, crucible cinder spikes, and white-hot twinblades.", "#FF7E36", "#FFF0C8", "#FFF0E4", "#C48A6A", "#562E1E", "forge_sparks",
	{ head = "IronMask", cloak = "Tattered", back = "CinderSpikes", wpn = "Blazing", dashStyle = "GoldenEmbers", auraType = "CinderFlames", wpnCore = "#FFF2CE", wpnBloom = "#FF7E36" })
addSkin("skin_corvin_wraith", "hero_corvin", "Ascended", "Безликий Жнец", "Faceless Reaper", "Пустая белая треснувшая маска, дымный призрачный плащ, веер чёрных перьев и ало-чёрные Стилеты.", "Blank white cracked mask, smoky spectral cloak, black feathers & crimson sparks on dash, crimson-black Stilettos.", "#FF3358", "#FFFFFF", "#F8F2F4", "#32242C", "#161016", "phantom_afterimage",
	{ head = "IronMask", cloak = "Tattered", back = "ShadowWings", wpn = "Eclipse", dashStyle = "Feathers", auraType = "BloodMist", wpnCore = "#FF2A4E", wpnBloom = "#FF5878" })

-- ============================================================================
-- 5. ЛОРД ДРАКУЛ (DRACUL) — 5-Tier Ladder -> Ascended: Владыка Затмения
-- ============================================================================
addSkin("skin_dracul_ossuary", "hero_dracul", "Common", "Граф Оссуария", "Ossuary Count", "Костяная отделка траурного графского плаща и серебряный эфес.", "Bone-trimmed mourning mantle and silver saber hilt.", "#B4A89C", "#EFE8DE", "#EAE4DC", "#9A8E84", "#443C38", "none",
	{ head = "None", cloak = "Standard", back = "None", wpn = "Standard", dashStyle = "Ash", auraType = "None" })
addSkin("skin_dracul_frostfang", "hero_dracul", "Rare", "Ледяной Клык", "Frostfang Noble", "Высокий воротник зимней цитадели и морозное лезвие клинка.", "High winter citadel collar and hoarfrost saber edge.", "#5EC8F2", "#DCFAFF", "#E8F6FC", "#8AAEC0", "#304656", "frost_mist",
	{ head = "CrownSpikes", cloak = "HighCollar", back = "None", wpn = "Crystalline", dashStyle = "FrostShards", auraType = "SubtleMotes", wpnCore = "#E4FCFF", wpnBloom = "#5EC8F2" })
addSkin("skin_dracul_velvet", "hero_dracul", "Epic", "Багряный Бархат", "Crimson Velvet", "Роскошная рваная мантия алого двора и капли крови в рывке.", "Opulent tattered scarlet mantle and crimson blood drops on dash.", "#D93848", "#FFC2CA", "#F6E4E8", "#A86A74", "#4E1E28", "blood_petals",
	{ head = "Horns", cloak = "Tattered", back = "None", wpn = "Spiked", dashStyle = "BloodDrops", auraType = "SubtleMotes", wpnCore = "#FFC2CA", wpnBloom = "#D93848" })
addSkin("skin_dracul_gilded", "hero_dracul", "Mythic", "Князь Кровавого Заката", "Sovereign of Dusk", "Рогатая золотая корона, теневые крылья и клинок кровавого заката.", "Horned golden crown, shadow wings, and crimson dusk saber.", "#F5B942", "#FF3B5C", "#FDF2DC", "#C29C6C", "#523224", "royal_embers",
	{ head = "Horns", cloak = "HighCollar", back = "ShadowWings", wpn = "Blazing", dashStyle = "BloodDrops", auraType = "EclipseCorona", wpnCore = "#FFD878", wpnBloom = "#FF3B5C" })
addSkin("skin_dracul_sanguine", "hero_dracul", "Ascended", "Владыка Затмения", "Sovereign of Eclipse", "Гигантский рваный вампирский плащ, левитирующая кровавая корона и стелющийся алый туман под ногами.", "Massive tattered vampire cloak, levitating blood crown, creeping crimson mist underfoot, crimson aura.", "#FF1E3C", "#FFF1C1", "#FCECF0", "#8A1E30", "#2A0C14", "archlord_aura",
	{ head = "CrownSpikes", cloak = "HighCollar", back = "BloodCrown", wpn = "Eclipse", dashStyle = "BloodDrops", auraType = "BloodMist", wpnCore = "#FF2244", wpnBloom = "#FF627A" })

-- ============================================================================
-- 6. СЕРАФИМ ЗАТМЕНИЯ (SERAPH) — 5-Tier Ladder -> Ascended: Чёрный Серафим
-- ============================================================================
addSkin("skin_seraph_ashwing", "hero_seraph", "Common", "Пепельное Крыло", "Ashwing Vestment", "Выцветшие серебряные ризы и орнамент падшего стража.", "Weathered silver vestments and crest of a fallen warden.", "#A4B2C4", "#E8F0FA", "#E4ECF4", "#8E9CAE", "#3A4454", "none",
	{ head = "None", cloak = "Standard", back = "None", wpn = "Standard", dashStyle = "Ash", auraType = "None" })
addSkin("skin_seraph_storm", "hero_seraph", "Rare", "Грозовой Архонт", "Tempest Archon", "Сияющий обод грозы и синие молнии печати бури.", "Radiant storm circlet and sapphire lightning of the tempest signet.", "#6B8CFF", "#DCE6FF", "#ECF2FF", "#94A8D8", "#32406E", "storm_arcs",
	{ head = "HaloEclipse", cloak = "Standard", back = "None", wpn = "Runed", dashStyle = "LightningArcs", auraType = "SubtleMotes", wpnCore = "#E4EEFF", wpnBloom = "#6B8CFF" })
addSkin("skin_seraph_void", "hero_seraph", "Epic", "Певчий Бездны", "Choir of the Abyss", "Развевающиеся ленты бездны и разряды ультрафиолетовых молний.", "Tattered abyssal ribbons and ultraviolet lightning arcs on dash.", "#C26BFF", "#F4DCFF", "#F6ECFF", "#A884CC", "#442864", "void_sigils",
	{ head = "HaloEclipse", cloak = "LongScarf", back = "None", wpn = "Eclipse", dashStyle = "LightningArcs", auraType = "SubtleMotes", wpnCore = "#F4DCFF", wpnBloom = "#C26BFF" })
addSkin("skin_seraph_gilded", "hero_seraph", "Mythic", "Золотой Серафим", "Gilded Seraph", "Соборный солнечный нимб, золотые ризы и молнии святого света.", "Cathedral sun halo, gilded vestments, and golden lightning.", "#F5B942", "#FFF8D2", "#FFF8E4", "#CEB072", "#58421E", "cathedral_light",
	{ head = "CrownSpikes", cloak = "LayeredRobe", back = "SunHalo", wpn = "Blazing", dashStyle = "GoldenEmbers", auraType = "RunicRing", wpnCore = "#FFF8D2", wpnBloom = "#F5B942" })
addSkin("skin_seraph_apotheosis", "hero_seraph", "Ascended", "Чёрный Серафим", "Black Seraph", "Тёмные крылья из парящих светящихся глифов, вращающееся чёрно-золотое кольцо Затмения и фиолетово-белые молнии.", "Dark wings of floating glowing glyphs, rotating black-and-gold Eclipse Ring, violet-white lightning in Idle & Dash.", "#C878FF", "#FFE494", "#F4ECFF", "#3C2A54", "#161022", "apotheosis_rings",
	{ head = "HaloEclipse", cloak = "WingedAsh", back = "EclipseRing", wpn = "Eclipse", dashStyle = "LightningArcs", auraType = "StormArcs", wpnCore = "#FFFFFF", wpnBloom = "#C26BFF" })

-- ============================================================================
-- 7-10. ДОПОЛНИТЕЛЬНЫЕ СТРАЖИ ДОЗОРА (VEYLA, MORDECAI, BRAND, SOREN) — Полные 5-слойные скины!
-- ============================================================================
addSkin("skin_veyla_slatefrost", "hero_veyla", "Common", "Вуаль Изморози", "Rime Veil", "Серо-голубой траурный плащ зимней часовни.", "Frost-gray mourning mantle of the winter chapel.", "#8CB8CC", "#E4F4FC", "#E2EEF4", "#86A0B0", "#384856", "none",
	{ head = "None", cloak = "Standard", back = "None", wpn = "Standard", dashStyle = "FrostShards", auraType = "None" })
addSkin("skin_veyla_glacier", "hero_veyla", "Rare", "Хрустальная Вдова", "Glacier Widow", "Ледяная вуаль и кристаллы вечного льда северных катакомб.", "Frost veil and permafrost crystals of the northern catacombs.", "#4ED8FF", "#E2FCFF", "#ECFAFF", "#88C2D8", "#2C5068", "frost_motes",
	{ head = "Veil", cloak = "Standard", back = "None", wpn = "Crystalline", dashStyle = "FrostShards", auraType = "SubtleMotes", wpnCore = "#E8FCFF", wpnBloom = "#4ED8FF" })
addSkin("skin_veyla_aurora", "hero_veyla", "Epic", "Северное Сияние", "Boreal Cantor", "Многослойный плащ и ледяной шлейф полярного сияния.", "Layered mantle and boreal frost shard dash trail.", "#58F2C8", "#D8FFF6", "#E8FCF8", "#7CB8AC", "#284E4A", "lunar_ring",
	{ head = "Veil", cloak = "LayeredRobe", back = "None", wpn = "Crystalline", dashStyle = "FrostShards", auraType = "SubtleMotes", wpnCore = "#D8FFF6", wpnBloom = "#58F2C8" })
addSkin("skin_veyla_palequeen", "hero_veyla", "Mythic", "Королева Стужи", "Sovereign of Rime", "Серебряный шипастый венец и парящие ледяные кристаллы.", "Silver spiked diadem and orbiting permafrost crystals.", "#72A8FF", "#FFFFFF", "#F4F8FF", "#A2BCE2", "#344A74", "frost_mist",
	{ head = "CrownSpikes", cloak = "HighCollar", back = "FrostCrystals", wpn = "Crystalline", dashStyle = "FrostShards", auraType = "RunicRing", wpnCore = "#FFFFFF", wpnBloom = "#72A8FF" })
addSkin("skin_veyla_solstice", "hero_veyla", "Ascended", "Вечная Зима", "Eternal Solstice", "Шестилучевой хрустальный щит-снежинка за спиной, ледяная вуаль и аура абсолютного нуля.", "Six-pointed glacial crystal aegis behind her back, frost veil, and absolute-zero corona.", "#66EAFF", "#FFF6DC", "#FFFFFF", "#D8F4FF", "#28485E", "dawn_glyphs",
	{ head = "Veil", cloak = "WingedAsh", back = "GlacialAegis", wpn = "Crystalline", dashStyle = "FrostShards", auraType = "RunicRing", wpnCore = "#FFFFFF", wpnBloom = "#56E6FF" })

addSkin("skin_mordecai_soot", "hero_mordecai", "Common", "Доктор Сажи", "Soot Apothecary", "Прокопчённый кожаный плащ лазаретного квартала.", "Soot-stained leather coat of the quarantine ward.", "#98A48E", "#E6EEE0", "#DFE6DA", "#84907C", "#363E32", "none",
	{ head = "None", cloak = "Standard", back = "None", wpn = "Standard", dashStyle = "Ash", auraType = "None" })
addSkin("skin_mordecai_verdigris", "hero_mordecai", "Rare", "Медный Купорос", "Verdigris Bellringer", "Чумная маска с клювом и бирюзовая патина древних колоколов.", "Plague beak mask and verdigris patina of ancient bells.", "#4CC9B0", "#CCFFF4", "#E4F6F2", "#78ACA2", "#284842", "plague_mist",
	{ head = "PlagueMask", cloak = "Standard", back = "None", wpn = "Runed", dashStyle = "ShadowSmoke", auraType = "SubtleMotes", wpnCore = "#CCFFF4", wpnBloom = "#4CC9B0" })
addSkin("skin_mordecai_amber", "hero_mordecai", "Epic", "Алхимик Янтаря", "Amber Alchemist", "Рваный плащ чумного доктора и ядовитый шлейф при рывке.", "Tattered plague cloak and toxic alchemical smoke trail.", "#B8E852", "#F2FFC8", "#F0F8E0", "#9CB46C", "#3E4E24", "venom_trails",
	{ head = "PlagueMask", cloak = "Tattered", back = "None", wpn = "Runed", dashStyle = "ShadowSmoke", auraType = "SubtleMotes", wpnCore = "#F2FFC8", wpnBloom = "#B8E852" })
addSkin("skin_mordecai_gilded", "hero_mordecai", "Mythic", "Златоклювый Чумной", "Gilded Plaguebearer", "Золотой клюв соборного лекаря, железный нимб и склянки огня.", "Gilded cathedral beak mask, iron halo, and flasks of liquid fire.", "#F5B942", "#9EFF7A", "#FAF4E0", "#C2AE78", "#4E4224", "gold_embers",
	{ head = "PlagueMask", cloak = "HighCollar", back = "IronHalo", wpn = "Blazing", dashStyle = "GoldenEmbers", auraType = "RunicRing", wpnCore = "#C8FF8A", wpnBloom = "#F5B942" })
addSkin("skin_mordecai_eclipse", "hero_mordecai", "Ascended", "Вестник Погибели", "Harbinger of Blight", "Призрачная клювная маска, парные заспинные кадила мора на цепях и изумрудное кольцо.", "Spectral beak mask, twin chained plague censers behind shoulders, and emerald blight corona.", "#78FF9C", "#FFF1C1", "#FFFFFF", "#C8E8D0", "#224230", "eclipse_halo",
	{ head = "PlagueMask", cloak = "Tattered", back = "PlagueCenserRings", wpn = "Eclipse", dashStyle = "ShadowSmoke", auraType = "EclipseCorona", wpnCore = "#E8FFE8", wpnBloom = "#5EFF8C" })

addSkin("skin_brand_iron", "hero_brand", "Common", "Чёрное Железо", "Blackiron Plate", "Посечённые битвами латы караульной башни.", "Battle-scarred plate of the outer bastion.", "#9AA5B4", "#E4ECF4", "#DCE2EA", "#86909E", "#383E48", "none",
	{ head = "None", cloak = "Standard", back = "None", wpn = "Standard", dashStyle = "Ash", auraType = "None" })
addSkin("skin_brand_bronze", "hero_brand", "Rare", "Бронзовый Щит", "Bronze Sentinel", "Железная маска бастиона и литая бронза соборной крепости.", "Bastion iron visor and cast bronze plate.", "#D89A58", "#FFE6C4", "#F4EAE0", "#B08C68", "#4C3824", "candle_sparks",
	{ head = "IronMask", cloak = "Standard", back = "None", wpn = "Spiked", dashStyle = "GoldenEmbers", auraType = "SubtleMotes", wpnCore = "#FFE6C4", wpnBloom = "#D89A58" })
addSkin("skin_brand_crimson", "hero_brand", "Epic", "Алый Бастион", "Scarlet Bastion", "Рваная багровая накидка поверх шипастой стали и искры при рывке.", "Tattered crimson tabard over thorned steel and blood sparks on dash.", "#E04258", "#FFD0D8", "#F4E4E6", "#A6707A", "#4A222C", "ember_sparks",
	{ head = "Horns", cloak = "Tattered", back = "None", wpn = "Spiked", dashStyle = "BloodDrops", auraType = "SubtleMotes", wpnCore = "#FFD0D8", wpnBloom = "#E04258" })
addSkin("skin_brand_templar", "hero_brand", "Mythic", "Златолатный Храмовник", "Gilded Templar", "Корона хранителя колокола, солнечный нимб и сияющие латы.", "Bellwarden spiked crown, sun halo, and gleaming gilded plate.", "#F5C452", "#FFF8D0", "#FFF8E6", "#CCB274", "#54421E", "cathedral_light",
	{ head = "CrownSpikes", cloak = "HighCollar", back = "SunHalo", wpn = "Blazing", dashStyle = "GoldenEmbers", auraType = "RunicRing", wpnCore = "#FFF8D0", wpnBloom = "#F5C452" })
addSkin("skin_brand_sanctum", "hero_brand", "Ascended", "Нерушимый Обет", "Unbroken Vow", "Монументальная соборная арка из пяти стальных шпилей за плечами и золотой ореол.", "Monumental five-spire cathedral iron bastion crowning his back with golden judgment aura.", "#FFB648", "#FFFFFF", "#FFFFFF", "#E8DCC4", "#4E3A22", "solar_crown",
	{ head = "CrownSpikes", cloak = "WingedAsh", back = "BriarFortressHalo", wpn = "Blazing", dashStyle = "GoldenEmbers", auraType = "CinderFlames", wpnCore = "#FFFFFF", wpnBloom = "#FF9A42" })

addSkin("skin_soren_ember", "hero_soren", "Common", "Риза Углей", "Ember Vestment", "Обгоревшая по краям сутана хранителя печей.", "Charred-hem cassock of the kiln keepers.", "#C88258", "#F6DFCE", "#ECE0D8", "#9E7E68", "#483428", "none",
	{ head = "None", cloak = "Standard", back = "None", wpn = "Standard", dashStyle = "Ash", auraType = "None" })
addSkin("skin_soren_cobaltflame", "hero_soren", "Rare", "Синее Пламя", "Bluefire Deacon", "Капюшон дьякона и холодное сапфировое пламя кадила.", "Deacon hood and cold sapphire flame of the censer.", "#4CA8FF", "#D8EEFF", "#EAF4FF", "#88A8CC", "#2C4264", "arcane_dust",
	{ head = "Hood", cloak = "Standard", back = "None", wpn = "Blazing", dashStyle = "FrostShards", auraType = "SubtleMotes", wpnCore = "#D8EEFF", wpnBloom = "#4CA8FF" })
addSkin("skin_soren_crimsonpyre", "hero_soren", "Epic", "Багровый Костёр", "Crimson Pyre", "Развевающийся алый шарф и вихрь тлеющих углей при рывке.", "Flowing scarlet scarf and swirling cinder sparks on dash.", "#FF4858", "#FFD4DA", "#FAE6E8", "#B67680", "#52222A", "ember_sparks",
	{ head = "Hood", cloak = "LongScarf", back = "None", wpn = "Blazing", dashStyle = "GoldenEmbers", auraType = "SubtleMotes", wpnCore = "#FFD4DA", wpnBloom = "#FF4858" })
addSkin("skin_soren_sunforge", "hero_soren", "Mythic", "Солнечное Горнило", "Sunforge Prelate", "Раскалённый нимб горнила, многослойная риза и золотое пламя.", "Molten sunforge halo, layered prelate robe, and golden blaze.", "#FFB838", "#FFF4B8", "#FFF6E0", "#CEA464", "#583A1A", "forge_sparks",
	{ head = "HaloEclipse", cloak = "LayeredRobe", back = "SunHalo", wpn = "Blazing", dashStyle = "GoldenEmbers", auraType = "CinderFlames", wpnCore = "#FFF4B8", wpnBloom = "#FFB838" })
addSkin("skin_soren_whiteash", "hero_soren", "Ascended", "Первородный Пепел", "Primeval Cinder", "Соборная дуга из пяти пылающих железных жаровен за спиной и пламя первого костра.", "Cathedral iron arc of five blazing ember chalices behind his shoulders and primeval fire.", "#FF8442", "#FFF8E4", "#FFFFFF", "#F0D6C4", "#52281A", "apotheosis_rings",
	{ head = "HaloEclipse", cloak = "WingedAsh", back = "ThroneFlames", wpn = "Blazing", dashStyle = "GoldenEmbers", auraType = "CinderFlames", wpnCore = "#FFFFFF", wpnBloom = "#FF6832" })

function SkinRegistry.Get(skinId: string?): SkinDef?
	if not skinId or skinId == "" or skinId == "default" then
		return nil
	end
	return SkinRegistry.Skins[skinId]
end

function SkinRegistry.GetVisualSpec(skinId: string?): SkinVisualSpec?
	local sk = SkinRegistry.Get(skinId)
	return if sk then sk.Visual else nil
end

function SkinRegistry.GetFeatureTags(skinDef: SkinDef?, lang: string): { string }
	local isRU = (lang == "RU")
	if not skinDef then
		return {
			if isRU then "◆ Классический силуэт" else "◆ Classic Silhouette",
			if isRU then "◆ 0% боевых бонусов" else "◆ 100% Cosmetic",
		}
	end
	local v = skinDef.Visual
	local tags: { string } = {}
	if v.SilhouettePreset.Headgear ~= "None" or v.SilhouettePreset.CloakStyle ~= "Standard" then
		table.insert(tags, if isRU then "◆ Уникальный силуэт" else "◆ Unique Silhouette")
	else
		table.insert(tags, if isRU then "◆ Готическая палитра" else "◆ Gothic Palette")
		table.insert(tags, if isRU then "◆ Орнамент плаща и рукояти" else "◆ Cloak & Hilt Trim")
	end
	if v.SilhouettePreset.BackAccessory ~= "None" then
		table.insert(tags, if isRU then "◆ Спинной аксессуар" else "◆ Back Accessory")
	end
	if skinDef.Rarity == "Epic" or skinDef.Rarity == "Mythic" or skinDef.Rarity == "Ascended" then
		table.insert(tags, if isRU then "◆ Особый рывок" else "◆ Custom Dash VFX")
	end
	if v.AuraVFX.Type ~= "None" then
		local auraLabel = if v.AuraVFX.Type == "EclipseCorona" then (if isRU then "◆ Аура Затмения" else "◆ Eclipse Aura")
			elseif v.AuraVFX.Type == "CinderFlames" then (if isRU then "◆ Аура Пепла" else "◆ Cinder Aura")
			elseif v.AuraVFX.Type == "BloodMist" then (if isRU then "◆ Алый туман" else "◆ Blood Mist")
			elseif v.AuraVFX.Type == "StormArcs" then (if isRU then "◆ Молнии Затмения" else "◆ Storm Arcs")
			elseif v.AuraVFX.Type == "RunicRing" then (if isRU then "◆ Руническая аура" else "◆ Runic Aura")
			else (if isRU then "◆ Свечение облика" else "◆ Skin Glow")
		table.insert(tags, auraLabel)
	end
	if v.WeaponVFXTint.Enabled then
		table.insert(tags, if isRU then "◆ VFX оружия" else "◆ Weapon VFX")
	end
	return tags
end

function SkinRegistry.GetForHero(heroId: string): { SkinDef }
	return SkinRegistry.ByHero[heroId] or {}
end

function SkinRegistry.GetByRarity(rarity: SkinRarity): { SkinDef }
	return SkinRegistry.ByRarity[rarity] or {}
end

function SkinRegistry.CountUnlockedForHero(heroId: string, unlockedMap: { [string]: boolean }?): (number, number)
	local list = SkinRegistry.GetForHero(heroId)
	local owned = 0
	if unlockedMap then
		for _, sk in ipairs(list) do
			if unlockedMap[sk.Id] then
				owned += 1
			end
		end
	end
	return owned, #list
end

return SkinRegistry