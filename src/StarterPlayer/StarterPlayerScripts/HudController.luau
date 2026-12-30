--!strict
-- HudController.luau
-- Stage 2 Overhaul: Ultra-Clean Dark-Fantasy Minimalist HUD & Menu System for Cinder Vigil · ASCII Survivors.
-- - Uses centralized UITheme (1px Border strokes, ZERO bloated Contextual text outlines, crisp typography, smooth hover tweens).
-- - Uses centralized IconRegistry (ZERO OS emojis, ZERO text placeholders like <♥>, (( @ )), [x2]).
-- - Combat HUD matches reference layout:
--     * Top-Left: Compact dark-glass Health (with white damage catch-up bar) & Level/XP bars
--     * Top-Center: Sleek status pill (Wave | Timer | Gold | Kills) + District subtitle
--     * Top-Right: Live Minimap (river, paths, bridges, beacons, live player & elite/boss blips) + Vigil Status/Dash + Icon-only utility rail
--     * Bottom-Left: Weapon & Passive Icon Build Strip with crisp Lv badges & gold evolution pair borders
--     * Bottom-Center: Context [E]/[J] Prompt & subtle objective hint strip
--     * Bottom-Right: Minimalist Hotkey Micro-Pills (or Mobile Touch Icon Controls on touch)
-- - Menu Screens: Vigil Hall (with pinned bottom Launch Bar & Stage 4 Portrait Hooks), Vigil Gift Level-Up Cards (with Evolution Pair mini-icons),
--   Interactive River Atlas ([G]), Chest Jackpot, Pause, Drawer (Field Guide / Supply / Settings), and Death / Run Summary.
-- - Preserves 100% of Server GameEvents, progression, evolutions, DataStore flows & [ RU / EN ] localization.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Systems = Shared:WaitForChild("Systems")
local UIFolder = script.Parent:WaitForChild("UI")
local Localization = require(Shared:WaitForChild("Localization"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local BridgeRegistry = require(Systems:WaitForChild("BridgeRegistry"))
local WeaponConfig = require(Shared:WaitForChild("WeaponConfig"))
local UpgradeAndShopConfig = require(Shared:WaitForChild("UpgradeAndShopConfig"))
local UITheme = require(Shared:WaitForChild("UITheme"))
local IconRegistry = require(Shared:WaitForChild("IconRegistry"))
local ItemRegistry = require(Config:WaitForChild("ItemRegistry"))
local FusionRegistry = require(Config:WaitForChild("FusionRegistry"))
local VowRegistry = require(Config:WaitForChild("VowRegistry"))
local SkinRegistry = require(Config:WaitForChild("SkinRegistry"))
local LevelUpCardUI = require(UIFolder:WaitForChild("LevelUpCardUI"))
local SchoolSidebarUI = require(UIFolder:WaitForChild("SchoolSidebarUI"))
local AtlasUI = require(UIFolder:WaitForChild("AtlasUI"))
local WorldPOIModalsUI = require(UIFolder:WaitForChild("WorldPOIModalsUI"))
local ReliquarySpinnerUI = require(UIFolder:WaitForChild("ReliquarySpinnerUI"))
local ReliquaryAltarUI = require(UIFolder:WaitForChild("ReliquaryAltarUI"))
local SkinWardrobeUI = require(UIFolder:WaitForChild("SkinWardrobeUI"))

local levelUpV2: LevelUpCardUI.LevelUpModal? = nil
local gothicAtlas: AtlasUI.AtlasHandle? = nil
local poiModals: WorldPOIModalsUI.POIModalsHandle? = nil
local reliquarySpinner: ReliquarySpinnerUI.SpinnerHandle? = nil
local skinWardrobe: SkinWardrobeUI.WardrobeHandle? = nil
local lastSchoolCounts: { [string]: number } = {}
local minimapPOIPins: { [string]: Frame } = {}

local VigilWorld = GameConfig.VigilWorld
local C = UITheme.Colors
local F = UITheme.Fonts

local HudController = {}

-- Dependencies
local playerGui: PlayerGui? = nil
local gameEvent: RemoteEvent? = nil
local graphicsMgr: any = nil
local audioMgr: any = nil
local worldRenderer: any = nil
local touchActionCb: ((string) -> ())? = nil
local heroPortraitProvider: ((string, Frame, Color3, string?) -> (() -> ())?)? = nil

-- State
local lang = "RU"
local inLobby = true
local activeTab = "launch" -- launch | reliquary | gold | donate | grimoire | hall | settings
local leaderboardKind: "time" | "kills" | "wave" = "time"
local leaderboardCache: { [string]: { { rank: number, userId: number, name: string, value: number } } } = {}
local onboardingDismissed = false
local onboardingStep = 1
local onboardingBox: Frame? = nil
local onboardingLbl: TextLabel? = nil
local selectedHero = "hero_cassian"
local selectedStage = "stage_01"
local activeRunStageId = "stage_01"
local minimapBuiltStageId = ""
local optHyper = false
local optEndless = false
local optCoop = false
local soundMuted = false
local savedMusicVol = 0.55
local savedSfxVol = 0.70
local syncedInitialGraphicsQuality = false

local profile: any = {
	gold = 250, crystals = 40, totalKills = 0, bestTime = 0, totalGoldEarned = 0, evolutionsDone = 0,
	stagesCleared = {}, unlockedHeroes = { hero_cassian = true }, unlockedStages = { stage_01 = true },
	goldUpgrades = {}, crystalUpgrades = {}, ownedPasses = {}, claimedAchievements = {}, policyRestricted = false,
}
local lastSnapshot: any = nil
local banishMode = false
local currentLevelUpPayload: any = nil
local awaitingReviveState = false
local touchVecX, touchVecZ = 0, 0
local thumbDragging = false
local activeThumbInput: InputObject? = nil
local lastHpRatio = 1
local lastBuildSignature = ""
local lastVowsSignature = ""
local lobbyPortraitCleanups: { () -> () } = {}

-- Atlas State
local selectedAtlasId = "desk"
local pinnedLandmarkId: string? = nil

-- Root UI refs
local screenGui: ScreenGui? = nil
local modalCanvas: Frame? = nil
local uiScale: UIScale? = nil
local lobbyRoot: Frame? = nil
local lobbyContent: ScrollingFrame? = nil
local lobbyFooterBar: Frame? = nil
local lobbyGoldLbl: TextLabel? = nil
local lobbyCrystalLbl: TextLabel? = nil
local lobbyKillsLbl: TextLabel? = nil
local lobbyTimeLbl: TextLabel? = nil
local lobbyTitleSubLbl: TextLabel? = nil
local langBtnLbl: TextLabel? = nil
local tabButtons: { [string]: { btn: TextButton, stroke: UIStroke, lbl: TextLabel, icon: GuiObject, activeBar: Frame } } = {}

-- In-Run Minimalist HUD refs
local runRoot: Frame? = nil
local topLeftPanel: Frame? = nil
local hpTitleLbl: TextLabel? = nil
local hpReadoutLbl: TextLabel? = nil
local hpFillBar: Frame? = nil
local hpTrailBar: Frame? = nil
local bloodShieldBar: Frame? = nil
local vowBadgesRow: Frame? = nil
local xpTitleLbl: TextLabel? = nil
local xpReadoutLbl: TextLabel? = nil
local xpFillBar: Frame? = nil

local topCenterWrap: Frame? = nil
local pillWaveLbl: TextLabel? = nil
local pillTimerLbl: TextLabel? = nil
local pillGoldLbl: TextLabel? = nil
local pillKillsLbl: TextLabel? = nil
local pillCrystalSep: Frame? = nil
local pillCrystalWrap: Frame? = nil
local pillCrystalLbl: TextLabel? = nil
local districtSubLbl: TextLabel? = nil

local topRightStack: Frame? = nil
local minimapCanvas: Frame? = nil
local minimapPlayerDot: Frame? = nil
local minimapPinDots: { [string]: Frame } = {}
local minimapMobBlips: { Frame } = {}
local vigilGoalLbl: TextLabel? = nil
local vigilBearingLbl: TextLabel? = nil
local dashFillBar: Frame? = nil
local dashLbl: TextLabel? = nil
local soundUtilBtn: TextButton? = nil
local soundUtilIconHolder: Frame? = nil

-- Corner Ability Cooldown HUD (Bottom-Right: LMB Hand-Strike & Dash live counters!)
type AbilityTileRefs = {
	root: Frame,
	stroke: UIStroke,
	iconHolder: Frame,
	curtain: Frame,
	cdLbl: TextLabel,
	statusLbl: TextLabel,
	keyLbl: TextLabel,
	barFill: Frame,
	pips: { Frame }?,
}
local abilityCdPanel: Frame? = nil
local slashTile: AbilityTileRefs? = nil
local dashTile: AbilityTileRefs? = nil
local liveDashCd = 0
local liveDashMax = 4.0
local liveSlashCd = 0
local liveSlashMax = 3.0
local liveSlashNextStep = 1
local slashPulseTimer = 0
local dashPulseTimer = 0

local bossBarWrap: Frame? = nil
local bossNameLbl: TextLabel? = nil
local bossHpFill: Frame? = nil
local waveBannerLbl: TextLabel? = nil
local waveBannerToken = 0

local weaponRow: Frame? = nil
local passiveRow: Frame? = nil
local interactionBox: Frame? = nil
local interactionLbl: TextLabel? = nil
local hintStrip: Frame? = nil
local hintStripLbl: TextLabel? = nil
local hotkeyWrap: Frame? = nil

-- Modals
local modalDim: Frame? = nil
local levelUpModal: Frame? = nil
local chestModal: Frame? = nil
local runEndedModal: Frame? = nil
local pauseModal: Frame? = nil
local inRunDrawer: Frame? = nil
local drawerTitle: TextLabel? = nil
local drawerScroll: ScrollingFrame? = nil
local atlasModal: Frame? = nil
local toastHolder: Frame? = nil

-- Mobile Touch Controls
local thumbRoot: Frame? = nil
local thumbKnob: Frame? = nil
local touchActionsWrap: Frame? = nil

-- ============================================================================
-- HELPERS
-- ============================================================================
local function tr(ru: string, en: string): string
	return if lang == "RU" then ru else en
end

local function sfxClick()
	if audioMgr and audioMgr.playSFX then
		audioMgr.playSFX("uiClick")
	end
end

local function sendEvent(action: string, payload: any?)
	if gameEvent then
		gameEvent:FireServer(action, payload or {})
	end
end

local function fmtTime(sec: number): string
	local s = math.max(0, math.floor(sec))
	return string.format("%02d:%02d", math.floor(s / 60), s % 60)
end

-- Strip legacy bracket glyph suffixes like " [@]" / " [Ψ]" from display titles
local function cleanTitle(raw: string?): string
	if not raw then return "" end
	local cleaned = string.gsub(raw, "%s*%[[^%]]+%]$", "")
	return cleaned
end

local function getTopSafe(): number
	local insetY = 0
	pcall(function()
		local topLeft = GuiService:GetGuiInset()
		insetY = math.max(insetY, topLeft.Y)
	end)
	pcall(function()
		local tb = GuiService.TopbarInset
		insetY = math.max(insetY, tb.Height)
	end)
	-- Guarantee safe clearance below Roblox top-left CoreGui pills on desktop/Studio
	return math.max(insetY, 54)
end

local function clearContent(container: Instance)
	for _, ch in ipairs(container:GetChildren()) do
		if
			not ch:IsA("UIListLayout")
			and not ch:IsA("UIGridLayout")
			and not ch:IsA("UIPadding")
			and not ch:IsA("UICorner")
			and not ch:IsA("UIStroke")
			and not ch:IsA("UIGradient")
			and ch.Name ~= "_GothicFiligree"
		then
			ch:Destroy()
		end
	end
end

local function cleanupLobbyPortraits()
	for _, fn in ipairs(lobbyPortraitCleanups) do
		pcall(fn)
	end
	table.clear(lobbyPortraitCleanups)
end

function HudController.getLang(): string
	return lang
end

function HudController.isModalOpen(): boolean
	return ((levelUpModal and levelUpModal.Visible)
		or (levelUpV2 and levelUpV2.IsOpen())
		or (poiModals and poiModals.IsOpen())
		or (gothicAtlas and gothicAtlas.IsOpen())
		or (skinWardrobe and skinWardrobe.IsOpen())
		or (reliquarySpinner and reliquarySpinner.IsOpen())
		or (chestModal and chestModal.Visible)
		or (runEndedModal and runEndedModal.Visible)
		or (pauseModal and pauseModal.Visible)
		or (inRunDrawer and inRunDrawer.Visible)
		or (atlasModal and atlasModal.Visible)) == true
end

-- Hook for Stage 4 SpriteSheetAnimator to mount animated Hero portraits into Vigil Hall cards
function HudController.setHeroPortraitProvider(provider: ((string, Frame, Color3) -> (() -> ())?)?)
	heroPortraitProvider = provider
end

local function rebuildHotkeyLegend()
	if not hotkeyWrap then return end
	clearContent(hotkeyWrap)
	local defs = {
		{ k = tr("ЛКМ", "LMB"), txt = tr("Взмах", "Slash") },
		{ k = "SHIFT", txt = tr("Рывок", "Dash") },
		{ k = "J", txt = tr("Прыжок", "Jump") },
		{ k = "E", txt = tr("Действ.", "Interact") },
		{ k = "G", txt = tr("Карта", "Atlas") },
		{ k = "C", txt = tr("Зум", "Zoom") },
		{ k = "ESC", txt = tr("Пауза", "Pause") },
	}
	for i, d in ipairs(defs) do
		local pill = Instance.new("Frame")
		pill.BackgroundColor3 = C.GlassDark
		pill.BackgroundTransparency = 0.16
		pill.BorderSizePixel = 0
		pill.AutomaticSize = Enum.AutomaticSize.X
		pill.Size = UDim2.fromOffset(0, 22)
		pill.LayoutOrder = i
		pill.Active = false
		pill.Parent = hotkeyWrap
		UITheme.applyCorner(pill, 4)
		UITheme.applyBorder(pill, C.Border, 1, 0.12)
		UITheme.applyStoneGradient(pill)
		UITheme.applyPadding(pill, 0, 7, 0, 7)

		local row = Instance.new("UIListLayout")
		row.FillDirection = Enum.FillDirection.Horizontal
		row.VerticalAlignment = Enum.VerticalAlignment.Center
		row.Padding = UDim.new(0, 4)
		row.Parent = pill

		local kLbl = UITheme.makeLabel(pill, d.k, UDim2.new(0, 0, 1, 0), UDim2.new(), C.Gold, 10, Enum.TextXAlignment.Left, F.Mono)
		kLbl.AutomaticSize = Enum.AutomaticSize.X
		kLbl.TextWrapped = false

		local tLbl = UITheme.makeLabel(pill, d.txt, UDim2.new(0, 0, 1, 0), UDim2.new(), C.TextSecondary, 10, Enum.TextXAlignment.Left, F.Body)
		tLbl.AutomaticSize = Enum.AutomaticSize.X
		tLbl.TextWrapped = false
	end
end

local function updateResponsiveLayout()
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	local topSafe = getTopSafe()

	if uiScale then
		local availH = math.max(360, vp.Y - topSafe - 16)
		local sx = vp.X / 1280
		local sy = availH / 660
		uiScale.Scale = math.clamp(math.min(sx, sy), 0.36, 1.08)
	end
	if modalCanvas then
		modalCanvas.Position = UDim2.new(0.5, 0, 0.5, math.floor(topSafe * 0.45))
	end

	-- Dynamically anchor Combat HUD panels cleanly below Roblox CoreGui Topbar!
	if topLeftPanel then
		topLeftPanel.Position = UDim2.fromOffset(16, topSafe + 10)
	end
	if topCenterWrap then
		topCenterWrap.Position = UDim2.new(0.5, -210, 0, topSafe + 10)
		topCenterWrap.Visible = (vp.X >= 700)
	end
	if topRightStack then
		topRightStack.Position = UDim2.new(1, -168, 0, topSafe + 10)
	end
	if bossBarWrap then
		bossBarWrap.Position = UDim2.new(0.5, -210, 0, topSafe + 66)
	end
	if waveBannerLbl then
		waveBannerLbl.Position = UDim2.new(0.5, -310, 0, topSafe + 98)
	end

	local isTouch = (UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	if hotkeyWrap then
		hotkeyWrap.Visible = (not isTouch) and (vp.X >= 760)
	end
	if abilityCdPanel then
		abilityCdPanel.Position = if isTouch then UDim2.new(1, -16, 1, -178) else UDim2.new(1, -16, 1, -44)
	end
	if hintStrip then
		hintStrip.Visible = (not isTouch) and (vp.X >= 680) and not (interactionBox and interactionBox.Visible)
	end
end

local function updateTouchVisibility()
	local isTouch = (UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	local showTouch = isTouch and (not inLobby) and (not HudController.isModalOpen())
	if thumbRoot then
		thumbRoot.Visible = showTouch
		if not showTouch then
			touchVecX, touchVecZ = 0, 0
			thumbDragging = false
			activeThumbInput = nil
			if thumbKnob then
				thumbKnob.Position = UDim2.fromScale(0.5, 0.5)
			end
		end
	end
	if touchActionsWrap then
		touchActionsWrap.Visible = showTouch
	end
	updateResponsiveLayout()
end

local function syncModalDim()
	if modalDim then
		modalDim.Visible = HudController.isModalOpen()
	end
	updateTouchVisibility()
end

local function makeRankPips(parent: Instance, cur: number, maxR: number, pos: UDim2, accent: Color3)
	local wrap = Instance.new("Frame")
	wrap.BackgroundTransparency = 1
	wrap.Position = pos
	wrap.Size = UDim2.fromOffset(maxR * 12 + 4, 10)
	wrap.Parent = parent
	local ll = Instance.new("UIListLayout")
	ll.FillDirection = Enum.FillDirection.Horizontal
	ll.VerticalAlignment = Enum.VerticalAlignment.Center
	ll.Padding = UDim.new(0, 3)
	ll.Parent = wrap
	for i = 1, maxR do
		local pip = Instance.new("Frame")
		pip.Size = UDim2.fromOffset(9, 6)
		pip.BorderSizePixel = 0
		pip.BackgroundColor3 = if i <= cur then accent else C.Border
		pip.Parent = wrap
		UITheme.applyCorner(pip, 2)
	end
end

-- Forward declarations
local renderLobbyTab: () -> ()
local renderAtlasModal: () -> ()

local function updateLobbyHeader()
	if lobbyGoldLbl then lobbyGoldLbl.Text = tostring(math.floor(profile.gold or 0)) end
	if lobbyCrystalLbl then lobbyCrystalLbl.Text = tostring(math.floor(profile.crystals or 0)) end
	if lobbyKillsLbl then lobbyKillsLbl.Text = tostring(math.floor(profile.totalKills or 0)) end
	if lobbyTimeLbl then lobbyTimeLbl.Text = fmtTime(profile.bestTime or 0) end
	if lobbyTitleSubLbl then
		lobbyTitleSubLbl.Text = tr("◈  ЗАЛ ДОЗОРА  ·  НОЧНАЯ СТРАЖА И ВЫЖИВАНИЕ", "◈  VIGIL HALL  ·  NIGHT WATCH & SURVIVAL")
	end
	if langBtnLbl then
		langBtnLbl.Text = if lang == "RU" then "RU / EN" else "EN / RU"
	end
	local tabTitles: { [string]: { ru: string, en: string } } = {
		launch = { ru = "Ночной дозор", en = "Night Watch" },
		gold = { ru = "Прокачка (G)", en = "Upgrades (G)" },
		donate = { ru = "Алтарь и дары", en = "Altar & Gifts" },
		grimoire = { ru = "Устав и гримуар", en = "Field Guide" },
		hall = { ru = "Зал Славы", en = "Hall of Fame" },
		settings = { ru = "Настройки", en = "Settings" },
	}
	for id, entry in pairs(tabButtons) do
		local def = tabTitles[id]
		if def then
			entry.lbl.Text = tr(def.ru, def.en)
		end
	end
end

local function makeSectionHeader(parent: Instance, title: string, accent: Color3, order: number)
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, -6, 0, 26)
	f.LayoutOrder = order
	f.Parent = parent

	-- Forged diamond crest instead of plain bar
	local crestDia = Instance.new("Frame")
	crestDia.AnchorPoint = Vector2.new(0.5, 0.5)
	crestDia.BackgroundColor3 = accent
	crestDia.BorderSizePixel = 0
	crestDia.Position = UDim2.fromOffset(5, 12)
	crestDia.Size = UDim2.fromOffset(6, 6)
	crestDia.Rotation = 45
	crestDia.Parent = f

	UITheme.makeLabel(f, title, UDim2.new(1, -18, 1, 0), UDim2.fromOffset(15, 0), accent, 12, Enum.TextXAlignment.Left, F.Heading)

	local line = Instance.new("Frame")
	line.BackgroundColor3 = accent
	line.BackgroundTransparency = 0.42
	line.BorderSizePixel = 0
	line.Position = UDim2.new(0, 0, 1, -1)
	line.Size = UDim2.new(1, 0, 0, 1)
	line.Parent = f
	local lg = Instance.new("UIGradient")
	lg.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.62, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	lg.Parent = line
end

-- ============================================================================
-- SETTINGS, FIELD GUIDE & SUPPLY BUILDERS
-- ============================================================================
local function populateSettings(container: Instance, onRefresh: () -> ())
	local gm = graphicsMgr
	local st = (gm and gm.getSettings and gm.getSettings()) or {
		quality = "High", palette = "cinder", scanlines = false, bloom = true,
		damageNumbers = "all", particleScale = 1.0, screenShake = true, zoom = 72,
	}
	local vols = (audioMgr and audioMgr.getVolumes and audioMgr.getVolumes()) or { music = 0.55, sfx = 0.7 }

	local order = 1
	local function addRow(labelText: string, buttons: { { text: string, active: boolean?, color: Color3?, cb: () -> () } })
		order += 1
		local row = Instance.new("Frame")
		row.BackgroundColor3 = C.Surface
		row.BackgroundTransparency = 0.08
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, -6, 0, 42)
		row.LayoutOrder = order
		row.Parent = container
		UITheme.applyCorner(row, UITheme.Radii.Button)
		UITheme.applyBorder(row, C.Border, 1, 0)
		UITheme.makeLabel(row, labelText, UDim2.new(0.42, -12, 1, 0), UDim2.fromOffset(12, 0), C.TextPrimary, 12, Enum.TextXAlignment.Left, F.Body)

		local btnWrap = Instance.new("Frame")
		btnWrap.BackgroundTransparency = 1
		btnWrap.Position = UDim2.new(0.42, 0, 0.16, 0)
		btnWrap.Size = UDim2.new(0.58, -10, 0.68, 0)
		btnWrap.Parent = row
		local list = Instance.new("UIListLayout")
		list.FillDirection = Enum.FillDirection.Horizontal
		list.Padding = UDim.new(0, 6)
		list.HorizontalAlignment = Enum.HorizontalAlignment.Right
		list.VerticalAlignment = Enum.VerticalAlignment.Center
		list.Parent = btnWrap

		for _, def in ipairs(buttons) do
			local isAct = (def.active == true)
			local acc = def.color or (if isAct then C.Gold else C.TextSecondary)
			local charCount = utf8.len(def.text) or #def.text
			local wPx = math.max(56, math.min(104, charCount * 9 + 22))
			UITheme.makeButton(btnWrap, {
				text = def.text,
				size = UDim2.new(0, wPx, 1, 0),
				accent = acc,
				textColor = if isAct then acc else C.TextSecondary,
				bgColor = if isAct then Color3.fromRGB(36, 33, 28) else C.GlassDark,
				hoverBg = C.SurfaceHover,
				borderColor = if isAct then acc else C.Border,
				hoverBorder = acc,
				textSize = 11,
				font = F.Mono,
				onHoverClickSfx = sfxClick,
				onClick = function()
					def.cb()
					onRefresh()
				end,
			})
		end
	end

	local curQuality = if st.quality == "Low" or st.quality == "Medium" or st.quality == "High" then st.quality else "High"
	addRow(tr("Качество атмосферы и света", "Atmosphere & Lighting Quality"), {
		{ text = tr("Низкое", "Low"), active = curQuality == "Low", color = C.Teal, cb = function()
			if gm then gm.applyPreset("Low") end
			sendEvent("SetGraphicsQuality", { quality = "Low" })
		end },
		{ text = tr("Среднее", "Medium"), active = curQuality == "Medium", color = C.Gold, cb = function()
			if gm then gm.applyPreset("Medium") end
			sendEvent("SetGraphicsQuality", { quality = "Medium" })
		end },
		{ text = tr("Высокое", "High"), active = curQuality == "High", color = C.Gold, cb = function()
			if gm then gm.applyPreset("High") end
			sendEvent("SetGraphicsQuality", { quality = "High" })
		end },
	})
	addRow(tr("Цветовая палитра", "Color Palette"), {
		{ text = tr("Пепел", "Cinder"), active = st.palette == "cinder" or st.palette == "default", color = C.Gold, cb = function() if gm then gm.applySetting("palette", "cinder") end end },
		{ text = tr("Изумруд", "Emerald"), active = st.palette == "matrix", color = C.Teal, cb = function() if gm then gm.applySetting("palette", "matrix") end end },
		{ text = tr("Янтарь", "Amber"), active = st.palette == "amber", color = C.Amber, cb = function() if gm then gm.applySetting("palette", "amber") end end },
		{ text = tr("Багрянец", "Crimson"), active = st.palette == "crimson", color = C.Crimson, cb = function() if gm then gm.applySetting("palette", "crimson") end end },
	})
	addRow(tr("Свечение (Bloom)", "Ember Bloom"), {
		{ text = if st.bloom then tr("ВКЛ", "ON") else tr("ВЫКЛ", "OFF"), active = st.bloom, color = C.Gold, cb = function() if gm then gm.applySetting("bloom", not st.bloom) end end },
	})
	addRow(tr("Сканлайны", "Scanlines"), {
		{ text = if st.scanlines then tr("ВКЛ", "ON") else tr("ВЫКЛ", "OFF"), active = st.scanlines, color = C.Teal, cb = function() if gm then gm.applySetting("scanlines", not st.scanlines) end end },
	})
	addRow(tr("Числа урона", "Damage Numbers"), {
		{ text = tr("Все", "All"), active = st.damageNumbers == "all", cb = function() if gm then gm.applySetting("damageNumbers", "all") end end },
		{ text = tr("Криты", "Crits"), active = st.damageNumbers == "crits", cb = function() if gm then gm.applySetting("damageNumbers", "crits") end end },
		{ text = tr("Выкл", "Off"), active = st.damageNumbers == "off", cb = function() if gm then gm.applySetting("damageNumbers", "off") end end },
	})
	addRow(tr("Частицы и искры", "Particles & Embers"), {
		{ text = "100%", active = st.particleScale == 1.0, cb = function() if gm then gm.applySetting("particleScale", 1.0) end end },
		{ text = "50%", active = st.particleScale == 0.5, cb = function() if gm then gm.applySetting("particleScale", 0.5) end end },
		{ text = "0%", active = st.particleScale == 0.0, cb = function() if gm then gm.applySetting("particleScale", 0.0) end end },
	})
	addRow(tr("Тряска камеры", "Camera Shake"), {
		{ text = if st.screenShake then tr("ВКЛ", "ON") else tr("ВЫКЛ", "OFF"), active = st.screenShake, color = C.Gold, cb = function() if gm then gm.applySetting("screenShake", not st.screenShake) end end },
	})
	addRow(tr("Зум камеры [Колесо / C]", "Camera Zoom [Wheel / C]"), {
		{ text = tr("Вблизи", "Close"), active = (st.zoom or 72) <= 36, cb = function() if gm then gm.applySetting("zoom", 28) end end },
		{ text = tr("Средне", "Mid"), active = (st.zoom or 72) > 36 and (st.zoom or 72) < 60, cb = function() if gm then gm.applySetting("zoom", 48) end end },
		{ text = tr("Обзор", "Wide"), active = (st.zoom or 72) >= 60, cb = function() if gm then gm.applySetting("zoom", 74) end end },
	})
	addRow(string.format(tr("Музыка: %d%%", "Music: %d%%"), math.floor((vols.music or 0.5) * 100)), {
		{ text = "-15%", cb = function() if audioMgr then audioMgr.setMusicVolume(math.max(0, (vols.music or 0.5) - 0.15)) end end },
		{ text = "+15%", cb = function() if audioMgr then audioMgr.setMusicVolume(math.min(1, (vols.music or 0.5) + 0.15)) end end },
	})
	addRow(string.format(tr("Звуки (SFX): %d%%", "SFX Volume: %d%%"), math.floor((vols.sfx or 0.7) * 100)), {
		{ text = "-15%", cb = function() if audioMgr then audioMgr.setSfxVolume(math.max(0, (vols.sfx or 0.7) - 0.15)) end end },
		{ text = "+15%", cb = function() if audioMgr then audioMgr.setSfxVolume(math.min(1, (vols.sfx or 0.7) + 0.15)) end end },
	})
	addRow(tr("Язык интерфейса / Language", "Interface Language / Язык"), {
		{ text = "RU", active = lang == "RU", color = C.Gold, cb = function() lang = "RU"; Localization.setLanguage("RU"); updateLobbyHeader(); rebuildHotkeyLegend(); updateResponsiveLayout() end },
		{ text = "EN", active = lang == "EN", color = C.Gold, cb = function() lang = "EN"; Localization.setLanguage("EN"); updateLobbyHeader(); rebuildHotkeyLegend(); updateResponsiveLayout() end },
	})
end

local function populateFieldGuideAndGrimoire(container: Instance, startOrder: number): number
	local order = startOrder
	order += 1
	makeSectionHeader(container, tr("ПОЛЕВОЙ УСТАВ НОЧНОГО ДОЗОРА", "NIGHT WATCH FIELD GUIDE"), C.Teal, order)

	local techniques = {
		{
			icon = "slash",
			kRU = "[ЛКМ / 2x ЛКМ] Серповидный взмах и Перекрёстный выпад",
			kEN = "[LMB / 2x LMB] Crescent Slash & Crossing Lunge",
			dRU = "Наведите прицел и нажмите ЛКМ (или Пробел) для широкого рубящего удара. Быстрое двойное нажатие запускает Перекрёстный выпад (x1.75 урона + крит) в дополнение к авто-оружию.",
			dEN = "Aim your strike and press LMB (or Space) for a sweeping slash. Double-click quickly to queue an advancing Crossing Lunge (1.75x damage + crit) alongside your auto-weapons.",
		},
		{
			icon = "dash",
			kRU = "[SHIFT] Шаг сквозь тень (Рывок)  и  [J] Прыжок",
			kEN = "[SHIFT] Shadow Step (Dash)  &  [J] Jump",
			dRU = "Рывок даёт неуязвимость и призрачные силуэты, позволяя проходить сквозь ударные волны боссов. Прыжок (J) перепрыгивает ограды, лучи Оссуария и кольца Стража Колокола.",
			dEN = "Shadow Step grants brief invulnerability with fading afterimages. Jump (J) vaults low courtyard rails, floor lasers, and expanding boss shockwave rings.",
		},
		{
			icon = "beacon",
			kRU = "[E] Маяки-костры, Колокол  и  [G] Речной Атлас",
			kEN = "[E] Beacons, Watch Bell  &  [G] River Atlas",
			dRU = "Зажгите 3 маяка (+12% урона каждый), затем ударьте в Колокол Ратуши ради исцеления, сундука и битвы со Стражем. Отмечайте станции для постоянных баффов и перемещения в Атласе [G].",
			dEN = "Kindle 3 beacons (+12% Might each), then sound the Watchhouse Bell to heal, earn a chest, and challenge the Bell Warden. Chart stations for buffs and Fast Travel in the Atlas [G].",
		},
	}
	for _, tc in ipairs(techniques) do
		order += 1
		local card = Instance.new("Frame")
		card.BackgroundColor3 = C.Surface
		card.BackgroundTransparency = 0.08
		card.BorderSizePixel = 0
		card.Size = UDim2.new(1, -6, 0, 66)
		card.LayoutOrder = order
		card.Parent = container
		UITheme.applyCorner(card, UITheme.Radii.Card)
		UITheme.applyBorder(card, C.Border, 1, 0)

		local iconBox = UITheme.makeGlassPanel(card, UDim2.fromOffset(38, 38), UDim2.fromOffset(10, 14), 5, C.BorderSubtle, 0.05)
		IconRegistry.Mount(iconBox, tc.icon, 22, UDim2.fromScale(0.5, 0.5), C.Gold, Vector2.new(0.5, 0.5))

		UITheme.makeLabel(card, tr(tc.kRU, tc.kEN), UDim2.new(1, -66, 0, 20), UDim2.fromOffset(58, 7), C.Gold, 12, Enum.TextXAlignment.Left, F.Heading)
		UITheme.makeLabel(card, tr(tc.dRU, tc.dEN), UDim2.new(1, -66, 0, 34), UDim2.fromOffset(58, 27), C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Body)
	end

	order += 1
	makeSectionHeader(container, tr("ГРИМУАР ЭВОЛЮЦИЙ ОРУЖИЯ (8 РЕЦЕПТОВ)", "WEAPON EVOLUTION GRIMOIRE (8 RECIPES)"), C.Gold, order)
	for _, wId in ipairs(WeaponConfig.WeaponOrder) do
		local w = WeaponConfig.Weapons[wId]
		local p = w and w.catalystPassiveId and WeaponConfig.Passives[w.catalystPassiveId]
		local evo = w and w.evoId and WeaponConfig.Evolutions[w.evoId]
		if w and p and evo then
			order += 1
			local evoCol = UITheme.getAccent(evo.id, evo.colorHex, C.Gold)
			local wCol = UITheme.getAccent(w.id, w.colorHex, C.Teal)
			local pCol = UITheme.getAccent(p.id, p.colorHex, C.TextPrimary)

			local card = Instance.new("Frame")
			card.BackgroundColor3 = C.Surface
			card.BackgroundTransparency = 0.06
			card.BorderSizePixel = 0
			card.Size = UDim2.new(1, -6, 0, 60)
			card.LayoutOrder = order
			card.Parent = container
			UITheme.applyCorner(card, UITheme.Radii.Card)
			UITheme.applyBorder(card, C.Border, 1, 0)
			UITheme.applyStoneGradient(card)
			UITheme.addGothicFiligree(card, C.BorderGold, false, false)

			-- Visual formula strip: [W icon] + [P icon] -> [Evo icon]
			local wBox = UITheme.makeGlassPanel(card, UDim2.fromOffset(30, 30), UDim2.fromOffset(10, 15), 4, wCol, 0.1)
			IconRegistry.Mount(wBox, w.id, 18, UDim2.fromScale(0.5, 0.5), wCol, Vector2.new(0.5, 0.5))
			UITheme.makeLabel(card, "+", UDim2.fromOffset(14, 30), UDim2.fromOffset(42, 15), C.TextSecondary, 14, Enum.TextXAlignment.Center, F.Mono)
			local pBox = UITheme.makeGlassPanel(card, UDim2.fromOffset(30, 30), UDim2.fromOffset(58, 15), 4, pCol, 0.1)
			IconRegistry.Mount(pBox, p.id, 18, UDim2.fromScale(0.5, 0.5), pCol, Vector2.new(0.5, 0.5))
			UITheme.makeLabel(card, "->", UDim2.fromOffset(20, 30), UDim2.fromOffset(90, 15), C.Gold, 12, Enum.TextXAlignment.Center, F.Mono)
			local eBox = UITheme.makeGlassPanel(card, UDim2.fromOffset(34, 34), UDim2.fromOffset(112, 13), 4, C.Gold, 0.05)
			IconRegistry.Mount(eBox, evo.id, 22, UDim2.fromScale(0.5, 0.5), evoCol, Vector2.new(0.5, 0.5))

			local formulaTxt = string.format("%s Lv.8  +  %s  =  %s", tr(w.titleRU, w.titleEN), tr(p.titleRU, p.titleEN), tr(evo.titleRU, evo.titleEN))
			UITheme.makeLabel(card, formulaTxt, UDim2.new(1, -166, 0, 20), UDim2.fromOffset(158, 8), evoCol, 12, Enum.TextXAlignment.Left, F.Heading)
			UITheme.makeLabel(card, tr(evo.descRU, evo.descEN), UDim2.new(1, -166, 0, 26), UDim2.fromOffset(158, 29), C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Body)
		end
	end
	return order
end

local function populateDonateCards(container: Instance, startOrder: number, onlyInRun: boolean): number
	local order = startOrder
	local restricted = (profile.policyRestricted == true)

	local function addGroup(headerRU: string, headerEN: string, color: Color3, kindFilter: string)
		order += 1
		makeSectionHeader(container, tr(headerRU, headerEN), color, order)
		for _, sku in ipairs(UpgradeAndShopConfig.ShopItemOrder) do
			local item = UpgradeAndShopConfig.ShopItems[sku]
			if item and item.kind == kindFilter then
				if onlyInRun and (kindFilter ~= "drop" and kindFilter ~= "mob_donate") then
					continue
				end
				order += 1
				local acc = UITheme.getAccent(item.id, item.colorHex, color)
				local card = Instance.new("Frame")
				card.BackgroundColor3 = C.Surface
				card.BackgroundTransparency = 0.06
				card.BorderSizePixel = 0
				card.Size = UDim2.new(1, -6, 0, if item.odds then 84 else 64)
				card.LayoutOrder = order
				card.Parent = container
				UITheme.applyCorner(card, UITheme.Radii.Card)
				UITheme.applyBorder(card, C.Border, 1, 0)
				UITheme.applyStoneGradient(card)
				UITheme.addGothicFiligree(card, acc, false, false)

				local icBox = UITheme.makeGlassPanel(card, UDim2.fromOffset(38, 38), UDim2.fromOffset(10, 13), 5, acc, 0.1)
				IconRegistry.Mount(icBox, item.id, 22, UDim2.fromScale(0.5, 0.5), acc, Vector2.new(0.5, 0.5))

				UITheme.makeLabel(card, cleanTitle(tr(item.titleRU, item.titleEN)), UDim2.new(0.68, -60, 0, 22), UDim2.fromOffset(58, 6), acc, 13, Enum.TextXAlignment.Left, F.Heading)
				UITheme.makeLabel(card, tr(item.descRU, item.descEN), UDim2.new(0.68, -60, 0, 28), UDim2.fromOffset(58, 28), C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Body)

				if item.odds then
					local oddsParts = {}
					for _, o in ipairs(item.odds) do
						table.insert(oddsParts, tr(o.labelRU, o.labelEN) .. ": " .. tostring(o.pct) .. "%")
					end
					UITheme.makeLabel(card, tr("Шансы: ", "Odds: ") .. table.concat(oddsParts, " | "), UDim2.new(0.68, -60, 0, 18), UDim2.fromOffset(58, 58), C.Gold, 10, Enum.TextXAlignment.Left, F.Mono)
				end
				local owned = (item.kind == "pass" and profile.ownedPasses and profile.ownedPasses[item.id] == true)
				if owned then
					UITheme.makeButton(card, {
						text = tr("АКТИВНО", "OWNED"),
						size = UDim2.new(0.26, -10, 0, 32),
						pos = UDim2.new(0.73, 0, 0.5, -16),
						accent = C.Teal,
						textColor = C.Teal,
						bgColor = Color3.fromRGB(20, 34, 34),
						hoverBg = Color3.fromRGB(20, 34, 34),
						borderColor = C.Teal,
						iconObj = IconRegistry.Get("check", 12, C.Teal),
						textSize = 11,
					})
				else
					local yTop = if item.crystalPrice then 8 else 16
					if not (item.isRandom and restricted) then
						local priceTxt = if item.robloxId == 0 then ("TEST / " .. tostring(item.studioPriceRobux or 49) .. " R$") else (tostring(item.studioPriceRobux or 49) .. " R$")
						UITheme.makeButton(card, {
							text = priceTxt,
							size = UDim2.new(0.26, -10, 0, 26),
							pos = UDim2.new(0.73, 0, 0, yTop),
							accent = acc,
							textColor = C.TextPrimary,
							borderColor = acc,
							textSize = 11,
							onHoverClickSfx = sfxClick,
							onClick = function()
								sendEvent("DonatePurchase", { skuId = item.id, useCrystals = false })
							end,
						})
					else
						UITheme.makeLabel(card, tr("Ограничено PolicyService", "PolicyService Restricted"), UDim2.new(0.26, -10, 0, 22), UDim2.new(0.73, 0, 0, yTop), C.Crimson, 10, Enum.TextXAlignment.Center, F.Mono)
					end
					if item.crystalPrice and item.crystalPrice > 0 then
						UITheme.makeButton(card, {
							text = tostring(item.crystalPrice),
							size = UDim2.new(0.26, -10, 0, 24),
							pos = UDim2.new(0.73, 0, 0, yTop + 30),
							accent = C.Violet,
							textColor = C.Violet,
							borderColor = C.Violet,
							iconObj = IconRegistry.Get("crystal", 12, C.Violet),
							textSize = 11,
							onHoverClickSfx = sfxClick,
							onClick = function()
								sendEvent("DonatePurchase", { skuId = item.id, useCrystals = true })
							end,
						})
					end
				end
			end
		end
	end

	addGroup("ПРИЗЫВ МОБОВ И БОССОВ (РЕЖИССЁР)", "MOB & BOSS DIRECTOR", C.Violet, "mob_donate")
	addGroup("СНАБЖЕНИЕ НА АРЕНУ", "IN-RUN SUPPLY DROPS", C.Teal, "drop")
	if not onlyInRun then
		addGroup("ПРИВИЛЕГИИ (GAMEPASSES)", "PERMANENT GAMEPASSES", C.Gold, "pass")
		addGroup("НАБОРЫ ЗОЛОТА И КРИСТАЛЛОВ", "CURRENCY PACKS", C.Sage, "currency")
	end
	return order
end

-- ============================================================================
-- VIGIL HALL (LOBBY) RENDERER
-- ============================================================================
local function rebuildPinnedLaunchBar()
	if not lobbyFooterBar then return end
	clearContent(lobbyFooterBar)

	local showBar = (activeTab == "launch")
	lobbyFooterBar.Visible = showBar
	if lobbyContent then
		lobbyContent.Size = if showBar then UDim2.fromOffset(926, 444) else UDim2.fromOffset(926, 514)
	end
	if not showBar then return end

	local leftToggles = Instance.new("Frame")
	leftToggles.BackgroundTransparency = 1
	leftToggles.Position = UDim2.fromOffset(10, 10)
	leftToggles.Size = UDim2.fromOffset(570, 38)
	leftToggles.Parent = lobbyFooterBar
	local tl = Instance.new("UIListLayout")
	tl.FillDirection = Enum.FillDirection.Horizontal
	tl.VerticalAlignment = Enum.VerticalAlignment.Center
	tl.Padding = UDim.new(0, 8)
	tl.Parent = leftToggles

	local function addModeToggle(active: boolean, labelTxt: string, accent: Color3, cb: () -> ())
		UITheme.makeButton(leftToggles, {
			text = labelTxt,
			size = UDim2.fromOffset(182, 36),
			accent = accent,
			textColor = if active then accent else C.TextSecondary,
			bgColor = if active then Color3.fromRGB(30, 32, 38) else C.Surface,
			hoverBg = C.SurfaceHover,
			borderColor = if active then accent else C.Border,
			iconObj = if active then IconRegistry.Get("check", 12, accent) else nil,
			textSize = 11,
			font = F.Mono,
			onHoverClickSfx = sfxClick,
			onClick = cb,
		})
	end

	addModeToggle(optHyper, tr("ГИПЕР x1.8 (+50% G)", "HYPER x1.8 (+50% G)"), C.Gold, function() optHyper = not optHyper; rebuildPinnedLaunchBar() end)
	addModeToggle(optEndless, tr("БЕСКОНЕЧНЫЙ ДОЗОР", "ENDLESS VIGIL"), C.Violet, function() optEndless = not optEndless; rebuildPinnedLaunchBar() end)
	addModeToggle(optCoop, tr("КООП-ДОЗОР", "CO-OP WATCH"), C.Teal, function() optCoop = not optCoop; rebuildPinnedLaunchBar() end)

	-- Prominent Gold Primary Action Button — always visible without scrolling!
	UITheme.makeButton(lobbyFooterBar, {
		text = tr("НАЧАТЬ ДОЗОР", "BEGIN NIGHT WATCH"),
		size = UDim2.fromOffset(316, 40),
		pos = UDim2.new(1, -326, 0.5, -20),
		accent = C.GoldBright,
		textColor = C.TextDark,
		bgColor = C.Gold,
		hoverBg = C.GoldBright,
		borderColor = C.GoldBright,
		hoverBorder = C.White,
		iconObj = IconRegistry.Get("slash", 16, C.TextDark),
		textSize = 13,
		font = F.Heading,
		onHoverClickSfx = sfxClick,
		onClick = function()
			sendEvent("StartRun", { heroId = selectedHero, stageId = selectedStage, hyper = optHyper, endless = optEndless, coop = optCoop })
		end,
	})
end

renderLobbyTab = function()
	if not lobbyContent then return end
	cleanupLobbyPortraits()
	clearContent(lobbyContent)
	updateLobbyHeader()
	rebuildPinnedLaunchBar()

	for id, entry in pairs(tabButtons) do
		local act = (id == activeTab)
		entry.btn.BackgroundColor3 = if act then Color3.fromRGB(38, 32, 24) else C.Surface
		entry.stroke.Color = if act then C.BorderGold else C.Border
		entry.lbl.TextColor3 = if act then C.GoldBright else C.TextPrimary
		entry.activeBar.Visible = act
		IconRegistry.SetTint(entry.icon, if act then C.GoldBright else C.TextSecondary)
	end

	local order = 0
	if activeTab == "launch" then
		order += 1
		local heroCount = #GameConfig.HeroOrder
		makeSectionHeader(lobbyContent, tr("ВЫБОР СТРАЖА ДОЗОРА (" .. tostring(heroCount) .. " ГЕРОЕВ)", "SELECT VIGIL WARDEN (" .. tostring(heroCount) .. " HEROES)"), C.Gold, order)

		order += 1
		local heroRows = math.max(1, math.ceil(heroCount / 3))
		local heroGrid = Instance.new("Frame")
		heroGrid.BackgroundTransparency = 1
		heroGrid.Size = UDim2.new(1, -6, 0, heroRows * 132 + math.max(0, heroRows - 1) * 8 + 4)
		heroGrid.LayoutOrder = order
		heroGrid.Parent = lobbyContent
		local hg = Instance.new("UIGridLayout")
		hg.CellSize = UDim2.new(0.326, -4, 0, 132)
		hg.CellPadding = UDim2.fromOffset(8, 8)
		hg.Parent = heroGrid

		for _, hId in ipairs(GameConfig.HeroOrder) do
			local h = GameConfig.Heroes[hId]
			local unlocked = (profile.unlockedHeroes and profile.unlockedHeroes[hId] == true)
			local isSel = (selectedHero == hId)
			local acc = UITheme.getAccent(hId, h.colorHex, C.Teal)

			local card = Instance.new("Frame")
			card.BackgroundColor3 = if isSel then Color3.fromRGB(32, 29, 28) else C.Surface
			card.BackgroundTransparency = 0.05
			card.BorderSizePixel = 0
			card.Parent = heroGrid
			UITheme.applyCorner(card, UITheme.Radii.Card)
			UITheme.applyBorder(card, if isSel then C.BorderGold else C.Border, if isSel then 1.25 else 1, 0)
			UITheme.applyStoneGradient(card)
			UITheme.addGothicFiligree(card, if isSel then C.BorderGold else C.Border, isSel, false)

			local equippedSkin = if profile.EquippedSkins then profile.EquippedSkins[hId] else nil
			local equippedSkinDef = if equippedSkin and equippedSkin ~= "" then SkinRegistry.Get(equippedSkin) else nil
			local skinRarityMeta = if equippedSkinDef then ItemRegistry.GetRarityMeta(equippedSkinDef.Rarity) else nil
			local portraitAcc = if equippedSkinDef then Color3.fromHex(equippedSkinDef.AccentHex) else acc

			-- Dedicated Portrait Container (displays equipped skin silhouette & rarity glow!)
			local portraitBox = Instance.new("Frame")
			portraitBox.Name = "PortraitSlot"
			portraitBox.BackgroundColor3 = C.GlassDark
			portraitBox.BackgroundTransparency = 0.04
			portraitBox.BorderSizePixel = 0
			portraitBox.Position = UDim2.fromOffset(8, 8)
			portraitBox.Size = UDim2.fromOffset(58, 68)
			portraitBox.ClipsDescendants = true
			portraitBox.Parent = card
			UITheme.applyCorner(portraitBox, 4)
			UITheme.applyBorder(portraitBox, if skinRarityMeta then skinRarityMeta.Color3 elseif isSel then C.Gold else acc, if skinRarityMeta then 1.4 else 1, if isSel or skinRarityMeta then 0 else 0.35)

			-- Soft inner accent glow strip at bottom of portrait frame
			local pGlow = Instance.new("Frame")
			pGlow.BackgroundColor3 = portraitAcc
			pGlow.BackgroundTransparency = if equippedSkinDef then 0.72 else 0.84
			pGlow.BorderSizePixel = 0
			pGlow.Position = UDim2.fromScale(0, 0.72)
			pGlow.Size = UDim2.fromScale(1, 0.28)
			pGlow.Parent = portraitBox

			local unlockedSkinsCount, totalSkinsCount = SkinRegistry.CountUnlockedForHero(hId, profile.UnlockedSkins)
			if heroPortraitProvider then
				local cleanup = heroPortraitProvider(hId, portraitBox, portraitAcc, equippedSkin)
				if cleanup then table.insert(lobbyPortraitCleanups, cleanup) end
			else
				IconRegistry.Mount(portraitBox, hId, 36, UDim2.fromScale(0.5, 0.48), portraitAcc, Vector2.new(0.5, 0.5))
			end

			UITheme.makeLabel(card, cleanTitle(tr(h.titleRU, h.titleEN)), UDim2.new(1, -78, 0, 18), UDim2.fromOffset(74, 6), if equippedSkinDef then portraitAcc else acc, 13, Enum.TextXAlignment.Left, F.Heading)
			local roleOrSkinTxt = if equippedSkinDef then ("◈ " .. tr(equippedSkinDef.TitleRU, equippedSkinDef.TitleEN)) else tr(h.roleRU, h.roleEN)
			local roleOrSkinCol = if skinRarityMeta then skinRarityMeta.Color3 else C.Gold
			UITheme.makeLabel(card, roleOrSkinTxt, UDim2.new(1, -78, 0, 13), UDim2.fromOffset(74, 24), roleOrSkinCol, 10, Enum.TextXAlignment.Left, F.Mono)
			UITheme.makeLabel(card, tr(h.descRU, h.descEN), UDim2.new(1, -78, 0, 34), UDim2.fromOffset(74, 38), C.TextSecondary, 10, Enum.TextXAlignment.Left, F.Body)
			local cdStatsTxt = string.format(
				tr("ОЗ %d · Рывок %.1fс · Удар %.1fс", "HP %d · Dash %.1fs · Hit %.1fs"),
				h.maxHp or 100,
				h.dashCooldown or 4.0,
				h.slashCooldown or 3.0
			)
			UITheme.makeLabel(card, cdStatsTxt, UDim2.new(1, -16, 0, 14), UDim2.fromOffset(8, 80), C.Teal, 10, Enum.TextXAlignment.Left, F.Mono)

			local btnTxt = tr("ВЫБРАТЬ", "SELECT")
			local btnAcc = C.Teal
			local btnBg = C.GlassDark
			local btnIcon: GuiObject? = nil
			if isSel then
				btnTxt = tr("ВЫБРАНО", "SELECTED")
				btnAcc = C.Gold
				btnBg = Color3.fromRGB(38, 34, 26)
				btnIcon = IconRegistry.Get("check", 12, C.Gold)
			elseif not unlocked then
				if h.unlockType == "gold" then
					btnTxt = tr("КУПИТЬ ", "UNLOCK ") .. tostring(h.cost) .. " G"
					btnAcc = C.Gold
					btnIcon = IconRegistry.Get("gold", 12, C.Gold)
				else
					btnTxt = tr("ОТКР. ", "UNLOCK ") .. tostring(h.crystalCost)
					btnAcc = C.Violet
					btnIcon = IconRegistry.Get("crystal", 12, C.Violet)
				end
			end

			UITheme.makeButton(card, {
				text = btnTxt,
				size = UDim2.new(0.58, -10, 0, 26),
				pos = UDim2.new(0, 8, 1, -33),
				accent = btnAcc,
				textColor = if isSel then C.Gold elseif unlocked then C.TextPrimary else btnAcc,
				bgColor = btnBg,
				borderColor = if isSel then C.Gold else C.Border,
				hoverBorder = btnAcc,
				iconObj = btnIcon,
				textSize = 10,
				font = F.Mono,
				onHoverClickSfx = sfxClick,
				onClick = function()
					if unlocked then
						selectedHero = hId
						if worldRenderer and worldRenderer.setPreviewHero then
							worldRenderer.setPreviewHero(hId, equippedSkin)
						end
						renderLobbyTab()
					else
						sendEvent("UnlockHero", { heroId = hId })
					end
				end,
			})
			UITheme.makeButton(card, {
				text = string.format(tr("Облики %d/%d", "Skins %d/%d"), unlockedSkinsCount, totalSkinsCount),
				size = UDim2.new(0.40, -10, 0, 26),
				pos = UDim2.new(0.60, 2, 1, -33),
				accent = C.Violet,
				textColor = if equippedSkin then C.GoldBright else C.TextSecondary,
				bgColor = C.GlassDark,
				borderColor = if equippedSkin then C.Gold else C.Border,
				textSize = 10,
				font = F.Mono,
				onHoverClickSfx = sfxClick,
				onClick = function()
					if skinWardrobe then skinWardrobe.Open(hId, profile, lang) end
				end,
			})
		end

		order += 1
		makeSectionHeader(lobbyContent, tr("ВЫБОР ОКРУГА ДОЗОРА (4 ЭТАПА)", "SELECT WATCH DISTRICT (4 STAGES)"), C.Teal, order)

		order += 1
		local stGrid = Instance.new("Frame")
		stGrid.BackgroundTransparency = 1
		stGrid.Size = UDim2.new(1, -6, 0, 174)
		stGrid.LayoutOrder = order
		stGrid.Parent = lobbyContent
		local sg = Instance.new("UIGridLayout")
		sg.CellSize = UDim2.new(0.492, -4, 0, 82)
		sg.CellPadding = UDim2.fromOffset(8, 8)
		sg.Parent = stGrid

		for _, sId in ipairs(GameConfig.StageOrder) do
			local st = GameConfig.Stages[sId]
			local unlocked = (profile.unlockedStages and profile.unlockedStages[sId] == true)
			local isSel = (selectedStage == sId)
			local acc = UITheme.getAccent(sId, st.colorHex, C.Gold)

			local card = Instance.new("Frame")
			card.BackgroundColor3 = if isSel then Color3.fromRGB(32, 29, 28) else C.Surface
			card.BackgroundTransparency = 0.05
			card.BorderSizePixel = 0
			card.Parent = stGrid
			UITheme.applyCorner(card, UITheme.Radii.Card)
			UITheme.applyBorder(card, if isSel then C.BorderGold else C.Border, if isSel then 1.25 else 1, 0)
			UITheme.applyStoneGradient(card)
			UITheme.addGothicFiligree(card, if isSel then C.BorderGold else C.Border, isSel, false)

			UITheme.makeLabel(card, tr(st.titleRU, st.titleEN), UDim2.new(0.68, -10, 0, 20), UDim2.fromOffset(10, 6), acc, 12, Enum.TextXAlignment.Left, F.Heading)
			UITheme.makeLabel(card, tr(st.descRU, st.descEN), UDim2.new(0.68, -10, 0, 32), UDim2.fromOffset(10, 26), C.TextSecondary, 10, Enum.TextXAlignment.Left, F.Body)
			UITheme.makeLabel(card, string.format("Gold x%.2f  |  XP x%.2f", st.goldMult, st.xpMult), UDim2.new(0.68, -10, 0, 16), UDim2.fromOffset(10, 60), C.Gold, 10, Enum.TextXAlignment.Left, F.Mono)

			local bTxt = if isSel then tr("АКТИВЕН", "ACTIVE") elseif unlocked then tr("ВЫБРАТЬ", "SELECT") else (tostring(st.unlockGold) .. " G")
			local bAcc = if isSel then C.Gold elseif unlocked then C.Teal else C.Gold
			UITheme.makeButton(card, {
				text = bTxt,
				size = UDim2.new(0.28, -8, 0, 32),
				pos = UDim2.new(0.71, 0, 0.5, -16),
				accent = bAcc,
				textColor = if isSel then C.Gold else C.TextPrimary,
				bgColor = if isSel then Color3.fromRGB(38, 34, 26) else C.GlassDark,
				borderColor = if isSel then C.Gold else C.Border,
				iconObj = if isSel then IconRegistry.Get("check", 12, C.Gold) elseif not unlocked then IconRegistry.Get("lock", 12, C.Gold) else nil,
				textSize = 11,
				onHoverClickSfx = sfxClick,
				onClick = function()
					if unlocked then
						selectedStage = sId
						renderLobbyTab()
					else
						sendEvent("UnlockStage", { stageId = sId })
					end
				end,
			})
		end

		-- Stage 6: 3 Rotating UTC Daily Watch Trials ("Испытания Дозора") + Urn Charge Strip
		local dt = profile.DailyTrials
		if type(dt) == "table" and type(dt.Items) == "table" and #dt.Items > 0 then
			order += 1
			local urnCharge = math.clamp(math.floor(tonumber(profile.UrnCharge or profile.urnCharge) or 0), 0, 99)
			local ashKeys = math.floor(tonumber(profile.Keys and profile.Keys.AshUrn) or 0)
			makeSectionHeader(
				lobbyContent,
				string.format(tr("ИСПЫТАНИЯ ДОЗОРА (24ч UTC)  ·  ПЕПЕЛ УРНЫ: %d/100  ·  КЛЮЧИ: %d", "WATCH TRIALS (24h UTC)  ·  URN ASH: %d/100  ·  KEYS: %d"), urnCharge, ashKeys),
				C.Gold,
				order
			)

			order += 1
			local trialsWrap = Instance.new("Frame")
			trialsWrap.Name = "DailyWatchTrialsWrap"
			trialsWrap.BackgroundTransparency = 1
			trialsWrap.Size = UDim2.new(1, -6, 0, 128)
			trialsWrap.LayoutOrder = order
			trialsWrap.Parent = lobbyContent

			local allDone = true
			for _, trItem in ipairs(dt.Items) do
				if (trItem.progress or 0) < (trItem.target or 1) then
					allDone = false
					break
				end
			end

			local tGrid = Instance.new("Frame")
			tGrid.BackgroundTransparency = 1
			tGrid.Size = UDim2.new(1, 0, 0, 86)
			tGrid.Position = UDim2.fromOffset(0, 0)
			tGrid.Parent = trialsWrap
			local tgl = Instance.new("UIGridLayout")
			tgl.CellSize = UDim2.new(0.326, -4, 0, 84)
			tgl.CellPadding = UDim2.fromOffset(8, 0)
			tgl.Parent = tGrid

			for _, trItem in ipairs(dt.Items) do
				local cur = math.floor(tonumber(trItem.progress) or 0)
				local tgt = math.max(1, math.floor(tonumber(trItem.target) or 1))
				local done = (cur >= tgt)
				local claimed = (trItem.claimed == true)

				local tc = Instance.new("Frame")
				tc.BackgroundColor3 = if claimed then Color3.fromRGB(18, 26, 26) elseif done then Color3.fromRGB(36, 30, 18) else C.Surface
				tc.BackgroundTransparency = 0.05
				tc.BorderSizePixel = 0
				tc.Parent = tGrid
				UITheme.applyCorner(tc, UITheme.Radii.Card)
				UITheme.applyBorder(tc, if claimed then C.Teal elseif done then C.GoldBright else C.Border, if done and not claimed then 1.5 else 1, 0)
				UITheme.applyStoneGradient(tc)
				UITheme.addGothicFiligree(tc, if claimed then C.Teal elseif done then C.GoldBright else C.Border, done, false)

				UITheme.makeLabel(tc, tr(trItem.titleRU or trItem.id, trItem.titleEN or trItem.id), UDim2.new(1, -16, 0, 18), UDim2.fromOffset(8, 6), if done then C.GoldBright else C.TextPrimary, 11, Enum.TextXAlignment.Left, F.Heading)
				UITheme.makeLabel(tc, string.format("+%d G · +%d %s", trItem.rewardGold or 400, trItem.rewardUrn or 30, tr("Пепла", "Ash")), UDim2.new(0.60, 0, 0, 14), UDim2.fromOffset(8, 25), C.Amber, 9, Enum.TextXAlignment.Left, F.Mono)
				UITheme.makeLabel(tc, string.format("%d / %d", math.min(cur, tgt), tgt), UDim2.new(0.36, -8, 0, 14), UDim2.new(0.64, 0, 0, 25), if done then C.Teal else C.TextSecondary, 10, Enum.TextXAlignment.Right, F.Mono)

				local barBg = Instance.new("Frame")
				barBg.BackgroundColor3 = C.ObsidianDeep
				barBg.BorderSizePixel = 0
				barBg.Position = UDim2.fromOffset(8, 43)
				barBg.Size = UDim2.new(1, -16, 0, 6)
				barBg.ClipsDescendants = true
				barBg.Parent = tc
				UITheme.applyCorner(barBg, 3)
				local barFill = Instance.new("Frame")
				barFill.BackgroundColor3 = if claimed then C.Teal elseif done then C.GoldBright else C.Gold
				barFill.BorderSizePixel = 0
				barFill.Size = UDim2.fromScale(math.clamp(cur / tgt, 0, 1), 1)
				barFill.Parent = barBg
				UITheme.applyCorner(barFill, 3)
				UITheme.decorateProgressBar(barBg, barFill, Color3.fromRGB(255, 240, 194), Color3.fromRGB(152, 110, 44), C.Border)

				local btnTxt = if claimed then tr("✓ ПОЛУЧЕНО", "✓ CLAIMED") elseif done then tr("ЗАБРАТЬ", "CLAIM") else tr("В ПРОЦЕССЕ", "ACTIVE")
				UITheme.makeButton(tc, {
					text = btnTxt,
					size = UDim2.new(1, -16, 0, 22),
					pos = UDim2.new(0, 8, 1, -28),
					accent = if claimed then C.Teal elseif done then C.GoldBright else C.BorderSubtle,
					bgColor = if done and not claimed then C.Gold else C.GlassDark,
					textColor = if done and not claimed then C.TextDark elseif claimed then C.Teal else C.TextMuted,
					textSize = 10,
					font = F.Mono,
					onHoverClickSfx = sfxClick,
					onClick = function()
						if done and not claimed then
							sendEvent("ClaimDailyTrial", { trialId = trItem.id })
						end
					end,
				})
			end

			local bonusClaimed = (dt.BonusClaimed == true)
			local bonusBtnTxt = if bonusClaimed
				then tr("✓ БОНУС 3/3 ПОЛУЧЕН (+1 КЛЮЧ УРНЫ · +15 ❖)", "✓ 3/3 BONUS CLAIMED (+1 ASH KEY · +15 ❖)")
				elseif allDone then tr("ЗАБРАТЬ БОНУС 3/3: +1 КЛЮЧ УРНЫ · +15 ❖", "CLAIM 3/3 BONUS: +1 ASH KEY · +15 ❖")
				else tr("Бонус за все 3 испытания: +1 Ключ Урны · +15 ❖", "Complete all 3 Watch Trials: +1 Ash Key · +15 ❖")
			UITheme.makeButton(trialsWrap, {
				text = bonusBtnTxt,
				size = UDim2.new(1, 0, 0, 32),
				pos = UDim2.fromOffset(0, 92),
				accent = if bonusClaimed then C.Teal elseif allDone then C.GoldBright else C.Border,
				bgColor = if allDone and not bonusClaimed then C.Gold else C.Surface,
				textColor = if allDone and not bonusClaimed then C.TextDark elseif bonusClaimed then C.Teal else C.TextSecondary,
				textSize = 11,
				font = F.Heading,
				onHoverClickSfx = sfxClick,
				onClick = function()
					if allDone and not bonusClaimed then
						sendEvent("ClaimDailyTrialsBonus", {})
					end
				end,
			})
		end

	elseif activeTab == "gold" then
		order += 1
		makeSectionHeader(lobbyContent, tr("БЕСПЛАТНАЯ МЕТА-ПРОКАЧКА (ЗОЛОТО)", "FREE META-UPGRADES (GOLD)"), C.Gold, order)
		local totalSpent = UpgradeAndShopConfig.calcTotalGoldSpent(profile.goldUpgrades)
		order += 1
		local refBtn = UITheme.makeButton(lobbyContent, {
			text = string.format(tr("СБРОСИТЬ ВСЁ — 100%% ВОЗВРАТ (+%d G)", "REFUND ALL — 100%% RETURN (+%d G)"), totalSpent),
			size = UDim2.new(1, -6, 0, 36),
			accent = C.Gold,
			textColor = C.Gold,
			borderColor = C.BorderGold,
			iconObj = IconRegistry.Get("reroll", 14, C.Gold),
			textSize = 12,
			onHoverClickSfx = sfxClick,
			onClick = function() sendEvent("RefundGoldUpgrades", {}) end,
		})
		refBtn.LayoutOrder = order

		local totalRanks = UpgradeAndShopConfig.countTotalGoldRanks(profile.goldUpgrades)
		for _, id in ipairs(UpgradeAndShopConfig.GoldUpgradeOrder) do
			local cfg = UpgradeAndShopConfig.GoldUpgrades[id]
			if cfg then
				order += 1
				local cur = math.floor(tonumber(profile.goldUpgrades and profile.goldUpgrades[id]) or 0)
				local cost = UpgradeAndShopConfig.getGoldUpgradeCost(id, cur, totalRanks)
				local acc = UITheme.getAccent(id, cfg.colorHex, C.Gold)

				local row = Instance.new("Frame")
				row.BackgroundColor3 = C.Surface
				row.BackgroundTransparency = 0.08
				row.BorderSizePixel = 0
				row.Size = UDim2.new(1, -6, 0, 54)
				row.LayoutOrder = order
				row.Parent = lobbyContent
				UITheme.applyCorner(row, UITheme.Radii.Card)
				UITheme.applyBorder(row, C.Border, 1, 0)

				local icBox = UITheme.makeGlassPanel(row, UDim2.fromOffset(34, 34), UDim2.fromOffset(10, 10), 4, acc, 0.1)
				IconRegistry.Mount(icBox, id, 20, UDim2.fromScale(0.5, 0.5), acc, Vector2.new(0.5, 0.5))

				UITheme.makeLabel(row, tr(cfg.titleRU, cfg.titleEN), UDim2.new(0.42, 0, 0, 20), UDim2.fromOffset(54, 6), acc, 13, Enum.TextXAlignment.Left, F.Heading)
				makeRankPips(row, cur, cfg.maxRank, UDim2.fromOffset(54 + 195, 11), acc)
				UITheme.makeLabel(row, tr(cfg.descRU, cfg.descEN), UDim2.new(0.68, -56, 0, 20), UDim2.fromOffset(54, 28), C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Body)

				local isMax = (cur >= cfg.maxRank)
				UITheme.makeButton(row, {
					text = if isMax then tr("МАКС", "MAX") else (tostring(cost) .. " G"),
					size = UDim2.new(0.24, -10, 0, 32),
					pos = UDim2.new(0.75, 0, 0.5, -16),
					accent = if isMax then C.Teal else C.Gold,
					textColor = if isMax then C.Teal else C.Gold,
					borderColor = if isMax then C.Teal else C.Border,
					iconObj = if isMax then IconRegistry.Get("check", 12, C.Teal) else IconRegistry.Get("gold", 12, C.Gold),
					textSize = 11,
					onHoverClickSfx = sfxClick,
					onClick = function()
						if not isMax then sendEvent("BuyGoldUpgrade", { upgradeId = id }) end
					end,
				})
			end
		end

	elseif activeTab == "donate" then
		order += 1
		makeSectionHeader(lobbyContent, tr("АЛТАРЬ ВОЗВЫШЕНИЯ (КРИСТАЛЛЫ БЕЗДНЫ)", "ASCENSION ALTAR (ABYSS CRYSTALS)"), C.Violet, order)
		for _, id in ipairs(UpgradeAndShopConfig.CrystalUpgradeOrder) do
			local cfg = UpgradeAndShopConfig.CrystalUpgrades[id]
			if cfg then
				order += 1
				local cur = math.floor(tonumber(profile.crystalUpgrades and profile.crystalUpgrades[id]) or 0)
				local cost = UpgradeAndShopConfig.getCrystalUpgradeCost(id, cur)
				local acc = UITheme.getAccent(id, cfg.colorHex, C.Violet)

				local row = Instance.new("Frame")
				row.BackgroundColor3 = C.Surface
				row.BackgroundTransparency = 0.08
				row.BorderSizePixel = 0
				row.Size = UDim2.new(1, -6, 0, 54)
				row.LayoutOrder = order
				row.Parent = lobbyContent
				UITheme.applyCorner(row, UITheme.Radii.Card)
				UITheme.applyBorder(row, C.Border, 1, 0)

				local icBox = UITheme.makeGlassPanel(row, UDim2.fromOffset(34, 34), UDim2.fromOffset(10, 10), 4, acc, 0.1)
				IconRegistry.Mount(icBox, id, 20, UDim2.fromScale(0.5, 0.5), acc, Vector2.new(0.5, 0.5))

				UITheme.makeLabel(row, tr(cfg.titleRU, cfg.titleEN), UDim2.new(0.42, 0, 0, 20), UDim2.fromOffset(54, 6), acc, 13, Enum.TextXAlignment.Left, F.Heading)
				makeRankPips(row, cur, cfg.maxRank, UDim2.fromOffset(54 + 195, 11), acc)
				UITheme.makeLabel(row, tr(cfg.descRU, cfg.descEN), UDim2.new(0.68, -56, 0, 20), UDim2.fromOffset(54, 28), C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Body)

				local isMax = (cur >= cfg.maxRank)
				UITheme.makeButton(row, {
					text = if isMax then tr("МАКС", "MAX") else tostring(cost),
					size = UDim2.new(0.24, -10, 0, 32),
					pos = UDim2.new(0.75, 0, 0.5, -16),
					accent = if isMax then C.Teal else C.Violet,
					textColor = if isMax then C.Teal else C.Violet,
					borderColor = if isMax then C.Teal else C.Border,
					iconObj = if isMax then IconRegistry.Get("check", 12, C.Teal) else IconRegistry.Get("crystal", 12, C.Violet),
					textSize = 11,
					onHoverClickSfx = sfxClick,
					onClick = function()
						if not isMax then sendEvent("BuyCrystalUpgrade", { upgradeId = id }) end
					end,
				})
			end
		end
		populateDonateCards(lobbyContent, order + 1, false)

	elseif activeTab == "hall" then
		order += 1
		makeSectionHeader(lobbyContent, tr("ЗАЛ СЛАВЫ ДОЗОРА  ·  ГЛОБАЛЬНЫЙ РЕЙТИНГ (TOP 10)", "HALL OF FAME  ·  GLOBAL WATCH LEADERBOARD (TOP 10)"), C.Gold, order)

		order += 1
		local filterRow = Instance.new("Frame")
		filterRow.BackgroundTransparency = 1
		filterRow.Size = UDim2.new(1, -6, 0, 34)
		filterRow.LayoutOrder = order
		filterRow.Parent = lobbyContent
		local fl = Instance.new("UIListLayout")
		fl.FillDirection = Enum.FillDirection.Horizontal
		fl.Padding = UDim.new(0, 8)
		fl.Parent = filterRow

		local lbModes: { { id: "time" | "kills" | "wave", ru: string, en: string, col: Color3 } } = {
			{ id = "time", ru = "Лучшее время", en = "Best Time", col = C.Gold },
			{ id = "kills", ru = "Убийства", en = "Total Kills", col = C.Crimson },
			{ id = "wave", ru = "Макс. волна", en = "Max Wave", col = C.Teal },
		}
		for _, md in ipairs(lbModes) do
			local act = (leaderboardKind == md.id)
			UITheme.makeButton(filterRow, {
				text = tr(md.ru, md.en),
				size = UDim2.fromOffset(172, 32),
				accent = if act then md.col else C.Border,
				bgColor = if act then Color3.fromRGB(36, 30, 22) else C.Surface,
				textColor = if act then md.col else C.TextSecondary,
				borderColor = if act then md.col else C.Border,
				textSize = 11,
				font = F.Heading,
				onHoverClickSfx = sfxClick,
				onClick = function()
					leaderboardKind = md.id
					sendEvent("GetLeaderboard", { kind = md.id })
					renderLobbyTab()
				end,
			})
		end
		UITheme.makeButton(filterRow, {
			text = tr("Обновить", "Refresh"),
			size = UDim2.fromOffset(118, 32),
			accent = C.Gold,
			textColor = C.Gold,
			textSize = 11,
			font = F.Mono,
			onHoverClickSfx = sfxClick,
			onClick = function()
				sendEvent("GetLeaderboard", { kind = leaderboardKind })
			end,
		})

		local rows = leaderboardCache[leaderboardKind]
		if not rows then
			sendEvent("GetLeaderboard", { kind = leaderboardKind })
			order += 1
			local waitLbl = UITheme.makeLabel(lobbyContent, tr("Загрузка летописи Зала Славы...", "Loading Hall of Fame records..."), UDim2.new(1, -6, 0, 36), UDim2.new(), C.TextSecondary, 12, Enum.TextXAlignment.Center, F.Mono)
			waitLbl.LayoutOrder = order
		elseif #rows == 0 then
			order += 1
			local emptyLbl = UITheme.makeLabel(lobbyContent, tr("Летопись пуста — завершите первый забег, чтобы занять #1 место!", "No records yet — complete a run to claim #1!"), UDim2.new(1, -6, 0, 36), UDim2.new(), C.Gold, 12, Enum.TextXAlignment.Center, F.Body)
			emptyLbl.LayoutOrder = order
		else
			for _, rec in ipairs(rows) do
				order += 1
				local rankCol = if rec.rank == 1 then C.GoldBright elseif rec.rank == 2 then Color3.fromRGB(204, 214, 228) elseif rec.rank == 3 then Color3.fromRGB(214, 152, 92) else C.TextSecondary
				local row = Instance.new("Frame")
				row.BackgroundColor3 = if rec.rank <= 3 then Color3.fromRGB(30, 27, 24) else C.Surface
				row.BackgroundTransparency = 0.06
				row.BorderSizePixel = 0
				row.Size = UDim2.new(1, -6, 0, 36)
				row.LayoutOrder = order
				row.Parent = lobbyContent
				UITheme.applyCorner(row, 4)
				UITheme.applyBorder(row, if rec.rank == 1 then C.BorderGold else C.Border, if rec.rank == 1 then 1.3 else 1, 0)
				UITheme.applyStoneGradient(row)
				if rec.rank <= 3 then
					UITheme.addGothicFiligree(row, rankCol, rec.rank == 1, false)
				end

				UITheme.makeLabel(row, "#" .. tostring(rec.rank), UDim2.fromOffset(48, 36), UDim2.fromOffset(10, 0), rankCol, 13, Enum.TextXAlignment.Left, F.Mono)
				UITheme.makeLabel(row, tostring(rec.name or "Warden"), UDim2.new(0.62, -60, 1, 0), UDim2.fromOffset(60, 0), C.TextPrimary, 13, Enum.TextXAlignment.Left, F.Heading)
				local valTxt = if leaderboardKind == "time" then fmtTime(rec.value or 0) elseif leaderboardKind == "wave" then string.format(tr("Волна %d", "Wave %d"), rec.value or 1) else tostring(rec.value or 0)
				UITheme.makeLabel(row, valTxt, UDim2.new(0.32, -16, 1, 0), UDim2.new(0.68, 0, 0, 0), rankCol, 13, Enum.TextXAlignment.Right, F.Mono)
			end
		end

		order += 1
		makeSectionHeader(lobbyContent, tr("ЗНАКИ ДОЗОРА (6 БЕЙДЖЕЙ ROBLOX)", "WATCH BADGES (6 ROBLOX BADGES)"), C.Violet, order)
		order += 1
		local bGrid = Instance.new("Frame")
		bGrid.BackgroundTransparency = 1
		bGrid.Size = UDim2.new(1, -6, 0, 154)
		bGrid.LayoutOrder = order
		bGrid.Parent = lobbyContent
		local bgl = Instance.new("UIGridLayout")
		bgl.CellSize = UDim2.new(0.326, -4, 0, 72)
		bgl.CellPadding = UDim2.fromOffset(8, 8)
		bgl.Parent = bGrid

		local badgeDefs = {
			{ key = "first_beacon", icon = "beacon", col = C.Gold, ru = "Хранитель Огня", en = "Keeper of the Flame", dRU = "Зажечь 1-й Маяк Дозора", dEN = "Kindle your 1st Beacon" },
			{ key = "first_evolution", icon = "slash", col = C.Violet, ru = "Алхимик Возвышения", en = "Alchemist of Ascension", dRU = "Создать 1-е Возвышение", dEN = "Forge 1st Ascension" },
			{ key = "bell_warden", icon = "crown", col = C.Crimson, ru = "Убийца Стража Колокола", en = "Bell Warden Slayer", dRU = "Победить Стража Колокола", dEN = "Defeat the Bell Warden" },
			{ key = "clear_stage_01", icon = "stage_01", col = C.Teal, ru = "Освободитель Чащи", en = "Thicket Liberator", dRU = "Пройти [01] Чащу", dEN = "Clear [01] Thicket" },
			{ key = "clear_stage_02", icon = "stage_02", col = C.GoldBright, ru = "Хранитель Скриптория", en = "Scriptorium Archivist", dRU = "Пройти [02] Скрипторий", dEN = "Clear [02] Scriptorium" },
			{ key = "clear_stage_04", icon = "stage_04", col = Color3.fromRGB(255, 76, 98), ru = "Победитель Затмения", en = "Eclipse Vanquisher", dRU = "Пройти [04] Капеллу", dEN = "Clear [04] Chapel" },
		}
		local earned = profile.earnedBadges or {}
		for _, bd in ipairs(badgeDefs) do
			local hasB = (earned[bd.key] == true)
			local bc = Instance.new("Frame")
			bc.BackgroundColor3 = if hasB then Color3.fromRGB(30, 28, 22) else C.Surface
			bc.BackgroundTransparency = if hasB then 0.04 else 0.16
			bc.BorderSizePixel = 0
			bc.Parent = bGrid
			UITheme.applyCorner(bc, 4)
			UITheme.applyBorder(bc, if hasB then bd.col else C.BorderSubtle, if hasB then 1.3 else 1, 0)
			UITheme.applyStoneGradient(bc)
			if hasB then UITheme.addGothicFiligree(bc, bd.col, true, false) end
			local icBox = UITheme.makeGlassPanel(bc, UDim2.fromOffset(36, 36), UDim2.fromOffset(8, 18), 5, if hasB then bd.col else C.BorderSubtle, 0.1)
			IconRegistry.Mount(icBox, bd.icon, 20, UDim2.fromScale(0.5, 0.5), if hasB then bd.col else C.TextMuted, Vector2.new(0.5, 0.5))
			UITheme.makeLabel(bc, tr(bd.ru, bd.en), UDim2.new(1, -56, 0, 18), UDim2.fromOffset(52, 8), if hasB then bd.col else C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Heading)
			UITheme.makeLabel(bc, tr(bd.dRU, bd.dEN), UDim2.new(1, -56, 0, 24), UDim2.fromOffset(52, 26), C.TextMuted, 9, Enum.TextXAlignment.Left, F.Body, true)
			UITheme.makeLabel(bc, if hasB then tr("✓ ПОЛУЧЕНО", "✓ EARNED") else tr("ЗАКРЫТО", "LOCKED"), UDim2.new(1, -56, 0, 13), UDim2.fromOffset(52, 52), if hasB then C.Teal else C.TextMuted, 9, Enum.TextXAlignment.Left, F.Mono)
		end

	elseif activeTab == "grimoire" then
		order = populateFieldGuideAndGrimoire(lobbyContent, order)
		order += 1
		makeSectionHeader(lobbyContent, tr("ДОСТИЖЕНИЯ ДОЗОРА (12 НАГРАД)", "WATCH ACHIEVEMENTS (12 REWARDS)"), C.Teal, order)
		for _, achId in ipairs(UpgradeAndShopConfig.AchievementOrder) do
			local ach = UpgradeAndShopConfig.Achievements[achId]
			if ach then
				order += 1
				local prog = UpgradeAndShopConfig.getAchievementProgress(achId, profile)
				local row = Instance.new("Frame")
				row.BackgroundColor3 = C.Surface
				row.BackgroundTransparency = 0.08
				row.BorderSizePixel = 0
				row.Size = UDim2.new(1, -6, 0, 54)
				row.LayoutOrder = order
				row.Parent = lobbyContent
				UITheme.applyCorner(row, UITheme.Radii.Card)
				UITheme.applyBorder(row, if prog.isClaimed then C.Teal elseif prog.isComplete then C.Gold else C.Border, 1, 0)

				UITheme.makeLabel(row, string.format("%s  (%d / %d)", tr(ach.titleRU, ach.titleEN), math.min(prog.current, prog.target), prog.target), UDim2.new(0.70, -10, 0, 20), UDim2.fromOffset(12, 6), if prog.isComplete then C.Gold else C.TextPrimary, 12, Enum.TextXAlignment.Left, F.Heading)
				UITheme.makeLabel(row, tr(ach.descRU, ach.descEN), UDim2.new(0.70, -10, 0, 20), UDim2.fromOffset(12, 28), C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Body)

				local bTxt = if prog.isClaimed then tr("ПОЛУЧЕНО", "CLAIMED") elseif prog.isComplete then string.format("+%dG  +%d", ach.rewardGold, ach.rewardCrystals) else tr("В ПРОЦЕССЕ", "LOCKED")
				local bAcc = if prog.isClaimed then C.Teal elseif prog.isComplete then C.Gold else C.TextMuted
				UITheme.makeButton(row, {
					text = bTxt,
					size = UDim2.new(0.25, -10, 0, 32),
					pos = UDim2.new(0.74, 0, 0.5, -16),
					accent = bAcc,
					textColor = bAcc,
					borderColor = if prog.isComplete then bAcc else C.Border,
					iconObj = if prog.isClaimed then IconRegistry.Get("check", 12, C.Teal) elseif not prog.isComplete then IconRegistry.Get("lock", 12, C.TextMuted) else IconRegistry.Get("gold", 12, C.Gold),
					textSize = 11,
					onHoverClickSfx = sfxClick,
					onClick = function()
						if prog.isComplete and not prog.isClaimed then
							sendEvent("ClaimAchievement", { achId = achId })
						end
					end,
				})
			end
		end

	elseif activeTab == "reliquary" then
		if screenGui then
			ReliquaryAltarUI.RenderInto(lobbyContent, screenGui, profile, lang, {
				OnOpenReliquary = function(reliquaryId: string, count: number, useKey: boolean, fastOpen: boolean)
					if not ReliquaryAltarUI.LockRequest(function()
						HudController.showToast("Сервер не ответил вовремя — блокировка снята. Попробуйте ещё раз.", "Server response timed out — lock cleared. Please try again.", "#F28C38")
					end) then
						return
					end
					sendEvent("ReliquaryAction", { action = "Open", reliquaryId = reliquaryId, count = count, useKey = useKey, fastOpen = fastOpen })
				end,
				OnCraftSkin = function(skinId: string)
					sendEvent("ReliquaryAction", { action = "CraftSkin", skinId = skinId })
				end,
				OnEquipSkin = function(heroId: string, skinId: string)
					sendEvent("ReliquaryAction", { action = "EquipSkin", heroId = heroId, skinId = skinId })
				end,
				OnClickSfx = sfxClick,
			}, function()
				renderLobbyTab()
			end)
		end

	elseif activeTab == "settings" then
		order += 1
		makeSectionHeader(lobbyContent, tr("НАСТРОЙКИ ГРАФИКИ, ЗВУКА И ЯЗЫКА", "GRAPHICS, AUDIO & LANGUAGE"), C.Gold, order)
		populateSettings(lobbyContent, function() renderLobbyTab() end)
	end
end

-- ============================================================================
-- INTERACTIVE RIVER & CITADEL ATLAS ([ G ])
-- ============================================================================
local function getAllAtlasSites(): { any }
	return {
		VigilWorld.SurveyDesk,
		VigilWorld.SurveyStations[1],
		VigilWorld.SurveyStations[2],
		VigilWorld.SurveyStations[3],
		VigilWorld.SanctuaryBell,
		VigilWorld.Watchfires[1],
		VigilWorld.Watchfires[2],
		VigilWorld.Watchfires[3],
		VigilWorld.WaysideHearth,
	}
end

local function isSiteDiscovered(site: any, vg: any): boolean
	if not vg then return site.id == "desk" or site.id == "bell" end
	if site.id == "desk" or site.id == "bell" then return true end
	if site.kind == "watchfire" then return (vg.fires and vg.fires[site.id] == true) end
	if site.kind == "survey" then return (vg.stations and vg.stations[site.id] == true) end
	if site.kind == "rest" then return (vg.hearth == true) end
	return false
end

local function canFastTravelTo(site: any, vg: any): boolean
	if not vg then return false end
	if site.id == "desk" or site.id == "bell" then return true end
	if site.kind == "survey" then return (vg.stations and vg.stations[site.id] == true) end
	if site.kind == "rest" then return (vg.hearth == true) end
	return false
end

local function drawMapLinePx(
	parent: Instance,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	thickness: number,
	color: Color3,
	transparency: number,
	zIndex: number
): Frame
	local dx = x2 - x1
	local dy = y2 - y1
	local len = math.sqrt(dx * dx + dy * dy)
	local seg = Instance.new("Frame")
	seg.AnchorPoint = Vector2.new(0.5, 0.5)
	seg.Position = UDim2.fromOffset((x1 + x2) * 0.5, (y1 + y2) * 0.5)
	seg.Size = UDim2.fromOffset(math.max(1, math.ceil(len) + 1), thickness)
	seg.Rotation = math.deg(math.atan2(dy, dx))
	seg.BackgroundColor3 = color
	seg.BackgroundTransparency = transparency
	seg.BorderSizePixel = 0
	seg.ZIndex = zIndex
	seg.Active = false
	seg.Parent = parent
	return seg
end

renderAtlasModal = function()
	if not atlasModal then return end
	clearContent(atlasModal)

	local vg = lastSnapshot and lastSnapshot.vigil
	local heroSnap = lastSnapshot and lastSnapshot.hero
	local hx = if heroSnap then (heroSnap.x or 0) else 0
	local hz = if heroSnap then (heroSnap.z or 0) else 0

	local chartStage = activeRunStageId or selectedStage or "stage_01"
	local hasRiver = VigilWorld.hasRiver(chartStage)
	local atlasSubRU, atlasSubEN, atlasTitleRU, atlasTitleEN = "КАРТОГРАФИЯ ОКРУГА · ЧАРНЕЛВЕЙК", "DISTRICT CARTOGRAPHY · CHARNELWAKE", "Речной Атлас Дозора", "River & Citadel Atlas"
	if chartStage == "stage_02" or chartStage == "library" then
		atlasSubRU, atlasSubEN = "АРХИВНАЯ СХЕМА НЕФА", "GRAND SCRIPTORIUM PLAN"
		atlasTitleRU, atlasTitleEN = "Атлас Забытого Скриптория", "Forgotten Scriptorium Atlas"
	elseif chartStage == "stage_03" or chartStage == "mainframe" then
		atlasSubRU, atlasSubEN = "ПОДЗЕМНЫЙ ЧЕРТЁЖ КРИПТ", "OSSUARY CATACOMB CHART"
		atlasTitleRU, atlasTitleEN = "Атлас Катакомб Оссуария", "Ossuary Catacombs Atlas"
	elseif chartStage == "stage_04" or chartStage == "chapel" then
		atlasSubRU, atlasSubEN = "СХЕМА РУИН СОБОРА", "CHAPEL OF ASH SURVEY"
		atlasTitleRU, atlasTitleEN = "Атлас Капеллы Пепла", "Chapel of Ash Atlas"
	end

	local hdr = Instance.new("Frame")
	hdr.BackgroundColor3 = C.HeaderBar
	hdr.BorderSizePixel = 0
	hdr.Size = UDim2.new(1, 0, 0, 56)
	hdr.Parent = atlasModal
	UITheme.applyCorner(hdr, UITheme.Radii.Modal)
	UITheme.applyStoneGradient(hdr, Color3.fromRGB(246, 240, 232), Color3.fromRGB(132, 128, 134))
	IconRegistry.Mount(hdr, "atlas", 22, UDim2.fromOffset(18, 17), C.Gold)
	UITheme.makeLabel(hdr, tr(atlasSubRU, atlasSubEN), UDim2.new(0.62, 0, 0, 14), UDim2.fromOffset(50, 8), C.Gold, 10, Enum.TextXAlignment.Left, F.Mono)
	UITheme.makeLabel(hdr, tr(atlasTitleRU, atlasTitleEN), UDim2.new(0.62, 0, 0, 26), UDim2.fromOffset(50, 23), C.TextPrimary, 18, Enum.TextXAlignment.Left, F.Display)
	UITheme.makeButton(hdr, {
		text = tr("Закрыть [Esc]", "Close [Esc]"),
		size = UDim2.fromOffset(128, 30),
		pos = UDim2.new(1, -142, 0.5, -15),
		accent = C.Gold,
		textSize = 11,
		onHoverClickSfx = sfxClick,
		onClick = function() atlasModal.Visible = false; syncModalDim() end,
	})

	local CHART_W = 804
	local CHART_H = 264
	local chart = Instance.new("Frame")
	chart.Name = "RiverChart"
	chart.BackgroundColor3 = if hasRiver then Color3.fromRGB(15, 23, 24)
		elseif (chartStage == "stage_02" or chartStage == "library") then Color3.fromRGB(22, 18, 26)
		elseif (chartStage == "stage_03" or chartStage == "mainframe") then Color3.fromRGB(13, 20, 28)
		else Color3.fromRGB(22, 16, 19)
	chart.BorderSizePixel = 0
	chart.Position = UDim2.fromOffset(18, 66)
	chart.Size = UDim2.fromOffset(CHART_W, CHART_H)
	chart.ClipsDescendants = true
	chart.Parent = atlasModal
	UITheme.applyCorner(chart, 6)
	UITheme.applyBorder(chart, C.BorderGold, 1.2, 0.18)

	local cGrad = Instance.new("UIGradient")
	cGrad.Rotation = 90
	cGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 250, 240)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(222, 230, 236)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(178, 190, 198)),
	})
	cGrad.Parent = chart

	local insetBorder = Instance.new("Frame")
	insetBorder.BackgroundTransparency = 1
	insetBorder.Position = UDim2.fromOffset(5, 5)
	insetBorder.Size = UDim2.fromOffset(CHART_W - 10, CHART_H - 30)
	insetBorder.ZIndex = 2
	insetBorder.Active = false
	insetBorder.Parent = chart
	UITheme.applyBorder(insetBorder, C.BorderGold, 1, 0.62)

	local mapMinX = if (chartStage == "stage_02" or chartStage == "library") then -315 else -235
	local mapMaxX = if (chartStage == "stage_02" or chartStage == "library") then 315 else 235
	local mapMinZ = if (chartStage == "stage_02" or chartStage == "library") then -135 else -235
	local mapMaxZ = if (chartStage == "stage_02" or chartStage == "library") then 135 else 235
	local usableH = CHART_H - 28
	local function toChartPx(wx: number, wz: number): (number, number)
		local u = 0.05 + math.clamp((wx - mapMinX) / (mapMaxX - mapMinX), 0, 1) * 0.90
		local v = 0.07 + math.clamp((wz - mapMinZ) / (mapMaxZ - mapMinZ), 0, 1) * 0.84
		return u * CHART_W, v * usableH
	end

	local colLetters = { "A", "B", "C", "D", "E", "F", "G" }
	for gi = 1, 7 do
		local gx = math.floor((gi / 8) * CHART_W)
		local vl = Instance.new("Frame")
		vl.BackgroundColor3 = Color3.fromRGB(96, 112, 124); vl.BackgroundTransparency = 0.82; vl.BorderSizePixel = 0
		vl.Position = UDim2.fromOffset(gx, 6); vl.Size = UDim2.fromOffset(1, usableH - 10); vl.ZIndex = 1; vl.Parent = chart
		local cl = UITheme.makeLabel(chart, colLetters[gi], UDim2.fromOffset(14, 11), UDim2.fromOffset(gx - 7, 6), C.Gold, 8, Enum.TextXAlignment.Center, F.Mono)
		cl.TextTransparency = 0.62; cl.ZIndex = 2
	end
	for gj = 1, 3 do
		local gy = math.floor((gj / 4) * usableH)
		local hl = Instance.new("Frame")
		hl.BackgroundColor3 = Color3.fromRGB(96, 112, 124); hl.BackgroundTransparency = 0.82; hl.BorderSizePixel = 0
		hl.Position = UDim2.fromOffset(6, gy); hl.Size = UDim2.fromOffset(CHART_W - 12, 1); hl.ZIndex = 1; hl.Parent = chart
		local rl = UITheme.makeLabel(chart, tostring(gj), UDim2.fromOffset(12, 11), UDim2.fromOffset(7, gy - 6), C.Gold, 8, Enum.TextXAlignment.Left, F.Mono)
		rl.TextTransparency = 0.62; rl.ZIndex = 2
	end

	-- Corner Engraved Gothic Compass Rose
	local rose = Instance.new("Frame")
	rose.BackgroundColor3 = Color3.fromRGB(14, 18, 24)
	rose.BackgroundTransparency = 0.35
	rose.BorderSizePixel = 0
	rose.Position = UDim2.fromOffset(14, 14)
	rose.Size = UDim2.fromOffset(38, 38)
	rose.ZIndex = 6
	rose.Parent = chart
	UITheme.applyCorner(rose, 19)
	UITheme.applyBorder(rose, C.BorderGold, 1, 0.32)
	local rDia = Instance.new("Frame")
	rDia.AnchorPoint = Vector2.new(0.5, 0.5); rDia.Position = UDim2.fromScale(0.5, 0.5)
	rDia.Size = UDim2.fromOffset(14, 14); rDia.Rotation = 45
	rDia.BackgroundColor3 = C.Gold; rDia.BackgroundTransparency = 0.68; rDia.BorderSizePixel = 0; rDia.ZIndex = 6; rDia.Parent = rose
	UITheme.applyBorder(rDia, C.Gold, 1, 0.15)
	UITheme.makeLabel(rose, "N", UDim2.fromOffset(12, 10), UDim2.new(0.5, -6, 0, 1), C.GoldBright, 8, Enum.TextXAlignment.Center, F.Mono).ZIndex = 7
	UITheme.makeLabel(rose, "S", UDim2.fromOffset(12, 10), UDim2.new(0.5, -6, 1, -11), C.TextMuted, 7, Enum.TextXAlignment.Center, F.Mono).ZIndex = 7
	UITheme.makeLabel(rose, "W", UDim2.fromOffset(10, 10), UDim2.new(0, 1, 0.5, -5), C.TextMuted, 7, Enum.TextXAlignment.Center, F.Mono).ZIndex = 7
	UITheme.makeLabel(rose, "E", UDim2.fromOffset(10, 10), UDim2.new(1, -11, 0.5, -5), C.TextMuted, 7, Enum.TextXAlignment.Center, F.Mono).ZIndex = 7

	if hasRiver then
		local regions = {
			{ x = -182, z = -176, w = 132, h = 54, col = Color3.fromRGB(22, 36, 36), ru = "ПРОКЛЯТОЕ КЛАДБИЩЕ", en = "CURSED CEMETERY" },
			{ x = 182, z = -176, w = 136, h = 54, col = Color3.fromRGB(30, 32, 44), ru = "РУИНЫ СОБОРА", en = "CATHEDRAL RUINS" },
			{ x = -184, z = 176, w = 134, h = 52, col = Color3.fromRGB(18, 38, 34), ru = "ГНИЛЫЕ ТОПИ", en = "ROTTING MIRE" },
			{ x = 182, z = 176, w = 134, h = 52, col = Color3.fromRGB(36, 30, 28), ru = "КАМЕНОЛОМНЯ", en = "QUARRY BASTION" },
		}
		for _, rg in ipairs(regions) do
			local rx, ry = toChartPx(rg.x, rg.z)
			local zf = Instance.new("Frame")
			zf.AnchorPoint = Vector2.new(0.5, 0.5)
			zf.Position = UDim2.fromOffset(rx, ry)
			zf.Size = UDim2.fromOffset(rg.w, rg.h)
			zf.BackgroundColor3 = rg.col
			zf.BackgroundTransparency = 0.54
			zf.BorderSizePixel = 0
			zf.ZIndex = 1
			zf.Parent = chart
			UITheme.applyCorner(zf, 18)
			local rl = UITheme.makeLabel(chart, tr(rg.ru, rg.en), UDim2.fromOffset(144, 14), UDim2.fromOffset(rx - 72, ry - 7), Color3.fromRGB(162, 178, 176), 8, Enum.TextXAlignment.Center, F.Mono)
			rl.TextTransparency = 0.54
			rl.ZIndex = 2
		end

		local prevRx, prevRy = toChartPx(mapMinX, VigilWorld.riverZ(mapMinX))
		for rx = mapMinX + 12, mapMaxX, 12 do
			local nx, ny = toChartPx(rx, VigilWorld.riverZ(rx))
			drawMapLinePx(chart, prevRx, prevRy, nx, ny, 16, Color3.fromRGB(30, 62, 82), 0.36, 2)
			drawMapLinePx(chart, prevRx, prevRy, nx, ny, 10, Color3.fromRGB(22, 46, 68), 0.04, 2)
			drawMapLinePx(chart, prevRx, prevRy, nx, ny, 2, Color3.fromRGB(98, 158, 198), 0.42, 3)
			prevRx, prevRy = nx, ny
		end

		local mp = VigilWorld.MoonPool
		if mp then
			local mx, my = toChartPx(mp.x, mp.z)
			local poolFr = Instance.new("Frame")
			poolFr.AnchorPoint = Vector2.new(0.5, 0.5)
			poolFr.Position = UDim2.fromOffset(mx, my)
			poolFr.Size = UDim2.fromOffset(26, 16)
			poolFr.BackgroundColor3 = Color3.fromRGB(32, 68, 96)
			poolFr.BorderSizePixel = 0
			poolFr.ZIndex = 3
			poolFr.Parent = chart
			UITheme.applyCorner(poolFr, 8)
			UITheme.applyBorder(poolFr, Color3.fromRGB(134, 196, 232), 1, 0.32)
		end

		for _, poly in ipairs(VigilWorld.Roads) do
			for i = 1, #poly - 1 do
				local x1, y1 = toChartPx(poly[i][1], poly[i][2])
				local x2, y2 = toChartPx(poly[i + 1][1], poly[i + 1][2])
				drawMapLinePx(chart, x1, y1, x2, y2, 5, Color3.fromRGB(18, 24, 30), 0.25, 3)
				drawMapLinePx(chart, x1, y1, x2, y2, 2, Color3.fromRGB(142, 156, 168), 0.14, 3)
			end
		end

		for _, brDef in ipairs(BridgeRegistry.GetBridges(chartStage)) do
			local bx, by = toChartPx(brDef.Center.X, brDef.Center.Y)
			local br = Instance.new("Frame")
			br.AnchorPoint = Vector2.new(0.5, 0.5); br.Position = UDim2.fromOffset(bx, by)
			br.Size = UDim2.fromOffset(11, 22)
			br.BackgroundColor3 = if brDef.Style == "IronTimber" then Color3.fromRGB(196, 148, 92) else C.Gold
			br.BorderSizePixel = 0; br.ZIndex = 4; br.Parent = chart
			UITheme.applyCorner(br, 2)
			UITheme.applyBorder(br, Color3.fromRGB(20, 24, 32), 1.4, 0)
		end

		for _, wfDef in ipairs(VigilWorld.getWaterfalls(chartStage)) do
			local wxp, wyp = toChartPx(wfDef.x, wfDef.z)
			local wfMark = Instance.new("Frame")
			wfMark.AnchorPoint = Vector2.new(0.5, 0.5); wfMark.Position = UDim2.fromOffset(wxp, wyp)
			wfMark.Size = UDim2.fromOffset(9, 9); wfMark.Rotation = 45
			wfMark.BackgroundColor3 = Color3.fromRGB(132, 212, 255)
			wfMark.BorderSizePixel = 0; wfMark.ZIndex = 5; wfMark.Parent = chart
			UITheme.applyBorder(wfMark, Color3.fromRGB(232, 248, 255), 1, 0.08)
		end
	elseif chartStage == "stage_02" or chartStage == "library" then
		-- Stage 2: Rich Graphic Scriptorium Floor Plan (Grand Nave Carpet + Cross Runners + Cloisters + Pillars + Relics!)
		local nave = Instance.new("Frame")
		nave.AnchorPoint = Vector2.new(0.5, 0.5); nave.Position = UDim2.fromOffset(CHART_W * 0.5, usableH * 0.5)
		nave.Size = UDim2.fromOffset(CHART_W * 0.88, 30); nave.BackgroundColor3 = Color3.fromRGB(116, 30, 48)
		nave.BackgroundTransparency = 0.18; nave.BorderSizePixel = 0; nave.ZIndex = 2; nave.Parent = chart
		UITheme.applyBorder(nave, C.Gold, 1.3, 0.22)
		for _, rx in ipairs({ -220, -110, 0, 110, 220 }) do
			local px, yTop = toChartPx(rx, -104)
			local _, yBot = toChartPx(rx, 104)
			drawMapLinePx(chart, px, yTop, px, yBot, if math.abs(rx) <= 110 then 8 else 5, Color3.fromRGB(108, 28, 44), 0.34, 2)
			drawMapLinePx(chart, px, yTop, px, yBot, 1.2, C.Gold, 0.48, 2)
		end
		for _, rz in ipairs({ -58, 58, -116, 116 }) do
			local xL, py = toChartPx(-324, rz)
			local xR, _ = toChartPx(324, rz)
			drawMapLinePx(chart, xL, py, xR, py, 1.4, C.Gold, 0.52, 2)
		end
		for _, pl in ipairs(VigilWorld.Stage2Pillars) do
			local px, py = toChartPx(pl.x, pl.z)
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0.5, 0.5); dot.Position = UDim2.fromOffset(px, py)
			dot.Size = UDim2.fromOffset(8, 8); dot.BackgroundColor3 = Color3.fromRGB(224, 206, 168)
			dot.BorderSizePixel = 0; dot.ZIndex = 3; dot.Parent = chart
			UITheme.applyCorner(dot, 4)
			UITheme.applyBorder(dot, Color3.fromRGB(26, 20, 22), 1, 0.2)
		end
		for _, rPos in ipairs({ { -110, 0 }, { 110, 0 } }) do
			local px, py = toChartPx(rPos[1], rPos[2])
			local rel = Instance.new("Frame")
			rel.AnchorPoint = Vector2.new(0.5, 0.5); rel.Position = UDim2.fromOffset(px, py)
			rel.Size = UDim2.fromOffset(10, 10); rel.Rotation = 45; rel.BackgroundColor3 = C.GoldBright
			rel.BorderSizePixel = 0; rel.ZIndex = 4; rel.Parent = chart
			UITheme.applyBorder(rel, Color3.fromRGB(32, 18, 18), 1, 0.1)
		end
		for _, reg in ipairs({
			{ x = -235, z = -132, ru = "ЗАПАДНЫЙ АРХИВ", en = "WEST ARCHIVE" },
			{ x = 0, z = -138, ru = "ГЛАВНЫЙ НЕФ РУКОПИСЕЙ", en = "GRAND NAVE OF TOMES" },
			{ x = 235, z = 132, ru = "ВОСТОЧНЫЙ КЛУАТР", en = "EAST CLOISTER" },
		}) do
			local rx, ry = toChartPx(reg.x, reg.z)
			local rl = UITheme.makeLabel(chart, tr(reg.ru, reg.en), UDim2.fromOffset(170, 14), UDim2.fromOffset(rx - 85, ry - 7), Color3.fromRGB(218, 188, 134), 9, Enum.TextXAlignment.Center, F.Heading)
			rl.TextTransparency = 0.56; rl.ZIndex = 2
		end
	elseif chartStage == "stage_03" or chartStage == "mainframe" then
		-- Stage 3: Graphic Ossuary Catacombs Blueprint (Cyan Ley Galleries + Concentric Heart + Aqueduct Waterfalls + Bone Vaults!)
		for _, rowZ in ipairs({ -168, -112, 0, 112, 168 }) do
			local xL, py = toChartPx(-240, rowZ)
			local xR, _ = toChartPx(240, rowZ)
			drawMapLinePx(chart, xL, py, xR, py, if rowZ == 0 then 2.5 else 1.6, Color3.fromRGB(64, 186, 224), if rowZ == 0 then 0.28 else 0.45, 2)
		end
		for _, colX in ipairs({ -168, -112, 0, 112, 168 }) do
			local px, yT = toChartPx(colX, -240)
			local _, yB = toChartPx(colX, 240)
			drawMapLinePx(chart, px, yT, px, yB, if colX == 0 then 2.5 else 1.6, Color3.fromRGB(64, 186, 224), if colX == 0 then 0.28 else 0.45, 2)
		end
		local cx, cy = toChartPx(0, 0)
		for _, rSz in ipairs({ 66, 36 }) do
			local hRing = Instance.new("Frame")
			hRing.AnchorPoint = Vector2.new(0.5, 0.5); hRing.Position = UDim2.fromOffset(cx, cy)
			hRing.Size = UDim2.fromOffset(rSz, rSz); hRing.BackgroundColor3 = Color3.fromRGB(22, 68, 92)
			hRing.BackgroundTransparency = 0.72; hRing.BorderSizePixel = 0; hRing.ZIndex = 2; hRing.Parent = chart
			UITheme.applyCorner(hRing, math.floor(rSz * 0.5))
			UITheme.applyBorder(hRing, Color3.fromRGB(98, 222, 255), 1.4, 0.24)
		end
		for _, wfDef in ipairs(VigilWorld.getWaterfalls(chartStage)) do
			local wxp, wyp = toChartPx(wfDef.x, wfDef.z)
			local wfMark = Instance.new("Frame")
			wfMark.AnchorPoint = Vector2.new(0.5, 0.5); wfMark.Position = UDim2.fromOffset(wxp, wyp)
			wfMark.Size = UDim2.fromOffset(10, 10); wfMark.Rotation = 45
			wfMark.BackgroundColor3 = Color3.fromRGB(132, 232, 255)
			wfMark.BorderSizePixel = 0; wfMark.ZIndex = 5; wfMark.Parent = chart
			UITheme.applyBorder(wfMark, Color3.fromRGB(232, 252, 255), 1.2, 0.08)
		end
		for _, pl in ipairs(VigilWorld.Stage3Pillars) do
			local px, py = toChartPx(pl.x, pl.z)
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0.5, 0.5); dot.Position = UDim2.fromOffset(px, py)
			dot.Size = UDim2.fromOffset(9, 9); dot.BackgroundColor3 = Color3.fromRGB(128, 226, 255)
			dot.BorderSizePixel = 0; dot.ZIndex = 3; dot.Parent = chart
			UITheme.applyCorner(dot, 2)
			UITheme.applyBorder(dot, Color3.fromRGB(12, 24, 34), 1.2, 0.1)
		end
		for _, reg in ipairs({
			{ x = -145, z = -196, ru = "ЗАПАДНЫЙ АКВЕДУК", en = "WEST AQUEDUCT" },
			{ x = 145, z = -196, ru = "ВОСТОЧНЫЙ АКВЕДУК", en = "EAST AQUEDUCT" },
			{ x = 0, z = 198, ru = "КОСТЯНЫЕ ГАЛЕРЕИ", en = "BONE GALLERIES" },
		}) do
			local rx, ry = toChartPx(reg.x, reg.z)
			local rl = UITheme.makeLabel(chart, tr(reg.ru, reg.en), UDim2.fromOffset(160, 14), UDim2.fromOffset(rx - 80, ry - 7), Color3.fromRGB(134, 212, 236), 9, Enum.TextXAlignment.Center, F.Heading)
			rl.TextTransparency = 0.56; rl.ZIndex = 2
		end
	else
		-- Stage 4: Graphic Chapel of Ash Cathedral Plan (Double Blood-Moon Sanctuary + 4 Molten Channels + 8 Obsidian Pillars!)
		local cx, cy = toChartPx(0, 0)
		local xL, _ = toChartPx(-255, 0)
		local xR, _ = toChartPx(255, 0)
		local _, yT = toChartPx(0, -255)
		local _, yB = toChartPx(0, 255)
		drawMapLinePx(chart, xL, cy, xR, cy, 4, Color3.fromRGB(186, 52, 42), 0.36, 2)
		drawMapLinePx(chart, cx, yT, cx, yB, 4, Color3.fromRGB(186, 52, 42), 0.36, 2)
		drawMapLinePx(chart, xL, cy, xR, cy, 1.4, Color3.fromRGB(255, 162, 82), 0.34, 2)
		drawMapLinePx(chart, cx, yT, cx, yB, 1.4, Color3.fromRGB(255, 162, 82), 0.34, 2)
		for _, rSpec in ipairs({ { sz = 108, tr = 0.78, col = Color3.fromRGB(224, 64, 58) }, { sz = 64, tr = 0.52, col = Color3.fromRGB(255, 134, 72) } }) do
			local ring = Instance.new("Frame")
			ring.AnchorPoint = Vector2.new(0.5, 0.5); ring.Position = UDim2.fromOffset(cx, cy)
			ring.Size = UDim2.fromOffset(rSpec.sz, rSpec.sz); ring.BackgroundColor3 = Color3.fromRGB(128, 22, 26)
			ring.BackgroundTransparency = rSpec.tr; ring.BorderSizePixel = 0; ring.ZIndex = 2; ring.Parent = chart
			UITheme.applyCorner(ring, math.floor(rSpec.sz * 0.5))
			UITheme.applyBorder(ring, rSpec.col, 1.8, 0.16)
		end
		for _, pl in ipairs(VigilWorld.Stage4Pillars) do
			local px, py = toChartPx(pl.x, pl.z)
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0.5, 0.5); dot.Position = UDim2.fromOffset(px, py)
			dot.Size = UDim2.fromOffset(9, 9); dot.BackgroundColor3 = Color3.fromRGB(246, 120, 68)
			dot.BorderSizePixel = 0; dot.ZIndex = 3; dot.Parent = chart
			UITheme.applyCorner(dot, 4)
			UITheme.applyBorder(dot, Color3.fromRGB(26, 12, 14), 1.2, 0.1)
		end
		for _, reg in ipairs({
			{ x = 0, z = -205, ru = "СЕВЕРНЫЙ НЕФ ПЕПЛА", en = "NORTHERN ASH NAVE" },
			{ x = -175, z = 0, ru = "ЗАПАДНЫЙ ТРАНСЕПТ", en = "WEST TRANSEPT" },
			{ x = 175, z = 0, ru = "ВОСТОЧНЫЙ ТРАНСЕПТ", en = "EAST TRANSEPT" },
			{ x = 0, z = 205, ru = "ЮЖНАЯ АПСИДА ЗАТМЕНИЯ", en = "SOUTHERN ECLIPSE APSE" },
		}) do
			local rx, ry = toChartPx(reg.x, reg.z)
			local rl = UITheme.makeLabel(chart, tr(reg.ru, reg.en), UDim2.fromOffset(170, 14), UDim2.fromOffset(rx - 85, ry - 7), Color3.fromRGB(238, 138, 108), 9, Enum.TextXAlignment.Center, F.Heading)
			rl.TextTransparency = 0.54; rl.ZIndex = 2
		end
	end

	local calloutOffsets: { [string]: { dx: number, dy: number } } = {
		mill = { dx = -124, dy = -26 },
		fire_grove = { dx = -106, dy = -52 },
		desk = { dx = -74, dy = 34 },
		bell = { dx = -16, dy = -58 },
		stars = { dx = -102, dy = 24 },
		fire_kiln = { dx = 16, dy = 34 },
		fire_market = { dx = 64, dy = -16 },
		hearth = { dx = 40, dy = -48 },
		beacon = { dx = 54, dy = 24 },
	}

	local allSites = getAllAtlasSites()
	local activeSite = allSites[1]
	for _, site in ipairs(allSites) do
		if site.id == selectedAtlasId then activeSite = site end
	end

	local pxHero, pyHero = toChartPx(hx, hz)
	if activeSite then
		local tx, ty = toChartPx(activeSite.x, activeSite.z)
		drawMapLinePx(chart, pxHero, pyHero, tx, ty, 2, C.GoldBright, 0.34, 4)
	end

	for _, site in ipairs(allSites) do
		local sx, sy = toChartPx(site.x, site.z)
		local done = isSiteDiscovered(site, vg)
		local isSel = (site.id == selectedAtlasId)
		local isBeacon = (site.kind == "watchfire")
		local isBell = (site.id == "bell")
		local pinCol = if isBeacon then (if done then C.GoldBright else C.Amber)
			elseif isBell then C.Gold
			elseif done then C.Teal
			else Color3.fromRGB(162, 186, 212)

		local sz = if isSel then 15 else 11
		local pinBtn = Instance.new("TextButton")
		pinBtn.AnchorPoint = Vector2.new(0.5, 0.5)
		pinBtn.Position = UDim2.fromOffset(sx, sy)
		pinBtn.Size = UDim2.fromOffset(sz, sz)
		pinBtn.Rotation = if isBeacon or site.kind == "rest" then 45 else 0
		pinBtn.BackgroundColor3 = pinCol
		pinBtn.BorderSizePixel = 0
		pinBtn.Text = ""
		pinBtn.AutoButtonColor = false
		pinBtn.ZIndex = 7
		pinBtn.Parent = chart
		UITheme.applyCorner(pinBtn, if isBeacon or isBell then 2 else 8)
		UITheme.applyBorder(pinBtn, if isSel then C.White else Color3.fromRGB(10, 14, 20), if isSel then 2 else 1.2, 0)

		local off = calloutOffsets[site.id] or { dx = 16, dy = -16 }
		local labelTxt = tr(site.nameRU, site.nameEN)
		local lx = math.clamp(sx + off.dx, 64, CHART_W - 68)
		local ly = math.clamp(sy + off.dy, 14, usableH - 14)

		drawMapLinePx(chart, sx, sy, lx, ly, 1, if isSel then C.GoldBright else pinCol, if isSel then 0.15 else 0.55, 5)

		local pillBtn = Instance.new("TextButton")
		pillBtn.AnchorPoint = Vector2.new(0.5, 0.5)
		pillBtn.Position = UDim2.fromOffset(lx, ly)
		pillBtn.AutomaticSize = Enum.AutomaticSize.X
		pillBtn.Size = UDim2.fromOffset(0, 17)
		pillBtn.BackgroundColor3 = if isSel then Color3.fromRGB(34, 30, 22) else Color3.fromRGB(12, 16, 22)
		pillBtn.BackgroundTransparency = if isSel then 0.04 else 0.14
		pillBtn.BorderSizePixel = 0
		pillBtn.Text = ""
		pillBtn.AutoButtonColor = false
		pillBtn.ZIndex = 8
		pillBtn.Parent = chart
		UITheme.applyCorner(pillBtn, 3)
		UITheme.applyBorder(pillBtn, if isSel then C.GoldBright else pinCol, if isSel then 1.2 else 1, if isSel then 0.05 else 0.48)
		UITheme.applyPadding(pillBtn, 0, 5, 0, 5)

		local tag = UITheme.makeLabel(pillBtn, labelTxt, UDim2.new(0, 0, 1, 0), UDim2.new(), if isSel then C.GoldBright else C.TextPrimary, 10, Enum.TextXAlignment.Center, F.Mono)
		tag.AutomaticSize = Enum.AutomaticSize.X
		tag.TextWrapped = false
		tag.ZIndex = 9

		local function onSelectSite()
			sfxClick()
			selectedAtlasId = site.id
			renderAtlasModal()
		end
		pinBtn.MouseButton1Click:Connect(onSelectSite)
		pillBtn.MouseButton1Click:Connect(onSelectSite)
	end

	local pHalo = Instance.new("Frame")
	pHalo.AnchorPoint = Vector2.new(0.5, 0.5); pHalo.Position = UDim2.fromOffset(pxHero, pyHero)
	pHalo.Size = UDim2.fromOffset(22, 22); pHalo.BackgroundColor3 = C.Teal; pHalo.BackgroundTransparency = 0.72
	pHalo.BorderSizePixel = 0; pHalo.ZIndex = 9; pHalo.Parent = chart
	UITheme.applyCorner(pHalo, 11)
	UITheme.applyBorder(pHalo, C.Teal, 1, 0.25)

	local pDot = Instance.new("Frame")
	pDot.Name = "PlayerDot"
	pDot.AnchorPoint = Vector2.new(0.5, 0.5); pDot.Position = UDim2.fromOffset(pxHero, pyHero)
	pDot.Size = UDim2.fromOffset(10, 10); pDot.BackgroundColor3 = C.White
	pDot.BorderSizePixel = 0; pDot.ZIndex = 10; pDot.Parent = chart
	UITheme.applyCorner(pDot, 5)
	UITheme.applyBorder(pDot, C.Teal, 2, 0)

	local legendBar = Instance.new("Frame")
	legendBar.BackgroundColor3 = Color3.fromRGB(10, 13, 18)
	legendBar.BackgroundTransparency = 0.08
	legendBar.BorderSizePixel = 0
	legendBar.Position = UDim2.fromOffset(0, CHART_H - 24)
	legendBar.Size = UDim2.fromOffset(CHART_W, 24)
	legendBar.ZIndex = 10
	legendBar.Parent = chart
	local legTop = Instance.new("Frame")
	legTop.BackgroundColor3 = C.BorderGold; legTop.BackgroundTransparency = 0.55; legTop.BorderSizePixel = 0
	legTop.Size = UDim2.new(1, 0, 0, 1); legTop.Parent = legendBar
	local legRow = Instance.new("Frame")
	legRow.BackgroundTransparency = 1
	legRow.Position = UDim2.fromOffset(0, 1)
	legRow.Size = UDim2.new(1, 0, 1, -1)
	legRow.Parent = legendBar
	local legLayout = Instance.new("UIListLayout")
	legLayout.FillDirection = Enum.FillDirection.Horizontal
	legLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	legLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	legLayout.Padding = UDim.new(0, 20)
	legLayout.Parent = legRow

	local function addLegendItem(col: Color3, shape: string, label: string)
		local item = Instance.new("Frame")
		item.BackgroundTransparency = 1
		item.AutomaticSize = Enum.AutomaticSize.X
		item.Size = UDim2.fromOffset(0, 18)
		item.Parent = legRow
		local il = Instance.new("UIListLayout")
		il.FillDirection = Enum.FillDirection.Horizontal; il.VerticalAlignment = Enum.VerticalAlignment.Center; il.Padding = UDim.new(0, 5); il.Parent = item
		local sw = Instance.new("Frame")
		sw.BackgroundColor3 = col; sw.BorderSizePixel = 0
		sw.Size = if shape == "bar" then UDim2.fromOffset(12, 5) else UDim2.fromOffset(8, 8)
		if shape == "diamond" then sw.Rotation = 45 elseif shape == "circle" then UITheme.applyCorner(sw, 4) else UITheme.applyCorner(sw, 1) end
		sw.Parent = item
		local lb = UITheme.makeLabel(item, label, UDim2.new(0, 0, 1, 0), UDim2.new(), C.TextSecondary, 9, Enum.TextXAlignment.Left, F.Mono)
		lb.AutomaticSize = Enum.AutomaticSize.X; lb.TextWrapped = false
	end
	addLegendItem(C.White, "circle", tr("Вы", "You"))
	addLegendItem(C.Amber, "diamond", tr("Маяки", "Beacons"))
	addLegendItem(C.Teal, "circle", tr("Станции (откр.)", "Stations"))
	if hasRiver then
		addLegendItem(C.Gold, "bar", tr("Мосты", "Bridges"))
		addLegendItem(Color3.fromRGB(132, 212, 255), "diamond", tr("Водопады", "Waterfalls"))
		addLegendItem(Color3.fromRGB(142, 156, 168), "bar", tr("Тропы", "Roads"))
	end

	local stCount = if vg then (vg.stationsCount or 0) else 0
	local wfCount = if vg then (vg.firesLit or 0) else 0
	UITheme.makeLabel(
		atlasModal,
		string.format(tr("Ориентиры  |  Маяки-костры: %d/3  |  Станции: %d/3", "Landmarks  |  Beacons: %d/3  |  Stations: %d/3"), wfCount, stCount),
		UDim2.new(1, -36, 0, 18), UDim2.fromOffset(18, 336), C.Gold, 11, Enum.TextXAlignment.Left, F.Mono
	)

	local tabsRow = Instance.new("Frame")
	tabsRow.BackgroundTransparency = 1
	tabsRow.Position = UDim2.fromOffset(18, 358)
	tabsRow.Size = UDim2.new(1, -36, 0, 30)
	tabsRow.Parent = atlasModal
	local tl = Instance.new("UIListLayout")
	tl.FillDirection = Enum.FillDirection.Horizontal; tl.Padding = UDim.new(0, 5); tl.Parent = tabsRow

	for _, site in ipairs({
		VigilWorld.SurveyStations[1], VigilWorld.SurveyStations[2], VigilWorld.SurveyStations[3],
		VigilWorld.SanctuaryBell, VigilWorld.WaysideHearth,
		VigilWorld.Watchfires[1], VigilWorld.Watchfires[2], VigilWorld.Watchfires[3],
	}) do
		local isSel = (site.id == selectedAtlasId)
		local done = isSiteDiscovered(site, vg)
		UITheme.makeButton(tabsRow, {
			text = tr(site.nameRU, site.nameEN),
			size = UDim2.fromOffset(96, 28),
			accent = if isSel then C.Gold elseif done then C.Teal else C.TextSecondary,
			textColor = if isSel then C.Gold elseif done then C.Teal else C.TextSecondary,
			bgColor = if isSel then Color3.fromRGB(34, 32, 26) else C.Surface,
			borderColor = if isSel then C.Gold else C.Border,
			textSize = 10,
			font = F.Mono,
			onHoverClickSfx = sfxClick,
			onClick = function() selectedAtlasId = site.id; renderAtlasModal() end,
		})
	end

	local detailCard = UITheme.makeGlassPanel(atlasModal, UDim2.new(1, -36, 0, 88), UDim2.fromOffset(18, 396), 5, C.Border, 0.08)
	local selDone = isSiteDiscovered(activeSite, vg)
	local statusTag = if selDone then tr("  [ ОТКРЫТО ]", "  [ CHARTED ]") else tr("  [ НЕ ОТКРЫТО ]", "  [ UNCHARTED ]")
	UITheme.makeLabel(detailCard, tr(activeSite.nameRU, activeSite.nameEN) .. statusTag, UDim2.new(1, -24, 0, 22), UDim2.fromOffset(12, 8), if selDone then C.Teal else C.Gold, 14, Enum.TextXAlignment.Left, F.Heading)
	UITheme.makeLabel(detailCard, tr(activeSite.noteRU or "", activeSite.noteEN or ""), UDim2.new(1, -24, 0, 48), UDim2.fromOffset(12, 34), C.TextSecondary, 12, Enum.TextXAlignment.Left, F.Body)

	local actRow = Instance.new("Frame")
	actRow.BackgroundTransparency = 1
	actRow.Position = UDim2.fromOffset(18, 496)
	actRow.Size = UDim2.new(1, -36, 0, 38)
	actRow.Parent = atlasModal

	local isPinned = (pinnedLandmarkId == activeSite.id)
	UITheme.makeButton(actRow, {
		text = if isPinned then tr("Снять метку компаса", "Unpin from compass") else tr("Вести по компасу", "Track on compass"),
		size = UDim2.fromOffset(220, 36),
		accent = C.Gold,
		textColor = C.Gold,
		borderColor = C.BorderGold,
		iconObj = IconRegistry.Get("compass", 14, C.Gold),
		textSize = 12,
		onHoverClickSfx = sfxClick,
		onClick = function()
			pinnedLandmarkId = if isPinned then nil else activeSite.id
			if worldRenderer and worldRenderer.setPinnedLandmark then
				worldRenderer.setPinnedLandmark(pinnedLandmarkId)
			end
			renderAtlasModal()
		end,
	})

	if canFastTravelTo(activeSite, vg) then
		UITheme.makeButton(actRow, {
			text = tr("Переместиться сюда", "Fast Travel Here"),
			size = UDim2.fromOffset(210, 36),
			pos = UDim2.fromOffset(232, 0),
			accent = C.Teal,
			textColor = C.TextDark,
			bgColor = C.Teal,
			hoverBg = Color3.fromRGB(108, 224, 198),
			borderColor = C.Teal,
			iconObj = IconRegistry.Get("dash", 14, C.TextDark),
			textSize = 12,
			font = F.Heading,
			onHoverClickSfx = sfxClick,
			onClick = function()
				atlasModal.Visible = false
				syncModalDim()
				sendEvent("HeroAction", { kind = "FastTravel", stationId = activeSite.id })
			end,
		})
	else
		UITheme.makeLabel(actRow, tr("Доберитесь пешком и нажмите [E], чтобы открыть перемещение.", "Reach on foot and press [E] to unlock fast travel."), UDim2.new(1, -236, 1, 0), UDim2.fromOffset(236, 0), C.TextSecondary, 11, Enum.TextXAlignment.Left, F.Body)
	end
