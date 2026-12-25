AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self:SetModel("models/props_lab/keypad.mdl")
    self:PhysicsInit(SOLID_BBOX)
    self:SetCollisionBounds(Vector(-4, -8, -10), Vector(6, 8, 10))
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_BBOX)
    self:SetUseType(SIMPLE_USE)
    self:SetNWBool("TBMG_ReaderUnlocked", false)
    self:SetNWFloat("TBMG_ReaderFlashUntil", 0)
    self:SetNWBool("TBMG_ReaderDenied", false)
end

function ENT:SwipeKeycard(ply, forceLock)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    local door = self.LinkedDoor
    if not IsValid(door) then return end

    if door.TBMG_BlownOff then
        self:EmitSound("buttons/button10.wav", 70, 90)
        return
    end

    local now = CurTime()
    if (self.NextSwipe or 0) > now then return end
    self.NextSwipe = now + 0.65

    if forceLock then
        door.TBMG_PlayerLocked = true
        door.TBMG_BankLocked = true
        door:Fire("Close")
        door:Fire("Lock")
        self:SetNWBool("TBMG_ReaderUnlocked", false)
        self:SetNWBool("TBMG_ReaderDenied", false)
        self:SetNWFloat("TBMG_ReaderFlashUntil", now + 1.0)
        self:EmitSound("doors/door_latch1.wav", 78, 94)
        self:EmitSound("buttons/button17.wav", 75, 90)
        if TBMG_NotifyEvent then
            TBMG_NotifyEvent(ply, "[Bank Security] Door LOCKED via Keycard Reader.")
        end
        return
    end

    -- Unlock and swing open cleanly (NO alarm!)
    door.TBMG_PlayerLocked = false
    door.TBMG_BankLocked = false
    door:Fire("Unlock")
    if door:GetClass() == "prop_door_rotating" then
        door:Fire("OpenAwayFrom", "!activator", 0, ply, ply)
    else
        door:Fire("Open", "", 0, ply, ply)
    end
    self:SetNWBool("TBMG_ReaderUnlocked", true)
    self:SetNWBool("TBMG_ReaderDenied", false)
    self:SetNWFloat("TBMG_ReaderFlashUntil", now + 2.5)
    self:EmitSound("buttons/button9.wav", 80, 118)
    door:EmitSound("doors/door_latch3.wav", 78, 108)
    if TBMG_NotifyEvent then
        TBMG_NotifyEvent(ply, "[Bank Security] Access Granted — Bank Door UNLOCKED!")
    end

    -- Sync partner reader (other side of the same door)
    if IsValid(self.PartnerReader) then
        self.PartnerReader:SetNWBool("TBMG_ReaderUnlocked", true)
        self.PartnerReader:SetNWFloat("TBMG_ReaderFlashUntil", now + 2.5)
    end
end

function ENT:Use(activator)
    if not (IsValid(activator) and activator:IsPlayer()) then return end
    local wep = activator:GetActiveWeapon()
    local hasCard = (IsValid(wep) and wep:GetClass() == "weapon_tbmg_keycard")
        or activator:HasWeapon("weapon_tbmg_keycard")

    if hasCard then
        self:SwipeKeycard(activator, false)
    else
        local now = CurTime()
        if (self.NextDeny or 0) > now then return end
        self.NextDeny = now + 0.8
        self:SetNWBool("TBMG_ReaderDenied", true)
        self:SetNWFloat("TBMG_ReaderFlashUntil", now + 1.2)
        self:EmitSound("buttons/button10.wav", 76, 95)
        if TBMG_NotifyEvent then
            TBMG_NotifyEvent(activator, "[Bank Security] ACCESS DENIED — Requires Bank Keycard (or Breaching C4)!")
        else
            activator:PrintMessage(HUD_PRINTCENTER, "LOCKED — Swipe Bank Keycard or use Breaching C4!")
        end
    end
end
