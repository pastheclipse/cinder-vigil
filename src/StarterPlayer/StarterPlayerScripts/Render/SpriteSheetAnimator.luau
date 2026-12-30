--!strict
--!optimize 2
-- SpriteSheetAnimator.luau
-- Ground-Up Dual-Layer 3D Workspace + Vigil Hall Portrait Entity Renderer for "Cinder Vigil · ASCII Survivors":
--   * 4-Part Synchronized Stack per Entity:
--       1. ContactShadow   (grounded elliptical shadow at foot pivot Y=0.08, scales cleanly with jump/levitation)
--       2. BaseSprite      (LightInfluence=0.18, high-contrast directional horizontal-fold micro-ASCII silhouette OR PNG Sheet)
--       3. EmissiveSprite  (LightInfluence=0, Brightness=4.4+, ONLY glowing weapons/eyes/runes/halos -> true Roblox Bloom!)
--       4. FlashOverlay    (75ms white/crimson hit-flash + kinetic squash-and-stretch + Dash ghostly afterimages + Death strips!)
--   * ZERO legacy MicroSpriteShader text blocks, ZERO InkBacking boxes, 60-FPS frame caching!
--   * Automatically switches to pixel-crisp PNG Sprite Sheet mode (`ImageRectOffset` + `ImageRectSize` + `Pixelated`)
--     the moment `BaseSheetId ~= ""` is set in EntitySpriteRegistry.luau!

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EntitySpriteRegistry = require(Shared:WaitForChild("EntitySpriteRegistry"))

local SpriteSheetAnimator = {}

export type DualLayerActor = {
	spec: EntitySpriteRegistry.EntitySpriteSpec,
	part: Part,
	shadowPart: Part,
	shadowGui: SurfaceGui,
	shadowOuter: Frame,
	baseGui: SurfaceGui,
	baseLabel: TextLabel?,
	baseImage: ImageLabel?,
	emisGui: SurfaceGui,
	emisLabel: TextLabel?,
	emisImage: ImageLabel?,
	flashGui: SurfaceGui,
	flashLabel: TextLabel?,
	hpGui: SurfaceGui?,
	hpBg: Frame?,
	hpFill: Frame?,
	shieldRing: TextLabel?,
	tagLabel: TextLabel?,
	statusLabel: TextLabel?,
	lastStatusBits: number,
	runePart: Part?,
	runeGui: SurfaceGui?,
	runeLabel: TextLabel?,
	widthStuds: number,
	heightStuds: number,
	curAnim: string,
	animTime: number,
	facing: number,
	flashTimer: number,
	flashColor: Color3,
	hitstopTimer: number,
	kbX: number,
	kbZ: number,
	squashX: number,
	squashY: number,
	lastCacheKey: string,
	useSheet: boolean,
	visible: boolean,
}

local FACE_VEC = Vector3.new(-0.14, 0.34, 0.86).Unit

type DualCanvas = {
	w: number,
	h: number,
	bCh: { string },
	bCol: { string },
	eCh: { string },
	eCol: { string },
}

local function newDualCanvas(w: number, h: number): DualCanvas
	local n = w * h
	return {
		w = w, h = h,
		bCh = table.create(n, " "), bCol = table.create(n, ""),
		eCh = table.create(n, " "), eCol = table.create(n, ""),
	}
end

local function putB(cv: DualCanvas, x: number, y: number, ch: string, hex: string)
	local xi = math.floor(x + 0.5)
	local yi = math.floor(y + 0.5)
	if xi < 1 or xi > cv.w or yi < 1 or yi > cv.h then return end
	local idx = (yi - 1) * cv.w + xi
	cv.bCh[idx] = ch
	cv.bCol[idx] = hex
end

local function putE(cv: DualCanvas, x: number, y: number, ch: string, hex: string)
	local xi = math.floor(x + 0.5)
	local yi = math.floor(y + 0.5)
	if xi < 1 or xi > cv.w or yi < 1 or yi > cv.h then return end
	local idx = (yi - 1) * cv.w + xi
	cv.eCh[idx] = ch
	cv.eCol[idx] = hex
end

local function drawLineB(cv: DualCanvas, x0: number, y0: number, x1: number, y1: number, ch: string, hex: string)
	local steps = math.max(1, math.ceil(math.max(math.abs(x1 - x0), math.abs(y1 - y0)) * 1.4))
	for i = 0, steps do
		local t = i / steps
		putB(cv, x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, ch, hex)
	end
end

local function drawLineE(cv: DualCanvas, x0: number, y0: number, x1: number, y1: number, ch: string, hex: string, coreHex: string?)
	local steps = math.max(1, math.ceil(math.max(math.abs(x1 - x0), math.abs(y1 - y0)) * 1.5))
	for i = 0, steps do
		local t = i / steps
		local px = x0 + (x1 - x0) * t
		local py = y0 + (y1 - y0) * t
		putE(cv, px, py, ch, hex)
		if coreHex and i > 0 and i < steps then
			putE(cv, px, py - 0.5, "=", coreHex)
		end
	end
end

local function escapeRich(s: string): string
	if not string.find(s, "[&<>]") then return s end
	s = string.gsub(s, "&", "&amp;")
	s = string.gsub(s, "<", "&lt;")
	s = string.gsub(s, ">", "&gt;")
	return s
end

local function mirrorChar(c: string): string
	if c == "/" then return "\\"
	elseif c == "\\" then return "/"
	elseif c == "(" then return ")"
	elseif c == ")" then return "("
	elseif c == "<" then return ">"
	elseif c == ">" then return "<"
	elseif c == "[" then return "]"
	elseif c == "]" then return "["
	end
	return c
end

local function serializeLayer(w: number, h: number, chArr: { string }, colArr: { string }, flipX: boolean): string
	local lines = table.create(h)
	local parts = {}
	local run = {}
	for y = 1, h do
		table.clear(parts)
		table.clear(run)
		local curHex = ""
		local rLen = 0
		local rowOff = (y - 1) * w
		for ix = 1, w do
			local x = if flipX then (w - ix + 1) else ix
			local idx = rowOff + x
			local c = chArr[idx]
			if flipX then c = mirrorChar(c) end
			local hex = if c == " " then "" else colArr[idx]
			if hex ~= curHex then
				if rLen > 0 then
					local s = escapeRich(table.concat(run, "", 1, rLen))
					if curHex == "" then
						table.insert(parts, s)
					else
						table.insert(parts, '<font color="')
						table.insert(parts, curHex)
						table.insert(parts, '">')
						table.insert(parts, s)
						table.insert(parts, "</font>")
					end
					rLen = 0
				end
				curHex = hex
			end
			rLen += 1
			run[rLen] = c
		end
		if rLen > 0 then
			local s = escapeRich(table.concat(run, "", 1, rLen))
			if curHex == "" then
				table.insert(parts, s)
			else
				table.insert(parts, '<font color="')
				table.insert(parts, curHex)
				table.insert(parts, '">')
				table.insert(parts, s)
				table.insert(parts, "</font>")
			end
		end
		lines[y] = table.concat(parts)
	end
	return table.concat(lines, "\n")
end