end

-- ============================================================================
-- DRAWER, PAUSE & MUTE CONTROLS
-- ============================================================================
local function openDrawer(kind: string)
	if not inRunDrawer or not drawerScroll or not drawerTitle then return end
	if atlasModal then atlasModal.Visible = false end
	if pauseModal then pauseModal.Visible = false end
	if inRunDrawer.Visible and inRunDrawer:GetAttribute("Kind") == kind then
		inRunDrawer.Visible = false
		syncModalDim()
		return
	end
	inRunDrawer:SetAttribute("Kind", kind)
	clearContent(drawerScroll)
	if kind == "donate" then
		drawerTitle.Text = tr("Призыв мобов и снабжение Дозора", "Mob Director & Supply Drops")
		populateDonateCards(drawerScroll, 0, true)
	elseif kind == "grimoire" then
		drawerTitle.Text = tr("Полевой устав и Гримуар эволюций", "Field Guide & Evolution Grimoire")
		populateFieldGuideAndGrimoire(drawerScroll, 0)
	elseif kind == "settings" then
		drawerTitle.Text = tr("Настройки графики, камеры и звука", "Graphics, Camera & Audio Settings")
		local function refreshSettings()
			if not drawerScroll then return end
			clearContent(drawerScroll)
			populateSettings(drawerScroll, refreshSettings)
		end
		populateSettings(drawerScroll, refreshSettings)
	end
	inRunDrawer.Visible = true
	syncModalDim()
