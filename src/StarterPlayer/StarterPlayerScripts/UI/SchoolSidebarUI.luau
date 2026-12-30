--!strict
-- SchoolSidebarUI.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")

local SchoolConfig = require(Config:WaitForChild("SchoolConfig"))
local IconRegistry = require(Shared:WaitForChild("IconRegistry"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local SchoolSidebarUI = {}

export type SidebarHandle = {
	Root: Frame,
	Update: (counts: { [string]: number }?, lang: string?, sealedList: { string }?) -> (),
	HighlightPreview: (schools: { string }?, unlockingTiers: { { SchoolId: string, NewTier: number } }?) -> (),
	ClearHighlight: () -> (),
	Destroy: () -> (),
}

function SchoolSidebarUI.Create(parent: Instance, opts: {
	Size: UDim2?, Position: UDim2?, AnchorPoint: Vector2?, ZIndex: number?, SealMode: boolean?, OnToggleSeal: ((schoolId: string) -> ())?,
}): SidebarHandle
	local C = UITheme.Colors
	local F = UITheme.Fonts
	local baseZ = opts.ZIndex or 45
	local sealMode = opts.SealMode == true

	local root = Instance.new("Frame")
	root.Name = "SchoolSidebar"
	root.Size = opts.Size or UDim2.fromOffset(224, 430)
	root.Position = opts.Position or UDim2.fromOffset(0, 0)
	root.AnchorPoint = opts.AnchorPoint or Vector2.zero
	root.BackgroundColor3 = C.GlassDark
	root.BackgroundTransparency = 0.06
	root.BorderSizePixel = 0
	root.ZIndex = baseZ
	root.Parent = parent
	UITheme.applyCorner(root, 4)
	UITheme.applyBorder(root, C.BorderGold, 1.1, 0.15)
	UITheme.applyStoneGradient(root)
	UITheme.addGothicFiligree(root, C.BorderGold, true, true)

	local hdr = UITheme.makeLabel(root, "ШКОЛЫ ДОЗОРА", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(10, 8), C.Gold, 11, Enum.TextXAlignment.Left, F.Mono)
	hdr.ZIndex = baseZ + 1

	local subHdr = UITheme.makeLabel(root, "Пороги: 2 · 4 · 6", UDim2.new(1, -16, 0, 14), UDim2.fromOffset(10, 26), C.TextMuted, 10, Enum.TextXAlignment.Left, F.Body)
	subHdr.ZIndex = baseZ + 1

	local listHolder = Instance.new("Frame")
	listHolder.Name = "Rows"
	listHolder.Size = UDim2.new(1, -12, 1, -48)
	listHolder.Position = UDim2.fromOffset(6, 44)
	listHolder.BackgroundTransparency = 1
	listHolder.ZIndex = baseZ + 1
	listHolder.Parent = root

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = listHolder

	local tooltip = Instance.new("Frame")
	tooltip.Name = "SchoolTooltip"
	tooltip.Size = UDim2.fromOffset(274, 152)
	tooltip.Position = UDim2.new(1, 8, 0, 40)
	tooltip.BackgroundColor3 = Color3.fromRGB(12, 14, 22)
	tooltip.BackgroundTransparency = 0.02
	tooltip.BorderSizePixel = 0
	tooltip.Visible = false
	tooltip.ZIndex = baseZ + 40
	tooltip.Parent = root
	UITheme.applyCorner(tooltip, 4)
	local tipStroke = UITheme.applyBorder(tooltip, C.Gold, 1.2, 0)
	UITheme.applyStoneGradient(tooltip)
	UITheme.addGothicFiligree(tooltip, C.BorderGold, true, true)

	local tipTitle = UITheme.makeLabel(tooltip, "", UDim2.new(1, -16, 0, 20), UDim2.fromOffset(10, 8), C.Gold, 13, Enum.TextXAlignment.Left, F.Heading)
	tipTitle.ZIndex = baseZ + 41
	local tipT2 = UITheme.makeLabel(tooltip, "", UDim2.new(1, -16, 0, 34), UDim2.fromOffset(10, 30), C.TextSecondary, 10, Enum.TextXAlignment.Left, F.Body, true)
	tipT2.ZIndex = baseZ + 41
	local tipT4 = UITheme.makeLabel(tooltip, "", UDim2.new(1, -16, 0, 38), UDim2.fromOffset(10, 66), C.TextSecondary, 10, Enum.TextXAlignment.Left, F.Body, true)
	tipT4.ZIndex = baseZ + 41
	local tipT6 = UITheme.makeLabel(tooltip, "", UDim2.new(1, -16, 0, 40), UDim2.fromOffset(10, 106), C.TextSecondary, 10, Enum.TextXAlignment.Left, F.Body, true)
	tipT6.ZIndex = baseZ + 41

	type RowRef = { Frame: TextButton, Stroke: UIStroke, NameLbl: TextLabel, CountLbl: TextLabel, Diamonds: { TextLabel }, SealBadge: TextLabel, School: SchoolConfig.SchoolDef }
	local rows: { [string]: RowRef } = {}
	local curLang = "RU"
	local curCounts: { [string]: number } = {}
	local curSealed: { [string]: boolean } = {}

	local function showTooltipFor(sDef: SchoolConfig.SchoolDef, rowIdx: number)
		local pts = curCounts[sDef.Id] or 0
		local activeTier = SchoolConfig.GetActiveTier(pts)
		local col = Color3.fromHex(sDef.ColorHex)
		tipStroke.Color = col
		tipTitle.TextColor3 = col
		tipTitle.Text = string.format("%s  (%d/6)", SchoolConfig.GetName(sDef.Id, curLang), pts)
		local function fmtTier(tier: number, lbl: TextLabel)
			lbl.Text = string.format("(%d) %s", tier, SchoolConfig.GetTierDesc(sDef.Id, tier, curLang))
			lbl.TextColor3 = if activeTier >= tier then Color3.fromRGB(245, 232, 198) else Color3.fromRGB(130, 140, 158)
		end
		fmtTier(2, tipT2); fmtTier(4, tipT4); fmtTier(6, tipT6)
		tooltip.Position = UDim2.new(1, 8, 0, math.clamp(38 + (rowIdx - 1) * 44, 16, 260))
		tooltip.Visible = true
	end

	for idx, sId in ipairs(SchoolConfig.Order) do
		local sDef = SchoolConfig.Schools[sId]
		local sCol = Color3.fromHex(sDef.ColorHex)
		local btn = Instance.new("TextButton")
		btn.Name = "School_" .. sId; btn.LayoutOrder = idx; btn.Size = UDim2.new(1, 0, 0, 42)
		btn.BackgroundColor3 = Color3.fromRGB(15, 18, 26); btn.BackgroundTransparency = 0.15; btn.BorderSizePixel = 0
		btn.Text = ""; btn.AutoButtonColor = false; btn.ZIndex = baseZ + 2; btn.Parent = listHolder
		UITheme.applyCorner(btn, 3)
		local stroke = UITheme.applyBorder(btn, C.BorderSubtle, 1, 0)
		UITheme.applyStoneGradient(btn)

		local iconBox = Instance.new("ImageLabel")
		iconBox.Name = "Icon"; iconBox.Size = UDim2.fromOffset(24, 24); iconBox.Position = UDim2.fromOffset(8, 9)
		iconBox.BackgroundTransparency = 1; iconBox.ZIndex = baseZ + 3; iconBox.Parent = btn
		IconRegistry.ApplyIcon(iconBox, sDef.IconKey, sCol, 22)

		local nameLbl = UITheme.makeLabel(btn, SchoolConfig.GetName(sId, curLang), UDim2.new(1, -110, 0, 18), UDim2.fromOffset(38, 4), C.TextPrimary, 12, Enum.TextXAlignment.Left, F.Heading)
		nameLbl.ZIndex = baseZ + 3
		local countLbl = UITheme.makeLabel(btn, "0/6", UDim2.fromOffset(36, 16), UDim2.new(1, -42, 0, 4), C.TextMuted, 10, Enum.TextXAlignment.Right, F.Mono)
		countLbl.ZIndex = baseZ + 3

		local diamonds: { TextLabel } = {}
		for d = 1, 3 do
			local dl = UITheme.makeLabel(btn, "◇", UDim2.fromOffset(16, 14), UDim2.fromOffset(38 + (d - 1) * 18, 22), C.TextMuted, 12, Enum.TextXAlignment.Left, F.Mono)
			dl.ZIndex = baseZ + 3
			table.insert(diamonds, dl)
		end

		local sealBadge = UITheme.makeLabel(btn, "", UDim2.fromOffset(78, 14), UDim2.new(1, -84, 0, 23), Color3.fromRGB(224, 90, 90), 9, Enum.TextXAlignment.Right, F.Mono)
		sealBadge.ZIndex = baseZ + 3

		btn.MouseEnter:Connect(function() showTooltipFor(sDef, idx) end)
		btn.MouseLeave:Connect(function() tooltip.Visible = false end)
		if sealMode and opts.OnToggleSeal then
			btn.MouseButton1Click:Connect(function() opts.OnToggleSeal(sId) end)
		end
		rows[sId] = { Frame = btn, Stroke = stroke, NameLbl = nameLbl, CountLbl = countLbl, Diamonds = diamonds, SealBadge = sealBadge, School = sDef }
	end

	local function refreshBaseVisuals()
		hdr.Text = if sealMode then (if curLang == "RU" then "ЗАПЕЧАТЫВАНИЕ ШКОЛ" else "SEAL SCHOOLS") else (if curLang == "RU" then "ШКОЛЫ ДОЗОРА" else "VIGIL SCHOOLS")
		local sealedCount = 0; for _ in pairs(curSealed) do sealedCount += 1 end
		subHdr.Text = if sealMode
			then (if curLang == "RU" then string.format("Запечатано: %d / %d (клик)", sealedCount, SchoolConfig.MaxSealedSchools) else string.format("Sealed: %d / %d (click)", sealedCount, SchoolConfig.MaxSealedSchools))
			else (if curLang == "RU" then "Пороги: 2 · 4 · 6" else "Thresholds: 2 · 4 · 6")

		for _, sId in ipairs(SchoolConfig.Order) do
			local r = rows[sId]
			local sCol = Color3.fromHex(r.School.ColorHex)
			local pts = curCounts[sId] or 0
			local tier = SchoolConfig.GetActiveTier(pts)
			local isSealed = curSealed[sId] == true
			r.NameLbl.Text = SchoolConfig.GetName(sId, curLang)
			r.NameLbl.TextColor3 = if isSealed then Color3.fromRGB(160, 88, 96) elseif tier > 0 then sCol else C.TextSecondary
			r.CountLbl.Text = if sealMode then (if isSealed then "✕" else "○") else string.format("%d/6", pts)
			r.CountLbl.TextColor3 = if isSealed then Color3.fromRGB(224, 90, 90) elseif tier > 0 then sCol else C.TextMuted
			r.Stroke.Color = if isSealed then Color3.fromRGB(185, 58, 72) elseif tier > 0 then sCol else C.BorderSubtle
			r.Stroke.Thickness = if tier >= 4 or isSealed then 1.3 else 1.0
			r.Frame.BackgroundColor3 = if isSealed then Color3.fromRGB(28, 12, 16) elseif tier > 0 then Color3.fromRGB(18, 21, 30) else Color3.fromRGB(13, 15, 22)
			local thresholds = { 2, 4, 6 }
			for d = 1, 3 do
				local active = pts >= thresholds[d]
				r.Diamonds[d].Text = if active then "◆" else "◇"
				r.Diamonds[d].TextColor3 = if active then sCol else Color3.fromRGB(72, 80, 96)
			end
			r.SealBadge.Text = if isSealed then (if curLang == "RU" then "ЗАПЕЧАТАНО" else "SEALED") else ""
		end
	end

	local handle: SidebarHandle = {
		Root = root,
		Update = function(counts, lang, sealedList)
			if lang then curLang = lang end
			curCounts = counts or {}
			table.clear(curSealed)
			if sealedList then for _, sId in ipairs(sealedList) do curSealed[sId] = true end end
			refreshBaseVisuals()
		end,
		HighlightPreview = function(schools, unlockingTiers)
			refreshBaseVisuals()
			if not schools then return end
			local unlockMap: { [string]: number } = {}
			if unlockingTiers then for _, u in ipairs(unlockingTiers) do unlockMap[u.SchoolId] = u.NewTier end end
			for _, sId in ipairs(schools) do
				local r = rows[sId]
				if r then
					local uTier = unlockMap[sId]
					r.Stroke.Color = C.Gold; r.Stroke.Thickness = if uTier then 2.0 else 1.5
					r.Frame.BackgroundColor3 = Color3.fromRGB(36, 30, 18); r.NameLbl.TextColor3 = C.Gold
					if uTier then
						local dIdx = if uTier == 2 then 1 elseif uTier == 4 then 2 else 3
						r.Diamonds[dIdx].Text = "◆"; r.Diamonds[dIdx].TextColor3 = Color3.fromRGB(255, 232, 148)
						r.SealBadge.Text = string.format("+%d!", uTier); r.SealBadge.TextColor3 = C.Gold
					end
				end
			end
		end,
		ClearHighlight = function() refreshBaseVisuals() end,
		Destroy = function() root:Destroy() end,
	}
	refreshBaseVisuals()
	return handle
end

return SchoolSidebarUI