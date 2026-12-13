AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_anim"
ENT.PrintName   = "EMS Stretcher"
ENT.Author      = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.RenderGroup = RENDERGROUP_OPAQUE

-- Local layout: origin = floor under the middle, +Y = the head end, +X = the patient's right
ENT.TopHigh = 31      -- mattress height with the legs down
ENT.TopLow  = 10      -- ... and folded (inside the ambulance, or lowered to the patient)

-- Crew drawn with it: 0 nobody, 1 two medics rolling it, 2 one medic riding in the back, 3 one medic loading it
function ENT:SetupDataTables()
    self:NetworkVar("Bool", 0, "Folded")
    self:NetworkVar("Bool", 1, "HasPatient")
    self:NetworkVar("Bool", 2, "Rolling")
    self:NetworkVar("Int", 0, "Crew")
    self:NetworkVar("Int", 1, "PatientSkin")
    self:NetworkVar("Float", 0, "GroundZ")
    self:NetworkVar("String", 0, "Patient")
    self:NetworkVar("String", 1, "MedicA")
    self:NetworkVar("String", 2, "MedicB")
end
