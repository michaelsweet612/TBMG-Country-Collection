--[[===========================================================================
    MCPD Command Terminal — Server Logic (Admin-Restricted)
===========================================================================--]]

AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:SpawnFunction(ply, tr, className)
    if not tr.Hit then return end
    if MCPD_POLICE and MCPD_POLICE.IsTerminalAdmin and not MCPD_POLICE.IsTerminalAdmin(ply) then
        if IsValid(ply) then
            ply:EmitSound("buttons/button10.wav", 70, 92)
            ply:ChatPrint("[MCPD Terminal] ACCESS DENIED — Only Admins can spawn the MCPD Terminal.")
        end
        return nil
    end

    local spawnPos = tr.HitPos + tr.HitNormal * 2
    local ent = ents.Create(className)
    if not IsValid(ent) then return end

    local yaw = IsValid(ply) and (ply:EyeAngles().y + 180) or 0
    ent:SetPos(spawnPos)
    ent:SetAngles(Angle(0, yaw, 0))
    ent:Spawn()
    ent:Activate()
    return ent
end

function ENT:Initialize()
    self:SetModel("models/hunter/blocks/cube075x1x1.mdl")
    self:PhysicsInitBox(Vector(-16, -24, 0), Vector(18, 24, 72))
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetUseType(SIMPLE_USE)
    self:DrawShadow(true)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(240)
        phys:Wake()
    end

    self:SetCivilWarActive(GetGlobalBool("MCPD_CivilWarActive", false))
    self:SetWantedCount(GetGlobalInt("MCPD_CivilWarWantedCount", 0))
    self:SetPoliceCount(GetGlobalInt("MCPD_ActiveCount", 0))
end

function ENT:Use(activator)
    if not IsValid(activator) or not activator:IsPlayer() or not activator:Alive() then return end

    local isAdmin = MCPD_POLICE and MCPD_POLICE.IsTerminalAdmin and MCPD_POLICE.IsTerminalAdmin(activator) or false
    if not isAdmin then
        self:EmitSound("buttons/button10.wav", 72, 92)
        activator:ChatPrint("[MCPD Terminal] ACCESS DENIED — Admin clearance required to operate the MCPD Command Terminal.")
        return
    end

    self:EmitSound("buttons/combine_button1.wav", 68, 108)
    if MCPD_POLICE and MCPD_POLICE.SendTerminalSnapshot then
        MCPD_POLICE.SendTerminalSnapshot(activator, self, true)
    end
end

function ENT:Think()
    self:SetCivilWarActive(GetGlobalBool("MCPD_CivilWarActive", false))
    self:SetWantedCount(GetGlobalInt("MCPD_CivilWarWantedCount", 0))
    self:SetPoliceCount(GetGlobalInt("MCPD_ActiveCount", 0))
    self:NextThink(CurTime() + 0.5)
    return true
end
