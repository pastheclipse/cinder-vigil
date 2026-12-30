--!strict
-- UITheme.luau
-- European Dark-Gothic Reliquary UI Design System for Cinder Vigil.
-- Forged antique iron, weathered cathedral stone gradients, burnished brass/gold filigree,
-- beveled progress casings, razor-crisp typography, and smooth hover tweens (ZERO layout shifts!).

local TweenService = game:GetService("TweenService")

local UITheme = {}

-- ============================================================================
-- COLOR PALETTE (Obsidian Stone, Forged Iron, Antique Burnished Gold & Blood)
-- ============================================================================
UITheme.Colors = {
	Void = Color3.fromRGB(7, 8, 12),
	ObsidianDeep = Color3.fromRGB(10, 11, 15),
	GlassDark = Color3.fromRGB(15, 16, 22),        -- #0F1016 warm cathedral obsidian
	Surface = Color3.fromRGB(23, 24, 32),          -- #171820 carved dark slate
	SurfaceHover = Color3.fromRGB(33, 34, 44),     -- #21222C
	SurfaceActive = Color3.fromRGB(40, 36, 36),    -- #282424 warm ember-iron
	HeaderBar = Color3.fromRGB(16, 16, 22),
	Border = Color3.fromRGB(78, 70, 60),           -- #4E463C forged antique iron-bronze
	BorderSubtle = Color3.fromRGB(48, 45, 44),
	BorderGold = Color3.fromRGB(194, 156, 88),     -- #C29C58 burnished cathedral gold
	Bronze = Color3.fromRGB(142, 112, 68),
	IronHighlight = Color3.fromRGB(118, 108, 96),

	TextPrimary = Color3.fromRGB(236, 228, 214),   -- #ECE4D6 antique parchment ivory
	TextSecondary = Color3.fromRGB(166, 158, 146), -- #A69E92 weathered stone
	TextMuted = Color3.fromRGB(118, 112, 104),
	TextDark = Color3.fromRGB(16, 14, 14),

	Gold = Color3.fromRGB(224, 184, 108),          -- #E0B86C chalice gold
	GoldBright = Color3.fromRGB(248, 216, 146),
	Crimson = Color3.fromRGB(214, 72, 78),         -- #D6484E blood ruby
	CrimsonDark = Color3.fromRGB(112, 30, 38),
	Teal = Color3.fromRGB(82, 198, 174),           -- #52C6AE verdigris arcane
	Sapphire = Color3.fromRGB(94, 166, 240),       -- #5EA6F0 lunar sapphire
	Violet = Color3.fromRGB(174, 126, 232),        -- #AE7EE8 eclipse amethyst
	Amber = Color3.fromRGB(236, 166, 82),
	Sage = Color3.fromRGB(130, 186, 138),
	White = Color3.fromRGB(246, 242, 234),
}

UITheme.Transparency = {
	Glass = 0.12,
	GlassDeep = 0.08,
	Card = 0.06,
	Pill = 0.14,
	ModalBackdrop = 0.34,
}

UITheme.Radii = {
	Bar = 2,
	Button = 3,
	Card = 4,
	Modal = 5,
	Pill = 4,
}

-- ============================================================================
-- FONT HIERARCHY (European Serif Display + Crisp Clean Body & Tabular Mono)
-- ============================================================================
UITheme.Fonts = {
	Display = Enum.Font.Merriweather,     -- Classical gothic serif for titles & cathedral headers (full Cyrillic!)
	Heading = Enum.Font.GothamSemibold,   -- Crisp card titles & section headers
	Body = Enum.Font.Gotham,              -- Clean readable descriptions & tooltips
	Mono = Enum.Font.RobotoMono,          -- Numbers, timers, XP, hotkeys, stats
	MonoBold = Enum.Font.RobotoMono,
}

