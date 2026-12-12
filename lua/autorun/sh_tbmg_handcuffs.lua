--[[===========================================================================
    Handcuffs — the rules that both the server and the on-screen prompt go by.
    The weapon is `weapon_tbmg_handcuffs`; what it does is in
    lua/autorun/server/sv_tbmg_handcuffs.lua.
===========================================================================--]]

AddCSLuaFile()

TBMG_CUFFS = TBMG_CUFFS or {}
TBMG_CUFFS.Range = 100

function TBMG_CUFFS.IsPerson(ent)
    if not IsValid(ent) then return false end
    if ent:IsPlayer() then return ent:Alive() end
    if not ent:IsNPC() or ent:GetNWBool("MCPD_IsPrisonGuard", false) then return false end
    return ent:LookupBone("ValveBiped.Bip01_R_Forearm") ~= nil      -- it needs wrists
end

--- Whoever this player is looking at, close enough to touch
function TBMG_CUFFS.LookTarget(ply)
    local eye = ply:GetShootPos()
    local tr = util.TraceHull({
        start = eye,
        endpos = eye + ply:GetAimVector() * 110,
        mins = Vector(-6, -6, -6),
        maxs = Vector(6, 6, 6),
        filter = ply,
        mask = MASK_SHOT_HULL,
    })
    local ent = tr.Entity
    if TBMG_CUFFS.IsPerson(ent) and ent:GetPos():Distance(ply:GetPos()) <= TBMG_CUFFS.Range then return ent end
    return NULL
end

function TBMG_CUFFS.IsBehind(ply, ent)
    local yaw = ent:IsPlayer() and ent:EyeAngles().y or ent:GetAngles().y
    local toMe = ply:GetPos() - ent:GetPos()
    toMe.z = 0
    toMe:Normalize()
    return Angle(0, yaw, 0):Forward():Dot(toMe) < -0.35
end

--- Where somebody being walked along stands: just ahead of the officer, and never inside a wall
function TBMG_CUFFS.EscortSpot(officer, held)
    local lift = Vector(0, 0, 18)
    local from = officer:GetPos() + lift
    local dir = Angle(0, officer:EyeAngles().y, 0):Forward()
    local tr = util.TraceHull({
        start = from,
        endpos = from + dir * 44,
        mins = Vector(-16, -16, 0),
        maxs = Vector(16, 16, 54),
        filter = { officer, held },
        mask = MASK_PLAYERSOLID,
    })
    local down = util.TraceLine({
        start = tr.HitPos,
        endpos = tr.HitPos - Vector(0, 0, 60),
        filter = { officer, held },
        mask = MASK_PLAYERSOLID,
    })
    if down.Hit and not down.StartSolid then return down.HitPos end
    return tr.HitPos - lift
end

-- A player being walked along goes where the officer takes them
hook.Add("SetupMove", "TBMG_Cuffs_Walked", function(ply, mv)
    local holder = ply:GetNWEntity("TBMG_CuffHolder")
    if not IsValid(holder) or not ply:GetNWBool("TBMG_Cuffed", false) then return end
    mv:SetOrigin(TBMG_CUFFS.EscortSpot(holder, ply))
    mv:SetVelocity(Vector(0, 0, 0))
    mv:SetForwardSpeed(0)
    mv:SetSideSpeed(0)
    mv:SetUpSpeed(0)
end)
