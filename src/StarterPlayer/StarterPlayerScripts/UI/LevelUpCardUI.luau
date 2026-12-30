--!strict
-- LevelUpCardUI.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")

local UITheme = require(Shared:WaitForChild("UITheme"))
local IconRegistry = require(Shared:WaitForChild("IconRegistry"))
local ItemRegistry = require(Config:WaitForChild("ItemRegistry"))
local SchoolConfig = require(Config:WaitForChild("SchoolConfig"))
local SchoolSidebarUI = require(script.Parent:WaitForChild("SchoolSidebarUI"))

local LevelUpCardUI = {}

export type ModalCallbacks = { OnSelect: (index: number) -> (), OnReroll: () -> (), OnSkip: () -> (), OnBanish: (index: number) -> () }
export type LevelUpModal = { Overlay: Frame, Show: (payload: any, lang: string) -> (), Hide: () -> (), IsOpen: () -> boolean }

local function makeSegmentBar(curLv: number, nextLv: number, maxLv: number): string
	local cap = math.clamp(maxLv, 1, 8)
	local filled = math.clamp(nextLv, 0, cap)
	return string.rep("■", filled) .. string.rep("□", cap - filled)
end

local function categoryTag(choice: any, lang: string): string
	local rMeta = ItemRegistry.GetRarityMeta(choice.Rarity or "Common")
	if choice.IsFusion or choice.Kind == "fusion" then return if lang == "RU" then "★ СЛИЯНИЕ ★" else "★ FUSION ★"
	elseif choice.IsEvolution or choice.Kind == "ascended" then return if lang == "RU" then "★ ВОЗВЫШЕНИЕ ★" else "★ ASCENDED ★"
	elseif choice.Kind == "limit_break" then return if lang == "RU" then "★ СВЕРХПРЕДЕЛ ★" else "★ LIMIT BREAK ★" end
	local catTxt = if (choice.Category == "Weapon" or choice.Kind == "weapon") then (if lang == "RU" then "ОРУЖИЕ" else "WEAPON") else (if lang == "RU" then "РЕЛИКВИЯ" else "RELIC")
	return catTxt .. " · " .. (if lang == "RU" then rMeta.LabelRU else rMeta.LabelEN)
end

