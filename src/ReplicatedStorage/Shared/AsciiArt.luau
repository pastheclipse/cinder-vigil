--!strict
-- AsciiArt.luau
-- RichText-safe multi-frame ASCII sprite sheets, weapon glyphs, pickups, breakables & stage themes
-- for ASCII SURVIVORS // TERMINAL OVERLOAD

local AsciiArt = {}

export type RemapFn = ((string) -> string)?

export type HeroArt = {
	id: string,
	name: string,
	color: string,
	canMirror: boolean,
	icon: string,
	frames: { string },
}

export type MobArt = {
	color: string,
	scale: number,
	canMirror: boolean,
	frames: { string },
}

export type WeaponArt = {
	color: string,
	isGroundAura: boolean,
	frames: { string },
}

export type PickupArt = {
	color: string,
	scale: number,
	frames: { string },
}

export type BreakableArt = {
	color: string,
	frames: { string },
}

export type StageTheme = {
	id: string,
	name: string,
	bgHex: string,
	gridHex: string,
	accentHex: string,
	floorGlyphs: { string },
	landmarks: { { string } },
	wallGlyph: string,
}

-- 5-line exact 61-column monospace ASCII logo banner
AsciiArt.LogoBanner = table.concat({
	"╔═══════════════════════════════════════════════════════════╗",
	"║    ▄▀█ █▀▀ █▀▀ █ █   █▀▀ █░█ █▀█ █░█ █ █░█ █▀█ █▀█ █▀▀    ║",
	"║    █▀█ ▄▄█ █▄▄ █ █   ▄▄█ █▄█ █▀▄ ▀▄▀ █ ▀▄▀ █▄█ █▀▄ ▄▄█    ║",
	"║    ──── [ T E R M I N A L  ///  O V E R L O A D ] ────    ║",
	"╚═══════════════════════════════════════════════════════════╝",
}, "\n")

-- CRITICAL RICHTEXT ESCAPING: & -> &amp;, < -> &lt;, > -> &gt; in exact order
function AsciiArt.escapeRich(s: string): string
	local escaped = string.gsub(s, "&", "&amp;")
	escaped = string.gsub(escaped, "<", "&lt;")
	escaped = string.gsub(escaped, ">", "&gt;")
	return escaped
end

function AsciiArt.colorize(rawText: string, hex: string, remapFn: RemapFn): string
	local finalHex = if remapFn then remapFn(hex) else hex
	local safeText = AsciiArt.escapeRich(rawText)
	return string.format('<font color="%s">%s</font>', finalHex, safeText)
end

local MIRROR_CHAR_MAP: { [string]: string } = {
	["/"] = "\\",
	["\\"] = "/",
	["<"] = ">",
	[">"] = "<",
	["("] = ")",
	[")"] = "(",
	["["] = "]",
	["]"] = "[",
	["{"] = "}",
	["}"] = "{",
	["«"] = "»",
	["»"] = "«",
	["◄"] = "►",
	["►"] = "◄",
	["╔"] = "╗",
	["╗"] = "╔",
	["╚"] = "╝",
	["╝"] = "╚",
	["╠"] = "╣",
	["╣"] = "╠",
	["┌"] = "┐",
	["┐"] = "┌",
	["└"] = "┘",
	["┘"] = "└",
	["├"] = "┤",
	["┤"] = "├",
	["⟦"] = "⟧",
	["⟧"] = "⟦",
}

local mirrorCache: { [string]: string } = {}

