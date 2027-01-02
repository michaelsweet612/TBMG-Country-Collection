--[[===========================================================================
    Echidna Wars DX 3D Roster — Shared Bone Rig Solver, Debuffs, Traps, & HUD
    ---------------------------------------------------------------------------
    Powers ALL 20 Echidna Wars DX enemies:
      Bosses:
        • Highland Worm  (`ent_tbmg_highland_worm`)  — Stage 1 Boss (Colossal!)
        • Queen Bee      (`ent_tbmg_queen_bee`)      — Stage 2 Boss
        • Ouroboros      (`ent_tbmg_ouroboros`)      — Final Boss (Colossal!)
      Full Roster (17 Enemies):
        • Delta, Lambda, Worm, Honey Worm
        • Honey Bee, Killer Bee (Spear Guard), Harpy, Queen Harpy
        • Lamia, Lamia Mage, Arachne
        • Lizardman, Lizardman General
        • Salamander, Cybele, Dryad, Undine
===========================================================================--]]

if SERVER then AddCSLuaFile() end

TBMG_ECHIDNA = TBMG_ECHIDNA or {}

-- Complete lookup set of all 20 Echidna Wars DX enemy classes so allies never attack each other
TBMG_ECHIDNA.ALL_CLASSES = {
    ent_tbmg_highland_worm     = true,
    ent_tbmg_queen_bee         = true,
    ent_tbmg_ouroboros         = true,
    ent_tbmg_killer_bee        = true,
    ent_tbmg_delta             = true,
    ent_tbmg_lambda            = true,
    ent_tbmg_worm              = true,
    ent_tbmg_honey_worm        = true,
    ent_tbmg_honey_bee         = true,
    ent_tbmg_harpy             = true,
    ent_tbmg_queen_harpy       = true,
    ent_tbmg_lamia             = true,
    ent_tbmg_lamia_mage        = true,
    ent_tbmg_arachne           = true,
    ent_tbmg_lizardman         = true,
    ent_tbmg_lizardman_general = true,
    ent_tbmg_salamander        = true,
    ent_tbmg_cybele            = true,
    ent_tbmg_dryad             = true,
    ent_tbmg_undine            = true,
}

-- ============================================================================
-- SHARED TRAPPED / RESTRAINED PLAYER MOVEMENT LOCK, DEBUFFS & CLEANUP SAFETY
-- ============================================================================

hook.Add("StartCommand", "TBMG_EchidnaTrappedLockCmd", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply:GetNWBool("TBMG_EchidnaTrapped", false) then return end
    cmd:ClearMovement()
    cmd:RemoveKey(IN_DUCK)
    cmd:RemoveKey(IN_SPEED)
end)

-- Safe non-destructive slow/snare debuff hook (Slimy, Honey, Web/Arcane Snare)
-- Never mutates permanent WalkSpeed/RunSpeed or gravity, so players NEVER get permanently altered.
hook.Add("SetupMove", "TBMG_EchidnaDebuffSlow", function(ply, mv, cmd)
    if not IsValid(ply) or not ply:Alive() then return end
    if ply:GetNWBool("TBMG_EchidnaTrapped", false) then return end
    local now = CurTime()
    local slimy = (ply:GetNWFloat("TBMG_EchidnaSlimyUntil", 0) > now)
    local honey = (ply:GetNWFloat("TBMG_EchidnaHoneyUntil", 0) > now)
    local snare = (ply:GetNWFloat("TBMG_EchidnaSnareUntil", 0) > now)
    if not slimy and not honey and not snare then return end

    local mult = 1.0
    if slimy then mult = math.min(mult, 0.52) end
    if honey then mult = math.min(mult, 0.62) end
    if snare then mult = math.min(mult, 0.24) end
    local maxSpd = mv:GetMaxSpeed() * mult
    mv:SetMaxSpeed(maxSpd)
    mv:SetMaxClientSpeed(maxSpd)
end)

