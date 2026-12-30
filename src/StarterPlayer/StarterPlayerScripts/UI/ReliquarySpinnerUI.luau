--!strict
-- ReliquarySpinnerUI.luau
-- Stage 6 Cinematic Overhaul:
--   * 3-Phase Single Pull Ritual (x1) at locked 60 FPS (RenderStepped + TweenService):
--       Phase 1 (0.45s): Gothic Seal Opening (inhale 1.0 -> 1.08, light cracks, shatter burst)
--       Phase 2 (4.60s): 45-Card Strip inside CanvasGroup with soft edge-fade UIGradient, WIN_INDEX=38
--                        (+-34% jitter), Dynamic Center Depth Scaling (Scale = 1 + 0.14 * focus),
--                        QuadIn (0..0.25s, 6%) -> QuinticOut (0.25..4.60s, 94%) + micro-settle,
--                        rarity-pitched card-crossing ticks (0.95..1.18) & golden dagger Mythic+ flash!
--       Phase 3 (Reveal): Rarity-tiered climax (Common/Rare flash, Epic shockwave, Mythic/Ascended 0.25s
--                         silence -> Gothic Bell toll -> Light Pillar -> Live 3D HeroModel3D Pedestal!),
--                         Duplicate Dust Dissolution (0.6s hold -> 10 Bezier sparks -> Dust Counter tick-up!),
--                         [ Экипировать сейчас ], [ Открыть ещё ], [ Закрыть ] + live Pity readout.
--   * Interactive x5 Mode: 5 Gothic Seals arranged in a semicircle arc; Epic/Mythic/Ascended seals
--     telegraph with pulsing rarity glow & cracks before cracking; click individually or [ Вскрыть все ]
--     (1.1s cascade climaxing on rarest reward!). Fast Open skips Phases 1-2 cleanly.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local UITheme = require(Shared:WaitForChild("UITheme"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local EntitySpriteRegistry = require(Shared:WaitForChild("EntitySpriteRegistry"))
local ReliquaryConfig = require(Config:WaitForChild("ReliquaryConfig"))
local SkinRegistry = require(Config:WaitForChild("SkinRegistry"))
local ItemRegistry = require(Config:WaitForChild("ItemRegistry"))

local HeroModel3D = require(script.Parent.Parent:WaitForChild("Render"):WaitForChild("HeroModel3D"))

local ReliquarySpinnerUI = {}

export type SpinnerCallbacks = {
	OnEquipSkin: (heroId: string, skinId: string) -> (),
	OnOpenAgain: ((reliquaryId: string, count: number, useKey: boolean, fastOpen: boolean) -> ())?,
	OnTickSfx: ((pitch: number) -> ())?,
	OnSealCrackSfx: (() -> ())?,
	OnBellTollSfx: (() -> ())?,
	OnDustTickSfx: ((pitch: number) -> ())?,
	OnRevealSfx: ((rarity: string) -> ())?,
	OnClickSfx: (() -> ())?,
	MountPortrait: ((heroId: string, holder: Frame, accent: Color3, skinId: string?) -> (() -> ())?)?,
}

export type SpinnerHandle = {
	Overlay: Frame,
	Play: (resultPayload: any, lang: string, fastOpen: boolean) -> (),
	IsOpen: () -> boolean,
	Close: () -> (),
}

local CARD_W = 148
local CARD_GAP = 12
local STEP_W = CARD_W + CARD_GAP

local RARITY_RANK: { [string]: number } = { Common = 1, Rare = 2, Epic = 3, Mythic = 4, Ascended = 5 }
local RARITY_TICK_PITCH: { [string]: number } = {
	Common = 0.95,
	Rare = 1.00,
	Epic = 1.06,
	Mythic = 1.14,
	Ascended = 1.18,
}

local function easeInQuad(t: number): number
	return t * t
end

local function easeOutQuint(t: number): number
	local inv = 1 - t
	return 1 - inv * inv * inv * inv * inv
end

local function easeOutCubic(t: number): number
	local inv = 1 - t
	return 1 - inv * inv * inv
end

local function makePedestalPart(parent: Instance, name: string, size: Vector3, mat: Enum.Material, col: Color3, cf: CFrame, shape: Enum.PartType?, trans: number?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = mat
	p.Color = col
	p.Transparency = trans or 0
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
	return p
end

local function buildPityText(relDef: ReliquaryConfig.ReliquaryDef?, pity: any, lang: string): string
	if not relDef or not relDef.PityRules or #relDef.PityRules == 0 then
		return ""
	end
	local rule = relDef.PityRules[#relDef.PityRules]
	local cur = if pity then math.floor(tonumber(pity[rule.CounterField]) or 0) else 0
	local rem = math.max(0, rule.MaxCount - cur)
	if lang == "RU" then
		return string.format("До гаранта %s: %d / %d (осталось %d)", rule.LabelRU, cur, rule.MaxCount, rem)
	else
		return string.format("%s Pity: %d / %d (%d left)", rule.LabelEN, cur, rule.MaxCount, rem)
	end
end

function ReliquarySpinnerUI.Create(parent: Instance, cb: SpinnerCallbacks): SpinnerHandle
	local C, F = UITheme.Colors, UITheme.Fonts

	local overlay = Instance.new("Frame")
	overlay.Name = "ReliquarySpinnerOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(4, 5, 10)
	overlay.BackgroundTransparency = 0.14
	overlay.BorderSizePixel = 0
	overlay.Visible = false
	overlay.Active = true
	overlay.ZIndex = 92
	overlay.Parent = parent

	local win = Instance.new("Frame")
	win.Name = "SpinnerWindow"
	win.Size = UDim2.fromOffset(940, 520)
	win.AnchorPoint = Vector2.new(0.5, 0.5)
	win.Position = UDim2.fromScale(0.5, 0.5)
	win.BackgroundColor3 = Color3.fromRGB(10, 13, 21)
	win.BorderSizePixel = 0
	win.ClipsDescendants = false
	win.ZIndex = 93
	win.Parent = overlay
	UITheme.applyCorner(win, 7)
	local winStroke = UITheme.applyBorder(win, C.Gold, 1.5, 0)

	local scale = Instance.new("UIScale")
	scale.Parent = win

	local animConn: RBXScriptConnection? = nil
	local pedestalConn: RBXScriptConnection? = nil
	local sealPulseConn: RBXScriptConnection? = nil
	local previewActor: HeroModel3D.Hero3DActor? = nil
	local playToken = 0

	local function stopAllLoops()
		if animConn then animConn:Disconnect(); animConn = nil end
		if pedestalConn then pedestalConn:Disconnect(); pedestalConn = nil end
		if sealPulseConn then sealPulseConn:Disconnect(); sealPulseConn = nil end
		if previewActor then
			HeroModel3D.destroy(previewActor)
			previewActor = nil
		end
	end

	local function clearWin()
		for _, ch in ipairs(win:GetChildren()) do
			if not ch:IsA("UICorner") and not ch:IsA("UIStroke") and not ch:IsA("UIScale") then
				ch:Destroy()
			end
		end
	end

	local function fitWindow(w: number, h: number)
		win.Size = UDim2.fromOffset(w, h)
		local vp = if workspace.CurrentCamera then workspace.CurrentCamera.ViewportSize else Vector2.new(1280, 720)
		scale.Scale = math.clamp(math.min((vp.X - 20) / (w + 20), (vp.Y - 20) / (h + 20), 1.0), 0.42, 1.0)
	end

	local function closeSelf()
		playToken += 1
		stopAllLoops()
		overlay.Visible = false
	end

	local function clickSfx()
		if cb.OnClickSfx then cb.OnClickSfx() end
	end

	-- Fast zero-stutter silhouette card using real Stage 5 SkinVisual data (no 300-frame pixel lag on 45-card strip!)
	local function buildSilhouetteCard(parentFrame: Instance, cardData: any, w: number, h: number, lang: string, zBase: number): (Frame, UIScale, UIStroke, Frame)
		local sk = SkinRegistry.Get(cardData.skinId)
		local rMeta = ItemRegistry.GetRarityMeta(cardData.rarity or (if sk then sk.Rarity else "Common"))
		local rCol = rMeta.Color3
		local accCol = Color3.fromHex(cardData.accentHex or rMeta.ColorHex)
		local vis = if sk then sk.Visual else nil
		local cloakCol = if vis then vis.Palette.CloakMid else accCol
		local coreCol = if vis then vis.Palette.EmissiveCore else Color3.new(1, 1, 1)
		local heroCfg = GameConfig.Heroes[cardData.heroId]
		local heroName = if heroCfg then (if lang == "RU" then heroCfg.titleRU else heroCfg.titleEN) else tostring(cardData.heroId or "")

		local f = Instance.new("Frame")
		f.Size = UDim2.fromOffset(w, h)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.BackgroundColor3 = Color3.fromRGB(14, 18, 28)
		f.BorderSizePixel = 0
		f.ZIndex = zBase
		f.Parent = parentFrame
		UITheme.applyCorner(f, 5)
		local stroke = UITheme.applyBorder(f, rCol, 1.3, 0.15)
		local cardScale = Instance.new("UIScale")
		cardScale.Scale = 1.0
		cardScale.Parent = f

		-- Luminous rarity bar at top + subtle bottom gradient
		local bar = Instance.new("Frame")
		bar.Size = UDim2.new(1, 0, 0, 5)
		bar.BackgroundColor3 = rCol
		bar.BorderSizePixel = 0
		bar.ZIndex = zBase + 1
		bar.Parent = f

		local emblem = Instance.new("Frame")
		emblem.Size = UDim2.fromOffset(68, 72)
		emblem.AnchorPoint = Vector2.new(0.5, 0)
		emblem.Position = UDim2.new(0.5, 0, 0, 16)
		emblem.BackgroundColor3 = Color3.fromRGB(8, 11, 18)
		emblem.BorderSizePixel = 0
		emblem.ZIndex = zBase + 1
		emblem.Parent = f
		UITheme.applyCorner(emblem, 18)
		UITheme.applyBorder(emblem, accCol, 1.3, 0.1)

		-- Back accessory glyph (Halo/Wings/Tomes/Eclipse Ring) for Mythic/Ascended readability!
		local backGlyph = if vis and vis.SilhouettePreset.BackAccessory ~= "None" then
			(if vis.SilhouettePreset.BackAccessory == "ShadowWings" or vis.SilhouettePreset.BackAccessory == "CinderSpikes" then "╲ ╱"
			elseif vis.SilhouettePreset.BackAccessory == "EclipseRing" or vis.SilhouettePreset.BackAccessory == "SunHalo" or vis.SilhouettePreset.BackAccessory == "IronHalo" then "◎"
			elseif vis.SilhouettePreset.BackAccessory == "BloodCrown" then "♛"
			else "✦")
			else nil
		if backGlyph then
			UITheme.makeLabel(emblem, backGlyph, UDim2.fromOffset(62, 34), UDim2.fromOffset(3, 6), coreCol, 22, Enum.TextXAlignment.Center, F.Mono).ZIndex = zBase + 2
		end

		local cloakSwatch = Instance.new("Frame")
		cloakSwatch.Size = UDim2.fromOffset(28, 36)
		cloakSwatch.AnchorPoint = Vector2.new(0.5, 0.5)
		cloakSwatch.Position = UDim2.fromScale(0.5, 0.62)
		cloakSwatch.BackgroundColor3 = cloakCol
		cloakSwatch.BorderSizePixel = 0
		cloakSwatch.ZIndex = zBase + 3
		cloakSwatch.Parent = emblem
		UITheme.applyCorner(cloakSwatch, 8)
		UITheme.applyBorder(cloakSwatch, accCol, 1.1, 0.1)

		local headSwatch = Instance.new("Frame")
		headSwatch.Size = UDim2.fromOffset(16, 16)
		headSwatch.AnchorPoint = Vector2.new(0.5, 0.5)
		headSwatch.Position = UDim2.fromScale(0.5, 0.30)
		headSwatch.BackgroundColor3 = Color3.fromRGB(238, 244, 252)
		headSwatch.BorderSizePixel = 0
		headSwatch.ZIndex = zBase + 4
		headSwatch.Parent = emblem
		UITheme.applyCorner(headSwatch, 8)

		-- Headgear crown/veil/horns crest
		local hgGlyph = if vis and vis.SilhouettePreset.Headgear ~= "None" then
			(if vis.SilhouettePreset.Headgear == "CrownSpikes" then "^^^"
			elseif vis.SilhouettePreset.Headgear == "Horns" then "\\ /"
			elseif vis.SilhouettePreset.Headgear == "HaloEclipse" then "═◈═"
			elseif vis.SilhouettePreset.Headgear == "Veil" then "☽"
			elseif vis.SilhouettePreset.Headgear == "WideHat" then "═══"
			else "◈")
			else nil
		if hgGlyph then
			UITheme.makeLabel(emblem, hgGlyph, UDim2.fromOffset(48, 16), UDim2.new(0.5, -24, 0, 2), coreCol, 11, Enum.TextXAlignment.Center, F.Mono).ZIndex = zBase + 5
		end

		UITheme.makeLabel(f, if lang == "RU" then rMeta.LabelRU else rMeta.LabelEN, UDim2.new(1, -10, 0, 14), UDim2.fromOffset(5, 94), rCol, 9, Enum.TextXAlignment.Center, F.Mono).ZIndex = zBase + 2
		UITheme.makeLabel(f, if lang == "RU" then (cardData.titleRU or "") else (cardData.titleEN or ""), UDim2.new(1, -10, 0, 34), UDim2.fromOffset(5, 108), C.TextPrimary, 11, Enum.TextXAlignment.Center, F.Heading, true).ZIndex = zBase + 2
		UITheme.makeLabel(f, heroName, UDim2.new(1, -10, 0, 14), UDim2.new(0, 5, 1, -20), C.TextMuted, 9, Enum.TextXAlignment.Center, F.Mono).ZIndex = zBase + 2

		-- Soft focus dimmer overlay (0 transparency when far, 1 when under center pointer!)
		local dim = Instance.new("Frame")
		dim.Name = "FocusDim"
		dim.Size = UDim2.fromScale(1, 1)
		dim.BackgroundColor3 = Color3.fromRGB(4, 6, 12)
		dim.BackgroundTransparency = 1
		dim.BorderSizePixel = 0
		dim.ZIndex = zBase + 8
		dim.Parent = f
		UITheme.applyCorner(dim, 5)

		return f, cardScale, stroke, dim
	end

	-- Burst of 2D sparks radiating from a screen point inside win
	local function spawnSparkFan(originPos: UDim2, col: Color3, count: number, spreadPx: number, dur: number, zBase: number)
		local glyphs = { "✦", "*", "◈", "+", "·" }
		for i = 1, count do
			local ang = (i - 1) * (math.pi * 2 / count) + (math.random() - 0.5) * 0.35
			local dist = spreadPx * (0.55 + math.random() * 0.60)
			local sp = Instance.new("TextLabel")
			sp.AnchorPoint = Vector2.new(0.5, 0.5)
			sp.Position = originPos
			sp.Size = UDim2.fromOffset(22, 22)
			sp.BackgroundTransparency = 1
			sp.Font = Enum.Font.Code
			sp.TextSize = if i % 3 == 0 then 20 else 15
			sp.Text = glyphs[((i - 1) % #glyphs) + 1]
			sp.TextColor3 = if i % 3 == 0 then Color3.new(1, 1, 1) else col
			sp.ZIndex = zBase
			sp.Parent = win
			local endPos = UDim2.new(originPos.X.Scale, originPos.X.Offset + math.cos(ang) * dist, originPos.Y.Scale, originPos.Y.Offset + math.sin(ang) * dist)
			TweenService:Create(sp, TweenInfo.new(dur, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
				Position = endPos,
				TextTransparency = 1,
				Rotation = (math.random() - 0.5) * 220,
			}):Play()
			task.delay(dur + 0.05, function()
				if sp and sp.Parent then sp:Destroy() end
			end)
		end
	end

	-- Expanding Shockwave Ring inside win
	local function spawnShockwave(originPos: UDim2, col: Color3, maxSize: number, dur: number, zBase: number)
		local ring = Instance.new("Frame")
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = originPos
		ring.Size = UDim2.fromOffset(24, 24)
		ring.BackgroundTransparency = 1
		ring.ZIndex = zBase
		ring.Parent = win
		UITheme.applyCorner(ring, 999)
		local st = UITheme.applyBorder(ring, col, 4.0, 0)
		TweenService:Create(ring, TweenInfo.new(dur, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(maxSize, maxSize),
		}):Play()
		TweenService:Create(st, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Transparency = 1,
			Thickness = 1,
		}):Play()
		task.delay(dur + 0.05, function()
			if ring and ring.Parent then ring:Destroy() end
		end)
	end

	-- Arc 10 golden Relic Dust sparks from pedestal into top-right Dust counter + tick counter smoothly!
	local function animateDustDissolve(fromPos: UDim2, toPos: UDim2, dustLbl: TextLabel, startDust: number, endDust: number, lang: string, myTok: number)
		local sparks = 10
		for i = 1, sparks do
			local delayT = (i - 1) * 0.042
			task.delay(delayT, function()
				if playToken ~= myTok or not overlay.Visible then return end
				local sp = Instance.new("TextLabel")
				sp.AnchorPoint = Vector2.new(0.5, 0.5)
				sp.Position = fromPos
				sp.Size = UDim2.fromOffset(20, 20)
				sp.BackgroundTransparency = 1
				sp.Font = Enum.Font.Code
				sp.TextSize = 18
				sp.Text = if i % 2 == 0 then "✦" else "◈"
				sp.TextColor3 = if i % 3 == 0 then Color3.new(1, 1, 1) else C.GoldBright
				sp.ZIndex = 112
				sp.Parent = win
				local dur = 0.56
				local midOffsetX = (math.random() - 0.5) * 140
				local midOffsetY = -90 - math.random() * 70
				local t0 = os.clock()
				local conn: RBXScriptConnection? = nil
				conn = RunService.RenderStepped:Connect(function()
					if playToken ~= myTok or not sp.Parent then
						if conn then conn:Disconnect() end
						if sp.Parent then sp:Destroy() end
						return
					end
					local u = math.clamp((os.clock() - t0) / dur, 0, 1)
					local e = easeOutCubic(u)
					local sx = fromPos.X.Scale * 940 + fromPos.X.Offset
					local sy = fromPos.Y.Scale * 520 + fromPos.Y.Offset
					local tx = toPos.X.Scale * 940 + toPos.X.Offset
					local ty = toPos.Y.Scale * 520 + toPos.Y.Offset
					local cx = (sx + tx) * 0.5 + midOffsetX
					local cy = (sy + ty) * 0.5 + midOffsetY
					local inv = 1 - e
					local px = inv * inv * sx + 2 * inv * e * cx + e * e * tx
					local py = inv * inv * sy + 2 * inv * e * cy + e * e * ty
					sp.Position = UDim2.fromOffset(math.floor(px), math.floor(py))
					sp.TextTransparency = if u > 0.85 then (u - 0.85) / 0.15 else 0
					if u >= 1 then
						if conn then conn:Disconnect() end
						sp:Destroy()
						if cb.OnDustTickSfx then cb.OnDustTickSfx(0.96 + (i / sparks) * 0.24) end
						local curVal = math.floor(startDust + (endDust - startDust) * (i / sparks))
						dustLbl.Text = string.format("%s: %d", if lang == "RU" then "Пыль Реликвий" else "Relic Dust", curVal)
					end
				end)
			end)
		end
	end

	local function play(payload: any, lang: string, fastOpen: boolean)
		playToken += 1
		local myTok = playToken
		stopAllLoops()
		clearWin()

		local results = payload.results or {}
		local count = payload.count or #results
		local relDef = ReliquaryConfig.Get(payload.reliquaryId)
		local relTitle = if relDef then (if lang == "RU" then relDef.TitleRU else relDef.TitleEN) else (if lang == "RU" then "Реликварий" else "Reliquary")
		local relCol = if relDef then Color3.fromHex(relDef.ColorHex) else C.Gold
		local endDust = math.floor(tonumber(payload.relicDust) or 0)
		local totalDustGained = math.floor(tonumber(payload.totalDust) or 0)
		local startDust = math.max(0, endDust - totalDustGained)
		local pityTxt = buildPityText(relDef, payload.pityCounters, lang)

		fitWindow(940, 520)
		winStroke.Color = relCol
		overlay.BackgroundTransparency = 0.82
		overlay.Visible = true
		TweenService:Create(overlay, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 0.14,
		}):Play()

		-- Header & Live Relic Dust Counter (top-right)
		UITheme.makeLabel(win, string.upper(relTitle), UDim2.fromOffset(480, 28), UDim2.fromOffset(22, 14), relCol, 19, Enum.TextXAlignment.Left, F.Display).ZIndex = 95
		local dustBadge = Instance.new("Frame")
		dustBadge.Name = "DustCounterBadge"
		dustBadge.Size = UDim2.fromOffset(230, 28)
		dustBadge.Position = UDim2.new(1, -248, 0, 14)
		dustBadge.BackgroundColor3 = Color3.fromRGB(22, 20, 14)
		dustBadge.BorderSizePixel = 0
		dustBadge.ZIndex = 95
		dustBadge.Parent = win
		UITheme.applyCorner(dustBadge, 5)
		UITheme.applyBorder(dustBadge, C.Gold, 1.1, 0.25)
		local dustLbl = UITheme.makeLabel(dustBadge, string.format("%s: %d", if lang == "RU" then "Пыль Реликвий" else "Relic Dust", startDust), UDim2.fromScale(1, 1), UDim2.new(), C.GoldBright, 11, Enum.TextXAlignment.Center, F.Mono)
		dustLbl.ZIndex = 96

		-- Helper to build "[ Открыть ещё ]" button label & affordability
		local function getOpenAgainInfo(wantCount: number): (boolean, string, boolean)
			if not relDef then return false, "", false end
			local useKey = (payload.useKey == true)
			local keys = payload.keys or { AshUrn = 0, Eclipse = 0 }
			if useKey and relDef.KeyField then
				local haveK = math.floor(tonumber(keys[relDef.KeyField]) or 0)
				if haveK >= wantCount then
					return true, string.format(if lang == "RU" then "Открыть ещё (Ключ: %d)" else "Open Again (Key: %d)", haveK), true
				end
				-- Fall back to currency if out of keys
				useKey = false
			end
			local cost = if wantCount == 5 then relDef.Price5 else relDef.Price1
			local bal = if relDef.Currency == "Gold" then (tonumber(payload.gold) or 0) else (tonumber(payload.crystals) or 0)
			local sym = if relDef.Currency == "Gold" then " G" else " ❖"
			local canAfford = (bal >= cost)
			local lbl = if wantCount == 5
				then string.format(if lang == "RU" then "Открыть ещё ×5 (%d%s)" else "Open ×5 Again (%d%s)", cost, sym)
				else string.format(if lang == "RU" then "Открыть ещё (%d%s)" else "Open Again (%d%s)", cost, sym)
			return canAfford, lbl, false
		end

		-- ====================================================================
		-- MODE x5: INTERACTIVE 5 GOTHIC SEALS IN A SEMICIRCLE ARC!
		-- ====================================================================
		if count >= 5 or not payload.strip then
			local sealStage = Instance.new("Frame")
			sealStage.Name = "FiveSealsStage"
			sealStage.Size = UDim2.new(1, -36, 0, 340)
			sealStage.Position = UDim2.fromOffset(18, 56)
			sealStage.BackgroundTransparency = 1
			sealStage.ZIndex = 95
			sealStage.Parent = win

			local subHint = UITheme.makeLabel(win, if lang == "RU" then "Нажмите на печати по одной или вскройте все разом · Редкие печати выдают себя свечением" else "Click seals individually or reveal all · Epic+ seals glow with inner cracks", UDim2.new(1, -40, 0, 18), UDim2.fromOffset(20, 404), C.TextSecondary, 11, Enum.TextXAlignment.Center, F.Body)
			subHint.ZIndex = 96
			UITheme.makeLabel(win, pityTxt, UDim2.new(1, -40, 0, 16), UDim2.fromOffset(20, 426), C.Gold, 10, Enum.TextXAlignment.Center, F.Mono).ZIndex = 96

			local bottomRow = Instance.new("Frame")
			bottomRow.Size = UDim2.fromOffset(660, 44)
			bottomRow.AnchorPoint = Vector2.new(0.5, 0)
			bottomRow.Position = UDim2.new(0.5, 0, 1, -58)
			bottomRow.BackgroundTransparency = 1
			bottomRow.ZIndex = 97
			bottomRow.Parent = win

			local arcY = { 48, 16, 4, 16, 48 }
			local arcRot = { -7, -3.5, 0, 3.5, 7 }
			local revealedFlags = table.create(#results, false)
			local revealedCount = 0
			local sealPulseTargets: { { stroke: UIStroke, crack: Frame, col: Color3, rate: number } } = {}
			local revealSealAt: (number, boolean) -> ()
			local allDoneShown = false

			local function showAllDoneButtons()
				if allDoneShown or playToken ~= myTok then return end
				allDoneShown = true
				for _, ch in ipairs(bottomRow:GetChildren()) do ch:Destroy() end
				if totalDustGained > 0 then
					subHint.Text = if lang == "RU" then string.format("Дубликаты распылены → +%d Пыли Реликвий", totalDustGained) else string.format("Duplicates dusted → +%d Relic Dust", totalDustGained)
					subHint.TextColor3 = C.GoldBright
					animateDustDissolve(UDim2.fromOffset(470, 230), UDim2.fromOffset(810, 28), dustLbl, startDust, endDust, lang, myTok)
				else
					subHint.Text = if lang == "RU" then "Все 5 печатей вскрыты! Новые облики добавлены в Примерочную." else "All 5 seals broken! New skins added to your Wardrobe."
					subHint.TextColor3 = C.Teal
				end
				local canAgain, againTxt, againKey = getOpenAgainInfo(5)
				if cb.OnOpenAgain then
					UITheme.makeButton(bottomRow, {
						text = againTxt,
						size = UDim2.fromOffset(270, 40),
						pos = UDim2.fromOffset(70, 2),
						accent = if canAgain then C.Gold else C.BorderSubtle,
						bgColor = if canAgain then Color3.fromRGB(40, 32, 16) else C.Surface,
						textColor = if canAgain then C.GoldBright else C.TextMuted,
						textSize = 12,
						font = F.Heading,
						onClick = function()
							if canAgain and cb.OnOpenAgain then
								clickSfx()
								closeSelf()
								cb.OnOpenAgain(payload.reliquaryId, 5, againKey, fastOpen)
							end
						end,
					}).ZIndex = 98
				end
				UITheme.makeButton(bottomRow, {
					text = if lang == "RU" then "Закрыть" else "Close",
					size = UDim2.fromOffset(210, 40),
					pos = UDim2.fromOffset(360, 2),
					accent = C.GoldBright,
					bgColor = C.Gold,
					hoverBg = C.GoldBright,
					textColor = C.TextDark,
					borderColor = C.GoldBright,
					textSize = 13,
					font = F.Heading,
					onClick = function() clickSfx(); closeSelf() end,
				}).ZIndex = 98
			end

			local sealButtons: { TextButton } = {}
			local cardHolders: { Frame } = {}

			for i, res in ipairs(results) do
				local rMeta = ItemRegistry.GetRarityMeta(res.rarity or "Common")
				local rank = RARITY_RANK[res.rarity or "Common"] or 1
				local slotX = 18 + (i - 1) * 176
				local slotY = arcY[i] or 20
				local slotRot = arcRot[i] or 0

				local holder = Instance.new("Frame")
				holder.Size = UDim2.fromOffset(162, 232)
				holder.Position = UDim2.fromOffset(slotX, slotY)
				holder.Rotation = slotRot
				holder.BackgroundTransparency = 1
				holder.ZIndex = 96
				holder.Parent = sealStage
				cardHolders[i] = holder

				-- Carved Gothic Seal covering the reward before click
				local sealBtn = Instance.new("TextButton")
				sealBtn.Name = "GothicSeal_" .. tostring(i)
				sealBtn.Size = UDim2.fromScale(1, 1)
				sealBtn.BackgroundColor3 = Color3.fromRGB(16, 19, 30)
				sealBtn.BorderSizePixel = 0
				sealBtn.Text = ""
				sealBtn.AutoButtonColor = false
				sealBtn.ZIndex = 98
				sealBtn.Parent = holder
				UITheme.applyCorner(sealBtn, 8)
				local sealStroke = UITheme.applyBorder(sealBtn, if rank >= 3 then rMeta.Color3 else relCol, if rank >= 4 then 2.4 elseif rank == 3 then 1.8 else 1.3, 0)

				-- Wax Crest Circle inside seal
				local crest = Instance.new("Frame")
				crest.Size = UDim2.fromOffset(82, 82)
				crest.AnchorPoint = Vector2.new(0.5, 0.5)
				crest.Position = UDim2.fromScale(0.5, 0.44)
				crest.BackgroundColor3 = if rank >= 3 then rMeta.Color3:Lerp(Color3.fromRGB(12, 14, 22), 0.72) else Color3.fromRGB(22, 26, 38)
				crest.BorderSizePixel = 0
				crest.ZIndex = 99
				crest.Parent = sealBtn
				UITheme.applyCorner(crest, 41)
				UITheme.applyBorder(crest, if rank >= 3 then rMeta.Color3 else relCol, 1.8, 0.1)
				UITheme.makeLabel(crest, if rank >= 5 then "☀" elseif rank == 4 then "♛" elseif rank == 3 then "◈" else "❖", UDim2.fromScale(1, 1), UDim2.new(), if rank >= 3 then rMeta.Color3 else relCol, 34, Enum.TextXAlignment.Center, F.Display).ZIndex = 100

				-- Subtle glowing fissure telegraphing Epic / Mythic / Ascended BEFORE opening!
				local crack = Instance.new("Frame")
				crack.Size = UDim2.new(0.76, 0, 0, if rank >= 4 then 3 else 2)
				crack.AnchorPoint = Vector2.new(0.5, 0.5)
				crack.Position = UDim2.fromScale(0.5, 0.44)
				crack.Rotation = -28 + i * 11
				crack.BackgroundColor3 = if rank >= 4 then Color3.new(1, 1, 1) else rMeta.Color3
				crack.BackgroundTransparency = if rank >= 3 then 0.25 else 1
				crack.BorderSizePixel = 0
				crack.ZIndex = 101
				crack.Parent = sealBtn

				UITheme.makeLabel(sealBtn, if lang == "RU" then ("ПЕЧАТЬ " .. tostring(i)) else ("SEAL " .. tostring(i)), UDim2.new(1, -12, 0, 18), UDim2.new(0, 6, 1, -44), if rank >= 3 then rMeta.Color3 else C.TextSecondary, 11, Enum.TextXAlignment.Center, F.Mono).ZIndex = 100
				UITheme.makeLabel(sealBtn, if lang == "RU" then "[ Вскрыть ]" else "[ Break ]", UDim2.new(1, -12, 0, 16), UDim2.new(0, 6, 1, -24), C.TextMuted, 10, Enum.TextXAlignment.Center, F.Body).ZIndex = 100

				if rank >= 3 then
					table.insert(sealPulseTargets, { stroke = sealStroke, crack = crack, col = rMeta.Color3, rate = if rank >= 4 then 6.2 else 3.8 })
				end

				sealButtons[i] = sealBtn
				sealBtn.MouseButton1Click:Connect(function()
					revealSealAt(i, false)
				end)
			end

			revealSealAt = function(idx: number, isCascade: boolean)
				if revealedFlags[idx] or playToken ~= myTok then return end
				revealedFlags[idx] = true
				revealedCount += 1

				local res = results[idx]
				local rMeta = ItemRegistry.GetRarityMeta(res.rarity or "Common")
				local rank = RARITY_RANK[res.rarity or "Common"] or 1
				local sealBtn = sealButtons[idx]
				local holder = cardHolders[idx]
				if sealBtn and sealBtn.Parent then
					sealBtn:Destroy()
				end

				if rank >= 4 then
					if cb.OnBellTollSfx then cb.OnBellTollSfx() elseif cb.OnRevealSfx then cb.OnRevealSfx(res.rarity) end
				else
					if cb.OnSealCrackSfx then cb.OnSealCrackSfx() elseif cb.OnTickSfx then cb.OnTickSfx(RARITY_TICK_PITCH[res.rarity or "Common"] or 1.0) end
				end

				local origin = UDim2.fromOffset(18 + (idx - 1) * 176 + 81, 56 + (arcY[idx] or 20) + 116)
				spawnSparkFan(origin, rMeta.Color3, if rank >= 4 then 14 else 8, if rank >= 4 then 120 else 72, 0.45, 108)
				if rank >= 3 then
					spawnShockwave(origin, rMeta.Color3, if rank >= 4 then 210 else 145, 0.42, 107)
				end

				local cf, cScale = buildSilhouetteCard(holder, res, 160, 196, lang, 97)
				cf.Position = UDim2.fromScale(0.5, 0.43)
				cScale.Scale = 0.72
				TweenService:Create(cScale, TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()
				TweenService:Create(holder, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Rotation = 0 }):Play()

				if res.isDuplicate then
					UITheme.makeLabel(holder, string.format("+%d %s", res.dustGained or 0, if lang == "RU" then "Пыли" else "Dust"), UDim2.new(1, 0, 0, 22), UDim2.new(0, 0, 1, -24), C.GoldBright, 11, Enum.TextXAlignment.Center, F.Mono).ZIndex = 101
				else
					local eqBtn: TextButton
					local eqLbl: TextLabel
					eqBtn, _, eqLbl = UITheme.makeButton(holder, {
						text = if lang == "RU" then "Надеть" else "Equip",
						size = UDim2.new(1, -12, 0, 24),
						pos = UDim2.new(0, 6, 1, -26),
						accent = C.Teal,
						bgColor = Color3.fromRGB(16, 36, 38),
						textColor = C.White,
						textSize = 10,
						font = F.Mono,
						onClick = function()
							clickSfx()
							cb.OnEquipSkin(res.heroId, res.skinId)
							eqLbl.Text = if lang == "RU" then "✓ Надето" else "✓ Equipped"
							eqLbl.TextColor3 = C.GoldBright
						end,
					})
					eqBtn.ZIndex = 101
					eqLbl.ZIndex = 102
				end

				if revealedCount >= #results then
					if not isCascade and cb.OnRevealSfx then
						local bestR = "Common"
						for _, r in ipairs(results) do
							if (RARITY_RANK[r.rarity or "Common"] or 1) > (RARITY_RANK[bestR] or 1) then bestR = r.rarity end
						end
						cb.OnRevealSfx(bestR)
					end
					showAllDoneButtons()
				end
			end

			-- Pulse glowing cracks on high-rarity seals
			local pulseClock = 0
			sealPulseConn = RunService.RenderStepped:Connect(function(dt)
				pulseClock += dt
				for _, pt in ipairs(sealPulseTargets) do
					if pt.stroke.Parent then
						local s = 0.5 + 0.5 * math.sin(pulseClock * pt.rate)
						pt.stroke.Thickness = 1.8 + s * 1.4
						pt.crack.BackgroundTransparency = 0.08 + (1 - s) * 0.45
					end
				end
			end)

			-- [ Вскрыть все ] Button (cascades in 1.1s climaxing on rarest!)
			UITheme.makeButton(bottomRow, {
				text = if lang == "RU" then "[ Вскрыть все ]" else "[ Reveal All ]",
				size = UDim2.fromOffset(260, 42),
				pos = UDim2.fromOffset(200, 1),
				accent = C.GoldBright,
				bgColor = C.Gold,
				hoverBg = C.GoldBright,
				textColor = C.TextDark,
				borderColor = C.GoldBright,
				textSize = 14,
				font = F.Heading,
				onClick = function()
					clickSfx()
					-- Order remaining seals ascending by rarity so the rarest climaxes LAST!
					local order: { number } = {}
					for i = 1, #results do
						if not revealedFlags[i] then table.insert(order, i) end
					end
					table.sort(order, function(a, b)
						return (RARITY_RANK[results[a].rarity or "Common"] or 1) < (RARITY_RANK[results[b].rarity or "Common"] or 1)
					end)
					local stepT = if #order > 1 then (1.1 / #order) else 0.05
					task.spawn(function()
						for k, idx in ipairs(order) do
							if playToken ~= myTok or not overlay.Visible then return end
							revealSealAt(idx, true)
							if k < #order then task.wait(stepT) end
						end
						if playToken == myTok and cb.OnRevealSfx then
							local bestR = "Common"
							for _, r in ipairs(results) do
								if (RARITY_RANK[r.rarity or "Common"] or 1) > (RARITY_RANK[bestR] or 1) then bestR = r.rarity end
							end
							cb.OnRevealSfx(bestR)
						end
					end)
				end,
			}).ZIndex = 98

			if fastOpen then
				for i = 1, #results do
					revealSealAt(i, true)
				end
			end
			return
		end

		-- ====================================================================
		-- MODE x1: 3-PHASE CINEMATIC RITUAL (SEAL -> STRIP -> 3D PEDESTAL REVEAL)
		-- ====================================================================
		local winRes = results[1]
		local winRarity = (winRes and winRes.rarity) or "Common"
		local winRank = RARITY_RANK[winRarity] or 1
		local winMeta = ItemRegistry.GetRarityMeta(winRarity)
		local winCol = winMeta.Color3

		-- Reveal Container (Phase 3 — Live 3D HeroModel3D Pedestal + Action Buttons!)
		local function showPhase3Reveal()
			if playToken ~= myTok or not overlay.Visible then return end
			stopAllLoops()
			clearWin()

			-- Rebuild header + dust badge cleanly
			UITheme.makeLabel(win, string.upper(relTitle), UDim2.fromOffset(480, 28), UDim2.fromOffset(22, 14), winCol, 19, Enum.TextXAlignment.Left, F.Display).ZIndex = 95
			local dBadge = Instance.new("Frame")
			dBadge.Size = UDim2.fromOffset(230, 28)
			dBadge.Position = UDim2.new(1, -248, 0, 14)
			dBadge.BackgroundColor3 = Color3.fromRGB(22, 20, 14)
			dBadge.BorderSizePixel = 0
			dBadge.ZIndex = 95
			dBadge.Parent = win
			UITheme.applyCorner(dBadge, 5)
			UITheme.applyBorder(dBadge, C.Gold, 1.1, 0.25)
			local dLbl = UITheme.makeLabel(dBadge, string.format("%s: %d", if lang == "RU" then "Пыль Реликвий" else "Relic Dust", startDust), UDim2.fromScale(1, 1), UDim2.new(), C.GoldBright, 11, Enum.TextXAlignment.Center, F.Mono)
			dLbl.ZIndex = 96

			winStroke.Color = winCol

			-- Rarity-tiered climax visual effects!
			local centerPt = UDim2.fromScale(0.5, 0.44)
			local flashOverlay = Instance.new("Frame")
			flashOverlay.Size = UDim2.fromScale(1, 1)
			flashOverlay.BackgroundColor3 = if winRank >= 4 then Color3.new(1, 1, 1) else winCol
			flashOverlay.BackgroundTransparency = if winRank >= 4 then 0.08 elseif winRank == 3 then 0.35 else 0.55
			flashOverlay.BorderSizePixel = 0
			flashOverlay.ZIndex = 115
			flashOverlay.Parent = win
			UITheme.applyCorner(flashOverlay, 7)
			TweenService:Create(flashOverlay, TweenInfo.new(if winRank >= 4 then 0.55 else 0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				BackgroundTransparency = 1,
			}):Play()
			task.delay(0.6, function() if flashOverlay.Parent then flashOverlay:Destroy() end end)

			if winRank >= 3 then
				spawnShockwave(centerPt, winCol, if winRank >= 4 then 440 else 300, 0.55, 111)
				spawnSparkFan(centerPt, winCol, if winRank >= 4 then 20 else 12, if winRank >= 4 then 260 else 170, 0.72, 112)
			end
			if winRank >= 4 then
				-- Blinding Vertical Light Pillar!
				local beam = Instance.new("Frame")
				beam.AnchorPoint = Vector2.new(0.5, 0.5)
				beam.Position = UDim2.fromScale(0.5, 0.45)
				beam.Size = UDim2.fromOffset(180, 520)
				beam.BackgroundColor3 = winCol
				beam.BackgroundTransparency = 0.20
				beam.BorderSizePixel = 0
				beam.ZIndex = 94
				beam.Parent = win
				local bg = Instance.new("UIGradient")
				bg.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0.12),
					NumberSequenceKeypoint.new(1, 1),
				})
				bg.Parent = beam
				TweenService:Create(beam, TweenInfo.new(0.85, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
					Size = UDim2.fromOffset(290, 520),
					BackgroundTransparency = 0.78,
				}):Play()
			end

			if cb.OnRevealSfx then cb.OnRevealSfx(winRarity) end

			-- Live 3D Hero Pedestal ViewportFrame (Real PBR R15 + HeroVisualController 3D attachments + 3D Aura!)
			local pedHolder = Instance.new("Frame")
			pedHolder.Size = UDim2.fromOffset(330, 266)
			pedHolder.AnchorPoint = Vector2.new(0.5, 0)
			pedHolder.Position = UDim2.new(0.5, 0, 0, 52)
			pedHolder.BackgroundColor3 = Color3.fromRGB(9, 13, 22)
			pedHolder.BorderSizePixel = 0
			pedHolder.ZIndex = 96
			pedHolder.Parent = win
			UITheme.applyCorner(pedHolder, 7)
			UITheme.applyBorder(pedHolder, winCol, 1.8, 0)

			local pedScale = Instance.new("UIScale")
			pedScale.Scale = 0.78
			pedScale.Parent = pedHolder
			TweenService:Create(pedScale, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()

			local vp = Instance.new("ViewportFrame")
			vp.Name = "Reveal3DPedestal"
			vp.Size = UDim2.fromScale(1, 1)
			vp.BackgroundTransparency = 1
			vp.Ambient = Color3.fromRGB(130, 154, 188)
			vp.LightColor = Color3.fromRGB(228, 240, 255)
			vp.LightDirection = Vector3.new(-0.707, -0.707, -0.45)
			vp.ZIndex = 97
			vp.Parent = pedHolder

			local cam = Instance.new("Camera")
			cam.FieldOfView = 33
			cam.CFrame = CFrame.lookAt(Vector3.new(1.8, 5.1, 14.4), Vector3.new(0, 3.55, 0))
			cam.Parent = vp
			vp.CurrentCamera = cam

			local wm = Instance.new("WorldModel")
			wm.Parent = vp
			makePedestalPart(wm, "PedBase", Vector3.new(0.5, 10.2, 10.2), Enum.Material.Slate, Color3.fromRGB(34, 40, 54), CFrame.new(0, -0.42, 0) * CFrame.Angles(0, 0, math.pi * 0.5), Enum.PartType.Cylinder)
			makePedestalPart(wm, "PedTop", Vector3.new(0.32, 7.8, 7.8), Enum.Material.Basalt, Color3.fromRGB(50, 58, 76), CFrame.new(0, -0.02, 0) * CFrame.Angles(0, 0, math.pi * 0.5), Enum.PartType.Cylinder)
			makePedestalPart(wm, "PedGlow", Vector3.new(0.08, 8.1, 8.1), Enum.Material.Neon, winCol, CFrame.new(0, 0.13, 0) * CFrame.Angles(0, 0, math.pi * 0.5), Enum.PartType.Cylinder, 0.18)

			local spec = EntitySpriteRegistry.getHero(winRes.heroId or "hero_cassian", winRes.skinId)
			previewActor = HeroModel3D.createActor(wm, wm, spec, false, true)
			local pedClock = 0
			pedestalConn = RunService.RenderStepped:Connect(function(dt)
				if not previewActor or not overlay.Visible then return end
				pedClock += math.clamp(dt, 0.001, 0.05)
				local yawSway = math.sin(pedClock * 0.85) * 0.45
				HeroModel3D.step(previewActor, dt, 0, 0, 0, "Idle", 1, pedClock, 0, math.sin(yawSway + 0.25), math.cos(yawSway + 0.25), 0, 0)
			end)

			-- Title, Hero Subtitle & Pity Readout
			local hCfg = GameConfig.Heroes[winRes.heroId]
			local hName = if hCfg then (if lang == "RU" then hCfg.titleRU else hCfg.titleEN) else tostring(winRes.heroId or "")
			UITheme.makeLabel(win, string.format("%s  ·  %s", string.upper(if lang == "RU" then winMeta.LabelRU else winMeta.LabelEN), if lang == "RU" then (winRes.titleRU or "") else (winRes.titleEN or "")), UDim2.new(1, -40, 0, 28), UDim2.fromOffset(20, 330), winCol, 20, Enum.TextXAlignment.Center, F.Display).ZIndex = 98

			local subLbl = UITheme.makeLabel(win, "", UDim2.new(1, -40, 0, 22), UDim2.fromOffset(20, 362), C.TextSecondary, 13, Enum.TextXAlignment.Center, F.Body)
			subLbl.ZIndex = 98
			if winRes.isDuplicate then
				subLbl.Text = if lang == "RU" then string.format("Дубликат распылён → +%d Пыли Реликвий", winRes.dustGained or 0) else string.format("Duplicate dusted → +%d Relic Dust", winRes.dustGained or 0)
				subLbl.TextColor3 = C.GoldBright
				-- Show skin clearly for 0.6s, then dissolve into 10 glowing sparks arcing to Dust Counter!
				task.delay(0.60, function()
					if playToken ~= myTok or not overlay.Visible then return end
					spawnSparkFan(UDim2.fromOffset(470, 185), C.GoldBright, 12, 140, 0.55, 111)
					animateDustDissolve(UDim2.fromOffset(470, 185), UDim2.fromOffset(810, 28), dLbl, startDust, endDust, lang, myTok)
				end)
			else
				subLbl.Text = if lang == "RU" then ("Новый косметический облик для Стража: " .. hName .. " · 0% статов") else ("New cosmetic skin unlocked for: " .. hName .. " · 0% stats")
			end

			UITheme.makeLabel(win, pityTxt, UDim2.new(1, -40, 0, 16), UDim2.fromOffset(20, 392), C.Gold, 11, Enum.TextXAlignment.Center, F.Mono).ZIndex = 98

			-- Bottom Buttons: [ Экипировать сейчас ] · [ Открыть ещё ] · [ Закрыть ]
			local btnBar = Instance.new("Frame")
			btnBar.Size = UDim2.fromOffset(740, 44)
			btnBar.AnchorPoint = Vector2.new(0.5, 0)
			btnBar.Position = UDim2.new(0.5, 0, 1, -64)
			btnBar.BackgroundTransparency = 1
			btnBar.ZIndex = 98
			btnBar.Parent = win

			local eqBtn: TextButton
			local eqLbl: TextLabel
			eqBtn, _, eqLbl = UITheme.makeButton(btnBar, {
				text = if lang == "RU" then "Экипировать сейчас" else "Equip Now",
				size = UDim2.fromOffset(230, 40),
				pos = UDim2.fromOffset(10, 2),
				accent = C.GoldBright,
				bgColor = C.Gold,
				hoverBg = C.GoldBright,
				textColor = C.TextDark,
				borderColor = C.GoldBright,
				textSize = 13,
				font = F.Heading,
				onClick = function()
					clickSfx()
					cb.OnEquipSkin(winRes.heroId, winRes.skinId)
					eqBtn.BackgroundColor3 = Color3.fromRGB(36, 30, 16)
					eqLbl.Text = if lang == "RU" then "✓ Надето" else "✓ Equipped"
					eqLbl.TextColor3 = C.GoldBright
				end,
			})
			eqBtn.ZIndex = 99
			eqLbl.ZIndex = 100

			local canAgain, againTxt, againKey = getOpenAgainInfo(1)
			UITheme.makeButton(btnBar, {
				text = againTxt,
				size = UDim2.fromOffset(260, 40),
				pos = UDim2.fromOffset(252, 2),
				accent = if canAgain then C.Teal else C.BorderSubtle,
				bgColor = if canAgain then Color3.fromRGB(16, 36, 38) else C.Surface,
				textColor = if canAgain then C.White else C.TextMuted,
				textSize = 12,
				font = F.Mono,
				onClick = function()
					if canAgain and cb.OnOpenAgain then
						clickSfx()
						closeSelf()
						cb.OnOpenAgain(payload.reliquaryId, 1, againKey, fastOpen)
					end
				end,
			}).ZIndex = 99

			UITheme.makeButton(btnBar, {
				text = if lang == "RU" then "Закрыть" else "Close",
				size = UDim2.fromOffset(204, 40),
				pos = UDim2.fromOffset(524, 2),
				accent = C.Border,
				textColor = C.TextPrimary,
				textSize = 13,
				onClick = function() clickSfx(); closeSelf() end,
			}).ZIndex = 99
		end

		if fastOpen then
			showPhase3Reveal()
			return
		end

		-- ====================================================================
		-- PHASE 2 BUILDER: 45-CARD CANVASGROUP STRIP WITH DEPTH SCALING (4.60s)
		-- ====================================================================
		local function startPhase2Spin()
			if playToken ~= myTok or not overlay.Visible then return end
			local vpWidth = 880
			local vpCenterX = vpWidth * 0.5

			-- CanvasGroup with soft edge-fade UIGradient mask!
			local vpCanvas = Instance.new("CanvasGroup")
			vpCanvas.Name = "TrackViewport"
			vpCanvas.Size = UDim2.fromOffset(vpWidth, 240)
			vpCanvas.AnchorPoint = Vector2.new(0.5, 0)
			vpCanvas.Position = UDim2.new(0.5, 0, 0, 128)
			vpCanvas.BackgroundColor3 = Color3.fromRGB(6, 9, 15)
			vpCanvas.BorderSizePixel = 0
			vpCanvas.GroupTransparency = 1
			vpCanvas.ZIndex = 95
			vpCanvas.Parent = win
			UITheme.applyCorner(vpCanvas, 6)
			UITheme.applyBorder(vpCanvas, C.Border, 1.3, 0)

			local edgeMask = Instance.new("UIGradient")
			edgeMask.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0.00, 0.92),
				NumberSequenceKeypoint.new(0.11, 0.00),
				NumberSequenceKeypoint.new(0.89, 0.00),
				NumberSequenceKeypoint.new(1.00, 0.92),
			})
			edgeMask.Parent = vpCanvas

			local vpScale = Instance.new("UIScale")
			vpScale.Scale = 0.92
			vpScale.Parent = vpCanvas
			TweenService:Create(vpCanvas, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { GroupTransparency = 0 }):Play()
			TweenService:Create(vpScale, TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.0 }):Play()

			-- Central Golden Dagger Pointer (flashes bright gold/crimson on Mythic/Ascended pass!)
			local pointerLine = Instance.new("Frame")
			pointerLine.Name = "DaggerLine"
			pointerLine.Size = UDim2.new(0, 2, 0, 246)
			pointerLine.AnchorPoint = Vector2.new(0.5, 0)
			pointerLine.Position = UDim2.new(0.5, 0, 0, 125)
			pointerLine.BackgroundColor3 = C.GoldBright
			pointerLine.BorderSizePixel = 0
			pointerLine.ZIndex = 108
			pointerLine.Parent = win

			local daggerTop = UITheme.makeLabel(win, "▼", UDim2.fromOffset(30, 24), UDim2.new(0.5, -15, 0, 108), C.GoldBright, 22, Enum.TextXAlignment.Center, F.Mono)
			daggerTop.ZIndex = 109
			local daggerBot = UITheme.makeLabel(win, "▲", UDim2.fromOffset(30, 24), UDim2.new(0.5, -15, 0, 366), C.GoldBright, 22, Enum.TextXAlignment.Center, F.Mono)
			daggerBot.ZIndex = 109

			UITheme.makeLabel(win, pityTxt, UDim2.new(1, -40, 0, 18), UDim2.fromOffset(20, 412), C.Gold, 11, Enum.TextXAlignment.Center, F.Mono).ZIndex = 96

			-- Build 45-card strip
			local strip = payload.strip :: { any }
			local track = Instance.new("Frame")
			track.Name = "StripTrack"
			track.Size = UDim2.fromOffset(#strip * STEP_W, 240)
			track.Position = UDim2.fromOffset(0, 0)
			track.BackgroundTransparency = 1
			track.ZIndex = 96
			track.Parent = vpCanvas

			type CardEntry = { frame: Frame, scale: UIScale, stroke: UIStroke, dim: Frame, centerLocalX: number, rarity: string, baseCol: Color3 }
			local entries: { CardEntry } = table.create(#strip)
			for i, cardData in ipairs(strip) do
				local cf, cs, st, dm = buildSilhouetteCard(track, cardData, CARD_W, 188, lang, 97)
				local cx = (i - 1) * STEP_W + CARD_W * 0.5
				cf.Position = UDim2.fromOffset(cx, 120)
				local rMeta = ItemRegistry.GetRarityMeta(cardData.rarity or "Common")
				entries[i] = { frame = cf, scale = cs, stroke = st, dim = dm, centerLocalX = cx, rarity = cardData.rarity or "Common", baseCol = rMeta.Color3 }
			end

			local winIdx = payload.winIndex or ReliquaryConfig.SPINNER_WIN_INDEX
			local jitter = (math.random() - 0.5) * (CARD_W * 0.68) -- +-34% card width
			local startX = vpCenterX - (CARD_W * 0.5)
			local targetX = vpCenterX - ((winIdx - 1) * STEP_W + CARD_W * 0.5) + jitter
			local totalDist = targetX - startX

			local totalDur = ReliquaryConfig.SPINNER_DURATION_SEC -- 4.60s
			local accelDur = 0.25 -- 0.00..0.25s = 6% path (QuadIn)
			local decelDur = totalDur - accelDur -- 0.25..4.60s = 94% path (QuinticOut + final 0.35s micro-settle)

			local elapsed = 0
			local lastCardIdx = 1
			local daggerFlash = 0
			local daggerFlashCol = C.GoldBright

			track.Position = UDim2.fromOffset(math.floor(startX), 0)

			animConn = RunService.RenderStepped:Connect(function(dt)
				if playToken ~= myTok or not overlay.Visible then
					stopAllLoops()
					return
				end
				local safeDt = math.clamp(dt, 0.001, 0.05)
				elapsed += safeDt

				local progress: number
				if elapsed >= totalDur then
					progress = 1.0
				elseif elapsed <= accelDur then
					progress = 0.06 * easeInQuad(elapsed / accelDur)
				else
					local decU = math.clamp((elapsed - accelDur) / decelDur, 0, 1)
					local mainDec = easeOutQuint(decU)
					-- Tactile micro-settle in final 0.35s
					local remain = totalDur - elapsed
					local microNudge = if remain < 0.35 then math.sin((1 - remain / 0.35) * math.pi) * 0.0018 else 0
					progress = math.clamp(0.06 + 0.94 * mainDec + microNudge, 0, 1.002)
				end

				local curX = startX + totalDist * progress
				track.Position = UDim2.fromOffset(math.floor(curX + 0.5), 0)

				-- Dynamic Center Focus (Depth Scaling: Scale = 1.0 + 0.14 * focus!)
				for i = 1, #entries do
					local e = entries[i]
					local screenX = curX + e.centerLocalX
					local dist = math.abs(screenX - vpCenterX)
					if dist < vpWidth * 0.65 then
						local focus = math.max(0, 1 - dist / (STEP_W * 1.4))
						e.scale.Scale = 1.0 + 0.14 * focus
						e.stroke.Thickness = 1.2 + focus * 1.8
						e.stroke.Transparency = 0.30 * (1 - focus)
						e.dim.BackgroundTransparency = 0.58 + 0.42 * focus
						e.frame.ZIndex = if focus > 0.55 then 103 elseif focus > 0.2 then 100 else 97
					end
				end

				-- Crossing tick SFX + Golden/Crimson Dagger Flash on Mythic/Ascended pass!
				local idxUnderNeedle = math.clamp(math.floor((vpCenterX - curX) / STEP_W) + 1, 1, #entries)
				if idxUnderNeedle ~= lastCardIdx then
					lastCardIdx = idxUnderNeedle
					local passEntry = entries[idxUnderNeedle]
					local passR = if passEntry then passEntry.rarity else "Common"
					local pitch = RARITY_TICK_PITCH[passR] or 0.98
					if cb.OnTickSfx then cb.OnTickSfx(pitch) end
					if passR == "Mythic" or passR == "Ascended" then
						daggerFlash = 0.20
						daggerFlashCol = if passR == "Ascended" then Color3.fromRGB(255, 68, 96) else C.GoldBright
					end
				end

				if daggerFlash > 0 then
					daggerFlash = math.max(0, daggerFlash - safeDt)
					local active = daggerFlash > 0
					pointerLine.BackgroundColor3 = if active then daggerFlashCol else C.GoldBright
					pointerLine.Size = UDim2.new(0, if active then 4 else 2, 0, 246)
					daggerTop.TextColor3 = if active then Color3.new(1, 1, 1) else C.GoldBright
					daggerBot.TextColor3 = if active then Color3.new(1, 1, 1) else C.GoldBright
				end

				if elapsed >= totalDur then
					stopAllLoops()
					if winRank >= 4 then
						-- Mythic / Ascended: 0.25s dramatic silence -> Gothic Bell Toll -> Phase 3 Reveal!
						task.delay(0.25, function()
							if playToken ~= myTok or not overlay.Visible then return end
							if cb.OnBellTollSfx then cb.OnBellTollSfx() end
							showPhase3Reveal()
						end)
					else
						task.delay(0.14, function()
							if playToken ~= myTok or not overlay.Visible then return end
							showPhase3Reveal()
						end)
					end
				end
			end)
		end

		-- ====================================================================
		-- PHASE 1: GOTHIC SEAL OPENING RITUAL (0.45s)
		-- ====================================================================
		local sealHolder = Instance.new("Frame")
		sealHolder.Name = "RitualSeal"
		sealHolder.Size = UDim2.fromOffset(196, 196)
		sealHolder.AnchorPoint = Vector2.new(0.5, 0.5)
		sealHolder.Position = UDim2.fromScale(0.5, 0.52)
		sealHolder.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
		sealHolder.BorderSizePixel = 0
		sealHolder.ZIndex = 104
		sealHolder.Parent = win
		UITheme.applyCorner(sealHolder, 98)
		UITheme.applyBorder(sealHolder, relCol, 3.0, 0)

		local sealScale = Instance.new("UIScale")
		sealScale.Scale = 0.96
		sealScale.Parent = sealHolder

		local sealGlyph = if payload.reliquaryId == "EclipseSarcophagus" then "◈" elseif payload.reliquaryId == "GildedReliquary" then "♛" else "❖"
		UITheme.makeLabel(sealHolder, sealGlyph, UDim2.fromScale(1, 1), UDim2.new(), relCol, 68, Enum.TextXAlignment.Center, F.Display).ZIndex = 105

		-- Light cracks spreading across the seal during inhale
		local cracks: { Frame } = {}
		for c = 1, 4 do
			local cr = Instance.new("Frame")
			cr.AnchorPoint = Vector2.new(0.5, 0.5)
			cr.Position = UDim2.fromScale(0.5, 0.5)
			cr.Size = UDim2.fromOffset(10, 3)
			cr.Rotation = (c - 1) * 45 + 15
			cr.BackgroundColor3 = Color3.new(1, 1, 1)
			cr.BackgroundTransparency = 0.9
			cr.BorderSizePixel = 0
			cr.ZIndex = 106
			cr.Parent = sealHolder
			table.insert(cracks, cr)
			TweenService:Create(cr, TweenInfo.new(0.36, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Size = UDim2.fromOffset(180, 4),
				BackgroundTransparency = 0.05,
			}):Play()
		end

		-- Seal inhale (1.0 -> 1.08) over 0.36s, shatter at 0.45s!
		TweenService:Create(sealScale, TweenInfo.new(0.36, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Scale = 1.08 }):Play()
		task.delay(0.45, function()
			if playToken ~= myTok or not overlay.Visible then return end
			if cb.OnSealCrackSfx then cb.OnSealCrackSfx() end
			spawnShockwave(UDim2.fromScale(0.5, 0.52), relCol, 340, 0.38, 107)
			spawnSparkFan(UDim2.fromScale(0.5, 0.52), C.GoldBright, 14, 190, 0.46, 108)
			if sealHolder.Parent then sealHolder:Destroy() end
			startPhase2Spin()
		end)
	end

	return {
		Overlay = overlay,
		Play = play,
		IsOpen = function(): boolean
			return overlay.Visible
		end,
		Close = closeSelf,
	}
end

return ReliquarySpinnerUI