function LevelUpCardUI.Create(parent: Instance, callbacks: ModalCallbacks): LevelUpModal
	local C = UITheme.Colors
	local F = UITheme.Fonts

	local overlay = Instance.new("Frame")
	overlay.Name = "LevelUpOverlayV2"; overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(4, 5, 9); overlay.BackgroundTransparency = 0.24; overlay.BorderSizePixel = 0
	overlay.Visible = false; overlay.Active = true; overlay.ZIndex = 70; overlay.Parent = parent

	local container = Instance.new("Frame")
	container.Name = "Container"; container.Size = UDim2.fromOffset(1160, 520)
	container.AnchorPoint = Vector2.new(0.5, 0.5); container.Position = UDim2.fromScale(0.5, 0.5)
	container.BackgroundTransparency = 1; container.ZIndex = 71; container.Parent = overlay

	local uiScale = Instance.new("UIScale"); uiScale.Parent = container
	local function updateScale()
		local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
		uiScale.Scale = math.clamp(math.min((vp.X - 24) / 1180, (vp.Y - 24) / 540, 1.0), 0.42, 1.0)
	end

	local sidebar = SchoolSidebarUI.Create(container, { Size = UDim2.fromOffset(224, 504), Position = UDim2.fromOffset(0, 8), ZIndex = 73, SealMode = false })

	local panel = Instance.new("Frame")
	panel.Name = "GiftPanel"; panel.Size = UDim2.fromOffset(920, 504); panel.Position = UDim2.fromOffset(236, 8)
	panel.BackgroundColor3 = C.GlassDark; panel.BackgroundTransparency = 0.04; panel.BorderSizePixel = 0
	panel.ZIndex = 72; panel.Parent = container
	UITheme.applyCorner(panel, 5)
	local panelStroke = UITheme.applyBorder(panel, C.BorderGold, 1.3, 0)
	UITheme.applyStoneGradient(panel)
	UITheme.addGothicFiligree(panel, C.BorderGold, true, true)

	local headerLbl = UITheme.makeLabel(panel, "ВЫБЕРИТЕ ДАР ДОЗОРА", UDim2.new(1, -24, 0, 28), UDim2.fromOffset(12, 12), C.Gold, 20, Enum.TextXAlignment.Center, F.Display, true)
	headerLbl.ZIndex = 73
	local subBanner = UITheme.makeLabel(panel, "", UDim2.new(1, -24, 0, 16), UDim2.fromOffset(12, 40), Color3.fromRGB(224, 90, 90), 11, Enum.TextXAlignment.Center, F.Mono)
	subBanner.ZIndex = 73
	local divider = UITheme.makeGothicDivider(panel, UDim2.fromOffset(18, 55), UDim2.new(1, -36, 0, 7), C.BorderGold, true)
	divider.ZIndex = 73

	local cardsRow = Instance.new("Frame"); cardsRow.Name = "CardsRow"; cardsRow.Size = UDim2.new(1, -28, 0, 368); cardsRow.Position = UDim2.fromOffset(14, 68)
	cardsRow.BackgroundTransparency = 1; cardsRow.ZIndex = 73; cardsRow.Parent = panel

	local utilBar = Instance.new("Frame"); utilBar.Name = "UtilBar"; utilBar.Size = UDim2.new(1, -28, 0, 44); utilBar.Position = UDim2.new(0, 14, 1, -54)
	utilBar.BackgroundTransparency = 1; utilBar.ZIndex = 73; utilBar.Parent = panel

	local isBanishMode = false
	local curLang = "RU"
	local curChoices: { any } = {}
	local cardStrokes: { { stroke: UIStroke, baseCol: Color3 } } = {}

	local function refreshBanishVisuals()
		if isBanishMode then
			panelStroke.Color = Color3.fromRGB(224, 68, 86); panelStroke.Thickness = 2.0
			subBanner.Text = if curLang == "RU" then "▲ РЕЖИМ ИЗГНАНИЯ: ВЫБЕРИТЕ ДАР ДЛЯ ИЗГНАНИЯ (+10% XP) ▲" else "▲ BANISH MODE: SELECT A GIFT TO BANISH (+10% XP) ▲"
			for _, cs in ipairs(cardStrokes) do cs.stroke.Color = Color3.fromRGB(224, 68, 86); cs.stroke.Thickness = 1.8 end
		else
			panelStroke.Color = C.BorderGold; panelStroke.Thickness = 1.3; subBanner.Text = ""
			for _, cs in ipairs(cardStrokes) do cs.stroke.Color = cs.baseCol; cs.stroke.Thickness = 1.3 end
		end
	end

	local rerollBtn, _, rerollLbl = UITheme.makeButton(utilBar, {
		text = "РЕРОЛЛ (x1)", size = UDim2.new(0.32, 0, 0, 38), pos = UDim2.fromOffset(0, 3),
		accent = C.Teal, textColor = C.TextPrimary, iconObj = IconRegistry.Get("reroll", 14, C.Teal), textSize = 12,
		onClick = function() isBanishMode = false; callbacks.OnReroll() end,
	}); rerollBtn.ZIndex = 74
	local skipBtn, _, skipLbl = UITheme.makeButton(utilBar, {
		text = "ПРОПУСК +25% XP (x1)", size = UDim2.new(0.32, 0, 0, 38), pos = UDim2.new(0.34, 0, 0, 3),
		accent = C.Gold, textColor = C.TextPrimary, iconObj = IconRegistry.Get("skip", 14, C.Gold), textSize = 12,
		onClick = function() isBanishMode = false; callbacks.OnSkip() end,
	}); skipBtn.ZIndex = 74
	local banishBtn, _, banishLbl = UITheme.makeButton(utilBar, {
		text = "ИЗГНАНИЕ (x1)", size = UDim2.new(0.32, 0, 0, 38), pos = UDim2.new(0.68, 0, 0, 3),
		accent = C.Crimson, textColor = C.Crimson, borderColor = C.CrimsonDark, iconObj = IconRegistry.Get("banish", 14, C.Crimson), textSize = 12,
		onClick = function() isBanishMode = not isBanishMode; refreshBanishVisuals() end,
	}); banishBtn.ZIndex = 74

	local function buildCards(choices: { any }, lang: string)
		for _, ch in ipairs(cardsRow:GetChildren()) do ch:Destroy() end
		table.clear(cardStrokes)
		local count = math.max(1, #choices)
		local gap = 10
		local cardW = math.floor((892 - gap * (count - 1)) / count)

		for idx, ch in ipairs(choices) do
			local rMeta = ItemRegistry.GetRarityMeta(ch.Rarity or "Common")
			local rarCol = rMeta.Color3
			local isSpecial = (ch.IsFusion == true or ch.IsEvolution == true)
			local isCursed = (ch.Rarity == "Cursed")

			local card = Instance.new("TextButton")
			card.Name = "GiftCard_" .. tostring(idx); card.Size = UDim2.fromOffset(cardW, 364)
			card.Position = UDim2.fromOffset((idx - 1) * (cardW + gap), 0); card.BackgroundColor3 = C.Surface
			card.BorderSizePixel = 0; card.Text = ""; card.AutoButtonColor = false; card.ClipsDescendants = true; card.ZIndex = 74; card.Parent = cardsRow
			UITheme.applyCorner(card, 5)
			local stroke = UITheme.applyBorder(card, rarCol, if isSpecial then 1.8 else 1.3, 0)
			UITheme.applyStoneGradient(card)
			UITheme.addGothicFiligree(card, rarCol, isSpecial or ch.Rarity == "Epic" or ch.Rarity == "Mythic" or ch.Rarity == "Ascended", true)
			table.insert(cardStrokes, { stroke = stroke, baseCol = rarCol })

			local topGlow = Instance.new("Frame"); topGlow.Size = UDim2.new(1, 0, 0, 128); topGlow.BackgroundColor3 = rarCol; topGlow.BackgroundTransparency = 0.78; topGlow.BorderSizePixel = 0; topGlow.ZIndex = 74; topGlow.Parent = card
			local grad = Instance.new("UIGradient"); grad.Rotation = 90
			grad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.6, 0.75), NumberSequenceKeypoint.new(1, 1.0) }); grad.Parent = topGlow

			local numLbl = UITheme.makeLabel(card, "[" .. tostring(idx) .. "]", UDim2.fromOffset(26, 16), UDim2.fromOffset(8, 7), C.TextMuted, 10, Enum.TextXAlignment.Left, F.Mono); numLbl.ZIndex = 76
			local lvText = if (ch.IsFusion or ch.IsEvolution) then "★ MAX" elseif (ch.IsNew or (ch.CurrentLv or 0) == 0) then (if lang == "RU" then "НОВЫЙ · LV.1" else "NEW · LV.1") else string.format("LV.%d → %d", ch.CurrentLv or 1, ch.NextLv or 2)
			local lvLbl = UITheme.makeLabel(card, lvText, UDim2.new(1, -44, 0, 15), UDim2.fromOffset(36, 6), if ch.IsNew then Color3.fromRGB(76, 201, 176) else rarCol, 10, Enum.TextXAlignment.Right, F.Mono); lvLbl.ZIndex = 76
			local segLbl = UITheme.makeLabel(card, makeSegmentBar(ch.CurrentLv or 0, ch.NextLv or 1, ch.MaxLv or 5), UDim2.new(1, -16, 0, 12), UDim2.fromOffset(8, 21), rarCol, 9, Enum.TextXAlignment.Right, F.Mono); segLbl.ZIndex = 76

			local niche = Instance.new("Frame"); niche.Name = "ArchedNiche"; niche.Size = UDim2.fromOffset(84, 88); niche.AnchorPoint = Vector2.new(0.5, 0); niche.Position = UDim2.new(0.5, 0, 0, 38)
			niche.BackgroundColor3 = Color3.fromRGB(7, 8, 13); niche.BorderSizePixel = 0; niche.ZIndex = 75; niche.Parent = card
			local archCorner = Instance.new("UICorner"); archCorner.CornerRadius = UDim.new(0, 26); archCorner.Parent = niche
			UITheme.applyBorder(niche, rarCol, 1.2, 0)

			local iconImg = Instance.new("ImageLabel"); iconImg.Name = "ItemIcon"; iconImg.Size = UDim2.fromOffset(58, 58); iconImg.AnchorPoint = Vector2.new(0.5, 0.5); iconImg.Position = UDim2.fromScale(0.5, 0.5)
			iconImg.BackgroundTransparency = 1; iconImg.ZIndex = 76; iconImg.Parent = niche
			IconRegistry.ApplyIcon(iconImg, ch.IconKey or ch.Id, Color3.fromHex(ch.ColorHex or rMeta.ColorHex), 52)

			local tagLbl = UITheme.makeLabel(card, categoryTag(ch, lang), UDim2.new(1, -14, 0, 15), UDim2.fromOffset(7, 132), rarCol, 10, Enum.TextXAlignment.Center, F.Mono); tagLbl.ZIndex = 76
			local titleTxt = if lang == "RU" then (ch.TitleRU or ch.titleRU or ch.Id) else (ch.TitleEN or ch.titleEN or ch.Id)
			local titleLbl = UITheme.makeLabel(card, titleTxt, UDim2.new(1, -14, 0, 34), UDim2.fromOffset(7, 147), C.TextPrimary, 14, Enum.TextXAlignment.Center, F.Heading, true); titleLbl.ZIndex = 76

			local schoolStrs = {}
			if ch.Schools then
				for _, sId in ipairs(ch.Schools) do
					local sd = SchoolConfig.Get(sId)
					if sd then table.insert(schoolStrs, "[" .. SchoolConfig.GetName(sId, lang) .. "]") end
				end
			end
			local schoolsLbl = UITheme.makeLabel(card, table.concat(schoolStrs, "  "), UDim2.new(1, -14, 0, 16), UDim2.fromOffset(7, 182), C.TextSecondary, 10, Enum.TextXAlignment.Center, F.Mono); schoolsLbl.ZIndex = 76

			local nextY = 202
			if ch.UnlockingTiers and #ch.UnlockingTiers > 0 then
				local u = ch.UnlockingTiers[1]
				local sName = SchoolConfig.GetName(u.SchoolId, lang)
				local badge = Instance.new("Frame"); badge.Size = UDim2.new(1, -16, 0, 22); badge.Position = UDim2.fromOffset(8, nextY)
				badge.BackgroundColor3 = Color3.fromRGB(48, 38, 16); badge.BorderSizePixel = 0; badge.ZIndex = 76; badge.Parent = card
				UITheme.applyCorner(badge, 3); UITheme.applyBorder(badge, C.Gold, 1, 0)
				local bTxt = if lang == "RU" then string.format("◆ АКТИВИРУЕТ: %s (%d)", string.upper(sName), u.NewTier) else string.format("◆ ACTIVATES: %s (%d)", string.upper(sName), u.NewTier)
				local bLbl = UITheme.makeLabel(badge, bTxt, UDim2.fromScale(1, 1), UDim2.new(), Color3.fromRGB(255, 232, 148), 9, Enum.TextXAlignment.Center, F.Mono); bLbl.ZIndex = 77
				nextY += 26
			end

			local descTxt = if lang == "RU" then (ch.DescRU or ch.descRU or "") else (ch.DescEN or ch.descEN or "")
			if isCursed and (ch.RiskRU or ch.RiskEN) then
				local riskTxt = if lang == "RU" then (ch.RiskRU or "") else (ch.RiskEN or "")
				local riskBox = Instance.new("Frame"); riskBox.Size = UDim2.new(1, -16, 0, 48); riskBox.Position = UDim2.fromOffset(8, nextY); riskBox.BackgroundColor3 = Color3.fromRGB(32, 12, 16); riskBox.BorderSizePixel = 0; riskBox.ZIndex = 75; riskBox.Parent = card
				UITheme.applyCorner(riskBox, 3)
				local rLbl = UITheme.makeLabel(riskBox, (if lang == "RU" then "▲ Риск: " else "▲ Risk: ") .. riskTxt, UDim2.new(1, -10, 1, -6), UDim2.fromOffset(5, 3), Color3.fromRGB(224, 90, 90), 10, Enum.TextXAlignment.Left, F.Body, true); rLbl.ZIndex = 76
				local giftBox = Instance.new("Frame"); giftBox.Size = UDim2.new(1, -16, 0, 62); giftBox.Position = UDim2.fromOffset(8, nextY + 52); giftBox.BackgroundColor3 = Color3.fromRGB(26, 22, 14); giftBox.BorderSizePixel = 0; giftBox.ZIndex = 75; giftBox.Parent = card
				UITheme.applyCorner(giftBox, 3)
				local gLbl = UITheme.makeLabel(giftBox, (if lang == "RU" then "◆ Дар: " else "◆ Gift: ") .. descTxt, UDim2.new(1, -10, 1, -6), UDim2.fromOffset(5, 3), Color3.fromRGB(229, 192, 123), 10, Enum.TextXAlignment.Left, F.Body, true); gLbl.ZIndex = 76
			else
				local descLbl = UITheme.makeLabel(card, descTxt, UDim2.new(1, -18, 0, 98), UDim2.fromOffset(9, nextY + 2), C.TextSecondary, 11, Enum.TextXAlignment.Center, F.Body, true); descLbl.ZIndex = 76
			end

			local evoHint = if lang == "RU" then ch.EvoHintRU else ch.EvoHintEN
			if evoHint and evoHint ~= "" then
				local hintLbl = UITheme.makeLabel(card, evoHint, UDim2.new(1, -14, 0, 18), UDim2.new(0, 7, 1, -24), C.Gold, 9, Enum.TextXAlignment.Center, F.Mono, true); hintLbl.ZIndex = 76
			end

			card.MouseEnter:Connect(function()
				card.BackgroundColor3 = Color3.fromRGB(22, 25, 36); stroke.Thickness = 2.2
				if not isBanishMode then stroke.Color = Color3.fromRGB(255, 236, 178); sidebar.HighlightPreview(ch.Schools, ch.UnlockingTiers) end
			end)
			card.MouseLeave:Connect(function()
				card.BackgroundColor3 = C.Surface; refreshBanishVisuals(); sidebar.ClearHighlight()
			end)
			card.MouseButton1Click:Connect(function()
				if isBanishMode then isBanishMode = false; callbacks.OnBanish(idx) else callbacks.OnSelect(idx) end
			end)
		end
	end

	return {
		Overlay = overlay,
		Show = function(payload: any, lang: string)
			curLang = lang or "RU"; isBanishMode = false; curChoices = payload.choices or {}; updateScale()
			local lv = payload.level or 2
			headerLbl.Text = if curLang == "RU" then string.format("УРОВЕНЬ %d  ·  ВЫБЕРИТЕ ДАР ДОЗОРА", lv) else string.format("LEVEL %d  ·  CHOOSE A VIGIL GIFT", lv)
			local rr, sk, bn = payload.rerolls or 0, payload.skips or 0, payload.banishes or 0
			local function setBtnText(btn: TextButton, lbl: TextLabel?, txt: string, active: boolean)
				if lbl then lbl.Text = txt else btn.Text = txt end
				btn.Active = active; btn.BackgroundTransparency = if active then 0 else 0.55
			end
			setBtnText(rerollBtn, rerollLbl, (if curLang == "RU" then "РЕРОЛЛ" else "REROLL") .. " (x" .. tostring(rr) .. ")", rr > 0)
			setBtnText(skipBtn, skipLbl, (if curLang == "RU" then "ПРОПУСК +25% XP" else "SKIP +25% XP") .. " (x" .. tostring(sk) .. ")", sk > 0)
			setBtnText(banishBtn, banishLbl, (if curLang == "RU" then "ИЗГНАНИЕ" else "BANISH") .. " (x" .. tostring(bn) .. ")", bn > 0)
			sidebar.Update(payload.schoolCounts or {}, curLang, nil)
			buildCards(curChoices, curLang)
			refreshBanishVisuals()
			overlay.Visible = true
		end,
		Hide = function() isBanishMode = false; overlay.Visible = false; sidebar.ClearHighlight() end,
		IsOpen = function(): boolean return overlay.Visible end,
	}
end

return LevelUpCardUI