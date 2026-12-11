AddCSLuaFile()

ENT.Type             = "anim"
ENT.Base             = "base_anim"
ENT.PrintName        = "Like Like"
ENT.Author           = "TbMg's Country Collection"
ENT.Category         = "TbMg's Country Collection"
ENT.Spawnable        = false
ENT.AdminSpawnable   = false
ENT.AutomaticFrameAdvance = true

function ENT:SetupDataTables()
    self:NetworkVar("Int",    0, "LLState")
    self:NetworkVar("Float",  0, "StateStart")
    self:NetworkVar("Float",  1, "AimYaw")
    self:NetworkVar("Float",  2, "ChewPulseEnd")
    self:NetworkVar("Float",  3, "FlinchEnd")
    self:NetworkVar("Bool",   0, "IsVacuuming")
    self:NetworkVar("Entity", 0, "TrappedVictim")
    self:NetworkVar("Entity", 1, "VacuumTarget")
end

-- Shared Distance-Ramping Vacuum Suction (predicted on BOTH client & server for silky-smooth zero-jitter pull!)
-- Gentle noticeable tug far away (~48-95 u/s) -> ramps quadratically to a VERY strong pull up close (~380-460 u/s)!
local VACUUM_MAX_RANGE = 460
ZLL_ActiveEntities = ZLL_ActiveEntities or {}

hook.Add("SetupMove", "ZeldaLikeLike_VacuumPull", function(ply, mv, cmd)
    if not next(ZLL_ActiveEntities) or not IsValid(ply) or not ply:Alive() then return end
    if IsValid(ply:GetNWEntity("ZLL_TrappedBy", NULL)) then return end
    if ply:GetMoveType() == MOVETYPE_NOCLIP or ply:InVehicle() then return end

    local dt = FrameTime()
    if dt <= 0 or dt > 0.1 then return end

    local plyPos = mv:GetOrigin()
    local mins, maxs = ply:GetHull()
    if ply:Crouching() then mins, maxs = ply:GetHullDuck() end

    for ll, _ in pairs(ZLL_ActiveEntities) do
        if not IsValid(ll) then
            ZLL_ActiveEntities[ll] = nil
        elseif (SERVER or not ll:IsDormant()) and ll:GetIsVacuuming() and ll:GetLLState() ~= 4 then
            local llPos = ll:GetPos()
            local diff  = (llPos + Vector(0, 0, 26)) - (plyPos + Vector(0, 0, 26))
            local dist  = diff:Length()
            if dist > 46 and dist <= VACUUM_MAX_RANGE then
                -- Walls block the vacuum suction
                local los = util.TraceLine({
                    start  = llPos + Vector(0, 0, 48),
                    endpos = plyPos + Vector(0, 0, 40),
                    filter = { ll, ply },
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                if not los.Hit then
                    local horiz = Vector(diff.x, diff.y, 0)
                    local hLen  = horiz:Length()
                    if hLen > 1 then
                        local dir = horiz / hLen
                        -- Quadratic ramp: mild gentle tug at ~420u (48 u/s) -> VERY strong suction below 180u (up to 460 u/s!)
                        local closeness = 1.0 - math.Clamp((dist - 72) / (VACUUM_MAX_RANGE - 72), 0, 1)
                        local curve     = closeness * closeness
                        local pullSpd   = Lerp(curve, 48, 460)

                        if ply:OnGround() then
                            -- Smooth hull-verified ground slide (bypasses static 800 u/s^2 ground friction without wall-clipping!)
                            local step = dir * (pullSpd * dt)
                            local tr = util.TraceHull({
                                start  = plyPos + Vector(0, 0, 4),
                                endpos = plyPos + step + Vector(0, 0, 4),
                                mins   = mins,
                                maxs   = maxs,
                                filter = { ply, ll },
                                mask   = MASK_PLAYERSOLID,
                            })
                            if not tr.StartSolid then
                                local movedPos = tr.HitPos - Vector(0, 0, 4)
                                -- Snap cleanly down onto floor/slope
                                local down = util.TraceHull({
                                    start  = movedPos + Vector(0, 0, 6),
                                    endpos = movedPos - Vector(0, 0, 18),
                                    mins   = mins,
                                    maxs   = maxs,
                                    filter = { ply, ll },
                                    mask   = MASK_PLAYERSOLID,
                                })
                                if down.Hit and not down.StartSolid then
                                    mv:SetOrigin(down.HitPos)
                                else
                                    mv:SetOrigin(movedPos)
                                end
                            end
                            -- Up close, add inward velocity burst too so suction feels relentless
                            if dist <= 170 then
                                local vel = mv:GetVelocity()
                                vel.x = vel.x + dir.x * (380 * dt)
                                vel.y = vel.y + dir.y * (380 * dt)
                                mv:SetVelocity(vel)
                            end
                        else
                            -- Mid-air pull so jumping doesn't escape the vacuum
                            local airAccel = Lerp(curve, 140, 920)
                            local vel = mv:GetVelocity()
                            vel.x = vel.x + dir.x * airAccel * dt
                            vel.y = vel.y + dir.y * airAccel * dt
                            mv:SetVelocity(vel)
                        end
                    end
                end
            end
        end
    end
end)