UITheme.HoverTweenInfo = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Curated semantic accent mapping (replaces harsh cyberpunk neons in UI without touching server configs)
local SEMANTIC_ACCENTS: { [string]: Color3 } = {
	-- Heroes
	antonio = Color3.fromRGB(76, 201, 176),     -- Emerald-Teal
	imelda = Color3.fromRGB(90, 168, 245),      -- Sapphire
	pasqualina = Color3.fromRGB(229, 192, 123), -- Warm Gold
	gennaro = Color3.fromRGB(224, 90, 108),     -- Crimson-Rose
	dracul = Color3.fromRGB(214, 64, 78),       -- Blood Ruby
	architect = Color3.fromRGB(172, 126, 232),  -- Ultraviolet Silver

	-- Stages
	forest = Color3.fromRGB(108, 176, 142),
	library = Color3.fromRGB(229, 192, 123),
	mainframe = Color3.fromRGB(90, 186, 218),
	chapel = Color3.fromRGB(214, 96, 104),

	-- Base Weapons
	whip = Color3.fromRGB(76, 201, 176),
	wand = Color3.fromRGB(90, 168, 245),
	garlic = Color3.fromRGB(134, 192, 140),
	bible = Color3.fromRGB(229, 192, 123),
	knife = Color3.fromRGB(224, 102, 118),
	lightning = Color3.fromRGB(108, 214, 232),
	water = Color3.fromRGB(94, 162, 214),
	cross = Color3.fromRGB(238, 198, 116),

	-- Evolutions
	bloody_stream = Color3.fromRGB(232, 74, 94),
	holy_compiler = Color3.fromRGB(132, 232, 238),
	soul_eater = Color3.fromRGB(216, 66, 90),
	unholy_vespers = Color3.fromRGB(186, 134, 242),
	thousand_edge = Color3.fromRGB(236, 86, 126),
	storm_loop = Color3.fromRGB(122, 232, 246),
	la_borra = Color3.fromRGB(88, 194, 232),
	heaven_sword = Color3.fromRGB(246, 214, 128),

	-- Passives
	spinach = Color3.fromRGB(132, 192, 136),
	empty_tome = Color3.fromRGB(102, 184, 232),
	hollow_heart = Color3.fromRGB(224, 90, 104),
	pummarola = Color3.fromRGB(228, 114, 122),
	spellbinder = Color3.fromRGB(184, 142, 232),
	bracer = Color3.fromRGB(232, 176, 106),
	duplicator = Color3.fromRGB(102, 216, 224),
	attractorb = Color3.fromRGB(118, 158, 232),
	clover = Color3.fromRGB(126, 202, 150),
	stone_mask = Color3.fromRGB(229, 192, 123),
}

function UITheme.hexToColor3(hex: string?, fallback: Color3?): Color3
	if not hex or #hex < 6 then
		return fallback or UITheme.Colors.TextPrimary
	end
	local clean = string.gsub(hex, "#", "")
	if #clean ~= 6 then
		return fallback or UITheme.Colors.TextPrimary
	end
	local r = tonumber(string.sub(clean, 1, 2), 16) or 220
	local g = tonumber(string.sub(clean, 3, 4), 16) or 228
	local b = tonumber(string.sub(clean, 5, 6), 16) or 238
	return Color3.fromRGB(r, g, b)
end

-- Softens raw saturated hexes so everything matches dark-fantasy Ink & Ember harmony
function UITheme.getAccent(id: string?, fallbackHex: string?, fallbackColor: Color3?): Color3
	if id and SEMANTIC_ACCENTS[id] then
		return SEMANTIC_ACCENTS[id]
	end
	if fallbackHex then
		local raw = UITheme.hexToColor3(fallbackHex, fallbackColor)
		local h, s, v = raw:ToHSV()
		-- Desaturate harsh neon extremes slightly while keeping hue crisp
		return Color3.fromHSV(h, math.min(s, 0.62), math.clamp(v, 0.58, 0.94))
	end
	return fallbackColor or UITheme.Colors.Gold
