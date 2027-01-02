AddCSLuaFile()

ENT.Type        = "anim"
ENT.Base        = "base_gmodentity"
ENT.PrintName   = "Ouroboros"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = false
ENT.AdminOnly   = false
ENT.RenderGroup = RENDERGROUP_BOTH

ENT.CameraFocusZ = 165
ENT.CameraDist   = 420

function ENT:SetupDataTables()
    -- States:
    -- 0 = Slither (regal serpentine pursuit)
    -- 1 = SwordThrow (summons violet arcane sword & fires 4 crescent projectiles!)
    -- 2 = TailLunge (whips secondary horned tail-maw forward; tracks player in Phase 2+!)
    -- 3 = FierceHug (telegraphed Fierce Embrace lunge — CROUCH [CTRL] to duck underneath!)
    -- 4 = CoilBind (holding target in serpentine coil / embrace — spam to break free!)
    -- 5 = RageMeteors (66% & 33% HP: Arcane Shield + shootable Baptism of Meteorites!)
    -- 6 = CrystalVuln (Central Purple Crystal exposed after final meteor — 2x CRIT!)
    -- 7 = CrystalFinal (0 HP Final Last Stand: final meteor shower + exposed Crystal to shatter!)
    -- 8 = Dead
    self:NetworkVar("Int",    0, "OuroState")
    self:NetworkVar("Int",    1, "RageStage")
    self:NetworkVar("Int",    2, "StruggleCount")
    self:NetworkVar("Int",    3, "StruggleNeeded")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "BossHealth")
    self:NetworkVar("Float",  2, "BossMaxHealth")
    self:NetworkVar("Float",  3, "FlinchEnd")
    self:NetworkVar("Float",  4, "TailTrackYaw")
    self:NetworkVar("Float",  5, "TailTrackPitch")
    self:NetworkVar("Float",  6, "CrystalHP")
    self:NetworkVar("Float",  7, "CrystalMaxHP")
    self:NetworkVar("Bool",   0, "ShieldActive")
    self:NetworkVar("Bool",   1, "CrystalExposed")
    self:NetworkVar("Entity", 0, "TrappedVictim")
end

function ENT:GetPhaseLabel()
    local st = self:GetOuroState()
    if st == 7 then
        return "FINAL LAST STAND: CRYSTAL (" .. math.ceil(self:GetCrystalHP()) .. "/" .. math.ceil(self:GetCrystalMaxHP()) .. ")"
    end
    if st == 6 then
        return "CENTRAL CRYSTAL EXPOSED (2x CRIT!)"
    end
    if self:GetShieldActive() then
        return "FURY: BAPTISM OF METEORITES!"
    end
    if st == 3 then
        return "FIERCE EMBRACE!"
    end
    local r = self:GetRageStage()
    if r >= 2 then return "PHASE 3: TRACKING TAIL & FURY" end
    if r == 1 then return "PHASE 2: TRACKING SERPENT TAIL" end
    return "FINAL BOSS"
end

function ENT:GetBossHint()
    local st = self:GetOuroState()
    if st == 3 then
        return "FIERCE EMBRACE INCOMING — HOLD CROUCH [CTRL] TO DUCK UNDER!"
    end
    if st == 5 then
        return "SHOOT THE PURPLE METEORITES TO DROP HP & ARMOR ORBS!"
    end
    if st == 6 then
        return "SHOOT THE GLOWING CENTRAL PURPLE CRYSTAL FOR 2x CRIT DAMAGE!"
    end
    if st == 7 then
        return "FINAL STAND — SHATTER HER EXPOSED PURPLE CRYSTAL TO WIN!"
    end
    return ""
end