local function rasterizeHeroFrame(spec: EntitySpriteRegistry.EntitySpriteSpec, anim: string, frame: number): DualCanvas
	local w, h = 34, 38
	local cv = newDualCanvas(w, h)
	local id = spec.id
	local cx = 17.0

	local bobY = 0.0
	local leanX = 0.0
	local cloakSway = 0.0
	local stride = 0.0
	local weaponPhase = 0.0

	if anim == "Idle" then
		local ph = (frame - 1) * (math.pi * 0.5)
		bobY = math.sin(ph) * 0.65
		cloakSway = math.sin(ph + 0.6) * 0.9
		weaponPhase = math.sin(ph) * 0.5
	elseif anim == "Run" then
		local ph = (frame - 1) * (math.pi / 3)
		bobY = -math.abs(math.sin(ph)) * 1.15
		leanX = 1.6
		cloakSway = -2.4 - math.sin(ph) * 1.2
		stride = math.sin(ph) * 3.0
		weaponPhase = math.cos(ph) * 1.1
	elseif anim == "Dash" then
		bobY = -1.2
		leanX = 3.2
		cloakSway = -4.6
		stride = 3.4
		weaponPhase = 2.4
	elseif anim == "Attack" then
		local ph = (frame - 1) / 3
		bobY = -0.6
		leanX = 1.8 + ph * 1.4
		cloakSway = -2.8
		stride = 2.2
		weaponPhase = -2.0 + ph * 5.2
	elseif anim == "Hit" then
		bobY = 0.6
		leanX = -1.8
		cloakSway = 1.8
	elseif anim == "Death" then
		local t = math.clamp((frame - 1) / 4, 0, 1)
		local rowsKeep = math.max(2, math.floor(24 * (1 - t)))
		for dy = 0, rowsKeep do
			local y = math.floor(35 - dy * (1 - t * 0.45))
			local spread = math.floor((math.sin(dy * 3.7 + frame * 2.1)) * t * 9.0)
			local halfW = math.max(1, math.floor(5 * (1 - t * 0.4)))
			for dx = -halfW, halfW do
				local col = if (dy + dx) % 3 == 0 then spec.AccentHex elseif dx < 0 then spec.BodyBrightHex else spec.BodyMidHex
				local ch = if t > 0.6 then (if (dx % 2 == 0) then "." else "-") else "="
				putB(cv, cx + dx + spread, y, ch, col)
				if dy % 4 == 0 and math.abs(dx) <= 2 then
					putE(cv, cx + dx + spread, y, if t > 0.5 then "*" else "+", spec.AccentHex)
				end
			end
		end
		return cv
	end

	local hi = spec.BodyBrightHex
	local mid = spec.BodyMidHex
	local dk = spec.BodyDarkHex
	local acc = spec.AccentHex
	local core = spec.SecondaryHex
	local headY = 9.0 + bobY
	local shY = 14.5 + bobY
	local waistY = 23.0 + bobY
	local hemY = 31.5 + bobY * 0.5

	if id == "hero_aurelia" then
		local rotOff = (frame - 1) * 0.45
		for a = 0, 15 do
			local ang = a * (math.pi * 2 / 16) + rotOff
			local rx = cx - 0.5 + leanX * 0.5 + math.cos(ang) * 7.8
			local ry = shY + 1.0 + math.sin(ang) * 5.6
			local ch = if (a % 4 == 0) then "*" elseif (a % 2 == 0) then "·" else "+"
			putE(cv, rx, ry, ch, if a % 4 == 0 then core else acc)
		end
	elseif id == "hero_seraph" then
		local orbs = { "Ω", "✦", "◈", "Ω", "◈", "✦" }
		for k = 1, 6 do
			local ang = (k - 1) * (math.pi / 3) + (frame - 1) * 0.55
			local ox = cx + leanX * 0.4 + math.cos(ang) * 10.5
			local oy = shY + 2.0 + math.sin(ang) * 4.5
			if math.sin(ang) < 0.25 then
				putE(cv, ox, oy, orbs[k], if k % 2 == 1 then core else acc)
			end
		end
	elseif id == "hero_dracul" then
		for y = math.floor(shY - 1), math.floor(hemY + 2) do
			local t = math.clamp((y - shY) / math.max(1, hemY - shY), 0, 1)
			local capeL = cx - 4.5 - t * 6.2 + cloakSway * t + leanX * (1 - t)
			local capeR = cx + 4.5 + t * 5.0 + cloakSway * t * 0.6 + leanX * (1 - t)
			for x = math.floor(capeL), math.floor(capeR) do
				if x <= capeL + 2 or x >= capeR - 2 then
					local isLining = (x == math.floor(capeL) + 1 or x == math.floor(capeR) - 1)
					putB(cv, x, y, if isLining then "=" else "#", if isLining then "#9E182E" else "#1D1018")
				end
			end
		end
	end

	if id ~= "hero_seraph" then
		local lFootX = cx - 2.2 - stride * 0.85
		local rFootX = cx + 2.2 + stride * 0.85
		local lFootY = 36.0 - math.max(0, stride * 0.35)
		local rFootY = 36.0 - math.max(0, -stride * 0.35)
		drawLineB(cv, cx - 1.6 + leanX * 0.3, hemY - 2, lFootX, lFootY, "|", dk)
		drawLineB(cv, cx - 1.0 + leanX * 0.3, hemY - 2, lFootX + 0.8, lFootY, "#", mid)
		drawLineB(cv, cx + 1.6 + leanX * 0.3, hemY - 2, rFootX, rFootY, "|", mid)
		drawLineB(cv, cx + 2.2 + leanX * 0.3, hemY - 2, rFootX + 0.8, rFootY, "#", hi)
		putB(cv, lFootX + 0.5, lFootY, "=", mid)
		putB(cv, rFootX + 0.5, rFootY, "=", hi)
	else
		for dx = -4, 4, 2 do
			putE(cv, cx + dx + cloakSway * 0.5, hemY + 2.5 + math.abs(dx) * 0.25, if dx == 0 then ":" else ".", acc)
		end
	end

	local coatFlare = if id == "hero_dracul" then 4.2 elseif id == "hero_celeste" or id == "hero_aurelia" or id == "hero_seraph" then 3.6 else 2.8
	for y = math.floor(shY), math.floor(hemY) do
		local t = math.clamp((y - shY) / math.max(1, hemY - shY), 0, 1)
		local rowCx = cx + leanX * (1 - t * 0.65) + cloakSway * (t * t)
		local hw = if t < 0.42
			then (5.4 - t * 2.6)
			else (4.3 + ((t - 0.42) / 0.58) * coatFlare)
		if id == "hero_corvin" then hw *= 0.88 end
		local lx = math.floor(rowCx - hw)
		local rx = math.floor(rowCx + hw)
		for x = lx, rx do
			local nx = (x - rowCx) / math.max(1, hw)
			local foldBand = (y % 2 == 0)
			local isRim = (x == lx or x == rx)
			local lum = math.clamp(0.74 - nx * 0.36 - t * 0.22 + (if foldBand then 0.14 else -0.06), 0.05, 0.99)
			local col = if isRim then dk elseif lum > 0.62 then hi elseif lum > 0.34 then mid else dk
			local ch: string
			if isRim then
				ch = if nx < 0 then "/" else "\\"
			elseif y == math.floor(shY) or y == math.floor(shY) + 1 then
				ch = if lum > 0.58 then "#" else "="
			elseif foldBand then
				ch = if lum > 0.66 then "=" elseif lum > 0.40 then "-" else "_"
			else
				ch = if lum > 0.68 then "#" elseif lum > 0.42 then "%" else ":"
			end
			putB(cv, x, y, ch, col)
		end
	end

	local hCx = cx + leanX
	for dy = -3, 2 do
		local hw = if dy == -3 then 1.8 elseif dy == -2 then 2.8 elseif dy <= 1 then 3.2 else 2.4
		for dx = -math.floor(hw), math.floor(hw) do
			local lum = 0.86 - (dx / math.max(1, hw)) * 0.36 - (dy + 3) * 0.06
			local col = if lum > 0.62 then hi elseif lum > 0.35 then mid else dk
			local ch = if dy == -3 then "^" elseif math.abs(dx) == math.floor(hw) then (if dx < 0 then "/" else "\\") elseif lum > 0.65 then "@" else "#"
			putB(cv, hCx + dx, headY + dy, ch, col)
		end
	end

	if id == "hero_cassian" then
		for dx = -4, 4 do putB(cv, hCx + dx, shY - 1, "=", dk) end
		putE(cv, hCx + 0.5, headY, "=", core)
		putE(cv, hCx + 1.5, headY, "-", acc)
	elseif id == "hero_celeste" then
		putB(cv, hCx, headY - 4, "^", hi)
		putE(cv, hCx - 3.5, shY + 1, "♦", acc)
		putE(cv, hCx + 3.5, shY + 1, "♦", core)
		putE(cv, hCx + 1.2, headY, "·", core)
	elseif id == "hero_aurelia" then
		putB(cv, hCx - 1, headY - 6, "/", hi); putB(cv, hCx, headY - 6, "^", hi)
		putB(cv, hCx - 1.5, headY - 5, "/", hi); putB(cv, hCx - 0.5, headY - 5, "#", mid); putB(cv, hCx + 0.5, headY - 5, "\\", dk)
		putB(cv, hCx - 2.5, headY - 4, "/", hi); putB(cv, hCx - 1, headY - 4, "=", hi); putB(cv, hCx + 1, headY - 4, "#", mid); putB(cv, hCx + 2, headY - 4, "\\", dk)
		for dx = -5, 5 do putB(cv, hCx + dx, headY - 3, "=", if dx < 1 then hi else mid) end
		putE(cv, hCx, headY - 3, "☼", core)
	elseif id == "hero_corvin" then
		for s = 1, 8 do
			local sx = hCx - 2.5 - s + cloakSway * 0.35
			local sy = shY - 0.5 + math.sin(s * 0.7 + frame) * 1.1
			putB(cv, sx, sy, if s % 2 == 0 then "~" else "=", if s < 5 then "#F4F8FF" else mid)
		end
		putE(cv, hCx + 1.2, headY, "*", core)
	elseif id == "hero_dracul" then
		putB(cv, hCx - 3, headY - 4, "^", "#C8A464")
		putB(cv, hCx, headY - 5, "^", "#F2D28B")
		putB(cv, hCx + 3, headY - 4, "^", "#C8A464")
		for dx = -3, 3 do putB(cv, hCx + dx, headY - 3, "=", "#D8B46C") end
		putE(cv, hCx + 0.2, headY, "•", acc)
		putE(cv, hCx + 2.0, headY, "•", core)
	elseif id == "hero_seraph" then
		putE(cv, hCx, headY - 4.5, "Ω", core)
		putE(cv, hCx - 1, headY, "=", core); putE(cv, hCx + 1, headY, "=", core)
		local orbs = { "Ω", "✦", "◈", "Ω", "◈", "✦" }
		for k = 1, 6 do
			local ang = (k - 1) * (math.pi / 3) + (frame - 1) * 0.55
			local ox = cx + leanX * 0.4 + math.cos(ang) * 10.5
			local oy = shY + 2.0 + math.sin(ang) * 4.5
			if math.sin(ang) >= 0.25 then
				putE(cv, ox, oy, orbs[k], if k % 2 == 1 then core else acc)
			end
		end
	elseif id == "hero_veyla" then
		putE(cv, hCx - 2.5, headY - 4.5, "/", acc); putE(cv, hCx, headY - 5.5, "♦", core); putE(cv, hCx + 2.5, headY - 4.5, "\\", acc)
		for dx = -3, 3 do putE(cv, hCx + dx, headY - 3, "-", acc) end
		putE(cv, hCx + 0.5, headY, "·", core); putE(cv, hCx + 2.0, headY, "·", core)
	elseif id == "hero_mordecai" then
		putB(cv, hCx + 3.5, headY + 0.5, ">", hi); putB(cv, hCx + 4.5, headY + 1, ">", mid)
		for dx = -4, 4 do putB(cv, hCx + dx, headY - 3, "=", dk) end
		putE(cv, hCx + 1.2, headY, "◈", core)
	elseif id == "hero_brand" then
		for dx = -3, 3 do putB(cv, hCx + dx, headY - 3, "#", hi) end
		putB(cv, hCx, headY - 4.5, "+", core)
		putE(cv, hCx - 0.5, headY, "=", core); putE(cv, hCx + 1.5, headY, "=", acc)
	elseif id == "hero_soren" then
		putB(cv, hCx - 2, headY - 4.5, "/", mid); putB(cv, hCx, headY - 5, "^", hi); putB(cv, hCx + 2, headY - 4.5, "\\", dk)
		putE(cv, hCx, headY - 3.5, "☼", core)
		putE(cv, hCx + 0.8, headY, "•", core); putE(cv, hCx + 2.2, headY, "•", acc)
	end

	local handX = hCx + 4.2
	local handY = waistY - 1.5
	if id == "hero_cassian" then
		for i = 0, 10 do
			local t = i / 10
			local wx = handX + t * 11.5
			local wy = handY - 2.0 + math.sin(t * 4.5 + weaponPhase) * (2.6 + t * 1.4) - t * 3.0
			local ch = if i == 10 then "*" elseif i % 2 == 0 then "~" else "="
			putE(cv, wx, wy, ch, if i >= 8 then core else acc)
		end
	elseif id == "hero_celeste" then
		local tx = handX + 4.8 + math.cos(weaponPhase) * 1.2
		local ty = shY + 1.5 + math.sin(weaponPhase * 1.5) * 1.6
		putE(cv, tx, ty - 2, "^", core)
		putE(cv, tx - 1, ty - 1, "[", acc); putE(cv, tx, ty - 1, "♦", core); putE(cv, tx + 1, ty - 1, "]", acc)
		putE(cv, tx - 1, ty, "[", acc); putE(cv, tx, ty, "=", core); putE(cv, tx + 1, ty, "]", acc)
		putE(cv, tx, ty + 1, "v", acc)
	elseif id == "hero_aurelia" then
		local stX = handX + 2.5
		drawLineB(cv, stX, hemY + 2, stX + 1.2, headY - 2, "|", "#8E724C")
		putE(cv, stX + 1.2, headY - 4, "*", core)
		putE(cv, stX + 0.2, headY - 3, "/", acc); putE(cv, stX + 1.2, headY - 3, "♦", core); putE(cv, stX + 2.2, headY - 3, "\\", acc)
		putE(cv, stX + 1.2, headY - 2, "+", acc)
	elseif id == "hero_corvin" then
		local tipX1 = handX + 7.5 + weaponPhase * 0.9
		local tipY1 = headY - 3.5 - weaponPhase * 0.7
		drawLineE(cv, handX - 0.5, handY, tipX1, tipY1, "/", acc, core)
		putE(cv, tipX1, tipY1, "*", core)
		local lhX = hCx - 4.0
		drawLineE(cv, lhX, handY + 1, lhX - 5.2, handY + 4.8, "\\", acc, core)
	elseif id == "hero_dracul" then
		local tipX = handX + 8.5 + weaponPhase * 0.8
		local tipY = headY - 4.0 - weaponPhase * 0.6
		drawLineE(cv, handX, handY + 0.5, tipX, tipY, "/", acc, core)
		putE(cv, handX - 0.5, handY + 0.5, "+", "#FFD27A")
		for m = -5, 4, 3 do
			putE(cv, cx + m + cloakSway * 0.6, 36.5, "~", "#B8142C")
		end
	elseif id == "hero_seraph" then
		putE(cv, handX + 2.5, handY - 1, "*", core)
		putE(cv, handX + 3.8, handY - 2.2, "+", acc)
		putE(cv, hCx - 5.5, handY - 1, "*", core)
		putE(cv, hCx - 6.8, handY - 2.2, "+", acc)
	elseif id == "hero_veyla" then
		local sx = handX + 3.0
		drawLineE(cv, sx, hemY + 1, sx + 1.0, headY - 2.5, "|", acc, core)
		putE(cv, sx + 1.0, headY - 4, "❄", core)
		putE(cv, sx - 0.5, headY - 3, "*", acc); putE(cv, sx + 2.5, headY - 3, "*", acc)
	elseif id == "hero_mordecai" then
		local bx = handX + 3.5 + math.sin(weaponPhase) * 1.4
		drawLineB(cv, handX, handY - 2, bx, handY + 2.5, "/", mid)
		putE(cv, bx, handY + 3.2, "◈", core)
		putE(cv, bx - 1.2, handY + 4.2, "~", acc); putE(cv, bx + 1.2, handY + 4.2, "~", acc)
	elseif id == "hero_brand" then
		local shX = handX + 3.2
		for dy = -4, 4 do
			putB(cv, shX - 1, handY + dy, "[", mid)
			putB(cv, shX, handY + dy, "#", hi)
			putB(cv, shX + 1, handY + dy, "]", dk)
		end
		putE(cv, shX, handY, "+", core)
		drawLineE(cv, hCx - 4.5, handY, hCx - 8.5, headY - 2, "\\", acc, core)
	elseif id == "hero_soren" then
		local cx2 = handX + 5.0 + math.sin(weaponPhase * 1.4) * 2.2
		drawLineB(cv, handX, handY - 1, cx2, handY + 1.5, "~", "#C8A464")
		putE(cv, cx2, handY + 2.2, "☼", core)
		putE(cv, cx2, handY + 0.5, "^", acc); putE(cv, cx2 + 1.2, handY + 1.5, "*", acc)
	end

	-- Stage 5: Real 2D Skin Silhouette Overlay (Headgear, BackAccessory & Underfoot Aura)
	local sv = (spec :: any).SkinVisual
	if sv and sv.SilhouettePreset then
		local sil = sv.SilhouettePreset
		local hg = sil.Headgear
		local ba = sil.BackAccessory
		local eHex = if sv.Palette and sv.Palette.EmissiveCore then ("#" .. sv.Palette.EmissiveCore:ToHex()) else core
		local rHex = if sv.Palette and sv.Palette.EmissiveRim then ("#" .. sv.Palette.EmissiveRim:ToHex()) else acc
		local aHex = if sv.Palette and sv.Palette.ArmorAccent then ("#" .. sv.Palette.ArmorAccent:ToHex()) else hi

		if hg == "CrownSpikes" then
			putE(cv, hCx - 3, headY - 4, "^", eHex); putE(cv, hCx, headY - 5.2, "^", "#FFFFFF"); putE(cv, hCx + 3, headY - 4, "^", eHex)
			for dx = -3, 3 do putB(cv, hCx + dx, headY - 3, "=", aHex) end
		elseif hg == "Horns" then
			putE(cv, hCx - 3.5, headY - 3.5, "\\", rHex); putE(cv, hCx - 4.5, headY - 5, "/", eHex)
			putE(cv, hCx + 3.5, headY - 3.5, "/", rHex); putE(cv, hCx + 4.5, headY - 5, "\\", eHex)
		elseif hg == "HaloEclipse" then
			for dx = -3, 3 do putE(cv, hCx + dx, headY - 5, if dx == 0 then "◈" else "=", if math.abs(dx) <= 1 then eHex else rHex) end
		elseif hg == "WideHat" then
			for dx = -5, 5 do putB(cv, hCx + dx, headY - 3, "=", if dx < 0 then hi else dk) end
			putB(cv, hCx - 1, headY - 4.5, "/", hi); putB(cv, hCx, headY - 5, "^", aHex); putB(cv, hCx + 1, headY - 4.5, "\\", dk)
		elseif hg == "Veil" then
			putE(cv, hCx - 2, headY - 4.5, "(", eHex); putE(cv, hCx, headY - 5, "☽", "#FFFFFF"); putE(cv, hCx + 2, headY - 4.5, ")", eHex)
			putE(cv, hCx - 3, headY - 1, ":", rHex); putE(cv, hCx + 3, headY - 1, ":", rHex)
		elseif hg == "IronMask" then
			putB(cv, hCx - 2, headY, "[", aHex); putE(cv, hCx, headY, "=", eHex); putB(cv, hCx + 2, headY, "]", aHex)
		elseif hg == "PlagueMask" then
			putB(cv, hCx + 3, headY, ">", aHex); putE(cv, hCx + 4, headY + 0.5, ">", eHex)
		end

		if ba == "ShadowWings" or ba == "CinderSpikes" then
			for s = 1, 5 do
				local wy = shY - 2 + s * 1.4
				putE(cv, cx - 6 - s * 1.3, wy, "/", if s % 2 == 0 then eHex else rHex)
				putE(cv, cx + 6 + s * 1.3, wy, "\\", if s % 2 == 0 then eHex else rHex)
			end
		elseif ba == "SunHalo" or ba == "IronHalo" or ba == "EclipseRing" then
			for k = 0, 7 do
				local a = k * (math.pi / 4)
				local rx = hCx + math.cos(a) * 6.5
				local ry = shY - 1 + math.sin(a) * 5.2
				putE(cv, rx, ry, if k % 2 == 0 then "✦" else "·", if k % 2 == 0 then eHex else rHex)
			end
		elseif ba == "FloatingTome" or ba == "FrostCrystals" then
			putE(cv, cx - 8.5, shY - 1, "♦", eHex)
			putE(cv, cx + 8.5, shY - 1, "♦", eHex)
			putE(cv, hCx, headY - 6.2, "✦", "#FFFFFF")
		elseif ba == "BloodCrown" then
			putE(cv, hCx - 3.5, headY - 6, "^", rHex)
			putE(cv, hCx, headY - 6.8, "♦", eHex)
			putE(cv, hCx + 3.5, headY - 6, "^", rHex)
		end

		if sv.AuraVFX and sv.AuraVFX.Type ~= "None" then
			local auraHex = "#" .. sv.AuraVFX.Color:ToHex()
			putE(cv, cx - 6, 36.5, "~", auraHex)
			putE(cv, cx, 36.8, "◈", eHex)
			putE(cv, cx + 6, 36.5, "~", auraHex)
		end
	end

	return cv
