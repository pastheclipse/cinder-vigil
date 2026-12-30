--!strict
-- WeaponBehaviorTypes.luau
-- Unified WeaponBehavior contract implemented by all 24 base weapons, 24 Ascensions, and 4 Hybrid Fusions.

export type WeaponBehavior = {
	Id: string,
	OnEquip: (state: any, runCtx: any) -> (),
	OnUpgrade: (state: any, newLevel: number, runCtx: any) -> (),
	OnTick: (state: any, dt: number, runCtx: any) -> (),
	OnUnequip: (state: any, runCtx: any) -> (),
}

return {}
