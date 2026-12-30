--!strict
-- BiomePalettes.luau
-- 60-FPS Graphics-Level-Independent "How It's Going" Palettes for all 4 European Dark-Gothic Biomes.

local BiomePalettes = {}

BiomePalettes.EnableEditableImageApi = false

export type BiomePalette = {
	id: string,
	soilBase: Color3, soilHex: string,
	ambient: Color3, outdoorAmbient: Color3, lightingBrightness: number, fogColor: Color3,
	ccTint: Color3, ccContrast: number, ccSaturation: number,
	bloomIntensity: number, bloomThreshold: number, bloomSize: number,
	heroTorchColor: Color3, heroTorchBrightness: number, heroTorchRange: number,
	grassRamp: { string }, tallGrassRamp: { string }, dirtRamp: { string }, stoneRamp: { string }, stoneBorderHex: string,
	courtyardRamp: { string }, carpetRamp: { string }?, carpetTrimHex: string?, circuitRamp: { string }?, fissureRamp: { string }?,
	waterDeepHex: string, waterRamp: { string }, waterGlintHex: string, moonReflectHex: string, bankRamp: { string }, reedRamp: { string }, shadowTintHex: string,
	treeRamp: { string }, cypressRamp: { string }, trunkRamp: { string }, roofDarkHex: string, roofMidHex: string, roofHatchHex: string,
	masonryRamp: { string }, statueRamp: { string }, woodRamp: { string }, cliffRamp: { string }, waterfallRamp: { string }, waterfallGlyphs: { string },
	brazierCoreHex: string, brazierHaloHex: string, brazierWarmGroundHex: string, brazierLightColor: Color3, brazierLightRange: number, brazierLightBrightness: number,
	windowGlowHex: string, windowLightColor: Color3, beaconEmissiveHex: string,
	sporePrimary: Color3, sporeSecondary: Color3, emberPrimary: Color3, emberSecondary: Color3, sporeRate: number, emberRate: number,
}