end

function HudController.openAtlas(stationId: string?)
	if inLobby or not atlasModal then return end
	if (levelUpModal and levelUpModal.Visible) or (chestModal and chestModal.Visible) or (runEndedModal and runEndedModal.Visible) then return end
	if inRunDrawer then inRunDrawer.Visible = false end
	if pauseModal then pauseModal.Visible = false end
	if stationId and stationId ~= "" then
		selectedAtlasId = stationId
	end
	renderAtlasModal()
	atlasModal.Visible = true
	syncModalDim()
end

function HudController.toggleAtlas()
	if inLobby or not atlasModal then return end
	if atlasModal.Visible then
		atlasModal.Visible = false
		syncModalDim()
	else
		HudController.openAtlas()
	end
end

local function renderPauseModal()
	if not pauseModal then return end
	clearContent(pauseModal)

	-- Left Column: Live SchoolSidebarUI showing active 2/4/6 Gothic School tiers!
	local sb = SchoolSidebarUI.Create(pauseModal, {
		Size = UDim2.fromOffset(224, 424),
		Position = UDim2.fromOffset(12, 12),
		ZIndex = 62,
		SealMode = false,
	})
	sb.Update(lastSchoolCounts, lang, nil)

	-- Right Column: Pause Controls
	local rCol = Instance.new("Frame")
	rCol.BackgroundTransparency = 1
	rCol.Position = UDim2.fromOffset(248, 0)
	rCol.Size = UDim2.new(1, -260, 1, 0)
	rCol.ZIndex = 62
	rCol.Parent = pauseModal

	IconRegistry.Mount(rCol, "pause", 22, UDim2.new(0.5, 0, 0, 26), C.Gold, Vector2.new(0.5, 0))
	UITheme.makeLabel(rCol, tr("Дозор на паузе", "Watch Paused"), UDim2.new(1, -12, 0, 30), UDim2.fromOffset(6, 56), C.TextPrimary, 20, Enum.TextXAlignment.Center, F.Display)

	UITheme.makeButton(rCol, {
		text = tr("Продолжить дозор", "Resume Watch"),
		size = UDim2.new(0.92, 0, 0, 40),
		pos = UDim2.new(0.04, 0, 0, 108),
		accent = C.GoldBright,
		textColor = C.TextDark,
		bgColor = C.Gold,
		hoverBg = C.GoldBright,
		borderColor = C.GoldBright,
		textSize = 13,
		font = F.Heading,
		onHoverClickSfx = sfxClick,
		onClick = function() pauseModal.Visible = false; syncModalDim() end,
	})
	UITheme.makeButton(rCol, {
		text = tr("Речной Атлас [G]", "River Atlas [G]"),
		size = UDim2.new(0.92, 0, 0, 38),
		pos = UDim2.new(0.04, 0, 0, 158),
		accent = C.Gold,
		textColor = C.TextPrimary,
		iconObj = IconRegistry.Get("atlas", 14, C.Gold),
		textSize = 12,
		onHoverClickSfx = sfxClick,
		onClick = function() pauseModal.Visible = false; HudController.openAtlas() end,
	})
	UITheme.makeButton(rCol, {
		text = tr("Кодекс и Школы", "Vigil Codex & Schools"),
		size = UDim2.new(0.92, 0, 0, 38),
		pos = UDim2.new(0.04, 0, 0, 206),
		accent = C.Violet,
		textColor = C.TextPrimary,
		iconObj = IconRegistry.Get("bible", 14, C.Violet),
		textSize = 12,
		onHoverClickSfx = sfxClick,
		onClick = function()
			pauseModal.Visible = false; syncModalDim()
			if gothicAtlas then gothicAtlas.Open("Weapons", profile, lang, false) end
		end,
	})
	UITheme.makeButton(rCol, {
		text = tr("Настройки графики и звука", "Graphics & Audio Settings"),
		size = UDim2.new(0.92, 0, 0, 38),
		pos = UDim2.new(0.04, 0, 0, 254),
		accent = C.Teal,
		textColor = C.TextPrimary,
		iconObj = IconRegistry.Get("settings", 14, C.Teal),
		textSize = 12,
		onHoverClickSfx = sfxClick,
		onClick = function() pauseModal.Visible = false; openDrawer("settings") end,
	})
	UITheme.makeButton(rCol, {
		text = tr("Завершить дозор (В меню)", "End Watch (Return to Lobby)"),
		size = UDim2.new(0.92, 0, 0, 38),
		pos = UDim2.new(0.04, 0, 0, 312),
		accent = C.Crimson,
		textColor = C.Crimson,
		borderColor = C.CrimsonDark,
		iconObj = IconRegistry.Get("home", 14, C.Crimson),
		textSize = 12,
		onHoverClickSfx = sfxClick,
		onClick = function() pauseModal.Visible = false; syncModalDim(); sendEvent("EndRun", { evacuate = true }) end,
	})
