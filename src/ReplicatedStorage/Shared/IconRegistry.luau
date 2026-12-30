--!strict
-- IconRegistry.luau
-- Centralized zero-emoji, zero-text-placeholder icon system for Cinder Vigil · ASCII Survivors.
-- 1) Supports 1-line rbxassetid:// overrides (or spritesheet UV rects) in IconRegistry.CustomAssets.
-- 2) Built-in uniform 16x16 dark-fantasy monochrome pixel-vector icon roster (67+ icons):
--    - Auto-packs into a single shared 288x288 Pixelated EditableImage atlas (ImageLabel + ImageColor3)
--      when AssetService:CreateEditableImage + WritePixelsBuffer are active.
--    - Gracefully falls back to merged crisp horizontal pixel-bar Frames (ZERO emojis, ZERO TextLabels)
--      if EditableImage Security API is not yet enabled, so every screen is razor-sharp immediately.

local AssetService = game:GetService("AssetService")

local IconRegistry = {}

export type CustomAssetSpec = string | {
	assetId: string,
	rectOffset: Vector2?,
	rectSize: Vector2?,
}

-- Plug final uploaded Roblox Decal/Image asset IDs here (1 line per icon or shared spritesheet!)
IconRegistry.CustomAssets = {} :: { [string]: CustomAssetSpec }

