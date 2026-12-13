ENT.Type        = "anim"
ENT.Base        = "base_anim"
ENT.PrintName   = "EMS Heart Monitor"
ENT.Author      = "TbMg"
ENT.Spawnable   = false
ENT.RenderGroup = RENDERGROUP_OPAQUE

-- Mode: 0 just attached, 1 no pulse (CPR going), 2 heart beating, 3 flat line
function ENT:SetupDataTables()
    self:NetworkVar("Entity", 0, "Body")
    self:NetworkVar("Int",    0, "Mode")
end
