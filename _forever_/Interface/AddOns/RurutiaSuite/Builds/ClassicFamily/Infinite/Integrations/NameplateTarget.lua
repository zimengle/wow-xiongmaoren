local _, ns = ...
if not ns.Build.Is("classic-infinite") then return end
ns.NameplateTargetIntegration = {
    GetAnchor = function(_, unit, base, boundUnit)
        -- EUI exposes its active plate map. Use the visible custom health bar,
        -- never the hidden Blizzard bar; no hooks or config writes to EUI.
        local provider = _G.EllesmereNameplates_NS
        local plate = provider and provider.plates and provider.plates[unit]
        if plate and plate.health then return plate.health end
        -- NDui's oUF frame shares the plate with the hidden Blizzard UnitFrame.
        -- A recycled plate can still point at the previous unit until oUF binds it.
        local frame = base and base.unitFrame
        if not frame or not frame.isNamePlate or boundUnit(frame) ~= unit then return end
        local health = frame.Health
        if health and health.IsForbidden and not health:IsForbidden() and health:IsVisible() then return health end
    end,
}
