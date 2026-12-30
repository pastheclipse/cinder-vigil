--!strict
--!native
--!optimize 2
-- BitmapFont: встроенный растровый шрифт 4x6 (все символы всех рамп + спецсимволы)

export type CompiledGlyph = {
	count: number,
	xs: { number },
	ys: { number },
}

local BitmapFont = {}
BitmapFont.WIDTH = 4
BitmapFont.HEIGHT = 6

local RAW_4X6: { [string]: { number } } = {
	[" "] = { 0, 0, 0, 0, 0, 0 },
	["."] = { 0, 0, 0, 0, 4, 4 },
	[","] = { 0, 0, 0, 4, 4, 8 },
	["'"] = { 4, 4, 0, 0, 0, 0 },
	["`"] = { 8, 4, 0, 0, 0, 0 },
	["-"] = { 0, 0, 14, 0, 0, 0 },
	["_"] = { 0, 0, 0, 0, 0, 15 },
	[":"] = { 0, 4, 0, 0, 4, 0 },
	[";"] = { 0, 4, 0, 4, 4, 8 },
	["~"] = { 0, 5, 10, 0, 0, 0 },
	["="] = { 0, 15, 0, 15, 0, 0 },
	["+"] = { 0, 4, 14, 4, 0, 0 },
	["*"] = { 0, 10, 4, 10, 0, 0 },
	["/"] = { 1, 2, 2, 4, 4, 8 },
	["\\"] = { 8, 4, 4, 2, 2, 1 },
	["|"] = { 4, 4, 4, 4, 4, 4 },
	["^"] = { 4, 10, 0, 0, 0, 0 },
	["v"] = { 0, 0, 10, 10, 4, 0 },
	["i"] = { 4, 0, 4, 4, 4, 4 },
	["!"] = { 4, 4, 4, 4, 0, 4 },
	["x"] = { 0, 0, 10, 4, 10, 0 },
	["X"] = { 9, 9, 6, 6, 9, 9 },
	["o"] = { 0, 0, 6, 9, 9, 6 },
	["O"] = { 6, 9, 9, 9, 9, 6 },
	["["] = { 6, 4, 4, 4, 4, 6 },
	["]"] = { 6, 2, 2, 2, 2, 6 },
	["%"] = { 9, 1, 2, 4, 8, 9 },
	["#"] = { 10, 15, 10, 10, 15, 10 },
	["@"] = { 6, 9, 11, 11, 8, 7 },
	["$"] = { 7, 10, 6, 2, 10, 14 },
}

local BY_BYTE: { [number]: CompiledGlyph } = {}
local EMPTY_GLYPH: CompiledGlyph = { count = 0, xs = {}, ys = {} }

for ch, rows in pairs(RAW_4X6) do
	local byte = string.byte(ch)
	local xs: { number } = {}
	local ys: { number } = {}
	local count = 0
	for y = 1, 6 do
		local bits = rows[y]
		if bit32.band(bits, 8) ~= 0 then count += 1; xs[count] = 0; ys[count] = y - 1 end
		if bit32.band(bits, 4) ~= 0 then count += 1; xs[count] = 1; ys[count] = y - 1 end
		if bit32.band(bits, 2) ~= 0 then count += 1; xs[count] = 2; ys[count] = y - 1 end
		if bit32.band(bits, 1) ~= 0 then count += 1; xs[count] = 3; ys[count] = y - 1 end
	end
	BY_BYTE[byte] = { count = count, xs = xs, ys = ys }
end

function BitmapFont.getByByte(byte: number): CompiledGlyph
	return BY_BYTE[byte] or EMPTY_GLYPH
end

function BitmapFont.compileRamp(ramp: string): { number }
	local len = #ramp
	local out = table.create(len, 32)
	for i = 1, len do
		local b = string.byte(ramp, i)
		out[i] = if BY_BYTE[b] then b else 32
	end
	return out
end

return BitmapFont
