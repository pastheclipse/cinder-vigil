--!strict
local SoundRegistry = {}
export type SoundSpec = { Id: string, SoundId: string, Volume: number, PitchMin: number, PitchMax: number, Category: "UI" | "Combat" | "Reliquary" | "Ambient" }
SoundRegistry.Sounds = {
	ui_hover = { Id = "ui_hover", SoundId = "rbxassetid://9119713951", Volume = 0.22, PitchMin = 0.98, PitchMax = 1.04, Category = "UI" },
	ui_click = { Id = "ui_click", SoundId = "rbxassetid://9119720940", Volume = 0.35, PitchMin = 0.95, PitchMax = 1.05, Category = "UI" },
	ui_seal = { Id = "ui_seal", SoundId = "rbxassetid://9125402735", Volume = 0.45, PitchMin = 0.88, PitchMax = 0.96, Category = "UI" },
	ui_error = { Id = "ui_error", SoundId = "rbxassetid://9119707213", Volume = 0.40, PitchMin = 0.80, PitchMax = 0.86, Category = "UI" },
	spinner_tick = { Id = "spinner_tick", SoundId = "rbxassetid://9119713951", Volume = 0.42, PitchMin = 0.96, PitchMax = 1.04, Category = "Reliquary" },
	gothic_bell = { Id = "gothic_bell", SoundId = "rbxassetid://9114221580", Volume = 0.72, PitchMin = 0.94, PitchMax = 1.00, Category = "Reliquary" },
	reliquary_reveal = { Id = "reliquary_reveal", SoundId = "rbxassetid://9125402735", Volume = 0.65, PitchMin = 1.02, PitchMax = 1.12, Category = "Reliquary" },
	dust_dissolve = { Id = "dust_dissolve", SoundId = "rbxassetid://9114222045", Volume = 0.45, PitchMin = 1.05, PitchMax = 1.18, Category = "Reliquary" },
	beacon_kindle = { Id = "beacon_kindle", SoundId = "rbxassetid://9114221580", Volume = 0.60, PitchMin = 1.05, PitchMax = 1.10, Category = "Combat" },
	crit_impact = { Id = "crit_impact", SoundId = "rbxassetid://9114222045", Volume = 0.55, PitchMin = 0.92, PitchMax = 1.06, Category = "Combat" },
	execute_toll = { Id = "execute_toll", SoundId = "rbxassetid://9114221580", Volume = 0.68, PitchMin = 0.78, PitchMax = 0.84, Category = "Combat" },
	shield_break = { Id = "shield_break", SoundId = "rbxassetid://9125402735", Volume = 0.58, PitchMin = 0.90, PitchMax = 1.00, Category = "Combat" },
	altar_pact = { Id = "altar_pact", SoundId = "rbxassetid://9114221580", Volume = 0.64, PitchMin = 0.72, PitchMax = 0.78, Category = "Combat" },
} :: { [string]: SoundSpec }
function SoundRegistry.Get(id: string): SoundSpec? return SoundRegistry.Sounds[id] end
function SoundRegistry.SamplePitch(spec: SoundSpec): number
	if spec.PitchMax <= spec.PitchMin then return spec.PitchMin end
	return spec.PitchMin + math.random() * (spec.PitchMax - spec.PitchMin)
end
return SoundRegistry