end

function HudController.togglePause()
	if inLobby or not pauseModal then return end
	if (levelUpV2 and levelUpV2.IsOpen()) or (levelUpModal and levelUpModal.Visible) or (chestModal and chestModal.Visible) or (runEndedModal and runEndedModal.Visible) then return end
	if atlasModal then atlasModal.Visible = false end
	if gothicAtlas then gothicAtlas.Close() end
	if inRunDrawer then inRunDrawer.Visible = false end
	if not pauseModal.Visible then
		renderPauseModal()
	end
	pauseModal.Visible = not pauseModal.Visible
	syncModalDim()
end

function HudController.handleEscapeOrPause()
	if inLobby then return end
	if poiModals and poiModals.IsOpen() then
		poiModals.Close(); syncModalDim(); return
	end
	if gothicAtlas and gothicAtlas.IsOpen() then
		gothicAtlas.Close(); syncModalDim(); return
	end
	if atlasModal and atlasModal.Visible then
		atlasModal.Visible = false; syncModalDim(); return
	end
	if inRunDrawer and inRunDrawer.Visible then
		inRunDrawer.Visible = false; syncModalDim(); return
	end
	HudController.togglePause()
end

function HudController.toggleGrimoire()
	if inLobby then return end
	openDrawer("grimoire")
end

local function refreshSoundUtilIcon()
	if not soundUtilIconHolder then return end
	for _, ch in ipairs(soundUtilIconHolder:GetChildren()) do ch:Destroy() end
	local key = if soundMuted then "sound_off" else "sound_on"
	local col = if soundMuted then C.TextMuted else C.Gold
	IconRegistry.Mount(soundUtilIconHolder, key, 14, UDim2.fromScale(0.5, 0.5), col, Vector2.new(0.5, 0.5))
end

function HudController.toggleMute()
	if not audioMgr then return end
	soundMuted = not soundMuted
	if soundMuted then
		local vols = (audioMgr.getVolumes and audioMgr.getVolumes()) or { music = 0.55, sfx = 0.70 }
		savedMusicVol = if vols.music > 0 then vols.music else 0.55
		savedSfxVol = if vols.sfx > 0 then vols.sfx else 0.70
		audioMgr.setMusicVolume(0)
		audioMgr.setSfxVolume(0)
	else
		audioMgr.setMusicVolume(savedMusicVol)
		audioMgr.setSfxVolume(savedSfxVol)
	end
	refreshSoundUtilIcon()
end

-- ============================================================================
-- LEVEL-UP MODAL ("ВЫБЕРИТЕ ДАР ДОЗОРА" — Custom Icons + Evolution Pair Mini-Icon!)
-- ============================================================================
local function resolveEvolutionPairInfo(choice: any): (string?, string?)
	local pairId: string? = nil
	if type(choice.isEvoCatalystFor) == "string" and choice.isEvoCatalystFor ~= "" then
		pairId = choice.isEvoCatalystFor
	elseif choice.isEvoCatalystFor then
		local pDef = WeaponConfig.Passives[choice.id]
		if pDef and pDef.evoWeaponId then
			pairId = pDef.evoWeaponId
		else
			local wDef = WeaponConfig.Weapons[choice.id]
			if wDef and wDef.catalystPassiveId then
				pairId = wDef.catalystPassiveId
			end
		end
	end
	if not pairId then return nil, nil end
	local targetDef = WeaponConfig.getWeaponDef(pairId) or WeaponConfig.Passives[pairId]
	local title = if targetDef then tr(targetDef.titleRU, targetDef.titleEN) else pairId
	return pairId, title
end