-- ============================================================================
-- UNIFORM 16x16 PIXEL-VECTOR BITMAPS (Monochrome #FFFFFF, transparent bg)
-- ============================================================================
local BITMAPS: { [string]: { string } } = {
	-- HUD & SYSTEM ICONS
	health = {
		"................",
		"................",
		"..####....####..",
		".######..######.",
		".##############.",
		".##############.",
		".##############.",
		"..############..",
		"...##########...",
		"....########....",
		".....######.....",
		"......####......",
		".......##.......",
		"................",
		"................",
		"................",
	},
	xp = {
		".......##.......",
		"......####......",
		".....##..##.....",
		"....##.##.##....",
		"...##.####.##...",
		"..##.######.##..",
		".##..######..##.",
		"##....####....##",
		"##....####....##",
		".##..######..##.",
		"..##.######.##..",
		"...##.####.##...",
		"....##.##.##....",
		".....##..##.....",
		"......####......",
		".......##.......",
	},
	wave = {
		"................",
		"................",
		"...###....###...",
		"..#####..#####..",
		".##...####...##.",
		"##.....##.....##",
		"................",
		"...###....###...",
		"..#####..#####..",
		".##...####...##.",
		"##.....##.....##",
		"................",
		"...###....###...",
		"..#####..#####..",
		".##...####...##.",
		"................",
	},
	timer = {
		"..############..",
		"..############..",
		"...##......##...",
		"...##.####.##...",
		"....##.##.##....",
		".....##..##.....",
		"......####......",
		".......##.......",
		"......####......",
		".....##..##.....",
		"....##.##.##....",
		"...##.####.##...",
		"...##.####.##...",
		"...##########...",
		"..############..",
		"..############..",
	},
	gold = {
		".....######.....",
		"...##########...",
		"..###......###..",
		".##...####...##.",
		".##..##..##..##.",
		"##..##....##..##",
		"##..##........##",
		"##..##...###..##",
		"##..##....##..##",
		"##..##....##..##",
		".##..##..##..##.",
		".##...####...##.",
		"..###......###..",
		"...##########...",
		".....######.....",
		"................",
	},
	crystal = {
		".......##.......",
		"......####......",
		".....######.....",
		"....###..###....",
		"...###....###...",
		"..###..##..###..",
		".###..####..###.",
		".###..####..###.",
		"..###..##..###..",
		"...###....###...",
		"....###..###....",
		".....######.....",
		"......####......",
		".......##.......",
		"................",
		"................",
	},
	kills = {
		"....########....",
		"..############..",
		".##############.",
		".##############.",
		".##############.",
		".###..####..###.",
		".##...####...##.",
		".###..####..###.",
		"..#####..#####..",
		"...####..####...",
		"...##########...",
		"....##.##.##....",
		"....##.##.##....",
		"....########....",
		"................",
		"................",
	},
	beacon = {
		".......##.......",
		"......####......",
		".....######.....",
		"....###..###....",
		"...##########...",
		"....##.##.##....",
		"....##.##.##....",
		"....##.##.##....",
		"....##.##.##....",
		"...##########...",
		"....########....",
		".....######.....",
		"....########....",
		"...##########...",
		"..############..",
		"................",
	},
	dash = {
		"................",
		".........##.....",
		"..........##....",
		"....###....##...",
		".....###....##..",
		"..............##",
		".###############",
		".###############",
		"..............##",
		".....###....##..",
		"....###....##...",
		"..........##....",
		".........##.....",
		"................",
		"................",
		"................",
	},
	jump = {
		".......##.......",
		"......####......",
		".....######.....",
		"....###..###....",
		"...##..##..##...",
		".......##.......",
		".......##.......",
		".......##.......",
		".......##.......",
		".......##.......",
		"....##....##....",
		"...###....###...",
		"..############..",
		"..############..",
		"................",
		"................",
	},
	atlas = {
		"................",
		".#####....#####.",
		"#######..#######",
		"##...######...##",
		"##.##..##..##.##",
		"##.....##.....##",
		"##.###.##.###.##",
		"##.....##.....##",
		"##.##..##..##.##",
		"##.....##.....##",
		"##.###.##.###.##",
		"##.....##.....##",
		"#######..#######",
		".#####....#####.",
		"................",
		"................",
	},
	charter = {
		"...##########...",
		"..############..",
		"..##........##..",
		"..##.######.##..",
		"..##........##..",
		"..##.######.##..",
		"..##........##..",
		"..##.####...##..",
		"..##........##..",
		"..##.######.##..",
		"..##........##..",
		"..##........##..",
		".#############..",
		".############...",
		"..##########....",
		"................",
	},
	altar = {
		".......##.......",
		"......####......",
		".....######.....",
		"......####......",
		".......##.......",
		"..############..",
		"..############..",
		"....########....",
		".....######.....",
		".....######.....",
		"....########....",
		"...##########...",
		"..############..",
		".##############.",
		"................",
		"................",
	},
	settings = {
		"......####......",
		"......####......",
		"..###.####.###..",
		"..############..",
		"...##########...",
		".#####....#####.",
		"#####......#####",
		"####........####",
		"####........####",
		"#####......#####",
		".#####....#####.",
		"...##########...",
		"..############..",
		"..###.####.###..",
		"......####......",
		"......####......",
	},
	sound_on = {
		"................",
		"......##....##..",
		".....###.....##.",
		"....####..##..##",
		".#######...##.##",
		".#######...##.##",
		".#######...##.##",
		".#######...##.##",
		".#######...##.##",
		".#######...##.##",
		"....####..##..##",
		".....###.....##.",
		"......##....##..",
		"................",
		"................",
		"................",
	},
	sound_off = {
		"................",
		"......##........",
		".....###........",
		"....####.##...##",
		".#######..##.##.",
		".#######...###..",
		".#######....#...",
		".#######...###..",
		".#######..##.##.",
		".#######.##...##",
		"....####........",
		".....###........",
		"......##........",
		"................",
		"................",
		"................",
	},
	pause = {
		"................",
		"................",
		"...###....###...",
		"...###....###...",
		"...###....###...",
		"...###....###...",
		"...###....###...",
		"...###....###...",
		"...###....###...",
		"...###....###...",
		"...###....###...",
		"...###....###...",
		"...###....###...",
		"................",
		"................",
		"................",
	},
	lock = {
		".....######.....",
		"....########....",
		"...###....###...",
		"...##......##...",
		"...##......##...",
		"..############..",
		".##############.",
		".##############.",
		".######..######.",
		".######..######.",
		".#######.######.",
		".######..######.",
		".##############.",
		"..############..",
		"................",
		"................",
	},
	check = {
		"................",
		"................",
		".............##.",
		"............###.",
		"...........###..",
		"..........###...",
		"..##.....###....",
		".###....###.....",
		"..###..###......",
		"...######.......",
		"....####........",
		".....##.........",
		"................",
		"................",
		"................",
		"................",
	},
	compass = {
		".....######.....",
		"...###....###...",
		"..##........##..",
		".##......###.##.",
		".##.....####.##.",
		"##.....###....##",
		"##....###.##..##",
		"##....##..##..##",
		"##...###......##",
		"##..###.......##",
		".##.####.....##.",
		".##.###......##.",
		"..##........##..",
		"...###....###...",
		".....######.....",
		"................",
	},
	interact = {
		".......##.......",
		"......####......",
		".....######.....",
		"....###..###....",
		"...###....###...",
		"..###..##..###..",
		".###..####..###.",
		"###...####...###",
		".###..####..###.",
		"..###..##..###..",
		"...###....###...",
		"....###..###....",
		".....######.....",
		"......####......",
		".......##.......",
		"................",
	},
	slash = {
		".............###",
		"............####",
		"...........####.",
		"..........####..",
		".........####...",
		"........####....",
		".......####.....",
		"......####......",
		"..##.####.......",
		"...#####........",
		"....###.........",
		"...#####........",
		"..###..##.......",
		".###............",
		"###.............",
		"................",
	},

	-- ACTION BUTTON ICONS (Zero OS emojis!)
	reroll = {
		".....######.....",
		"...##########...",
		"..###......###..",
		".##.........###.",
		".##.........###.",
		"##.........#####",
		"##..............",
		"................",
		"..............##",
		"#####.........##",
		".###.........##.",
		".###.........##.",
		"..###......###..",
		"...##########...",
		".....######.....",
		"................",
	},
	skip = {
		"................",
		"................",
		"..##......##....",
		"..###.....###...",
		"..####....####..",
		"..#####...#####.",
		"..######..######",
		"..######..######",
		"..#####...#####.",
		"..####....####..",
		"..###.....###...",
		"..##......##....",
		"................",
		"................",
		"................",
		"................",
	},
	banish = {
		"................",
		"..##........##..",
		".####......####.",
		"..####....####..",
		"...####..####...",
		"....########....",
		".....######.....",
		"......####......",
		".....######.....",
		"....########....",
		"...####..####...",
		"..####....####..",
		".####......####.",
		"..##........##..",
		"................",
		"................",
	},
	revive = {
		"......####......",
		"......####......",
		"......####......",
		"......####......",
		"..############..",
		"..############..",
		"..############..",
		"......####......",
		"......####......",
		"......####......",
		"......####......",
		".....######.....",
		"....########....",
		"......####......",
		"................",
		"................",
	},
	emergency_gift = {
		"....###..###....",
		"...##..##..##...",
		"....########....",
		".##############.",
		".##############.",
		".######..######.",
		"..#####..#####..",
		"..############..",
		"..#####..#####..",
		"..#####..#####..",
		"..#####..#####..",
		"..#####..#####..",
		"..############..",
		"..############..",
		"................",
		"................",
	},
	home = {
		".......##.......",
		"......####......",
		".....######.....",
		"....########....",
		"...##########...",
		"..############..",
		".##############.",
		"...###....###...",
		"...###....###...",
		"...###.##.###...",
		"...###.##.###...",
		"...###.##.###...",
		"...###.##.###...",
		"..############..",
		"................",
		"................",
	},
	star_evo = {
		".......##.......",
		".......##.......",
		"......####......",
		".....######.....",
		".##############.",
		"..############..",
		"...##########...",
		"....########....",
		"....########....",
		"...####..####...",
		"..###......###..",
		".##..........##.",
		"................",
		"................",
		"................",
		"................",
	},

	-- 8 BASE WEAPONS
	whip = {
		".....######.....",
		"...###....###...",
		"..##........##..",
		".##..........##.",
		".##....####..##.",
		"..##..##..##.##.",
		"...####....###..",
		"..........###...",
		".........###....",
		".......####.....",
		".....####.......",
		"....####........",
		"...###..........",
		"..###...........",
		".###............",
		"................",
	},
	wand = {
		"...........##...",
		".........#.###..",
		"..........#####.",
		".........###.##.",
		"........###..#..",
		".......###......",
		"......###.......",
		".....###........",
		"....###.........",
		"...###..........",
		"..###...........",
		".###............",
		"###.............",
		"##..............",
		"................",
		"................",
	},
	garlic = {
		".......##.......",
		"......####......",
		"......####......",
		".....######.....",
		"....########....",
		"...###.##.###...",
		"..###..##..###..",
		".###...##...###.",
		".###...##...###.",
		".###...##...###.",
		"..###..##..###..",
		"...##########...",
		"....########....",
		".....######.....",
		"................",
		"................",
	},
	bible = {
		"..############..",
		"..#############.",
		"..##........###.",
		"..##...##...###.",
		"..##...##...###.",
		"..##.######.###.",
		"..##...##...###.",
		"..##...##...###.",
		"..##...##...###.",
		"..##........###.",
		"..##........###.",
		"..#############.",
		"..############..",
		"...###########..",
		"................",
		"................",
	},
	knife = {
		".............##.",
		"............###.",
		"...........####.",
		"..........####..",
		".........####...",
		"........####....",
		".......####.....",
		"......####......",
		".....####.......",
		"...#.###........",
		"....###.........",
		"...####.........",
		"..###.#.........",
		".###............",
		"###.............",
		"................",
	},
	lightning = {
		"........#####...",
		".......#####....",
		"......#####.....",
		".....#####......",
		"....#####.......",
		"...###########..",
		"...##########...",
		"........####....",
		".......####.....",
		"......####......",
		".....####.......",
		"....####........",
		"...####.........",
		"..###...........",
		"..##............",
		"................",
	},
	water = {
		".......##.......",
		"......####......",
		"......####......",
		".....######.....",
		"....########....",
		"...##########...",
		"..####....####..",
		"..###......###..",
		".###..####..###.",
		".###..####..###.",
		".####......####.",
		"..############..",
		"...##########...",
		".....######.....",
		"................",
		"................",
	},
	cross = {
		"......####......",
		".....######.....",
		"......####......",
		"......####......",
		"..############..",
		".##############.",
		"..############..",
		"......####......",
		"......####......",
		"......####......",
		"......####......",
		"......####......",
		".....######.....",
		"......####......",
		"................",
		"................",
	},

	-- 8 EVOLUTIONS
	bloody_stream = {
		"............###.",
		"..........#####.",
		".........#####..",
		"....##..#####...",
		"...###.#####....",
		"....#######.....",
		"...#######......",
		"..######.##.....",
		".#####...###....",
		"#####...........",
		"####............",
		".###............",
		"..####..........",
		".###.##.........",
		"###.............",
		"................",
	},
	holy_compiler = {
		".......##.......",
		"..#....##....#..",
		"...##.####.##...",
		"....########....",
		"...###....###...",
		"#####..##..#####",
		"...###.##.###...",
		"....########....",
		"...##.####.##...",
		"..#...####...#..",
		"......####......",
		".....######.....",
		"......####......",
		".......##.......",
		"................",
		"................",
	},
	soul_eater = {
		"....########....",
		"..###......###..",
		".##...####...##.",
		"##..########..##",
		"##.###....###.##",
		"##.##..##..##.##",
		"##.##.####.##.##",
		"##.##.####.##.##",
		"##.##..##..##.##",
		"##.###....###.##",
		"##..########..##",
		".##...####...##.",
		"..###......###..",
		"....########....",
		"................",
		"................",
	},
	unholy_vespers = {
		".##..........##.",
		"###.########.###",
		"####........####",
		".###...##...###.",
		"..##...##...##..",
		"..##.######.##..",
		"..##...##...##..",
		"..##...##...##..",
		".###...##...###.",
		"####........####",
		"###.########.###",
		".##.########.##.",
		"................",
		"................",
		"................",
		"................",
	},
	thousand_edge = {
		".....##....##...",
		"....###...###...",
		"...###...###....",
		"..###...###...##",
		".###...###...###",
		"###...###...###.",
		"##...###...###..",
		"....###...###...",
		"...###...###....",
		"..###...###.....",
		".###...###......",
		"###...###.......",
		"##....##........",
		"................",
		"................",
		"................",
	},
	storm_loop = {
		"....########....",
		"..###..##..###..",
		".##...####...##.",
		"##...####.....##",
		"##..########..##",
		"##....#####...##",
		"##.....####...##",
		"##....####....##",
		".##..####....##.",
		"..###.##...###..",
		"....########....",
		"................",
		"................",
		"................",
		"................",
		"................",
	},
	la_borra = {
		"................",
		"....##....##....",
		"...###....###...",
		"..############..",
		".##############.",
		".###..####..###.",
		".##############.",
		"..############..",
		"...##########...",
		"..####.##.####..",
		".####..##..####.",
		"..############..",
		"...##########...",
		".....######.....",
		"................",
		"................",
	},
	heaven_sword = {
		".......##.......",
		"......####......",
		"......####......",
		".##...####...##.",
		"####..####..####",
		"#####.####.#####",
		".##############.",
		"..############..",
		"......####......",
		"....########....",
		"......####......",
		"......####......",
		"......####......",
		".....######.....",
		"......####......",
		"................",
	},

	-- 10 PASSIVES
	spinach = {
		"..........####..",
		"........######..",
		".......########.",
		"......#########.",
		".....######.###.",
		"....#####..####.",
		"...#####..####..",
		"..#####..####...",
		"..####..####....",
		"..###..####.....",
		"..###.###.......",
		"..######........",
		"..####..........",
		".###............",
		"##..............",
		"................",
	},
	empty_tome = {
		"..############..",
		".##############.",
		".###........###.",
		".###.######.###.",
		".###........###.",
		".###.######.###.",
		".###........###.",
		".###.####...###.",
		".###........###.",
		".###........###.",
		".##############.",
		".###........###.",
		".##############.",
		"..############..",
		"................",
		"................",
	},
	hollow_heart = {
		"................",
		"..####....####..",
		".######..######.",
		"###..######..###",
		"##....####....##",
		"##.....##.....##",
		"##............##",
		".##..........##.",
		"..##........##..",
		"...##......##...",
		"....##....##....",
		".....##..##.....",
		"......####......",
		".......##.......",
		"................",
		"................",
	},
	pummarola = {
		"................",
		".###..###.......",
		"#########.......",
		"#########..##.##",
		".#######..######",
		"..#####...######",
		"...###.....####.",
		"....#.......##..",
		"................",
		"......##..##....",
		".....########...",
		".....########...",
		"......######....",
		".......####.....",
		"........##......",
		"................",
	},
	spellbinder = {
		"................",
		"................",
		"................",
		"..####....####..",
		".######..######.",
		"###..######..###",
		"##....####....##",
		"##....####....##",
		"###..######..###",
		".######..######.",
		"..####....####..",
		"................",
		"................",
		"................",
		"................",
		"................",
	},
	bracer = {
		"....########....",
		"...##########...",
		"...##......##...",
		"..############..",
		"..##..####..##..",
		"..##..####..##..",
		"..############..",
		"..##........##..",
		"..##.######.##..",
		"..##........##..",
		"..############..",
		"...##########...",
		"....########....",
		"................",
		"................",
		"................",
	},
	duplicator = {
		"....##....##....",
		"...####..####...",
		"..############..",
		".####..##..####.",
		"####...##...####",
		".####..##..####.",
		"..############..",
		"...####..####...",
		"....##....##....",
		"................",
		"..####....####..",
		".######..######.",
		"..####....####..",
		"................",
		"................",
		"................",
	},
	attractorb = {
		"..###......###..",
		"..###......###..",
		"..###......###..",
		"..###......###..",
		"..###......###..",
		"..###......###..",
		"..###......###..",
		"..###......###..",
		"..###......###..",
		"..####....####..",
		"...##########...",
		"....########....",
		".....######.....",
		"................",
		"................",
		"................",
	},
	clover = {
		".....##..##.....",
		"....########....",
		".....######.....",
		"..###..##..###..",
		".#####.##.#####.",
		".##############.",
		"..###..##..###..",
		".....######.....",
		"....########....",
		".....##..##.....",
		".......##.......",
		".......##.......",
		"......###.......",
		".....###........",
		"................",
		"................",
	},
	stone_mask = {
		"....########....",
		"..############..",
		".##############.",
		".##############.",
		".###..####..###.",
		".###..####..###.",
		".##############.",
		".######..######.",
		".##############.",
		"..####....####..",
		"..############..",
		"...##########...",
		"....########....",
		".....######.....",
		"................",
		"................",
	},

	-- 6 HERO CLASS EMBLEMS (Gothic, ZERO samurai motifs!)
	hero_antonio = {
		".......##.......",
		"......####......",
		".....######.....",
		"....########....",
		"....##.##.##....",
		"....########....",
		"...##########...",
		"..############..",
		"..###.####.###..",
		"..##..####..##..",
		"..##..####..##..",
		"..##.######.##..",
		"..##.###.###.##.",
		".....###.###....",
		".....###.###....",
		"................",
	},
	hero_imelda = {
		".......##.......",
		"......####......",
		".....######.....",
		"....########....",
		"..############..",
		".....######.....",
		"....########....",
		"...###.##.###...",
		"..###.####.###..",
		"..##..####..##..",
		"..##..####..##..",
		"..############..",
		"...##########...",
		"....########....",
		"................",
		"................",
	},
	hero_pasqualina = {
		"....########....",
		"..###......###..",
		".##...####...##.",
		".##..######..##.",
		"..###.####.###..",
		".....######.....",
		"...##########...",
		"..####.##.####..",
		"..###.####.###..",
		"...##.####.##...",
		"....########....",
		"....########....",
		"...##########...",
		"...##########...",
		"................",
		"................",
	},
	hero_gennaro = {
		"..##........##..",
		"..###......###..",
		"...###....###...",
		"....###..###....",
		".....######.....",
		"......####......",
		".....######.....",
		"....###..###....",
		"...###....###...",
		"..###......###..",
		".####......####.",
		"..##........##..",
		"....########....",
		".....######.....",
		"................",
		"................",
	},
	hero_dracul = {
		".##...####...##.",
		".###.######.###.",
		".##############.",
		"..############..",
		"..###..##..###..",
		"..############..",
		".##############.",
		"###.########.###",
		"###..######..###",
		"###..######..###",
		".##..######..##.",
		".##..######..##.",
		"..#..######..#..",
		".....##..##.....",
		"................",
		"................",
	},
	hero_architect = {
		".....######.....",
		"...###....###...",
		"..##..####..##..",
		".##..######..##.",
		"##..###..###..##",
		"##..##....##..##",
		"##..##....##..##",
		"##..###..###..##",
		".##..##..##..##.",
		"..##.##..##.##..",
		"...###....###...",
		"..####....####..",
		".....######.....",
		"................",
		"................",
		"................",
	},

	-- META UPGRADES / SHOP / DIRECTOR EXTRAS
	shield = {
		"..############..",
		".##############.",
		".##############.",
		".##############.",
		".####..##..####.",
		".####..##..####.",
		".##############.",
		"..############..",
		"..############..",
		"...##########...",
		"....########....",
		".....######.....",
		"......####......",
		".......##.......",
		"................",
		"................",
	},
	speed = {
		"................",
		"......###.......",
		".......###......",
		"..###...###.....",
		"...###...###....",
		"....###...###...",
		".....###...###..",
		"......###...###.",
		".....###...###..",
		"....###...###...",
		"...###...###....",
		"..###...###.....",
		".......###......",
		"......###.......",
		"................",
		"................",
	},
	area = {
		".....######.....",
		"...###....###...",
		"..##........##..",
		".##...####...##.",
		".##..##..##..##.",
		"##..##.##.##..##",
		"##..##.##.##..##",
		"##..##.##.##..##",
		".##..##..##..##.",
		".##...####...##.",
		"..##........##..",
		"...###....###...",
		".....######.....",
		"................",
		"................",
		"................",
	},
	chest = {
		"................",
		"..############..",
		".##############.",
		".##############.",
		".#####.##.#####.",
		".##############.",
		".#####.##.#####.",
		".#####.##.#####.",
		".##############.",
		".##############.",
		".##############.",
		".##############.",
		"..############..",
		"................",
		"................",
		"................",
	},
	mob_summon = {
		"....########....",
		"..############..",
		".##############.",
		".###..####..###.",
		".##...####...##.",
		".###..####..###.",
		"..#####..#####..",
		"...##########...",
		"....##.##.##....",
		"..############..",
		".####......####.",
		"###..........###",
		"................",
		"................",
		"................",
		"................",
	},
	crown = {
		"................",
		"................",
		".##....##....##.",
		".###..####..###.",
		".##############.",
		".##############.",
		".####.####.####.",
		".##############.",
		"..############..",
		"..############..",
		"..############..",
		"................",
		"................",
		"................",
		"................",
		"................",
	},
}

-- ============================================================================
-- SEMANTIC ITEM ID -> ICON KEY RESOLUTION
-- ============================================================================
local ITEM_TO_ICON: { [string]: string } = {
	whip = "whip", wand = "wand", garlic = "garlic", bible = "bible",
	knife = "knife", lightning = "lightning", water = "water", cross = "cross",
	bloody_stream = "bloody_stream", holy_compiler = "holy_compiler",
	soul_eater = "soul_eater", unholy_vespers = "unholy_vespers",
	thousand_edge = "thousand_edge", storm_loop = "storm_loop",
	la_borra = "la_borra", heaven_sword = "heaven_sword",
	vigil_blade = "slash",

	spinach = "spinach", empty_tome = "empty_tome", hollow_heart = "hollow_heart",
	pummarola = "pummarola", spellbinder = "spellbinder", bracer = "bracer",
	duplicator = "duplicator", attractorb = "attractorb", clover = "clover",
	stone_mask = "stone_mask",

	-- New Dark-Gothic Weapons & Ascensions (Cinder Vigil — 24 Base + 24 Ascended)
	w_cinder_lash = "whip", a_crimson_cleave = "bloody_stream",
	w_vigil_sanctum = "garlic", a_inquisitor_dome = "soul_eater",
	w_ritual_blade = "slash", a_scarlet_covenant = "bloody_stream",
	w_cinder_censer = "beacon", a_cathedral_pyre = "altar",
	w_sepulcher_pillar = "beacon", a_ruinous_circle = "altar",
	w_eclipse_eye = "star_evo", a_black_sun = "star_evo",
	w_frost_crown = "crown", a_blizzard_oblivion = "crystal",
	w_rime_shard = "crystal", a_glacial_shroud = "crystal",
	w_crystalline_pendulum = "cross", a_northern_verdict = "heaven_sword",
	w_herald_bolt = "wand", a_astral_verdict = "holy_compiler",
	w_tempest_signet = "lightning", a_heavens_scourge = "storm_loop",
	w_tempest_spire = "lightning", a_thunder_vault = "storm_loop",
	w_dusk_stilettos = "knife", a_wraith_barrage = "thousand_edge",
	w_reapers_crescent = "cross", a_ossuary_scythe = "heaven_sword",
	w_assassins_shade = "knife", a_legion_shades = "thousand_edge",
	w_vial_pestilence = "water", a_miasma_font = "la_borra",
	w_vespers_bell = "beacon", a_requiem_toll = "altar",
	w_heretics_chains = "whip", a_abyssal_fetters = "bloody_stream",
	w_crypt_breviary = "bible", a_codex_damned = "unholy_vespers",
	w_ossuary_choir = "kills", a_crypt_vanguard = "crown",
	w_murder_crows = "knife", a_eclipse_flock = "heaven_sword",
	w_briar_bulwark = "shield", a_iron_maiden = "shield",
	w_penitent_lance = "slash", a_sovereign_spire = "holy_compiler",
	w_executioner_cleaver = "slash", a_vigil_guillotine = "slash",

	-- 24 Dark-Gothic Relics
	r_martyr_heart = "hollow_heart", r_crimson_chalice = "pummarola",
	r_shadow_gauntlet = "bracer", r_vigil_hourglass = "timer",
	r_shackles_time = "spellbinder", r_ferryman_lantern = "beacon",
	r_frozen_heart = "crystal", r_echoing_mirror = "duplicator",
	r_horsemen_spurs = "dash", r_anvil_resolve = "shield",
	r_vigil_candle = "beacon", r_iron_crown = "crown",
	r_burial_whistle = "kills", r_winters_tear = "crystal",
	r_gallows_clover = "clover", r_sanguine_fang = "health",
	r_scribes_crown = "stone_mask", r_frost_pendulum = "crystal",
	r_inquisition_rod = "lightning", r_executioner_brand = "slash",
	r_bell_clapper = "beacon", r_cursed_ossuary = "kills",
	r_ash_pact = "charter", r_faceless_veil = "dash",

	-- 4 Legendary Hybrid Fusions
	f_thermal_ruin = "la_borra", f_sanguine_maelstrom = "bloody_stream",
	f_dirge_flock = "heaven_sword", f_phantom_execution = "thousand_edge",

	-- 18 Vigil Vows (Stone/Gold Gothic Seal Tablets)
	v_lone_blade = "slash", v_immovable_bastion = "shield",
	v_blood_reaper = "kills", v_ricochet = "wand",
	v_eclipse = "star_evo", v_living_blood = "health",
	v_avarice = "gold", v_glass_cannon = "crystal",
	v_necromancer = "kills", v_thunderlord = "lightning",
	v_thorn_martyr = "shield", v_ephemerality = "timer",
	v_chain_plague = "water", v_black_mirror = "duplicator",
	v_templar = "altar", v_night_hunter = "knife",
	v_last_breath = "revive", v_reforge = "settings",

	-- 8 Gothic Schools
	Blood = "health", Ash = "beacon", Frost = "crystal", Storm = "lightning",
	Dusk = "knife", Doom = "kills", Crypt = "bible", Iron = "shield",
	school_blood = "health", school_ash = "beacon",
	school_frost = "crystal", school_storm = "lightning",
	school_dusk = "knife", school_doom = "kills",
	school_crypt = "bible", school_iron = "shield",

	-- New Heroes (plus legacy aliases)
	hero_cassian = "hero_antonio", hero_celeste = "hero_imelda",
	hero_aurelia = "hero_pasqualina", hero_corvin = "hero_gennaro",
	hero_veyla = "crown", hero_mordecai = "water",
	hero_brand = "shield", hero_soren = "beacon",
	hero_dracul = "hero_dracul", hero_seraph = "hero_architect",

	antonio = "hero_antonio", imelda = "hero_imelda", pasqualina = "hero_pasqualina",
	gennaro = "hero_gennaro", dracul = "hero_dracul", architect = "hero_architect",

	might = "slash", armor = "shield", max_hp = "health", regen = "pummarola",
	cooldown = "timer", area = "area", proj_speed = "speed", duration = "spellbinder",
	amount = "duplicator", move_speed = "dash", magnet = "attractorb", luck = "clover",
	greed = "gold", growth = "xp", rerolls = "reroll", revival = "revive",

	start_level = "xp", double_chest = "chest", terminal_shield = "shield",
	crit_overclock = "star_evo", soul_magnet = "attractorb", bounty_hunter = "kills",

	pass_vip = "crown", pass_x2_xp = "xp", pass_magnet = "attractorb",
	pass_slot7 = "star_evo", pass_seraph = "hero_architect", pass_architect = "hero_architect",
	prod_gold_1000 = "gold", prod_gold_5000 = "gold",
	prod_crystals_50 = "crystal", prod_crystals_200 = "crystal",
	drop_evo_chest = "chest", drop_nuke_magnet = "lightning", drop_revive = "revive",
	mob_goblin_rush = "gold", mob_mimic = "chest", mob_chaos_boss = "mob_summon",
}

function IconRegistry.ResolveKey(id: string?): string
	if not id then return "star_evo" end
	if BITMAPS[id] then return id end
	local mapped = ITEM_TO_ICON[id]
	if mapped and BITMAPS[mapped] then return mapped end
	return "star_evo"
end

-- ============================================================================
-- SINGLE SHARED EDITABLEIMAGE ATLAS (with zero-fail Pixel-Bar Frame Fallback)
-- ============================================================================
local atlasInitialized = false
local atlasReady = false
local atlasEditable: EditableImage? = nil
local atlasRects: { [string]: Vector2 } = {}
local CELL_PX = 32 -- 16x16 logical grid upscaled 2x cleanly into 32x32
local ATLAS_COLS = 9
local ATLAS_SIZE = 288 -- 9x9 = 81 icon slots (fits all 67+ icons with headroom)

local function initAtlasOnce()
	if atlasInitialized then return end
	atlasInitialized = true

	local allowApi = (workspace:GetAttribute("EnableEditableImageApi") == true)
	if not allowApi then
		local bp = script.Parent and script.Parent:FindFirstChild("BiomePalettes")
		if bp and bp:IsA("ModuleScript") then
			local okBp, mod = pcall(require, bp)
			if okBp and type(mod) == "table" and mod.EnableEditableImageApi == true then
				allowApi = true
			end
		end
	end
	if not allowApi then
		return
	end

	local keys = {}
	for k in pairs(BITMAPS) do
		table.insert(keys, k)
	end
	table.sort(keys)

	local okCreate, eiOrErr = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(ATLAS_SIZE, ATLAS_SIZE) })
	end)
	if not okCreate or not eiOrErr then
		return
	end
	local ei = eiOrErr :: EditableImage
	local buf = buffer.create(ATLAS_SIZE * ATLAS_SIZE * 4)

	for idx, key in ipairs(keys) do
		local slot = idx - 1
		if slot >= ATLAS_COLS * ATLAS_COLS then break end
		local gx = (slot % ATLAS_COLS) * CELL_PX
		local gy = math.floor(slot / ATLAS_COLS) * CELL_PX
		atlasRects[key] = Vector2.new(gx, gy)

		local rows = BITMAPS[key]
		for r = 1, math.min(16, #rows) do
			local line = rows[r]
			for c = 1, math.min(16, #line) do
				if string.sub(line, c, c) == "#" then
					local px = gx + (c - 1) * 2
					local py = gy + (r - 1) * 2
					for dy = 0, 1 do
						local rowOff = (py + dy) * ATLAS_SIZE
						for dx = 0, 1 do
							local byteOff = (rowOff + px + dx) * 4
							buffer.writeu32(buf, byteOff, 0xFFFFFFFF) -- pure white opaque RGBA
						end
					end
				end
			end
		end
	end

	local okWrite = pcall(function()
		ei:WritePixelsBuffer(Vector2.zero, Vector2.new(ATLAS_SIZE, ATLAS_SIZE), buf)
	end)
	local okContent = okWrite and pcall(function()
		return Content.fromObject(ei)
	end)

	if okContent then
		atlasEditable = ei
		atlasReady = true
	else
		pcall(function() ei:Destroy() end)
	end
end

-- Merged horizontal pixel-bar fallback (Zero TextLabels, Zero Emojis, crisp at any scale!)
local function buildPixelVectorFrame(key: string, sizePx: number, tint: Color3): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Icon_" .. key
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Size = UDim2.fromOffset(sizePx, sizePx)
	holder.Active = false

	local rows = BITMAPS[key] or BITMAPS.star_evo
	local unit = 1 / 16
	for r = 1, math.min(16, #rows) do
		local line = rows[r]
		local c = 1
		while c <= 16 do
			if string.sub(line, c, c) == "#" then
				local cEnd = c
				while cEnd < 16 and string.sub(line, cEnd + 1, cEnd + 1) == "#" do
					cEnd += 1
				end
				local bar = Instance.new("Frame")
				bar.BackgroundColor3 = tint
				bar.BorderSizePixel = 0
				bar.Position = UDim2.fromScale((c - 1) * unit, (r - 1) * unit)
				bar.Size = UDim2.fromScale((cEnd - c + 1) * unit, unit)
				bar.Active = false
				bar.Parent = holder
				c = cEnd + 1
			else
				c += 1
			end
		end
	end

	return holder
end

function IconRegistry.Get(rawKey: string, sizePx: number?, tintColor: Color3?): GuiObject
	local key = IconRegistry.ResolveKey(rawKey)
	local sz = sizePx or 18
	local col = tintColor or Color3.fromRGB(220, 228, 238)

	-- 0. Bloodborne Painterly Atlas / PNG override (full-color art, no monochrome tint!)
	local bb = IconRegistry.BloodborneAssets[rawKey] or IconRegistry.BloodborneAssets[key]
	if bb and ((bb.AssetId and bb.AssetId ~= "") or (bb.AtlasId and bb.AtlasId ~= "")) then
		local img = Instance.new("ImageLabel")
		img.Name = "Icon_" .. rawKey
		img.BackgroundTransparency = 1
		img.BorderSizePixel = 0
		img.Size = UDim2.fromOffset(sz, sz)
		img.Image = (bb.AtlasId and bb.AtlasId ~= "") and bb.AtlasId or (bb.AssetId :: string)
		img.ImageColor3 = Color3.new(1, 1, 1)
		img.ScaleType = Enum.ScaleType.Fit
		img.ResampleMode = Enum.ResamplerMode.Default
		img.Active = false
		if bb.RectOffset and bb.RectSize then
			img.ImageRectOffset = bb.RectOffset
			img.ImageRectSize = bb.RectSize
		end
		return img
	end

	-- 1. External custom Roblox asset ID override (1-line swap!)
	local custom = IconRegistry.CustomAssets[key] or IconRegistry.CustomAssets[rawKey]
	if custom then
		local img = Instance.new("ImageLabel")
		img.Name = "Icon_" .. key
		img.BackgroundTransparency = 1
		img.BorderSizePixel = 0
		img.Size = UDim2.fromOffset(sz, sz)
		img.ImageColor3 = col
		img.ScaleType = Enum.ScaleType.Fit
		img.ResampleMode = Enum.ResamplerMode.Pixelated
		img.Active = false
		if type(custom) == "string" then
			img.Image = custom
		else
			img.Image = custom.assetId
			if custom.rectOffset then img.ImageRectOffset = custom.rectOffset end
			if custom.rectSize then img.ImageRectSize = custom.rectSize end
		end
		return img
	end

	-- 2. Shared EditableImage Pixelated Atlas
	initAtlasOnce()
	if atlasReady and atlasEditable and atlasRects[key] then
		local img = Instance.new("ImageLabel")
		img.Name = "Icon_" .. key
		img.BackgroundTransparency = 1
		img.BorderSizePixel = 0
		img.Size = UDim2.fromOffset(sz, sz)
		img.ImageColor3 = col
		img.ImageRectOffset = atlasRects[key]
		img.ImageRectSize = Vector2.new(CELL_PX, CELL_PX)
		img.ScaleType = Enum.ScaleType.Fit
		img.ResampleMode = Enum.ResamplerMode.Pixelated
		img.Active = false
		local ok = pcall(function()
			(img :: any).ImageContent = Content.fromObject(atlasEditable :: EditableImage)
		end)
		if ok then
			return img
		end
		img:Destroy()
	end

	-- 3. Crisp pixel-vector Frame fallback (100% consistent geometry, zero emojis!)
	return buildPixelVectorFrame(key, sz, col)
end

function IconRegistry.Mount(
	parent: Instance,
	rawKey: string,
	sizePx: number,
	pos: UDim2,
	tintColor: Color3?,
	anchor: Vector2?
): GuiObject
	local icon = IconRegistry.Get(rawKey, sizePx, tintColor)
	if anchor then
		icon.AnchorPoint = anchor
	end
	icon.Position = pos
	icon.Parent = parent
	return icon
end

-- ============================================================================
-- BLOODBORNE PAINTERLY PNG / ATLAS ICON PIPELINE (ApplyIcon + Studio Audit Log)
-- ============================================================================
export type BloodborneIconEntry = {
	AssetId: string?,
	AtlasId: string?,
	RectOffset: Vector2?,
	RectSize: Vector2?,
}

IconRegistry.BloodborneAssets = {} :: { [string]: BloodborneIconEntry }

-- One-call binder for uploaded 1024x1024 Roblox sprite atlases (see ICONS_ART_SPEC.md)
function IconRegistry.BindBloodborneAtlas(atlasAssetId: string, orderedKeys: { string }, cols: number?, cellPx: number?)
	if not atlasAssetId or atlasAssetId == "" then return end
	local c = cols or 8
	local px = cellPx or 128
	for i, key in ipairs(orderedKeys) do
		if key ~= "" then
			local slot = i - 1
			local col = slot % c
			local row = math.floor(slot / c)
			IconRegistry.BloodborneAssets[key] = {
				AtlasId = atlasAssetId,
				RectOffset = Vector2.new(col * px, row * px),
				RectSize = Vector2.new(px, px),
			}
		end
	end
end

-- Bind sparse slot map { [iconKey] = { col, row } } (safe for partial atlases so unbound items keep fallback silhouettes!)
function IconRegistry.BindBloodborneSlotMap(atlasAssetId: string, slotMap: { [string]: { number } }, cellPx: number?)
	if not atlasAssetId or atlasAssetId == "" then return end
	local px = cellPx or 128
	for key, pos in pairs(slotMap) do
		IconRegistry.BloodborneAssets[key] = {
			AtlasId = atlasAssetId,
			RectOffset = Vector2.new(pos[1] * px, pos[2] * px),
			RectSize = Vector2.new(px, px),
		}
	end
end

-- Uploaded Roblox 1024x1024 Dark-Gothic Bloodborne Sprite Atlases (94/94 COMPLETE — Roblox-safe!)
-- Atlas 1: atlas_weapons_fusions_1024.png (52/52: 24 Base Weapons + 24 Ascensions + 4 Hybrid Fusions)
-- Atlas 2: atlas_relics_vows_1024.png (42/42: 24 Relics + 18 Vigil Vows)
local BLOODBORNE_ATLAS_1_ID = "rbxassetid://138712641151355"
local BLOODBORNE_ATLAS_2_ID = "rbxassetid://113024339782509"

local ATLAS_1_KEYS: { string } = {
	"w_cinder_lash", "w_vigil_sanctum", "w_ritual_blade", "w_cinder_censer",
	"w_sepulcher_pillar", "w_eclipse_eye", "w_frost_crown", "w_rime_shard",
	"w_crystalline_pendulum", "w_herald_bolt", "w_tempest_signet", "w_tempest_spire",
	"w_dusk_stilettos", "w_reapers_crescent", "w_assassins_shade", "w_vial_pestilence",
	"w_vespers_bell", "w_heretics_chains", "w_crypt_breviary", "w_ossuary_choir",
	"w_murder_crows", "w_briar_bulwark", "w_penitent_lance", "w_executioner_cleaver",
	"a_crimson_cleave", "a_inquisitor_dome", "a_scarlet_covenant", "a_cathedral_pyre",
	"a_ruinous_circle", "a_black_sun", "a_blizzard_oblivion", "a_glacial_shroud",
	"a_northern_verdict", "a_astral_verdict", "a_heavens_scourge", "a_thunder_vault",
	"a_wraith_barrage", "a_ossuary_scythe", "a_legion_shades", "a_miasma_font",
	"a_requiem_toll", "a_abyssal_fetters", "a_codex_damned", "a_crypt_vanguard",
	"a_eclipse_flock", "a_iron_maiden", "a_sovereign_spire", "a_vigil_guillotine",
	"f_thermal_ruin", "f_sanguine_maelstrom", "f_dirge_flock", "f_phantom_execution",
}

local ATLAS_2_KEYS: { string } = {
	"r_martyr_heart", "r_crimson_chalice", "r_shadow_gauntlet", "r_vigil_hourglass",
	"r_shackles_time", "r_ferryman_lantern", "r_frozen_heart", "r_echoing_mirror",
	"r_horsemen_spurs", "r_anvil_resolve", "r_vigil_candle", "r_iron_crown",
	"r_burial_whistle", "r_winters_tear", "r_gallows_clover", "r_sanguine_fang",
	"r_scribes_crown", "r_frost_pendulum", "r_inquisition_rod", "r_executioner_brand",
	"r_bell_clapper", "r_cursed_ossuary", "r_ash_pact", "r_faceless_veil",
	"v_lone_blade", "v_immovable_bastion", "v_blood_reaper", "v_ricochet",
	"v_eclipse", "v_living_blood", "v_avarice", "v_glass_cannon",
	"v_necromancer", "v_thunderlord", "v_thorn_martyr", "v_ephemerality",
	"v_chain_plague", "v_black_mirror", "v_templar", "v_night_hunter",
	"v_last_breath", "v_reforge",
}

IconRegistry.BindBloodborneAtlas(BLOODBORNE_ATLAS_1_ID, ATLAS_1_KEYS, 8, 128)
IconRegistry.BindBloodborneAtlas(BLOODBORNE_ATLAS_2_ID, ATLAS_2_KEYS, 8, 128)

local missingAssetsLogged = false
local RunService = game:GetService("RunService")

function IconRegistry.LogMissingAssetsOnce(expectedKeys: { string }?)
	if missingAssetsLogged or not RunService:IsStudio() then
		return
	end
	missingAssetsLogged = true
	local missing: { string } = {}
	if expectedKeys then
		for _, k in ipairs(expectedKeys) do
			local entry = IconRegistry.BloodborneAssets[k]
			if not entry or ((not entry.AssetId or entry.AssetId == "") and (not entry.AtlasId or entry.AtlasId == "")) then
				table.insert(missing, k)
			end
		end
	end
	if #missing > 0 then
		print(string.format(
			"[IconRegistry] Bloodborne PNG fallback active for %d icon keys (using multi-tone dark-gothic silhouettes; upload PNG/Atlas IDs into IconRegistry.BloodborneAssets): %s",
			#missing,
			table.concat(missing, ", ")
		))
	end
end

function IconRegistry.ApplyIcon(imageLabel: ImageLabel, rawKey: string?, tintColor: Color3?, sizePx: number?)
	local rawId = rawKey or "star_evo"
	local resolvedKey = IconRegistry.ResolveKey(rawId)
	local col = tintColor or Color3.fromRGB(235, 226, 208)

	for _, ch in ipairs(imageLabel:GetChildren()) do
		if ch.Name == "_GothicSilhouetteFallback" then
			ch:Destroy()
		end
	end

	local bb = IconRegistry.BloodborneAssets[rawId] or IconRegistry.BloodborneAssets[resolvedKey]
	if bb and ((bb.AssetId and bb.AssetId ~= "") or (bb.AtlasId and bb.AtlasId ~= "")) then
		imageLabel.Image = (bb.AtlasId and bb.AtlasId ~= "") and bb.AtlasId or (bb.AssetId :: string)
		imageLabel.ImageColor3 = Color3.new(1, 1, 1)
		imageLabel.ImageTransparency = 0
		imageLabel.ScaleType = Enum.ScaleType.Fit
		imageLabel.ResampleMode = Enum.ResamplerMode.Default
		if bb.RectOffset and bb.RectSize then
			imageLabel.ImageRectOffset = bb.RectOffset
			imageLabel.ImageRectSize = bb.RectSize
		else
			imageLabel.ImageRectOffset = Vector2.zero
			imageLabel.ImageRectSize = Vector2.zero
		end
		return
	end

	imageLabel.Image = ""
	imageLabel.ImageTransparency = 1
	local sz = sizePx or math.max(24, math.min(imageLabel.AbsoluteSize.X > 0 and imageLabel.AbsoluteSize.X or 48, 64))
	local holder = Instance.new("Frame")
	holder.Name = "_GothicSilhouetteFallback"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Active = false
	holder.Parent = imageLabel

	local shadowCol = Color3.new(col.R * 0.16, col.G * 0.14, col.B * 0.18)
	local shadowIcon = buildPixelVectorFrame(resolvedKey, sz, shadowCol)
	shadowIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	shadowIcon.Position = UDim2.new(0.5, 2, 0.5, 2)
	shadowIcon.ZIndex = imageLabel.ZIndex
	shadowIcon.Parent = holder

	local mainIcon = buildPixelVectorFrame(resolvedKey, sz, col)
	mainIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	mainIcon.Position = UDim2.fromScale(0.5, 0.5)
	mainIcon.ZIndex = imageLabel.ZIndex + 1
	mainIcon.Parent = holder

	local rimCol = Color3.new(math.min(1, col.R * 0.55 + 0.45), math.min(1, col.G * 0.55 + 0.45), math.min(1, col.B * 0.55 + 0.42))
	local rimIcon = buildPixelVectorFrame(resolvedKey, math.max(12, math.floor(sz * 0.92)), rimCol)
	rimIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	rimIcon.Position = UDim2.new(0.5, -1, 0.5, -1)
	rimIcon.ZIndex = imageLabel.ZIndex + 2
	for _, px in ipairs(rimIcon:GetChildren()) do
		if px:IsA("Frame") then
			px.BackgroundTransparency = 0.62
		end
	end
	rimIcon.Parent = holder
end

function IconRegistry.SetTint(iconObj: GuiObject?, color: Color3)
	if not iconObj then return end
	if iconObj:IsA("ImageLabel") then
		iconObj.ImageColor3 = color
	else
		for _, ch in ipairs(iconObj:GetChildren()) do
			if ch:IsA("Frame") then
				ch.BackgroundColor3 = color
			end
		end
	end
end

return IconRegistry
