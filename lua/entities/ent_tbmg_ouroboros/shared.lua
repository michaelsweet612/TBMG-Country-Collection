AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Ouroboros"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

ENT.CameraFocusZ = 98
ENT.CameraDist   = 265

function ENT:SetupDataTables()
    -- States:
    -- 0 = Slither (regal serpentine pursuit)
    -- 1 = ArcaneSlash (sweeps staff & fires glowing purple arcane crescent bolts!)
    -- 2 = TailLunge (whips secondary horned tail-maw forward to bite/bind!)
    -- 3 = CoilBind (holding target in serpentine coil — spam to break free!)
    -- 4 = RageMeteors (at 66% & 33% HP: activates Arcane Shield + rains purple meteors!)
    -- 5 = Dead
    self:NetworkVar("Int",    0, "OuroState")
    self:NetworkVar("Int",    1, "RageStage")
    self:NetworkVar("Int",    2, "StruggleCount")
    self:NetworkVar("Int",    3, "StruggleNeeded")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "BossHealth")
    self:NetworkVar("Float",  2, "BossMaxHealth")
    self:NetworkVar("Float",  3, "FlinchEnd")
    self:NetworkVar("Bool",   0, "ShieldActive")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end

function ENT:GetPhaseLabel()
    if self:GetShieldActive() then
        return "RAGE: ARCANE SHIELD & METEORS!"
    end
    local r = self:GetRageStage()
    if r >= 2 then return "FINAL PHASE: QUEEN OF DARKNESS" end
    if r == 1 then return "PHASE 2: AWAKENED" end
    return "FINAL BOSS"
end