end

-- CRITICAL FIX: Always uses ApplyStrokeMode.Border so UIStroke NEVER bloats text glyphs!
function UITheme.applyBorder(parent: Instance, color: Color3?, thickness: number?, transparency: number?): UIStroke
	local st = Instance.new("UIStroke")
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.LineJoinMode = Enum.LineJoinMode.Round
	st.Color = color or UITheme.Colors.Border
	st.Thickness = thickness or 1
	st.Transparency = transparency or 0
	st.Parent = parent
	return st
end

function UITheme.applyCorner(parent: Instance, radiusPx: number?): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radiusPx or UITheme.Radii.Card)
	c.Parent = parent
	return c
end

function UITheme.applyPadding(parent: Instance, top: number, right: number, bottom: number, left: number): UIPadding
	local p = Instance.new("UIPadding")
	p.PaddingTop = UDim.new(0, top)
	p.PaddingRight = UDim.new(0, right)
	p.PaddingBottom = UDim.new(0, bottom)
	p.PaddingLeft = UDim.new(0, left)
	p.Parent = parent
	return p
end

function UITheme.attachHover(
	btn: GuiButton,
	defaultBg: Color3,
	hoverBg: Color3,
	borderStroke: UIStroke?,
	defaultBorder: Color3?,
	hoverBorder: Color3?
)
	btn.MouseEnter:Connect(function()
		TweenService:Create(btn, UITheme.HoverTweenInfo, { BackgroundColor3 = hoverBg }):Play()
		if borderStroke and hoverBorder then
			TweenService:Create(borderStroke, UITheme.HoverTweenInfo, { Color = hoverBorder }):Play()
		end
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(btn, UITheme.HoverTweenInfo, { BackgroundColor3 = defaultBg }):Play()
		if borderStroke and defaultBorder then
			TweenService:Create(borderStroke, UITheme.HoverTweenInfo, { Color = defaultBorder }):Play()
		end
	end)
end

function UITheme.applyStoneGradient(parent: GuiObject, topTint: Color3?, botTint: Color3?): UIGradient
	local existing = parent:FindFirstChild("_GothicGrad")
	if existing and existing:IsA("UIGradient") then
		existing:Destroy()
	end
	local grad = Instance.new("UIGradient")
	grad.Name = "_GothicGrad"
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, topTint or Color3.fromRGB(255, 252, 244)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(218, 214, 208)),
		ColorSequenceKeypoint.new(1, botTint or Color3.fromRGB(156, 152, 150)),
	})
	grad.Parent = parent
	return grad
end