local function mirrorAsciiBlock(raw: string): string
	local cached = mirrorCache[raw]
	if cached then
		return cached
	end

	local lines = string.split(raw, "\n")
	local lineCharsList: { { string } } = table.create(#lines)
	local maxCols = 0

	for i, line in ipairs(lines) do
		local chars: { string } = {}
		for _, code in utf8.codes(line) do
			table.insert(chars, utf8.char(code))
		end
		if #chars > maxCols then
			maxCols = #chars
		end
		lineCharsList[i] = chars
	end

	local outLines: { string } = table.create(#lines)
	for i, chars in ipairs(lineCharsList) do
		while #chars < maxCols do
			table.insert(chars, " ")
		end
		local rev: { string } = table.create(maxCols)
		for c = maxCols, 1, -1 do
			local ch = chars[c]
			table.insert(rev, MIRROR_CHAR_MAP[ch] or ch)
		end
		outLines[i] = table.concat(rev)
	end

	local result = table.concat(outLines, "\n")
	mirrorCache[raw] = result
	return result
end

local function isLeftFacing(facing: any): boolean
	if type(facing) == "number" then
		return facing < 0
	elseif type(facing) == "string" then
		return facing == "left" or facing == "L" or facing == "l"
	elseif type(facing) == "boolean" then
		return facing == false
	end
	return false
end

local function pickFrame(frames: { string }, frameIdx: number?): string
	local count = #frames
	if count == 0 then
		return "?"
	end
	local idx = ((math.max(1, math.floor(frameIdx or 1)) - 1) % count) + 1
	return frames[idx]
end

-- ============================================================================
-- 6 PLAYABLE HEROES
-- ============================================================================
AsciiArt.Heroes = {
	antonio = {
		id = "antonio",
		name = "Shadow Hunter",
		color = "#66FFCC",
		canMirror = true,
		icon = "  .▄█▄.  \n◄▓│[@]╠═~\n  /│ │\\  \n  _╝ ╚_  ",
		frames = {
			"  .▄█▄.  \n◄▓│[@]╠═~\n  /│ │\\  \n  _╝ ╚_  ",
			"  .▄█▄.  \n◄▒│[@]╠≈>\n  /│ │\\  \n _/   \\_ ",
			"  .▄█▄.  \n◄█│[@]╠═»\n  │\\ /│  \n  _/ \\_  ",
		},
	},
	imelda = {
		id = "imelda",
		name = "Archivist",
		color = "#66B2FF",
		canMirror = true,
		icon = "  _/▲\\_  \n  │[♦]│ *\n /│≡≡≡│/ \n  _╝ ╚_  ",
		frames = {
			"  _/▲\\_  \n  │[♦]│ *\n /│≡≡≡│/ \n  _╝ ╚_  ",
			"  _/▲\\_ *\n  │[♦]│/ \n /│≡≡≡│  \n _/   \\_ ",
			"  _/▲\\_ ☼\n  │[♦]├─*\n /│≡≡≡│  \n  _/ \\_  ",
		},
	},
	pasqualina = {
		id = "pasqualina",
		name = "Rune Mage",
		color = "#FFCC44",
		canMirror = false,
		icon = " ·°(☼)°· \n ♦─[☼]─♦ \n  /║░║\\  \n  _╝ ╚_  ",
		frames = {
			" ·°(☼)°· \n ♦─[☼]─♦ \n  /║░║\\  \n  _╝ ╚_  ",
			" °·(☼)·° \n ◈─[☼]─◈ \n  /║▒║\\  \n _/   \\_ ",
			" *·(☼)·* \n ♦═[☼]═♦ \n  \\║░║/  \n  _/ \\_  ",
		},
	},
	gennaro = {
		id = "gennaro",
		name = "Blade Master",
		color = "#FF6688",
		canMirror = true,
		icon = "  .▄▀▄.  \n<─┤[»]├─>\n  /│█│\\  \n  _╝ ╚_  ",
		frames = {
			"  .▄▀▄.  \n<─┤[»]├─>\n  /│█│\\  \n  _╝ ╚_  ",
			"  .▄▀▄.  \n«═┤[»]├═»\n  /│▓│\\  \n _/   \\_ ",
			"  .▄▀▄.  \n \\┤[»]├/ \n<─/│█│\\─>\n  _/ \\_  ",
		},
	},
	dracul = {
		id = "dracul",
		name = "Blood Lord",
		color = "#FF2244",
		canMirror = false,
		icon = " /^▲▀▲^\\ \n◄▓╣[Ψ]╠▓►\n v/║█║\\v \n  _╝ ╚_  ",
		frames = {
			" /^▲▀▲^\\ \n◄▓╣[Ψ]╠▓►\n v/║█║\\v \n  _╝ ╚_  ",
			"/\\^▲▀▲^/\\\n◄█╣[Ψ]╠█►\n  /║▓║\\  \n _/   \\_ ",
			" \\^▲▀▲^/ \n◄▒╣[Ψ]╠▒►\n v\\║█║/v \n  _/ \\_  ",
		},
	},
	architect = {
		id = "architect",
		name = "Cyber God",
		color = "#CC66FF",
		canMirror = false,
		icon = "╔═<010>═╗\n╚╣ [Ω] ╠╝\n /║▓█▓║\\ \n _╝   ╚_ ",
		frames = {
			"╔═<010>═╗\n╚╣ [Ω] ╠╝\n /║▓█▓║\\ \n _╝   ╚_ ",
			"╔═<101>═╗\n╚╣ [Ω] ╠╝\n \\║█░█║/ \n _/   \\_ ",
			"╔═<◈Ω◈>═╗\n╚╣ [Ω] ╠╝\n /║▒█▒║\\ \n  _╝ ╚_  ",
		},
	},
} :: { [string]: HeroArt }

-- ============================================================================
-- 16 REGULAR MOBS + 4 STAGE BOSSES + 3 SPECIAL DONATE MOBS
-- ============================================================================
AsciiArt.Mobs = {
	-- FOREST
	bat = {
		color = "#B888FF",
		scale = 0.92,
		canMirror = false,
		frames = {
			"/^v^\\\n -o- \n  v  ",
			"\\^v^/\n -o- \n  ^  ",
			"~^v^~\n -O- \n  v  ",
		},
	},
	skeleton = {
		color = "#DCE4EE",
		scale = 1.0,
		canMirror = true,
		frames = {
			" (x_x) \n /║╬║\\ \n _/ \\_ ",
			" (x_x) \n \\║╬║/ \n /   \\ ",
			" (x_x) \n ─║╬║─ \n _/ \\_ ",
		},
	},
	ghoul = {
		color = "#77DD77",
		scale = 1.05,
		canMirror = true,
		frames = {
			" .▄&▄. \n<─/▓\\─>\n _/ \\_ ",
			" .▄&▄. \n«─/█\\─»\n /   \\ ",
			"  ▄&▄  \n< /▓\\ >\n _/ \\_ ",
		},
	},
	werewolf = {
		color = "#C4956A",
		scale = 1.24,
		canMirror = true,
		frames = {
			" /▲▄▲\\ \n◄╣°w°╠►\n«/███\\»\n _╝ ╚_ ",
			" /▲▄▲\\ \n◄╣°V°╠►\n</▓█▓\\>\n_/   \\_",
			" /▲▄▲\\ \n◄╣*w*╠►\n«\\███/»\n _/ \\_ ",
		},
	},

	-- LIBRARY
	tome = {
		color = "#FFAA55",
		scale = 0.96,
		canMirror = false,
		frames = {
			"╔═╦═╗\n║[≡]║\n╚═╩═╝",
			" /╦\\ \n◄[≡]►\n \\╩/ ",
			"╔═╦═╗\n╠[≡]╣\n╚═╩═╝",
		},
	},
	scholar = {
		color = "#88DDFF",
		scale = 1.06,
		canMirror = false,
		frames = {
			" .─▲─. \n(  §  )\n /░▒░\\ \n ~^~^~ ",
			" .─▲─. \n( *§* )\n \\▒░▒/ \n ^~^~^ ",
			" .─▲─. \n(  §  )\n /▒▓▒\\ \n ~^~^~ ",
		},
	},
	gargoyle = {
		color = "#99AABB",
		scale = 1.18,
		canMirror = false,
		frames = {
			"/\\▄_▄/\\\n◄▓<G>▓►\n /███\\ \n _╝ ╚_ ",
			"\\/▄_▄\\/\n◄▒<G>▒►\n /▓█▓\\ \n_/   \\_",
			"/\\▄_▄/\\\n◄█<G>█►\n \\███/ \n _/ \\_ ",
		},
	},
	armor = {
		color = "#CCD8EE",
		scale = 1.26,
		canMirror = true,
		frames = {
			" ╔═╦═╗ \n ║[╬]╠╦\n /███\\║\n _╝ ╚_ ",
			" ╔═╦═╗ \n ║[╬]╠╬\n /▓█▓\\║\n_/   \\_",
			" ╔═╦═╗ \n ║[╬]╠╦\n \\███/║\n _/ \\_ ",
		},
	},

	-- MAINFRAME
	bug = {
		color = "#55FF99",
		scale = 0.95,
		canMirror = false,
		frames = {
			" /\\_/\\ \n─(x_x)─\n /   \\ ",
			" \\_ _/ \n═(X_x)═\n /\\ /\\ ",
			" /\\_/\\ \n─(x_X)─\n \\/ \\/ ",
		},
	},
	worm = {
		color = "#33FFCC",
		scale = 1.08,
		canMirror = true,
		frames = {
			"  .───.  \n~0~0~0~◈>\n  '───'  ",
			"  .~~~.  \n0~0~0~0◈>\n  '~~~'  ",
			"  .───.  \n~0~0~0~◈»\n  '───'  ",
		},
	},
	drone = {
		color = "#00EEFF",
		scale = 1.02,
		canMirror = false,
		frames = {
			" ◄═╦═► \n──<◈>──\n  / \\  ",
			" ◄═╬═► \n══<◈>══\n  \\ /  ",
			" ◄═╦═► \n──<◉>──\n  / \\  ",
		},
	},
	golem = {
		color = "#44AAFF",
		scale = 1.32,
		canMirror = false,
		frames = {
			" ╔════╗ \n╔╣⟦██⟧╠╗\n╚╣▓▓▓▓╠╝\n ╚╝  ╚╝ ",
			" ╔════╗ \n╔╣⟦▒▒⟧╠╗\n╚╣████╠╝\n ╚═  ═╝ ",
			" ╔════╗ \n╔╣⟦██⟧╠╗\n╚╣▒██▒╠╝\n ╚╝  ╚╝ ",
		},
	},

	-- CHAPEL
	cultist = {
		color = "#EE5577",
		scale = 1.05,
		canMirror = true,
		frames = {
			"  /▲\\  \n (•_•)┼\n /║▓║\\ \n _╝ ╚_ ",
			"  /▲\\  \n (•_•)/ \n /║█║\\┼\n_/   \\_",
			"  /▲\\  \n (*_*)┼\n \\║▓║/ \n _/ \\_ ",
		},
	},
	reaper = {
		color = "#BB77FF",
		scale = 1.22,
		canMirror = true,
		frames = {
			" .▄█▄. ╔══\n( ☠_☠ )║  \n /░▓░\\═╬  \n ~^~^~ ║  ",
			" .▄█▄. ╔═╗\n( ☠_☠ )║  \n \\▒█▒/═╬  \n ^~^~^ ║  ",
			" .▄█▄. ╔══\n( *_* )║  \n /▓░▓\\═╬  \n ~^~^~ ║  ",
		},
	},
	seraph = {
		color = "#FFEE88",
		scale = 1.25,
		canMirror = false,
		frames = {
			" \\^\\☼/^/ \n◄═╣[◉]╠═►\n /v\\☼/v\\ ",
			" /^/☼\\^\\ \n◄≈╣[◉]╠≈►\n \\v/☼\\v/ ",
			" \\^\\★/^/ \n◄═╣[◉]╠═►\n /v\\★/v\\ ",
		},
	},
	vampire_knight = {
		color = "#FF3355",
		scale = 1.28,
		canMirror = true,
		frames = {
			"  /^╦^\\   \n◄▓╣[Ψ]╠══►\n  /███\\   \n  _╝ ╚_   ",
			"  /^╦^\\   \n◄█╣[Ψ]╠══»\n  /▓█▓\\   \n _/   \\_  ",
			"  \\^╦^/   \n◄▓╣[Ψ]╠══►\n  \\███/   \n  _/ \\_   ",
		},
	},

	-- 4 STAGE BOSSES (scale = 2.2)
	boss_ent = {
		color = "#55FF77",
		scale = 2.2,
		canMirror = false,
		frames = {
			table.concat({
				"  \\^\\  /▲\\  /^/  ",
				"◄══╣█╦██▓██╦█╠══►",
				"  ╔╣ [◉]_[◉] ╠╗  ",
				" /▓║  \\═══/  ║▓\\ ",
				" ╚╦╣ ▓▓███▓▓ ╠╦╝ ",
				" /╝╚═╝ / \\ ╚═╝╚\\ ",
			}, "\n"),
			table.concat({
				"  /^/  /▲\\  \\^\\  ",
				"◄══╣▓╦█████╦▓╠══►",
				"  ╔╣ [★]_[★] ╠╗  ",
				" /█║  \\▲▼▲/  ║█\\ ",
				" ╚╦╣ ██▓▓▓██ ╠╦╝ ",
				" \\╝╚═╝ \\ / ╚═╝╚/ ",
			}, "\n"),
			table.concat({
				"  \\^\\  /☼\\  /^/  ",
				"◄══╣█╦▓███▓╦█╠══►",
				"  ╔╣ [◉]_[◉] ╠╗  ",
				" /▓║  \\═╬═/  ║▓\\ ",
				" ╚╦╣ ▓█████▓ ╠╦╝ ",
				" /╝╚═╝ / \\ ╚═╝╚\\ ",
			}, "\n"),
		},
	},
	boss_librarian = {
		color = "#CC88FF",
		scale = 2.2,
		canMirror = false,
		frames = {
			table.concat({
				"[≡]  ╔═▲═╦═▲═╗  [≡]",
				" \\═══╣ ☠ ║ ☠ ╠═══/ ",
				"   ╔═╣  \\▼/  ╠═╗   ",
				"  /║░║ [§§§] ║░║\\  ",
				"  \\║▒▓▓█████▓▓▒║/  ",
				"   ~^~^~^~^~^~^~   ",
			}, "\n"),
			table.concat({
				"◄≡►  ╔═▲═╦═▲═╗  ◄≡►",
				" /═══╣ ★ ║ ★ ╠═══\\ ",
				"   ╔═╣  \\▲/  ╠═╗   ",
				"  /║▒║ <§§§> ║▒║\\  ",
				"  \\║▓███████▓║/    ",
				"   ^~^~^~^~^~^~^   ",
			}, "\n"),
			table.concat({
				"[≡]  ╔═▲═╬═▲═╗  [≡]",
				" \\═══╣ ☠ ║ ☠ ╠═══/ ",
				"   ╔═╣  ═╬═  ╠═╗   ",
				"  /║▓║ [☼§☼] ║▓║\\  ",
				"  \\║░▒▒█████▒▒░║/  ",
				"   ~^~^~^~^~^~^~   ",
			}, "\n"),
		},
	},
	boss_kernel = {
		color = "#00FFDD",
		scale = 2.2,
		canMirror = false,
		frames = {
			table.concat({
				"╔═══[ KERNEL//ERR ]═══╗",
				"╠═╦═╣ ⟦◉⟧ ═══ ⟦◉⟧ ╠═╦═╣",
				"║▓║ ║  ╔═══════╗  ║ ║▓║",
				"╠═╩═╣  ║0xDEAD!║  ╠═╩═╣",
				"╚╦══╩══╩═══════╩══╩══╦╝",
				"◄╩══►  /▀\\   /▀\\  ◄══╩►",
			}, "\n"),
			table.concat({
				"╔═══[ KERNEL//ERR ]═══╗",
				"╠═╬═╣ ⟦◈⟧ ═══ ⟦◈⟧ ╠═╬═╣",
				"║█║ ║  ╔═══════╗  ║ ║█║",
				"╠═╩═╣  ║PANIC!!║  ╠═╩═╣",
				"╚╦══╩══╩═══════╩══╩══╦╝",
				"◄╩══►  \\▀/   \\▀/  ◄══╩►",
			}, "\n"),
			table.concat({
				"╔═══[ KERNEL//ERR ]═══╗",
				"╠═╦═╣ ⟦★⟧ ═╬═ ⟦★⟧ ╠═╦═╣",
				"║▒║ ║  ╔═══════╗  ║ ║▒║",
				"╠═╩═╣  ║ERR_999║  ╠═╩═╣",
				"╚╦══╩══╩═══════╩══╩══╦╝",
				"◄╩══►  /▀\\   /▀\\  ◄══╩►",
			}, "\n"),
		},
	},
	boss_overlord = {
		color = "#FF2244",
		scale = 2.2,
		canMirror = false,
		frames = {
			table.concat({
				"/\\^\\   ╔═▲═Ψ═▲═╗   /^/\\",
				"◄▓▓█═══╣ [◉_◉] ╠═══█▓▓►",
				"◄▒▒▓═══╣ \\▲▼▲/ ╠═══▓▒▒►",
				" \\/v\\  ╠═╬███╬═╣  /v\\/ ",
				"       ║▓║║Ψ║║▓║       ",
				"      _╝ ╚╝ ╚╝ ╚_      ",
			}, "\n"),
			table.concat({
				"\\/^/   ╔═▲═Ψ═▲═╗   \\^\\/",
				"◄██▓═══╣ [★_★] ╠═══▓██►",
				"◄▓▓▒═══╣ /▼▲▼\\ ╠═══▒▓▓►",
				" /\\v/  ╠═╬▓█▓╬═╣  \\v/\\ ",
				"       ║█║║Ψ║║█║       ",
				"     _/  ╚╝ ╚╝  \\_     ",
			}, "\n"),
			table.concat({
				"/\\^\\   ╔═☼═Ψ═☼═╗   /^/\\",
				"◄▒▓█═══╣ [◉_◉] ╠═══█▓▒►",
				"◄░▒▓═══╣ \\═╬═/ ╠═══▓▒░►",
				" \\/v\\  ╠═╬███╬═╣  /v\\/ ",
				"       ║▓║║Ψ║║▓║       ",
				"      _╝ ╚╝ ╚╝ ╚_      ",
			}, "\n"),
		},
	},

	-- 3 SPECIAL DONATE MOBS
	donate_goblin = {
		color = "#FFD700",
		scale = 1.16,
		canMirror = false,
		frames = {
			" /▲_▲\\ ╔═╗\n◄(°v°)─╣$║\n /▓▓▓\\ ╚═╝\n _╝ ╚_    ",
			" /▲_▲\\ ╔$╗\n◄($v$)─╣█║\n /███\\ ╚═╝\n_/   \\_   ",
			" /▲_▲\\ [$]\n◄(°v°)─/▓\\\n \\▓▓▓/ ╚═╝\n _/ \\_    ",
		},
	},
	donate_mimic = {
		color = "#FF9900",
		scale = 1.26,
		canMirror = false,
		frames = {
			"╔═══╦═══╗\n║▼▲▼▲▼▲▼║\n╠═╣[M]╠═╣\n╚═╩═══╩═╝",
			"╔═══╦═══╗\n╠▲▼▲▼▲▼▲╣\n║ ☠[M]☠ ║\n╚═╩═══╩═╝",
			"╔═══╦═══╗\n║▼ ▼ ▼ ▼║\n╠╣[$M$]╠╣\n╚═╩═══╩═╝",
		},
	},
	donate_chaos_boss = {
		color = "#FF00FF",
		scale = 2.4,
		canMirror = false,
		frames = {
			table.concat({
				"╔══« [ Ω  C H A O S ] »══╗",
				"◄▓█╣  <◉>  //\\\\  <◉>  ╠█▓►",
				"◄▒░╣ ══╬══ [██] ══╬══ ╠░▒►",
				" \\▀╠═══╩══\\▲▼▼▲/══╩═══╣▀/ ",
				"   ║ 01 ▓█ [ΩΩ] █▓ 10 ║   ",
				"  _╝══╝  ╚╝    ╚╝  ╚══╚_  ",
			}, "\n"),
			table.concat({
				"╔══» [ Ω  C H A O S ] «══╗",
				"◄█▒╣  <★>  \\\\//  <★>  ╠▒█►",
				"◄▓█╣ ══╬══ [▒▒] ══╬══ ╠█▓►",
				" /▀╠═══╩══/▼▲▲▼\\══╩═══╣▀\\ ",
				"   ║ 10 █▓ [◈◈] ▓█ 01 ║   ",
				" _/═══╝  ╚╝    ╚╝  ╚═══\\_ ",
			}, "\n"),
			table.concat({
				"╔══« [ Ω  C H A O S ] »══╗",
				"◄░▓╣  [◉]  ═╬╬═  [◉]  ╠▓░►",
				"◄█▒╣ ══╬══ <ΩΩ> ══╬══ ╠▒█►",
				" \\▀╠═══╩══\\════/══╩═══╣▀/ ",
				"   ║ ## ▒█ [██] █▒ ## ║   ",
				"  _╝══╝  ╚╝    ╚╝  ╚══╚_  ",
			}, "\n"),
			table.concat({
				"╔══» [ Ω  C H A O S ] «══╗",
				"◄▓█╣  <◈>  //\\\\  <◈>  ╠█▓►",
				"◄▒▓╣ ═╬╬═  [ΩΩ]  ═╬╬═ ╠▓▒►",
				" /▀╠═══╩══\\▲╬╬▲/══╩═══╣▀\\ ",
				"   ║ ERR █ [★★] █ ERR ║   ",
				" _/═══╝  ╚╝    ╚╝  ╚═══\\_ ",
			}, "\n"),
		},
	},
} :: { [string]: MobArt }

-- ============================================================================
-- 16 WEAPON / PROJECTILE GLYPHS (8 Base + 8 Evolved)
-- ============================================================================
AsciiArt.Weapons = {
	-- BASE 8
	whip = {
		color = "#E6F2FF",
		isGroundAura = false,
		frames = {
			"═══╬═══>>",
			"≈≈═╬══>>>",
			"───╬════>",
		},
	},
	wand = {
		color = "#55DDFF",
		isGroundAura = false,
		frames = {
			"--->*",
			"═══>✦",
			"──◈>*",
		},
	},
	garlic = {
		color = "#FFEEAA",
		isGroundAura = true,
		frames = {
			table.concat({
				"    . · ─ ═ ─ · .    ",
				"  ·   . ─ ~ ─ .   ·  ",
				" │  /   ·   ·   \\  │ ",
				" ═ │  ·   ☼   ·  │ ═ ",
				" │  \\   ·   ·   /  │ ",
				"  ·   ' ─ ~ ─ '   ·  ",
				"    ' · ─ ═ ─ · '    ",
			}, "\n"),
			table.concat({
				"    · ─ ═ ╬ ═ ─ ·    ",
				"  .   ─ ~ · ~ ─   .  ",
				" /  │   *   *   │  \\ ",
				" ╬ ─  *   ☼   *  ─ ╬ ",
				" \\  │   *   *   │  / ",
				"  '   ─ ~ · ~ ─   '  ",
				"    · ─ ═ ╬ ═ ─ ·    ",
			}, "\n"),
		},
	},
	bible = {
		color = "#FFCC44",
		isGroundAura = false,
		frames = {
			"╔═╗\n║§║\n╚═╝",
			"◄╦►\n[§]\n◄╩►",
		},
	},
	knife = {
		color = "#E0ECFF",
		isGroundAura = false,
		frames = {
			">>->",
			"═>>►",
		},
	},
	lightning = {
		color = "#77EEFF",
		isGroundAura = false,
		frames = {
			"  ⚡/\\  \n  / /  \n  \\ \\  \n  /▼/  \n  ✶✶   ",
			"  /\\⚡  \n  \\ \\  \n  / /  \n  \\▼\\  \n  *╬*  ",
		},
	},
	water = {
		color = "#33AAFF",
		isGroundAura = true,
		frames = {
			table.concat({
				"   . ~ ≈ ~ .   ",
				" ~ ≈ ▓░▒░▓ ≈ ~ ",
				"≈ ▓░▒█████▒░▓ ≈",
				" ~ ≈ ▓░▒░▓ ≈ ~ ",
				"   ' ~ ≈ ~ '   ",
			}, "\n"),
			table.concat({
				"   ~ ≈ ~ ≈ ~   ",
				" ≈ ░▓▒███▒▓░ ≈ ",
				"~ ▒▓██░☼░██▓▒ ~",
				" ≈ ░▓▒███▒▓░ ≈ ",
				"   ~ ≈ ~ ≈ ~   ",
			}, "\n"),
		},
	},
	cross = {
		color = "#FFEE77",
		isGroundAura = false,
		frames = {
			" ║ \n═╬═\n ║ ",
			"\\ /\n[┼]\n/ \\",
		},
	},

	-- EVOLVED 8
	bloody_stream = {
		color = "#FF2244",
		isGroundAura = false,
		frames = {
			"═══╬▓██▓══>>>",
			"≈≈═╬█▓▓█═══>>",
			"═══╬▒██▒════»",
		},
	},
	holy_compiler = {
		color = "#00FFCC",
		isGroundAura = false,
		frames = {
			"═══◈═══>*",
			"══<◉>══>★",
		},
	},
	soul_eater = {
		color = "#FF3377",
		isGroundAura = true,
		frames = {
			table.concat({
				"    ╔ ═ ─ Ψ ─ ═ ╗    ",
				"  ╔   . ═ ╬ ═ .   ╗  ",
				" ║  /   ◈   ◈   \\  ║ ",
				" Ψ ╬  ◈   ☠   ◈  ╬ Ψ ",
				" ║  \\   ◈   ◈   /  ║ ",
				"  ╚   ' ═ ╬ ═ '   ╝  ",
				"    ╚ ═ ─ Ψ ─ ═ ╝    ",
			}, "\n"),
			table.concat({
				"    ╔ ─ Ψ ═ Ψ ─ ╗    ",
				"  ╔   ═ ◈ · ◈ ═   ╗  ",
				" ║  │   ★   ★   │  ║ ",
				" ╬ ═  ★   Ψ   ★  ═ ╬ ",
				" ║  │   ★   ★   │  ║ ",
				"  ╚   ═ ◈ · ◈ ═   ╝  ",
				"    ╚ ─ Ψ ═ Ψ ─ ╝    ",
			}, "\n"),
		},
	},
	unholy_vespers = {
		color = "#CC44FF",
		isGroundAura = false,
		frames = {
			"╔═Ψ═╗\n╠☠§☠╣\n╚═Ψ═╝",
			"◄═╦═►\n[☠§☠]\n◄═╩═►",
		},
	},
	thousand_edge = {
		color = "#FF6699",
		isGroundAura = false,
		frames = {
			"»»══►",
			"═»»═►",
		},
	},
	storm_loop = {
		color = "#44FFFF",
		isGroundAura = false,
		frames = {
			" ⚡/\\⚡ \n //\\\\ \n \\\\// \n /▼▼\\ \n ◄╬╬► ",
			" /⚡\\  \n \\\\// \n //\\\\ \n \\▼▼/ \n ★╬╬★ ",
		},
	},
	la_borra = {
		color = "#44DDFF",
		isGroundAura = true,
		frames = {
			table.concat({
				"    ~ ≈ ◈ ≈ ~    ",
				"  ≈ ░▒▓▓█▓▓▒░ ≈  ",
				" ~ ▒▓██░◉░██▓▒ ~ ",
				" ◈ ▓█░◉███◉░█▓ ◈ ",
				" ~ ▒▓██░◉░██▓▒ ~ ",
				"  ≈ ░▒▓▓█▓▓▒░ ≈  ",
				"    ~ ≈ ◈ ≈ ~    ",
			}, "\n"),
			table.concat({
				"    ≈ ~ ◉ ~ ≈    ",
				"  ~ ▒▓▓███▓▓▒ ~  ",
				" ≈ ▓█░◈▓▓▓◈░█▓ ≈ ",
				" ◉ ██▓◈░★░◈▓██ ◉ ",
				" ≈ ▓█░◈▓▓▓◈░█▓ ≈ ",
				"  ~ ▒▓▓███▓▓▒ ~  ",
				"    ≈ ~ ◉ ~ ≈    ",
			}, "\n"),
		},
	},
	heaven_sword = {
		color = "#FFF066",
		isGroundAura = false,
		frames = {
			"══╬═════>",
			"═╔╬╗════»",
			"══╬▓██══>",
		},
	},
} :: { [string]: WeaponArt }

-- Fix wand frame 2 character to pure CP437 star so every device renders cleanly
AsciiArt.Weapons.wand.frames[2] = "═══>★"
AsciiArt.Weapons.lightning.frames[1] = "  ⚡/\\  \n  / /  \n  \\ \\  \n  /▼/  \n  *╬*  "

-- ============================================================================
-- 11 PICKUPS
-- ============================================================================
AsciiArt.Pickups = {
	xp1 = {
		color = "#44CCFF",
		scale = 0.85,
		frames = { "♦", "·♦·" },
	},
	xp2 = {
		color = "#44FF88",
		scale = 0.95,
		frames = { "◆", "·◆·" },
	},
	xp3 = {
		color = "#FF4477",
		scale = 1.08,
		frames = { "★", "*★*" },
	},
	xp4 = {
		color = "#FFEE44",
		scale = 1.25,
		frames = { "❖", "◄❖►" },
	},
	gold = {
		color = "#FFD700",
		scale = 1.0,
		frames = { "($)", "[＄]" },
	},
	crystal = {
		color = "#CC66FF",
		scale = 1.12,
		frames = { "[❖]", "<❖>" },
	},
	chicken = {
		color = "#FF7755",
		scale = 1.08,
		frames = { "[♥]", "<♥>" },
	},
	magnet = {
		color = "#55AAFF",
		scale = 1.12,
		frames = { "(Ω)", "«(Ω)»" },
	},
	nuke = {
		color = "#FF3300",
		scale = 1.24,
		frames = { "<☢>", "◄<☢>►" },
	},
	chest = {
		color = "#FFD700",
		scale = 1.45,
		frames = {
			"╔═╦═╗\n╚═╩═╝",
			"*╔╦╗*\n╚═╩═╝",
		},
	},
	floor_passive = {
		color = "#FFEE66",
		scale = 1.22,
		frames = { "[★]", "◄[★]►" },
	},
} :: { [string]: PickupArt }

-- Keep gold frame 2 strict monospace width
AsciiArt.Pickups.gold.frames[2] = "<$>"

-- ============================================================================
-- 4 BREAKABLES
-- ============================================================================
AsciiArt.Breakables = {
	torch = {
		color = "#FF9933",
		frames = {
			" (☼) \n ║▓║ \n ╚═╝ ",
			" *☼* \n ║▒║ \n ╚═╝ ",
			" (★) \n ║▓║ \n ╚═╝ ",
		},
	},
	pillar = {
		color = "#B8C8DC",
		frames = {
			"╔═══╗\n║░╬░║\n╚═══╝",
			"╔═══╗\n║▒╬▒║\n╚═══╝",
		},
	},
	bookshelf = {
		color = "#DDA866",
		frames = {
			"╔╦═╦╗\n╠╬≡╬╣\n╚╩═╩╝",
			"╔╦═╦╗\n╠≡╬≡╣\n╚╩═╩╝",
		},
	},
	node = {
		color = "#33FFCC",
		frames = {
			" ╔╦╗ \n◄╣◈╠►\n ╚╩╝ ",
			" ╔╬╗ \n◄╣◉╠►\n ╚╩╝ ",
		},
	},
} :: { [string]: BreakableArt }

-- ============================================================================
-- 4 STAGE ENVIRONMENT THEMES
-- ============================================================================
AsciiArt.Stages = {
	forest = {
		id = "forest",
		name = "Darkwood Terminal",
		bgHex = "#061009",
		gridHex = "#1A4226",
		accentHex = "#39CC6E",
		floorGlyphs = { ".", ",", "'", "·", ";", "`" },
		landmarks = {
			{
				"  /▲\\  ",
				" /▓▓▓\\ ",
				"  _║_  ",
			},
			{
				"  /☼\\  ",
				" /░█░\\ ",
				"  ═╩═  ",
			},
			{
				" .─╦─. ",
				" (░▓░) ",
				"  ╚═╝  ",
			},
		},
		wallGlyph = "╬═══╬",
	},
	library = {
		id = "library",
		name = "Forbidden Archive",
		bgHex = "#0D0914",
		gridHex = "#33254A",
		accentHex = "#B388FF",
		floorGlyphs = { "·", ":", ".", "+", "─", "·" },
		landmarks = {
			{
				"╔╦═══╦╗",
				"╠╬≡§≡╬╣",
				"╚╩═══╩╝",
			},
			{
				" ☼   ☼ ",
				" ╚═╦═╝ ",
				"  ═╩═  ",
			},
			{
				" ╔═══╗ ",
				" ║[≡]║ ",
				" ╚═══╝ ",
			},
		},
		wallGlyph = "╬═══╬",
	},
	mainframe = {
		id = "mainframe",
		name = "Root Mainframe",
		bgHex = "#040D12",
		gridHex = "#134252",
		accentHex = "#00F0FF",
		floorGlyphs = { "0", "1", "·", "+", "─", "│" },
		landmarks = {
			{
				"╔═════╗",
				"║01◈10║",
				"╚══╦══╝",
			},
			{
				" ┬───┬ ",
				" ├◈═◈┤ ",
				" ┴───┴ ",
			},
			{
				"╔═╦═╦═╗",
				"║▓║█║▓║",
				"╚═╩═╩═╝",
			},
		},
		wallGlyph = "╬═══╬",
	},
	chapel = {
		id = "chapel",
		name = "Crimson Chapel",
		bgHex = "#12060A",
		gridHex = "#451926",
		accentHex = "#FF3355",
		floorGlyphs = { "·", "+", ".", "┼", ":", "·" },
		landmarks = {
			{
				"  /┼\\  ",
				" ║░Ψ░║ ",
				" ╚═══╝ ",
			},
			{
				" ╔═▲═╗ ",
				" ║ ║ ║ ",
				" ╩═╩═╩ ",
			},
			{
				"  (☼)  ",
				" ╔═╬═╗ ",
				" ╚═══╝ ",
			},
		},
		wallGlyph = "╬═══╬",
	},
} :: { [string]: StageTheme }

-- ============================================================================
-- HELPER FUNCTIONS
-- ============================================================================

function AsciiArt.getHeroFrame(heroId: string, frameIdx: number?, facing: any?, remapFn: RemapFn): string
	local hero = AsciiArt.Heroes[heroId] or AsciiArt.Heroes.antonio
	local raw = pickFrame(hero.frames, frameIdx)
	if hero.canMirror and isLeftFacing(facing) then
		raw = mirrorAsciiBlock(raw)
	end
	return AsciiArt.colorize(raw, hero.color, remapFn)
end

function AsciiArt.getHeroIcon(heroId: string): (string, string)
	local hero = AsciiArt.Heroes[heroId] or AsciiArt.Heroes.antonio
	return hero.icon, hero.color
end

function AsciiArt.getMobFrame(
	asciiId: string,
	frameIdx: number?,
	facing: any?,
	hitFlash: boolean?,
	remapFn: RemapFn
): (string, number)
	local mob = AsciiArt.Mobs[asciiId] or AsciiArt.Mobs.bat
	local raw = pickFrame(mob.frames, frameIdx)
	if mob.canMirror and isLeftFacing(facing) then
		raw = mirrorAsciiBlock(raw)
	end
	if hitFlash then
		return AsciiArt.colorize(raw, "#FFFFFF", nil), mob.scale
	end
	return AsciiArt.colorize(raw, mob.color, remapFn), mob.scale
end

function AsciiArt.getProjectileArt(asciiId: string, frameIdx: number?, colorHex: string?, remapFn: RemapFn): string
	local weapon = AsciiArt.Weapons[asciiId] or AsciiArt.Weapons.wand
	local raw = pickFrame(weapon.frames, frameIdx)
	local hex = if colorHex and #colorHex >= 4 then colorHex else weapon.color
	return AsciiArt.colorize(raw, hex, remapFn)
end

function AsciiArt.getPickupArt(kind: string, frameIdx: number?, remapFn: RemapFn): (string, number)
	local pickup = AsciiArt.Pickups[kind] or AsciiArt.Pickups.xp1
	local raw = pickFrame(pickup.frames, frameIdx)
	return AsciiArt.colorize(raw, pickup.color, remapFn), pickup.scale
end

function AsciiArt.getBreakableArt(asciiId: string, frameIdx: number?, remapFn: RemapFn): string
	local brk = AsciiArt.Breakables[asciiId] or AsciiArt.Breakables.torch
	local raw = pickFrame(brk.frames, frameIdx)
	return AsciiArt.colorize(raw, brk.color, remapFn)
end

function AsciiArt.getStageTheme(stageId: string?): StageTheme
	if stageId and AsciiArt.Stages[stageId] then
		return AsciiArt.Stages[stageId]
	end
	return AsciiArt.Stages.forest
end

return AsciiArt
