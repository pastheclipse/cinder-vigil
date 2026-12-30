--!strict
--!optimize 2
-- BossAndDefeatBannerUI.luau
-- Soulsborne / Bloodborne full-width cinematic letterbox banners & persistent Blood Moon edge vignette:
--   1. Pulsing crimson Blood Moon screen vignette (zero per-frame allocations)
--   2. "КРОВАВАЯ ЛУНА ВЗОШЛА" / "THE BLOOD MOON RISES" atmospheric omen banner
--   3. "ПРОБУДИЛСЯ СТРАЖ · УР. XX" / "WARDEN AWAKENS · LV. XX" Milestone & District Boss arrival banner
--   4. "СТРАЖ ПОВЕРЖЕН" / "WARDEN FELLED" gilded Soulsborne boss-kill triumph banner
--   5. "ДОЗОР ПАЛ" / "THE VIGIL FALLS" dramatic crimson letterbox defeat screen before Run Summary

local TweenService = game:GetService("TweenService")

local BossAndDefeatBannerUI = {}

local rootGui: ScreenGui? = nil
local vignetteEdges: { Frame } = {}
local bannerHolder: Frame? = nil
local defeatOverlay: TextButton? = nil
local audioRef: any = nil

local bannerToken = 0
local defeatToken = 0
local vignetteClock = 0
local lastVignetteIntensity = -1

local function makeEdgeStrip(parent: Instance, name: string, pos: UDim2, size: UDim2, rot: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = Color3.fromRGB(168, 22, 42)
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Position = pos
	f.Size = size
	f.Active = false
	f.Parent = parent

	local grad = Instance.new("UIGradient")
	grad.Rotation = rot
	grad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, 0.0),
		NumberSequenceKeypoint.new(0.42, 0.58),
		NumberSequenceKeypoint.new(1.0, 1.0),
	})
	grad.Parent = f
	return f
end

function BossAndDefeatBannerUI.init(playerGui: PlayerGui, audioMgr: any?)
	audioRef = audioMgr
	if rootGui then
		rootGui:Destroy()
		rootGui = nil
	end
	table.clear(vignetteEdges)

	local sg = Instance.new("ScreenGui")
	sg.Name = "CinderVigilCinematicBanners"
	sg.IgnoreGuiInset = true
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 48
	sg.Parent = playerGui
	rootGui = sg

	-- 4 subtle feathered crimson screen-edge vignette strips for Blood Moon Shift (never obscures combat!)
	local vigWrap = Instance.new("Frame")
	vigWrap.Name = "BloodMoonVignette"
	vigWrap.BackgroundTransparency = 1
	vigWrap.Size = UDim2.fromScale(1, 1)
	vigWrap.ZIndex = 1
	vigWrap.Active = false
	vigWrap.Parent = sg

	table.insert(vignetteEdges, makeEdgeStrip(vigWrap, "TopEdge", UDim2.fromScale(0, 0), UDim2.new(1, 0, 0, 88), 90))
	table.insert(vignetteEdges, makeEdgeStrip(vigWrap, "BotEdge", UDim2.new(0, 0, 1, -88), UDim2.new(1, 0, 0, 88), 270))
	table.insert(vignetteEdges, makeEdgeStrip(vigWrap, "LeftEdge", UDim2.fromScale(0, 0), UDim2.new(0, 96, 1, 0), 0))
	table.insert(vignetteEdges, makeEdgeStrip(vigWrap, "RightEdge", UDim2.new(1, -96, 0, 0), UDim2.new(0, 96, 1, 0), 180))

	local bh = Instance.new("Frame")
	bh.Name = "BannerHolder"
	bh.BackgroundTransparency = 1
	bh.Size = UDim2.fromScale(1, 1)
	bh.ZIndex = 5
	bh.Active = false
	bh.Parent = sg
	bannerHolder = bh
end

