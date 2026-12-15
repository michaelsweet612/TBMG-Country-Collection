--[[ An unseen box to walk on, inside Juniper (ent_tbmg_dragon_insides). ]]
AddCSLuaFile()

ENT.Type      = "anim"
ENT.Base      = "base_anim"
ENT.Spawnable = false

function ENT:Initialize()
    if CLIENT then return end
    self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:DrawShadow(false)
    self.DoNotDuplicate, self.PhysgunDisabled = true, true
end

if CLIENT then
    function ENT:Draw() end
end
