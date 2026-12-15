AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Fire Baba"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    -- States:
    -- 0 = Idle, 1 = Coil (blanket-flat open!), 2 = Lunge (ground scoop!),
    -- 3 = Chomping (mouth closed, backward/forward squeeze pulse, NO ragdoll!),
    -- 4 = SpitOut (aims sharply upward toward sky!), 5 = FireCharge,
    -- 6 = Dead, 7 = StemCut (cut stub waiting for detached head), 8 = Regrow (regrowing neck!)
    self:NetworkVar("Int",    0, "BabaState")
    self:NetworkVar("Int",    1, "StruggleCount")
    self:NetworkVar("Int",    2, "StruggleNeeded")
    self:NetworkVar("Int",    3, "LastBumpZone")
    self:NetworkVar("Int",    4, "BumpSeq")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "AimYaw")
    self:NetworkVar("Float",  2, "MouthOpen")      -- 0 = sealed closed, 1 = super-wide flat blanket!
    self:NetworkVar("Float",  3, "LastBumpTime")
    self:NetworkVar("Float",  4, "FlinchEnd")
    self:NetworkVar("Float",  5, "RegrowFrac")
    self:NetworkVar("Entity", 0, "TrappedVictim")
    self:NetworkVar("Entity", 1, "DetachedHead")
    self:NetworkVar("Vector", 0, "StrikePos")
end

-- Lock player movement while trapped inside Fire Baba's chewing jaws (Click / E / Space to struggle free!)
hook.Add("StartCommand", "TBMG_FireBabaLockCmd", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_FireBabaTrapped", false) then return end
    cmd:ClearMovement()
    cmd:RemoveKey(IN_DUCK)
    cmd:RemoveKey(IN_SPEED)
end)
