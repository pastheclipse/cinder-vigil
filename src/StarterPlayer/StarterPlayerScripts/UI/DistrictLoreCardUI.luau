--!strict
--!optimize 2
-- DistrictLoreCardUI.luau
-- Bloodborne / Dark Souls inspired Gothic District Lore Loading Card shown on entering any of the 4 districts.
-- Non-destructive, skippable via click/key after 0.35s, auto-fades cleanly after ~2.45s.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local IconRegistry = require(Shared:WaitForChild("IconRegistry"))

local DistrictLoreCardUI = {}

type DistrictCardSpec = {
	tagRU: string,
	tagEN: string,
	titleRU: string,
	titleEN: string,
	subRU: string,
	subEN: string,
	iconId: string,
	accent: Color3,
	loreRU: { string },
	loreEN: { string },
}

local CARDS: { [string]: DistrictCardSpec } = {
	stage_01 = {
		tagRU = "ОКРУГ I  ·  ВНЕШНИЙ РУБЕЖ",
		tagEN = "DISTRICT I  ·  OUTER MARCH",
		titleRU = "ПРОКЛЯТАЯ ЧАЩА",
		titleEN = "CURSED THICKET",
		subRU = "Переправа Камышовой Воды и Ратуша Дозора",
		subEN = "Reedwater Crossing & The Old Watchhouse",
		iconId = "beacon",
		accent = Color3.fromRGB(118, 206, 178),
		loreRU = {
			"«Когда три маяка вдоль Камышовой Воды погасли в одну ночь, колокол Ратуши зазвенел сам — и из корней восстал первый Страж.»",
			"«Охотники Чарнелвейка оставляли серебряные жаровни у мостов: не чтобы осветить путь живым, а чтобы не пустить речной туман на сушу.»",
			"«Говорят, под ивами у Лунного Омута до сих пор лежат клинки тех, кто нарушил ночной Обет и услышал шёпот леса.»",
		},
		loreEN = {
			"\"When the three beacons along Reedwater died in a single night, the Watchhouse bell tolled untouched — and the Briar Warden rose from the roots.\"",
			"\"The Wardens of Charnelwake lit silver braziers at every crossing, not to guide the living, but to keep the river mist from climbing the banks.\"",
			"\"Beneath the weeping willows of Moon Pool still rest the blades of those who broke the nocturnal Vow and answered the whisper of the thicket.\"",
		},
	},
	stage_02 = {
		tagRU = "ОКРУГ II  ·  НЕФ РУКОПИСЕЙ",
		tagEN = "DISTRICT II  ·  NAVE OF TOMES",
		titleRU = "ЗАБЫТЫЙ СКРИПТОРИЙ",
		titleEN = "FORGOTTEN SCRIPTORIUM",
		subRU = "Своды Запретных Хроник и Обитель Книжников",
		subEN = "Vaults of Forbidden Chronicles & Scribe Cloisters",
		iconId = "w_sanctified_tome",
		accent = Color3.fromRGB(232, 194, 118),
		loreRU = {
			"«Здесь писцы запечатывали имена павших Стражей воском и пеплом. Но чернила ожили, когда луна впервые стала багровой.»",
			"«Вдоль длинного нефа до сих пор горят тысячи свечей: никто не зажигает их, и ни один порыв ветра не способен их погасить.»",
			"«Хранитель Скриптория читает приговор каждому, кто посмеет нарушить тишину между стеллажами без печати Дозора.»",
		},
		loreEN = {
			"\"Here the scribes sealed the names of fallen Wardens in wax and ash. Yet the ink awoke on the night the pale moon first turned crimson.\"",
			"\"Along the grand nave a thousand tapers still burn; no mortal hand tends their wicks, and no gale beneath the arches can snuff them out.\"",
			"\"The Keeper of the Scriptorium reads sentence upon every intruder who breaks the silence between the stacks without the Vigil's seal.\"",
		},
	},
	stage_03 = {
		tagRU = "ОКРУГ III  ·  ПОДЗЕМНЫЕ СКЛЕПЫ",
		tagEN = "DISTRICT III  ·  SUBTERRANEAN VAULTS",
		titleRU = "КАТАКОМБЫ ОССУАРИЯ",
		titleEN = "OSSUARY CATACOMBS",
		subRU = "Костяные Галереи и Подземные Акведуки",
		subEN = "Bone Galleries & Sunken Aqueducts",
		iconId = "kills",
		accent = Color3.fromRGB(108, 196, 232),
		loreRU = {
			"«Под мостовыми Чарнелвейка покоятся семь поколений инквизиторов. Их кости сложены в своды, чтобы удерживать бездну внизу.»",
			"«Сквозь треснувшие акведуки струится ледяная лунная вода, но в глубине галерей вспыхивают багровые печати очищения.»",
			"«Владыка Оссуария восседает на троне из скрещённых алебард, ожидая лишь тех, чей свет не погас во тьме склепов.»",
		},
		loreEN = {
			"\"Beneath the flagstones of Charnelwake rest seven generations of inquisitors, their bones mortared into vaults to bar the abyss below.\"",
			"\"Through fractured aqueducts falls icy lunar water, yet crimson purge-wards still sweep across the bone-lined galleries.\"",
			"\"The Ossuary Sovereign sits upon a throne of crossed halberds, awaiting only those whose lantern has not guttered in the dark.\"",
		},
	},
	stage_04 = {
		tagRU = "ОКРУГ IV  ·  ПОСЛЕДНИЙ ПРЕДЕЛ",
		tagEN = "DISTRICT IV  ·  THE FINAL SANCTUM",
		titleRU = "КАПЕЛЛА ПЕПЛА",
		titleEN = "CHAPEL OF ASH",
		subRU = "Собор Затмения и Алтарь Последнего Дозора",
		subEN = "Cathedral of the Eclipse & Altar of the Last Vigil",
		iconId = "w_cinder_censer",
		accent = Color3.fromRGB(238, 86, 102),
		loreRU = {
			"«Когда собор рухнул под тяжестью Кровавой Луны, алтарь не рассыпался — он раскалился добела и стал сердцем Затмения.»",
			"«Пепел в этом зале не остывает столетиями. Каждый шаг по базальтовым плитам будит угли павших рыцарей крови.»",
			"«Лишь в центре Капеллы Пепла можно взглянуть в лицо Владыке Затмения и разорвать бесконечную ночь Чарнелвейка.»",
		},
		loreEN = {
			"\"When the cathedral roof collapsed beneath the Blood Moon, the high altar did not crumble — it burned white-hot and became the Eclipse's heart.\"",
			"\"The ash within this nave has not cooled in centuries. Every footstep upon the basalt slabs stirs the embers of fallen blood-knights.\"",
			"\"Only at the center of the Chapel of Ash can a Warden face the Lord of the Eclipse and shatter the endless night of Charnelwake.\"",
		},
	},
}

