AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- CARNIVOROUS STALK: a flytrap head on a stalk. Walk under it and it shivers,
-- then swoops down and takes you up in its mouth. It never chews: it just holds
-- on and slowly digests, the way the real plant does, until you fight your way out.
-- ============================================================================

local OPEN, WARN, SNAP, HOLD = 0, 1, 2, 3

local SOAK      = 9            -- seconds held before digestion starts to hurt
local EVERY     = 2.5          -- then this often
local DIGEST    = 3            -- this much (NPCs three times that)

ENT.Trigger  = 56
ENT.ExitDist = 96
ENT.OpenMins, ENT.OpenMaxs = Vector(-18, -18, 0), Vector(18, 18, 130)
ENT.ShutMins, ENT.ShutMaxs = Vector(-34, -34, 0), Vector(34, 34, 140)
ENT.PlantName = "Carnivorous Stalk"

--- tell every client where it is about to lunge (the head turns toward it, then strikes)
function ENT:AimAtStepper()
    local who = self:FindStepper(self.Trigger + 14)
    if IsValid(who) then
        local at = who:GetPos()
        self:SetNWVector("StrikePos", Vector(at.x, at.y, at.z + (who:IsPlayer() and 34 or who:OBBCenter().z)))
    end
end

function ENT:Enter(state)
    if state == WARN or state == SNAP then self:AimAtStepper() end
    self.BaseClass.Enter(self, state)
end

function ENT:Think()
    if self:GetTrapState() == WARN then self:AimAtStepper() end
    return self.BaseClass.Think(self)
end

function ENT:HoldPos() return self:GetPos() + Vector(0, 0, self.StalkHeight - 30) end

function ENT:Initialize()
    self.BaseClass.Initialize(self)
    self.PrintName = "Carnivorous Stalk"
    self:SetMaxHealth(300)
    self:SetHealth(300)
end

function ENT:CaptureVictim(ent)
    if not self.BaseClass.CaptureVictim(self, ent) then return false end
    self.NextChewDmg = CurTime() + SOAK
    return true
end

--- no teeth working: just the slow soak
function ENT:Chew(victim, now)
    self.NextChewDmg = now + EVERY
    self:EmitSound("ambient/water/drip" .. math.random(1, 4) .. ".wav", 70, math.random(70, 90), 0.8, CHAN_AUTO)
    local dmg = DamageInfo()
    dmg:SetDamage(victim:IsPlayer() and DIGEST or DIGEST * 3)
    dmg:SetDamageType(DMG_ACID)
    dmg:SetAttacker(self)
    dmg:SetInflictor(TBMG_DigestMark and TBMG_DigestMark(self) or self)
    if victim:IsPlayer() then victim:SetArmor(0) end
    victim:TakeDamageInfo(dmg)
end