local function showLevelUp(payload: any)
	if not levelUpModal then return end
	if atlasModal then atlasModal.Visible = false end
	if inRunDrawer then inRunDrawer.Visible = false end
	if pauseModal then pauseModal.Visible = false end
	currentLevelUpPayload = payload
	banishMode = false
	clearContent(levelUpModal)

	-- Modal Header
	local hdr = Instance.new("Frame")
	hdr.BackgroundTransparency = 1
	hdr.Size = UDim2.new(1, -32, 0, 44)
	hdr.Position = UDim2.fromOffset(16, 10)
	hdr.Parent = levelUpModal

	UITheme.makeLabel(
		hdr,
		string.format(tr("УРОВЕНЬ %d  ·  ВЫБЕРИТЕ ДАР ДОЗОРА", "LEVEL %d  ·  CHOOSE A VIGIL GIFT"), payload.level or 2),
		UDim2.fromScale(1, 0.72), UDim2.new(), C.Gold, 18, Enum.TextXAlignment.Center, F.Display
	)
	local divLine = Instance.new("Frame")
	divLine.BackgroundColor3 = C.Border
	divLine.BorderSizePixel = 0
	divLine.Position = UDim2.new(0.18, 0, 1, -2)
	divLine.Size = UDim2.new(0.64, 0, 0, 1)
	divLine.Parent = hdr

	-- Cards Row
	local cardsWrap = Instance.new("Frame")
	cardsWrap.BackgroundTransparency = 1
	cardsWrap.Position = UDim2.fromOffset(18, 62)
	cardsWrap.Size = UDim2.new(1, -36, 0, 266)
	cardsWrap.Parent = levelUpModal
	local cl = Instance.new("UIListLayout")
	cl.FillDirection = Enum.FillDirection.Horizontal
	cl.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cl.Padding = UDim.new(0, 12)
	cl.Parent = cardsWrap

	local choices = payload.choices or {}
	local wFrac = if #choices >= 4 then 0.236 else 0.318
	for i, c in ipairs(choices) do
		local acc = UITheme.getAccent(c.id, c.colorHex, C.Teal)
		local pairId, pairTitle = resolveEvolutionPairInfo(c)
		local isEvoPair = (pairId ~= nil)

		local btn = Instance.new("TextButton")
		btn.BackgroundColor3 = C.Surface
		btn.BackgroundTransparency = 0.04
		btn.BorderSizePixel = 0
		btn.Size = UDim2.new(wFrac, 0, 1, 0)
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.Parent = cardsWrap
		UITheme.applyCorner(btn, UITheme.Radii.Card)
		local stroke = UITheme.applyBorder(btn, if isEvoPair then C.BorderGold else C.Border, 1, 0)
		UITheme.attachHover(btn, C.Surface, C.SurfaceHover, stroke, if isEvoPair then C.BorderGold else C.Border, if isEvoPair then C.Gold else acc)

		-- Hotkey index & Level / New Badge
		UITheme.makeLabel(btn, "[" .. tostring(i) .. "]", UDim2.fromOffset(30, 20), UDim2.fromOffset(10, 8), C.TextMuted, 11, Enum.TextXAlignment.Left, F.Mono)

		local badgeTxt = if c.isNew then tr("НОВОЕ", "NEW") else string.format("LV. %d -> %d", math.max(1, (c.nextLv or 2) - 1), c.nextLv or 2)
		local badgePill = Instance.new("Frame")
		badgePill.BackgroundColor3 = if c.isNew then Color3.fromRGB(22, 42, 38) else Color3.fromRGB(36, 32, 24)
		badgePill.BorderSizePixel = 0
		badgePill.AnchorPoint = Vector2.new(1, 0)
		badgePill.Position = UDim2.new(1, -10, 0, 8)
		badgePill.AutomaticSize = Enum.AutomaticSize.X
		badgePill.Size = UDim2.fromOffset(0, 20)
		badgePill.Parent = btn
		UITheme.applyCorner(badgePill, 3)
		UITheme.applyPadding(badgePill, 0, 7, 0, 7)
		local bLbl = UITheme.makeLabel(badgePill, badgeTxt, UDim2.new(0, 0, 1, 0), UDim2.new(), if c.isNew then C.Teal else C.Gold, 10, Enum.TextXAlignment.Center, F.Mono)
		bLbl.AutomaticSize = Enum.AutomaticSize.X
		bLbl.TextWrapped = false

		-- Prominent Framed Custom Icon (ZERO text placeholders!)
		local iconRing = Instance.new("Frame")
		iconRing.BackgroundColor3 = C.GlassDark
		iconRing.BorderSizePixel = 0
		iconRing.AnchorPoint = Vector2.new(0.5, 0)
		iconRing.Position = UDim2.new(0.5, 0, 0, 38)
		iconRing.Size = UDim2.fromOffset(66, 66)
		iconRing.Active = false
		iconRing.Parent = btn
		UITheme.applyCorner(iconRing, 8)
		UITheme.applyBorder(iconRing, acc, 1, 0.25)
		IconRegistry.Mount(iconRing, c.id, 42, UDim2.fromScale(0.5, 0.5), acc, Vector2.new(0.5, 0.5))

		UITheme.makeLabel(btn, tr(c.titleRU or c.id, c.titleEN or c.id), UDim2.new(1, -20, 0, 24), UDim2.fromOffset(10, 114), C.TextPrimary, 14, Enum.TextXAlignment.Center, F.Heading)
		UITheme.makeLabel(btn, tr(c.descRU or "", c.descEN or ""), UDim2.new(1, -24, 0, 72), UDim2.fromOffset(12, 142), C.TextSecondary, 11, Enum.TextXAlignment.Center, F.Body)

		-- Refined Evolution Pair Badge with Paired Item Mini-Icon!
		if isEvoPair and pairId then
			local evoBar = Instance.new("Frame")
			evoBar.BackgroundColor3 = Color3.fromRGB(38, 31, 20)
			evoBar.BorderSizePixel = 0
			evoBar.Position = UDim2.new(0, 10, 1, -36)
			evoBar.Size = UDim2.new(1, -20, 0, 26)
			evoBar.Active = false
			evoBar.Parent = btn
			UITheme.applyCorner(evoBar, 4)
			UITheme.applyBorder(evoBar, C.BorderGold, 1, 0.1)

			local el = Instance.new("UIListLayout")
			el.FillDirection = Enum.FillDirection.Horizontal
			el.HorizontalAlignment = Enum.HorizontalAlignment.Center
			el.VerticalAlignment = Enum.VerticalAlignment.Center
			el.Padding = UDim.new(0, 6)
			el.Parent = evoBar

			local miniIcon = IconRegistry.Get(pairId, 14, C.Gold)
			miniIcon.Parent = evoBar
			local evoTxt = UITheme.makeLabel(evoBar, tr("Пара: ", "Pair: ") .. tostring(pairTitle), UDim2.new(0, 0, 1, 0), UDim2.new(), C.Gold, 10, Enum.TextXAlignment.Left, F.Mono)
			evoTxt.AutomaticSize = Enum.AutomaticSize.X
			evoTxt.TextWrapped = false
		end

		btn.MouseButton1Click:Connect(function()
			sfxClick()
			if banishMode then
				banishMode = false
				sendEvent("LevelUpUtility", { kind = "banish", banishIndex = i })
			else
				levelUpModal.Visible = false
				syncModalDim()
				sendEvent("SelectLevelUp", { index = i })
			end
		end)
	end

	-- Bottom Utility Buttons (ZERO emojis, ZERO blurry strokes!)
	local uBar = Instance.new("Frame")
	uBar.BackgroundTransparency = 1
	uBar.Position = UDim2.new(0, 18, 1, -52)
	uBar.Size = UDim2.new(1, -36, 0, 36)
	uBar.Parent = levelUpModal
	local ul = Instance.new("UIListLayout")
	ul.FillDirection = Enum.FillDirection.Horizontal
	ul.HorizontalAlignment = Enum.HorizontalAlignment.Center
	ul.Padding = UDim.new(0, 12)
	ul.Parent = uBar

	local rerolls = payload.rerolls or 0
	local skips = payload.skips or 0
	local banishes = payload.banishes or 0

	UITheme.makeButton(uBar, {
		text = string.format(tr("РЕРОЛЛ (x%d)", "REROLL (x%d)"), rerolls),
		size = UDim2.new(0.30, 0, 1, 0),
		accent = if rerolls > 0 then C.Teal else C.TextMuted,
		textColor = if rerolls > 0 then C.Teal else C.TextMuted,
		borderColor = if rerolls > 0 then C.Border else C.BorderSubtle,
		iconObj = IconRegistry.Get("reroll", 14, if rerolls > 0 then C.Teal else C.TextMuted),
		textSize = 12,
		onHoverClickSfx = sfxClick,
		onClick = function()
			if rerolls > 0 then sendEvent("LevelUpUtility", { kind = "reroll" }) end
		end,
	})

	UITheme.makeButton(uBar, {
		text = string.format(tr("ПРОПУСК +XP (x%d)", "SKIP +XP (x%d)"), skips),
		size = UDim2.new(0.30, 0, 1, 0),
		accent = if skips > 0 then C.Gold else C.TextMuted,
		textColor = if skips > 0 then C.Gold else C.TextMuted,
		borderColor = if skips > 0 then C.Border else C.BorderSubtle,
		iconObj = IconRegistry.Get("skip", 14, if skips > 0 then C.Gold else C.TextMuted),
		textSize = 12,
		onHoverClickSfx = sfxClick,
		onClick = function()
			if skips > 0 then
				levelUpModal.Visible = false
				syncModalDim()
				sendEvent("LevelUpUtility", { kind = "skip" })
			end
		end,
	})

	local banishBtn: TextButton? = nil
	local banishStroke: UIStroke? = nil
	banishBtn, banishStroke = UITheme.makeButton(uBar, {
		text = string.format(tr("ИЗГНАНИЕ (x%d)", "BANISH (x%d)"), banishes),
		size = UDim2.new(0.30, 0, 1, 0),
		accent = if banishes > 0 then C.Crimson else C.TextMuted,
		textColor = if banishes > 0 then C.Crimson else C.TextMuted,
		borderColor = if banishes > 0 then C.Border else C.BorderSubtle,
		iconObj = IconRegistry.Get("banish", 14, if banishes > 0 then C.Crimson else C.TextMuted),
		textSize = 12,
		onHoverClickSfx = sfxClick,
		onClick = function()
			if banishes > 0 then
				banishMode = not banishMode
				if banishBtn then
					banishBtn.BackgroundColor3 = if banishMode then Color3.fromRGB(58, 22, 26) else C.Surface
				end
				if banishStroke then
					banishStroke.Color = if banishMode then C.Crimson else C.Border
				end
			end
		end,
	})

	levelUpModal.Visible = true
	syncModalDim()
end

-- ============================================================================
-- LIVE MINIMAP BUILDER (Stage-Aware Top-Right Tactical Radar!)
-- ============================================================================
local function getMinimapBounds(stageId: string?): (number, number, number, number)
	local s = stageId or activeRunStageId or "stage_01"
	if s == "stage_02" or s == "library" then
		return -350, 350, -170, 170
	elseif s == "stage_03" or s == "mainframe" then
		return -275, 275, -275, 275
	elseif s == "stage_04" or s == "chapel" then
		return -285, 285, -285, 285
	end
	return -290, 290, -290, 290
end

local function worldToMiniUV(wx: number, wz: number): (number, number)
	local minX, maxX, minZ, maxZ = getMinimapBounds(activeRunStageId)
	local u = 0.06 + math.clamp((wx - minX) / (maxX - minX), 0, 1) * 0.88
	local v = 0.06 + math.clamp((wz - minZ) / (maxZ - minZ), 0, 1) * 0.88
	return u, v
end

local function buildMinimapContents(mapFrame: Frame, stageId: string?)
	local s = stageId or activeRunStageId or "stage_01"
	minimapBuiltStageId = s
	for _, ch in ipairs(mapFrame:GetChildren()) do
		ch:Destroy()
	end
	table.clear(minimapPOIPins)

	-- Subtle tactical crosshair grid
	for i = 1, 3 do
		local vl = Instance.new("Frame")
		vl.BackgroundColor3 = C.BorderSubtle; vl.BackgroundTransparency = 0.45; vl.BorderSizePixel = 0
		vl.Position = UDim2.fromScale(i * 0.25, 0); vl.Size = UDim2.new(0, 1, 1, 0); vl.Parent = mapFrame
		local hl = Instance.new("Frame")
		hl.BackgroundColor3 = C.BorderSubtle; hl.BackgroundTransparency = 0.45; hl.BorderSizePixel = 0
		hl.Position = UDim2.fromScale(0, i * 0.25); hl.Size = UDim2.new(1, 0, 0, 1); hl.Parent = mapFrame
	end

	local minX, maxX = getMinimapBounds(s)
	local MINI_W, MINI_H = 152, 142
	if VigilWorld.hasRiver(s) then
		-- Stage 1: Continuous Layered Reedwater River + Continuous Cobblestone Roads + 5 Gothic Bridges!
		local u0, v0 = worldToMiniUV(minX, VigilWorld.riverZ(minX))
		local prevX, prevY = u0 * MINI_W, v0 * MINI_H
		for rx = minX + 20, maxX, 20 do
			local u1, v1 = worldToMiniUV(rx, VigilWorld.riverZ(rx))
			local nx, ny = u1 * MINI_W, v1 * MINI_H
			drawMapLinePx(mapFrame, prevX, prevY, nx, ny, 7, Color3.fromRGB(28, 56, 76), 0.30, 2)
			drawMapLinePx(mapFrame, prevX, prevY, nx, ny, 4, Color3.fromRGB(22, 46, 66), 0.04, 2)
			prevX, prevY = nx, ny
		end
		for _, poly in ipairs(VigilWorld.Roads) do
			for i = 1, #poly - 1 do
				local u1, v1 = worldToMiniUV(poly[i][1], poly[i][2])
				local u2, v2 = worldToMiniUV(poly[i + 1][1], poly[i + 1][2])
				drawMapLinePx(mapFrame, u1 * MINI_W, v1 * MINI_H, u2 * MINI_W, v2 * MINI_H, 1.5, Color3.fromRGB(122, 134, 146), 0.24, 2)
			end
		end
		-- Moon Pool marker beside the central crossing
		local pool = VigilWorld.MoonPool
		if pool then
			local pu, pv = worldToMiniUV(pool.x, pool.z)
			local mpDot = Instance.new("Frame")
			mpDot.AnchorPoint = Vector2.new(0.5, 0.5); mpDot.Position = UDim2.fromScale(pu, pv)
			mpDot.Size = UDim2.fromOffset(8, 5); mpDot.BackgroundColor3 = Color3.fromRGB(48, 86, 118)
			mpDot.BorderSizePixel = 0; mpDot.ZIndex = 2; mpDot.Parent = mapFrame
			UITheme.applyCorner(mpDot, 3)
		end
		-- Clear crossing bars for all bridges from BridgeRegistry (StoneArch gold / IronTimber warm timber)
		for _, brDef in ipairs(BridgeRegistry.GetBridges(s)) do
			local u, v = worldToMiniUV(brDef.Center.X, brDef.Center.Y)
			local br = Instance.new("Frame")
			br.AnchorPoint = Vector2.new(0.5, 0.5); br.Position = UDim2.fromScale(u, v)
			br.Size = UDim2.fromOffset(5, 9)
			br.BackgroundColor3 = if brDef.Style == "IronTimber" then Color3.fromRGB(214, 168, 108) else C.Gold
			br.BorderSizePixel = 0; br.ZIndex = 4; br.Parent = mapFrame
			UITheme.applyCorner(br, 1)
			UITheme.applyBorder(br, Color3.fromRGB(22, 28, 38), 1, 0.15)
		end
		-- Scenic Waterfall markers on minimap (bright moon-blue cascade dots)
		for _, wfDef in ipairs(VigilWorld.getWaterfalls(s)) do
			local u, v = worldToMiniUV(wfDef.x, wfDef.z)
			local wfDot = Instance.new("Frame")
			wfDot.AnchorPoint = Vector2.new(0.5, 0.5); wfDot.Position = UDim2.fromScale(u, v)
			wfDot.Size = UDim2.fromOffset(5, 5)
			wfDot.BackgroundColor3 = Color3.fromRGB(156, 216, 255)
			wfDot.BorderSizePixel = 0; wfDot.ZIndex = 5; wfDot.Parent = mapFrame
			UITheme.applyCorner(wfDot, 3)
		end
	elseif s == "stage_02" or s == "library" then
		-- Stage 2: Grand Scriptorium Crimson Nave Carpet + 12 Marble Pillars
		local nave = Instance.new("Frame")
		nave.AnchorPoint = Vector2.new(0.5, 0.5); nave.Position = UDim2.fromScale(0.5, 0.5)
		nave.Size = UDim2.new(0.88, 0, 0.14, 0); nave.BackgroundColor3 = Color3.fromRGB(116, 30, 48)
		nave.BackgroundTransparency = 0.25; nave.BorderSizePixel = 0; nave.ZIndex = 2; nave.Parent = mapFrame
		UITheme.applyBorder(nave, C.Gold, 1, 0.45)
		for _, pl in ipairs(VigilWorld.Stage2Pillars) do
			local u, v = worldToMiniUV(pl.x, pl.z)
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0.5, 0.5); dot.Position = UDim2.fromScale(u, v)
			dot.Size = UDim2.fromOffset(3, 3); dot.BackgroundColor3 = Color3.fromRGB(196, 180, 146)
			dot.BorderSizePixel = 0; dot.ZIndex = 3; dot.Parent = mapFrame
		end
	elseif s == "stage_03" or s == "mainframe" then
		-- Stage 3: Ossuary Cyan Runic Grid + 8 Bone Pillars + Subterranean Aqueduct Waterfalls
		for _, wfDef in ipairs(VigilWorld.getWaterfalls(s)) do
			local u, v = worldToMiniUV(wfDef.x, wfDef.z)
			local wfDot = Instance.new("Frame")
			wfDot.AnchorPoint = Vector2.new(0.5, 0.5); wfDot.Position = UDim2.fromScale(u, v)
			wfDot.Size = UDim2.fromOffset(5, 5)
			wfDot.BackgroundColor3 = Color3.fromRGB(128, 232, 248)
			wfDot.BorderSizePixel = 0; wfDot.ZIndex = 5; wfDot.Parent = mapFrame
			UITheme.applyCorner(wfDot, 3)
		end
		for _, rowZ in ipairs({ -112, 0, 112 }) do
			local _, v = worldToMiniUV(0, rowZ)
			local bar = Instance.new("Frame")
			bar.AnchorPoint = Vector2.new(0.5, 0.5); bar.Position = UDim2.fromScale(0.5, v)
			bar.Size = UDim2.new(0.84, 0, 0, 1); bar.BackgroundColor3 = Color3.fromRGB(58, 174, 212)
			bar.BackgroundTransparency = 0.35; bar.BorderSizePixel = 0; bar.ZIndex = 2; bar.Parent = mapFrame
		end
		for _, colX in ipairs({ -112, 0, 112 }) do
			local u, _ = worldToMiniUV(colX, 0)
			local bar = Instance.new("Frame")
			bar.AnchorPoint = Vector2.new(0.5, 0.5); bar.Position = UDim2.fromScale(u, 0.5)
			bar.Size = UDim2.new(0, 1, 0.84, 0); bar.BackgroundColor3 = Color3.fromRGB(58, 174, 212)
			bar.BackgroundTransparency = 0.35; bar.BorderSizePixel = 0; bar.ZIndex = 2; bar.Parent = mapFrame
		end
		for _, pl in ipairs(VigilWorld.Stage3Pillars) do
			local u, v = worldToMiniUV(pl.x, pl.z)
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0.5, 0.5); dot.Position = UDim2.fromScale(u, v)
			dot.Size = UDim2.fromOffset(4, 4); dot.BackgroundColor3 = Color3.fromRGB(106, 218, 255)
			dot.BorderSizePixel = 0; dot.ZIndex = 3; dot.Parent = mapFrame
		end
	else
		-- Stage 4: Chapel of Ash Blood-Moon Sanctuary + 8 Ruined Obsidian Pillars
		local ring = Instance.new("Frame")
		ring.AnchorPoint = Vector2.new(0.5, 0.5); ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.Size = UDim2.fromOffset(26, 26); ring.BackgroundColor3 = Color3.fromRGB(128, 26, 24)
		ring.BackgroundTransparency = 0.60; ring.BorderSizePixel = 0; ring.ZIndex = 2; ring.Parent = mapFrame
		UITheme.applyCorner(ring, 13)
		UITheme.applyBorder(ring, Color3.fromRGB(246, 108, 66), 1.2, 0.2)
		for _, pl in ipairs(VigilWorld.Stage4Pillars) do
			local u, v = worldToMiniUV(pl.x, pl.z)
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0.5, 0.5); dot.Position = UDim2.fromScale(u, v)
			dot.Size = UDim2.fromOffset(4, 4); dot.BackgroundColor3 = Color3.fromRGB(246, 120, 68)
			dot.BorderSizePixel = 0; dot.ZIndex = 3; dot.Parent = mapFrame
			UITheme.applyCorner(dot, 2)
		end
	end

	-- Watchfire & Survey Station pins
	table.clear(minimapPinDots)
	for _, site in ipairs(getAllAtlasSites()) do
		local u, v = worldToMiniUV(site.x, site.z)
		local pin = Instance.new("Frame")
		pin.AnchorPoint = Vector2.new(0.5, 0.5); pin.Position = UDim2.fromScale(u, v)
		pin.Size = UDim2.fromOffset(5, 5)
		pin.BackgroundColor3 = if site.kind == "watchfire" then C.Gold else C.Teal
		pin.BorderSizePixel = 0; pin.ZIndex = 4; pin.Parent = mapFrame
		UITheme.applyCorner(pin, 3)
		minimapPinDots[site.id] = pin
	end

	-- Pooled nearby enemy / elite / boss blips (zero per-frame allocations!)
	table.clear(minimapMobBlips)
	for i = 1, 16 do
		local blip = Instance.new("Frame")
		blip.AnchorPoint = Vector2.new(0.5, 0.5)
		blip.Size = UDim2.fromOffset(3, 3)
		blip.BackgroundColor3 = C.Crimson
		blip.BorderSizePixel = 0
		blip.Visible = false
		blip.ZIndex = 5
		blip.Parent = mapFrame
		UITheme.applyCorner(blip, 2)
		minimapMobBlips[i] = blip
	end

	-- Player live indicator dot
	local pDot = Instance.new("Frame")
	pDot.AnchorPoint = Vector2.new(0.5, 0.5)
	pDot.Position = UDim2.fromScale(0.5, 0.5)
	pDot.Size = UDim2.fromOffset(7, 7)
	pDot.BackgroundColor3 = C.White
	pDot.BorderSizePixel = 0
	pDot.ZIndex = 7
	pDot.Parent = mapFrame
	UITheme.applyCorner(pDot, 4)
	UITheme.applyBorder(pDot, C.Teal, 1.5, 0)
	minimapPlayerDot = pDot
end