function BossAndDefeatBannerUI.updateBloodMoon(intensity: number, dt: number)
	if #vignetteEdges == 0 then return end
	local bm = math.clamp(intensity or 0, 0, 1)
	vignetteClock += math.clamp(dt or 0.016, 0.001, 0.1)
	if bm < 0.01 and lastVignetteIntensity <= 0 then
		return
	end
	lastVignetteIntensity = bm
	local pulse = 0.90 + 0.10 * math.sin(vignetteClock * 2.2)
	-- Keep vignette tasteful: max edge opacity ~0.46 at bm=1.0, completely clear center
	local targetTr = 1.0 - (bm * 0.46 * pulse)
	for i = 1, #vignetteEdges do
		vignetteEdges[i].BackgroundTransparency = targetTr
	end
end

local function clearBannerHolder()
	if not bannerHolder then return end
	for _, ch in ipairs(bannerHolder:GetChildren()) do
		ch:Destroy()
	end
end

local function showLetterboxStrip(opts: {
	headline: string,
	subline: string?,
	accent: Color3,
	headlineColor: Color3,
	bandColor: Color3,
	holdSec: number,
	posYScale: number?,
	sfx: string?,
})
	if not bannerHolder then return end
	bannerToken += 1
	local myTok = bannerToken
	clearBannerHolder()

	local yScale = opts.posYScale or 0.34
	local band = Instance.new("Frame")
	band.Name = "SoulsBanner"
	band.AnchorPoint = Vector2.new(0.5, 0.5)
	band.Position = UDim2.fromScale(0.5, yScale)
	band.Size = UDim2.new(1, 0, 0, 114)
	band.BackgroundColor3 = opts.bandColor
	band.BackgroundTransparency = 1
	band.BorderSizePixel = 0
	band.Active = false
	band.Parent = bannerHolder

	local bandGrad = Instance.new("UIGradient")
	bandGrad.Rotation = 90
	bandGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, 1.0),
		NumberSequenceKeypoint.new(0.18, 0.16),
		NumberSequenceKeypoint.new(0.82, 0.16),
		NumberSequenceKeypoint.new(1.0, 1.0),
	})
	bandGrad.Parent = band

	local topLine = Instance.new("Frame")
	topLine.AnchorPoint = Vector2.new(0.5, 0)
	topLine.Position = UDim2.new(0.5, 0, 0, 14)
	topLine.Size = UDim2.fromOffset(0, 1)
	topLine.BackgroundColor3 = opts.accent
	topLine.BackgroundTransparency = 0.22
	topLine.BorderSizePixel = 0
	topLine.Parent = band

	local botLine = Instance.new("Frame")
	botLine.AnchorPoint = Vector2.new(0.5, 1)
	botLine.Position = UDim2.new(0.5, 0, 1, -14)
	botLine.Size = UDim2.fromOffset(0, 1)
	botLine.BackgroundColor3 = opts.accent
	botLine.BackgroundTransparency = 0.22
	botLine.BorderSizePixel = 0
	botLine.Parent = band

	-- Soft glow backdrop behind headline (same TextSize for crisp zero-ghost letter alignment)
	local glowLbl = Instance.new("TextLabel")
	glowLbl.BackgroundTransparency = 1
	glowLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	glowLbl.Position = UDim2.new(0.5, 0, 0.44, 0)
	glowLbl.Size = UDim2.new(0.92, 0, 0, 52)
	glowLbl.Font = Enum.Font.Antique
	glowLbl.TextSize = 42
	glowLbl.TextColor3 = opts.accent
	glowLbl.TextTransparency = 1
	glowLbl.Text = opts.headline
	glowLbl.Active = false
	glowLbl.Parent = band

	local mainLbl = Instance.new("TextLabel")
	mainLbl.BackgroundTransparency = 1
	mainLbl.AnchorPoint = Vector2.new(0.5, 0.5)
	mainLbl.Position = UDim2.new(0.5, 0, 0.44, 0)
	mainLbl.Size = UDim2.new(0.92, 0, 0, 52)
	mainLbl.Font = Enum.Font.Antique
	mainLbl.TextSize = 42
	mainLbl.TextColor3 = opts.headlineColor
	mainLbl.TextStrokeColor3 = Color3.fromRGB(8, 6, 10)
	mainLbl.TextStrokeTransparency = 1
	mainLbl.TextTransparency = 1
	mainLbl.Text = opts.headline
	mainLbl.Active = false
	mainLbl.Parent = band

	local subLbl: TextLabel? = nil
	if opts.subline and opts.subline ~= "" then
		local sl = Instance.new("TextLabel")
		sl.BackgroundTransparency = 1
		sl.AnchorPoint = Vector2.new(0.5, 0.5)
		sl.Position = UDim2.new(0.5, 0, 0.76, 0)
		sl.Size = UDim2.new(0.86, 0, 0, 22)
		sl.Font = Enum.Font.Merriweather
		sl.TextSize = 14
		sl.TextColor3 = Color3.fromRGB(224, 214, 198)
		sl.TextStrokeColor3 = Color3.fromRGB(8, 6, 10)
		sl.TextStrokeTransparency = 1
		sl.TextTransparency = 1
		sl.Text = opts.subline
		sl.Active = false
		sl.Parent = band
		subLbl = sl
	end

	if opts.sfx and audioRef and audioRef.playSFX then
		pcall(function()
			audioRef.playSFX(opts.sfx)
		end)
	end

	local inInfo = TweenInfo.new(0.42, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	TweenService:Create(band, inInfo, { BackgroundTransparency = 0.08 }):Play()
	TweenService:Create(topLine, TweenInfo.new(0.65, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.new(0.68, 0, 0, 1) }):Play()
	TweenService:Create(botLine, TweenInfo.new(0.65, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.new(0.68, 0, 0, 1) }):Play()
	TweenService:Create(mainLbl, inInfo, { TextTransparency = 0, TextStrokeTransparency = 0.45 }):Play()
	TweenService:Create(glowLbl, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0.68 }):Play()
	TweenService:Create(glowLbl, TweenInfo.new(opts.holdSec + 0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Size = UDim2.new(0.98, 0, 0, 56) }):Play()
	if subLbl then
		TweenService:Create(subLbl, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0.08, TextStrokeTransparency = 0.55 }):Play()
	end

	task.delay(opts.holdSec, function()
		if bannerToken ~= myTok then return end
		local outInfo = TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(band, outInfo, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(topLine, outInfo, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(botLine, outInfo, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(mainLbl, outInfo, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		TweenService:Create(glowLbl, outInfo, { TextTransparency = 1 }):Play()
		if subLbl then
			TweenService:Create(subLbl, outInfo, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
		task.delay(0.70, function()
			if bannerToken == myTok then
				clearBannerHolder()
			end
		end)
	end)
end

function BossAndDefeatBannerUI.showBloodMoonRises(lang: string)
	local isRU = (lang ~= "EN")
	showLetterboxStrip({
		headline = if isRU then "К Р О В А В А Я   Л У Н А   В З О Ш Л А" else "T H E   B L O O D   M O O N   R I S E S",
		subline = if isRU then "Бледная завеса порвана · Тьма и кровь взывают к Дозору" else "The pale veil tears · Blood and shadow call to the Vigil",
		accent = Color3.fromRGB(238, 56, 78),
		headlineColor = Color3.fromRGB(255, 108, 124),
		bandColor = Color3.fromRGB(24, 6, 10),
		holdSec = 2.6,
		posYScale = 0.28,
		sfx = "bossAlert",
	})
end

function BossAndDefeatBannerUI.showBossArrival(nameRU: string, nameEN: string, milestoneLv: number?, isBloodMoon: boolean?, lang: string)
	local isRU = (lang ~= "EN")
	local bossName = if isRU then (nameRU or "СТРАЖ") else (nameEN or "WARDEN")
	local sub = if milestoneLv and milestoneLv > 0
		then (if isRU then string.format("РУБЕЖНЫЙ СТРАЖ  ·  УРОВЕНЬ %d", milestoneLv) else string.format("MILESTONE WARDEN  ·  LEVEL %d", milestoneLv))
		else (if isRU then "ВЛАДЫКА ОКРУГА ВЫШЕЛ НА ОХОТУ" else "THE DISTRICT LORD STEPS INTO THE LIGHT")
	if isBloodMoon then
		sub = sub .. (if isRU then "  ·  КРОВАВАЯ ЛУНА" else "  ·  BLOOD MOON")
	end
	showLetterboxStrip({
		headline = string.upper(bossName),
		subline = sub,
		accent = if isBloodMoon then Color3.fromRGB(238, 56, 78) else Color3.fromRGB(224, 178, 96),
		headlineColor = if isBloodMoon then Color3.fromRGB(255, 142, 152) else Color3.fromRGB(246, 224, 172),
		bandColor = Color3.fromRGB(16, 8, 12),
		holdSec = 2.75,
		posYScale = 0.30,
		sfx = "bossAlert",
	})
end

function BossAndDefeatBannerUI.showBossDefeated(nameRU: string, nameEN: string, milestoneLv: number?, lang: string)
	local isRU = (lang ~= "EN")
	local bossName = if isRU then (nameRU or "СТРАЖ") else (nameEN or "WARDEN")
	local tierSuffix = if milestoneLv and milestoneLv > 0
		then (if isRU then string.format(" (Ур. %d)  ·  ЛАРЕЦ ДОЗОРА И ПЕПЕЛ УРНЫ", milestoneLv) else string.format(" (Lv. %d)  ·  VIGIL COFFER & URN ASH", milestoneLv))
		else (if isRU then "  ·  ПОБЕДА НАД ВЛАДЫКОЙ" else "  ·  GREAT FOE VANQUISHED")
	showLetterboxStrip({
		headline = if isRU then "С Т Р А Ж   П О В Е Р Ж Е Н" else "W A R D E N   F E L L E D",
		subline = bossName .. tierSuffix,
		accent = Color3.fromRGB(242, 202, 114),
		headlineColor = Color3.fromRGB(252, 234, 178),
		bandColor = Color3.fromRGB(16, 13, 10),
		holdSec = 3.1,
		posYScale = 0.34,
		sfx = "victory",
	})
end

function BossAndDefeatBannerUI.showDefeat(lang: string, onDone: () -> ())
	if not rootGui then
		onDone()
		return
	end
	defeatToken += 1
	local myTok = defeatToken
	if defeatOverlay then
		defeatOverlay:Destroy()
		defeatOverlay = nil
	end

	local isRU = (lang ~= "EN")

	local ov = Instance.new("TextButton")
	ov.Name = "SoulsDefeatOverlay"
	ov.Text = ""
	ov.AutoButtonColor = false
	ov.BackgroundColor3 = Color3.fromRGB(6, 3, 5)
	ov.BackgroundTransparency = 1
	ov.BorderSizePixel = 0
	ov.Size = UDim2.fromScale(1, 1)
	ov.ZIndex = 20
	ov.Parent = rootGui
	defeatOverlay = ov

	local band = Instance.new("Frame")
	band.AnchorPoint = Vector2.new(0.5, 0.5)
	band.Position = UDim2.fromScale(0.5, 0.48)
	band.Size = UDim2.new(1, 0, 0, 148)
	band.BackgroundColor3 = Color3.fromRGB(10, 4, 6)
	band.BackgroundTransparency = 1
	band.BorderSizePixel = 0
	band.Parent = ov

	local bgGrad = Instance.new("UIGradient")
	bgGrad.Rotation = 90
	bgGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, 1.0),
		NumberSequenceKeypoint.new(0.16, 0.08),
		NumberSequenceKeypoint.new(0.84, 0.08),
		NumberSequenceKeypoint.new(1.0, 1.0),
	})
	bgGrad.Parent = band

	local ruleTop = Instance.new("Frame")
	ruleTop.AnchorPoint = Vector2.new(0.5, 0)
	ruleTop.Position = UDim2.new(0.5, 0, 0, 16)
	ruleTop.Size = UDim2.fromOffset(0, 1)
	ruleTop.BackgroundColor3 = Color3.fromRGB(184, 34, 48)
	ruleTop.BackgroundTransparency = 0.25
	ruleTop.BorderSizePixel = 0
	ruleTop.Parent = band

	local ruleBot = Instance.new("Frame")
	ruleBot.AnchorPoint = Vector2.new(0.5, 1)
	ruleBot.Position = UDim2.new(0.5, 0, 1, -16)
	ruleBot.Size = UDim2.fromOffset(0, 1)
	ruleBot.BackgroundColor3 = Color3.fromRGB(184, 34, 48)
	ruleBot.BackgroundTransparency = 0.25
	ruleBot.BorderSizePixel = 0
	ruleBot.Parent = band

	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	lbl.Position = UDim2.new(0.5, 0, 0.46, 0)
	lbl.Size = UDim2.new(0.92, 0, 0, 64)
	lbl.Font = Enum.Font.Antique
	lbl.TextSize = 54
	lbl.TextColor3 = Color3.fromRGB(204, 38, 52)
	lbl.TextStrokeColor3 = Color3.fromRGB(8, 2, 4)
	lbl.TextStrokeTransparency = 1
	lbl.TextTransparency = 1
	lbl.Text = if isRU then "Д О З О Р   П А Л" else "T H E   V I G I L   F A L L S"
	lbl.Parent = band

	local sub = Instance.new("TextLabel")
	sub.BackgroundTransparency = 1
	sub.AnchorPoint = Vector2.new(0.5, 0.5)
	sub.Position = UDim2.new(0.5, 0, 0.78, 0)
	sub.Size = UDim2.new(0.84, 0, 0, 22)
	sub.Font = Enum.Font.Merriweather
	sub.TextSize = 14
	sub.TextColor3 = Color3.fromRGB(188, 168, 164)
	sub.TextTransparency = 1
	sub.Text = if isRU then "Пламя угасло в ночи Чарнелвейка..." else "The lantern gutters in the night of Charnelwake..."
	sub.Parent = band

	local finished = false
	local startedAt = os.clock()
	local function finishDefeat()
		if finished or defeatToken ~= myTok then return end
		finished = true
		local outInfo = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(ov, outInfo, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(band, outInfo, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(lbl, outInfo, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		TweenService:Create(sub, outInfo, { TextTransparency = 1 }):Play()
		TweenService:Create(ruleTop, outInfo, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(ruleBot, outInfo, { BackgroundTransparency = 1 }):Play()
		task.delay(0.36, function()
			if defeatOverlay == ov then
				ov:Destroy()
				defeatOverlay = nil
			end
			onDone()
		end)
	end

	ov.MouseButton1Click:Connect(function()
		if os.clock() - startedAt >= 0.45 then
			finishDefeat()
		end
	end)

	local inInfo = TweenInfo.new(0.55, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	TweenService:Create(ov, inInfo, { BackgroundTransparency = 0.42 }):Play()
	TweenService:Create(band, inInfo, { BackgroundTransparency = 0.04 }):Play()
	TweenService:Create(lbl, TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0, TextStrokeTransparency = 0.35 }):Play()
	TweenService:Create(sub, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0.16 }):Play()
	TweenService:Create(ruleTop, TweenInfo.new(0.80, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.new(0.74, 0, 0, 1) }):Play()
	TweenService:Create(ruleBot, TweenInfo.new(0.80, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.new(0.74, 0, 0, 1) }):Play()

	task.delay(1.85, finishDefeat)
end

return BossAndDefeatBannerUI
