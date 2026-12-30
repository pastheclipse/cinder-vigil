--!strict
-- AsciiConfig: централизованные настройки микро-ASCII рендерера

export type MaterialProfile = {
	Name: string,
	Ramp: string,
}

export type ConfigType = {
	GridCols: number,
	GridRows: number,
	GlyphWidth: number,
	GlyphHeight: number,
	SpacingX: number,
	SpacingY: number,
	BackgroundColor: Color3,
	AmbientColor: Color3,
	AmbientIntensity: number,
	Contrast: number,
	Gamma: number,
	GlowThreshold: number,
	GlowStrength: number,
	EdgeHighlightStrength: number,
	EntityHalo: boolean,
	BaseRamp: string,
	Materials: { [number]: MaterialProfile },
	ZoomMin: number,
	ZoomMax: number,
	ZoomStep: number,
	ZoomSmoothness: number,
	ZoomPresets: { number },
}

local AsciiConfig: ConfigType = {
	GridCols = 180,
	GridRows = 100,

	GlyphWidth = 4,
	GlyphHeight = 6,
	SpacingX = 1,
	SpacingY = 1,

	BackgroundColor = Color3.fromRGB(6, 7, 10), -- #06070A
	AmbientColor = Color3.fromRGB(28, 34, 44),
	AmbientIntensity = 0.24,

	Contrast = 1.28,
	Gamma = 0.92,
	GlowThreshold = 0.62,
	GlowStrength = 0.34,
	EdgeHighlightStrength = 0.26,
	EntityHalo = true,

	BaseRamp = " .',-:;~=+*x%#@",

	Materials = {
		[1] = { Name = "Default", Ramp = " .',-:;~=+*x%#@" },
		[2] = { Name = "Smooth", Ramp = " .,:;_-=+*%#" },
		[3] = { Name = "Textured", Ramp = " .,'`/\\|v^i+*#" },
		[4] = { Name = "Metal", Ramp = " .-:|=+#[]@" },
		[5] = { Name = "Accent", Ramp = " .:+*xX%#@" },
	},

	ZoomMin = 1.0,
	ZoomMax = 4.0,
	ZoomStep = 0.25,
	ZoomSmoothness = 10.0,
	ZoomPresets = { 1.0, 1.75, 2.75, 4.0 },
}

return AsciiConfig
