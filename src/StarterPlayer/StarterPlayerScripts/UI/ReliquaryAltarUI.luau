--!strict
-- ReliquaryAltarUI.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")

local UITheme = require(Shared:WaitForChild("UITheme"))
local IconRegistry = require(Shared:WaitForChild("IconRegistry"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local ReliquaryConfig = require(Config:WaitForChild("ReliquaryConfig"))
local SkinRegistry = require(Config:WaitForChild("SkinRegistry"))
local ItemRegistry = require(Config:WaitForChild("ItemRegistry"))

local ReliquaryAltarUI = {}
export type AltarCallbacks = { OnOpenReliquary: (reliquaryId: string, count: number, useKey: boolean, fastOpen: boolean) -> (), OnCraftSkin: (skinId: string) -> (), OnEquipSkin: (heroId: string, skinId: string) -> (), OnClickSfx: (() -> ())? }

local fastOpenState = false
local subTabState: "Reliquaries" | "Workshop" = "Reliquaries"
local requestPending = false
local requestLockToken = 0
local CLIENT_FAILSAFE_TIMEOUT_SEC = 8.0

function ReliquaryAltarUI.GetFastOpen(): boolean return fastOpenState end
function ReliquaryAltarUI.SetFastOpen(val: boolean) fastOpenState = (val == true) end
function ReliquaryAltarUI.IsRequestPending(): boolean return requestPending end
function ReliquaryAltarUI.GetFailSafeTimeoutSec(): number return CLIENT_FAILSAFE_TIMEOUT_SEC end

function ReliquaryAltarUI.LockRequest(onTimeout: (() -> ())?): boolean
	if requestPending then
		return false
	end
	requestPending = true
	requestLockToken += 1
	local myTok = requestLockToken
	task.delay(CLIENT_FAILSAFE_TIMEOUT_SEC, function()
		if requestPending and requestLockToken == myTok then
			requestPending = false
			if onTimeout then
				onTimeout()
			end
		end
	end)
	return true
end

function ReliquaryAltarUI.UnlockRequest()
	requestPending = false
	requestLockToken += 1
end

function ReliquaryAltarUI.ShowOddsModal(parentGui: Instance, relDef: ReliquaryConfig.ReliquaryDef, pity: any, lang: string)
	local C, F = UITheme.Colors, UITheme.Fonts
	local existing = parentGui:FindFirstChild("ReliquaryOddsOverlay"); if existing then existing:Destroy() end
	local ov = Instance.new("Frame"); ov.Name = "ReliquaryOddsOverlay"; ov.Size = UDim2.fromScale(1, 1); ov.BackgroundColor3 = Color3.fromRGB(4, 5, 9); ov.BackgroundTransparency = 0.25; ov.BorderSizePixel = 0; ov.Active = true; ov.ZIndex = 95; ov.Parent = parentGui
	local win = Instance.new("Frame"); win.Size = UDim2.fromOffset(520, 420); win.AnchorPoint = Vector2.new(0.5, 0.5); win.Position = UDim2.fromScale(0.5, 0.5); win.BackgroundColor3 = C.GlassDark; win.BorderSizePixel = 0; win.ZIndex = 96; win.Parent = ov
	UITheme.applyCorner(win, 5); UITheme.applyBorder(win, Color3.fromHex(relDef.ColorHex), 1.4, 0); UITheme.applyStoneGradient(win); UITheme.addGothicFiligree(win, Color3.fromHex(relDef.ColorHex), true, true)
	local oddsScale = Instance.new("UIScale"); local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720); oddsScale.Scale = math.clamp(math.min((vp.X - 24) / 540, (vp.Y - 24) / 440, 1.0), 0.55, 1.0); oddsScale.Parent = win
	UITheme.makeLabel(win, (if lang == "RU" then "ШАНСЫ И ГАРАНТ · " else "ODDS & PITY · ") .. (if lang == "RU" then relDef.TitleRU else relDef.TitleEN), UDim2.new(1, -60, 0, 26), UDim2.fromOffset(18, 14), C.Gold, 15, Enum.TextXAlignment.Left, F.Heading).ZIndex = 97
	local closeB, _, closeLbl = UITheme.makeButton(win, { text = "X", size = UDim2.fromOffset(30, 28), pos = UDim2.new(1, -42, 0, 12), accent = C.Gold, textColor = C.TextPrimary, textSize = 12, onClick = function() ov:Destroy() end })
	closeB.ZIndex = 98; closeLbl.ZIndex = 99
	UITheme.makeLabel(win, if lang == "RU" then "Строго косметические облики (0% влияния на характеристики в бою)." else "Strictly cosmetic skins (0% combat stats or gameplay advantage).", UDim2.new(1, -36, 0, 18), UDim2.fromOffset(18, 44), C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Body).ZIndex = 97
	local y = 74
	for _, o in ipairs(relDef.Odds) do
		if o.Weight > 0 then
			local m = ItemRegistry.GetRarityMeta(o.Rarity)
			local row = Instance.new("Frame"); row.Size = UDim2.new(1, -36, 0, 30); row.Position = UDim2.fromOffset(18, y); row.BackgroundColor3 = Color3.fromRGB(16, 19, 28); row.BorderSizePixel = 0; row.ZIndex = 97; row.Parent = win
			UITheme.applyCorner(row, 3); UITheme.applyBorder(row, m.Color3, 1, 0)
			UITheme.makeLabel(row, if lang == "RU" then m.LabelRU else m.LabelEN, UDim2.fromOffset(220, 28), UDim2.fromOffset(12, 1), m.Color3, 12, Enum.TextXAlignment.Left, F.Heading).ZIndex = 98
			UITheme.makeLabel(row, string.format("%.1f%%", o.Weight), UDim2.fromOffset(100, 28), UDim2.new(1, -112, 0, 1), C.TextPrimary, 12, Enum.TextXAlignment.Right, F.Mono).ZIndex = 98
			y += 36
		end
	end
	y += 10
	UITheme.makeLabel(win, if lang == "RU" then "СИСТЕМА ГАРАНТА (PITY):" else "PITY GUARANTEES:", UDim2.new(1, -36, 0, 20), UDim2.fromOffset(18, y), C.Gold, 12, Enum.TextXAlignment.Left, F.Mono).ZIndex = 97
	y += 24
	for _, rule in ipairs(relDef.PityRules) do
		local cur = (pity and tonumber(pity[rule.CounterField])) or 0
		UITheme.makeLabel(win, if lang == "RU" then string.format("• Гарант %s на %d-м открытии (сейчас: %d / %d)", rule.LabelRU, rule.MaxCount, cur, rule.MaxCount) else string.format("• Guaranteed %s on pull #%d (current: %d / %d)", rule.LabelEN, rule.MaxCount, cur, rule.MaxCount), UDim2.new(1, -36, 0, 22), UDim2.fromOffset(18, y), C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Body).ZIndex = 97
		y += 24
	end
	UITheme.makeLabel(win, if lang == "RU" then "Дубликаты автоматически превращаются в Пыль Реликвий (15 / 45 / 120 / 320 / 650) для прямого крафта любого облика в Мастерской." else "Duplicates automatically convert into Relic Dust (15 / 45 / 120 / 320 / 650) to directly craft any skin in the Workshop.", UDim2.new(1, -36, 0, 38), UDim2.new(0, 18, 1, -48), C.TextMuted, 10, Enum.TextXAlignment.Left, F.Body, true).ZIndex = 97
end

function ReliquaryAltarUI.RenderInto(scrollParent: ScrollingFrame, rootGui: Instance, profile: any, lang: string, cb: AltarCallbacks, onRerender: () -> ())
	local C, F = UITheme.Colors, UITheme.Fonts
	local function sfx() if cb.OnClickSfx then cb.OnClickSfx() end end
	local gold = math.floor(tonumber(profile.Gold or profile.gold) or 0)
	local crystals = math.floor(tonumber(profile.Crystals or profile.crystals) or 0)
	local dust = math.floor(tonumber(profile.RelicDust or profile.relicDust) or 0)
	local keys = profile.Keys or { AshUrn = 0, Eclipse = 0 }
	local ashKeys, eclKeys = math.floor(tonumber(keys.AshUrn) or 0), math.floor(tonumber(keys.Eclipse) or 0)
	local pity = profile.PityCounters or {}
	local restricted = (profile.PolicyRestricted == true or profile.policyRestricted == true)

	local wrap = Instance.new("Frame"); wrap.Size = UDim2.new(1, -16, 0, 0); wrap.AutomaticSize = Enum.AutomaticSize.Y; wrap.BackgroundTransparency = 1; wrap.Parent = scrollParent
	local wl = Instance.new("UIListLayout"); wl.Padding = UDim.new(0, 12); wl.Parent = wrap

	local hdrBox = Instance.new("Frame"); hdrBox.Size = UDim2.new(1, 0, 0, 102); hdrBox.BackgroundColor3 = C.HeaderBar; hdrBox.BorderSizePixel = 0; hdrBox.Parent = wrap
	UITheme.applyCorner(hdrBox, 5); UITheme.applyBorder(hdrBox, C.BorderGold, 1.2, 0.1); UITheme.applyStoneGradient(hdrBox); UITheme.addGothicFiligree(hdrBox, C.BorderGold, true, true)
	UITheme.makeLabel(hdrBox, if lang == "RU" then "АЛТАРЬ РЕЛИКВАРИЕВ" else "RELIQUARY ALTAR", UDim2.fromOffset(360, 24), UDim2.fromOffset(14, 8), C.Gold, 17, Enum.TextXAlignment.Left, F.Display)
	UITheme.makeLabel(hdrBox, if lang == "RU" then "Строго косметические облики Стражей · 0% влияния на боевые статы" else "Strictly cosmetic Warden skins · 0% combat stats", UDim2.fromOffset(480, 16), UDim2.fromOffset(14, 32), C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Body)
	UITheme.makeLabel(hdrBox, string.format("%s: %d   ·   %s: %d   ·   %s: %d", if lang == "RU" then "Пыль Реликвий" else "Relic Dust", dust, if lang == "RU" then "Ключи Урны" else "Ash Keys", ashKeys, if lang == "RU" then "Ключи Затмения" else "Eclipse Keys", eclKeys), UDim2.new(1, -28, 0, 18), UDim2.fromOffset(14, 52), C.GoldBright, 11, Enum.TextXAlignment.Left, F.Mono)

	-- Urn Ash Charge progress bar (0..100 -> +1 Free Ash Urn Key)
	local urnCharge = math.clamp(math.floor(tonumber(profile.UrnCharge or profile.urnCharge) or 0), 0, 99)
	UITheme.makeLabel(hdrBox, string.format("%s: %d / 100", if lang == "RU" then "Пепел Урны (до бесплатного ключа)" else "Urn Ash (next free Key)", urnCharge), UDim2.fromOffset(290, 16), UDim2.fromOffset(14, 76), C.Amber, 10, Enum.TextXAlignment.Left, F.Mono)
	local uTrack = Instance.new("Frame"); uTrack.Size = UDim2.new(1, -322, 0, 10); uTrack.Position = UDim2.fromOffset(308, 79); uTrack.BackgroundColor3 = Color3.fromRGB(22, 24, 34); uTrack.BorderSizePixel = 0; uTrack.ClipsDescendants = true; uTrack.Parent = hdrBox
	UITheme.applyCorner(uTrack, 5); UITheme.applyBorder(uTrack, C.BorderSubtle, 1, 0.2)
	local uFill = Instance.new("Frame"); uFill.Size = UDim2.fromScale(math.clamp(urnCharge / 100, 0, 1), 1); uFill.BackgroundColor3 = C.Gold; uFill.BorderSizePixel = 0; uFill.Parent = uTrack
	UITheme.applyCorner(uFill, 5)
	UITheme.decorateProgressBar(uTrack, uFill, Color3.fromRGB(255, 240, 192), Color3.fromRGB(152, 108, 42), C.BorderGold)

	UITheme.makeButton(hdrBox, { text = if lang == "RU" then "Реликварии" else "Reliquaries", size = UDim2.fromOffset(112, 28), pos = UDim2.new(1, -424, 0, 10), accent = if subTabState == "Reliquaries" then C.Gold else C.Border, bgColor = if subTabState == "Reliquaries" then Color3.fromRGB(40, 32, 18) else C.Surface, textColor = if subTabState == "Reliquaries" then C.GoldBright else C.TextSecondary, textSize = 11, onClick = function() sfx(); subTabState = "Reliquaries"; onRerender() end })
	UITheme.makeButton(hdrBox, { text = if lang == "RU" then "Мастерская" else "Workshop", size = UDim2.fromOffset(112, 28), pos = UDim2.new(1, -304, 0, 10), accent = if subTabState == "Workshop" then C.Violet else C.Border, bgColor = if subTabState == "Workshop" then Color3.fromRGB(32, 20, 44) else C.Surface, textColor = if subTabState == "Workshop" then C.White else C.TextSecondary, textSize = 11, onClick = function() sfx(); subTabState = "Workshop"; onRerender() end })
	UITheme.makeButton(hdrBox, { text = (if fastOpenState then "☑ " else "☐ ") .. (if lang == "RU" then "Быстрое открытие" else "Fast Open"), size = UDim2.fromOffset(172, 28), pos = UDim2.new(1, -184, 0, 10), accent = if fastOpenState then C.Teal else C.Border, textColor = if fastOpenState then C.Teal else C.TextSecondary, textSize = 10, onClick = function() sfx(); fastOpenState = not fastOpenState; onRerender() end })

	if restricted then
		local notice = Instance.new("Frame"); notice.Size = UDim2.new(1, 0, 0, 42); notice.BackgroundColor3 = Color3.fromRGB(34, 22, 12); notice.BorderSizePixel = 0; notice.Parent = wrap
		UITheme.applyCorner(notice, 4); UITheme.applyBorder(notice, C.Amber, 1, 0)
		UITheme.makeLabel(notice, if lang == "RU" then "Случайные платные реликварии ограничены политикой вашего региона. Бесплатная Урна Пепла и прямая Мастерская Обликов доступны полностью." else "Paid random Reliquaries are restricted in your region. Free Ash Urns and direct Skin Workshop crafting remain fully available.", UDim2.new(1, -20, 1, -8), UDim2.fromOffset(10, 4), C.Gold, 11, Enum.TextXAlignment.Left, F.Body, true)
	end

	if subTabState == "Reliquaries" then
		for _, rId in ipairs(ReliquaryConfig.Order) do
			local def = ReliquaryConfig.Reliquaries[rId]
			if restricted and def.IsPaidRandom and not def.KeyField then continue end
			local col = Color3.fromHex(def.ColorHex)
			local card = Instance.new("Frame"); card.Size = UDim2.new(1, 0, 0, 142); card.BackgroundColor3 = C.Surface; card.BorderSizePixel = 0; card.Parent = wrap
			UITheme.applyCorner(card, 5); UITheme.applyBorder(card, col, 1.3, 0); UITheme.applyStoneGradient(card); UITheme.addGothicFiligree(card, col, true, true)
			local niche = Instance.new("Frame"); niche.Size = UDim2.fromOffset(72, 72); niche.Position = UDim2.fromOffset(14, 18); niche.BackgroundColor3 = Color3.fromRGB(8, 10, 16); niche.BorderSizePixel = 0; niche.Parent = card; UITheme.applyCorner(niche, 18); UITheme.applyBorder(niche, col, 1.2, 0)
			local ic = Instance.new("ImageLabel"); ic.Size = UDim2.fromOffset(48, 48); ic.AnchorPoint = Vector2.new(0.5, 0.5); ic.Position = UDim2.fromScale(0.5, 0.5); ic.BackgroundTransparency = 1; ic.Parent = niche
			IconRegistry.ApplyIcon(ic, def.IconKey, col, 44)
			UITheme.makeLabel(card, if lang == "RU" then def.TitleRU else def.TitleEN, UDim2.fromOffset(420, 22), UDim2.fromOffset(100, 12), col, 16, Enum.TextXAlignment.Left, F.Heading)
			UITheme.makeLabel(card, if lang == "RU" then def.SubtitleRU else def.SubtitleEN, UDim2.new(1, -290, 0, 32), UDim2.fromOffset(100, 34), C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Body, true)
			local pityParts = {}
			for _, rule in ipairs(def.PityRules) do table.insert(pityParts, string.format("%s: %d/%d", if lang == "RU" then rule.LabelRU else rule.LabelEN, tonumber(pity[rule.CounterField]) or 0, rule.MaxCount)) end
			UITheme.makeLabel(card, (if lang == "RU" then "Гарант — " else "Pity — ") .. table.concat(pityParts, "  ·  "), UDim2.new(1, -120, 0, 16), UDim2.fromOffset(100, 70), C.Gold, 10, Enum.TextXAlignment.Left, F.Mono)
			UITheme.makeButton(card, { text = if lang == "RU" then "? Шансы и гарант" else "? Odds & Pity", size = UDim2.fromOffset(152, 26), pos = UDim2.new(1, -166, 0, 12), accent = C.Border, textColor = C.TextSecondary, textSize = 10, onClick = function() sfx(); ReliquaryAltarUI.ShowOddsModal(rootGui, def, pity, lang) end })
			local btnX = 100
			if not (restricted and def.IsPaidRandom) then
				local curBal, sym = if def.Currency == "Gold" then gold else crystals, if def.Currency == "Gold" then " G" else " ❖"
				local ok1, ok5 = curBal >= def.Price1, curBal >= def.Price5
				UITheme.makeButton(card, { text = string.format("%s ×1 (%d%s)", if lang == "RU" then "Открыть" else "Open", def.Price1, sym), size = UDim2.fromOffset(196, 34), pos = UDim2.fromOffset(btnX, 96), accent = if ok1 then col else C.BorderSubtle, bgColor = if ok1 then Color3.fromRGB(32, 28, 18) else C.Surface, textColor = if ok1 then C.TextPrimary else C.TextMuted, textSize = 11, font = F.Mono, onClick = function() if ok1 then sfx(); cb.OnOpenReliquary(def.Id, 1, false, fastOpenState) end end })
				btnX += 206
				UITheme.makeButton(card, { text = string.format("%s ×5 (%d%s · -10%%)", if lang == "RU" then "Открыть" else "Open", def.Price5, sym), size = UDim2.fromOffset(224, 34), pos = UDim2.fromOffset(btnX, 96), accent = if ok5 then C.Gold else C.BorderSubtle, bgColor = if ok5 then Color3.fromRGB(40, 32, 16) else C.Surface, textColor = if ok5 then C.GoldBright else C.TextMuted, textSize = 11, font = F.Mono, onClick = function() if ok5 then sfx(); cb.OnOpenReliquary(def.Id, 5, false, fastOpenState) end end })
				btnX += 234
			end
			if def.KeyField then
				local haveK = if def.KeyField == "AshUrn" then ashKeys else eclKeys
				local okK = haveK >= 1
				UITheme.makeButton(card, { text = string.format("%s (%d)", if lang == "RU" then "Ключ ×1" else "Key ×1", haveK), size = UDim2.fromOffset(146, 34), pos = UDim2.fromOffset(btnX, 96), accent = if okK then C.Teal else C.BorderSubtle, bgColor = if okK then Color3.fromRGB(16, 34, 30) else C.Surface, textColor = if okK then C.Teal else C.TextMuted, textSize = 11, font = F.Mono, onClick = function() if okK then sfx(); cb.OnOpenReliquary(def.Id, 1, true, fastOpenState) end end })
			end
		end
	else
		local unlocked, equipped = profile.UnlockedSkins or {}, profile.EquippedSkins or {}
		local gridHolder = Instance.new("Frame"); gridHolder.Size = UDim2.new(1, 0, 0, 0); gridHolder.AutomaticSize = Enum.AutomaticSize.Y; gridHolder.BackgroundTransparency = 1; gridHolder.Parent = wrap
		local gl = Instance.new("UIGridLayout"); gl.CellSize = UDim2.fromOffset(286, 118); gl.CellPadding = UDim2.fromOffset(10, 10); gl.SortOrder = Enum.SortOrder.LayoutOrder; gl.Parent = gridHolder
		for idx, skId in ipairs(SkinRegistry.Order) do
			local sk = SkinRegistry.Skins[skId]; local rMeta = ItemRegistry.GetRarityMeta(sk.Rarity)
			local isOwned, isEq = unlocked[sk.Id] == true, equipped[sk.HeroId] == sk.Id
			local hCfg = GameConfig.Heroes[sk.HeroId]; local hName = if hCfg then (if lang == "RU" then hCfg.titleRU else hCfg.titleEN) else sk.HeroId
			local card = Instance.new("Frame"); card.LayoutOrder = idx; card.BackgroundColor3 = C.Surface; card.BorderSizePixel = 0; card.Parent = gridHolder
			UITheme.applyCorner(card, 4); UITheme.applyBorder(card, if isEq then C.GoldBright else rMeta.Color3, if isEq then 1.8 else 1.1, 0); UITheme.applyStoneGradient(card); UITheme.addGothicFiligree(card, if isEq then C.GoldBright else rMeta.Color3, isEq, false)
			local sw = Instance.new("Frame"); sw.Size = UDim2.fromOffset(36, 48); sw.Position = UDim2.fromOffset(10, 12); sw.BackgroundColor3 = Color3.fromHex(sk.AccentHex); sw.BorderSizePixel = 0; sw.Parent = card; UITheme.applyCorner(sw, 6)
			UITheme.makeLabel(card, if lang == "RU" then sk.TitleRU else sk.TitleEN, UDim2.new(1, -64, 0, 18), UDim2.fromOffset(56, 8), C.TextPrimary, 13, Enum.TextXAlignment.Left, F.Heading)
			UITheme.makeLabel(card, string.format("%s · %s", hName, if lang == "RU" then rMeta.LabelRU else rMeta.LabelEN), UDim2.new(1, -64, 0, 14), UDim2.fromOffset(56, 26), rMeta.Color3, 9, Enum.TextXAlignment.Left, F.Mono)
			UITheme.makeLabel(card, if lang == "RU" then sk.LoreRU else sk.LoreEN, UDim2.new(1, -64, 0, 28), UDim2.fromOffset(56, 42), C.TextSecondary, 10, Enum.TextXAlignment.Left, F.Body, true)
			if isEq then UITheme.makeButton(card, { text = if lang == "RU" then "✓ НАДЕТО" else "✓ EQUIPPED", size = UDim2.new(1, -20, 0, 26), pos = UDim2.new(0, 10, 1, -34), accent = C.Gold, bgColor = Color3.fromRGB(36, 30, 16), textColor = C.GoldBright, textSize = 10, font = F.Mono, onClick = function() sfx(); cb.OnEquipSkin(sk.HeroId, "default") end })
			elseif isOwned then UITheme.makeButton(card, { text = if lang == "RU" then "Экипировать" else "Equip", size = UDim2.new(1, -20, 0, 26), pos = UDim2.new(0, 10, 1, -34), accent = C.Teal, textColor = C.Teal, textSize = 11, onClick = function() sfx(); cb.OnEquipSkin(sk.HeroId, sk.Id) end })
			else local canCraft = dust >= sk.CraftDustCost; UITheme.makeButton(card, { text = string.format("%s (%d %s)", if lang == "RU" then "Скрафтить" else "Craft", sk.CraftDustCost, if lang == "RU" then "Пыли" else "Dust"), size = UDim2.new(1, -20, 0, 26), pos = UDim2.new(0, 10, 1, -34), accent = if canCraft then C.Violet else C.BorderSubtle, textColor = if canCraft then C.White else C.TextMuted, textSize = 10, font = F.Mono, onClick = function() if canCraft then sfx(); cb.OnCraftSkin(sk.Id) end end }) end
		end
	end
end

return ReliquaryAltarUI