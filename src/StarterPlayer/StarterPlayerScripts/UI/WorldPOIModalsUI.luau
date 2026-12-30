--!strict
-- WorldPOIModalsUI.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local UITheme = require(Shared:WaitForChild("UITheme"))
local IconRegistry = require(Shared:WaitForChild("IconRegistry"))
local ItemRegistry = require(Config:WaitForChild("ItemRegistry"))
local SchoolConfig = require(Config:WaitForChild("SchoolConfig"))

local WorldPOIModalsUI = {}

export type POICallbacks = { OnSelectVow: (beaconId: string, vowId: string) -> (), OnMerchantBuy: (merchantId: string, slotIndex: number) -> (), OnAltarDeal: (altarId: string, dealType: string, pickId: string) -> (), OnCloseModal: (modalKind: string) -> (), OnClaimCoffer: () -> (), OnClickSfx: (() -> ())? }
export type POIModalsHandle = { Overlay: Frame, ShowVows: (payload: any, lang: string) -> (), ShowMerchant: (payload: any, lang: string) -> (), ShowAltar: (payload: any, lang: string) -> (), ShowCoffer: (payload: any, lang: string) -> (), Close: () -> (), IsOpen: () -> boolean }

function WorldPOIModalsUI.Create(parent: Instance, cb: POICallbacks): POIModalsHandle
	local C, F = UITheme.Colors, UITheme.Fonts
	local overlay = Instance.new("Frame"); overlay.Name = "WorldPOIModalOverlay"; overlay.Size = UDim2.fromScale(1, 1); overlay.BackgroundColor3 = Color3.fromRGB(4, 5, 9); overlay.BackgroundTransparency = 0.24; overlay.BorderSizePixel = 0; overlay.Visible = false; overlay.Active = true; overlay.ZIndex = 76; overlay.Parent = parent
	local win = Instance.new("Frame"); win.Name = "POIWindow"; win.Size = UDim2.fromOffset(880, 500); win.AnchorPoint = Vector2.new(0.5, 0.5); win.Position = UDim2.fromScale(0.5, 0.5); win.BackgroundColor3 = C.GlassDark; win.BorderSizePixel = 0; win.ZIndex = 77; win.Parent = overlay
	UITheme.applyCorner(win, 5)
	local winStroke = UITheme.applyBorder(win, C.Gold, 1.4, 0)
	UITheme.applyStoneGradient(win)
	UITheme.addGothicFiligree(win, C.BorderGold, true, true)
	local scale = Instance.new("UIScale"); scale.Parent = win

	local function fitWindow(w: number, h: number)
		win.Size = UDim2.fromOffset(w, h)
		local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
		scale.Scale = math.clamp(math.min((vp.X - 24) / (w + 20), (vp.Y - 24) / (h + 20), 1.0), 0.42, 1.0)
	end
	local function clearWin() for _, ch in ipairs(win:GetChildren()) do if not ch:IsA("UICorner") and not ch:IsA("UIStroke") and not ch:IsA("UIScale") and not ch:IsA("UIGradient") and ch.Name ~= "_GothicFiligree" then ch:Destroy() end end end

	local activeKind, cofferToken = "", 0
	local function sfx() if cb.OnClickSfx then cb.OnClickSfx() end end
	local function closeSelf(notifyServer: boolean)
		local prev = activeKind; activeKind = ""; cofferToken += 1; overlay.Visible = false
		if notifyServer and prev ~= "" then cb.OnCloseModal(prev) end
	end

	local function showVows(payload: any, lang: string)
		clearWin(); activeKind = "Vow"; fitWindow(880, 460); winStroke.Color = C.Gold
		local beaconId = payload.beaconId or ""
		UITheme.makeLabel(win, if lang == "RU" then "МАЯК ДОЗОРА ЗАЖЖЁН  ·  ПРИМИТЕ ОБЕТ" else "VIGIL BEACON LIT  ·  SWEAR A VOW", UDim2.new(1, -24, 0, 30), UDim2.fromOffset(12, 14), C.Gold, 19, Enum.TextXAlignment.Center, F.Display).ZIndex = 78
		UITheme.makeLabel(win, if lang == "RU" then "Выберите 1 из 3 Обетов Дозора. Его сила действует до конца забега." else "Choose 1 of 3 Vigil Vows. Its blessing lasts for the entire run.", UDim2.new(1, -24, 0, 18), UDim2.fromOffset(12, 44), C.TextSecondary, 11, Enum.TextXAlignment.Center, F.Body).ZIndex = 78
		local vows = payload.vows or {}; local count = math.max(1, #vows); local gap = 14; local cardW = math.floor((836 - gap * (count - 1)) / count)
		for idx, v in ipairs(vows) do
			local rMeta = ItemRegistry.GetRarityMeta(v.Rarity or "Rare"); local rCol = rMeta.Color3
			local card = Instance.new("TextButton"); card.Size = UDim2.fromOffset(cardW, 360); card.Position = UDim2.fromOffset(22 + (idx - 1) * (cardW + gap), 76); card.BackgroundColor3 = C.Surface; card.BorderSizePixel = 0; card.Text = ""; card.AutoButtonColor = false; card.ZIndex = 78; card.Parent = win
			UITheme.applyCorner(card, 5); local st = UITheme.applyBorder(card, rCol, 1.4, 0); UITheme.applyStoneGradient(card); UITheme.addGothicFiligree(card, rCol, true, true)
			local niche = Instance.new("Frame"); niche.Size = UDim2.fromOffset(76, 80); niche.AnchorPoint = Vector2.new(0.5, 0); niche.Position = UDim2.new(0.5, 0, 0, 22); niche.BackgroundColor3 = Color3.fromRGB(7, 9, 14); niche.BorderSizePixel = 0; niche.ZIndex = 79; niche.Parent = card
			UITheme.applyCorner(niche, 24); UITheme.applyBorder(niche, rCol, 1.2, 0)
			local ic = Instance.new("ImageLabel"); ic.Size = UDim2.fromOffset(50, 50); ic.AnchorPoint = Vector2.new(0.5, 0.5); ic.Position = UDim2.fromScale(0.5, 0.5); ic.BackgroundTransparency = 1; ic.ZIndex = 80; ic.Parent = niche
			IconRegistry.ApplyIcon(ic, v.IconKey or "beacon", Color3.fromHex(v.ColorHex or rMeta.ColorHex), 46)
			UITheme.makeLabel(card, (if lang == "RU" then "ОБЕТ · " else "VOW · ") .. (if lang == "RU" then rMeta.LabelRU else rMeta.LabelEN), UDim2.new(1, -16, 0, 16), UDim2.fromOffset(8, 110), rCol, 10, Enum.TextXAlignment.Center, F.Mono).ZIndex = 79
			UITheme.makeLabel(card, if lang == "RU" then v.TitleRU else v.TitleEN, UDim2.new(1, -16, 0, 34), UDim2.fromOffset(8, 128), C.TextPrimary, 15, Enum.TextXAlignment.Center, F.Heading, true).ZIndex = 79
			local schoolTags = {}; for _, sId in ipairs(v.Schools or {}) do table.insert(schoolTags, "[" .. SchoolConfig.GetName(sId, lang) .. "]") end
			UITheme.makeLabel(card, table.concat(schoolTags, "  "), UDim2.new(1, -16, 0, 16), UDim2.fromOffset(8, 164), C.TextSecondary, 10, Enum.TextXAlignment.Center, F.Mono).ZIndex = 79
			if v.RiskRU or v.RiskEN then
				local rBox = Instance.new("Frame"); rBox.Size = UDim2.new(1, -18, 0, 52); rBox.Position = UDim2.fromOffset(9, 190); rBox.BackgroundColor3 = Color3.fromRGB(34, 12, 16); rBox.BorderSizePixel = 0; rBox.ZIndex = 79; rBox.Parent = card; UITheme.applyCorner(rBox, 3)
				UITheme.makeLabel(rBox, if lang == "RU" then "▲ Риск: " .. v.RiskRU else "▲ Risk: " .. (v.RiskEN or ""), UDim2.new(1, -10, 1, -6), UDim2.fromOffset(5, 3), C.Crimson, 10, Enum.TextXAlignment.Left, F.Body, true).ZIndex = 80
				local gBox = Instance.new("Frame"); gBox.Size = UDim2.new(1, -18, 0, 74); gBox.Position = UDim2.fromOffset(9, 248); gBox.BackgroundColor3 = Color3.fromRGB(26, 22, 14); gBox.BorderSizePixel = 0; gBox.ZIndex = 79; gBox.Parent = card; UITheme.applyCorner(gBox, 3)
				UITheme.makeLabel(gBox, if lang == "RU" then "◆ Дар: " .. v.DescRU else "◆ Gift: " .. v.DescEN, UDim2.new(1, -10, 1, -6), UDim2.fromOffset(5, 3), C.Gold, 11, Enum.TextXAlignment.Left, F.Body, true).ZIndex = 80
			else
				UITheme.makeLabel(card, if lang == "RU" then v.DescRU else v.DescEN, UDim2.new(1, -20, 0, 110), UDim2.fromOffset(10, 194), C.TextSecondary, 12, Enum.TextXAlignment.Center, F.Body, true).ZIndex = 79
			end
			UITheme.makeLabel(card, if lang == "RU" then "[ ПРИНЯТЬ ОБЕТ ]" else "[ SWEAR VOW ]", UDim2.new(1, -16, 0, 22), UDim2.new(0, 8, 1, -30), C.Gold, 11, Enum.TextXAlignment.Center, F.Mono).ZIndex = 79
			card.MouseEnter:Connect(function() card.BackgroundColor3 = Color3.fromRGB(24, 27, 38); st.Color = C.GoldBright; st.Thickness = 2.0 end)
			card.MouseLeave:Connect(function() card.BackgroundColor3 = Color3.fromRGB(14, 17, 25); st.Color = rCol; st.Thickness = 1.4 end)
			card.MouseButton1Click:Connect(function() sfx(); closeSelf(false); cb.OnSelectVow(beaconId, v.Id) end)
		end
		overlay.Visible = true
	end

	local function showMerchant(payload: any, lang: string)
		clearWin(); activeKind = "Merchant"; fitWindow(860, 500); winStroke.Color = C.Gold
		local merchantId = payload.merchantId or ""; local runGold = math.floor(tonumber(payload.runGold) or 0)
		local restock = math.max(0, math.floor(tonumber(payload.restockSec) or 0))
		local mStr = string.format("%02d:%02d", math.floor(restock / 60), restock % 60)
		UITheme.makeLabel(win, if lang == "RU" then "СТРАНСТВУЮЩИЙ ТОРГОВЕЦ" else "WANDERING MERCHANT", UDim2.fromOffset(440, 28), UDim2.fromOffset(20, 14), C.Gold, 19, Enum.TextXAlignment.Left, F.Display).ZIndex = 78
		UITheme.makeLabel(win, if lang == "RU" then string.format("Золото забега: %d G   ·   Обновление лавки: %s", runGold, mStr) else string.format("Run Gold: %d G   ·   Restock in: %s", runGold, mStr), UDim2.fromOffset(480, 18), UDim2.fromOffset(20, 44), C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Mono).ZIndex = 78
		UITheme.makeButton(win, { text = if lang == "RU" then "Уйти [Esc]" else "Leave [Esc]", size = UDim2.fromOffset(124, 32), pos = UDim2.new(1, -142, 0, 14), accent = C.Gold, textColor = C.TextPrimary, textSize = 12, onClick = function() sfx(); closeSelf(true) end }).ZIndex = 79
		local list = Instance.new("Frame"); list.Size = UDim2.new(1, -40, 1, -86); list.Position = UDim2.fromOffset(20, 72); list.BackgroundTransparency = 1; list.ZIndex = 78; list.Parent = win
		local ll = Instance.new("UIListLayout"); ll.Padding = UDim.new(0, 8); ll.Parent = list
		for _, sl in ipairs(payload.stock or {}) do
			local rMeta = ItemRegistry.GetRarityMeta(sl.Rarity or "Rare"); local rCol = if sl.Sold then C.BorderSubtle else rMeta.Color3
			local row = Instance.new("Frame"); row.Size = UDim2.new(1, 0, 0, 74); row.BackgroundColor3 = if sl.Sold then Color3.fromRGB(11, 12, 16) else C.Surface; row.BorderSizePixel = 0; row.ZIndex = 79; row.Parent = list
			UITheme.applyCorner(row, 4); UITheme.applyBorder(row, rCol, 1.2, 0); UITheme.applyStoneGradient(row); UITheme.addGothicFiligree(row, rCol, false, false)
			local niche = Instance.new("Frame"); niche.Size = UDim2.fromOffset(52, 52); niche.Position = UDim2.fromOffset(12, 11); niche.BackgroundColor3 = Color3.fromRGB(7, 9, 13); niche.BorderSizePixel = 0; niche.ZIndex = 80; niche.Parent = row
			UITheme.applyCorner(niche, 12); UITheme.applyBorder(niche, rCol, 1, 0)
			local ic = Instance.new("ImageLabel"); ic.Size = UDim2.fromOffset(38, 38); ic.AnchorPoint = Vector2.new(0.5, 0.5); ic.Position = UDim2.fromScale(0.5, 0.5); ic.BackgroundTransparency = 1; ic.ZIndex = 81; ic.Parent = niche
			IconRegistry.ApplyIcon(ic, sl.IconKey or "gold", if sl.Sold then Color3.fromRGB(64, 70, 82) else Color3.fromHex(sl.ColorHex or rMeta.ColorHex), 34)
			UITheme.makeLabel(row, if lang == "RU" then sl.TitleRU else sl.TitleEN, UDim2.fromOffset(480, 20), UDim2.fromOffset(76, 10), if sl.Sold then C.TextMuted else C.TextPrimary, 14, Enum.TextXAlignment.Left, F.Heading).ZIndex = 80
			UITheme.makeLabel(row, if lang == "RU" then sl.DescRU else sl.DescEN, UDim2.fromOffset(540, 32), UDim2.fromOffset(76, 32), C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Body, true).ZIndex = 80
			local canAfford = (not sl.Sold) and (runGold >= (sl.Price or 0))
			UITheme.makeButton(row, {
				text = if sl.Sold then (if lang == "RU" then "ПРОДАНО" else "SOLD") else string.format("%d G", sl.Price or 0),
				size = UDim2.fromOffset(136, 36), pos = UDim2.new(1, -152, 0.5, -18),
				accent = if canAfford then C.Gold else C.BorderSubtle,
				bgColor = if canAfford then Color3.fromRGB(40, 32, 16) else Color3.fromRGB(14, 16, 22),
				textColor = if sl.Sold then C.TextMuted elseif canAfford then C.GoldBright else C.Crimson,
				textSize = 13, font = F.Mono,
				onClick = function() if not canAfford then return end; sfx(); cb.OnMerchantBuy(merchantId, sl.SlotIndex) end,
			}).ZIndex = 81
		end
		overlay.Visible = true
	end

	local function showAltar(payload: any, lang: string)
		clearWin(); activeKind = "Altar"; fitWindow(880, 500); winStroke.Color = Color3.fromRGB(224, 58, 78)
		local altarId = payload.altarId or ""
		UITheme.makeLabel(win, if lang == "RU" then "ПРОКЛЯТЫЙ АЛТАРЬ  ·  КРОВАВАЯ СДЕЛКА" else "CURSED ALTAR  ·  BLOOD PACT", UDim2.new(1, -24, 0, 30), UDim2.fromOffset(12, 14), Color3.fromRGB(255, 72, 98), 19, Enum.TextXAlignment.Center, F.Display).ZIndex = 78
		UITheme.makeLabel(win, if lang == "RU" then "Приняв одну сделку, алтарь расколется и погаснет навсегда." else "Accepting a single pact shatters the altar forever.", UDim2.new(1, -24, 0, 18), UDim2.fromOffset(12, 44), C.TextSecondary, 11, Enum.TextXAlignment.Center, F.Body).ZIndex = 78
		local colA = Instance.new("Frame"); colA.Size = UDim2.fromOffset(412, 356); colA.Position = UDim2.fromOffset(20, 74); colA.BackgroundColor3 = Color3.fromRGB(20, 10, 14); colA.BorderSizePixel = 0; colA.ZIndex = 78; colA.Parent = win; UITheme.applyCorner(colA, 4); UITheme.applyBorder(colA, C.CrimsonDark, 1.2, 0)
		UITheme.makeLabel(colA, if lang == "RU" then "СДЕЛКА А · ПРОКЛЯТЫЙ ДАР" else "DEAL A · CURSED RELIC", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(10, 8), Color3.fromRGB(255, 92, 114), 12, Enum.TextXAlignment.Left, F.Mono).ZIndex = 79
		for i, cDef in ipairs(payload.cursedChoices or {}) do
			local card = Instance.new("TextButton"); card.Size = UDim2.new(1, -20, 0, 148); card.Position = UDim2.fromOffset(10, 36 + (i - 1) * 158); card.BackgroundColor3 = Color3.fromRGB(26, 12, 18); card.BorderSizePixel = 0; card.Text = ""; card.AutoButtonColor = false; card.ZIndex = 79; card.Parent = colA
			UITheme.applyCorner(card, 4); local st = UITheme.applyBorder(card, Color3.fromRGB(200, 48, 72), 1.2, 0)
			local ic = Instance.new("ImageLabel"); ic.Size = UDim2.fromOffset(40, 40); ic.Position = UDim2.fromOffset(12, 12); ic.BackgroundTransparency = 1; ic.ZIndex = 80; ic.Parent = card
			IconRegistry.ApplyIcon(ic, cDef.IconKey or cDef.Id, Color3.fromRGB(255, 68, 96), 36)
			UITheme.makeLabel(card, if lang == "RU" then cDef.TitleRU else cDef.TitleEN, UDim2.new(1, -68, 0, 20), UDim2.fromOffset(60, 12), C.TextPrimary, 14, Enum.TextXAlignment.Left, F.Heading).ZIndex = 80
			UITheme.makeLabel(card, if lang == "RU" then "▲ Риск: " .. (cDef.RiskRU or "") else "▲ Risk: " .. (cDef.RiskEN or ""), UDim2.new(1, -20, 0, 36), UDim2.fromOffset(12, 58), C.Crimson, 10, Enum.TextXAlignment.Left, F.Body, true).ZIndex = 80
			UITheme.makeLabel(card, if lang == "RU" then "◆ Дар: " .. (cDef.DescRU or "") else "◆ Gift: " .. (cDef.DescEN or ""), UDim2.new(1, -20, 0, 42), UDim2.fromOffset(12, 96), C.Gold, 10, Enum.TextXAlignment.Left, F.Body, true).ZIndex = 80
			card.MouseEnter:Connect(function() card.BackgroundColor3 = Color3.fromRGB(40, 16, 24); st.Color = C.Gold end)
			card.MouseLeave:Connect(function() card.BackgroundColor3 = Color3.fromRGB(26, 12, 18); st.Color = Color3.fromRGB(200, 48, 72) end)
			card.MouseButton1Click:Connect(function() sfx(); closeSelf(false); cb.OnAltarDeal(altarId, "cursed_item", cDef.Id) end)
		end
		local colB = Instance.new("Frame"); colB.Size = UDim2.fromOffset(412, 356); colB.Position = UDim2.fromOffset(448, 74); colB.BackgroundColor3 = Color3.fromRGB(20, 10, 14); colB.BorderSizePixel = 0; colB.ZIndex = 78; colB.Parent = win; UITheme.applyCorner(colB, 4); UITheme.applyBorder(colB, C.CrimsonDark, 1.2, 0)
		UITheme.makeLabel(colB, if lang == "RU" then "СДЕЛКА Б · КРОВАВЫЙ КОНТРАКТ" else "DEAL B · BLOOD CONTRACT", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(10, 8), C.Gold, 12, Enum.TextXAlignment.Left, F.Mono).ZIndex = 79
		for i, ct in ipairs(payload.contracts or {}) do
			local card = Instance.new("TextButton"); card.Size = UDim2.new(1, -20, 0, 148); card.Position = UDim2.fromOffset(10, 36 + (i - 1) * 158); card.BackgroundColor3 = Color3.fromRGB(26, 14, 16); card.BorderSizePixel = 0; card.Text = ""; card.AutoButtonColor = false; card.ZIndex = 79; card.Parent = colB
			UITheme.applyCorner(card, 4); local st = UITheme.applyBorder(card, C.BorderGold, 1.2, 0)
			UITheme.makeLabel(card, if lang == "RU" then ct.TitleRU else ct.TitleEN, UDim2.new(1, -24, 0, 22), UDim2.fromOffset(12, 12), C.GoldBright, 15, Enum.TextXAlignment.Left, F.Heading).ZIndex = 80
			UITheme.makeLabel(card, if lang == "RU" then "▲ Цена: " .. ct.RiskRU else "▲ Cost: " .. ct.RiskEN, UDim2.new(1, -24, 0, 42), UDim2.fromOffset(12, 42), C.Crimson, 11, Enum.TextXAlignment.Left, F.Body, true).ZIndex = 80
			UITheme.makeLabel(card, if lang == "RU" then "◆ Награда: " .. ct.GiftRU else "◆ Reward: " .. ct.GiftEN, UDim2.new(1, -24, 0, 46), UDim2.fromOffset(12, 90), C.Gold, 11, Enum.TextXAlignment.Left, F.Body, true).ZIndex = 80
			card.MouseEnter:Connect(function() card.BackgroundColor3 = Color3.fromRGB(40, 20, 22); st.Color = C.GoldBright end)
			card.MouseLeave:Connect(function() card.BackgroundColor3 = Color3.fromRGB(26, 14, 16); st.Color = C.BorderGold end)
			card.MouseButton1Click:Connect(function() sfx(); closeSelf(false); cb.OnAltarDeal(altarId, "contract", ct.ContractId) end)
		end
		UITheme.makeButton(win, { text = if lang == "RU" then "Уйти без сделки [Esc]" else "Walk Away [Esc]", size = UDim2.fromOffset(220, 38), pos = UDim2.new(0.5, -110, 1, -52), accent = C.Border, textColor = C.TextSecondary, textSize = 12, onClick = function() sfx(); closeSelf(true) end }).ZIndex = 80
		overlay.Visible = true
	end

	local function showCoffer(payload: any, lang: string)
		clearWin(); activeKind = "Coffer"; cofferToken += 1; local myTok = cofferToken
		fitWindow(660, 450); local rCol = Color3.fromHex(payload.rarityHex or "#E5C07B"); winStroke.Color = rCol
		local flash = Instance.new("Frame"); flash.Size = UDim2.fromScale(1, 1); flash.BackgroundColor3 = rCol; flash.BackgroundTransparency = 0.25; flash.BorderSizePixel = 0; flash.ZIndex = 90; flash.Parent = win; UITheme.applyCorner(flash, 5)
		TweenService:Create(flash, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
		local pKind = payload.priorityKind or "Treasure"
		local hdrText = if pKind == "Fusion" then (if lang == "RU" then "★ КОВЧЕГ СЛИЯНИЯ ★" else "★ FUSION COFFER ★") elseif pKind == "Ascended" then (if lang == "RU" then "★ КОВЧЕГ ВОЗВЫШЕНИЯ ★" else "★ ASCENSION COFFER ★") else (if lang == "RU" then "КОВЧЕГ СТРАЖА" else "WARDEN'S COFFER")
		UITheme.makeLabel(win, hdrText, UDim2.new(1, -24, 0, 32), UDim2.fromOffset(12, 16), rCol, 22, Enum.TextXAlignment.Center, F.Display).ZIndex = 78
		local barBg = Instance.new("Frame"); barBg.Size = UDim2.new(0.7, 0, 0, 6); barBg.Position = UDim2.new(0.15, 0, 0, 52); barBg.BackgroundColor3 = C.ObsidianDeep; barBg.BorderSizePixel = 0; barBg.ClipsDescendants = true; barBg.ZIndex = 78; barBg.Parent = win; UITheme.applyCorner(barBg, 3)
		local barFill = Instance.new("Frame"); barFill.Size = UDim2.fromScale(0, 1); barFill.BackgroundColor3 = rCol; barFill.BorderSizePixel = 0; barFill.ZIndex = 79; barFill.Parent = barBg; UITheme.applyCorner(barFill, 3)
		UITheme.decorateProgressBar(barBg, barFill, Color3.fromRGB(255, 245, 214), Color3.fromRGB(140, 100, 44), rCol)
		local list = Instance.new("Frame"); list.Size = UDim2.new(1, -48, 0, 240); list.Position = UDim2.fromOffset(24, 72); list.BackgroundTransparency = 1; list.ZIndex = 78; list.Parent = win
		local ll = Instance.new("UIListLayout"); ll.Padding = UDim.new(0, 10); ll.Parent = list
		local itemFrames: { Frame } = {}
		for _, it in ipairs(payload.items or {}) do
			local m = ItemRegistry.GetRarityMeta(it.Rarity or "Rare"); local icCol = Color3.fromHex(it.ColorHex or m.ColorHex)
			local row = Instance.new("Frame"); row.Size = UDim2.new(1, 0, 0, 68); row.BackgroundColor3 = C.Surface; row.BorderSizePixel = 0; row.Visible = false; row.ZIndex = 79; row.Parent = list
			UITheme.applyCorner(row, 4); UITheme.applyBorder(row, icCol, 1.4, 0); UITheme.applyStoneGradient(row); UITheme.addGothicFiligree(row, icCol, true, false)
			local niche = Instance.new("Frame"); niche.Size = UDim2.fromOffset(48, 48); niche.Position = UDim2.fromOffset(12, 10); niche.BackgroundColor3 = Color3.fromRGB(8, 10, 15); niche.BorderSizePixel = 0; niche.ZIndex = 80; niche.Parent = row
			UITheme.applyCorner(niche, 12); UITheme.applyBorder(niche, icCol, 1, 0)
			local img = Instance.new("ImageLabel"); img.Size = UDim2.fromOffset(36, 36); img.AnchorPoint = Vector2.new(0.5, 0.5); img.Position = UDim2.fromScale(0.5, 0.5); img.BackgroundTransparency = 1; img.ZIndex = 81; img.Parent = niche
			IconRegistry.ApplyIcon(img, it.IconKey or it.Id, icCol, 32)
			local prefix = if it.IsFusion then (if lang == "RU" then "★ СЛИЯНИЕ · " else "★ FUSION · ") elseif it.IsEvolution then (if lang == "RU" then "★ ВОЗВЫШЕНИЕ · " else "★ ASCENDED · ") else ("LV." .. tostring(it.NextLv or 1) .. " · ")
			UITheme.makeLabel(row, prefix .. (if lang == "RU" then it.TitleRU else it.TitleEN), UDim2.new(1, -78, 0, 22), UDim2.fromOffset(72, 8), icCol, 14, Enum.TextXAlignment.Left, F.Heading).ZIndex = 80
			UITheme.makeLabel(row, if lang == "RU" then (it.DescRU or "") else (it.DescEN or ""), UDim2.new(1, -78, 0, 32), UDim2.fromOffset(72, 30), C.TextSecondary, 10, Enum.TextXAlignment.Left, F.Body, true).ZIndex = 80
			table.insert(itemFrames, row)
		end
		local goldLbl = UITheme.makeLabel(win, string.format("+%d %s", payload.bonusGold or 0, if lang == "RU" then "ЗОЛОТА" else "GOLD"), UDim2.new(1, -24, 0, 26), UDim2.new(0, 12, 1, -102), C.GoldBright, 17, Enum.TextXAlignment.Center, F.Mono); goldLbl.Visible = false; goldLbl.ZIndex = 79
		local claimBtn = UITheme.makeButton(win, { text = if lang == "RU" then "[ Забрать ]" else "[ Claim ]", size = UDim2.fromOffset(210, 40), pos = UDim2.new(0.5, -105, 1, -56), accent = C.GoldBright, bgColor = C.Gold, hoverBg = C.GoldBright, textColor = C.TextDark, borderColor = C.GoldBright, textSize = 14, font = F.Heading, onClick = function() sfx(); closeSelf(false); cb.OnClaimCoffer() end }); claimBtn.Visible = false; claimBtn.ZIndex = 82
		local skipHint = UITheme.makeLabel(win, if lang == "RU" then "Кликните, чтобы пропустить анимацию..." else "Click anywhere to skip reveal...", UDim2.new(1, -24, 0, 18), UDim2.new(0, 12, 1, -28), C.TextMuted, 10, Enum.TextXAlignment.Center, F.Mono); skipHint.ZIndex = 79
		local revealed = false
		local function revealAll()
			if revealed then return end; revealed = true; barFill.Size = UDim2.fromScale(1, 1)
			for _, f in ipairs(itemFrames) do f.Visible = true end; goldLbl.Visible = true; claimBtn.Visible = true; skipHint.Visible = false
		end
		local skipClick = Instance.new("TextButton"); skipClick.Size = UDim2.fromScale(1, 1); skipClick.BackgroundTransparency = 1; skipClick.Text = ""; skipClick.ZIndex = 81; skipClick.Parent = win
		skipClick.MouseButton1Click:Connect(function() skipClick:Destroy(); revealAll() end)
		TweenService:Create(barFill, TweenInfo.new(1.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(1, 1) }):Play()
		task.spawn(function()
			local stepDelay = 1.4 / math.max(1, #itemFrames)
			for _, f in ipairs(itemFrames) do task.wait(stepDelay); if cofferToken ~= myTok or revealed then return end; f.Visible = true end
			task.wait(0.4); if cofferToken ~= myTok or revealed then return end
			if skipClick.Parent then skipClick:Destroy() end; revealAll()
		end)
		overlay.Visible = true
	end

	return { Overlay = overlay, ShowVows = showVows, ShowMerchant = showMerchant, ShowAltar = showAltar, ShowCoffer = showCoffer, Close = function() closeSelf(true) end, IsOpen = function(): boolean return overlay.Visible end }
end

return WorldPOIModalsUI