-- ============================================================================
-- INITIALIZATION
-- ============================================================================
function HudController.init(deps: any)
	playerGui = deps.playerGui
	gameEvent = deps.gameEvent
	graphicsMgr = deps.graphicsManager
	audioMgr = deps.audioManager
	worldRenderer = deps.worldRenderer
	touchActionCb = deps.onTouchAction

	local old = playerGui:FindFirstChild("AsciiTerminalHUD")
	if old then old:Destroy() end

	local gui = Instance.new("ScreenGui")
	gui.Name = "AsciiTerminalHUD"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	screenGui = gui

	-- Full-viewport Modal Dimmer (covers 100% of ultrawide screens!)
	local dim = Instance.new("Frame")
	dim.Name = "FullModalDim"
	dim.BackgroundColor3 = Color3.fromRGB(4, 6, 10)
	dim.BackgroundTransparency = UITheme.Transparency.ModalBackdrop
	dim.BorderSizePixel = 0
	dim.Size = UDim2.fromScale(1, 1)
	dim.Visible = false
	dim.ZIndex = 14
	dim.Parent = gui
	modalDim = dim

	local canvas = Instance.new("Frame")
	canvas.Name = "ModalCanvas"
	canvas.BackgroundTransparency = 1
	canvas.AnchorPoint = Vector2.new(0.5, 0.5)
	canvas.Position = UDim2.fromScale(0.5, 0.5)
	canvas.Size = UDim2.fromOffset(1220, 640)
	canvas.ZIndex = 20
	canvas.Parent = gui
	modalCanvas = canvas
	local sc = Instance.new("UIScale")
	sc.Parent = canvas
	uiScale = sc

	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveLayout)
	end
	pcall(function()
		GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(updateResponsiveLayout)
	end)

	-- ========================================================================
	-- 1. VIGIL HALL (MAIN LOBBY)
	-- ========================================================================
	local lRoot = UITheme.makeGlassPanel(canvas, UDim2.fromOffset(1180, 622), UDim2.fromScale(0.5, 0.5), UITheme.Radii.Modal, C.BorderGold, 0.06)
	lRoot.AnchorPoint = Vector2.new(0.5, 0.5)
	UITheme.addGothicFiligree(lRoot, C.BorderGold, true, true)
	lobbyRoot = lRoot

	local topHdr = Instance.new("Frame")
	topHdr.BackgroundColor3 = C.HeaderBar
	topHdr.BorderSizePixel = 0
	topHdr.Size = UDim2.new(1, -20, 0, 74)
	topHdr.Position = UDim2.fromOffset(10, 10)
	topHdr.Parent = lRoot
	UITheme.applyCorner(topHdr, 5)
	UITheme.applyBorder(topHdr, C.BorderGold, 1, 0.22)
	UITheme.applyStoneGradient(topHdr, Color3.fromRGB(255, 248, 236), Color3.fromRGB(145, 138, 132))
	UITheme.addGothicFiligree(topHdr, C.BorderGold, true, true)

	local crest = UITheme.makeGlassPanel(topHdr, UDim2.fromOffset(42, 42), UDim2.fromOffset(14, 16), 6, C.BorderGold, 0.04)
	UITheme.addGothicFiligree(crest, C.GoldBright, true, false)
	IconRegistry.Mount(crest, "beacon", 24, UDim2.fromScale(0.5, 0.5), C.GoldBright, Vector2.new(0.5, 0.5))

	UITheme.makeLabel(topHdr, "Cinder Vigil", UDim2.fromOffset(420, 28), UDim2.fromOffset(68, 12), C.TextPrimary, 21, Enum.TextXAlignment.Left, F.Display, true)
	lobbyTitleSubLbl = UITheme.makeLabel(topHdr, "◈  ЗАЛ ДОЗОРА  ·  НОЧНАЯ СТРАЖА И ВЫЖИВАНИЕ", UDim2.fromOffset(420, 18), UDim2.fromOffset(68, 42), C.Gold, 10, Enum.TextXAlignment.Left, F.Mono)

	-- Crisp Currency & Lifetime Stats Pills (Right side of lobby header)
	local statRow = Instance.new("Frame")
	statRow.BackgroundTransparency = 1
	statRow.Position = UDim2.new(1, -508, 0, 12)
	statRow.Size = UDim2.fromOffset(496, 26)
	statRow.Parent = topHdr
	local sl = Instance.new("UIListLayout")
	sl.FillDirection = Enum.FillDirection.Horizontal
	sl.HorizontalAlignment = Enum.HorizontalAlignment.Right
	sl.VerticalAlignment = Enum.VerticalAlignment.Center
	sl.Padding = UDim.new(0, 8)
	sl.Parent = statRow

	local function makeStatPill(iconKey: string, col: Color3, initTxt: string): TextLabel
		local p = Instance.new("Frame")
		p.BackgroundColor3 = C.Surface
		p.BorderSizePixel = 0
		p.AutomaticSize = Enum.AutomaticSize.X
		p.Size = UDim2.fromOffset(0, 26)
		p.Parent = statRow
		UITheme.applyCorner(p, 4)
		UITheme.applyBorder(p, C.Border, 1, 0.1)
		UITheme.applyStoneGradient(p)
		UITheme.applyPadding(p, 0, 10, 0, 8)
		local ll = Instance.new("UIListLayout")
		ll.FillDirection = Enum.FillDirection.Horizontal
		ll.VerticalAlignment = Enum.VerticalAlignment.Center
		ll.Padding = UDim.new(0, 6)
		ll.Parent = p
		IconRegistry.Get(iconKey, 13, col).Parent = p
		local lbl = UITheme.makeLabel(p, initTxt, UDim2.new(0, 0, 1, 0), UDim2.new(), col, 12, Enum.TextXAlignment.Left, F.Mono)
		lbl.AutomaticSize = Enum.AutomaticSize.X
		lbl.TextWrapped = false
		return lbl
	end

	lobbyGoldLbl = makeStatPill("gold", C.Gold, "250")
	lobbyCrystalLbl = makeStatPill("crystal", C.Violet, "40")
	lobbyKillsLbl = makeStatPill("kills", C.TextPrimary, "0")
	lobbyTimeLbl = makeStatPill("timer", C.Teal, "00:00")

	UITheme.makeButton(topHdr, {
		text = tr("Атлас · Школы", "Atlas · Schools"),
		size = UDim2.fromOffset(132, 24),
		pos = UDim2.new(1, -240, 0, 44),
		accent = C.Violet,
		textColor = C.TextPrimary,
		borderColor = C.Border,
		iconObj = IconRegistry.Get("bible", 12, C.Violet),
		textSize = 11,
		onHoverClickSfx = sfxClick,
		onClick = function()
			if gothicAtlas then gothicAtlas.Open("Schools", profile, lang, true) end
		end,
	})

	local _, _, lLbl = UITheme.makeButton(topHdr, {
		text = "RU / EN",
		size = UDim2.fromOffset(88, 24),
		pos = UDim2.new(1, -100, 0, 44),
		accent = C.Gold,
		textColor = C.Gold,
		borderColor = C.Border,
		textSize = 11,
		onHoverClickSfx = sfxClick,
		onClick = function()
			lang = if lang == "RU" then "EN" else "RU"
			Localization.setLanguage(lang)
			renderLobbyTab()
			rebuildHotkeyLegend()
			updateResponsiveLayout()
		end,
	})
	langBtnLbl = lLbl

	-- Left Navigation Rail
	local nav = Instance.new("Frame")
	nav.BackgroundColor3 = C.HeaderBar
	nav.BorderSizePixel = 0
	nav.Position = UDim2.fromOffset(10, 94)
	nav.Size = UDim2.fromOffset(222, 516)
	nav.Parent = lRoot
	UITheme.applyCorner(nav, 5)
	UITheme.applyBorder(nav, C.Border, 1, 0)
	UITheme.applyStoneGradient(nav, Color3.fromRGB(246, 240, 232), Color3.fromRGB(132, 128, 134))
	UITheme.applyPadding(nav, 10, 10, 10, 10)
	local nl = Instance.new("UIListLayout")
	nl.Padding = UDim.new(0, 8)
	nl.Parent = nav

	local tabs = {
		{ id = "launch", icon = "beacon", ru = "Ночной дозор", en = "Night Watch" },
		{ id = "reliquary", icon = "chest", ru = "Реликварии", en = "Reliquaries" },
		{ id = "gold", icon = "slash", ru = "Прокачка (G)", en = "Upgrades (G)" },
		{ id = "donate", icon = "altar", ru = "Алтарь и дары", en = "Altar & Gifts" },
		{ id = "grimoire", icon = "charter", ru = "Устав и гримуар", en = "Field Guide" },
		{ id = "hall", icon = "crown", ru = "Зал Славы", en = "Hall of Fame" },
		{ id = "settings", icon = "settings", ru = "Настройки", en = "Settings" },
	}
	for _, t in ipairs(tabs) do
		local ic = IconRegistry.Get(t.icon, 15, C.TextSecondary)
		local tb, st, lbl = UITheme.makeButton(nav, {
			text = tr(t.ru, t.en),
			size = UDim2.new(1, 0, 0, 42),
			accent = C.Gold,
			textColor = C.TextPrimary,
			iconObj = ic,
			iconGap = 10,
			alignLeft = true,
			textSize = 12,
			font = F.Heading,
			onHoverClickSfx = sfxClick,
			onClick = function()
				activeTab = t.id
				renderLobbyTab()
			end,
		})
		local actBar = Instance.new("Frame")
		actBar.Name = "ActiveGoldBar"
		actBar.BackgroundColor3 = C.GoldBright
		actBar.BorderSizePixel = 0
		actBar.Position = UDim2.fromOffset(2, 7)
		actBar.Size = UDim2.new(0, 3, 1, -14)
		actBar.Visible = (t.id == activeTab)
		actBar.Active = false
		actBar.ZIndex = 4
		actBar.Parent = tb
		UITheme.applyCorner(actBar, 2)
		tabButtons[t.id] = { btn = tb, stroke = st, lbl = lbl, icon = ic, activeBar = actBar }
	end

	-- Main Content Scroll
	local scrl = Instance.new("ScrollingFrame")
	scrl.BackgroundColor3 = C.GlassDark
	scrl.BackgroundTransparency = 0.05
	scrl.BorderSizePixel = 0
	scrl.Position = UDim2.fromOffset(242, 94)
	scrl.Size = UDim2.fromOffset(926, 444)
	scrl.CanvasSize = UDim2.new(0, 0, 0, 0)
	scrl.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scrl.ScrollBarThickness = 5
	scrl.ScrollBarImageColor3 = C.Gold
	scrl.Parent = lRoot
	UITheme.applyCorner(scrl, 5)
	UITheme.applyBorder(scrl, C.Border, 1, 0)
	UITheme.applyStoneGradient(scrl, Color3.fromRGB(246, 240, 232), Color3.fromRGB(142, 138, 146))
	UITheme.applyPadding(scrl, 12, 12, 14, 12)
	local rl = Instance.new("UIListLayout")
	rl.Padding = UDim.new(0, 10)
	rl.SortOrder = Enum.SortOrder.LayoutOrder
	rl.Parent = scrl
	lobbyContent = scrl

	-- Pinned Bottom Launch Bar (Launch tab: Start button ALWAYS visible!)
	local fBar = UITheme.makeGlassPanel(lRoot, UDim2.fromOffset(926, 60), UDim2.fromOffset(242, 550), 5, C.BorderGold, 0.04)
	UITheme.addGothicFiligree(fBar, C.BorderGold, true, true)
	lobbyFooterBar = fBar

	-- ========================================================================
	-- 2. MINIMALIST REFERENCE-MATCHED COMBAT HUD (Zero bulky top menu bar!)
	-- ========================================================================
	local rRoot = Instance.new("Frame")
	rRoot.Name = "CombatHUD"
	rRoot.BackgroundTransparency = 1
	rRoot.Size = UDim2.fromScale(1, 1)
	rRoot.Visible = false
	rRoot.ZIndex = 2
	rRoot.Parent = gui
	runRoot = rRoot

	local topSafe = getTopSafe()

	-- TOP-LEFT: Compact Health & Level/XP Dark-Gothic Reliquary Card
	local tlPanel = UITheme.makeGlassPanel(rRoot, UDim2.fromOffset(258, 72), UDim2.fromOffset(16, topSafe + 10), 5, C.BorderGold, 0.14)
	tlPanel.Name = "VitalsPanel"
	tlPanel.Active = false
	UITheme.addGothicFiligree(tlPanel, C.BorderGold, true, true)
	topLeftPanel = tlPanel

	-- Health Row
	IconRegistry.Mount(tlPanel, "health", 13, UDim2.fromOffset(10, 9), C.Crimson)
	hpTitleLbl = UITheme.makeLabel(tlPanel, tr("Здоровье", "Health"), UDim2.fromOffset(110, 15), UDim2.fromOffset(28, 8), C.TextPrimary, 11, Enum.TextXAlignment.Left, F.Heading)
	hpReadoutLbl = UITheme.makeLabel(tlPanel, "120 / 120", UDim2.fromOffset(132, 15), UDim2.new(1, -142, 0, 8), C.TextPrimary, 11, Enum.TextXAlignment.Right, F.Mono)
	hpReadoutLbl.RichText = true

	local hpTrack = Instance.new("Frame")
	hpTrack.BackgroundColor3 = C.ObsidianDeep
	hpTrack.BorderSizePixel = 0
	hpTrack.Position = UDim2.fromOffset(10, 26)
	hpTrack.Size = UDim2.new(1, -20, 0, 8)
	hpTrack.ClipsDescendants = true
	hpTrack.Parent = tlPanel
	UITheme.applyCorner(hpTrack, UITheme.Radii.Bar)

	local hpTrail = Instance.new("Frame")
	hpTrail.BackgroundColor3 = C.White
	hpTrail.BackgroundTransparency = 0.25
	hpTrail.BorderSizePixel = 0
	hpTrail.Size = UDim2.fromScale(1, 1)
	hpTrail.ZIndex = 1
	hpTrail.Parent = hpTrack
	hpTrailBar = hpTrail

	local hpFill = Instance.new("Frame")
	hpFill.BackgroundColor3 = C.Crimson
	hpFill.BorderSizePixel = 0
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.ZIndex = 2
	hpFill.Parent = hpTrack
	UITheme.applyCorner(hpFill, UITheme.Radii.Bar)
	UITheme.decorateProgressBar(hpTrack, hpFill, Color3.fromRGB(255, 136, 130), Color3.fromRGB(124, 24, 34), C.Border)
	hpFillBar = hpFill

	local bsFill = Instance.new("Frame")
	bsFill.Name = "BloodShieldOverlay"
	bsFill.BackgroundColor3 = Color3.fromRGB(255, 76, 128)
	bsFill.BorderSizePixel = 0
	bsFill.Position = UDim2.fromOffset(0, 0)
	bsFill.Size = UDim2.new(0, 0, 0, 3)
	bsFill.Visible = false
	bsFill.ZIndex = 4
	bsFill.Parent = hpTrack
	UITheme.applyCorner(bsFill, 2)
	bloodShieldBar = bsFill

	-- Active Vigil Vow Badges Row (compact dark-glass pills directly beneath VitalsPanel)
	local vRow = Instance.new("Frame")
	vRow.Name = "ActiveVowsRow"
	vRow.BackgroundTransparency = 1
	vRow.Position = UDim2.fromOffset(16, topSafe + 88)
	vRow.Size = UDim2.fromOffset(380, 24)
	vRow.Visible = false
	vRow.Active = false
	vRow.Parent = rRoot
	local vLay = Instance.new("UIListLayout")
	vLay.FillDirection = Enum.FillDirection.Horizontal
	vLay.VerticalAlignment = Enum.VerticalAlignment.Center
	vLay.Padding = UDim.new(0, 5)
	vLay.SortOrder = Enum.SortOrder.LayoutOrder
	vLay.Parent = vRow
	vowBadgesRow = vRow

	-- Level / XP Row
	IconRegistry.Mount(tlPanel, "xp", 13, UDim2.fromOffset(10, 41), C.Teal)
	xpTitleLbl = UITheme.makeLabel(tlPanel, tr("Уровень 1", "Level 1"), UDim2.fromOffset(110, 15), UDim2.fromOffset(28, 40), C.Teal, 11, Enum.TextXAlignment.Left, F.Heading)
	xpReadoutLbl = UITheme.makeLabel(tlPanel, "0 / 12 XP", UDim2.fromOffset(112, 15), UDim2.new(1, -122, 0, 40), C.TextSecondary, 10, Enum.TextXAlignment.Right, F.Mono)

	local xpTrack = Instance.new("Frame")
	xpTrack.BackgroundColor3 = Color3.fromRGB(16, 26, 28)
	xpTrack.BorderSizePixel = 0
	xpTrack.Position = UDim2.fromOffset(10, 58)
	xpTrack.Size = UDim2.new(1, -20, 0, 6)
	xpTrack.ClipsDescendants = true
	xpTrack.Parent = tlPanel
	UITheme.applyCorner(xpTrack, UITheme.Radii.Bar)

	local xpFill = Instance.new("Frame")
	xpFill.BackgroundColor3 = C.Teal
	xpFill.BorderSizePixel = 0
	xpFill.Size = UDim2.fromScale(0, 1)
	xpFill.Parent = xpTrack
	UITheme.applyCorner(xpFill, UITheme.Radii.Bar)
	UITheme.decorateProgressBar(xpTrack, xpFill, Color3.fromRGB(162, 246, 224), Color3.fromRGB(34, 118, 108), C.Border)
	xpFillBar = xpFill

	-- TOP-CENTER: Sleek Gothic Status Reliquary Pill (Wave ◆ Timer ◆ Gold ◆ Kills)
	local tcWrap = Instance.new("Frame")
	tcWrap.Name = "TopCenterPillWrap"
	tcWrap.BackgroundTransparency = 1
	tcWrap.Position = UDim2.new(0.5, -210, 0, topSafe + 10)
	tcWrap.Size = UDim2.fromOffset(420, 52)
	tcWrap.Active = false
	tcWrap.Parent = rRoot
	topCenterWrap = tcWrap

	local pill = UITheme.makeGlassPanel(tcWrap, UDim2.fromOffset(0, 32), UDim2.new(0.5, 0, 0, 0), 5, C.BorderGold, 0.14)
	pill.AnchorPoint = Vector2.new(0.5, 0)
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.Active = false
	UITheme.applyPadding(pill, 0, 16, 0, 16)
	local pl = Instance.new("UIListLayout")
	pl.FillDirection = Enum.FillDirection.Horizontal
	pl.HorizontalAlignment = Enum.HorizontalAlignment.Center
	pl.VerticalAlignment = Enum.VerticalAlignment.Center
	pl.SortOrder = Enum.SortOrder.LayoutOrder
	pl.Padding = UDim.new(0, 10)
	pl.Parent = pill

	local function makePillStat(iconKey: string, col: Color3, initTxt: string, order: number): (Frame, TextLabel)
		local seg = Instance.new("Frame")
		seg.BackgroundTransparency = 1
		seg.AutomaticSize = Enum.AutomaticSize.X
		seg.Size = UDim2.fromOffset(0, 24)
		seg.LayoutOrder = order
		seg.Parent = pill
		local rl2 = Instance.new("UIListLayout")
		rl2.FillDirection = Enum.FillDirection.Horizontal
		rl2.VerticalAlignment = Enum.VerticalAlignment.Center
		rl2.SortOrder = Enum.SortOrder.LayoutOrder
		rl2.Padding = UDim.new(0, 5)
		rl2.Parent = seg
		local ico = IconRegistry.Get(iconKey, 13, col)
		ico.LayoutOrder = 1
		ico.Parent = seg
		local lb = UITheme.makeLabel(seg, initTxt, UDim2.new(0, 0, 1, 0), UDim2.new(), col, 12, Enum.TextXAlignment.Left, F.Mono)
		lb.AutomaticSize = Enum.AutomaticSize.X
		lb.TextWrapped = false
		lb.LayoutOrder = 2
		return seg, lb
	end
	local function addPillSep(order: number): Frame
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.BorderSizePixel = 0
		holder.Size = UDim2.fromOffset(6, 14)
		holder.LayoutOrder = order
		holder.Parent = pill
		local dia = Instance.new("Frame")
		dia.AnchorPoint = Vector2.new(0.5, 0.5)
		dia.Position = UDim2.fromScale(0.5, 0.5)
		dia.Size = UDim2.fromOffset(4, 4)
		dia.Rotation = 45
		dia.BackgroundColor3 = C.BorderGold
		dia.BackgroundTransparency = 0.25
		dia.BorderSizePixel = 0
		dia.Parent = holder
		return holder
	end

	local _, wLbl = makePillStat("wave", C.Teal, tr("Волна 1", "Wave 1"), 1)
	pillWaveLbl = wLbl
	addPillSep(2)
	local _, tLbl = makePillStat("timer", C.TextPrimary, "00:00", 3)
	pillTimerLbl = tLbl
	addPillSep(4)
	local _, gLbl = makePillStat("gold", C.Gold, "0", 5)
	pillGoldLbl = gLbl
	addPillSep(6)
	local _, kLbl = makePillStat("kills", C.Crimson, "0", 7)
	pillKillsLbl = kLbl
	local cSep = addPillSep(8)
	cSep.Visible = false
	pillCrystalSep = cSep
	local cWrap, cLbl = makePillStat("crystal", C.Violet, "0", 9)
	cWrap.Visible = false
	pillCrystalWrap = cWrap
	pillCrystalLbl = cLbl

	districtSubLbl = UITheme.makeLabel(tcWrap, "◈ " .. tr("ДВОР ФОНАРЕЙ", "LANTERN COURT") .. " ◈", UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 35), Color3.fromRGB(210, 192, 152), 10, Enum.TextXAlignment.Center, F.Mono, true)

	-- TOP-RIGHT: Live Minimap + Vigil Objective/Dash + Icon-Only Utility Rail
	local trStack = Instance.new("Frame")
	trStack.Name = "TopRightStack"
	trStack.BackgroundTransparency = 1
	trStack.Position = UDim2.new(1, -168, 0, topSafe + 10)
	trStack.Size = UDim2.fromOffset(152, 246)
	trStack.Parent = rRoot
	topRightStack = trStack

	local trList = Instance.new("UIListLayout")
	trList.Padding = UDim.new(0, 6)
	trList.SortOrder = Enum.SortOrder.LayoutOrder
	trList.Parent = trStack

	-- Minimap Card (clickable -> opens full River Atlas!)
	local mapBtn = Instance.new("TextButton")
	mapBtn.Name = "MinimapCard"
	mapBtn.BackgroundColor3 = Color3.fromRGB(11, 13, 18)
	mapBtn.BackgroundTransparency = 0.08
	mapBtn.BorderSizePixel = 0
	mapBtn.Size = UDim2.fromOffset(152, 142)
	mapBtn.AutoButtonColor = false
	mapBtn.Text = ""
	mapBtn.ClipsDescendants = true
	mapBtn.LayoutOrder = 1
	mapBtn.Parent = trStack
	UITheme.applyCorner(mapBtn, 5)
	local mapStroke = UITheme.applyBorder(mapBtn, C.BorderGold, 1.2, 0.1)
	UITheme.attachHover(mapBtn, Color3.fromRGB(11, 13, 18), Color3.fromRGB(18, 20, 26), mapStroke, C.BorderGold, C.GoldBright)
	mapBtn.MouseButton1Click:Connect(function()
		sfxClick()
		HudController.toggleAtlas()
	end)

	local mapInner = Instance.new("Frame")
	mapInner.BackgroundTransparency = 1
	mapInner.Size = UDim2.fromScale(1, 1)
	mapInner.Active = false
	mapInner.Parent = mapBtn
	minimapCanvas = mapInner
	buildMinimapContents(mapInner)

	UITheme.addGothicFiligree(mapBtn, C.BorderGold, true, true)
	local mapFil = mapBtn:FindFirstChild("_GothicFiligree")
	if mapFil and mapFil:IsA("GuiObject") then
		mapFil.ZIndex = 9
	end
	local compassDirs = {
		{ txt = "N", pos = UDim2.new(0.5, -6, 0, 2) },
		{ txt = "S", pos = UDim2.new(0.5, -6, 1, -13) },
		{ txt = "W", pos = UDim2.new(0, 4, 0.5, -6) },
		{ txt = "E", pos = UDim2.new(1, -14, 0.5, -6) },
	}
	for _, cd in ipairs(compassDirs) do
		local cl = UITheme.makeLabel(mapBtn, cd.txt, UDim2.fromOffset(12, 11), cd.pos, C.Gold, 8, Enum.TextXAlignment.Center, F.Mono)
		cl.TextTransparency = 0.36
		cl.ZIndex = 9
		cl.Active = false
	end

	local mapCornerTag = UITheme.makeLabel(mapBtn, "[G]", UDim2.fromOffset(26, 14), UDim2.new(1, -28, 1, -16), C.Gold, 9, Enum.TextXAlignment.Right, F.Mono)
	mapCornerTag.ZIndex = 10

	-- Compact Vigil Status & Dash Cooldown Card
	local vCard = UITheme.makeGlassPanel(trStack, UDim2.fromOffset(152, 58), UDim2.new(), 5, C.Border, 0.14)
	vCard.LayoutOrder = 2
	vCard.Active = false
	UITheme.addGothicFiligree(vCard, C.BorderGold, false, true)

	IconRegistry.Mount(vCard, "beacon", 12, UDim2.fromOffset(8, 7), C.Gold)
	vigilGoalLbl = UITheme.makeLabel(vCard, tr("Маяки 0/3", "Beacons 0/3"), UDim2.fromOffset(122, 14), UDim2.fromOffset(24, 6), C.Gold, 11, Enum.TextXAlignment.Left, F.Mono)
	vigilBearingLbl = UITheme.makeLabel(vCard, tr("Рынок · В 64м", "Market · E 64m"), UDim2.fromOffset(136, 14), UDim2.fromOffset(8, 22), C.TextSecondary, 10, Enum.TextXAlignment.Left, F.Body)

	IconRegistry.Mount(vCard, "dash", 11, UDim2.fromOffset(8, 41), C.Teal)
	dashLbl = UITheme.makeLabel(vCard, tr("Рывок", "Dash"), UDim2.fromOffset(44, 12), UDim2.fromOffset(22, 40), C.TextSecondary, 9, Enum.TextXAlignment.Left, F.Mono)
	local dTrack = Instance.new("Frame")
	dTrack.BackgroundColor3 = C.ObsidianDeep
	dTrack.BorderSizePixel = 0
	dTrack.Position = UDim2.fromOffset(66, 44)
	dTrack.Size = UDim2.fromOffset(78, 5)
	dTrack.ClipsDescendants = true
	dTrack.Parent = vCard
	UITheme.applyCorner(dTrack, 2)
	local dFill = Instance.new("Frame")
	dFill.BackgroundColor3 = C.Gold
	dFill.BorderSizePixel = 0
	dFill.Size = UDim2.fromScale(1, 1)
	dFill.Parent = dTrack
	UITheme.applyCorner(dFill, 2)
	UITheme.decorateProgressBar(dTrack, dFill, Color3.fromRGB(255, 236, 174), Color3.fromRGB(152, 108, 42), C.Border)
	dashFillBar = dFill

	-- Discreet Icon-Only Utility Rail (6 crisp 22x24 dark-glass buttons = 152px exact!)
	local utilRail = Instance.new("Frame")
	utilRail.BackgroundTransparency = 1
	utilRail.Size = UDim2.fromOffset(152, 26)
	utilRail.LayoutOrder = 3
	utilRail.Parent = trStack
	local ul2 = Instance.new("UIListLayout")
	ul2.FillDirection = Enum.FillDirection.Horizontal
	ul2.HorizontalAlignment = Enum.HorizontalAlignment.Right
	ul2.Padding = UDim.new(0, 4)
	ul2.Parent = utilRail

	local function makeIconUtilBtn(iconKey: string, col: Color3, cb: () -> ()): (TextButton, Frame)
		local b = Instance.new("TextButton")
		b.BackgroundColor3 = C.GlassDark
		b.BackgroundTransparency = 0.12
		b.BorderSizePixel = 0
		b.Size = UDim2.fromOffset(22, 24)
		b.AutoButtonColor = false
		b.Text = ""
		b.Parent = utilRail
		UITheme.applyCorner(b, 4)
		local st = UITheme.applyBorder(b, C.Border, 1, 0)
		UITheme.applyStoneGradient(b)
		local bev = Instance.new("Frame")
		bev.BackgroundColor3 = C.IronHighlight
		bev.BackgroundTransparency = 0.68
		bev.BorderSizePixel = 0
		bev.Position = UDim2.fromOffset(2, 1)
		bev.Size = UDim2.new(1, -4, 0, 1)
		bev.Active = false
		bev.Parent = b
		UITheme.attachHover(b, C.GlassDark, C.SurfaceHover, st, C.Border, col)
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.fromScale(1, 1)
		holder.Active = false
		holder.Parent = b
		IconRegistry.Mount(holder, iconKey, 13, UDim2.fromScale(0.5, 0.5), col, Vector2.new(0.5, 0.5))
		b.MouseButton1Click:Connect(function()
			sfxClick()
			cb()
		end)
		return b, holder
	end

	makeIconUtilBtn("atlas", C.Gold, function() HudController.toggleAtlas() end)
	makeIconUtilBtn("charter", C.TextPrimary, function() openDrawer("grimoire") end)
	makeIconUtilBtn("altar", C.Violet, function() openDrawer("donate") end)
	makeIconUtilBtn("settings", C.Teal, function() openDrawer("settings") end)
	soundUtilBtn, soundUtilIconHolder = makeIconUtilBtn("sound_on", C.Gold, function() HudController.toggleMute() end)
	makeIconUtilBtn("pause", C.TextPrimary, function() HudController.togglePause() end)

	-- Boss Bar & Narrative Banner
	local bb = UITheme.makeGlassPanel(rRoot, UDim2.fromOffset(420, 24), UDim2.new(0.5, -210, 0, topSafe + 66), 4, C.BorderGold, 0.08)
	bb.Visible = false
	bb.ClipsDescendants = true
	local bf = Instance.new("Frame")
	bf.BackgroundColor3 = C.Crimson
	bf.BorderSizePixel = 0
	bf.Size = UDim2.fromScale(1, 1)
	bf.ZIndex = 2
	bf.Parent = bb
	UITheme.applyCorner(bf, 4)
	UITheme.decorateProgressBar(bb, bf, Color3.fromRGB(255, 118, 126), Color3.fromRGB(116, 20, 32), C.BorderGold)
	UITheme.addGothicFiligree(bb, C.BorderGold, true, false)
	local bbFil = bb:FindFirstChild("_GothicFiligree")
	if bbFil and bbFil:IsA("GuiObject") then bbFil.ZIndex = 4 end
	bossHpFill = bf
	bossNameLbl = UITheme.makeLabel(bb, "◆  BELL WARDEN  ◆", UDim2.fromScale(1, 1), UDim2.new(), C.White, 11, Enum.TextXAlignment.Center, F.Heading, true)
	bossNameLbl.ZIndex = 5
	bossBarWrap = bb

	waveBannerLbl = UITheme.makeLabel(rRoot, "", UDim2.fromOffset(620, 32), UDim2.new(0.5, -310, 0, topSafe + 98), C.Gold, 16, Enum.TextXAlignment.Center, F.Display, true)
	waveBannerLbl.Visible = false

	-- BOTTOM-LEFT: Compact Weapon & Passive Icon Build Strip
	local wr = Instance.new("Frame")
	wr.BackgroundTransparency = 1
	wr.Position = UDim2.new(0, 16, 1, -92)
	wr.Size = UDim2.fromOffset(310, 38)
	wr.Active = false
	wr.Parent = rRoot
	local wl = Instance.new("UIListLayout"); wl.FillDirection = Enum.FillDirection.Horizontal; wl.Padding = UDim.new(0, 5); wl.Parent = wr
	weaponRow = wr

	local pr = Instance.new("Frame")
	pr.BackgroundTransparency = 1
	pr.Position = UDim2.new(0, 16, 1, -48)
	pr.Size = UDim2.fromOffset(310, 32)
	pr.Active = false
	pr.Parent = rRoot
	local pl2 = Instance.new("UIListLayout"); pl2.FillDirection = Enum.FillDirection.Horizontal; pl2.Padding = UDim.new(0, 5); pl2.Parent = pr
	passiveRow = pr

	-- BOTTOM-CENTER: Context Interaction Prompt & Subtle Hint Strip
	local iBox = UITheme.makeGlassPanel(rRoot, UDim2.fromOffset(340, 30), UDim2.new(0.5, 0, 1, -44), 5, C.BorderGold, 0.08)
	iBox.AnchorPoint = Vector2.new(0.5, 1)
	iBox.Visible = false
	iBox.Active = false
	UITheme.addGothicFiligree(iBox, C.GoldBright, true, true)
	interactionLbl = UITheme.makeLabel(iBox, "[ E ]  Зажечь маяк", UDim2.new(1, -16, 1, 0), UDim2.fromOffset(8, 0), C.GoldBright, 12, Enum.TextXAlignment.Center, F.Mono)
	interactionBox = iBox

	local hStrip = UITheme.makeGlassPanel(rRoot, UDim2.fromOffset(440, 24), UDim2.new(0.5, 0, 1, -14), 4, C.Border, 0.24)
	hStrip.AnchorPoint = Vector2.new(0.5, 1)
	hStrip.Active = false
	UITheme.addGothicFiligree(hStrip, C.Border, false, false)
	hintStripLbl = UITheme.makeLabel(hStrip, tr("Зажгите 3 маяка-костра. Следуйте по каменным тропам к колоколу и станциям.", "Kindle 3 beacons. Follow stone paths to shrines and the watch bell."), UDim2.new(1, -16, 1, 0), UDim2.fromOffset(8, 0), C.TextSecondary, 10, Enum.TextXAlignment.Center, F.Body)
	hintStrip = hStrip

	-- 60-Second New-Player Onboarding Ribbon (auto-hides once completed or dismissed!)
	local obBox = UITheme.makeGlassPanel(rRoot, UDim2.fromOffset(490, 32), UDim2.new(0.5, 0, 1, -80), 5, C.BorderGold, 0.08)
	obBox.Name = "OnboardingRibbon"
	obBox.AnchorPoint = Vector2.new(0.5, 1)
	obBox.Visible = false
	UITheme.addGothicFiligree(obBox, C.BorderGold, true, false)
	onboardingLbl = UITheme.makeLabel(obBox, "", UDim2.new(1, -44, 1, 0), UDim2.fromOffset(10, 0), C.GoldBright, 10, Enum.TextXAlignment.Left, F.Mono)
	UITheme.makeButton(obBox, {
		text = "✕",
		size = UDim2.fromOffset(22, 22),
		pos = UDim2.new(1, -28, 0.5, -11),
		accent = C.BorderGold,
		textColor = C.TextSecondary,
		textSize = 10,
		onClick = function()
			onboardingDismissed = true
			if onboardingBox then onboardingBox.Visible = false end
			sendEvent("CompleteOnboarding", {})
		end,
	})
	onboardingBox = obBox

	-- BOTTOM-RIGHT CORNER: Live Ability Cooldown Tiles (LMB Strike + SHIFT Dash)
	local abPanel = Instance.new("Frame")
	abPanel.Name = "AbilityCooldownsPanel"
	abPanel.BackgroundTransparency = 1
	abPanel.AnchorPoint = Vector2.new(1, 1)
	abPanel.Position = UDim2.new(1, -16, 1, -44)
	abPanel.Size = UDim2.fromOffset(180, 82)
	abPanel.Active = false
	abPanel.Parent = rRoot
	local abLayout = Instance.new("UIListLayout")
	abLayout.FillDirection = Enum.FillDirection.Horizontal
	abLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	abLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	abLayout.Padding = UDim.new(0, 8)
	abLayout.Parent = abPanel
	abilityCdPanel = abPanel

	local function buildAbilityTile(name: string, iconKey: string, keyTxt: string, statusTxt: string, accent: Color3, withComboPips: boolean): AbilityTileRefs
		local tile = Instance.new("Frame")
		tile.Name = name
		tile.BackgroundColor3 = C.GlassDark
		tile.BackgroundTransparency = 0.08
		tile.BorderSizePixel = 0
		tile.Size = UDim2.fromOffset(86, 80)
		tile.ClipsDescendants = true
		tile.Active = false
		tile.Parent = abPanel
		UITheme.applyCorner(tile, 6)
		local st = UITheme.applyBorder(tile, accent, 1.5, 0.12)
		UITheme.applyStoneGradient(tile)
		UITheme.addGothicFiligree(tile, accent, true, false)
		local tFil = tile:FindFirstChild("_GothicFiligree")
		if tFil and tFil:IsA("GuiObject") then tFil.ZIndex = 5 end

		-- Top header label (ability name)
		local sLbl = UITheme.makeLabel(tile, statusTxt, UDim2.new(1, -8, 0, 14), UDim2.fromOffset(5, 4), accent, 10, Enum.TextXAlignment.Left, F.Mono)
		sLbl.ZIndex = 6

		-- Optional 3-hit forged diamond combo pip strip (top-right on LMB tile)
		local pips: { Frame }? = nil
		if withComboPips then
			local pipRow = Instance.new("Frame")
			pipRow.BackgroundTransparency = 1
			pipRow.Position = UDim2.new(1, -30, 0, 7)
			pipRow.Size = UDim2.fromOffset(25, 8)
			pipRow.ZIndex = 7
			pipRow.Parent = tile
			local pl = Instance.new("UIListLayout")
			pl.FillDirection = Enum.FillDirection.Horizontal
			pl.HorizontalAlignment = Enum.HorizontalAlignment.Right
			pl.VerticalAlignment = Enum.VerticalAlignment.Center
			pl.Padding = UDim.new(0, 4)
			pl.Parent = pipRow
			local list = {}
			for i = 1, 3 do
				local dot = Instance.new("Frame")
				dot.Size = UDim2.fromOffset(5, 5)
				dot.Rotation = 45
				dot.BorderSizePixel = 0
				dot.BackgroundColor3 = if i == 1 then accent else C.Border
				dot.ZIndex = 7
				dot.Parent = pipRow
				UITheme.applyCorner(dot, 1)
				table.insert(list, dot)
			end
			pips = list
		end

		-- Centered icon holder
		local iHolder = Instance.new("Frame")
		iHolder.BackgroundTransparency = 1
		iHolder.AnchorPoint = Vector2.new(0.5, 0.5)
		iHolder.Position = UDim2.new(0.5, 0, 0.46, 0)
		iHolder.Size = UDim2.fromOffset(28, 28)
		iHolder.ZIndex = 3
		iHolder.Parent = tile
		IconRegistry.Mount(iHolder, iconKey, 24, UDim2.fromScale(0.5, 0.5), accent, Vector2.new(0.5, 0.5))

		-- Vertical cooldown sweep curtain
		local curtain = Instance.new("Frame")
		curtain.Name = "CooldownCurtain"
		curtain.AnchorPoint = Vector2.new(0, 1)
		curtain.Position = UDim2.fromScale(0, 1)
		curtain.Size = UDim2.fromScale(1, 0)
		curtain.BackgroundColor3 = Color3.fromRGB(6, 8, 12)
		curtain.BackgroundTransparency = 0.28
		curtain.BorderSizePixel = 0
		curtain.ZIndex = 4
		curtain.Parent = tile

		-- Bold numeric countdown readout (visible while cooling down!)
		local cdLbl = UITheme.makeLabel(tile, "", UDim2.new(1, -6, 0, 26), UDim2.new(0, 3, 0.46, -13), C.White, 19, Enum.TextXAlignment.Center, F.Mono, true)
		cdLbl.ZIndex = 8
		cdLbl.Visible = false

		-- Thin progress bar above bottom key badge
		local barTrack = Instance.new("Frame")
		barTrack.BackgroundColor3 = Color3.fromRGB(22, 26, 34)
		barTrack.BorderSizePixel = 0
		barTrack.Position = UDim2.new(0, 6, 1, -21)
		barTrack.Size = UDim2.new(1, -12, 0, 4)
		barTrack.ClipsDescendants = true
		barTrack.ZIndex = 6
		barTrack.Parent = tile
		UITheme.applyCorner(barTrack, 2)

		local barFill = Instance.new("Frame")
		barFill.BackgroundColor3 = accent
		barFill.BorderSizePixel = 0
		barFill.Size = UDim2.fromScale(1, 1)
		barFill.ZIndex = 6
		barFill.Parent = barTrack
		UITheme.applyCorner(barFill, 2)
		UITheme.decorateProgressBar(barTrack, barFill, Color3.fromRGB(255, 244, 222), Color3.fromRGB(132, 120, 112), C.Border)

		-- Bottom hotkey badge
		local kLbl = UITheme.makeLabel(tile, keyTxt, UDim2.new(1, -8, 0, 14), UDim2.new(0, 4, 1, -16), C.Gold, 10, Enum.TextXAlignment.Center, F.Mono)
		kLbl.ZIndex = 6

		return {
			root = tile,
			stroke = st,
			iconHolder = iHolder,
			curtain = curtain,
			cdLbl = cdLbl,
			statusLbl = sLbl,
			keyLbl = kLbl,
			barFill = barFill,
			pips = pips,
		}
	end

	slashTile = buildAbilityTile("SlashCooldownTile", "slash", tr("[ЛКМ]", "[LMB]"), tr("УДАР", "HIT"), C.Gold, true)
	dashTile = buildAbilityTile("DashCooldownTile", "dash", "[SHIFT]", tr("РЫВОК", "DASH"), C.Teal, false)

	-- BOTTOM-RIGHT: Ultra-Clean Hotkey Micro-Pills
	local hkWrap = Instance.new("Frame")
	hkWrap.Name = "HotkeyLegend"
	hkWrap.BackgroundTransparency = 1
	hkWrap.AnchorPoint = Vector2.new(1, 1)
	hkWrap.Position = UDim2.new(1, -16, 1, -14)
	hkWrap.Size = UDim2.fromOffset(520, 24)
	hkWrap.Active = false
	hkWrap.Parent = rRoot
	local hkl = Instance.new("UIListLayout")
	hkl.FillDirection = Enum.FillDirection.Horizontal
	hkl.HorizontalAlignment = Enum.HorizontalAlignment.Right
	hkl.VerticalAlignment = Enum.VerticalAlignment.Center
	hkl.Padding = UDim.new(0, 5)
	hkl.SortOrder = Enum.SortOrder.LayoutOrder
	hkl.Parent = hkWrap
	hotkeyWrap = hkWrap
	rebuildHotkeyLegend()

	-- ========================================================================
	-- 3. MODALS (Level-Up, Chest, Run Summary, Pause, Drawer, Atlas)
	-- ========================================================================
	local function makeModal(w: number, h: number, strokeCol: Color3): Frame
		local f = UITheme.makeGlassPanel(canvas, UDim2.fromOffset(w, h), UDim2.fromScale(0.5, 0.5), UITheme.Radii.Modal, strokeCol, 0.05)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Visible = false
		f.ZIndex = 25
		UITheme.addGothicFiligree(f, strokeCol, true, true)
		return f
	end

	levelUpModal = makeModal(880, 396, C.BorderGold)
	chestModal = makeModal(620, 420, C.BorderGold)
	runEndedModal = makeModal(740, 566, C.Border)
	pauseModal = makeModal(656, 448, C.Border)
	inRunDrawer = makeModal(860, 540, C.Border)
	atlasModal = makeModal(840, 552, C.BorderGold)

	-- Stage 3: Bloodborne Icon Audit (logs once in Studio) + 4-Card LevelUpCardUI + 5-Tab AtlasUI
	IconRegistry.LogMissingAssetsOnce(ItemRegistry.WeaponIds)
	levelUpV2 = LevelUpCardUI.Create(gui, {
		OnSelect = function(idx: number)
			sfxClick()
			if levelUpV2 then levelUpV2.Hide() end
			syncModalDim()
			sendEvent("SelectLevelUp", { index = idx })
		end,
		OnReroll = function()
			sfxClick()
			sendEvent("LevelUpUtility", { kind = "reroll" })
		end,
		OnSkip = function()
			sfxClick()
			if levelUpV2 then levelUpV2.Hide() end
			syncModalDim()
			sendEvent("LevelUpUtility", { kind = "skip" })
		end,
		OnBanish = function(idx: number)
			sfxClick()
			if levelUpV2 then levelUpV2.Hide() end
			syncModalDim()
			sendEvent("LevelUpUtility", { kind = "banish", banishIndex = idx })
		end,
	})
	gothicAtlas = AtlasUI.Create(gui, function(schoolId: string)
		sfxClick()
		sendEvent("ToggleSealedSchool", { schoolId = schoolId })
	end)
	poiModals = WorldPOIModalsUI.Create(gui, {
		OnSelectVow = function(beaconId: string, vowId: string)
			sendEvent("POIAction", { action = "SelectVow", beaconId = beaconId, vowId = vowId })
		end,
		OnMerchantBuy = function(merchantId: string, slotIndex: number)
			sendEvent("POIAction", { action = "MerchantBuy", merchantId = merchantId, slotIndex = slotIndex })
		end,
		OnAltarDeal = function(altarId: string, dealType: string, pickId: string)
			sendEvent("POIAction", { action = "AltarDeal", altarId = altarId, dealType = dealType, pickId = pickId })
		end,
		OnCloseModal = function(modalKind: string)
			sendEvent("POIAction", { action = "CloseModal", modalKind = modalKind })
		end,
		OnClaimCoffer = function()
			sendEvent("POIAction", { action = "ClaimCoffer" })
		end,
		OnClickSfx = sfxClick,
	})
	reliquarySpinner = ReliquarySpinnerUI.Create(gui, {
		OnEquipSkin = function(heroId: string, skinId: string)
			sendEvent("ReliquaryAction", { action = "EquipSkin", heroId = heroId, skinId = skinId })
		end,
		OnOpenAgain = function(reliquaryId: string, count: number, useKey: boolean, fastOpen: boolean)
			if not ReliquaryAltarUI.LockRequest(function()
				HudController.showToast("Сервер не ответил вовремя — блокировка снята. Попробуйте ещё раз.", "Server response timed out — lock cleared. Please try again.", "#F28C38")
			end) then
				return
			end
			sendEvent("ReliquaryAction", { action = "Open", reliquaryId = reliquaryId, count = count, useKey = useKey, fastOpen = fastOpen })
		end,
		OnTickSfx = function(pitch: number)
			if audioMgr then audioMgr.playSFX("uiClick", pitch) else sfxClick() end
		end,
		OnSealCrackSfx = function()
			if audioMgr then audioMgr.playSFX("explosion", 1.18) end
		end,
		OnBellTollSfx = function()
			if audioMgr then audioMgr.playSFX("bellToll", 0.95) end
		end,
		OnDustTickSfx = function(pitch: number)
			if audioMgr then audioMgr.playSFX("goldPickup", pitch) end
		end,
		OnRevealSfx = function(rarity: string)
			if audioMgr then
				if rarity == "Mythic" or rarity == "Ascended" then
					audioMgr.playSFX("evolution")
				elseif rarity == "Epic" then
					audioMgr.playSFX("victory")
				else
					audioMgr.playSFX("chestJackpot")
				end
			end
		end,
		OnClickSfx = sfxClick,
		MountPortrait = heroPortraitProvider,
	})
	skinWardrobe = SkinWardrobeUI.Create(gui, {
		OnEquipSkin = function(heroId: string, skinId: string)
			sendEvent("ReliquaryAction", { action = "EquipSkin", heroId = heroId, skinId = skinId })
		end,
		OnCraftSkin = function(skinId: string)
			sendEvent("ReliquaryAction", { action = "CraftSkin", skinId = skinId })
		end,
		OnOpenReliquary = function()
			activeTab = "reliquary"
			renderLobbyTab()
		end,
		OnClickSfx = sfxClick,
		MountPortrait = heroPortraitProvider,
	})

	-- Pause Panel (built dynamically on open for instant RU/EN sync!)
	renderPauseModal()

	-- Drawer Frame
	drawerTitle = UITheme.makeLabel(inRunDrawer, "", UDim2.new(1, -150, 0, 34), UDim2.fromOffset(18, 12), C.TextPrimary, 18, Enum.TextXAlignment.Left, F.Display)
	UITheme.makeButton(inRunDrawer, {
		text = tr("Закрыть [Esc]", "Close [Esc]"),
		size = UDim2.fromOffset(118, 30),
		pos = UDim2.new(1, -132, 0, 14),
		accent = C.Gold,
		textSize = 11,
		onHoverClickSfx = sfxClick,
		onClick = function() inRunDrawer.Visible = false; syncModalDim() end,
	})
	local dScroll = Instance.new("ScrollingFrame")
	dScroll.BackgroundColor3 = C.Void
	dScroll.BackgroundTransparency = 0.25
	dScroll.BorderSizePixel = 0
	dScroll.Position = UDim2.fromOffset(14, 56)
	dScroll.Size = UDim2.new(1, -28, 1, -70)
	dScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	dScroll.CanvasSize = UDim2.new()
	dScroll.ScrollBarThickness = 5
	dScroll.ScrollBarImageColor3 = C.Gold
	dScroll.Parent = inRunDrawer
	UITheme.applyCorner(dScroll, 4)
	UITheme.applyBorder(dScroll, C.BorderSubtle, 1, 0)
	UITheme.applyPadding(dScroll, 10, 10, 12, 10)
	local dl = Instance.new("UIListLayout"); dl.Padding = UDim.new(0, 8); dl.SortOrder = Enum.SortOrder.LayoutOrder; dl.Parent = dScroll
	drawerScroll = dScroll

	-- Toasts
	local th = Instance.new("Frame")
	th.BackgroundTransparency = 1
	th.Position = UDim2.new(0.5, -240, 1, -120)
	th.Size = UDim2.fromOffset(480, 96)
	th.ZIndex = 40
	th.Active = false
	th.Parent = canvas
	local tl2 = Instance.new("UIListLayout"); tl2.VerticalAlignment = Enum.VerticalAlignment.Bottom; tl2.Padding = UDim.new(0, 6); tl2.Parent = th
	toastHolder = th

	-- ========================================================================
	-- 4. MOBILE TOUCH CONTROLS (Gothic Astrolabe Joystick + Tactile Circles)
	-- ========================================================================
	local trRoot = Instance.new("Frame")
	trRoot.BackgroundColor3 = C.GlassDark
	trRoot.BackgroundTransparency = 0.22
	trRoot.BorderSizePixel = 0
	trRoot.Position = UDim2.new(0, 32, 1, -158)
	trRoot.Size = UDim2.fromOffset(122, 122)
	trRoot.Visible = false
	trRoot.Parent = gui
	UITheme.applyCorner(trRoot, 61)
	UITheme.applyBorder(trRoot, C.BorderGold, 1.6, 0.16)
	UITheme.applyStoneGradient(trRoot)
	local trInnerRing = Instance.new("Frame")
	trInnerRing.BackgroundTransparency = 1
	trInnerRing.AnchorPoint = Vector2.new(0.5, 0.5)
	trInnerRing.Position = UDim2.fromScale(0.5, 0.5)
	trInnerRing.Size = UDim2.fromOffset(88, 88)
	trInnerRing.Active = false
	trInnerRing.Parent = trRoot
	UITheme.applyCorner(trInnerRing, 44)
	UITheme.applyBorder(trInnerRing, C.Border, 1, 0.45)
	local knob = Instance.new("Frame")
	knob.BackgroundColor3 = C.Gold
	knob.BackgroundTransparency = 0.16
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.fromScale(0.5, 0.5)
	knob.Size = UDim2.fromOffset(46, 46)
	knob.Parent = trRoot
	UITheme.applyCorner(knob, 23)
	UITheme.applyBorder(knob, C.GoldBright, 1.4, 0.1)
	UITheme.applyStoneGradient(knob)
	thumbRoot = trRoot
	thumbKnob = knob

	local tWrap = Instance.new("Frame")
	tWrap.Name = "TouchActions"
	tWrap.BackgroundTransparency = 1
	tWrap.Position = UDim2.new(1, -184, 1, -166)
	tWrap.Size = UDim2.fromOffset(156, 148)
	tWrap.Visible = false
	tWrap.Parent = gui
	touchActionsWrap = tWrap

	local function makeTouchCircle(iconKey: string, subTxt: string, sz: number, pos: UDim2, actName: string, col: Color3)
		local b = Instance.new("TextButton")
		b.BackgroundColor3 = C.GlassDark
		b.BackgroundTransparency = 0.12
		b.BorderSizePixel = 0
		b.Size = UDim2.fromOffset(sz, sz)
		b.Position = pos
		b.Text = ""
		b.AutoButtonColor = false
		b.Parent = tWrap
		UITheme.applyCorner(b, math.floor(sz / 2))
		local st = UITheme.applyBorder(b, col, 1.4, 0.12)
		UITheme.applyStoneGradient(b)
		local innerC = Instance.new("Frame")
		innerC.BackgroundTransparency = 1
		innerC.AnchorPoint = Vector2.new(0.5, 0.5)
		innerC.Position = UDim2.fromScale(0.5, 0.5)
		innerC.Size = UDim2.fromOffset(sz - 8, sz - 8)
		innerC.Active = false
		innerC.Parent = b
		UITheme.applyCorner(innerC, math.floor((sz - 8) / 2))
		UITheme.applyBorder(innerC, col, 1, 0.65)
		IconRegistry.Mount(b, iconKey, if sz >= 68 then 24 else 18, UDim2.fromScale(0.5, 0.38), col, Vector2.new(0.5, 0.5))
		UITheme.makeLabel(b, subTxt, UDim2.new(1, -4, 0, 14), UDim2.new(0, 2, 0.68, 0), C.TextPrimary, 9, Enum.TextXAlignment.Center, F.Mono)
		b.MouseButton1Down:Connect(function()
			b.BackgroundColor3 = C.SurfaceHover
			st.Thickness = 2.0
		end)
		b.MouseButton1Up:Connect(function()
			b.BackgroundColor3 = C.GlassDark
			st.Thickness = 1.4
		end)
		b.MouseButton1Click:Connect(function()
			if touchActionCb then touchActionCb(actName) end
		end)
	end
	makeTouchCircle("jump", tr("Прыжок", "Jump"), 54, UDim2.fromOffset(10, 4), "Jump", C.Teal)
	makeTouchCircle("interact", tr("Действ.", "Use"), 54, UDim2.fromOffset(88, 4), "Interact", C.Gold)
	makeTouchCircle("slash", tr("Взмах", "Slash"), 68, UDim2.fromOffset(4, 68), "Slash", C.GoldBright)
	makeTouchCircle("dash", tr("Рывок", "Dash"), 68, UDim2.fromOffset(82, 68), "Dash", C.Teal)

	local function updateThumbFromPos(pos: Vector3)
		if not thumbRoot or not thumbKnob then return end
		local center = thumbRoot.AbsolutePosition + thumbRoot.AbsoluteSize * 0.5
		local delta = Vector2.new(pos.X, pos.Y) - center
		local maxR = 42
		local mag = delta.Magnitude
		local clamped = if mag > maxR then delta.Unit * maxR else delta
		thumbKnob.Position = UDim2.new(0.5, clamped.X, 0.5, clamped.Y)
		touchVecX = math.clamp(clamped.X / maxR, -1, 1)
		touchVecZ = math.clamp(clamped.Y / maxR, -1, 1)
	end

	-- Strict multi-touch InputObject binding: tapping right-hand Attack/Dash buttons NEVER hijacks or releases movement!
	trRoot.InputBegan:Connect(function(inp)
		if activeThumbInput ~= nil then return end
		if inp.UserInputType == Enum.UserInputType.Touch or inp.UserInputType == Enum.UserInputType.MouseButton1 then
			activeThumbInput = inp
			thumbDragging = true
			updateThumbFromPos(inp.Position)
		end
	end)
	UserInputService.InputChanged:Connect(function(inp)
		if not thumbDragging or not activeThumbInput then return end
		if activeThumbInput.UserInputType == Enum.UserInputType.Touch then
			if inp ~= activeThumbInput then return end
		elseif inp.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		updateThumbFromPos(inp.Position)
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if activeThumbInput and inp == activeThumbInput then
			activeThumbInput = nil
			thumbDragging = false; touchVecX, touchVecZ = 0, 0
			if thumbKnob then thumbKnob.Position = UDim2.fromScale(0.5, 0.5) end
		end
	end)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateTouchVisibility)

	-- Keyboard quick-select 1..4 for Level-Up
	UserInputService.InputBegan:Connect(function(inp, gp)
		if gp then return end
		if levelUpV2 and levelUpV2.IsOpen() and currentLevelUpPayload then
			local idx = if inp.KeyCode == Enum.KeyCode.One then 1 elseif inp.KeyCode == Enum.KeyCode.Two then 2 elseif inp.KeyCode == Enum.KeyCode.Three then 3 elseif inp.KeyCode == Enum.KeyCode.Four then 4 else nil
			if idx and currentLevelUpPayload.choices and currentLevelUpPayload.choices[idx] then
				sfxClick()
				levelUpV2.Hide()
				syncModalDim()
				sendEvent("SelectLevelUp", { index = idx })
			end
		end
	end)

	updateResponsiveLayout()
	renderLobbyTab()