if SERVER then
    function TBMG_ECHIDNA.ApplySlimyDebuff(ply, duration)
        if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
        local untilT = CurTime() + (duration or 4.5)
        if untilT > ply:GetNWFloat("TBMG_EchidnaSlimyUntil", 0) then
            ply:SetNWFloat("TBMG_EchidnaSlimyUntil", untilT)
        end
    end

    function TBMG_ECHIDNA.ApplyHoneyDebuff(ply, duration)
        if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
        local untilT = CurTime() + (duration or 3.0)
        if untilT > ply:GetNWFloat("TBMG_EchidnaHoneyUntil", 0) then
            ply:SetNWFloat("TBMG_EchidnaHoneyUntil", untilT)
        end
    end

    -- Web Shot (Arachne) / Grab Spell (Lamia Mage) snare + reel tether
    function TBMG_ECHIDNA.ApplySnareDebuff(ply, owner, duration, label)
        if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
        local untilT = CurTime() + (duration or 2.2)
        if untilT > ply:GetNWFloat("TBMG_EchidnaSnareUntil", 0) then
            ply:SetNWFloat("TBMG_EchidnaSnareUntil", untilT)
        end
        ply:SetNWEntity("TBMG_EchidnaSnareOwner", IsValid(owner) and owner or NULL)
        ply:SetNWString("TBMG_EchidnaSnareLabel", label or "SNARED!")
    end

    -- Authentic Cybele Poison DoT: drains down to 1 HP cleanly (Cybele is the ONLY enemy with Poison!)
    function TBMG_ECHIDNA.ApplyPoisonDebuff(ply, attacker, duration)
        if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
        local untilT = CurTime() + (duration or 7.0)
        if untilT > ply:GetNWFloat("TBMG_EchidnaPoisonUntil", 0) then
            ply:SetNWFloat("TBMG_EchidnaPoisonUntil", untilT)
        end
        ply._tbmgEchidnaPoisonAttacker = IsValid(attacker) and attacker or nil
        ply._tbmgEchidnaNextPoisonTick = math.min(ply._tbmgEchidnaNextPoisonTick or (CurTime() + 0.85), CurTime() + 0.85)
    end

    -- Tick Cybele Poison DoT (drains HP to minimum 1 HP!) + Web/Arcane Snare Reel pull
    timer.Create("TBMG_EchidnaDebuffTicker", 0.15, 0, function()
        local now = CurTime()
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive() then
                -- Poison DoT tick (min 1 HP, authentic to Echidna Wars DX Cybele!)
                if ply:GetNWFloat("TBMG_EchidnaPoisonUntil", 0) > now then
                    if now >= (ply._tbmgEchidnaNextPoisonTick or 0) then
                        ply._tbmgEchidnaNextPoisonTick = now + 0.85
                        local hp = ply:Health()
                        if hp > 1 then
                            local dmgAmt = math.min(3, hp - 1)
                            local dmg = DamageInfo()
                            dmg:SetDamage(dmgAmt)
                            dmg:SetDamageType(DMG_POISON)
                            local atk = IsValid(ply._tbmgEchidnaPoisonAttacker) and ply._tbmgEchidnaPoisonAttacker or game.GetWorld()
                            dmg:SetAttacker(atk)
                            dmg:SetInflictor(atk)
                            ply:TakeDamageInfo(dmg)
                            ply:EmitSound("player/pl_pain5.wav", 52, 130, 0.35)
                        end
                    end
                end

                -- Gentle horizontal reel pull while snared by Arachne web or Lamia Mage grab spell
                if ply:GetNWFloat("TBMG_EchidnaSnareUntil", 0) > now and not ply:GetNWBool("TBMG_EchidnaTrapped", false) then
                    local owner = ply:GetNWEntity("TBMG_EchidnaSnareOwner", NULL)
                    if IsValid(owner) and not owner.IsDead then
                        local toO = owner:GetPos() - ply:GetPos()
                        toO.z = 0
                        local dist = toO:Length()
                        if dist > 68 and dist < 900 then
                            ply:SetVelocity(toO:GetNormalized() * 145)
                        end
                    else
                        ply:SetNWFloat("TBMG_EchidnaSnareUntil", 0)
                        ply:SetNWEntity("TBMG_EchidnaSnareOwner", NULL)
                    end
                end
            end
        end
    end)

    function TBMG_ECHIDNA.ClearPlayerTrap(ply)
        if not IsValid(ply) then return end
        ply:SetNWBool("TBMG_EchidnaTrapped", false)
        ply:SetNWEntity("TBMG_EchidnaCaptor", NULL)
        ply:SetNWString("TBMG_EchidnaTrapLabel", "")
        ply:SetNoDraw(false)
        ply:DrawViewModel(true)
        ply:SetMoveType(MOVETYPE_WALK)
    end

    local function EmergencyCleanupTrap(ply)
        if not IsValid(ply) then return end
        ply:SetNWFloat("TBMG_EchidnaSlimyUntil", 0)
        ply:SetNWFloat("TBMG_EchidnaHoneyUntil", 0)
        ply:SetNWFloat("TBMG_EchidnaSnareUntil", 0)
        ply:SetNWEntity("TBMG_EchidnaSnareOwner", NULL)
        ply:SetNWString("TBMG_EchidnaSnareLabel", "")
        ply:SetNWFloat("TBMG_EchidnaPoisonUntil", 0)
        ply._tbmgEchidnaPoisonAttacker = nil
        if ply:GetNWBool("TBMG_EchidnaTrapped", false) then
            local cap = ply:GetNWEntity("TBMG_EchidnaCaptor", NULL)
            if IsValid(cap) and cap.ReleaseTrappedVictim then
                cap:ReleaseTrappedVictim(false, true)
            else
                TBMG_ECHIDNA.ClearPlayerTrap(ply)
            end
        end
    end

    hook.Add("PlayerDeath",        "TBMG_EchidnaTrapDeath",       EmergencyCleanupTrap)
    hook.Add("PlayerSilentDeath",  "TBMG_EchidnaTrapSilentDeath", EmergencyCleanupTrap)
    hook.Add("PlayerSpawn",        "TBMG_EchidnaTrapSpawn",       EmergencyCleanupTrap)
    hook.Add("PlayerDisconnected", "TBMG_EchidnaTrapDisconnect",  EmergencyCleanupTrap)

    -- Route struggle clicks (LMB / RMB / SPACE / E) to the active Echidna captor
    hook.Add("KeyPress", "TBMG_EchidnaTrapStruggle", function(ply, key)
        if not IsValid(ply) or not ply:Alive() then return end
        if not ply:GetNWBool("TBMG_EchidnaTrapped", false) then return end
        if key ~= IN_ATTACK and key ~= IN_ATTACK2 and key ~= IN_JUMP and key ~= IN_USE then return end
        local cap = ply:GetNWEntity("TBMG_EchidnaCaptor", NULL)
        if IsValid(cap) and cap.OnVictimStruggle then
            cap:OnVictimStruggle(ply, key)
        end
    end)

    -- Shared helper: can this Echidna enemy grab/restrain a target?
    function TBMG_ECHIDNA.CanGrabEntity(ent)
        if not IsValid(ent) then return false end
        if ent:IsPlayer() then
            if not ent:Alive() then return false end
            if ent:InVehicle() then return false end
            if ent:GetMoveType() == MOVETYPE_NOCLIP then return false end
            if ent:GetNWBool("TBMG_EchidnaTrapped", false) then return false end
            if ent:GetNWBool("TBMG_FrogTrapped", false) then return false end
            if ent:GetNWBool("BG_Swallowed", false) then return false end
            if ent:GetNWBool("TBMG_VenusTrapped", false) then return false end
            if ent:GetNWBool("TBMG_BigFurryTrapped", false) then return false end
            if ent:GetNWBool("TBMG_FurryGrabbed", false) then return false end
            if ent:GetNWBool("TBMG_DekuTrapped", false) then return false end
            if ent:GetNWBool("TBMG_FireBabaTrapped", false) then return false end
            if ent:GetNWBool("TBMG_GobblerGrabbed", false) then return false end
            if ent:GetNWBool("TBMG_InDragon", false) then return false end
            if (ent._tbmgEchidnaEscapeImmunity or 0) > CurTime() then return false end
            return true
        end
        if ent:IsNPC() or ent:IsNextBot() then
            if ent:Health() <= 0 then return false end
            if ent._tbmgEchidnaCaptured then return false end
            if TBMG_ECHIDNA.ALL_CLASSES[ent:GetClass()] then return false end
            return true
        end
        return false
    end

    -- Shared helper: check if global eating/capture is enabled
    function TBMG_ECHIDNA.IsEatingAllowed()
        local cv = GetConVar("tbmg_global_eating")
        return cv and cv:GetBool() or false
    end

    -- Shared helper: spawn a glowing green +15 HP orb pickup (wiki-accurate Delta death drop!)
    function TBMG_ECHIDNA.SpawnHealthOrb(pos)
        local orb = ents.Create("ent_tbmg_echidna_proj")
        if not IsValid(orb) then return nil end
        orb:SetPos(pos + Vector(0, 0, 18))
        orb:SetProjKind(10)
        orb:Spawn()
        return orb
    end

    -- Shared helper: launch any Echidna Wars DX projectile cleanly
    function TBMG_ECHIDNA.FireProjectile(owner, kind, startPos, velocity, opts)
        local p = ents.Create("ent_tbmg_echidna_proj")
        if not IsValid(p) then return nil end
        p:SetPos(startPos)
        p:SetAngles(velocity:Angle())
        p:SetProjKind(kind)
        p:SetProjOwner(IsValid(owner) and owner or NULL)
        p.InitVel = velocity
        p.ProjOpts = opts or {}
        p:Spawn()
        return p
    end

    -- Shared target acquisition for ALL 20 Echidna Wars DX enemies
    function TBMG_ECHIDNA.FindNearestTarget(selfEnt, maxRange, includeNPCs)
        local myPos = selfEnt:GetPos()
        local best, bestDist = nil, maxRange or 2200
        local aiIgnore = GetConVar("ai_ignoreplayers")
        local ignorePlys = aiIgnore and aiIgnore:GetBool()

        if not ignorePlys then
            for _, ply in ipairs(player.GetAll()) do
                if IsValid(ply) and ply:Alive() and ply:GetMoveType() ~= MOVETYPE_NOCLIP
                    and not ply:GetNWBool("TBMG_EchidnaTrapped", false)
                    and not ply:GetNWBool("TBMG_FrogTrapped", false)
                    and not ply:GetNWBool("BG_Swallowed", false)
                    and not ply:GetNWBool("TBMG_VenusTrapped", false)
                    and not ply:GetNWBool("TBMG_BigFurryTrapped", false)
                    and not ply:GetNWBool("TBMG_FurryGrabbed", false)
                    and not ply:GetNWBool("TBMG_DekuTrapped", false)
                    and not ply:GetNWBool("TBMG_FireBabaTrapped", false)
                    and not ply:GetNWBool("TBMG_GobblerGrabbed", false)
                    and not ply:GetNWBool("TBMG_InDragon", false)
                then
                    local d = myPos:Distance(ply:GetPos())
                    if d < bestDist then
                        bestDist = d
                        best = ply
                    end
                end
            end
        end

        if includeNPCs then
            for _, ent in ipairs(ents.FindInSphere(myPos, math.min(bestDist, 1400))) do
                if IsValid(ent) and ent ~= selfEnt and (ent:IsNPC() or ent:IsNextBot()) then
                    local cls = ent:GetClass()
                    if not TBMG_ECHIDNA.ALL_CLASSES[cls] and ent:Health() > 0 then
                        local d = myPos:Distance(ent:GetPos())
                        if d < bestDist then
                            bestDist = d
                            best = ent
                        end
                    end
                end
            end
        end

        return best, bestDist
    end

    -- Shared helper for clean floor snapping
    function TBMG_ECHIDNA.GetGroundZ(selfEnt, pos, upPad, downPad)
        local tr = util.TraceLine({
            start  = pos + Vector(0, 0, upPad or 120),
            endpos = pos - Vector(0, 0, downPad or 480),
            filter = selfEnt,
            mask   = MASK_SOLID_BRUSHONLY,
        })
        return tr.Hit and tr.HitPos.z or pos.z, tr.Hit
    end

    -- Shared helper: standard mob player-capture start & release (zero stuck players, obeys all rules!)
    function TBMG_ECHIDNA.BeginMobTrap(mob, ply, label, struggleNeeded, holdOffset)
        if not IsValid(mob) or not IsValid(ply) or not ply:IsPlayer() then return false end
        if not TBMG_ECHIDNA.CanGrabEntity(ply) or not TBMG_ECHIDNA.IsEatingAllowed() then return false end
        mob:SetTrappedVictim(ply)
        mob:SetStruggleCount(0)
        mob:SetStruggleNeeded(struggleNeeded or 7)
        ply:SetNWBool("TBMG_EchidnaTrapped", true)
        ply:SetNWEntity("TBMG_EchidnaCaptor", mob)
        ply:SetNWString("TBMG_EchidnaTrapLabel", label or "CAPTURED!")
        ply:SetNoDraw(true)
        ply:DrawViewModel(false)
        ply:SetMoveType(MOVETYPE_NONE)
        local off = holdOffset or Vector(24, 0, 34)
        ply:SetPos(mob:GetPos() + mob:GetForward() * off.x + mob:GetRight() * off.y + Vector(0, 0, off.z))
        return true
    end

    function TBMG_ECHIDNA.ReleaseMobTrap(mob, escaped, opts)
        if not IsValid(mob) then return end
        local vic = mob.GetTrappedVictim and mob:GetTrappedVictim() or NULL
        if mob.SetTrappedVictim then mob:SetTrappedVictim(NULL) end
        if IsValid(vic) and vic:IsPlayer() then
            TBMG_ECHIDNA.ClearPlayerTrap(vic)
            if vic:Alive() then
                local pushFwd = (opts and opts.pushFwd) or 260
                local pushUp  = (opts and opts.pushUp) or 190
                local ejectDist = (opts and opts.ejectDist) or 78
                local ejectPos = mob:GetPos() + mob:GetForward() * ejectDist + Vector(0, 0, 22)
                local tr = util.TraceHull({
                    start  = mob:GetPos() + Vector(0, 0, 44),
                    endpos = ejectPos,
                    mins   = Vector(-16, -16, 0),
                    maxs   = Vector(16, 16, 72),
                    filter = { mob, vic },
                    mask   = MASK_SOLID_BRUSHONLY,
                })
                vic:SetPos(tr.HitPos)
                vic:SetVelocity(mob:GetForward() * pushFwd + Vector(0, 0, pushUp))
                vic._tbmgEchidnaEscapeImmunity = CurTime() + ((opts and opts.immunity) or 2.8)
                if opts and opts.slimyOnEscape then
                    TBMG_ECHIDNA.ApplySlimyDebuff(vic, opts.slimyOnEscape)
                end
                if opts and opts.honeyOnEscape then
                    TBMG_ECHIDNA.ApplyHoneyDebuff(vic, opts.honeyOnEscape)
                end
            end
        end
    end
