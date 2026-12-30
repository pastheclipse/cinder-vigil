--!strict
-- AtlasUI.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")

local UITheme = require(Shared:WaitForChild("UITheme"))
local IconRegistry = require(Shared:WaitForChild("IconRegistry"))
local ItemRegistry = require(Config:WaitForChild("ItemRegistry"))
local FusionRegistry = require(Config:WaitForChild("FusionRegistry"))
local VowRegistry = require(Config:WaitForChild("VowRegistry"))
local SchoolConfig = require(Config:WaitForChild("SchoolConfig"))

local AtlasUI = {}

export type AtlasHandle = { Overlay: Frame, Open: (tab: string?, profile: any?, lang: string?, allowSeal: boolean?) -> (), Close: () -> (), IsOpen: () -> boolean, Refresh: (profile: any?, lang: string?) -> () }

function AtlasUI.Create(parent: Instance, onToggleSealSchool: ((schoolId: string) -> ())?): AtlasHandle
	local C = UITheme.Colors
	local F = UITheme.Fonts

	local overlay = Instance.new("Frame"); overlay.Name = "GothicAtlasOverlay"; overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(4, 5, 9); overlay.BackgroundTransparency = 0.22; overlay.BorderSizePixel = 0
	overlay.Visible = false; overlay.Active = true; overlay.ZIndex = 80; overlay.Parent = parent

	local win = Instance.new("Frame"); win.Name = "AtlasWindow"; win.Size = UDim2.fromOffset(960, 580)
	win.AnchorPoint = Vector2.new(0.5, 0.5); win.Position = UDim2.fromScale(0.5, 0.5)
	win.BackgroundColor3 = C.GlassDark; win.BorderSizePixel = 0; win.ZIndex = 81; win.Parent = overlay
	UITheme.applyCorner(win, 5); UITheme.applyBorder(win, C.BorderGold, 1.3, 0); UITheme.applyStoneGradient(win); UITheme.addGothicFiligree(win, C.BorderGold, true, true)

	local scale = Instance.new("UIScale"); scale.Parent = win
	local function updateScale()
		local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
		scale.Scale = math.clamp(math.min((vp.X - 24) / 980, (vp.Y - 24) / 600, 1.0), 0.42, 1.0)
	end

	local titleLbl = UITheme.makeLabel(win, "АТЛАС ДОЗОРА", UDim2.fromOffset(420, 28), UDim2.fromOffset(18, 12), C.Gold, 19, Enum.TextXAlignment.Left, F.Display); titleLbl.ZIndex = 82
	local closeBtn = UITheme.makeButton(win, { text = "✕", size = UDim2.fromOffset(34, 30), pos = UDim2.new(1, -46, 0, 10), accent = C.Gold, textColor = C.TextPrimary, textSize = 14, onClick = function() overlay.Visible = false end }); closeBtn.ZIndex = 83

	local TABS = { { id = "Weapons", ru = "Оружие", en = "Weapons" }, { id = "Relics", ru = "Реликвии", en = "Relics" }, { id = "Fusions", ru = "Слияния", en = "Fusions" }, { id = "Vows", ru = "Обеты", en = "Vows" }, { id = "Schools", ru = "Школы", en = "Schools" } }
	local tabBtns: { [string]: { btn: TextButton, stroke: UIStroke, lbl: TextLabel } } = {}
	local activeTab, curLang, curProfile, canSeal = "Weapons", "RU", nil :: any, false

	local tabBar = Instance.new("Frame"); tabBar.Size = UDim2.new(1, -36, 0, 34); tabBar.Position = UDim2.fromOffset(18, 48); tabBar.BackgroundTransparency = 1; tabBar.ZIndex = 82; tabBar.Parent = win
	local scroll = Instance.new("ScrollingFrame"); scroll.Name = "AtlasScroll"; scroll.Size = UDim2.new(1, -36, 1, -104); scroll.Position = UDim2.fromOffset(18, 90)
	scroll.BackgroundTransparency = 1; scroll.BorderSizePixel = 0; scroll.ScrollBarThickness = 5; scroll.ScrollBarImageColor3 = C.Gold
	scroll.CanvasSize = UDim2.fromOffset(0, 0); scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y; scroll.ZIndex = 82; scroll.Parent = win

	local function clearScroll() for _, ch in ipairs(scroll:GetChildren()) do ch:Destroy() end end
	local function isDiscovered(itemId: string): boolean
		if not curProfile then return true end
		local disc = curProfile.DiscoveredItems
		if type(disc) ~= "table" or next(disc) == nil then local def = ItemRegistry.Get(itemId); return def ~= nil and def.UnlockWave <= 1 end
		return disc[itemId] == true
	end
	local function makeGridLayout(cellW: number, cellH: number)
		local gl = Instance.new("UIGridLayout"); gl.CellSize = UDim2.fromOffset(cellW, cellH); gl.CellPadding = UDim2.fromOffset(10, 10); gl.SortOrder = Enum.SortOrder.LayoutOrder; gl.Parent = scroll
	end

	local function renderItemCard(order: number, def: ItemRegistry.ItemDef, extraLine: string?, forceRevealed: boolean?)
		local discovered = forceRevealed or isDiscovered(def.Id)
		local rMeta = ItemRegistry.GetRarityMeta(def.Rarity)
		local rarCol = if discovered then rMeta.Color3 else Color3.fromRGB(54, 60, 74)
		local card = Instance.new("Frame"); card.LayoutOrder = order; card.BackgroundColor3 = if discovered then C.Surface else Color3.fromRGB(9, 10, 15); card.BorderSizePixel = 0; card.ZIndex = 83; card.Parent = scroll
		UITheme.applyCorner(card, 4); UITheme.applyBorder(card, rarCol, 1.1, 0); UITheme.applyStoneGradient(card); UITheme.addGothicFiligree(card, rarCol, false, false)
		local niche = Instance.new("Frame"); niche.Size = UDim2.fromOffset(54, 54); niche.Position = UDim2.fromOffset(10, 12); niche.BackgroundColor3 = Color3.fromRGB(7, 8, 12); niche.BorderSizePixel = 0; niche.ZIndex = 84; niche.Parent = card
		UITheme.applyCorner(niche, 12); UITheme.applyBorder(niche, rarCol, 1, 0)
		local icon = Instance.new("ImageLabel"); icon.Size = UDim2.fromOffset(40, 40); icon.AnchorPoint = Vector2.new(0.5, 0.5); icon.Position = UDim2.fromScale(0.5, 0.5); icon.BackgroundTransparency = 1; icon.ZIndex = 85; icon.Parent = niche
		IconRegistry.ApplyIcon(icon, def.IconKey, if discovered then Color3.fromHex(def.ColorHex) else Color3.fromRGB(36, 40, 50), 36)
		local tLbl = UITheme.makeLabel(card, if discovered then (if curLang == "RU" then def.TitleRU else def.TitleEN) else "???", UDim2.new(1, -78, 0, 18), UDim2.fromOffset(72, 10), if discovered then C.TextPrimary else C.TextMuted, 13, Enum.TextXAlignment.Left, F.Heading); tLbl.ZIndex = 84
		local tagLbl = UITheme.makeLabel(card, (if curLang == "RU" then rMeta.LabelRU else rMeta.LabelEN) .. string.format("  ·  %s %d", if curLang == "RU" then "Волна" else "Wave", def.UnlockWave), UDim2.new(1, -78, 0, 14), UDim2.fromOffset(72, 28), rarCol, 9, Enum.TextXAlignment.Left, F.Mono); tagLbl.ZIndex = 84
		local descTxt = if discovered then (if curLang == "RU" then def.DescRU else def.DescEN) else (if curLang == "RU" then string.format("Не открыто. Открывается с Волны %d.", def.UnlockWave) else string.format("Undiscovered. Unlocks from Wave %d.", def.UnlockWave))
		local dLbl = UITheme.makeLabel(card, descTxt, UDim2.new(1, -78, 0, 42), UDim2.fromOffset(72, 44), C.TextSecondary, 10, Enum.TextXAlignment.Left, F.Body, true); dLbl.ZIndex = 84
		if extraLine and extraLine ~= "" then local eLbl = UITheme.makeLabel(card, extraLine, UDim2.new(1, -18, 0, 16), UDim2.new(0, 10, 1, -22), C.Gold, 9, Enum.TextXAlignment.Left, F.Mono); eLbl.ZIndex = 84 end
	end

	local function renderActiveTab()
		clearScroll()
		titleLbl.Text = if curLang == "RU" then "АТЛАС ДОЗОРА" else "VIGIL ATLAS"
		for _, t in ipairs(TABS) do
			local tb = tabBtns[t.id]
			if tb then
				local active = (activeTab == t.id)
				tb.btn.BackgroundColor3 = if active then Color3.fromRGB(36, 30, 18) else Color3.fromRGB(16, 18, 26)
				tb.stroke.Color = if active then C.Gold else C.BorderSubtle
				tb.lbl.Text = if curLang == "RU" then t.ru else t.en
				tb.lbl.TextColor3 = if active then C.Gold else C.TextSecondary
			end
		end

		if activeTab == "Weapons" then
			makeGridLayout(448, 114)
			for i, def in ipairs(ItemRegistry.GetAllByCategory("Weapon")) do
				local pairTxt = ""
				if def.EvolutionPairId and def.AscendedId then
					local pDef, aDef = ItemRegistry.Get(def.EvolutionPairId), ItemRegistry.Get(def.AscendedId)
					if pDef and aDef then pairTxt = string.format("%s + %s → %s", if curLang == "RU" then def.TitleRU else def.TitleEN, if curLang == "RU" then pDef.TitleRU else pDef.TitleEN, if curLang == "RU" then aDef.TitleRU else aDef.TitleEN) end
				end
				renderItemCard(i, def, pairTxt, true)
			end
		elseif activeTab == "Relics" then
			makeGridLayout(448, 114)
			for i, def in ipairs(ItemRegistry.GetAllByCategory("Relic")) do
				local pairTxt = ""
				if def.EvolutionPairId then local wDef = ItemRegistry.Get(def.EvolutionPairId); if wDef then pairTxt = (if curLang == "RU" then "Возвышает: " else "Ascends: ") .. (if curLang == "RU" then wDef.TitleRU else wDef.TitleEN) end
				elseif def.RiskRU then pairTxt = if curLang == "RU" then "▲ Риск: " .. def.RiskRU else "▲ Risk: " .. (def.RiskEN or "") end
				renderItemCard(i, def, pairTxt, def.UnlockWave <= 3)
			end
		elseif activeTab == "Fusions" then
			makeGridLayout(448, 128)
			for i, fId in ipairs(FusionRegistry.Order) do
				local f, def = FusionRegistry.Fusions[fId], ItemRegistry.Get(fId)
				if f and def then
					local wA, wB = ItemRegistry.Get(f.WeaponA), ItemRegistry.Get(f.WeaponB)
					local recipe = string.format("%s (MAX) + %s (MAX) · %s 7+", if wA then (if curLang == "RU" then wA.TitleRU else wA.TitleEN) else f.WeaponA, if wB then (if curLang == "RU" then wB.TitleRU else wB.TitleEN) else f.WeaponB, if curLang == "RU" then "Волна" else "Wave")
					renderItemCard(i, def, recipe, true)
				end
			end
		elseif activeTab == "Vows" then
			makeGridLayout(448, 108)
			for i, vId in ipairs(VowRegistry.Order) do
				local v = VowRegistry.Vows[vId]
				local pseudoDef: ItemRegistry.ItemDef = { Id = v.Id, Category = "Vow", Rarity = v.Rarity, Schools = v.Schools, UnlockWave = 1, MaxLevel = 1, BaseWeight = 100, IconKey = v.IconKey, NameKey = v.Id, DescKey = v.Id, TitleRU = v.TitleRU, TitleEN = v.TitleEN, DescRU = v.DescRU, DescEN = v.DescEN, RiskRU = v.RiskRU, RiskEN = v.RiskEN, ColorHex = v.ColorHex }
				local extra = if v.RiskRU then (if curLang == "RU" then "▲ Риск: " .. v.RiskRU else "▲ Risk: " .. (v.RiskEN or "")) else (if curLang == "RU" then "Награда Маяка Дозора" else "Vigil Beacon Reward")
				renderItemCard(i, pseudoDef, extra, true)
			end
		elseif activeTab == "Schools" then
			makeGridLayout(448, 152)
			local sealedSet: { [string]: boolean } = {}
			if curProfile and type(curProfile.SealedSchools) == "table" then for _, sId in ipairs(curProfile.SealedSchools) do sealedSet[sId] = true end end
			for i, sId in ipairs(SchoolConfig.Order) do
				local s = SchoolConfig.Schools[sId]
				local col = Color3.fromHex(s.ColorHex)
				local isSealed = sealedSet[sId] == true
				local card = Instance.new("Frame"); card.LayoutOrder = i; card.BackgroundColor3 = if isSealed then Color3.fromRGB(28, 12, 16) else C.Surface; card.BorderSizePixel = 0; card.ZIndex = 83; card.Parent = scroll
				UITheme.applyCorner(card, 4); UITheme.applyBorder(card, if isSealed then Color3.fromRGB(224, 90, 90) else col, 1.2, 0); UITheme.applyStoneGradient(card); UITheme.addGothicFiligree(card, if isSealed then Color3.fromRGB(224, 90, 90) else col, true, false)
				local icon = Instance.new("ImageLabel"); icon.Size = UDim2.fromOffset(28, 28); icon.Position = UDim2.fromOffset(10, 10); icon.BackgroundTransparency = 1; icon.ZIndex = 84; icon.Parent = card
				IconRegistry.ApplyIcon(icon, s.IconKey, col, 24)
				local title = UITheme.makeLabel(card, SchoolConfig.GetName(sId, curLang), UDim2.fromOffset(220, 22), UDim2.fromOffset(44, 12), col, 15, Enum.TextXAlignment.Left, F.Heading); title.ZIndex = 84
				if canSeal and onToggleSealSchool then
					local sealBtn = UITheme.makeButton(card, {
						text = if isSealed then (if curLang == "RU" then "СНЯТЬ ПЕЧАТЬ" else "UNSEAL") else (if curLang == "RU" then "ЗАПЕЧАТАТЬ" else "SEAL"),
						size = UDim2.fromOffset(118, 24), pos = UDim2.new(1, -128, 0, 10),
						accent = if isSealed then C.Crimson else C.Gold, textColor = if isSealed then C.Crimson else C.TextPrimary,
						borderColor = if isSealed then C.CrimsonDark else C.Border, textSize = 10,
						onClick = function() onToggleSealSchool(sId) end,
					}); sealBtn.ZIndex = 85
				end
				local yOff = 44
				for _, tier in ipairs({ 2, 4, 6 }) do
					local l = UITheme.makeLabel(card, string.format("(%d) %s", tier, SchoolConfig.GetTierDesc(sId, tier, curLang)), UDim2.new(1, -20, 0, 32), UDim2.fromOffset(10, yOff), C.TextSecondary, 10, Enum.TextXAlignment.Left, F.Body, true); l.ZIndex = 84
					yOff += 34
				end
			end
		end
	end

	for i, t in ipairs(TABS) do
		local w = math.floor(924 / #TABS) - 6
		local btn, st, lbl = UITheme.makeButton(tabBar, {
			text = t.ru, size = UDim2.fromOffset(w, 32), pos = UDim2.fromOffset((i - 1) * (w + 7), 0),
			accent = C.Gold, textColor = C.TextSecondary, textSize = 12,
			onClick = function() activeTab = t.id; renderActiveTab() end,
		}); btn.ZIndex = 83
		tabBtns[t.id] = { btn = btn, stroke = st, lbl = lbl }
	end

	return {
		Overlay = overlay,
		Open = function(tab, profile, lang, allowSeal)
			if tab then activeTab = tab end; if profile then curProfile = profile end; if lang then curLang = lang end
			canSeal = (allowSeal == true); updateScale(); renderActiveTab(); overlay.Visible = true
		end,
		Close = function() overlay.Visible = false end,
		IsOpen = function(): boolean return overlay.Visible end,
		Refresh = function(profile, lang)
			if profile then curProfile = profile end; if lang then curLang = lang end
			if overlay.Visible then renderActiveTab() end
		end,
	}
end

return AtlasUI