end

-- ============================================================================
-- RUNTIME STATE SYNC & MODALS
-- ============================================================================
function HudController.onProfileUpdated(newProf: any)
	if type(newProf) ~= "table" then return end
	profile = newProf
	if not syncedInitialGraphicsQuality and type(profile.GraphicsQuality) == "string" then
		syncedInitialGraphicsQuality = true
		if graphicsMgr and graphicsMgr.applyPreset then
			graphicsMgr.applyPreset(profile.GraphicsQuality)
		end
	end
	updateLobbyHeader()
	if worldRenderer and worldRenderer.setPreviewHero then
		local eqSkin = if profile.EquippedSkins then profile.EquippedSkins[selectedHero] else nil
		worldRenderer.setPreviewHero(selectedHero, eqSkin)
	end
	if inLobby then renderLobbyTab() end
	if gothicAtlas then gothicAtlas.Refresh(profile, lang) end
	if skinWardrobe and skinWardrobe.IsOpen() then skinWardrobe.Refresh(profile, lang) end
end

function HudController.onLeaderboardData(payload: any)
	if not payload or type(payload.kind) ~= "string" then return end
	leaderboardCache[payload.kind] = if type(payload.rows) == "table" then payload.rows else {}
	if inLobby and activeTab == "hall" then
		renderLobbyTab()
	end
end