end

-- ============================================================================
-- CLIENT: SHARED BONE SOLVER, TRAPPED CAMERA/AVATAR SAFETY, & BOSS/DEBUFF HUD
-- ============================================================================

if CLIENT then
    local sin, cos, rad = math.sin, math.cos, math.rad

    local function Identity() return { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0 } end

    local function Mul(a, b)
        local c = {}
        for i = 0, 2 do
            local r = i * 4
            local a1, a2, a3, a4 = a[r + 1], a[r + 2], a[r + 3], a[r + 4]
            c[r + 1] = a1 * b[1] + a2 * b[5] + a3 * b[9]
            c[r + 2] = a1 * b[2] + a2 * b[6] + a3 * b[10]
            c[r + 3] = a1 * b[3] + a2 * b[7] + a3 * b[11]
            c[r + 4] = a1 * b[4] + a2 * b[8] + a3 * b[12] + a4
        end
        return c
    end

    local function Apply(m, x, y, z)
        return m[1] * x + m[2] * y + m[3] * z + m[4],
               m[5] * x + m[6] * y + m[7] * z + m[8],
               m[9] * x + m[10] * y + m[11] * z + m[12]
    end

    local function Turn(p, y, r)
        local cp, sp = cos(rad(p)), sin(rad(p))
        local cy, sy = cos(rad(y)), sin(rad(y))
        local cr, sr = cos(rad(r)), sin(rad(r))
        return {
            cy * cp, cy * sp * sr - sy * cr, cy * sp * cr + sy * sr, 0,
            sy * cp, sy * sp * sr + cy * cr, sy * sp * cr - cy * sr, 0,
            -sp,     cp * sr,                cp * cr,                0,
        }
    end

    local function About(m, jx, jy, jz, mx, my, mz, sx, sy, sz)
        local o = {
            m[1] * sx, m[2] * sy, m[3] * sz, 0,
            m[5] * sx, m[6] * sy, m[7] * sz, 0,
            m[9] * sx, m[10] * sy, m[11] * sz, 0,
        }
        local x, y, z = Apply(o, jx, jy, jz)
        o[4], o[8], o[12] = jx + mx - x, jy + my - y, jz + mz - z
        return o
    end

    local JointCaches = {}
    local function GetJointInfo(bonesTbl)
        if not bonesTbl then return nil end
        local cache = JointCaches[bonesTbl]
        if cache then return cache end
        cache = { order = bonesTbl, at = {}, parent = {} }
        for _, b in ipairs(bonesTbl) do
            cache.at[b[1]] = { b[3], b[4], b[5] }
            cache.parent[b[1]] = (b[2] ~= "") and b[2] or nil
        end
        JointCaches[bonesTbl] = cache
        return cache
    end

    function TBMG_ECHIDNA.SolveBones(bonesTbl, turns)
        local J = GetJointInfo(bonesTbl)
        if not J then return nil end
        local world = {}
        local function Bone(name)
            if world[name] then return world[name] end
            local parent = J.parent[name]
            local above = parent and Bone(parent) or Identity()
            local t = turns[name]
            local m = above
            if t then
                local j, mv, sc = J.at[name], t.move, t.scale
                local loc = About(
                    Turn(t[1] or 0, t[2] or 0, t[3] or 0),
                    j[1], j[2], j[3],
                    mv and mv[1] or 0, mv and mv[2] or 0, mv and mv[3] or 0,
                    sc and sc[1] or 1, sc and sc[2] or 1, sc and sc[3] or 1
                )
                m = Mul(above, loc)
            end
            world[name] = m
            return m
        end
        for _, b in ipairs(J.order) do
            Bone(b[1])
        end
        return world
    end

    function TBMG_ECHIDNA.BindBoneCallback(ent, bonesTbl)
        if not IsValid(ent) or not bonesTbl then return end
        if ent._echidnaBoneCB then return end
        ent._echidnaJoints = {}
        for _, b in ipairs(bonesTbl) do
            local id = ent:LookupBone(b[1])
            if id and id >= 0 then
                ent._echidnaJoints[id] = b
            end
        end
        ent._echidnaBoneCB = ent:AddCallback("BuildBonePositions", function(body, count)
            local world = body._echidnaWorld
            if not world or not body._echidnaJoints then return end
            local base = body:GetWorldTransformMatrix()
            for id, joint in pairs(body._echidnaJoints) do
                local d = world[joint[1]]
                if d and id < count and body:GetBoneMatrix(id) then
                    local x, y, z = joint[3], joint[4], joint[5]
                    body:SetBoneMatrix(id, base * Matrix({
                        { d[1], d[2],  d[3],  d[1] * x + d[2] * y + d[3] * z + d[4] },
                        { d[5], d[6],  d[7],  d[5] * x + d[6] * y + d[7] * z + d[8] },
                        { d[9], d[10], d[11], d[9] * x + d[10] * y + d[11] * z + d[12] },
                        { 0, 0, 0, 1 },
                    }))
                end
            end
        end)
    end

    -- Draw visible silk/arcane tether beam whenever a player is snared by Arachne or Lamia Mage
    local TetherMat = Material("cable/physbeam")
    hook.Add("PostDrawTranslucentRenderables", "TBMG_EchidnaSnareBeams", function()
        local now = CurTime()
        for _, ply in ipairs(player.GetAll()) do
            if IsValid(ply) and ply:Alive() and ply:GetNWFloat("TBMG_EchidnaSnareUntil", 0) > now then
                local owner = ply:GetNWEntity("TBMG_EchidnaSnareOwner", NULL)
                if IsValid(owner) then
                    local isWeb = (owner:GetClass() == "ent_tbmg_arachne")
                    local col = isWeb and Color(255, 224, 244, 230) or Color(235, 110, 255, 235)
                    render.SetMaterial(TetherMat)
                    render.DrawBeam(
                        owner:GetPos() + Vector(0, 0, 48),
                        ply:GetPos() + Vector(0, 0, 38),
                        isWeb and 3.5 or 6.0,
                        0, 3, col
                    )
                end
            end
        end
    end)

    -- Hide trapped player model cleanly (NEVER shows own avatar glitching!)
    hook.Add("PrePlayerDraw", "TBMG_EchidnaHideTrapped", function(ply)
        if IsValid(ply) and ply:GetNWBool("TBMG_EchidnaTrapped", false) then
            return true
        end
    end)

    hook.Add("ShouldDrawLocalPlayer", "TBMG_EchidnaNoLocalDraw", function(ply)
        if IsValid(ply) and ply:GetNWBool("TBMG_EchidnaTrapped", false) then
            return false
        end
    end)

    -- Clean 3rd-person orbit camera when trapped by an Echidna enemy (drawviewer = false ALWAYS!)
    hook.Add("CalcView", "TBMG_EchidnaTrappedView", function(ply, origin, angles, fov)
        if not IsValid(ply) or not ply:Alive() then return end
        if not ply:GetNWBool("TBMG_EchidnaTrapped", false) then return end
        local cap = ply:GetNWEntity("TBMG_EchidnaCaptor", NULL)
        if not IsValid(cap) then return end

        local focus = cap:GetPos() + Vector(0, 0, cap.CameraFocusZ or 68)
        local dist = cap.CameraDist or 185
        local desired = focus - angles:Forward() * dist + Vector(0, 0, 26)
        local tr = util.TraceHull({
            start  = focus,
            endpos = desired,
            mins   = Vector(-8, -8, -8),
            maxs   = Vector(8, 8, 8),
            filter = { ply, cap },
            mask   = MASK_SOLID_BRUSHONLY,
        })
        return {
            origin     = tr.HitPos,
            angles     = (focus - tr.HitPos):Angle(),
            fov        = fov,
            drawviewer = false,
        }
    end)

    -- Boss HP Bar + Debuff Indicators + Escape Prompt HUD
    local BOSS_CLASSES = {
        ent_tbmg_highland_worm = { name = "HIGHLAND WORM", sub = "STAGE 1 BOSS  •  ECHIDNA WARS DX", col = Color(96, 212, 92) },
        ent_tbmg_queen_bee     = { name = "QUEEN BEE",     sub = "STAGE 2 BOSS  •  ECHIDNA WARS DX", col = Color(255, 168, 52) },
        ent_tbmg_ouroboros     = { name = "OUROBOROS",     sub = "FINAL BOSS  •  ECHIDNA WARS DX",   col = Color(188, 92, 255) },
    }

    hook.Add("HUDPaint", "TBMG_EchidnaBossHUD", function()
        local lp = LocalPlayer()
        if not IsValid(lp) then return end
        local now = CurTime()
        local myPos = lp:GetPos()

        -- 0. Authentic Echidna Wars DX Status Debuff Indicators (Poison, Snare, Slimy, Honey)
        if lp:Alive() then
            local poisonRem = lp:GetNWFloat("TBMG_EchidnaPoisonUntil", 0) - now
            local snareRem  = lp:GetNWFloat("TBMG_EchidnaSnareUntil", 0) - now
            local slimyRem  = lp:GetNWFloat("TBMG_EchidnaSlimyUntil", 0) - now
            local honeyRem  = lp:GetNWFloat("TBMG_EchidnaHoneyUntil", 0) - now

            local stackY = ScrH() - 88
            if poisonRem > 0 then
                local a = math.Clamp(poisonRem * 16, 0, 44)
                surface.SetDrawColor(196, 48, 224, a)
                surface.DrawRect(0, 0, ScrW(), 16)
                surface.DrawRect(0, ScrH() - 16, ScrW(), 16)
                draw.RoundedBox(6, ScrW() * 0.5 - 155, stackY, 310, 26, Color(42, 12, 48, 215))
                draw.SimpleText(string.format("POISONED BY CYBELE! (%.1fs)", poisonRem), "DermaDefaultBold", ScrW() * 0.5, stackY + 13, Color(245, 128, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                stackY = stackY - 32
            end
            if snareRem > 0 then
                local sLbl = lp:GetNWString("TBMG_EchidnaSnareLabel", "SNARED!")
                draw.RoundedBox(6, ScrW() * 0.5 - 150, stackY, 300, 26, Color(42, 16, 44, 215))
                draw.SimpleText(string.format("%s REELING! (%.1fs)", sLbl, snareRem), "DermaDefaultBold", ScrW() * 0.5, stackY + 13, Color(255, 168, 238), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                stackY = stackY - 32
            end
            if slimyRem > 0 then
                local a = math.Clamp(slimyRem * 22, 0, 38)
                surface.SetDrawColor(85, 205, 65, a)
                surface.DrawRect(0, 0, ScrW(), 14)
                surface.DrawRect(0, ScrH() - 14, ScrW(), 14)
                draw.RoundedBox(6, ScrW() * 0.5 - 128, stackY, 256, 26, Color(20, 42, 18, 205))
                draw.SimpleText(string.format("SLIMY! SLOWED (%.1fs)", slimyRem), "DermaDefaultBold", ScrW() * 0.5, stackY + 13, Color(145, 255, 110), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                stackY = stackY - 32
            elseif honeyRem > 0 then
                local a = math.Clamp(honeyRem * 22, 0, 36)
                surface.SetDrawColor(245, 180, 40, a)
                surface.DrawRect(0, 0, ScrW(), 14)
                surface.DrawRect(0, ScrH() - 14, ScrW(), 14)
                draw.RoundedBox(6, ScrW() * 0.5 - 145, stackY, 290, 26, Color(46, 32, 10, 205))
                draw.SimpleText(string.format("BEE SWARM HONEY! SLOWED (%.1fs)", honeyRem), "DermaDefaultBold", ScrW() * 0.5, stackY + 13, Color(255, 212, 85), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
        end

        -- 1. Escape prompt when grabbed/held by any Echidna enemy
        if lp:Alive() and lp:GetNWBool("TBMG_EchidnaTrapped", false) then
            local cv = GetConVar("tbmg_show_escape_hints")
            if not cv or cv:GetBool() then
                local cap = lp:GetNWEntity("TBMG_EchidnaCaptor", NULL)
                local cur = IsValid(cap) and cap.GetStruggleCount and cap:GetStruggleCount() or 0
                local need = IsValid(cap) and cap.GetStruggleNeeded and cap:GetStruggleNeeded() or 8
                local lbl = lp:GetNWString("TBMG_EchidnaTrapLabel", "TRAPPED!")
                local w, h = 440, 64
                local x, y = (ScrW() - w) * 0.5, ScrH() - 160
                draw.RoundedBox(8, x, y, w, h, Color(16, 12, 22, 215))
                draw.SimpleText(lbl, "DermaDefaultBold", ScrW() * 0.5, y + 14, Color(255, 196, 92), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("SPAM [LEFT CLICK / SPACE / E] TO BREAK FREE! (" .. cur .. "/" .. need .. ")", "DermaDefault", ScrW() * 0.5, y + 32, Color(245, 245, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                local frac = math.Clamp(cur / math.max(need, 1), 0, 1)
                draw.RoundedBox(4, x + 22, y + 46, w - 44, 10, Color(45, 38, 56, 220))
                draw.RoundedBox(4, x + 22, y + 46, (w - 44) * frac, 10, Color(255, 165, 45, 255))
            end
        end

        -- 2. Nearest Living Boss HP Bar (top-center, wide 2800u detection for colossal bosses!)
        local bestBoss, bestMeta, bestDist = nil, nil, 2800
        for cls, meta in pairs(BOSS_CLASSES) do
            for _, ent in ipairs(ents.FindByClass(cls)) do
                if IsValid(ent) and ent.GetBossHealth and ent:GetBossHealth() > 0 then
                    local d = myPos:Distance(ent:GetPos())
                    if d < bestDist then
                        bestDist = d
                        bestBoss = ent
                        bestMeta = meta
                    end
                end
            end
        end

        if IsValid(bestBoss) and bestMeta then
            local hp = math.max(0, bestBoss:GetBossHealth())
            local maxHp = math.max(1, bestBoss:GetBossMaxHealth())
            local frac = math.Clamp(hp / maxHp, 0, 1)
            local phaseTxt = bestBoss.GetPhaseLabel and bestBoss:GetPhaseLabel() or ""
            local hintTxt = bestBoss.GetBossHint and bestBoss:GetBossHint() or ""

            local bw, bh = math.min(580, ScrW() * 0.52), 54
            local bx, by = (ScrW() - bw) * 0.5, 22
            draw.RoundedBox(8, bx, by, bw, bh, Color(14, 12, 20, 208))
            surface.SetDrawColor(bestMeta.col.r, bestMeta.col.g, bestMeta.col.b, 185)
            surface.DrawOutlinedRect(bx, by, bw, bh, 1)

            draw.SimpleText(bestMeta.name, "DermaDefaultBold", bx + 14, by + 13, bestMeta.col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            local rightText = (phaseTxt ~= "" and (phaseTxt .. "  •  ") or "") .. math.ceil(hp) .. " / " .. math.ceil(maxHp)
            draw.SimpleText(rightText, "DermaDefault", bx + bw - 14, by + 13, Color(230, 232, 240), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

            local barX, barY, barW, barH = bx + 14, by + 27, bw - 28, 16
            draw.RoundedBox(4, barX, barY, barW, barH, Color(34, 30, 44, 230))
            draw.RoundedBox(4, barX, barY, barW * frac, barH, bestMeta.col)
            draw.RoundedBox(4, barX, barY, barW * frac, 5, Color(255, 255, 255, 70))

            if hintTxt ~= "" then
                local pulse = 200 + math.sin(now * 9) * 55
                draw.RoundedBox(6, bx + 44, by + bh + 6, bw - 88, 24, Color(24, 14, 34, 215))
                draw.SimpleText(hintTxt, "DermaDefaultBold", ScrW() * 0.5, by + bh + 18, Color(255, 220, 120, pulse), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
        end
    end)
end