local PALETTES: { [string]: BiomePalette } = {
	forest = {
		id = "forest", soilBase = Color3.fromRGB(21, 37, 34), soilHex = "#152522",
		ambient = Color3.fromRGB(52, 66, 84), outdoorAmbient = Color3.fromRGB(82, 106, 134), lightingBrightness = 1.65, fogColor = Color3.fromRGB(36, 52, 74),
		ccTint = Color3.fromRGB(238, 246, 255), ccContrast = 0.14, ccSaturation = 0.08, bloomIntensity = 0.36, bloomThreshold = 1.38, bloomSize = 16,
		heroTorchColor = Color3.fromRGB(232, 238, 250), heroTorchBrightness = 1.85, heroTorchRange = 22,
		grassRamp = { "#162B24", "#1F3B30", "#294A39", "#3A6048", "#4C7557", "#6E9C7B" },
		tallGrassRamp = { "#1F3B30", "#2E5641", "#447254", "#649672" },
		dirtRamp = { "#28241F", "#3A332B", "#4D4438", "#65594A" },
		stoneRamp = { "#3B4350", "#4A5463", "#5A6577", "#8EA0B8" }, stoneBorderHex = "#222A34",
		courtyardRamp = { "#343D4B", "#465162", "#5A667A", "#8698B2" },
		carpetRamp = nil, carpetTrimHex = nil, circuitRamp = nil, fissureRamp = nil,
		waterDeepHex = "#0E1A2B", waterRamp = { "#13233A", "#182C47", "#244368", "#3B6491" }, waterGlintHex = "#7EB2D9", moonReflectHex = "#C4E3FA",
		bankRamp = { "#25352C", "#384E3E", "#526D56" }, reedRamp = { "#566C48", "#74905E", "#99B57D" }, shadowTintHex = "#111E1D",
		treeRamp = { "#1B3B31", "#285546", "#39725E", "#52947D", "#78BEA6" }, cypressRamp = { "#183326", "#244B37", "#34664A", "#4A8460", "#6AA87B" },
		trunkRamp = { "#362B24", "#4F3F34", "#6D594B" }, roofDarkHex = "#202A38", roofMidHex = "#344256", roofHatchHex = "#E4F0FA",
		masonryRamp = { "#384354", "#505F75", "#6E809A", "#96AAC4" }, statueRamp = { "#3E4A5A", "#59687C", "#7A8CA4", "#A0B4CE", "#D2E2F4" },
		woodRamp = { "#443023", "#624634", "#846048", "#AA7E5F" }, cliffRamp = { "#293342", "#3D4B5E", "#566880", "#768AA6", "#9EB4D0" },
		waterfallRamp = { "#48749E", "#76A6D2", "#AED6F6", "#EAF6FF" }, waterfallGlyphs = { "@", "&", "%", "Q", "|", "8", ":", "." },
		brazierCoreHex = "#FFF2BA", brazierHaloHex = "#FF9832", brazierWarmGroundHex = "#E89840",
		brazierLightColor = Color3.fromRGB(255, 168, 72), brazierLightRange = 26, brazierLightBrightness = 2.6,
		windowGlowHex = "#F0BA68", windowLightColor = Color3.fromRGB(255, 190, 102), beaconEmissiveHex = "#FFE28A",
		sporePrimary = Color3.fromRGB(134, 214, 255), sporeSecondary = Color3.fromRGB(216, 244, 255),
		emberPrimary = Color3.fromRGB(255, 148, 72), emberSecondary = Color3.fromRGB(255, 216, 134), sporeRate = 4.6, emberRate = 2.8,
	},
	library = {
		id = "library", soilBase = Color3.fromRGB(34, 37, 46), soilHex = "#22252E",
		ambient = Color3.fromRGB(62, 66, 82), outdoorAmbient = Color3.fromRGB(92, 104, 128), lightingBrightness = 1.68, fogColor = Color3.fromRGB(42, 46, 62),
		ccTint = Color3.fromRGB(248, 244, 238), ccContrast = 0.14, ccSaturation = 0.09, bloomIntensity = 0.36, bloomThreshold = 1.38, bloomSize = 16,
		heroTorchColor = Color3.fromRGB(255, 214, 152), heroTorchBrightness = 1.90, heroTorchRange = 23,
		grassRamp = { "#22252E", "#2C303B", "#363B48", "#424858", "#50576A", "#646D82" },
		tallGrassRamp = { "#322D40", "#463F58", "#5E5574", "#7C7196" },
		dirtRamp = { "#362926", "#4B3A35", "#634D46", "#7E645B" },
		stoneRamp = { "#2B2F3A", "#3D4250", "#535A6C", "#7C869E" }, stoneBorderHex = "#1B1E26",
		courtyardRamp = { "#282C36", "#383D4A", "#4D5364", "#727B92" },
		carpetRamp = { "#4D1E28", "#602632", "#752E3C", "#993D4E" }, carpetTrimHex = "#FFB866", circuitRamp = nil, fissureRamp = nil,
		waterDeepHex = "#161B2E", waterRamp = { "#1E2640", "#2B385C", "#425586", "#667FB8" }, waterGlintHex = "#A2BAEC", moonReflectHex = "#D8E4FF",
		bankRamp = { "#38323D", "#4E4654", "#6A6072" }, reedRamp = { "#826C4E", "#A68C64", "#CCA87A" }, shadowTintHex = "#1B1E26",
		treeRamp = { "#3A2921", "#543B2F", "#725240", "#966E56", "#BE8E70" }, cypressRamp = { "#352623", "#4D3832", "#6A4E44", "#8C685A", "#B28674" },
		trunkRamp = { "#34261E", "#4E392C", "#6C503E" }, roofDarkHex = "#24222D", roofMidHex = "#3C384A", roofHatchHex = "#F4E8D6",
		masonryRamp = { "#3B3948", "#545166", "#726E88", "#9A96B2" }, statueRamp = { "#4A4458", "#68607A", "#8C82A0", "#B4A8C8", "#DDD4EC" },
		woodRamp = { "#483024", "#684634", "#8C6048", "#B47E60" }, cliffRamp = { "#2F2B38", "#454052", "#605A72", "#807A96", "#A6A0BE" },
		waterfallRamp = { "#5A6C98", "#869AC6", "#BACEF0", "#EAF2FF" }, waterfallGlyphs = { "|", ":", ";", "I", "!", ".", "~", ":" },
		brazierCoreHex = "#FFF4C8", brazierHaloHex = "#FFB866", brazierWarmGroundHex = "#F0A854",
		brazierLightColor = Color3.fromRGB(255, 184, 102), brazierLightRange = 26, brazierLightBrightness = 2.6,
		windowGlowHex = "#FFB866", windowLightColor = Color3.fromRGB(255, 194, 114), beaconEmissiveHex = "#FFE8A8",
		sporePrimary = Color3.fromRGB(255, 220, 156), sporeSecondary = Color3.fromRGB(255, 244, 214),
		emberPrimary = Color3.fromRGB(255, 184, 102), emberSecondary = Color3.fromRGB(255, 230, 162), sporeRate = 4.4, emberRate = 2.6,
	},
	stage_03 = {
		id = "stage_03", soilBase = Color3.fromRGB(32, 39, 48), soilHex = "#202730",
		ambient = Color3.fromRGB(50, 68, 86), outdoorAmbient = Color3.fromRGB(80, 110, 136), lightingBrightness = 1.65, fogColor = Color3.fromRGB(34, 58, 72),
		ccTint = Color3.fromRGB(232, 248, 255), ccContrast = 0.14, ccSaturation = 0.09, bloomIntensity = 0.36, bloomThreshold = 1.38, bloomSize = 16,
		heroTorchColor = Color3.fromRGB(194, 238, 250), heroTorchBrightness = 1.90, heroTorchRange = 22,
		grassRamp = { "#202730", "#2A333F", "#35404E", "#45505E", "#586678", "#708298" },
		tallGrassRamp = { "#28404A", "#395B68", "#4C798A", "#689DB0" },
		dirtRamp = { "#242C36", "#333E4C", "#455264", "#5B6B80" },
		stoneRamp = { "#2B3440", "#3B4654", "#45505E", "#75889E" }, stoneBorderHex = "#181E26",
		courtyardRamp = { "#252D38", "#35404E", "#45505E", "#6B7E94" },
		carpetRamp = nil, carpetTrimHex = nil, circuitRamp = nil, fissureRamp = { "#2E6A7C", "#4C9DB0", "#76CCE0", "#C8F4FF" },
		waterDeepHex = "#0E1C2A", waterRamp = { "#14293D", "#1E3C56", "#316282", "#4C9DB0" }, waterGlintHex = "#7ACCE0", moonReflectHex = "#D2F4FF",
		bankRamp = { "#2B3A48", "#3E5264", "#567086" }, reedRamp = { "#427078", "#5E98A0", "#86C2CA" }, shadowTintHex = "#181E26",
		treeRamp = { "#243646", "#354E64", "#4A6C88", "#668EAE", "#8CB6D6" }, cypressRamp = { "#203342", "#304A5E", "#44667E", "#5E86A2", "#82ACC8" },
		trunkRamp = { "#2B3644", "#405064", "#5A6E86" }, roofDarkHex = "#1D2634", roofMidHex = "#303E52", roofHatchHex = "#DCECF8",
		masonryRamp = { "#323E4E", "#48586E", "#647892", "#8AA0BC" }, statueRamp = { "#3C4B5E", "#566A82", "#768EA8", "#9EB4CE", "#D0E0F2" },
		woodRamp = { "#333A48", "#4B5466", "#667288", "#8896AE" }, cliffRamp = { "#252F3E", "#38465A", "#50647E", "#6E86A4", "#94AECC" },
		waterfallRamp = { "#367E96", "#56B2CA", "#94DEEE", "#E6FAFF" }, waterfallGlyphs = { "|", ":", "~", "·", "/", "\\", "#", "%" },
		brazierCoreHex = "#E8FAFF", brazierHaloHex = "#4C9DB0", brazierWarmGroundHex = "#5BB8CE",
		brazierLightColor = Color3.fromRGB(98, 206, 232), brazierLightRange = 26, brazierLightBrightness = 2.6,
		windowGlowHex = "#76CCE0", windowLightColor = Color3.fromRGB(118, 214, 238), beaconEmissiveHex = "#B4EEFF",
		sporePrimary = Color3.fromRGB(118, 218, 238), sporeSecondary = Color3.fromRGB(210, 246, 255),
		emberPrimary = Color3.fromRGB(124, 216, 236), emberSecondary = Color3.fromRGB(212, 244, 255), sporeRate = 4.6, emberRate = 2.4,
	},
	chapel = {
		id = "chapel", soilBase = Color3.fromRGB(30, 27, 32), soilHex = "#1E1B20",
		ambient = Color3.fromRGB(64, 62, 74), outdoorAmbient = Color3.fromRGB(96, 94, 114), lightingBrightness = 1.65, fogColor = Color3.fromRGB(48, 42, 52),
		ccTint = Color3.fromRGB(250, 242, 240), ccContrast = 0.14, ccSaturation = 0.10, bloomIntensity = 0.36, bloomThreshold = 1.38, bloomSize = 16,
		heroTorchColor = Color3.fromRGB(252, 224, 198), heroTorchBrightness = 1.92, heroTorchRange = 23,
		grassRamp = { "#1E1B20", "#2A252D", "#36303A", "#463E4B", "#5A5060", "#766A7D" },
		tallGrassRamp = { "#342C3A", "#4B3F52", "#665670", "#867492" },
		dirtRamp = { "#35282E", "#4B3940", "#634C54", "#80646E" },
		stoneRamp = { "#2C2730", "#3E3740", "#554D5A", "#8A8496" }, stoneBorderHex = "#18151B",
		courtyardRamp = { "#28232C", "#39323C", "#4E4654", "#7E788A" },
		carpetRamp = nil, carpetTrimHex = nil, circuitRamp = nil, fissureRamp = { "#B83B24", "#FF6B35", "#FFA048", "#FFD166" },
		waterDeepHex = "#26161B", waterRamp = { "#421B1F", "#6E2822", "#B84226", "#FF6B35" }, waterGlintHex = "#FFA852", moonReflectHex = "#FFD166",
		bankRamp = { "#3E3036", "#58444C", "#765E68" }, reedRamp = { "#6C5C68", "#907C8C", "#B4A2B2" }, shadowTintHex = "#18151B",
		treeRamp = { "#302A36", "#463E4E", "#62586E", "#847892", "#A8B2C1" }, cypressRamp = { "#2B2532", "#40384A", "#5A4E66", "#7A6B88", "#A094AE" },
		trunkRamp = { "#2E2732", "#463C4C", "#62566A" }, roofDarkHex = "#231F2A", roofMidHex = "#3C3546", roofHatchHex = "#E8EEF6",
		masonryRamp = { "#3C3644", "#564E60", "#766C84", "#A098AE" }, statueRamp = { "#484052", "#665C74", "#8A7E9A", "#B2A8C2", "#DCE2EC" },
		woodRamp = { "#402C32", "#5E4048", "#805862", "#A67682" }, cliffRamp = { "#2C2734", "#443C4E", "#60556E", "#827694", "#A8B2C1" },
		waterfallRamp = { "#A83B24", "#EE6432", "#FF9C4E", "#FFD166" }, waterfallGlyphs = { "#", "%", "*", "+", ":", ".", "~", "^" },
		brazierCoreHex = "#FFEFA8", brazierHaloHex = "#FF6B35", brazierWarmGroundHex = "#F46E38",
		brazierLightColor = Color3.fromRGB(255, 118, 62), brazierLightRange = 26, brazierLightBrightness = 2.8,
		windowGlowHex = "#FF7E46", windowLightColor = Color3.fromRGB(255, 128, 72), beaconEmissiveHex = "#FFD166",
		sporePrimary = Color3.fromRGB(168, 178, 193), sporeSecondary = Color3.fromRGB(230, 236, 246),
		emberPrimary = Color3.fromRGB(255, 107, 53), emberSecondary = Color3.fromRGB(255, 209, 102), sporeRate = 4.0, emberRate = 3.8,
	},
}

local STAGE_ALIASES: { [string]: string } = {
	stage_01 = "forest", stage_02 = "library", stage_03 = "stage_03", stage_04 = "chapel", mainframe = "stage_03",
}

function BiomePalettes.get(stageId: string?): BiomePalette
	if stageId then
		local mapped = STAGE_ALIASES[stageId] or stageId
		if PALETTES[mapped] then return PALETTES[mapped] end
	end
	return PALETTES.forest
end

function BiomePalettes.getAllIds(): { string }
	return { "stage_01", "stage_02", "stage_03", "stage_04" }
end

return BiomePalettes