-- Adds non-interactive double-bevel inner iron filigree frame, tapered top/bottom antique gold hairlines,
-- and optional 4-corner forged diamond studs (attach ONLY to non-UIListLayout container panels!).
function UITheme.addGothicFiligree(panel: GuiObject, accentCol: Color3?, withCornerStuds: boolean?, withBottomRule: boolean?)
	local col = accentCol or UITheme.Colors.BorderGold
	local old = panel:FindFirstChild("_GothicFiligree")
	if old then old:Destroy() end

	local overlay = Instance.new("Frame")
	overlay.Name = "_GothicFiligree"
	overlay.BackgroundTransparency = 1
	overlay.BorderSizePixel = 0
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.ZIndex = math.max(1, panel.ZIndex)
	overlay.Active = false
	overlay.Parent = panel

	-- Inner recessed hairline bevel
	local inset = Instance.new("Frame")
	inset.Name = "InnerBevel"
	inset.BackgroundTransparency = 1
	inset.BorderSizePixel = 0
	inset.Position = UDim2.fromOffset(3, 3)
	inset.Size = UDim2.new(1, -6, 1, -6)
	inset.Active = false
	inset.Parent = overlay
	UITheme.applyCorner(inset, 2)
	UITheme.applyBorder(inset, col, 1, 0.72)

	-- Tapered top gilded filigree hairline
	local topRule = Instance.new("Frame")
	topRule.Name = "TopFiligree"
	topRule.BorderSizePixel = 0
	topRule.Position = UDim2.new(0, 8, 0, 1)
	topRule.Size = UDim2.new(1, -16, 0, 1)
	topRule.BackgroundColor3 = col
	topRule.BackgroundTransparency = 0.25
	topRule.Active = false
	topRule.Parent = overlay
	local tg = Instance.new("UIGradient")
	tg.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.22, 0.15),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(0.78, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	tg.Parent = topRule

	if withBottomRule then
		local botRule = topRule:Clone()
		botRule.Name = "BottomFiligree"
		botRule.Position = UDim2.new(0, 12, 1, -2)
		botRule.Size = UDim2.new(1, -24, 0, 1)
		botRule.BackgroundTransparency = 0.48
		botRule.Parent = overlay
	end

	-- Forged 4-corner antique diamond studs (rotated 45-deg metallic rivets)
	if withCornerStuds then
		local corners = {
			UDim2.new(0, 5, 0, 5),
			UDim2.new(1, -5, 0, 5),
			UDim2.new(0, 5, 1, -5),
			UDim2.new(1, -5, 1, -5),
		}
		for i, cPos in ipairs(corners) do
			local stud = Instance.new("Frame")
			stud.Name = "CornerStud_" .. i
			stud.AnchorPoint = Vector2.new(0.5, 0.5)
			stud.Position = cPos
			stud.Size = UDim2.fromOffset(4, 4)
			stud.Rotation = 45
			stud.BackgroundColor3 = col
			stud.BackgroundTransparency = 0.24
			stud.BorderSizePixel = 0
			stud.Active = false
			stud.Parent = overlay
		end
	end
end

-- Ornate tapered gothic horizontal divider rule with centered diamond crest
function UITheme.makeGothicDivider(parent: Instance, pos: UDim2, size: UDim2, accentCol: Color3?, withCrest: boolean?): Frame
	local col = accentCol or UITheme.Colors.BorderGold
	local wrap = Instance.new("Frame")
	wrap.Name = "GothicDivider"
	wrap.BackgroundTransparency = 1
	wrap.BorderSizePixel = 0
	wrap.Position = pos
	wrap.Size = size
	wrap.Active = false
	wrap.Parent = parent

	local line = Instance.new("Frame")
	line.AnchorPoint = Vector2.new(0, 0.5)
	line.Position = UDim2.fromScale(0, 0.5)
	line.Size = UDim2.new(1, 0, 0, 1)
	line.BackgroundColor3 = col
	line.BackgroundTransparency = 0.32
	line.BorderSizePixel = 0
	line.Active = false
	line.Parent = wrap
	local lg = Instance.new("UIGradient")
	lg.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.18, 0.15),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(0.82, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	lg.Parent = line

	if withCrest ~= false then
		local dia = Instance.new("Frame")
		dia.AnchorPoint = Vector2.new(0.5, 0.5)
		dia.Position = UDim2.fromScale(0.5, 0.5)
		dia.Size = UDim2.fromOffset(5, 5)
		dia.Rotation = 45
		dia.BackgroundColor3 = col
		dia.BackgroundTransparency = 0.14
		dia.BorderSizePixel = 0
		dia.Active = false
		dia.Parent = wrap
	end

	return wrap
end

-- Upgrades any HP / XP / Urn / Boss progress bar with recessed iron track & beveled specular sheen!
function UITheme.decorateProgressBar(track: Frame, fill: Frame, topCol: Color3?, botCol: Color3?, borderCol: Color3?)
	track.BackgroundColor3 = UITheme.Colors.ObsidianDeep
	local oldTrackStroke = track:FindFirstChildOfClass("UIStroke")
	if oldTrackStroke then
		oldTrackStroke.Color = borderCol or UITheme.Colors.Border
		oldTrackStroke.Thickness = 1
	else
		UITheme.applyBorder(track, borderCol or UITheme.Colors.Border, 1, 0.15)
	end

	local oldGrad = fill:FindFirstChild("_BarGrad")
	if oldGrad then oldGrad:Destroy() end
	local fg = Instance.new("UIGradient")
	fg.Name = "_BarGrad"
	fg.Rotation = 90
	fg.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, topCol or Color3.fromRGB(255, 250, 240)),
		ColorSequenceKeypoint.new(0.42, Color3.fromRGB(224, 220, 214)),
		ColorSequenceKeypoint.new(1, botCol or Color3.fromRGB(142, 134, 132)),
	})
	fg.Parent = fill

	local oldSheen = fill:FindFirstChild("_TopSheen")
	if oldSheen then oldSheen:Destroy() end
	local sheen = Instance.new("Frame")
	sheen.Name = "_TopSheen"
	sheen.BackgroundColor3 = Color3.fromRGB(255, 250, 238)
	sheen.BackgroundTransparency = 0.72
	sheen.BorderSizePixel = 0
	sheen.Position = UDim2.fromOffset(0, 0)
	sheen.Size = UDim2.new(1, 0, 0, 2)
	sheen.Active = false
	sheen.Parent = fill