end

local function rasterizeMobFrame(spec: EntitySpriteRegistry.EntitySpriteSpec, anim: string, frame: number): DualCanvas
	local arch = spec.archetype
	local w = if arch == "boss" then 46 elseif arch == "tank" then 36 elseif arch == "swarmer" then 26 else 30
	local h = if arch == "boss" then 44 elseif arch == "tank" then 36 elseif arch == "swarmer" then 24 else 32
	local cv = newDualCanvas(w, h)
	local cx = w * 0.5
	local cy = h * 0.52
	local hi, mid, dk, acc, core = spec.BodyBrightHex, spec.BodyMidHex, spec.BodyDarkHex, spec.AccentHex, spec.SecondaryHex
	local isTele = (anim == "Telegraph")
	local ph = (frame - 1) * (math.pi * 0.5)

	if arch == "swarmer" then
		local wingY = math.sin(ph * 2.0) * 4.5
		for dy = -3, 3 do
			local hw = if math.abs(dy) <= 1 then 2.6 else 1.6
			for dx = -math.floor(hw), math.floor(hw) do
				putB(cv, cx + dx, cy + dy, if dy == 0 then "#" else "%", if dx <= 0 then mid else dk)
			end
		end
		for side = -1, 1, 2 do
			for step = 2, 10 do
				local t = (step - 2) / 8
				local wy = cy - 1 + wingY * t - math.sin(t * math.pi) * 2.5
				local wx = cx + side * step
				putB(cv, wx, wy, if side < 0 then "/" else "\\", if t < 0.5 then hi else mid)
				putB(cv, wx, wy + 1.2, if step % 2 == 0 then "=" else "-", dk)
				if step < 8 then putB(cv, wx, wy + 2.2, ":", dk) end
			end
		end
		putE(cv, cx - 1, cy - 1, "•", if isTele then "#FFFFFF" else acc)
		putE(cv, cx + 1, cy - 1, "•", if isTele then "#FFFFFF" else core)
		putE(cv, cx, cy + 1, "*", acc)

	elseif arch == "anomaly" then
		local rot = (frame - 1) * 0.42
		local outerGlyphs = { "=", "-", "+", "*", ":", "~" }
		for i = 0, 19 do
			local a = i * (math.pi * 2 / 20) + rot
			local rx = cx + math.cos(a) * (w * 0.38)
			local ry = cy + math.sin(a) * (h * 0.34)
			local g = outerGlyphs[(i % #outerGlyphs) + 1]
			putB(cv, rx, ry, g, if i % 2 == 0 then hi else mid)
			if i % 2 == 0 or isTele then
				putE(cv, rx, ry, g, if i % 4 == 0 then core else acc)
			end
		end
		for i = 0, 11 do
			local a = i * (math.pi * 2 / 12) - rot * 1.6
			local rx = cx + math.cos(a) * (w * 0.21)
			local ry = cy + math.sin(a) * (h * 0.19)
			putE(cv, rx, ry, if i % 3 == 0 then "♦" else "=", if i % 3 == 0 then core else acc)
		end
		putE(cv, cx, cy, "@", "#FFFFFF")
		putE(cv, cx - 1, cy, "(", core); putE(cv, cx + 1, cy, ")", core)
		putE(cv, cx, cy - 1, "^", acc); putE(cv, cx, cy + 1, "v", acc)

	elseif arch == "tank" then
		local stomp = math.sin(ph) * 1.2
		local yOff = -math.abs(math.sin(ph)) * 0.8
		for y = 7, 25 do
			local t = (y - 7) / 18
			local hw = if t < 0.22 then (5 + t * 38) elseif t < 0.65 then 13.0 else (12.0 - (t - 0.65) * 10)
			for x = math.floor(cx - hw), math.floor(cx + hw) do
				local nx = (x - cx) / math.max(1, hw)
				local seam = (y == 12 or y == 18 or math.abs(x - cx) == 6)
				local lum = math.clamp(0.76 - nx * 0.38 - t * 0.24, 0.05, 0.99)
				local col = if seam then dk elseif lum > 0.62 then hi elseif lum > 0.34 then mid else dk
				local ch = if seam then "=" elseif lum > 0.68 then "@" elseif lum > 0.45 then "#" elseif lum > 0.25 then "M" else ":"
				putB(cv, x, y + yOff, ch, col)
			end
		end
		for y = 3, 8 do
			local hw = if y <= 4 then 3.2 else 4.8
			for x = math.floor(cx - hw), math.floor(cx + hw) do
				putB(cv, x, y + yOff, if y == 3 then "^" else "#", if x < cx then hi else mid)
			end
		end
		putB(cv, cx - 5, 3 + yOff, "\\", hi); putB(cv, cx + 5, 3 + yOff, "/", mid)
		for y = 26, 34 do
			for dx = -7, -2 do putB(cv, cx + dx, y + math.max(0, stomp), if y == 34 then "=" else "#", if dx < -4 then hi else mid) end
			for dx = 2, 7 do putB(cv, cx + dx, y + math.max(0, -stomp), if y == 34 then "=" else "#", if dx < 5 then mid else dk) end
		end
		putE(cv, cx - 2, 6 + yOff, "=", core); putE(cv, cx, 6 + yOff, "#", "#FFFFFF"); putE(cv, cx + 2, 6 + yOff, "=", acc)
		putE(cv, cx, 15 + yOff, "♦", "#FFFFFF")
		putE(cv, cx - 1, 15 + yOff, "<", acc); putE(cv, cx + 1, 15 + yOff, ">", acc)
		putE(cv, cx, 14 + yOff, "+", core); putE(cv, cx, 16 + yOff, "+", core)
		drawLineE(cv, cx + 13, 18 + yOff, cx + 16, 7 + yOff, "/", acc, core)

	elseif arch == "caster" then
		local bob = math.sin(ph) * 0.8
		for y = 4, 10 do
			local hw = math.max(1, (y - 3) * 0.72)
			for x = math.floor(cx - hw), math.floor(cx + hw) do
				putB(cv, x, y + bob, if y <= 5 then "^" else "#", if x < cx then hi else mid)
			end
		end
		for y = 11, 29 do
			local t = (y - 11) / 18
			local hw = 4.2 + t * 3.6
			for x = math.floor(cx - hw), math.floor(cx + hw) do
				local nx = (x - cx) / math.max(1, hw)
				local fold = ((x - math.floor(cx)) % 3 == 0)
				putB(cv, x, y + bob, if fold then "|" elseif nx < 0 then "#" else ":", if nx < -0.15 then hi elseif nx < 0.35 then mid else dk)
			end
		end
		putE(cv, cx - 1, 8 + bob, "•", acc); putE(cv, cx + 1, 8 + bob, "•", core)
		local orbX = cx + 8.5
		local orbY = 9 + bob
		drawLineB(cv, orbX, 29, orbX, orbY + 2, "|", mid)
		putE(cv, orbX, orbY, if isTele then "@" else "O", "#FFFFFF")
		putE(cv, orbX - 1, orbY, "(", acc); putE(cv, orbX + 1, orbY, ")", acc)
		putE(cv, orbX, orbY - 1, "*", core); putE(cv, orbX, orbY + 1, "*", acc)
		if isTele then
			putE(cv, orbX - 2, orbY - 1, "\\", core); putE(cv, orbX + 2, orbY - 1, "/", core)
		end

	elseif arch == "goblin" or arch == "mimic" then
		local hop = -math.abs(math.sin(ph * 1.5)) * 1.5
		for y = 8, 25 do
			local hw = if arch == "mimic" then 10 else 6.5
			for x = math.floor(cx - hw), math.floor(cx + hw) do
				local rim = (y == 8 or y == 25 or x <= cx - hw + 1 or x >= cx + hw - 1)
				putB(cv, x, y + hop, if rim then "=" else "#", if rim then hi else mid)
			end
		end
		putE(cv, cx, 14 + hop, if arch == "goblin" then "$" else "M", "#FFFFFF")
		putE(cv, cx - 3, 12 + hop, "*", acc); putE(cv, cx + 3, 12 + hop, "*", core)
		putE(cv, cx, 18 + hop, "♦", acc)

	elseif arch == "boss" then
		local pulse = math.sin(ph) * 1.0
		for y = 5, 28 do
			local t = (y - 5) / 23
			local span = 8 + math.sin(math.clamp(t * 1.05, 0.05, 0.98) * math.pi) * 13.5
			for side = -1, 1, 2 do
				for x = math.floor(cx + side * 6), math.floor(cx + side * span), side do
					local rib = ((y + math.abs(x - cx)) % 3 == 0)
					putB(cv, x, y + pulse, if rib then (if side < 0 then "/" else "\\") else "#", if side < 0 then mid else dk)
					if math.abs(x - (cx + side * span)) <= 1.2 then
						putE(cv, x, y + pulse, "*", acc)
					end
				end
			end
		end
		for y = 7, 38 do
			local t = (y - 7) / 31
			local hw = if t < 0.16 then (4 + t * 22) elseif t < 0.55 then 8.5 else (8.5 + (t - 0.55) * 8)
			for x = math.floor(cx - hw), math.floor(cx + hw) do
				local nx = (x - cx) / math.max(1, hw)
				local col = if nx < -0.2 then hi elseif nx < 0.35 then mid else dk
				local ch = if y % 3 == 0 then "=" elseif nx < 0 then "@" else "#"
				putB(cv, x, y + pulse, ch, col)
			end
		end
		for _, ox in ipairs({ -4, 0, 4 }) do
			putE(cv, cx + ox, 5 + pulse, "^", core)
			putE(cv, cx + ox, 6 + pulse, "|", acc)
		end
		putE(cv, cx - 2, 11 + pulse, "♦", "#FFFFFF"); putE(cv, cx + 2, 11 + pulse, "♦", "#FFFFFF")
		for dy = -2, 2 do
			for dx = -2, 2 do
				if dx * dx + dy * dy <= 4 then
					putE(cv, cx + dx, 20 + dy + pulse, if dx == 0 and dy == 0 then "@" else "+", if math.abs(dx) <= 1 and math.abs(dy) <= 1 then "#FFFFFF" else acc)
				end
			end
		end

	else
		local stride = math.sin(ph) * 2.4
		local bob = -math.abs(math.sin(ph)) * 0.9
		for dy = -2, 2 do
			local hw = if math.abs(dy) == 2 then 2.0 else 3.0
			for dx = -math.floor(hw), math.floor(hw) do
				putB(cv, cx + 1 + dx, 8 + dy + bob, if dy == 0 then "@" else "#", if dx < 0 then hi else mid)
			end
		end
		for y = 11, 22 do
			local t = (y - 11) / 11
			local hw = 4.6 - t * 1.4
			for x = math.floor(cx - hw), math.floor(cx + hw) do
				local isRib = (y % 2 == 0)
				putB(cv, x, y + bob, if isRib then "=" else ":", if x < cx then hi elseif isRib then mid else dk)
			end
		end
		drawLineB(cv, cx - 1.5, 22 + bob, cx - 2.5 - stride, 30, "|", mid)
		drawLineB(cv, cx + 1.5, 22 + bob, cx + 2.5 + stride, 30, "#", hi)
		putE(cv, cx + 0.5, 8 + bob, "•", acc)
		putE(cv, cx + 2.5, 8 + bob, "•", core)
		drawLineE(cv, cx + 4.5, 16 + bob, cx + 9.5, 11 + bob + (if isTele then -2 else 0), "/", acc, core)
	end

	if isTele then
		local r = 9.0 - ((frame - 1) % 3) * 2.5
		for a = 0, 5 do
			local ang = a * (math.pi / 3) + frame * 0.4
			putE(cv, cx + math.cos(ang) * r, cy + math.sin(ang) * r, "+", "#FFE888")
		end
	end

	return cv
end

type CachedFrame = { base: string, emis: string }
local frameCache: { [string]: CachedFrame } = {}

local function getProceduralFrame(spec: EntitySpriteRegistry.EntitySpriteSpec, anim: string, frame: number, flipX: boolean): CachedFrame
	local key = spec.id .. "|" .. tostring((spec :: any).SkinId or "default") .. "|" .. spec.AccentHex .. "|" .. anim .. "|" .. tostring(frame) .. "|" .. (if flipX then "L" else "R")
	local hit = frameCache[key]
	if hit then
		return hit
	end
	local cv = if spec.kind == "hero"
		then rasterizeHeroFrame(spec, anim, frame)
		else rasterizeMobFrame(spec, anim, frame)
	local built: CachedFrame = {
		base = serializeLayer(cv.w, cv.h, cv.bCh, cv.bCol, flipX),
		emis = serializeLayer(cv.w, cv.h, cv.eCh, cv.eCol, flipX),
	}
	frameCache[key] = built
	return built
end

local function makeSurface(part: Part, name: string, lightInf: number, brightness: number, zOff: number, cw: number, ch: number): SurfaceGui
	local sg = Instance.new("SurfaceGui")
	sg.Name = name
	sg.Adornee = part
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = lightInf
	sg.Brightness = brightness
	sg.ZOffset = zOff
	sg.ClipsDescendants = false
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(cw, ch)
	sg.Enabled = true
	sg.Parent = part
	return sg
end

function SpriteSheetAnimator.createActor(
	parentFolder: Folder,
	shadowFolder: Folder,
	spec: EntitySpriteRegistry.EntitySpriteSpec,
	withHpBar: boolean,
	withBossRune: boolean
): DualLayerActor
	local useSheet = (spec.BaseSheetId ~= "" and spec.BaseSheetId ~= nil)
	local heightStuds = spec.Scale
	local widthStuds = spec.Scale * spec.WidthRatio

	local part = Instance.new("Part")
	part.Name = "Actor_" .. spec.id
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(widthStuds, heightStuds, 0.14)
	part.CFrame = CFrame.new(0, -140, 0)
	part.Parent = parentFolder

	local shadowPart = Instance.new("Part")
	shadowPart.Name = "Shadow_" .. spec.id
	shadowPart.Anchored = true
	shadowPart.CanCollide = false
	shadowPart.CanQuery = false
	shadowPart.CanTouch = false
	shadowPart.CastShadow = false
	shadowPart.Transparency = 1
	shadowPart.Size = Vector3.new(widthStuds * 0.68, 0.06, widthStuds * 0.42)
	shadowPart.CFrame = CFrame.new(0, -140, 0) * CFrame.Angles(0, -math.pi * 0.5, 0)
	shadowPart.Parent = shadowFolder

	local shGui = Instance.new("SurfaceGui")
	shGui.Adornee = shadowPart
	shGui.Face = Enum.NormalId.Top
	shGui.LightInfluence = 0
	shGui.ZOffset = 0.05
	shGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	shGui.CanvasSize = Vector2.new(64, 64)
	shGui.Enabled = false
	shGui.Parent = shadowPart

	local shOuter = Instance.new("Frame")
	shOuter.AnchorPoint = Vector2.new(0.5, 0.5)
	shOuter.Position = UDim2.fromScale(0.5, 0.5)
	shOuter.Size = UDim2.fromScale(0.88, 0.78)
	shOuter.BackgroundColor3 = Color3.fromRGB(2, 4, 7)
	shOuter.BackgroundTransparency = 0.50
	shOuter.BorderSizePixel = 0
	shOuter.Parent = shGui
	local shCorner = Instance.new("UICorner")
	shCorner.CornerRadius = UDim.new(1, 0)
	shCorner.Parent = shOuter

	local isBoss = (spec.archetype == "boss")
	local isHero = (spec.kind == "hero")
	local cw = if isBoss then 312 elseif isHero then 260 else 228
	local ch = if isBoss then 352 elseif isHero then 320 else 276
	local fontSize = if isHero then 10 else 9

	local baseLightInf = if isHero then 0.08 else 0.14
	local baseBright = if isHero then 2.15 else 1.70
	local baseGui = makeSurface(part, "BaseSprite", baseLightInf, baseBright, 2.0, cw, ch)
	baseGui.Enabled = false
	local baseLabel: TextLabel? = nil
	local baseImage: ImageLabel? = nil

	local emisGui = makeSurface(part, "EmissiveSprite", 0.0, spec.GlowBrightness, 2.6, cw, ch)
	emisGui.Enabled = false
	local emisLabel: TextLabel? = nil
	local emisImage: ImageLabel? = nil

	local flashGui = makeSurface(part, "FlashOverlay", 0.0, 5.2, 3.2, cw, ch)
	flashGui.Enabled = false
	local flashLabel: TextLabel? = nil

	if useSheet then
		local bi = Instance.new("ImageLabel")
		bi.Name = "BaseSheet"
		bi.Size = UDim2.fromScale(1, 1)
		bi.BackgroundTransparency = 1
		bi.Image = spec.BaseSheetId
		bi.ResampleMode = Enum.ResamplerMode.Pixelated
		bi.ImageRectSize = Vector2.new(spec.FrameWidth, spec.FrameHeight)
		bi.Parent = baseGui
		baseImage = bi

		local ei = Instance.new("ImageLabel")
		ei.Name = "EmissiveSheet"
		ei.Size = UDim2.fromScale(1, 1)
		ei.BackgroundTransparency = 1
		ei.Image = if spec.EmissiveSheetId ~= "" then spec.EmissiveSheetId else spec.BaseSheetId
		ei.ImageTransparency = if spec.EmissiveSheetId ~= "" then 0 else 1
		ei.ResampleMode = Enum.ResamplerMode.Pixelated
		ei.ImageRectSize = Vector2.new(spec.FrameWidth, spec.FrameHeight)
		ei.Parent = emisGui
		emisImage = ei
	else
		local function makeLbl(parentGui: SurfaceGui, strokeTrans: number): TextLabel
			local l = Instance.new("TextLabel")
			l.Size = UDim2.fromScale(1, 1)
			l.BackgroundTransparency = 1
			l.BorderSizePixel = 0
			l.Font = Enum.Font.Code
			l.RichText = true
			l.TextScaled = false
			l.TextWrapped = false
			l.TextSize = fontSize
			l.LineHeight = 0.80
			l.TextXAlignment = Enum.TextXAlignment.Center
			l.TextYAlignment = Enum.TextYAlignment.Bottom
			l.TextColor3 = Color3.fromRGB(245, 248, 255)
			l.TextStrokeTransparency = strokeTrans
			l.TextStrokeColor3 = Color3.fromRGB(3, 5, 9)
			l.Text = ""
			l.Parent = parentGui
			return l
		end
		baseLabel = makeLbl(baseGui, 0.68)
		emisLabel = makeLbl(emisGui, 0.92)
		local fl = makeLbl(flashGui, 0.85)
		fl.RichText = false
		fl.TextColor3 = Color3.new(1, 1, 1)
		flashLabel = fl
	end

	local hpGui: SurfaceGui? = nil
	local hpBg: Frame? = nil
	local hpFill: Frame? = nil
	local shieldRing: TextLabel? = nil
	local tagLabel: TextLabel? = nil
	local statusLabel: TextLabel? = nil
	if withHpBar then
		local hg = makeSurface(part, "HudOverlay", 0, 1.6, 3.6, cw, ch)
		hg.Enabled = false
		local bg = Instance.new("Frame")
		bg.Name = "HpBg"
		bg.AnchorPoint = Vector2.new(0.5, 0)
		bg.Position = UDim2.new(0.5, 0, 1, -10)
		bg.Size = UDim2.new(0.54, 0, 0, 6)
		bg.BackgroundColor3 = Color3.fromRGB(10, 13, 18)
		bg.BackgroundTransparency = 0.12
		bg.BorderSizePixel = 0
		bg.Visible = false
		bg.Parent = hg
		local bgc = Instance.new("UICorner")
		bgc.CornerRadius = UDim.new(0, 2)
		bgc.Parent = bg

		local fl = Instance.new("Frame")
		fl.Name = "HpFill"
		fl.Size = UDim2.fromScale(1, 1)
		fl.BackgroundColor3 = Color3.fromRGB(224, 90, 90)
		fl.BorderSizePixel = 0
		fl.Parent = bg
		local flc = Instance.new("UICorner")
		flc.CornerRadius = UDim.new(0, 2)
		flc.Parent = fl

		local tl = Instance.new("TextLabel")
		tl.Name = "TagLabel"
		tl.Size = UDim2.new(1, 0, 0, 22)
		tl.Position = UDim2.new(0, 0, 0, 2)
		tl.BackgroundTransparency = 1
		tl.Font = Enum.Font.Code
		tl.TextSize = 14
		tl.TextColor3 = Color3.fromRGB(238, 196, 112)
		tl.TextStrokeTransparency = 0.08
		tl.TextStrokeColor3 = Color3.fromRGB(4, 6, 10)
		tl.Text = ""
		tl.Visible = false
		tl.Parent = hg
		tagLabel = tl

		local stl = Instance.new("TextLabel")
		stl.Name = "StatusLabel"
		stl.Size = UDim2.new(1, 0, 0, 16)
		stl.Position = UDim2.new(0, 0, 1, -26)
		stl.BackgroundTransparency = 1
		stl.Font = Enum.Font.Code
		stl.TextSize = 14
		stl.RichText = true
		stl.TextColor3 = Color3.new(1, 1, 1)
		stl.TextStrokeTransparency = 0.06
		stl.TextStrokeColor3 = Color3.fromRGB(4, 6, 10)
		stl.Text = ""
		stl.Visible = false
		stl.Parent = hg
		statusLabel = stl

		if spec.kind == "hero" then
			local sr = Instance.new("TextLabel")
			sr.Name = "ShieldRing"
			sr.Size = UDim2.fromScale(1, 0.22)
			sr.Position = UDim2.fromScale(0, 0.04)
			sr.BackgroundTransparency = 1
			sr.Font = Enum.Font.Code
			sr.TextSize = 18
			sr.TextColor3 = Color3.fromRGB(112, 232, 212)
			sr.Text = "(  ◈  )"
			sr.Visible = false
			sr.Parent = hg
			shieldRing = sr
		end

		hpGui = hg
		hpBg = bg
		hpFill = fl
	end

	local runePart: Part? = nil
	local runeGui: SurfaceGui? = nil
	local runeLabel: TextLabel? = nil
	if withBossRune then
		local rp = Instance.new("Part")
		rp.Name = "RuneCircle_" .. spec.id
		rp.Anchored = true
		rp.CanCollide = false
		rp.CanQuery = false
		rp.CanTouch = false
		rp.CastShadow = false
		rp.Transparency = 1
		local rSz = widthStuds * 1.48
		rp.Size = Vector3.new(rSz, 0.06, rSz)
		rp.CFrame = CFrame.new(0, -140, 0) * CFrame.Angles(0, -math.pi * 0.5, 0)
		rp.Parent = shadowFolder

		local rg = Instance.new("SurfaceGui")
		rg.Adornee = rp
		rg.Face = Enum.NormalId.Top
		rg.LightInfluence = 0
		rg.Brightness = 3.8
		rg.ZOffset = 0.07
		rg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		rg.CanvasSize = Vector2.new(192, 192)
		rg.Enabled = false
		rg.Parent = rp

		local rl = Instance.new("TextLabel")
		rl.Size = UDim2.fromScale(1, 1)
		rl.BackgroundTransparency = 1
		rl.Font = Enum.Font.Code
		rl.TextSize = 16
		rl.LineHeight = 0.85
		rl.TextColor3 = spec.AccentColor
		rl.Text = "      ·  ◈  ·      \n   *   - - -   *   \n ·   /       \\   · \n◈  |           |  ◈\n ·   \\       /   · \n   *   - - -   *   \n      ·  ◈  ·      "
		rl.Parent = rg

		runePart = rp
		runeGui = rg
		runeLabel = rl
	end

	return {
		spec = spec,
		part = part,
		shadowPart = shadowPart,
		shadowGui = shGui,
		shadowOuter = shOuter,
		baseGui = baseGui,
		baseLabel = baseLabel,
		baseImage = baseImage,
		emisGui = emisGui,
		emisLabel = emisLabel,
		emisImage = emisImage,
		flashGui = flashGui,
		flashLabel = flashLabel,
		hpGui = hpGui,
		hpBg = hpBg,
		hpFill = hpFill,
		shieldRing = shieldRing,
		tagLabel = tagLabel,
		statusLabel = statusLabel,
		lastStatusBits = 0,
		runePart = runePart,
		runeGui = runeGui,
		runeLabel = runeLabel,
		widthStuds = widthStuds,
		heightStuds = heightStuds,
		curAnim = "Idle",
		animTime = 0,
		facing = 1,
		flashTimer = 0,
		flashColor = Color3.new(1, 1, 1),
		hitstopTimer = 0,
		kbX = 0,
		kbZ = 0,
		squashX = 1,
		squashY = 1,
		lastCacheKey = "",
		useSheet = useSheet,
		visible = false,
	}
end

function SpriteSheetAnimator.setSpec(actor: DualLayerActor, newSpec: EntitySpriteRegistry.EntitySpriteSpec, scaleMult: number?)
	local sc = scaleMult or 1.0
	local h = newSpec.Scale * sc
	local w = h * newSpec.WidthRatio
	if actor.spec.id ~= newSpec.id or actor.spec.AccentHex ~= newSpec.AccentHex or math.abs(actor.heightStuds - h) > 0.15 then
		actor.spec = newSpec
		actor.widthStuds = w
		actor.heightStuds = h
		actor.part.Size = Vector3.new(w, h, 0.14)
		actor.shadowPart.Size = Vector3.new(w * 0.68, 0.06, w * 0.42)
		actor.emisGui.Brightness = newSpec.GlowBrightness
		if actor.runePart then
			local rSz = w * 1.48
			actor.runePart.Size = Vector3.new(rSz, 0.06, rSz)
		end
		if actor.runeLabel then
			actor.runeLabel.TextColor3 = newSpec.AccentColor
		end
		actor.lastCacheKey = ""
	end
end

function SpriteSheetAnimator.triggerFlash(actor: DualLayerActor, duration: number?, color: Color3?)
	actor.flashTimer = duration or 0.08
	actor.flashColor = color or Color3.new(1, 1, 1)
	actor.squashX = 1.20
	actor.squashY = 0.84
end

function SpriteSheetAnimator.triggerMicroHitstop(actor: DualLayerActor, duration: number?)
	actor.hitstopTimer = math.max(actor.hitstopTimer, duration or 0.03)
end

function SpriteSheetAnimator.impulseKnockback(actor: DualLayerActor, dirX: number, dirZ: number, mag: number)
	local len = math.sqrt(dirX * dirX + dirZ * dirZ)
	if len > 0.001 then
		actor.kbX = (dirX / len) * mag
		actor.kbZ = (dirZ / len) * mag
	end
end

local STATUS_BADGE_CACHE: { [number]: string } = {}
local function formatStatusBits(bits: number): string
	local cached = STATUS_BADGE_CACHE[bits]
	if cached then return cached end
	local p = {}
	if bit32.band(bits, 1) ~= 0 then table.insert(p, '<font color="#FF3B5C">♦</font>') end -- Bleed
	if bit32.band(bits, 2) ~= 0 then table.insert(p, '<font color="#FF9636">✶</font>') end -- Burn
	if bit32.band(bits, 8) ~= 0 then
		table.insert(p, '<font color="#CCF6FF">❖</font>') -- Freeze
	elseif bit32.band(bits, 4) ~= 0 then
		table.insert(p, '<font color="#56C2E6">✳</font>') -- Chill
	end
	if bit32.band(bits, 16) ~= 0 then table.insert(p, '<font color="#7C9EFF">⚡</font>') end -- Shock
	if bit32.band(bits, 32) ~= 0 then table.insert(p, '<font color="#FFD24C">◈</font>') end -- Doom
	if bit32.band(bits, 64) ~= 0 then table.insert(p, '<font color="#7FE072">●</font>') end -- Plague
	local out = table.concat(p, " ")
	STATUS_BADGE_CACHE[bits] = out
	return out
end

function SpriteSheetAnimator.setHpAndTag(
	actor: DualLayerActor,
	showHp: boolean,
	hpRatio: number,
	hpColor: Color3?,
	showShield: boolean,
	tagText: string?,
	tagColor: Color3?,
	statusBits: number?
)
	if not actor.hpGui then
		return
	end
	local sBits = statusBits or 0
	local hasStatus = (sBits ~= 0)
	local needHud = showHp or showShield or hasStatus or (tagText ~= nil and tagText ~= "")
	if actor.hpGui.Enabled ~= needHud then
		actor.hpGui.Enabled = needHud
	end
	if not needHud then
		return
	end
	if actor.hpBg and actor.hpFill then
		actor.hpBg.Visible = showHp
		if showHp then
			actor.hpFill.Size = UDim2.fromScale(math.clamp(hpRatio, 0, 1), 1)
			if hpColor then
				actor.hpFill.BackgroundColor3 = hpColor
			end
		end
	end
	if actor.shieldRing then
		actor.shieldRing.Visible = showShield
	end
	if actor.tagLabel then
		local hasTag = (tagText ~= nil and tagText ~= "")
		actor.tagLabel.Visible = hasTag
		if hasTag then
			if actor.tagLabel.Text ~= tagText then
				actor.tagLabel.Text = tagText :: string
			end
			if tagColor then
				actor.tagLabel.TextColor3 = tagColor
			end
		end
	end
	if actor.statusLabel then
		if actor.lastStatusBits ~= sBits then
			actor.lastStatusBits = sBits
			actor.statusLabel.Visible = hasStatus
			if hasStatus then
				actor.statusLabel.Text = formatStatusBits(sBits)
			else
				actor.statusLabel.Text = ""
			end
		end
	end
end

function SpriteSheetAnimator.resetForPool(actor: DualLayerActor)
	actor.curAnim = "Idle"
	actor.animTime = 0
	actor.flashTimer = 0
	actor.hitstopTimer = 0
	actor.kbX = 0
	actor.kbZ = 0
	actor.squashX = 1
	actor.squashY = 1
	actor.lastCacheKey = ""
	actor.lastStatusBits = 0
	if actor.hpGui then actor.hpGui.Enabled = false end
	if actor.hpBg then actor.hpBg.Visible = false end
	if actor.tagLabel then actor.tagLabel.Visible = false end
	if actor.statusLabel then actor.statusLabel.Visible = false; actor.statusLabel.Text = "" end
	if actor.shieldRing then actor.shieldRing.Visible = false end
	SpriteSheetAnimator.setVisible(actor, false)
end

function SpriteSheetAnimator.setVisible(actor: DualLayerActor, vis: boolean)
	if actor.visible == vis then
		return
	end
	actor.visible = vis
	actor.baseGui.Enabled = vis
	actor.emisGui.Enabled = vis
	actor.shadowGui.Enabled = vis
	if actor.runeGui then actor.runeGui.Enabled = vis end
	if not vis then
		actor.flashGui.Enabled = false
		if actor.hpGui then actor.hpGui.Enabled = false end
		actor.part.CFrame = CFrame.new(0, -140, 0)
		actor.shadowPart.CFrame = CFrame.new(0, -140, 0)
		if actor.runePart then
			actor.runePart.CFrame = CFrame.new(0, -140, 0)
		end
	end
end

function SpriteSheetAnimator.step(
	actor: DualLayerActor,
	dt: number,
	wx: number,
	wz: number,
	jumpY: number,
	animName: string,
	facing: number,
	clock: number,
	alphaOverride: number?,
	groundLiftY: number?
)
	if not actor.visible then
		SpriteSheetAnimator.setVisible(actor, true)
	end
	local spec = actor.spec

	local animDt = dt
	if actor.hitstopTimer > 0 then
		actor.hitstopTimer = math.max(0, actor.hitstopTimer - dt)
		animDt = 0
	end

	if actor.curAnim ~= animName then
		actor.curAnim = animName
		actor.animTime = 0
	else
		actor.animTime += animDt
	end
	actor.facing = if facing < 0 then -1 else 1

	local animDef = spec.Animations[animName] or spec.Animations.Idle
	local rawFrame = math.floor(actor.animTime * animDef.fps)
	local frameIdx: number
	if animDef.loop then
		frameIdx = (rawFrame % animDef.frames) + 1
	else
		frameIdx = math.min(animDef.frames, rawFrame + 1)
	end

	if math.abs(actor.kbX) > 0.02 or math.abs(actor.kbZ) > 0.02 then
		local decay = math.exp(-dt * 16)
		actor.kbX *= decay
		actor.kbZ *= decay
	else
		actor.kbX = 0
		actor.kbZ = 0
	end
	local rx = wx + actor.kbX
	local rz = wz + actor.kbZ

	actor.squashX = actor.squashX + (1.0 - actor.squashX) * math.min(1, dt * 16)
	actor.squashY = actor.squashY + (1.0 - actor.squashY) * math.min(1, dt * 16)
	local targetW = actor.widthStuds * actor.squashX
	local targetH = actor.heightStuds * actor.squashY
	if math.abs(actor.part.Size.X - targetW) > 0.05 or math.abs(actor.part.Size.Y - targetH) > 0.05 then
		actor.part.Size = Vector3.new(targetW, targetH, 0.14)
	end

	local hoverY = if spec.FloatHeight > 0.01 then (spec.FloatHeight + math.sin(clock * 3.4 + rx * 0.2) * 0.42) else 0
	local deckLift = groundLiftY or 0
	local totalLift = math.max(0, jumpY + hoverY)

	local pos = Vector3.new(rx, targetH * 0.46 + deckLift + totalLift, rz)
	actor.part.CFrame = CFrame.lookAt(pos, pos + FACE_VEC)

	local liftShrink = math.clamp(1.0 - totalLift * 0.12, 0.45, 1.0)
	actor.shadowPart.CFrame = CFrame.new(rx, 0.255 + deckLift, rz) * CFrame.Angles(0, -math.pi * 0.5, 0)
	actor.shadowOuter.Size = UDim2.fromScale(0.88 * liftShrink, 0.78 * liftShrink)
	actor.shadowOuter.BackgroundTransparency = math.clamp(0.50 + totalLift * 0.10, 0.46, 0.82)

	if actor.runePart then
		actor.runePart.CFrame = CFrame.new(rx, 0.265 + deckLift, rz) * CFrame.Angles(0, clock * 0.85, 0)
	end

	local flipX = (actor.facing < 0)
	local cacheKey = spec.id .. "|" .. animName .. "|" .. tostring(frameIdx) .. "|" .. (if flipX then "L" else "R")
	if actor.lastCacheKey ~= cacheKey then
		actor.lastCacheKey = cacheKey
		if actor.useSheet and actor.baseImage and actor.emisImage then
			local col = frameIdx - 1
			local row = animDef.row
			local fw, fh = spec.FrameWidth, spec.FrameHeight
			if flipX then
				actor.baseImage.ImageRectSize = Vector2.new(-fw, fh)
				actor.baseImage.ImageRectOffset = Vector2.new((col + 1) * fw, row * fh)
				actor.emisImage.ImageRectSize = Vector2.new(-fw, fh)
				actor.emisImage.ImageRectOffset = Vector2.new((col + 1) * fw, row * fh)
			else
				actor.baseImage.ImageRectSize = Vector2.new(fw, fh)
				actor.baseImage.ImageRectOffset = Vector2.new(col * fw, row * fh)
				actor.emisImage.ImageRectSize = Vector2.new(fw, fh)
				actor.emisImage.ImageRectOffset = Vector2.new(col * fw, row * fh)
			end
		elseif actor.baseLabel and actor.emisLabel then
			local fr = getProceduralFrame(spec, animName, frameIdx, flipX)
			actor.baseLabel.Text = fr.base
			actor.emisLabel.Text = fr.emis
			if actor.flashLabel then
				actor.flashLabel.Text = string.gsub(fr.base, "<[^>]+>", "")
			end
		end
	end

	if actor.flashTimer > 0 then
		actor.flashTimer = math.max(0, actor.flashTimer - dt)
		actor.flashGui.Enabled = (actor.flashTimer > 0)
		if actor.flashLabel then
			actor.flashLabel.TextColor3 = actor.flashColor
		end
	elseif actor.flashGui.Enabled then
		actor.flashGui.Enabled = false
	end

	local tr = alphaOverride or 0
	if actor.baseLabel then actor.baseLabel.TextTransparency = tr end
	if actor.emisLabel then actor.emisLabel.TextTransparency = tr end
	if actor.baseImage then actor.baseImage.ImageTransparency = tr end
end

function SpriteSheetAnimator.destroyActor(actor: DualLayerActor)
	actor.part:Destroy()
	actor.shadowPart:Destroy()
	if actor.runePart then
		actor.runePart:Destroy()
	end
end

local function hexToColor3(hex: string): Color3
	if #hex < 6 then return Color3.fromRGB(235, 240, 248) end
	local clean = string.gsub(hex, "#", "")
	local r = tonumber(string.sub(clean, 1, 2), 16) or 235
	local g = tonumber(string.sub(clean, 3, 4), 16) or 240
	local b = tonumber(string.sub(clean, 5, 6), 16) or 248
	return Color3.fromRGB(r, g, b)
end

function SpriteSheetAnimator.mountPortrait(heroId: string, container: Frame, accentColor: Color3, skinId: string?): (() -> ())
	local spec = EntitySpriteRegistry.getHero(heroId, skinId)
	local useAccent = if skinId and skinId ~= "" then spec.AccentColor else accentColor

	local sh = Instance.new("Frame")
	sh.Name = "PortraitShadow"
	sh.AnchorPoint = Vector2.new(0.5, 0.5)
	sh.Position = UDim2.fromScale(0.5, 0.90)
	sh.Size = UDim2.fromScale(0.62, 0.11)
	sh.BackgroundColor3 = Color3.fromRGB(2, 4, 7)
	sh.BackgroundTransparency = 0.28
	sh.BorderSizePixel = 0
	sh.ZIndex = 2
	sh.Parent = container
	local shc = Instance.new("UICorner")
	shc.CornerRadius = UDim.new(1, 0)
	shc.Parent = sh

	local glow = Instance.new("Frame")
	glow.Name = "PortraitAura"
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.54)
	glow.Size = UDim2.fromScale(0.84, 0.70)
	glow.BackgroundColor3 = useAccent
	glow.BackgroundTransparency = 0.84
	glow.BorderSizePixel = 0
	glow.ZIndex = 1
	glow.Parent = container
	local gc = Instance.new("UICorner")
	gc.CornerRadius = UDim.new(1, 0)
	gc.Parent = glow

	local wrap = Instance.new("Frame")
	wrap.Name = "HeroPortraitWrap"
	wrap.AnchorPoint = Vector2.new(0.5, 0.5)
	wrap.Position = UDim2.fromScale(0.5, 0.51)
	wrap.Size = UDim2.fromOffset(51, 57)
	wrap.BackgroundTransparency = 1
	wrap.ZIndex = 3
	wrap.Parent = container

	local cv = rasterizeHeroFrame(spec, "Idle", 1)
	local cellPx = 3
	local emisPixels: { Frame } = {}

	for gy = 0, 18 do
		for gx = 0, 16 do
			local bestEmisHex = ""
			local bestBaseHex = ""
			for sy = 1, 2 do
				local y = gy * 2 + sy
				local rowOff = (y - 1) * cv.w
				for sx = 1, 2 do
					local x = gx * 2 + sx
					local idx = rowOff + x
					if cv.eCh[idx] ~= " " and cv.eCol[idx] ~= "" then
						bestEmisHex = cv.eCol[idx]
					elseif cv.bCh[idx] ~= " " and cv.bCol[idx] ~= "" then
						if bestBaseHex == "" or cv.bCol[idx] == spec.BodyBrightHex then
							bestBaseHex = cv.bCol[idx]
						end
					end
				end
			end
			if bestEmisHex ~= "" then
				local px = Instance.new("Frame")
				px.BorderSizePixel = 0
				px.Position = UDim2.fromOffset(gx * cellPx, gy * cellPx)
				px.Size = UDim2.fromOffset(cellPx, cellPx)
				px.BackgroundColor3 = hexToColor3(bestEmisHex)
				px.ZIndex = 6
				px.Parent = wrap
				table.insert(emisPixels, px)
			elseif bestBaseHex ~= "" then
				local px = Instance.new("Frame")
				px.BorderSizePixel = 0
				px.Position = UDim2.fromOffset(gx * cellPx, gy * cellPx)
				px.Size = UDim2.fromOffset(cellPx, cellPx)
				px.BackgroundColor3 = hexToColor3(bestBaseHex)
				px.ZIndex = 4
				px.Parent = wrap
			end
		end
	end

	local elapsed = 0
	local conn = RunService.Heartbeat:Connect(function(dt)
		if not container.Parent then
			return
		end
		elapsed += dt
		local amp = if spec.FloatHeight > 0.1 then 0.045 else 0.018
		local baseY = if spec.FloatHeight > 0.1 then 0.47 else 0.51
		wrap.Position = UDim2.fromScale(0.5, baseY + math.sin(elapsed * 3.4) * amp)
		local pulseTr = 0.06 + (math.sin(elapsed * 5.2) * 0.5 + 0.5) * 0.22
		for i = 1, #emisPixels do
			emisPixels[i].BackgroundTransparency = pulseTr
		end
	end)

	return function()
		conn:Disconnect()
		if sh.Parent then sh:Destroy() end
		if glow.Parent then glow:Destroy() end
		if wrap.Parent then wrap:Destroy() end
	end
end

function SpriteSheetAnimator.getCachedFrame(spec: EntitySpriteRegistry.EntitySpriteSpec, anim: string, frame: number, flipX: boolean): { base: string, emis: string }
	return getProceduralFrame(spec, anim, frame, flipX)
end

return SpriteSheetAnimator
