AddCSLuaFile()

ENT.Type                  = "anim"
ENT.Base                  = "base_gmodentity"
ENT.PrintName             = "Smart Headcrab"
ENT.Author                = "TbMg's Country Collection"
ENT.Category              = "TbMg's Country Collection"
ENT.Spawnable             = false
ENT.AdminOnly             = false
ENT.AutomaticFrameAdvance = true
ENT.RenderGroup           = RENDERGROUP_OPAQUE

function ENT:SetupDataTables()
    self:NetworkVar("Entity", 0, "HostEntity")
    self:NetworkVar("Int",    0, "BreakProgress")
    self:NetworkVar("Int",    1, "BreakNeeded")
    self:NetworkVar("Float",  0, "ZombieYaw")
end

-- Shared zombie-shamble movement takeover while Smart Headcrab is latched onto a living player's head!
-- The player stays ALIVE and can mash [Attack] / [Use] / [Jump] to break free!
hook.Add("StartCommand", "TBMG_SmartHeadcrabZombieControl", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_HeadcrabControlled", false) then return end
    local crab = ply:GetNWEntity("TBMG_AttachedHeadcrab", NULL)
    if not IsValid(crab) then return end

    local now = CurTime()
    local zYaw = crab:GetZombieYaw() or 0
    local swayYaw = zYaw + math.sin(now * 2.4) * 14
    local swayPitch = 6 + math.sin(now * 3.1) * 8

    -- Force involuntary zombie shambling forward & twitchy camera sway!
    cmd:SetViewAngles(Angle(swayPitch, swayYaw, 0))
    cmd:SetForwardMove(145)
    cmd:SetSideMove(math.sin(now * 3.8) * 55)
    -- Keep IN_ATTACK / IN_USE / IN_JUMP readable on server KeyPress so player can struggle free,
    -- while blocking sprinting or noclip escape!
    cmd:RemoveKey(IN_SPEED)
end)