end

function UITheme.makeGlassPanel(
	parent: Instance,
	size: UDim2,
	pos: UDim2,
	radius: number?,
	borderCol: Color3?,
	bgTrans: number?
): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = UITheme.Colors.GlassDark
	f.BackgroundTransparency = bgTrans or UITheme.Transparency.Glass
	f.BorderSizePixel = 0
	f.Size = size
	f.Position = pos
	f.Parent = parent
	UITheme.applyCorner(f, radius or UITheme.Radii.Card)
	UITheme.applyBorder(f, borderCol or UITheme.Colors.Border, 1, 0)
	UITheme.applyStoneGradient(f, Color3.fromRGB(255, 250, 242), Color3.fromRGB(148, 146, 152))
	return f
end

function UITheme.makeLabel(
	parent: Instance,
	text: string,
	size: UDim2,
	pos: UDim2,
	color: Color3?,
	textSize: number?,
	alignX: Enum.TextXAlignment?,
	font: Enum.Font?,
	worldShadow: boolean?
): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.Size = size
	l.Position = pos
	l.Font = font or UITheme.Fonts.Body
	l.Text = text
	l.TextColor3 = color or UITheme.Colors.TextPrimary
	l.TextSize = textSize or 13
	l.TextXAlignment = alignX or Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.TextWrapped = true
	l.RichText = false
	-- Keep text razor-sharp: NO muddy outline inside dark panels; subtle shadow only if floating over world
	l.TextStrokeColor3 = Color3.fromRGB(5, 7, 10)
	l.TextStrokeTransparency = if worldShadow then 0.65 else 1
	l.Parent = parent
	return l
end

export type ButtonOpts = {
	text: string,
	size: UDim2,
	pos: UDim2?,
	accent: Color3?,
	textColor: Color3?,
	bgColor: Color3?,
	hoverBg: Color3?,
	borderColor: Color3?,
	hoverBorder: Color3?,
	textSize: number?,
	font: Enum.Font?,
	radius: number?,
	iconObj: GuiObject?,
	iconGap: number?,
	alignLeft: boolean?,
	onClick: (() -> ())?,
	onHoverClickSfx: (() -> ())?,
}

