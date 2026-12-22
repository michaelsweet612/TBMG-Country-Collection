--[[===========================================================================
    Open carry. It is perfectly legal, so now and then one of the collection's
    civilians pulls out a gun and strolls about casing the area as if the place
    were theirs: walk somewhere, stop, look round, walk on.

    It is all show. They never fire it, the police don't care, and the moment
    anything real happens (they are hurt, shots go off nearby, a monster turns
    up) it goes straight back out of sight and they act like any other civilian.

    Stock HL2 citizens are left alone.
===========================================================================--]]

local CV = CreateConVar("tbmg_civ_open_carry", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED), "Civilians now and then pull out a gun and open carry it around the area. It is legal and they never fire it (1 = on [default], 0 = off).", 0, 1)

TBMG_OPENCARRY = TBMG_OPENCARRY or {}
local T = TBMG_OPENCARRY

local AT_ONCE = 3                                   -- never more than this many strutting about
local TYPES = { regular = true, rich_civilian = true, sketchy_money = true }
local GUNS = { "weapon_pistol", "weapon_pistol", "weapon_pistol", "weapon_smg1", "weapon_smg1", "weapon_shotgun" }
local NO_ORDERS = 1048576                           -- an armed citizen can't be recruited with "use"

local carriers = {}                                 -- npc -> what they are up to
T.Carriers = carriers

local function Count()
    local n = 0
    for npc in pairs(carriers) do
        if IsValid(npc) then n = n + 1 end
    end
    return n
end

