--[[===========================================================================
    TBMG big explosion (server)
    ---------------------------------------------------------------------------
    A blast that throws everything nearby, the same way the semi trucks throw
    what they run into: people and NPCs are launched (and killed close in),
    cars and loose props go flying. Solid map walls give cover.

        TBMG_BLAST.Explode(position, attacker, inflictor, { [ignoredEnt] = true })
===========================================================================--]]

if not SERVER then return end

TBMG_BLAST = TBMG_BLAST or {}
util.AddNetworkString("TBMG_BigBlast")

local RADIUS = 1400     -- everything inside gets thrown
local LETHAL = 560      -- people and NPCs inside this are killed

local function WallBetween(a, b)
    local tr = util.TraceLine({ start = a, endpos = b, mask = MASK_SOLID_BRUSHONLY,
        filter = function(e) return string.sub(e:GetClass(), 1, 5) == "func_" end })
    return tr.Hit and tr.Fraction < 0.94
end

local function Hurt(ent, amount, attacker, inflictor, at, force)
    local dmg = DamageInfo()
    dmg:SetDamage(amount)
    dmg:SetDamageType(DMG_BLAST)
    dmg:SetAttacker(IsValid(attacker) and attacker or game.GetWorld())
    dmg:SetInflictor(IsValid(inflictor) and inflictor or game.GetWorld())
    dmg:SetDamagePosition(at)
    dmg:SetDamageForce(force)
    ent:TakeDamageInfo(dmg)
end

local function Throw(ent, center, attacker, inflictor)
    local at   = ent:WorldSpaceCenter()
    local dist = ent:NearestPoint(center):Distance(center)
    local near = 1 - math.Clamp(dist / RADIUS, 0, 1)           -- 1 = right next to it
    if WallBetween(center, at) then return end

    local dir = at - center
    dir:Normalize()
    dir.z = math.max(dir.z, 0) + 0.55
    dir:Normalize()
    local speed = Lerp(near, 450, 1600)
    local close = dist < LETHAL

    if ent:IsPlayer() then
        if not ent:Alive() then return end
        if ent:InVehicle() then
            if not close then return end                        -- their car takes the ride
            ent:ExitVehicle()
        end
        ent:SetGroundEntity(NULL)
        ent:SetVelocity(dir * speed)
        Hurt(ent, close and 1000 or (80 * near), attacker, inflictor, at, dir * 65000)
    elseif ent:IsNPC() or ent:IsNextBot() then
        if ent:Health() <= 0 then return end
        ent:SetGroundEntity(NULL)
        ent:SetVelocity(dir * speed)
        Hurt(ent, close and 9999 or (130 * near), attacker, inflictor, at, dir * 58000)
    else
        -- Damage first (cars bail out and break), then throw whatever is left
        Hurt(ent, 420 * near, attacker, inflictor, at, dir * 30000)
        if not IsValid(ent) then return end
        local cls = ent:GetClass()
        if string.sub(cls, 1, 9) == "ent_tbmg_" or string.sub(cls, 1, 9) == "ent_mcpd_" then
            ent.TBMG_ThrownUntil = CurTime() + 2.2     -- let the addon's cars fly before they drive again
            ent:NextThink(CurTime() + 1.2)
        end
        for i = 0, ent:GetPhysicsObjectCount() - 1 do           -- ragdolls have one per limb
            local phys = ent:GetPhysicsObjectNum(i)
            if IsValid(phys) and phys:IsMotionEnabled() then
                phys:Wake()
                phys:SetVelocity(dir * speed)
                phys:AddAngleVelocity(VectorRand() * 380)
            end
        end
    end
end

function TBMG_BLAST.Explode(center, attacker, inflictor, ignore)
    ignore = ignore or {}
    for _, ent in ipairs(ents.FindInSphere(center, RADIUS)) do
        if IsValid(ent) and not ignore[ent] and not ent:IsWorld() and not IsValid(ent:GetParent()) and not ent:IsWeapon() then
            Throw(ent, center, attacker, inflictor)
        elseif IsValid(ent) and not ignore[ent] and ent:IsWeapon() and not IsValid(ent:GetOwner()) then
            Throw(ent, center, attacker, inflictor)
        end
    end

    for i = 1, 7 do
        local offset = i == 1 and vector_origin or Vector(math.Rand(-190, 190), math.Rand(-190, 190), math.Rand(0, 170))
        local ed = EffectData()
        ed:SetOrigin(center + offset)
        ed:SetScale(3)
        ed:SetMagnitude(8)
        util.Effect(i <= 3 and "HelicopterMegaBomb" or "Explosion", ed, true, true)
    end
    util.ScreenShake(center, 40, 90, 3.5, 4500)
    sound.Play("ambient/explosions/explode_4.wav", center, 140, 80, 1)
    sound.Play("ambient/explosions/explode_8.wav", center, 130, 70, 1)
    util.Decal("Scorch", center + Vector(0, 0, 8), center - Vector(0, 0, 260))

    net.Start("TBMG_BigBlast")
        net.WriteVector(center)
    net.Broadcast()
end