function UITheme.makeButton(parent: Instance, opts: ButtonOpts): (TextButton, UIStroke, TextLabel)
	local baseBg = opts.bgColor or UITheme.Colors.Surface
	local hBg = opts.hoverBg or UITheme.Colors.SurfaceHover
	local baseBorder = opts.borderColor or UITheme.Colors.Border
	local hBorder = opts.hoverBorder or opts.accent or UITheme.Colors.Gold

	local btn = Instance.new("TextButton")
	btn.BackgroundColor3 = baseBg
	btn.BackgroundTransparency = 0.04
	btn.BorderSizePixel = 0
	btn.Size = opts.size
	btn.Position = opts.pos or UDim2.new()
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.Parent = parent
	UITheme.applyCorner(btn, opts.radius or UITheme.Radii.Button)
	local stroke = UITheme.applyBorder(btn, baseBorder, 1, 0)
	-- Sculpted beveled metal gradient + subtle top specular bevel line on every Gothic button!
	UITheme.applyStoneGradient(btn, Color3.fromRGB(255, 252, 246), Color3.fromRGB(172, 168, 166))
	local topLip = Instance.new("Frame")
	topLip.Name = "_TopBevel"
	topLip.BackgroundColor3 = Color3.fromRGB(255, 244, 222)
	topLip.BackgroundTransparency = 0.84
	topLip.BorderSizePixel = 0
	topLip.Position = UDim2.new(0, 4, 0, 1)
	topLip.Size = UDim2.new(1, -8, 0, 1)
	topLip.Active = false
	topLip.Parent = btn

	local inner = Instance.new("Frame")
	inner.Name = "Content"
	inner.BackgroundTransparency = 1
	inner.Size = UDim2.fromScale(1, 1)
	inner.Active = false
	inner.Parent = btn

	local lbl: TextLabel
	if opts.iconObj then
		local list = Instance.new("UIListLayout")
		list.FillDirection = Enum.FillDirection.Horizontal
		list.HorizontalAlignment = if opts.alignLeft then Enum.HorizontalAlignment.Left else Enum.HorizontalAlignment.Center
		list.VerticalAlignment = Enum.VerticalAlignment.Center
		list.Padding = UDim.new(0, opts.iconGap or 7)
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Parent = inner
		if opts.alignLeft then
			UITheme.applyPadding(inner, 0, 10, 0, 12)
		else
			UITheme.applyPadding(inner, 0, 8, 0, 8)
		end

		opts.iconObj.LayoutOrder = 1
		opts.iconObj.Parent = inner

		lbl = Instance.new("TextLabel")
		lbl.Name = "Label"
		lbl.BackgroundTransparency = 1
		lbl.AutomaticSize = Enum.AutomaticSize.X
		lbl.Size = UDim2.new(0, 0, 1, 0)
		lbl.Font = opts.font or UITheme.Fonts.Mono
		lbl.Text = opts.text
		lbl.TextColor3 = opts.textColor or opts.accent or UITheme.Colors.TextPrimary
		lbl.TextSize = opts.textSize or 12
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextYAlignment = Enum.TextYAlignment.Center
		lbl.TextWrapped = false
		lbl.TextStrokeTransparency = 1
		lbl.LayoutOrder = 2
		lbl.Active = false
		lbl.Parent = inner
	else
		lbl = Instance.new("TextLabel")
		lbl.Name = "Label"
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.new(1, -12, 1, 0)
		lbl.Position = UDim2.fromOffset(6, 0)
		lbl.Font = opts.font or UITheme.Fonts.Mono
		lbl.Text = opts.text
		lbl.TextColor3 = opts.textColor or opts.accent or UITheme.Colors.TextPrimary
		lbl.TextSize = opts.textSize or 12
		lbl.TextXAlignment = if opts.alignLeft then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
		lbl.TextYAlignment = Enum.TextYAlignment.Center
		lbl.TextWrapped = true
		lbl.TextStrokeTransparency = 1
		lbl.Active = false
		lbl.Parent = inner
	end

	UITheme.attachHover(btn, baseBg, hBg, stroke, baseBorder, hBorder)

	btn.MouseButton1Click:Connect(function()
		if opts.onHoverClickSfx then
			opts.onHoverClickSfx()
		end
		if opts.onClick then
			opts.onClick()
		end
	end)

	return btn, stroke, lbl
end

return UITheme