local activeGui: ScreenGui? = nil
local activeConn: RBXScriptConnection? = nil
local showToken = 0

function DistrictLoreCardUI.hide()
	showToken += 1
	if activeConn then
		activeConn:Disconnect()
		activeConn = nil
	end
	if activeGui then
		activeGui:Destroy()
		activeGui = nil
	end
end

function DistrictLoreCardUI.show(playerGui: PlayerGui, stageId: string, lang: string, audioMgr: any?)
	DistrictLoreCardUI.hide()
	showToken += 1
	local myToken = showToken

	local spec = CARDS[stageId] or CARDS.stage_01
	local isRU = (lang ~= "EN")
	local lorePool = if isRU then spec.loreRU else spec.loreEN
	local loreText = lorePool[math.random(1, #lorePool)]

	local sg = Instance.new("ScreenGui")
	sg.Name = "CinderVigilDistrictLoreCard"
	sg.IgnoreGuiInset = true
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 46
	sg.Parent = playerGui
	activeGui = sg

	-- Soft full-screen gothic scrim (fades in quickly, never harsh black)
	local scrim = Instance.new("TextButton")
	scrim.Name = "Scrim"
	scrim.Text = ""
	scrim.AutoButtonColor = false
	scrim.BackgroundColor3 = Color3.fromRGB(7, 8, 12)
	scrim.BackgroundTransparency = 1
	scrim.BorderSizePixel = 0
	scrim.Size = UDim2.fromScale(1, 1)
	scrim.Parent = sg

	-- Subtle dark vignette top & bottom letterbox bars
	local topBar = Instance.new("Frame")
	topBar.BackgroundColor3 = Color3.fromRGB(5, 6, 9)
	topBar.BackgroundTransparency = 1
	topBar.BorderSizePixel = 0
	topBar.Size = UDim2.new(1, 0, 0, 56)
	topBar.Parent = scrim

	local botBar = Instance.new("Frame")
	botBar.BackgroundColor3 = Color3.fromRGB(5, 6, 9)
	botBar.BackgroundTransparency = 1
	botBar.BorderSizePixel = 0
	botBar.Position = UDim2.new(0, 0, 1, -56)
	botBar.Size = UDim2.new(1, 0, 0, 56)
	botBar.Parent = scrim

	-- Central Dark Parchment Lore Card
	local card = Instance.new("Frame")
	card.Name = "LoreCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.new(0.5, 0, 0.52, 0)
	card.Size = UDim2.fromOffset(640, 276)
	card.BackgroundColor3 = Color3.fromRGB(16, 15, 20)
	card.BackgroundTransparency = 1
	card.BorderSizePixel = 0
	card.Parent = scrim

	local cardCorner = Instance.new("UICorner")
	cardCorner.CornerRadius = UDim.new(0, 4)
	cardCorner.Parent = card

	local cardGrad = Instance.new("UIGradient")
	cardGrad.Rotation = 90
	cardGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(24, 21, 26)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(14, 13, 18)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(10, 9, 14)),
	})
	cardGrad.Parent = card

	local outerStroke = Instance.new("UIStroke")
	outerStroke.Color = spec.accent:Lerp(Color3.fromRGB(212, 184, 128), 0.55)
	outerStroke.Thickness = 1.4
	outerStroke.Transparency = 1
	outerStroke.Parent = card

	local innerFrame = Instance.new("Frame")
	innerFrame.BackgroundTransparency = 1
	innerFrame.Position = UDim2.fromOffset(8, 8)
	innerFrame.Size = UDim2.new(1, -16, 1, -16)
	innerFrame.Parent = card
	local innerStroke = Instance.new("UIStroke")
	innerStroke.Color = Color3.fromRGB(150, 126, 86)
	innerStroke.Thickness = 0.8
	innerStroke.Transparency = 1
	innerStroke.Parent = innerFrame

	-- Relic Medallion (left side of card header)
	local med = Instance.new("Frame")
	med.AnchorPoint = Vector2.new(0.5, 0)
	med.Position = UDim2.new(0.5, 0, 0, 18)
	med.Size = UDim2.fromOffset(48, 48)
	med.BackgroundColor3 = Color3.fromRGB(22, 20, 26)
	med.BackgroundTransparency = 1
	med.BorderSizePixel = 0
	med.Parent = card
	local medCorner = Instance.new("UICorner")
	medCorner.CornerRadius = UDim.new(1, 0)
	medCorner.Parent = med
	local medStroke = Instance.new("UIStroke")
	medStroke.Color = spec.accent
	medStroke.Thickness = 1.4
	medStroke.Transparency = 1
	medStroke.Parent = med
	IconRegistry.Mount(med, spec.iconId, 28, UDim2.fromOffset(10, 10), spec.accent)

	-- District Tag
	local tagLbl = Instance.new("TextLabel")
	tagLbl.BackgroundTransparency = 1
	tagLbl.Position = UDim2.new(0, 24, 0, 74)
	tagLbl.Size = UDim2.new(1, -48, 0, 18)
	tagLbl.Font = Enum.Font.RobotoMono
	tagLbl.TextSize = 11
	tagLbl.TextColor3 = spec.accent
	tagLbl.TextTransparency = 1
	tagLbl.Text = if isRU then spec.tagRU else spec.tagEN
	tagLbl.Parent = card

	-- Engraved Serif Title
	local titleLbl = Instance.new("TextLabel")
	titleLbl.BackgroundTransparency = 1
	titleLbl.Position = UDim2.new(0, 24, 0, 94)
	titleLbl.Size = UDim2.new(1, -48, 0, 38)
	titleLbl.Font = Enum.Font.Antique
	titleLbl.TextSize = 34
	titleLbl.TextColor3 = Color3.fromRGB(240, 232, 214)
	titleLbl.TextTransparency = 1
	titleLbl.Text = if isRU then spec.titleRU else spec.titleEN
	titleLbl.Parent = card

	-- Subtitle
	local subLbl = Instance.new("TextLabel")
	subLbl.BackgroundTransparency = 1
	subLbl.Position = UDim2.new(0, 24, 0, 134)
	subLbl.Size = UDim2.new(1, -48, 0, 18)
	subLbl.Font = Enum.Font.Merriweather
	subLbl.TextSize = 12
	subLbl.TextColor3 = Color3.fromRGB(186, 174, 152)
	subLbl.TextTransparency = 1
	subLbl.Text = if isRU then spec.subRU else spec.subEN
	subLbl.Parent = card

	-- Filigree Rule
	local rule = Instance.new("Frame")
	rule.AnchorPoint = Vector2.new(0.5, 0)
	rule.Position = UDim2.new(0.5, 0, 0, 162)
	rule.Size = UDim2.fromOffset(0, 1)
	rule.BackgroundColor3 = spec.accent:Lerp(Color3.fromRGB(218, 188, 128), 0.5)
	rule.BackgroundTransparency = 0.25
	rule.BorderSizePixel = 0
	rule.Parent = card

	-- Lore Quote
	local loreLbl = Instance.new("TextLabel")
	loreLbl.BackgroundTransparency = 1
	loreLbl.Position = UDim2.new(0, 42, 0, 174)
	loreLbl.Size = UDim2.new(1, -84, 0, 64)
	loreLbl.Font = Enum.Font.Merriweather
	loreLbl.TextSize = 13
	loreLbl.TextWrapped = true
	loreLbl.TextColor3 = Color3.fromRGB(214, 206, 192)
	loreLbl.TextTransparency = 1
	loreLbl.Text = loreText
	loreLbl.Parent = card

	-- Subtle skip hint
	local hintLbl = Instance.new("TextLabel")
	hintLbl.BackgroundTransparency = 1
	hintLbl.Position = UDim2.new(0, 24, 1, -24)
	hintLbl.Size = UDim2.new(1, -48, 0, 16)
	hintLbl.Font = Enum.Font.RobotoMono
	hintLbl.TextSize = 10
	hintLbl.TextColor3 = Color3.fromRGB(132, 126, 118)
	hintLbl.TextTransparency = 1
	hintLbl.Text = if isRU then "Нажмите, чтобы пропустить" else "Click or press any key to continue"
	hintLbl.Parent = card

	local dismissing = false
	local enteredAt = os.clock()

	local function dismiss()
		if dismissing or showToken ~= myToken then return end
		dismissing = true
		if activeConn then
			activeConn:Disconnect()
			activeConn = nil
		end
		local outInfo = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(scrim, outInfo, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(topBar, outInfo, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(botBar, outInfo, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(card, outInfo, { BackgroundTransparency = 1, Position = UDim2.new(0.5, 0, 0.48, 0) }):Play()
		TweenService:Create(outerStroke, outInfo, { Transparency = 1 }):Play()
		TweenService:Create(innerStroke, outInfo, { Transparency = 1 }):Play()
		TweenService:Create(med, outInfo, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(medStroke, outInfo, { Transparency = 1 }):Play()
		TweenService:Create(tagLbl, outInfo, { TextTransparency = 1 }):Play()
		TweenService:Create(titleLbl, outInfo, { TextTransparency = 1 }):Play()
		TweenService:Create(subLbl, outInfo, { TextTransparency = 1 }):Play()
		TweenService:Create(loreLbl, outInfo, { TextTransparency = 1 }):Play()
		TweenService:Create(hintLbl, outInfo, { TextTransparency = 1 }):Play()
		TweenService:Create(rule, outInfo, { BackgroundTransparency = 1 }):Play()
		for _, d in ipairs(med:GetDescendants()) do
			if d:IsA("ImageLabel") then
				TweenService:Create(d, outInfo, { ImageTransparency = 1 }):Play()
			elseif d:IsA("TextLabel") then
				TweenService:Create(d, outInfo, { TextTransparency = 1 }):Play()
			end
		end
		task.delay(0.48, function()
			if showToken == myToken then
				DistrictLoreCardUI.hide()
			end
		end)
	end

	scrim.MouseButton1Click:Connect(function()
		if os.clock() - enteredAt >= 0.35 then
			dismiss()
		end
	end)
	activeConn = UserInputService.InputBegan:Connect(function(inp, _gp)
		if os.clock() - enteredAt < 0.35 then return end
		if inp.UserInputType == Enum.UserInputType.Keyboard or inp.UserInputType == Enum.UserInputType.Touch then
			dismiss()
		end
	end)

	-- Play subtle gothic transition chime if AudioManager available
	if audioMgr and audioMgr.playSFX then
		pcall(function()
			audioMgr.playSFX("uiOpen")
		end)
	end

	-- Smooth Soulsborne Fade-In
	local inInfo = TweenInfo.new(0.42, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	TweenService:Create(scrim, inInfo, { BackgroundTransparency = 0.24 }):Play()
	TweenService:Create(topBar, inInfo, { BackgroundTransparency = 0.15 }):Play()
	TweenService:Create(botBar, inInfo, { BackgroundTransparency = 0.15 }):Play()
	TweenService:Create(card, inInfo, { BackgroundTransparency = 0.08, Position = UDim2.new(0.5, 0, 0.50, 0) }):Play()
	TweenService:Create(outerStroke, inInfo, { Transparency = 0.18 }):Play()
	TweenService:Create(innerStroke, inInfo, { Transparency = 0.58 }):Play()
	TweenService:Create(med, inInfo, { BackgroundTransparency = 0.12 }):Play()
	TweenService:Create(medStroke, inInfo, { Transparency = 0.15 }):Play()
	TweenService:Create(tagLbl, inInfo, { TextTransparency = 0.08 }):Play()
	TweenService:Create(titleLbl, inInfo, { TextTransparency = 0 }):Play()
	TweenService:Create(subLbl, inInfo, { TextTransparency = 0.12 }):Play()
	TweenService:Create(loreLbl, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0.08 }):Play()
	TweenService:Create(hintLbl, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0.35 }):Play()
	TweenService:Create(rule, TweenInfo.new(0.62, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(420, 1) }):Play()

	-- Auto-dismiss after 2.45s so gameplay starts briskly
	task.delay(2.45, function()
		if showToken == myToken then
			dismiss()
		end
	end)
end

return DistrictLoreCardUI
