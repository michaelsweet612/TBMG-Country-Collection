AddCSLuaFile()

ENT.Type                  = "anim"
ENT.Base                  = "base_gmodentity"
ENT.PrintName             = "Dumb Headcrab"
ENT.Author                = "TbMg's Country Collection"
ENT.Category              = "TbMg's Country Collection"
ENT.Spawnable             = false
ENT.AdminOnly             = false
ENT.AutomaticFrameAdvance = true
ENT.RenderGroup           = RENDERGROUP_OPAQUE

function ENT:SetupDataTables()
    self:NetworkVar("Bool", 0, "IsAirborneFail")
end
