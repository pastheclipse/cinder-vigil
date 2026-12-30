--!strict
--!optimize 2
-- WeaponVFXPresets.luau
-- Standardized 4-Layer Reels-VFX Contract for all 52 weapons (24 base + 24 Ascended + 4 Fusions):
--   Layer 1: White-Hot Core (#FFFFFF, LightInfluence = 0, Brightness 4.0-6.2)
--   Layer 2: Colored School Bloom + Pooled Transient PointLight (0.14-0.25s QuadOut, MAX_DYNAMIC_LIGHTS = 12)
--   Layer 3: Dotted / Glyph Shockwave Rim (`- = * + ▪`)
--   Layer 4: 4-Frame RGB Chromatic Glitch Edge & 4-8 Impact Shards on heavy hits / crits / Ascensions

local WeaponVFXPresets = {}

WeaponVFXPresets.MAX_DYNAMIC_LIGHTS = 12

export type VFXArchetype =
	"CrescentSlash" | "SanctumAura" | "RitualArc" | "CenserOrb" | "StonePillar" | "EclipseSingularity"
	| "FrostDrop" | "RimeFan" | "IcePendulum" | "MoonBolt" | "BranchingLightning" | "StormSphere"
	| "StilettoStream" | "BoomerangScythe" | "ShadowClone" | "PlagueFlask" | "BellWave" | "BloodChain"
	| "OrbitTome" | "SkeletonGuard" | "CrowDive" | "ThornShield" | "PiercingLance" | "GuillotineDrop"
	| "ThermalMeteor" | "SanguineMaelstrom" | "DirgeFlock" | "PhantomGuillotine"

export type VFXPreset = {
	Id: string,
	Archetype: VFXArchetype,
	School: string,
	-- Layer 1: White-Hot Core
	CoreHex: string,
	CoreBrightness: number,
	-- Layer 2: Colored Bloom + Dynamic PointLight
	BloomHex: string,
	AccentHex: string,
	LightRange: number,
	LightBrightness: number,
	LightDuration: number, -- 0.14..0.25s QuadOut
	LightPriority: number, -- 1..10 (higher wins budget when >= MAX_DYNAMIC_LIGHTS)
	-- Layer 3: Dotted / Glyph Shockwave Rim
	RimGlyphs: { string },
	RimExpandSpeed: number,
	-- Layer 4: Chromatic Glitch & Impact Shards
	EnableRGBGlitch: boolean,
	GlitchFrames: number,
	ShardCount: number,
	CameraShake: number,
}

local DEFAULT_RIM = { "-", "=", "*", "+", "▪" }
local FROST_RIM = { "*", "+", "·", "▪", "~" }
local STORM_RIM = { "/", "\\", "*", "+", "=" }
local DOOM_RIM = { "▪", "+", "~", "*", "·" }

local function makePreset(
	id: string,
	archetype: VFXArchetype,
	school: string,
	bloomHex: string,
	accentHex: string,
	coreBright: number,
	lightRange: number,
	lightBright: number,
	lightDur: number,
	priority: number,
	rim: { string },
	glitch: boolean,
	shards: number,
	shake: number
): VFXPreset
	return {
		Id = id,
		Archetype = archetype,
		School = school,
		CoreHex = "#FFFFFF",
		CoreBrightness = coreBright,
		BloomHex = bloomHex,
		AccentHex = accentHex,
		LightRange = lightRange,
		LightBrightness = lightBright,
		LightDuration = math.clamp(lightDur, 0.14, 0.25),
		LightPriority = priority,
		RimGlyphs = rim,
		RimExpandSpeed = 1.35,
		EnableRGBGlitch = glitch,
		GlitchFrames = if glitch then 4 else 0,
		ShardCount = math.clamp(shards, 4, 8),
		CameraShake = shake,
	}
end

WeaponVFXPresets.Presets = {
	-- School 1: Blood
	w_cinder_lash = makePreset("w_cinder_lash", "CrescentSlash", "Blood", "#D93848", "#F28C38", 5.2, 14, 2.8, 0.18, 5, DEFAULT_RIM, true, 5, 0.08),
	a_crimson_cleave = makePreset("a_crimson_cleave", "CrescentSlash", "Blood", "#FF3B5C", "#FFE49E", 6.0, 20, 4.0, 0.22, 8, DEFAULT_RIM, true, 8, 0.18),
	w_vigil_sanctum = makePreset("w_vigil_sanctum", "SanctumAura", "Blood", "#D93848", "#E5C07B", 4.2, 12, 1.8, 0.16, 3, DEFAULT_RIM, false, 4, 0.0),
	a_inquisitor_dome = makePreset("a_inquisitor_dome", "SanctumAura", "Blood", "#FF3B5C", "#FFF1C1", 5.5, 22, 3.6, 0.24, 7, DEFAULT_RIM, true, 7, 0.14),
	w_ritual_blade = makePreset("w_ritual_blade", "RitualArc", "Blood", "#D93848", "#FF3B5C", 5.6, 18, 3.4, 0.20, 6, DEFAULT_RIM, true, 6, 0.14),
	a_scarlet_covenant = makePreset("a_scarlet_covenant", "RitualArc", "Blood", "#FF2052", "#F5B942", 6.0, 24, 4.4, 0.24, 9, DEFAULT_RIM, true, 8, 0.22),

	-- School 2: Ash
	w_cinder_censer = makePreset("w_cinder_censer", "CenserOrb", "Ash", "#F28C38", "#FFB84D", 4.8, 14, 2.6, 0.18, 4, DEFAULT_RIM, false, 5, 0.06),
	a_cathedral_pyre = makePreset("a_cathedral_pyre", "CenserOrb", "Ash", "#FF7B29", "#FFF1C1", 5.8, 22, 4.0, 0.24, 8, DEFAULT_RIM, true, 8, 0.16),
	w_sepulcher_pillar = makePreset("w_sepulcher_pillar", "StonePillar", "Ash", "#F28C38", "#4CC9B0", 4.6, 16, 2.4, 0.20, 5, DEFAULT_RIM, false, 4, 0.04),
	a_ruinous_circle = makePreset("a_ruinous_circle", "StonePillar", "Ash", "#FF9933", "#FFF1C1", 5.8, 24, 3.8, 0.25, 8, DEFAULT_RIM, true, 7, 0.15),
	w_eclipse_eye = makePreset("w_eclipse_eye", "EclipseSingularity", "Ash", "#FF3B5C", "#F28C38", 5.8, 22, 4.2, 0.24, 8, DOOM_RIM, true, 8, 0.24),
	a_black_sun = makePreset("a_black_sun", "EclipseSingularity", "Ash", "#FF2052", "#FFF1C1", 6.0, 28, 5.0, 0.25, 10, DOOM_RIM, true, 8, 0.30),

	-- School 3: Frost
	w_frost_crown = makePreset("w_frost_crown", "FrostDrop", "Frost", "#56C2E6", "#AEEBFF", 4.6, 14, 2.4, 0.18, 4, FROST_RIM, false, 5, 0.06),
	a_blizzard_oblivion = makePreset("a_blizzard_oblivion", "FrostDrop", "Frost", "#7CE0FF", "#FFFFFF", 5.6, 22, 3.6, 0.22, 7, FROST_RIM, true, 7, 0.12),
	w_rime_shard = makePreset("w_rime_shard", "RimeFan", "Frost", "#56C2E6", "#D6F5FF", 4.5, 10, 1.8, 0.14, 3, FROST_RIM, false, 4, 0.0),
	a_glacial_shroud = makePreset("a_glacial_shroud", "RimeFan", "Frost", "#6CE5FF", "#FFFFFF", 5.6, 18, 3.2, 0.20, 7, FROST_RIM, true, 7, 0.12),
	w_crystalline_pendulum = makePreset("w_crystalline_pendulum", "IcePendulum", "Frost", "#56C2E6", "#A76BFF", 5.4, 18, 3.2, 0.20, 6, FROST_RIM, true, 6, 0.14),
	a_northern_verdict = makePreset("a_northern_verdict", "IcePendulum", "Frost", "#88ECFF", "#DFBFFF", 6.0, 24, 4.2, 0.24, 9, FROST_RIM, true, 8, 0.20),

	-- School 4: Storm
	w_herald_bolt = makePreset("w_herald_bolt", "MoonBolt", "Storm", "#6B8CFF", "#AEEBFF", 4.6, 10, 2.0, 0.14, 3, STORM_RIM, false, 4, 0.02),
	a_astral_verdict = makePreset("a_astral_verdict", "MoonBolt", "Storm", "#88A8FF", "#FFF1C1", 5.6, 16, 3.2, 0.18, 6, STORM_RIM, true, 6, 0.08),
	w_tempest_signet = makePreset("w_tempest_signet", "BranchingLightning", "Storm", "#6B8CFF", "#B56BFF", 5.8, 22, 4.4, 0.18, 7, STORM_RIM, true, 6, 0.14),
	a_heavens_scourge = makePreset("a_heavens_scourge", "BranchingLightning", "Storm", "#80D8FF", "#FFFFFF", 6.0, 26, 5.0, 0.22, 9, STORM_RIM, true, 8, 0.22),
	w_tempest_spire = makePreset("w_tempest_spire", "StormSphere", "Storm", "#6B8CFF", "#F28C38", 5.2, 18, 3.0, 0.20, 6, STORM_RIM, true, 5, 0.06),
	a_thunder_vault = makePreset("a_thunder_vault", "StormSphere", "Storm", "#90B4FF", "#FFF1C1", 6.0, 24, 4.4, 0.24, 9, STORM_RIM, true, 8, 0.18),

	-- School 5: Dusk
	w_dusk_stilettos = makePreset("w_dusk_stilettos", "StilettoStream", "Dusk", "#A76BFF", "#DCE4EE", 4.5, 9, 1.6, 0.14, 2, DEFAULT_RIM, false, 5, 0.0),
	a_wraith_barrage = makePreset("a_wraith_barrage", "StilettoStream", "Dusk", "#C490FF", "#FF3B5C", 5.4, 14, 2.8, 0.16, 6, DEFAULT_RIM, true, 6, 0.06),
	w_reapers_crescent = makePreset("w_reapers_crescent", "BoomerangScythe", "Dusk", "#A76BFF", "#4CC9B0", 5.0, 14, 2.6, 0.18, 5, DEFAULT_RIM, false, 5, 0.08),
	a_ossuary_scythe = makePreset("a_ossuary_scythe", "BoomerangScythe", "Dusk", "#DFBFFF", "#FFF1C1", 5.8, 22, 4.0, 0.22, 8, DEFAULT_RIM, true, 8, 0.18),
	w_assassins_shade = makePreset("w_assassins_shade", "ShadowClone", "Dusk", "#A76BFF", "#D93848", 5.2, 14, 2.6, 0.18, 6, DEFAULT_RIM, true, 6, 0.08),
	a_legion_shades = makePreset("a_legion_shades", "ShadowClone", "Dusk", "#C490FF", "#FF3B5C", 5.8, 20, 3.8, 0.22, 8, DEFAULT_RIM, true, 8, 0.16),

	-- School 6: Doom
	w_vial_pestilence = makePreset("w_vial_pestilence", "PlagueFlask", "Doom", "#7FB069", "#4CC9B0", 4.4, 12, 2.0, 0.18, 3, DOOM_RIM, false, 4, 0.02),
	a_miasma_font = makePreset("a_miasma_font", "PlagueFlask", "Doom", "#4CC9B0", "#A6E388", 5.4, 20, 3.4, 0.22, 7, DOOM_RIM, true, 6, 0.10),
	w_vespers_bell = makePreset("w_vespers_bell", "BellWave", "Doom", "#F5B942", "#7FB069", 5.4, 22, 3.4, 0.22, 6, DOOM_RIM, true, 6, 0.14),
	a_requiem_toll = makePreset("a_requiem_toll", "BellWave", "Doom", "#FFE49E", "#FF3B5C", 6.0, 28, 4.6, 0.25, 9, DOOM_RIM, true, 8, 0.24),
	w_heretics_chains = makePreset("w_heretics_chains", "BloodChain", "Doom", "#D93848", "#7FB069", 4.8, 14, 2.4, 0.18, 5, DOOM_RIM, false, 5, 0.06),
	a_abyssal_fetters = makePreset("a_abyssal_fetters", "BloodChain", "Doom", "#B56BFF", "#FF3B5C", 5.8, 22, 3.8, 0.22, 8, DOOM_RIM, true, 7, 0.16),

	-- School 7: Crypt
	w_crypt_breviary = makePreset("w_crypt_breviary", "OrbitTome", "Crypt", "#4CC9B0", "#F5B942", 4.6, 12, 2.0, 0.16, 3, DEFAULT_RIM, false, 4, 0.02),
	a_codex_damned = makePreset("a_codex_damned", "OrbitTome", "Crypt", "#F5B942", "#FF7B29", 5.6, 18, 3.4, 0.20, 7, DEFAULT_RIM, true, 7, 0.10),
	w_ossuary_choir = makePreset("w_ossuary_choir", "SkeletonGuard", "Crypt", "#4CC9B0", "#DCE4EE", 4.5, 12, 2.0, 0.16, 4, DEFAULT_RIM, false, 5, 0.04),
	a_crypt_vanguard = makePreset("a_crypt_vanguard", "SkeletonGuard", "Crypt", "#7CE8D4", "#FFF1C1", 5.6, 18, 3.4, 0.20, 7, DEFAULT_RIM, true, 7, 0.14),
	w_murder_crows = makePreset("w_murder_crows", "CrowDive", "Crypt", "#A76BFF", "#4CC9B0", 4.8, 10, 2.0, 0.14, 4, DEFAULT_RIM, false, 5, 0.04),
	a_eclipse_flock = makePreset("a_eclipse_flock", "CrowDive", "Crypt", "#C490FF", "#F5B942", 5.6, 18, 3.4, 0.20, 7, DEFAULT_RIM, true, 7, 0.12),

	-- School 8: Iron
	w_briar_bulwark = makePreset("w_briar_bulwark", "ThornShield", "Iron", "#9AA5B4", "#D93848", 4.8, 12, 2.2, 0.16, 4, DEFAULT_RIM, false, 5, 0.06),
	a_iron_maiden = makePreset("a_iron_maiden", "ThornShield", "Iron", "#DCE4EE", "#FF3B5C", 5.8, 20, 3.8, 0.22, 8, DEFAULT_RIM, true, 8, 0.16),
	w_penitent_lance = makePreset("w_penitent_lance", "PiercingLance", "Iron", "#E5C07B", "#6B8CFF", 5.6, 18, 3.4, 0.18, 6, STORM_RIM, true, 6, 0.12),
	a_sovereign_spire = makePreset("a_sovereign_spire", "PiercingLance", "Iron", "#FFF1C1", "#80D8FF", 6.0, 28, 4.8, 0.24, 9, STORM_RIM, true, 8, 0.24),
	w_executioner_cleaver = makePreset("w_executioner_cleaver", "GuillotineDrop", "Iron", "#FF3B5C", "#9AA5B4", 5.8, 20, 4.0, 0.22, 8, DEFAULT_RIM, true, 8, 0.24),
	a_vigil_guillotine = makePreset("a_vigil_guillotine", "GuillotineDrop", "Iron", "#FF2052", "#FFF1C1", 6.0, 28, 5.0, 0.25, 10, DEFAULT_RIM, true, 8, 0.32),

	-- 4 Legendary Hybrid Fusions
	f_thermal_ruin = makePreset("f_thermal_ruin", "ThermalMeteor", "Ash", "#FF7B29", "#56C2E6", 6.0, 28, 5.0, 0.25, 10, FROST_RIM, true, 8, 0.28),
	f_sanguine_maelstrom = makePreset("f_sanguine_maelstrom", "SanguineMaelstrom", "Blood", "#FF2052", "#6B8CFF", 6.0, 28, 5.0, 0.24, 10, STORM_RIM, true, 8, 0.26),
	f_dirge_flock = makePreset("f_dirge_flock", "DirgeFlock", "Doom", "#F5B942", "#4CC9B0", 6.0, 26, 4.6, 0.24, 10, DOOM_RIM, true, 8, 0.22),
	f_phantom_execution = makePreset("f_phantom_execution", "PhantomGuillotine", "Dusk", "#C490FF", "#FF2052", 6.0, 28, 5.0, 0.24, 10, DEFAULT_RIM, true, 8, 0.28),
} :: { [string]: VFXPreset }

function WeaponVFXPresets.Get(weaponId: string): VFXPreset
	return WeaponVFXPresets.Presets[weaponId] or WeaponVFXPresets.Presets.w_cinder_lash
end

-- ============================================================================
-- PRIORITY-BUDGETED DYNAMIC POINTLIGHT CONTROLLER (Hard cap: MAX_DYNAMIC_LIGHTS = 12)
-- ============================================================================
export type LightSlot = {
	Active: boolean,
	Position: Vector3,
	ColorHex: string,
	Range: number,
	BaseBrightness: number,
	CurrentBrightness: number,
	Age: number,
	Duration: number,
	Priority: number,
}

export type LightBudget = {
	MaxLights: number,
	_slots: { LightSlot },
	_activeCount: number,
	RequestLight: (self: LightBudget, pos: Vector3, preset: VFXPreset, cameraPos: Vector3?) -> LightSlot?,
	Step: (self: LightBudget, dt: number) -> (),
	GetActiveCount: (self: LightBudget) -> number,
	GetSlots: (self: LightBudget) -> { LightSlot },
	Reset: (self: LightBudget) -> (),
}

local LightBudgetMT = {}
LightBudgetMT.__index = LightBudgetMT

function WeaponVFXPresets.CreateLightBudget(maxLights: number?): LightBudget
	local cap = math.min(WeaponVFXPresets.MAX_DYNAMIC_LIGHTS, maxLights or WeaponVFXPresets.MAX_DYNAMIC_LIGHTS)
	local slots = table.create(cap) :: { LightSlot }
	for i = 1, cap do
		slots[i] = {
			Active = false,
			Position = Vector3.zero,
			ColorHex = "#FFFFFF",
			Range = 12,
			BaseBrightness = 2,
			CurrentBrightness = 0,
			Age = 0,
			Duration = 0.2,
			Priority = 0,
		}
	end
	local self = setmetatable({
		MaxLights = cap,
		_slots = slots,
		_activeCount = 0,
	}, LightBudgetMT)
	return (self :: any) :: LightBudget
end

local function computeLightScore(priority: number, pos: Vector3, cameraPos: Vector3?): number
	if not cameraPos then
		return priority * 100
	end
	local dx = pos.X - cameraPos.X
	local dz = pos.Z - cameraPos.Z
	local dist = math.sqrt(dx * dx + dz * dz)
	return priority * 100 - dist * 0.6
end

function LightBudgetMT.RequestLight(self: LightBudget, pos: Vector3, preset: VFXPreset, cameraPos: Vector3?): LightSlot?
	local slots = self._slots
	local freeSlot: LightSlot? = nil
	local worstSlot: LightSlot? = nil
	local worstScore = math.huge

	for i = 1, self.MaxLights do
		local s = slots[i]
		if not s.Active then
			freeSlot = s
			break
		end
		local remainingRatio = 1 - math.clamp(s.Age / math.max(0.01, s.Duration), 0, 1)
		local score = computeLightScore(s.Priority, s.Position, cameraPos) * remainingRatio
		if score < worstScore then
			worstScore = score
			worstSlot = s
		end
	end

	local chosen = freeSlot
	if not chosen then
		local incomingScore = computeLightScore(preset.LightPriority, pos, cameraPos)
		if worstSlot and incomingScore > worstScore then
			chosen = worstSlot
		else
			return nil
		end
	else
		self._activeCount += 1
	end

	local c = chosen :: LightSlot
	c.Active = true
	c.Position = pos
	c.ColorHex = preset.BloomHex
	c.Range = preset.LightRange
	c.BaseBrightness = preset.LightBrightness
	c.CurrentBrightness = preset.LightBrightness
	c.Age = 0
	c.Duration = preset.LightDuration
	c.Priority = preset.LightPriority
	return c
end

function LightBudgetMT.Step(self: LightBudget, dt: number)
	if self._activeCount == 0 then
		return
	end
	local slots = self._slots
	local alive = 0
	for i = 1, self.MaxLights do
		local s = slots[i]
		if s.Active then
			s.Age += dt
			if s.Age >= s.Duration then
				s.Active = false
				s.CurrentBrightness = 0
			else
				-- QuadOut decay
				local t = s.Age / s.Duration
				local inv = 1 - t
				s.CurrentBrightness = s.BaseBrightness * (inv * inv)
				alive += 1
			end
		end
	end
	self._activeCount = alive
end

function LightBudgetMT.GetActiveCount(self: LightBudget): number
	return self._activeCount
end

function LightBudgetMT.GetSlots(self: LightBudget): { LightSlot }
	return self._slots
end

function LightBudgetMT.Reset(self: LightBudget)
	for i = 1, self.MaxLights do
		local s = self._slots[i]
		s.Active = false
		s.CurrentBrightness = 0
		s.Age = 0
	end
	self._activeCount = 0
end

return WeaponVFXPresets