--- anything that makes showing off a bad idea (or somebody else's business)
local function Busy(npc)
    if npc.MCPD_CivAssistBusy or npc.TBMG_RunningToReportBody or npc.TBMG_Cuffed then return true end
    if npc:GetNWBool("TBMG_Cuffed", false) or (TBMG_SYNC and TBMG_SYNC.HasFlag(npc, TBMG_SYNC.F_BRICK_PHONE)) then return true end
    if npc:GetNWInt("MCPD_WantedStars", 0) > 0 or npc:IsOnFire() then return true end
    if MCPD_POLICE and MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive() then return true end
    local enemy = npc:GetEnemy()
    return IsValid(enemy) and enemy:Health() > 0
end

local function Eligible(npc)
    return IsValid(npc) and npc:Health() > 0 and npc.IsTBMGCivilian and TYPES[npc.TBMGCivType]
        and not carriers[npc] and not IsValid(npc:GetActiveWeapon()) and not Busy(npc)
end

function T.Draw(npc, gun)
    local now = CurTime()
    gun = gun or GUNS[math.random(1, #GUNS)]
    local caps = npc:CapabilitiesGet()
    npc:Give(gun)
    npc:SelectWeapon(gun)
    npc:CapabilitiesRemove(bit.bor(CAP_WEAPON_RANGE_ATTACK1, CAP_WEAPON_RANGE_ATTACK2))        -- for show only
    local flags = npc:GetSpawnFlags()
    npc:SetKeyValue("spawnflags", tostring(bit.bor(flags, NO_ORDERS)))
    npc:SetNPCState(NPC_STATE_IDLE)                                                             -- gun carried low and easy
    npc:EmitSound("weapons/smg1/switch_single.wav", 70, math.random(92, 108))
    npc.TBMG_OpenCarry = true
    npc:SetNWBool("TBMG_OpenCarry", true)
    carriers[npc] = { gun = gun, caps = caps, flags = flags, home = npc:GetPos(), untilTime = now + math.Rand(30, 70), looks = 0, nextAct = now + 1.2 }
end

function T.Holster(npc)
    local c = carriers[npc]
    carriers[npc] = nil
    if not (c and IsValid(npc)) then return end
    npc.TBMG_OpenCarry = nil
    npc:SetNWBool("TBMG_OpenCarry", false)
    local wep = npc:GetActiveWeapon()
    -- only take back our own gun, and not from someone who has since become a real gunman
    local war = MCPD_POLICE and MCPD_POLICE.IsCivilWarActive and MCPD_POLICE.IsCivilWarActive()
    if IsValid(wep) and wep:GetClass() == c.gun and not war and npc:GetNWInt("MCPD_WantedStars", 0) <= 0 then
        wep:Remove()
    end
    local had = bit.band(c.caps, bit.bor(CAP_WEAPON_RANGE_ATTACK1, CAP_WEAPON_RANGE_ATTACK2))
    if had ~= 0 then npc:CapabilitiesAdd(had) end
    npc:SetKeyValue("spawnflags", tostring(c.flags))
    npc.TBMG_NextCarry = CurTime() + math.Rand(60, 150)
end

--- somewhere nearby worth a look, as far as they can actually walk in a straight line
local function Spot(npc, home)
    local ang = math.Rand(0, math.pi * 2)
    local far = math.Rand(140, 420)
    local want = home + Vector(math.cos(ang) * far, math.sin(ang) * far, 0)
    local from = npc:GetPos() + Vector(0, 0, 24)
    local tr = util.TraceHull({ start = from, endpos = Vector(want.x, want.y, from.z), mins = Vector(-14, -14, 0), maxs = Vector(14, 14, 40), filter = npc, mask = MASK_SOLID_BRUSHONLY })
    local at = tr.HitPos
    return Vector(at.x, at.y, npc:GetPos().z)
end

--- walk, stop, look left, look right, walk on
local function Strut(npc, c, now)
    if c.going then
        local there = npc:GetPos():DistToSqr(c.going) < 46 * 46
        if there or now > c.giveUp or (now > c.started + 1.5 and npc:GetVelocity():Length2D() < 5) then
            c.going, c.looks, c.nextAct = nil, math.random(2, 4), now + 0.4
            npc:StopMoving()
            npc:ClearSchedule()
            c.base = npc:GetAngles().y
        end
        return
    end
    if c.looks > 0 then
        if c.yaw then npc:SetIdealYawAndUpdate(c.yaw, 8) end
        if now >= c.nextAct then
            c.looks = c.looks - 1
            c.side = -(c.side or 1)
            c.yaw = (c.base or npc:GetAngles().y) + c.side * math.Rand(45, 130)
            c.nextAct = now + math.Rand(1.0, 1.9)
        end
        return
    end
    if now >= c.nextAct then
        c.going, c.yaw = Spot(npc, c.home), nil
        c.started, c.giveUp, c.nextAct = now, now + 9, now + 9
        npc:SetLastPosition(c.going)
        npc:SetSchedule(SCHED_FORCED_GO)                 -- a walk, never a run
    end
end

local nextStrut, nextRoll = 0, 0
hook.Add("Think", "TBMG_OpenCarry", function()
    if TBMG_BG and not TBMG_BG.On("open_carry") then return end
    if TBMG_IsAIDisabled and TBMG_IsAIDisabled() then return end
    local now = CurTime()
    if now >= nextStrut then
        nextStrut = now + 0.1
        for npc, c in pairs(carriers) do
            if not IsValid(npc) or npc:Health() <= 0 then
                carriers[npc] = nil
            elseif not CV:GetBool() or now >= c.untilTime or Busy(npc) then
                T.Holster(npc)
            else
                Strut(npc, c, now)
            end
        end
    end
    if now >= nextRoll and CV:GetBool() then
        nextRoll = now + 3
        for _, npc in ipairs(ents.FindByClass("npc_citizen")) do
            if Count() >= AT_ONCE then break end
            if Eligible(npc) then
                if not npc.TBMG_NextCarry then
                    npc.TBMG_NextCarry = now + math.Rand(10, 60)
                elseif now >= npc.TBMG_NextCarry then
                    npc.TBMG_NextCarry = now + math.Rand(25, 70)
                    if math.random() < 0.35 then T.Draw(npc) end
                end
            end
        end
    end
end)

hook.Add("EntityTakeDamage", "TBMG_OpenCarry_Hurt", function(target)
    if carriers[target] then T.Holster(target) end
end)

-- all that swagger is gone at the first real shot
hook.Add("EntityFireBullets", "TBMG_OpenCarry_Shots", function(shooter)
    if not IsValid(shooter) or not next(carriers) then return end
    local at = shooter:GetPos()
    for npc in pairs(carriers) do
        if IsValid(npc) and npc:GetPos():DistToSqr(at) < 900 * 900 then T.Holster(npc) end
    end
end)