function HudController.onReliquaryResult(payload: any)
	ReliquaryAltarUI.UnlockRequest()
	if not payload or not reliquarySpinner then return end
	if payload.ok or (payload.results and #payload.results > 0) then
		reliquarySpinner.Play(payload, lang, ReliquaryAltarUI.GetFastOpen())
	elseif payload.reason == "POLICY_RESTRICTED" then
		HudController.showToast("Покупка случайных реликвариев ограничена в вашем регионе.", "Paid random Reliquaries are restricted in your region.", "#F28C38")
	end
end

local function renderAbilityCooldownTiles()
	if slashTile then
		local st = slashTile
		local onCd = (liveSlashCd > 0.04)
		local frac = math.clamp(liveSlashCd / math.max(0.5, liveSlashMax), 0, 1)
		local isFinisherReady = (liveSlashNextStep == 3)
		local readyAcc = if isFinisherReady then C.Crimson else C.Gold

		st.curtain.Size = UDim2.fromScale(1, if onCd then frac else 0)
		st.barFill.Size = UDim2.fromScale(1 - (if onCd then frac else 0), 1)
		st.barFill.BackgroundColor3 = if onCd then C.TextMuted else readyAcc
		st.keyLbl.Text = tr("[ЛКМ]", "[LMB]")

		if onCd then
			st.cdLbl.Visible = true
			st.cdLbl.Text = string.format(tr("%.1fс", "%.1fs"), liveSlashCd)
			st.cdLbl.TextColor3 = if slashPulseTimer > 0 then C.Crimson else C.White
			st.statusLbl.Text = tr("УДАР", "HIT")
			st.statusLbl.TextColor3 = C.TextMuted
			st.stroke.Color = if slashPulseTimer > 0 then C.Crimson else C.Border
			st.stroke.Transparency = if slashPulseTimer > 0 then 0 else 0.35
			st.root.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
		else
			st.cdLbl.Visible = false
			st.statusLbl.Text = if isFinisherReady then "360° ★" else tr("ГОТОВ", "READY")
			st.statusLbl.TextColor3 = readyAcc
			st.stroke.Color = readyAcc
			st.stroke.Transparency = 0.05
			st.root.BackgroundColor3 = if isFinisherReady then Color3.fromRGB(36, 18, 26) else C.GlassDark
		end

		if st.pips then
			for i, dot in ipairs(st.pips) do
				if i < liveSlashNextStep then
					dot.BackgroundColor3 = C.Gold
				elseif i == liveSlashNextStep then
					dot.BackgroundColor3 = if isFinisherReady then C.Crimson else C.GoldBright
				else
					dot.BackgroundColor3 = C.Border
				end
			end
		end
	end

	if dashTile then
		local dtile = dashTile
		local onCd = (liveDashCd > 0.04)
		local frac = math.clamp(liveDashCd / math.max(0.5, liveDashMax), 0, 1)

		dtile.curtain.Size = UDim2.fromScale(1, if onCd then frac else 0)
		dtile.barFill.Size = UDim2.fromScale(1 - (if onCd then frac else 0), 1)
		dtile.barFill.BackgroundColor3 = if onCd then C.TextMuted else C.Teal
		dtile.keyLbl.Text = "[SHIFT]"

		if onCd then
			dtile.cdLbl.Visible = true
			dtile.cdLbl.Text = string.format(tr("%.1fс", "%.1fs"), liveDashCd)
			dtile.cdLbl.TextColor3 = if dashPulseTimer > 0 then C.Crimson else C.White
			dtile.statusLbl.Text = tr("РЫВОК", "DASH")
			dtile.statusLbl.TextColor3 = C.TextMuted
			dtile.stroke.Color = if dashPulseTimer > 0 then C.Crimson else C.Border
			dtile.stroke.Transparency = if dashPulseTimer > 0 then 0 else 0.35
			dtile.root.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
		else
			dtile.cdLbl.Visible = false
			dtile.statusLbl.Text = tr("ГОТОВ", "READY")
			dtile.statusLbl.TextColor3 = C.Teal
			dtile.stroke.Color = C.Teal
			dtile.stroke.Transparency = 0.05
			dtile.root.BackgroundColor3 = C.GlassDark
		end
	end

	if dashFillBar then
		dashFillBar.Size = UDim2.fromScale(math.clamp(1 - liveDashCd / math.max(0.5, liveDashMax), 0, 1), 1)
		dashFillBar.BackgroundColor3 = if liveDashCd > 0.04 then C.TextMuted else C.Gold
	end
	if dashLbl then
		dashLbl.Text = if liveDashCd > 0.05 then string.format(tr("%.1fс", "%.1fs"), liveDashCd) else tr("Рывок", "Dash")
	end
end

function HudController.onRunStarted(payload: any)
	inLobby = false
	awaitingReviveState = false
	pinnedLandmarkId = nil
	lastHpRatio = 1
	lastBuildSignature = ""
	lastVowsSignature = ""
	local hId = GameConfig.resolveHeroId(payload and payload.heroId or selectedHero)
	local hCfg = GameConfig.Heroes[hId] or GameConfig.Heroes.hero_cassian
	activeRunStageId = (payload and payload.stageId) or selectedStage or "stage_01"
	if minimapCanvas and minimapBuiltStageId ~= activeRunStageId then
		buildMinimapContents(minimapCanvas, activeRunStageId)
	end
	liveDashCd = 0
	liveDashMax = hCfg.dashCooldown or 4.0
	liveSlashCd = 0
	liveSlashMax = hCfg.slashCooldown or 3.0
	liveSlashNextStep = 1
	slashPulseTimer = 0
	dashPulseTimer = 0
	renderAbilityCooldownTiles()
	if hpTrailBar then hpTrailBar.Size = UDim2.fromScale(1, 1) end
	if bloodShieldBar then bloodShieldBar.Visible = false end
	if vowBadgesRow then vowBadgesRow.Visible = false; clearContent(vowBadgesRow) end
	if worldRenderer and worldRenderer.setPinnedLandmark then
		worldRenderer.setPinnedLandmark(nil)
	end
	if lobbyRoot then lobbyRoot.Visible = false end
	if runRoot then runRoot.Visible = true end
	if levelUpModal then levelUpModal.Visible = false end
	if levelUpV2 then levelUpV2.Hide() end
	if poiModals then poiModals.Overlay.Visible = false end
	if gothicAtlas then gothicAtlas.Close() end
	if chestModal then chestModal.Visible = false end
	if runEndedModal then runEndedModal.Visible = false end
	if pauseModal then pauseModal.Visible = false end
	if inRunDrawer then inRunDrawer.Visible = false end
	if atlasModal then atlasModal.Visible = false end
	syncModalDim()
end

local function updateCombatHUD(snap: any)
	local h = snap.hero
	local vg = snap.vigil or {}
	local hx, hz = h.x or 0, h.z or 0
	local fires = vg.fires or {}
	local firesLit = vg.firesLit or 0
	local stations = vg.stations or {}
	local stCount = vg.stationsCount or 0
	local bellDone = (vg.bell == true)
	local wardenDone = (vg.wardenDone == true)
	local hearthDone = (vg.hearth == true)

	-- 1. Top-Left Health (with smooth white damage catch-up bar + Crimson Blood Shield overlay!) & Level/XP
	local hpVal = math.max(0, math.floor(h.hp or 0))
	local maxHp = math.max(1, math.floor(h.maxHp or 100))
	local bsVal = math.max(0, math.floor(h.bloodShield or 0))
	local maxBs = math.max(1, math.floor(h.maxBloodShield or math.floor(maxHp * 0.30)))
	local hpRatio = math.clamp(hpVal / maxHp, 0, 1)
	if hpTitleLbl then hpTitleLbl.Text = tr("Здоровье", "Health") end
	if hpReadoutLbl then
		if bsVal > 0 then
			hpReadoutLbl.Text = string.format('%d / %d <font color="#FF5C8A">+%d</font>', hpVal, maxHp, bsVal)
		else
			hpReadoutLbl.Text = string.format("%d / %d", hpVal, maxHp)
		end
	end
	if hpFillBar then hpFillBar.Size = UDim2.fromScale(hpRatio, 1) end
	if bloodShieldBar then
		if bsVal > 0 then
			bloodShieldBar.Visible = true
			bloodShieldBar.Size = UDim2.new(math.clamp(bsVal / maxBs, 0.04, 1), 0, 0, 3)
		else
			bloodShieldBar.Visible = false
		end
	end
	if hpTrailBar then
		if hpRatio < lastHpRatio then
			TweenService:Create(hpTrailBar, TweenInfo.new(0.36, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Size = UDim2.fromScale(hpRatio, 1),
			}):Play()
		elseif hpRatio > lastHpRatio then
			hpTrailBar.Size = UDim2.fromScale(hpRatio, 1)
		end
	end
	lastHpRatio = hpRatio

	local lv = h.lv or 1
	local xpVal = math.floor(h.xp or 0)
	local nextXp = math.max(1, math.floor(h.nextXp or 12))
	if xpTitleLbl then
		xpTitleLbl.Text = string.format(tr("Уровень %d", "Level %d"), lv) .. (if snap.hyper then " · H" else "")
	end
	if xpReadoutLbl then xpReadoutLbl.Text = string.format("%d / %d XP", xpVal, nextXp) end
	if xpFillBar then xpFillBar.Size = UDim2.fromScale(math.clamp(xpVal / nextXp, 0, 1), 1) end

	-- 2. Top-Center Status Pill (Wave | Timer | Gold | Kills) + District
	local waveNum = math.max(1, math.floor((snap.t or 0) / 60) + 1)
	if pillWaveLbl then pillWaveLbl.Text = string.format(tr("Волна %d", "Wave %d"), waveNum) end
	if pillTimerLbl then pillTimerLbl.Text = fmtTime(snap.t or 0) end
	if pillGoldLbl then pillGoldLbl.Text = tostring(h.runGold or 0) end
	if pillKillsLbl then pillKillsLbl.Text = tostring(h.kills or 0) end
	local crys = h.runCrystals or 0
	if pillCrystalWrap and pillCrystalLbl then
		local showCrys = (crys > 0)
		pillCrystalWrap.Visible = showCrys
		if pillCrystalSep then pillCrystalSep.Visible = showCrys end
		pillCrystalLbl.Text = tostring(crys)
	end
	if snap.stageId and snap.stageId ~= activeRunStageId then
		activeRunStageId = snap.stageId
		if minimapCanvas then
			buildMinimapContents(minimapCanvas, activeRunStageId)
		end
	end
	local distRU, distEN = VigilWorld.getDistrictName(hx, hz, activeRunStageId)
	if districtSubLbl then districtSubLbl.Text = "◈ " .. string.upper(tr(distRU, distEN)) .. " ◈" end

	-- 3. Top-Right Live Minimap (Player, Pins, Nearby Elites/Bosses/Mobs)
	if minimapPlayerDot then
		local pu, pv = worldToMiniUV(hx, hz)
		minimapPlayerDot.Position = UDim2.fromScale(pu, pv)
	end
	for _, site in ipairs(getAllAtlasSites()) do
		local pin = minimapPinDots[site.id]
		if pin then
			local done = isSiteDiscovered(site, vg)
			if site.kind == "watchfire" then
				pin.BackgroundColor3 = if done then C.GoldBright else C.Amber
			else
				pin.BackgroundColor3 = if done then C.Teal else C.Gold
			end
		end
	end
	local blipIdx = 0
	if snap.mobs then
		-- Prioritize bosses/elites first, then closest nearby mobs
		for _, m in ipairs(snap.mobs) do
			if blipIdx >= #minimapMobBlips then break end
			local mx = m[3] or m.x or 0
			local mz = m[4] or m.z or 0
			local flags = m[7] or m.flags or 0
			if flags >= 1 or ((mx - hx) ^ 2 + (mz - hz) ^ 2 <= 95 * 95) then
				blipIdx += 1
				local b = minimapMobBlips[blipIdx]
				local mu, mv = worldToMiniUV(mx, mz)
				b.Position = UDim2.fromScale(mu, mv)
				b.Size = if flags >= 2 then UDim2.fromOffset(6, 6) elseif flags == 1 then UDim2.fromOffset(4, 4) else UDim2.fromOffset(3, 3)
				b.BackgroundColor3 = if flags == 3 then C.Gold elseif flags >= 2 then C.Crimson else Color3.fromRGB(186, 74, 82)
				b.Visible = true
			end
		end
	end
	for i = blipIdx + 1, #minimapMobBlips do
		minimapMobBlips[i].Visible = false
	end

	-- Stage 4: Custom Minimap Pins for Beacons, Merchants, Cursed Altars & Boss Coffers
	local mmParent = minimapPlayerDot and minimapPlayerDot.Parent
	if mmParent and snap.poi then
		local seenPOI: { [string]: boolean } = {}
		local function placePOIPin(key: string, wx: number, wz: number, col: Color3, sz: number)
			seenPOI[key] = true
			local pin = minimapPOIPins[key]
			if not pin or pin.Parent ~= mmParent then
				pin = Instance.new("Frame")
				pin.Name = "POIPin_" .. key
				pin.AnchorPoint = Vector2.new(0.5, 0.5)
				pin.BorderSizePixel = 0
				pin.ZIndex = 14
				pin.Parent = mmParent
				UITheme.applyCorner(pin, 2)
				minimapPOIPins[key] = pin
			end
			local pu, pv = worldToMiniUV(wx, wz)
			pin.Position = UDim2.fromScale(pu, pv)
			pin.Size = UDim2.fromOffset(sz, sz)
			pin.BackgroundColor3 = col
			pin.Visible = true
		end
		for _, b in ipairs(snap.poi.beacons or {}) do
			local col = if b.state == "Lit" or b.state == "Claimed" then C.GoldBright elseif b.state == "Charging" then Color3.fromRGB(255, 240, 140) else C.Amber
			placePOIPin(b.id, b.x, b.z, col, if b.state == "Charging" then 7 else 6)
		end
		for _, m in ipairs(snap.poi.merchants or {}) do
			placePOIPin(m.id, m.x, m.z, C.Teal, 6)
		end
		for _, a in ipairs(snap.poi.altars or {}) do
			if a.state ~= "Shattered" then
				placePOIPin(a.id, a.x, a.z, if a.state == "Active" then C.Crimson else Color3.fromRGB(108, 66, 76), if a.state == "Active" then 6 else 4)
			end
		end
		if snap.pickups then
			for _, pk in ipairs(snap.pickups) do
				if pk[2] == "chest" then
					placePOIPin("chest_" .. tostring(pk[1]), pk[3] or 0, pk[4] or 0, C.GoldBright, 7)
				end
			end
		end
		for k, pin in pairs(minimapPOIPins) do
			if not seenPOI[k] then pin.Visible = false end
		end
	end

	-- 4. Top-Right Vigil Objective & Dash Cooldown Bar
	if snap.poi and type(snap.poi.beaconsLit) == "number" then
		firesLit = snap.poi.beaconsLit
	end
	local targetSite: any = nil
	if pinnedLandmarkId then
		for _, s in ipairs(getAllAtlasSites()) do
			if s.id == pinnedLandmarkId then targetSite = s; break end
		end
	end
	if targetSite then
		if vigilGoalLbl then vigilGoalLbl.Text = tr(targetSite.nameRU, targetSite.nameEN) end
	elseif firesLit < 3 then
		if vigilGoalLbl then vigilGoalLbl.Text = string.format(tr("Маяки %d/3", "Beacons %d/3"), firesLit) end
		local bestD2 = math.huge
		for _, wf in ipairs(VigilWorld.Watchfires) do
			if not fires[wf.id] then
				local d2 = (hx - wf.x) ^ 2 + (hz - wf.z) ^ 2
				if d2 < bestD2 then bestD2 = d2; targetSite = wf end
			end
		end
	elseif not bellDone then
		targetSite = VigilWorld.SanctuaryBell
		if vigilGoalLbl then vigilGoalLbl.Text = tr("Колокол Ратуши", "Sound Watch Bell") end
	elseif not wardenDone and snap.boss then
		if vigilGoalLbl then vigilGoalLbl.Text = tr("Страж Колокола", "Bell Warden") end
	else
		if vigilGoalLbl then vigilGoalLbl.Text = string.format(tr("Станции %d/3", "Shrines %d/3"), stCount) end
		local bestD2 = math.huge
		for _, st in ipairs(VigilWorld.SurveyStations) do
			if not stations[st.id] then
				local d2 = (hx - st.x) ^ 2 + (hz - st.z) ^ 2
				if d2 < bestD2 then bestD2 = d2; targetSite = st end
			end
		end
	end

	if vigilBearingLbl then
		if targetSite then
			local bRU, bEN = VigilWorld.getCompassBearing(hx, hz, targetSite.x, targetSite.z, targetSite.nameRU, targetSite.nameEN, activeRunStageId)
			vigilBearingLbl.Text = tr(bRU, bEN)
		else
			vigilBearingLbl.Text = tr("Атлас [G] открыт", "Atlas [G] ready")
		end
	end

	local dCd = h.dashCd or 0
	local dMax = math.max(0.5, h.dashMax or 4.0)
	local sCd = h.slashCd or 0
	local sMax = math.max(0.5, h.slashMax or 3.0)
	liveDashCd = dCd
	liveDashMax = dMax
	liveSlashCd = sCd
	liveSlashMax = sMax
	liveSlashNextStep = math.clamp(h.slashNextStep or 1, 1, 3)
	renderAbilityCooldownTiles()

	-- 5. Context [ E ] / [ J ] Interaction Prompt
	local promptTxt: string? = nil
	local isTouch = (UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	local keyE = if isTouch then "" else "[ E ]  "
	local keyJ = if isTouch then "" else "[ J ]  "

	-- Stage 4 POI Proximity & Beacon Charging Prompts
	if snap.poi then
		for _, b in ipairs(snap.poi.beacons or {}) do
			if b.state == "Charging" then
				local pct = math.floor((b.prog or 0) * 100 + 0.5)
				promptTxt = string.format(tr("Зарядка Маяка Дозора: %d%%", "Kindling Vigil Beacon: %d%%"), pct)
				break
			end
		end
		if not promptTxt then
			for _, m in ipairs(snap.poi.merchants or {}) do
				if (hx - m.x) ^ 2 + (hz - m.z) ^ 2 <= 13.5 * 13.5 then
					promptTxt = keyE .. tr(m.nameRU, m.nameEN); break
				end
			end
		end
		if not promptTxt then
			for _, a in ipairs(snap.poi.altars or {}) do
				if a.state ~= "Shattered" and ((hx - a.x) ^ 2 + (hz - a.z) ^ 2 <= 13.5 * 13.5) then
					if a.state == "Active" then
						promptTxt = keyE .. tr(a.nameRU, a.nameEN)
					else
						promptTxt = tr("Проклятый Алтарь (Волна 4+)", "Cursed Altar (Wave 4+)")
					end
					break
				end
			end
		end
	end

	if not promptTxt then
		for _, wf in ipairs(VigilWorld.Watchfires) do
			if not fires[wf.id] and ((hx - wf.x) ^ 2 + (hz - wf.z) ^ 2 <= 16 * 16) then
				promptTxt = tr("Войдите в круг Маяка (15с): " .. wf.nameRU, "Hold Beacon circle (15s): " .. wf.nameEN); break
			end
		end
	end
	if not promptTxt then
		local bell = VigilWorld.SanctuaryBell
		if (hx - bell.x) ^ 2 + (hz - bell.z) ^ 2 <= 16 * 16 and not bellDone then
			promptTxt = keyE .. (if firesLit >= 3 then tr(bell.actionRU, bell.actionEN) else tr("Колокол ждёт 3 маяка", "Bell awaits 3 beacons"))
		end
	end
	if not promptTxt then
		for _, st in ipairs(VigilWorld.SurveyStations) do
			if (hx - st.x) ^ 2 + (hz - st.z) ^ 2 <= 16 * 16 then
				promptTxt = keyE .. (if stations[st.id] then tr("Открыть Атлас", "Open River Atlas") else tr(st.actionRU, st.actionEN)); break
			end
		end
	end
	if not promptTxt then
		local hrth = VigilWorld.WaysideHearth
		if (hx - hrth.x) ^ 2 + (hz - hrth.z) ^ 2 <= 15 * 15 then
			promptTxt = keyE .. (if hearthDone then tr("Согреться у очага (+20 ОЗ)", "Warm by hearth (+20 HP)") else tr(hrth.actionRU, hrth.actionEN))
		end
	end
	if not promptTxt then
		local desk = VigilWorld.SurveyDesk
		if (hx - desk.x) ^ 2 + (hz - desk.z) ^ 2 <= 15 * 15 then
			promptTxt = keyE .. tr(desk.actionRU, desk.actionEN)
		end
	end
	if not promptTxt and VigilWorld.hasRiver(activeRunStageId) and math.abs(hz - VigilWorld.FenceZ) <= 4.2 then
		for _, sp in ipairs(VigilWorld.FenceSpans) do
			if hx >= sp.x1 and hx <= sp.x2 then
				promptTxt = keyJ .. tr("Перепрыгнуть ограду", "Vault courtyard rail"); break
			end
		end
	end

	if interactionBox and interactionLbl then
		if promptTxt then
			interactionLbl.Text = promptTxt
			interactionBox.Visible = true
		else
			interactionBox.Visible = false
		end
	end
	if hintStrip then
		local vp = if workspace.CurrentCamera then workspace.CurrentCamera.ViewportSize else Vector2.new(1280, 720)
		hintStrip.Visible = (not isTouch) and (vp.X >= 680) and (promptTxt == nil)
		if hintStripLbl then
			hintStripLbl.Text = if firesLit < 3
				then tr("Зажгите 3 маяка-костра. Следуйте по каменным тропам к колоколу и станциям.", "Kindle 3 beacons. Follow stone paths to shrines and the watch bell.")
				elseif not bellDone then tr("Все маяки горят! Вернитесь к Ратуше и ударьте в Колокол Дозора.", "All beacons lit! Return to the Watchhouse and sound the Bell.")
				else tr("Отмечайте станции Атласа [G] и переживите ночной натиск.", "Chart Atlas stations [G] and survive the night assault.")
		end
	end

	-- 60-Second New-Player Onboarding Ribbon (strictly for brand-new accounts!)
	if onboardingBox and onboardingLbl then
		local needOb = (not onboardingDismissed) and (profile.onboardingDone ~= true) and ((profile.totalKills or 0) < 120)
		if needOb then
			local runT = snap.t or 0
			local runKills = h.kills or 0
			if onboardingStep == 1 and (runKills >= 4 or runT >= 16) then
				onboardingStep = 2
			end
			if onboardingStep == 2 and (firesLit >= 1 or lv >= 3 or runT >= 38) then
				onboardingStep = 3
			end
			if onboardingStep == 3 and (runT >= 64 or firesLit >= 2 or lv >= 5) then
				onboardingDismissed = true
				onboardingBox.Visible = false
				sendEvent("CompleteOnboarding", {})
			else
				onboardingBox.Visible = true
				if onboardingStep == 1 then
					onboardingLbl.Text = tr("◈ [1/3] Двигайтесь WASD · Взмах [ЛКМ] · Рывок [SHIFT] сквозь врагов", "◈ [1/3] Move WASD · Slash [LMB] · Dash [SHIFT] through foes")
				elseif onboardingStep == 2 then
					onboardingLbl.Text = tr("◈ [2/3] Следуйте по компасу (справа) к Маяку Дозора и соберите XP", "◈ [2/3] Follow the compass (top-right) to a Vigil Beacon & gather XP")
				else
					onboardingLbl.Text = tr("◈ [3/3] Пара Оружие + Реликвия = Возвышение · Пепел Урны даёт ключи!", "◈ [3/3] Weapon + Relic pair = Ascension · Urn Ash grants free Keys!")
				end
			end
		else
			onboardingBox.Visible = false
		end
	end
end

-- Rebuild bottom-left weapon/passive icon slots ONLY when build actually changes (huge FPS win!)
local function syncBuildSlots(h: any)
	local sigParts = { tostring(h.maxWeaponSlots or 6) }
	if h.weapons then
		for _, ws in ipairs(h.weapons) do
			table.insert(sigParts, tostring(ws.id) .. ":" .. tostring(ws.lv) .. ":" .. (if ws.evolved then "1" else "0"))
		end
	end
	table.insert(sigParts, "|")
	if h.passives then
		for _, p in ipairs(h.passives) do
			table.insert(sigParts, tostring(p.id) .. ":" .. tostring(p.lv))
		end
	end
	local sig = table.concat(sigParts, ",")
	if sig == lastBuildSignature then return end
	lastBuildSignature = sig

	if weaponRow then
		clearContent(weaponRow)
		local maxW = h.maxWeaponSlots or 6
		for i = 1, maxW do
			local ws = h.weapons and h.weapons[i]
			local box = Instance.new("Frame")
			box.BackgroundColor3 = C.GlassDark
			box.BackgroundTransparency = if ws then 0.10 else 0.34
			box.BorderSizePixel = 0
			box.Size = UDim2.fromOffset(38, 38)
			box.Parent = weaponRow
			UITheme.applyCorner(box, 4)
			UITheme.applyStoneGradient(box)
			if ws then
				local def = WeaponConfig.getWeaponDef(ws.id)
				local isFusion = (FusionRegistry.Get(ws.id) ~= nil) or (string.sub(ws.id, 1, 2) == "f_")
				local isAsc = (not isFusion) and (ws.evolved == true or string.sub(ws.id, 1, 2) == "a_")
				local fusionCol = Color3.fromRGB(255, 241, 193)
				local acc = if isFusion then fusionCol elseif isAsc then C.Gold else UITheme.getAccent(ws.id, def and def.colorHex, C.Teal)
				UITheme.applyBorder(box, acc, if isFusion then 1.8 elseif isAsc then 1.5 else 1, 0)
				UITheme.addGothicFiligree(box, if isFusion or isAsc then acc else C.Border, isFusion or isAsc, false)
				IconRegistry.Mount(box, ws.id, 20, UDim2.fromScale(0.5, 0.38), acc, Vector2.new(0.5, 0.5))
				local lvTxt = if isFusion then "FUS" elseif isAsc then "ASC" else ("Lv." .. tostring(ws.lv))
				local lvCol = if isFusion then fusionCol elseif isAsc then C.Gold else C.TextPrimary
				UITheme.makeLabel(box, lvTxt, UDim2.new(1, -2, 0, 12), UDim2.new(0, 1, 1, -13), lvCol, 9, Enum.TextXAlignment.Center, F.Mono)
				if isFusion or isAsc then
					local tagBg = Instance.new("Frame")
					tagBg.BackgroundColor3 = if isFusion then Color3.fromRGB(64, 52, 24) else Color3.fromRGB(48, 36, 16)
					tagBg.BackgroundTransparency = 0.12
					tagBg.BorderSizePixel = 0
					tagBg.AnchorPoint = Vector2.new(1, 0)
					tagBg.Position = UDim2.new(1, -1, 0, 1)
					tagBg.Size = UDim2.fromOffset(10, 10)
					tagBg.ZIndex = 5
					tagBg.Parent = box
					UITheme.applyCorner(tagBg, 2)
					UITheme.makeLabel(tagBg, if isFusion then "✦" else "★", UDim2.fromScale(1, 1), UDim2.new(), lvCol, 8, Enum.TextXAlignment.Center, F.Mono)
				end
			else
				UITheme.applyBorder(box, C.BorderSubtle, 1, 0.3)
			end
		end
	end

	if passiveRow then
		clearContent(passiveRow)
		local ownedW: { [string]: boolean } = {}
		if h.weapons then for _, ws in ipairs(h.weapons) do ownedW[ws.id] = true end end
		for i = 1, 6 do
			local p = h.passives and h.passives[i]
			local box = Instance.new("Frame")
			box.BackgroundColor3 = C.GlassDark
			box.BackgroundTransparency = if p then 0.12 else 0.36
			box.BorderSizePixel = 0
			box.Size = UDim2.fromOffset(32, 32)
			box.Parent = passiveRow
			UITheme.applyCorner(box, 4)
			UITheme.applyStoneGradient(box)
			if p then
				local def = WeaponConfig.Passives[p.id]
				local evoReady = (def and def.evoWeaponId and ownedW[def.evoWeaponId] == true)
				local acc = if evoReady then C.Gold else UITheme.getAccent(p.id, def and def.colorHex, C.TextSecondary)
				UITheme.applyBorder(box, acc, if evoReady then 1.4 else 1, 0)
				UITheme.addGothicFiligree(box, if evoReady then C.BorderGold else C.Border, evoReady, false)
				IconRegistry.Mount(box, p.id, 16, UDim2.fromScale(0.5, 0.36), acc, Vector2.new(0.5, 0.5))
				UITheme.makeLabel(box, "Lv." .. tostring(p.lv), UDim2.new(1, 0, 0, 11), UDim2.new(0, 0, 1, -11), C.TextPrimary, 8, Enum.TextXAlignment.Center, F.Mono)
			else
				UITheme.applyBorder(box, C.BorderSubtle, 1, 0.35)
			end
		end
	end
	if vowBadgesRow then
		local vows = h.vows
		local vSig = if type(vows) == "table" and #vows > 0 then (lang .. ":" .. table.concat(vows, ",")) else ""
		if vSig ~= lastVowsSignature then
			lastVowsSignature = vSig
			clearContent(vowBadgesRow)
			if type(vows) == "table" and #vows > 0 then
				vowBadgesRow.Visible = true
				for idx, vid in ipairs(vows) do
					local vDef = VowRegistry.Get(vid)
					local acc = UITheme.getAccent(vid, vDef and vDef.ColorHex, C.Gold)
					local pill = UITheme.makeGlassPanel(vowBadgesRow, UDim2.fromOffset(0, 22), UDim2.new(), 4, acc, 0.14)
					pill.AutomaticSize = Enum.AutomaticSize.X
					pill.LayoutOrder = idx
					pill.Active = false
					UITheme.applyPadding(pill, 0, 8, 0, 8)
					local title = if vDef then tr(vDef.TitleRU, vDef.TitleEN) else tostring(vid)
					title = string.gsub(title, "^Обет%s+", "")
					title = string.gsub(title, "^Vow of the%s+", "")
					title = string.gsub(title, "^Vow of%s+", "")
					local lbl = UITheme.makeLabel(pill, "◈ " .. title, UDim2.new(0, 0, 1, 0), UDim2.new(), acc, 10, Enum.TextXAlignment.Left, F.Mono)
					lbl.AutomaticSize = Enum.AutomaticSize.X
					lbl.TextWrapped = false
				end
			else
				vowBadgesRow.Visible = false
			end
		end
	end
end

function HudController.onStateSync(snap: any)
	lastSnapshot = snap
	if not snap or inLobby or not snap.hero then return end
	if snap.hero.schoolCounts then lastSchoolCounts = snap.hero.schoolCounts end
	updateCombatHUD(snap)
	syncBuildSlots(snap.hero)

	-- Live Player dot inside open Stage Atlas
	if atlasModal and atlasModal.Visible then
		local chart = atlasModal:FindFirstChild("RiverChart")
		local pDot = chart and chart:FindFirstChild("PlayerDot")
		if pDot and pDot:IsA("Frame") then
			local minX, maxX, minZ, maxZ = getMinimapBounds(activeRunStageId)
			local pu = 0.05 + math.clamp(((snap.hero.x or 0) - minX) / (maxX - minX), 0, 1) * 0.90
			local pv = 0.08 + math.clamp(((snap.hero.z or 0) - minZ) / (maxZ - minZ), 0, 1) * 0.84
			pDot.Position = UDim2.fromScale(pu, pv)
		end
	end

	-- Boss Bar
	if bossBarWrap then
		if snap.boss then
			bossBarWrap.Visible = true
			if bossNameLbl then
				local pTag = if snap.boss.phase == 2 then tr("  [ФАЗА II]", "  [PHASE II]") else ""
				bossNameLbl.Text = string.format("◆  %s%s  (%d / %d)  ◆", tr(snap.boss.titleRU or "BOSS", snap.boss.titleEN or "BOSS"), pTag, snap.boss.hp or 0, snap.boss.maxHp or 1)
				bossNameLbl.TextColor3 = if snap.boss.phase == 2 then C.GoldBright else C.White
			end
			if bossHpFill then
				bossHpFill.Size = UDim2.fromScale(math.clamp((snap.boss.hp or 0) / math.max(1, snap.boss.maxHp or 1), 0, 1), 1)
			end
		else
			bossBarWrap.Visible = false
		end
	end
end

function HudController.onWaveBanner(payload: any)
	if not waveBannerLbl or not payload then return end
	waveBannerToken += 1
	local myTok = waveBannerToken
	waveBannerLbl.Text = tr(payload.textRU or payload.rawText or "", payload.textEN or payload.rawText or "")
	waveBannerLbl.TextColor3 = UITheme.getAccent(nil, payload.colorHex, C.Gold)
	waveBannerLbl.Visible = true
	task.delay(3.4, function()
		if waveBannerToken == myTok and waveBannerLbl then
			waveBannerLbl.Visible = false
		end
	end)
end

function HudController.onOpenPOIModal(payload: any)
	if not payload or not poiModals then return end
	if atlasModal then atlasModal.Visible = false end
	if gothicAtlas then gothicAtlas.Close() end
	if inRunDrawer then inRunDrawer.Visible = false end
	if pauseModal then pauseModal.Visible = false end
	local k = tostring(payload.kind or "")
	if k == "Vow" then
		poiModals.ShowVows(payload, lang)
	elseif k == "Merchant" then
		poiModals.ShowMerchant(payload, lang)
	elseif k == "Altar" then
		poiModals.ShowAltar(payload, lang)
	elseif k == "Coffer" then
		poiModals.ShowCoffer(payload, lang)
	end
end

function HudController.onLevelUpChoices(payload: any)
	if not payload then return end
	currentLevelUpPayload = payload
	if payload.schoolCounts then lastSchoolCounts = payload.schoolCounts end
	if levelUpV2 then
		if atlasModal then atlasModal.Visible = false end
		if gothicAtlas then gothicAtlas.Close() end
		if inRunDrawer then inRunDrawer.Visible = false end
		if pauseModal then pauseModal.Visible = false end
		levelUpV2.Show(payload, lang)
	else
		showLevelUp(payload)
	end
end

function HudController.onChestJackpot(payload: any)
	if not chestModal or not payload then return end
	if atlasModal then atlasModal.Visible = false end
	clearContent(chestModal)

	IconRegistry.Mount(chestModal, "chest", 24, UDim2.new(0.5, -138, 0, 14), C.Gold)
	UITheme.makeLabel(chestModal, tr("СУНДУК ДОЗОРА x" .. tostring(payload.tier or 1), "WATCH TREASURE x" .. tostring(payload.tier or 1)), UDim2.new(1, -24, 0, 32), UDim2.fromOffset(12, 10), C.Gold, 18, Enum.TextXAlignment.Center, F.Display)

	local list = Instance.new("Frame")
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromOffset(20, 56)
	list.Size = UDim2.new(1, -40, 0, 260)
	list.Parent = chestModal
	local ll = Instance.new("UIListLayout"); ll.Padding = UDim.new(0, 8); ll.Parent = list

	for _, it in ipairs(payload.items or {}) do
		local acc = if it.isEvolution then C.Gold else UITheme.getAccent(it.id, it.colorHex, C.Teal)
		local row = Instance.new("Frame")
		row.BackgroundColor3 = if it.isEvolution then Color3.fromRGB(38, 30, 18) else C.Surface
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, 0, 0, 44)
		row.Parent = list
		UITheme.applyCorner(row, 4)
		UITheme.applyBorder(row, acc, 1, 0)

		IconRegistry.Mount(row, it.id, 22, UDim2.fromOffset(12, 11), acc)
		local tag = if it.isEvolution then tr("ЭВОЛЮЦИЯ · ", "EVOLUTION · ") else ("LV." .. tostring(it.nextLv or 1) .. " · ")
		UITheme.makeLabel(row, tag .. tr(it.titleRU or it.id, it.titleEN or it.id), UDim2.new(1, -54, 1, 0), UDim2.fromOffset(44, 0), acc, 13, Enum.TextXAlignment.Left, F.Heading)
	end

	local gRow = Instance.new("Frame")
	gRow.BackgroundTransparency = 1
	gRow.Position = UDim2.new(0, 20, 1, -90)
	gRow.Size = UDim2.new(1, -40, 0, 24)
	gRow.Parent = chestModal
	local gl = Instance.new("UIListLayout"); gl.FillDirection = Enum.FillDirection.Horizontal; gl.HorizontalAlignment = Enum.HorizontalAlignment.Center; gl.VerticalAlignment = Enum.VerticalAlignment.Center; gl.Padding = UDim.new(0, 6); gl.Parent = gRow
	IconRegistry.Get("gold", 15, C.Gold).Parent = gRow
	local gTxt = UITheme.makeLabel(gRow, string.format("+%d %s", payload.bonusGold or 0, tr("ЗОЛОТА", "GOLD")), UDim2.new(0, 0, 1, 0), UDim2.new(), C.Gold, 14, Enum.TextXAlignment.Left, F.Mono)
	gTxt.AutomaticSize = Enum.AutomaticSize.X; gTxt.TextWrapped = false

	UITheme.makeButton(chestModal, {
		text = tr("Продолжить дозор", "Continue Watch"),
		size = UDim2.new(0.56, 0, 0, 38),
		pos = UDim2.new(0.22, 0, 1, -52),
		accent = C.GoldBright,
		textColor = C.TextDark,
		bgColor = C.Gold,
		hoverBg = C.GoldBright,
		borderColor = C.GoldBright,
		textSize = 13,
		font = F.Heading,
		onHoverClickSfx = sfxClick,
		onClick = function() chestModal.Visible = false; syncModalDim() end,
	})

	chestModal.Visible = true
	syncModalDim()
end

function HudController.onRunEnded(payload: any)
	if not runEndedModal or not payload then return end
	if levelUpModal then levelUpModal.Visible = false end
	if chestModal then chestModal.Visible = false end
	if inRunDrawer then inRunDrawer.Visible = false end
	if atlasModal then atlasModal.Visible = false end
	clearContent(runEndedModal)

	awaitingReviveState = (not payload.finalized) and (not payload.victory)
	local title = if payload.victory then tr("Рассвет над переправой · Победа", "Dawn Over Reedwater · Victory") else tr("Дозор угас · Поражение", "The Vigil Fades · Defeat")
	local tCol = if payload.victory then C.Gold else C.Crimson
	UITheme.makeLabel(runEndedModal, title, UDim2.new(1, -24, 0, 34), UDim2.fromOffset(12, 14), tCol, 20, Enum.TextXAlignment.Center, F.Display)

	-- Clean Icon Stat Strip
	local sStrip = Instance.new("Frame")
	sStrip.BackgroundTransparency = 1
	sStrip.Position = UDim2.fromOffset(16, 52)
	sStrip.Size = UDim2.new(1, -32, 0, 26)
	sStrip.Parent = runEndedModal
	local sl = Instance.new("UIListLayout")
	sl.FillDirection = Enum.FillDirection.Horizontal; sl.HorizontalAlignment = Enum.HorizontalAlignment.Center; sl.VerticalAlignment = Enum.VerticalAlignment.Center; sl.Padding = UDim.new(0, 14); sl.Parent = sStrip

	local function addEndStat(ic: string, col: Color3, txt: string)
		local p = Instance.new("Frame"); p.BackgroundTransparency = 1; p.AutomaticSize = Enum.AutomaticSize.X; p.Size = UDim2.fromOffset(0, 22); p.Parent = sStrip
		local l2 = Instance.new("UIListLayout"); l2.FillDirection = Enum.FillDirection.Horizontal; l2.VerticalAlignment = Enum.VerticalAlignment.Center; l2.Padding = UDim.new(0, 5); l2.Parent = p
		IconRegistry.Get(ic, 13, col).Parent = p
		local lb = UITheme.makeLabel(p, txt, UDim2.new(0, 0, 1, 0), UDim2.new(), col, 12, Enum.TextXAlignment.Left, F.Mono)
		lb.AutomaticSize = Enum.AutomaticSize.X; lb.TextWrapped = false
	end
	addEndStat("timer", C.TextPrimary, fmtTime(payload.timeSurvived or 0))
	addEndStat("xp", C.Teal, "LV." .. tostring(payload.level or 1))
	addEndStat("kills", C.Crimson, tostring(payload.kills or 0))
	addEndStat("gold", C.Gold, "+" .. tostring(payload.goldEarned or 0))
	addEndStat("crystal", C.Violet, "+" .. tostring(payload.crystalsEarned or 0))

	-- Stage 6: Animated "Пепел Урны" (Urn Ash) Progress Bar + Quick Jump "[ Открыть Урну Пепла (N) ]"
	local urn = payload.urnProgress
	local dpsTopY = 88
	if type(urn) == "table" and payload.finalized then
		dpsTopY = 178
		local urnBox = Instance.new("Frame")
		urnBox.Name = "UrnProgressPanel"
		urnBox.BackgroundColor3 = Color3.fromRGB(16, 19, 28)
		urnBox.BorderSizePixel = 0
		urnBox.Position = UDim2.fromOffset(18, 84)
		urnBox.Size = UDim2.new(1, -36, 0, 82)
		urnBox.Parent = runEndedModal
		UITheme.applyCorner(urnBox, 5)
		local urnStroke = UITheme.applyBorder(urnBox, if (urn.keysGained or 0) > 0 then C.GoldBright else C.BorderGold, if (urn.keysGained or 0) > 0 then 1.6 else 1.1, 0)

		local bd = urn.breakdown or {}
		local added = math.floor(tonumber(urn.addedCharge) or 0)
		local beforePct = math.clamp((tonumber(urn.beforeCharge) or 0) / 100, 0, 1)
		local afterPct = math.clamp((tonumber(urn.afterCharge) or 0) / 100, 0, 1)
		local keysGained = math.floor(tonumber(urn.keysGained) or 0)
		local totalKeys = math.floor(tonumber(urn.totalAshKeys) or (profile.Keys and profile.Keys.AshUrn) or 0)

		local uHdrTxt = if keysGained > 0
			then string.format(tr("ПЕПЕЛ УРНЫ  +%d   ★ +%d КЛЮЧ УРНЫ ПЕПЛА!", "URN ASH  +%d   ★ +%d ASH URN KEY!"), added, keysGained)
			else string.format(tr("ПЕПЕЛ УРНЫ  +%d  (%d / 100)", "URN ASH  +%d  (%d / 100)"), added, math.floor(tonumber(urn.afterCharge) or 0))
		UITheme.makeLabel(urnBox, uHdrTxt, UDim2.new(0.64, -12, 0, 20), UDim2.fromOffset(12, 6), if keysGained > 0 then C.GoldBright else C.Gold, 12, Enum.TextXAlignment.Left, F.Heading)

		local bdTxt = string.format(tr("Волны +%d · Маяки +%d · Элиты +%d · Босс +%d", "Waves +%d · Beacons +%d · Elites +%d · Boss +%d"), bd.waves or 0, bd.beacons or 0, bd.elites or 0, bd.boss or 0)
		UITheme.makeLabel(urnBox, bdTxt, UDim2.new(0.64, -12, 0, 14), UDim2.fromOffset(12, 26), C.TextSecondary, 10, Enum.TextXAlignment.Left, F.Mono)

		local uTrack = Instance.new("Frame")
		uTrack.BackgroundColor3 = Color3.fromRGB(10, 12, 18)
		uTrack.BorderSizePixel = 0
		uTrack.Position = UDim2.fromOffset(12, 48)
		uTrack.Size = UDim2.new(if totalKeys > 0 then 0.60 else 0.96, -12, 0, 16)
		uTrack.ClipsDescendants = true
		uTrack.Parent = urnBox
		UITheme.applyCorner(uTrack, 6)
		UITheme.applyBorder(uTrack, C.BorderSubtle, 1, 0)

		local uFill = Instance.new("Frame")
		uFill.BackgroundColor3 = C.Gold
		uFill.BorderSizePixel = 0
		uFill.Size = UDim2.fromScale(beforePct, 1)
		uFill.Parent = uTrack
		UITheme.applyCorner(uFill, 6)

		-- Smooth filling tween with subtle flame crackle sound + gold flash on key award!
		task.spawn(function()
			task.wait(0.18)
			if not uFill.Parent then return end
			if added > 0 and audioMgr then audioMgr.playSFX("spellcast", 0.92) end
			if keysGained > 0 then
				local tw1 = TweenService:Create(uFill, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(1, 1) })
				tw1:Play()
				tw1.Completed:Wait()
				if not uFill.Parent then return end
				uFill.BackgroundColor3 = C.GoldBright
				urnStroke.Color = C.GoldBright
				if audioMgr then audioMgr.playSFX("chestJackpot", 1.05) end
				task.wait(0.28)
				if not uFill.Parent then return end
				uFill.Size = UDim2.fromScale(0, 1)
				uFill.BackgroundColor3 = C.Gold
				TweenService:Create(uFill, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(afterPct, 1) }):Play()
			else
				TweenService:Create(uFill, TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(afterPct, 1) }):Play()
			end
		end)

		if totalKeys > 0 then
			UITheme.makeButton(urnBox, {
				text = string.format(tr("Открыть Урну Пепла (%d)", "Open Ash Urn (%d)"), totalKeys),
				size = UDim2.new(0.36, -12, 0, 40),
				pos = UDim2.new(0.64, 0, 0.5, -20),
				accent = C.GoldBright,
				bgColor = Color3.fromRGB(46, 36, 16),
				hoverBg = Color3.fromRGB(66, 50, 22),
				textColor = C.GoldBright,
				borderColor = C.GoldBright,
				textSize = 11,
				font = F.Heading,
				onHoverClickSfx = sfxClick,
				onClick = function()
					inLobby = true
					awaitingReviveState = false
					runEndedModal.Visible = false
					if runRoot then runRoot.Visible = false end
					if lobbyRoot then lobbyRoot.Visible = true end
					activeTab = "reliquary"
					syncModalDim()
					if audioMgr then audioMgr.playMusic("lobby") end
					renderLobbyTab()
				end,
			})
		end
	end

	UITheme.makeLabel(runEndedModal, tr("ОТЧЁТ ПО УРОНУ АРСЕНАЛА (DPS)", "ARSENAL DAMAGE REPORT (DPS)"), UDim2.new(1, -32, 0, 20), UDim2.fromOffset(18, dpsTopY), C.Teal, 11, Enum.TextXAlignment.Left, F.Heading)
	local dpsScroll = Instance.new("ScrollingFrame")
	dpsScroll.BackgroundColor3 = C.Void
	dpsScroll.BackgroundTransparency = 0.25
	dpsScroll.BorderSizePixel = 0
	dpsScroll.Position = UDim2.fromOffset(18, dpsTopY + 24)
	dpsScroll.Size = UDim2.new(1, -36, 0, if dpsTopY > 100 then 236 else 256)
	dpsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	dpsScroll.CanvasSize = UDim2.new()
	dpsScroll.ScrollBarThickness = 5
	dpsScroll.ScrollBarImageColor3 = C.Gold
	dpsScroll.Parent = runEndedModal
	UITheme.applyCorner(dpsScroll, 4)
	UITheme.applyBorder(dpsScroll, C.BorderSubtle, 1, 0)
	UITheme.applyPadding(dpsScroll, 8, 8, 8, 8)
	local dl = Instance.new("UIListLayout"); dl.Padding = UDim.new(0, 6); dl.Parent = dpsScroll

	local maxDmg = 1
	for _, wd in ipairs(payload.weaponDamage or {}) do
		if (wd.damage or 0) > maxDmg then maxDmg = wd.damage end
	end
	for _, wd in ipairs(payload.weaponDamage or {}) do
		local acc = if wd.evolved then C.Gold else UITheme.getAccent(wd.id, nil, C.Teal)
		local row = Instance.new("Frame")
		row.BackgroundColor3 = C.Surface
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, -4, 0, 34)
		row.Parent = dpsScroll
		UITheme.applyCorner(row, 4)
		local bar = Instance.new("Frame")
		bar.BackgroundColor3 = if wd.evolved then Color3.fromRGB(68, 52, 24) else Color3.fromRGB(24, 44, 46)
		bar.BorderSizePixel = 0
		bar.Size = UDim2.fromScale(math.clamp((wd.damage or 0) / maxDmg, 0.04, 1), 1)
		bar.Parent = row
		UITheme.applyCorner(bar, 4)

		IconRegistry.Mount(row, wd.id, 16, UDim2.fromOffset(10, 9), acc)
		local name = tr(wd.titleRU or wd.id, wd.titleEN or wd.id)
		UITheme.makeLabel(row, string.format("%s   —   %d dmg  (%.1f DPS)", name, wd.damage or 0, wd.dps or 0), UDim2.new(1, -44, 1, 0), UDim2.fromOffset(34, 0), if wd.evolved then C.Gold else C.TextPrimary, 12, Enum.TextXAlignment.Left, F.Mono)
	end

	if awaitingReviveState then
		if payload.canReviveFree then
			UITheme.makeButton(runEndedModal, {
				text = tr("ВОСКРЕСНУТЬ (БЕСПЛАТНО)", "REVIVE (FREE)"),
				size = UDim2.new(0.45, 0, 0, 40),
				pos = UDim2.new(0.03, 0, 1, -104),
				accent = C.Teal,
				textColor = C.Teal,
				borderColor = C.Teal,
				iconObj = IconRegistry.Get("revive", 14, C.Teal),
				textSize = 12,
				onHoverClickSfx = sfxClick,
				onClick = function() runEndedModal.Visible = false; syncModalDim(); sendEvent("UseRevive", { source = "free" }) end,
			})
		else
			UITheme.makeButton(runEndedModal, {
				text = string.format(tr("ВОСКРЕСНУТЬ (%d)", "REVIVE (%d)"), payload.reviveCrystalCost or 20),
				size = UDim2.new(0.45, 0, 0, 40),
				pos = UDim2.new(0.03, 0, 1, -104),
				accent = C.Violet,
				textColor = C.Violet,
				borderColor = C.Violet,
				iconObj = IconRegistry.Get("crystal", 14, C.Violet),
				textSize = 12,
				onHoverClickSfx = sfxClick,
				onClick = function() runEndedModal.Visible = false; syncModalDim(); sendEvent("UseRevive", { source = "crystal" }) end,
			})
		end
		UITheme.makeButton(runEndedModal, {
			text = tr("ЭКСТРЕННЫЙ ДАР (МАГАЗИН)", "EMERGENCY GIFT (SHOP)"),
			size = UDim2.new(0.45, 0, 0, 40),
			pos = UDim2.new(0.52, 0, 1, -104),
			accent = C.Gold,
			textColor = C.Gold,
			borderColor = C.BorderGold,
			iconObj = IconRegistry.Get("emergency_gift", 14, C.Gold),
			textSize = 12,
			onHoverClickSfx = sfxClick,
			onClick = function() runEndedModal.Visible = false; syncModalDim(); sendEvent("DonatePurchase", { skuId = "drop_revive", useCrystals = false }) end,
		})
	end

	UITheme.makeButton(runEndedModal, {
		text = tr("Вернуться в Зал Дозора", "Return to Vigil Hall"),
		size = UDim2.new(0.94, 0, 0, 40),
		pos = UDim2.new(0.03, 0, 1, -52),
		accent = C.GoldBright,
		textColor = C.TextDark,
		bgColor = C.Gold,
		hoverBg = C.GoldBright,
		borderColor = C.GoldBright,
		iconObj = IconRegistry.Get("home", 14, C.TextDark),
		textSize = 13,
		font = F.Heading,
		onHoverClickSfx = sfxClick,
		onClick = function()
			if awaitingReviveState then
				sendEvent("EndRun", { evacuate = false })
			end
			inLobby = true
			awaitingReviveState = false
			runEndedModal.Visible = false
			if runRoot then runRoot.Visible = false end
			if lobbyRoot then lobbyRoot.Visible = true end
			syncModalDim()
			if audioMgr then audioMgr.playMusic("lobby") end
			renderLobbyTab()
		end,
	})

	runEndedModal.Visible = true
	syncModalDim()
end

function HudController.showToast(msgRU: string?, msgEN: string?, colorHex: any?)
	if not toastHolder then return end
	local col = if typeof(colorHex) == "Color3" then colorHex else UITheme.getAccent(nil, tostring(colorHex or "#E5C07B"), C.Gold)
	local f = UITheme.makeGlassPanel(toastHolder, UDim2.new(1, 0, 0, 32), UDim2.new(), 4, col, 0.08)
	UITheme.makeLabel(f, tr(msgRU or "", msgEN or msgRU or ""), UDim2.new(1, -16, 1, 0), UDim2.fromOffset(8, 0), col, 12, Enum.TextXAlignment.Center, F.Body)
	task.delay(3.4, function()
		if f and f.Parent then f:Destroy() end
	end)
end

function HudController.tickCooldowns(dt: number)
	if inLobby or HudController.isModalOpen() then return end
	local safeDt = math.clamp(dt, 0, 0.1)
	local changed = false
	if liveDashCd > 0 then
		liveDashCd = math.max(0, liveDashCd - safeDt)
		changed = true
	end
	if liveSlashCd > 0 then
		liveSlashCd = math.max(0, liveSlashCd - safeDt)
		changed = true
	end
	if slashPulseTimer > 0 then
		slashPulseTimer = math.max(0, slashPulseTimer - safeDt)
		changed = true
	end
	if dashPulseTimer > 0 then
		dashPulseTimer = math.max(0, dashPulseTimer - safeDt)
		changed = true
	end
	if changed then
		renderAbilityCooldownTiles()
	end
end

function HudController.notifyLocalCooldown(kind: string, maxCd: number, nextStep: number?)
	if kind == "slash" then
		liveSlashMax = math.max(0.5, maxCd or liveSlashMax)
		liveSlashCd = liveSlashMax
		if nextStep then
			liveSlashNextStep = math.clamp(nextStep, 1, 3)
		end
	elseif kind == "dash" then
		liveDashMax = math.max(0.5, maxCd or liveDashMax)
		liveDashCd = liveDashMax
	end
	renderAbilityCooldownTiles()
end

function HudController.pulseCooldown(kind: string)
	if kind == "slash" then
		slashPulseTimer = 0.22
	elseif kind == "dash" then
		dashPulseTimer = 0.22
	end
	renderAbilityCooldownTiles()
end

function HudController.getTouchMoveVector(): (number, number)
	return touchVecX, touchVecZ
end

function HudController.isInLobby(): boolean
	return inLobby
end

return HudController