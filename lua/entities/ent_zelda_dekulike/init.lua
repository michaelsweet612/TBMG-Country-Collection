AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- DEKU LIKE (The Legend of Zelda: Twilight Princess)
--   • 100% Stationary rooted carnivorous plant — never moves around!
--   • Capacity of ONE (1) victim — eats players/NPCs ONLY if they jump onto or
--     fall into its top mouth!
--   • Resting mouth is a closed golden-amber 5-lobed pod; when prey or an
--     explosive passes overhead, its head SUDDENLY SWELLS MUCH BIGGER and
--     flares its 5 crimson petals wide open to swallow them!
--   • No custom stomach — uses Venus Flytrap style chewing + locked 3rd-person
--     camera + mash [CLICK], [E], or [SPACE] struggle escape!
--   • IMPERVIOUS to bullets, melee, and outside blasts — can ONLY be damaged
--     when an explosive device lands INSIDE its mouth!
-- ============================================================================

local DSTATE_IDLE         = 0
local DSTATE_OPEN         = 1
local DSTATE_CHOMPING     = 2
local DSTATE_SPITOUT      = 3
local DSTATE_BOMB_SWALLOW = 4
local DSTATE_DEAD         = 5

local STRUGGLES_NEEDED = 10

local EXPLOSIVE_CLASSES = {
    npc_grenade_frag        = true,
    npc_satchel             = true,
    npc_tripmine            = true,
    rpg_missile             = true,
    grenade_ar2             = true,
    prop_combine_ball       = true,
    crossbow_bolt           = false,
    grenade_helicopter      = true,
    npc_grenade_bugbait     = false,
}

local function IsExplosiveEntity(ent)
    if not IsValid(ent) then return false end
    local cls = string.lower(ent:GetClass() or "")
    if EXPLOSIVE_CLASSES[cls] ~= nil then
        return EXPLOSIVE_CLASSES[cls]
    end
    -- Catch custom SWEP grenades, bombs, C4, TNT, mines, rockets, dynamite
    if string.find(cls, "grenade", 1, true)
        or string.find(cls, "bomb", 1, true)
        or string.find(cls, "explos", 1, true)
        or string.find(cls, "satchel", 1, true)
        or string.find(cls, "c4", 1, true)
        or string.find(cls, "tnt", 1, true)
        or string.find(cls, "mine", 1, true)
        or string.find(cls, "rocket", 1, true)
        or string.find(cls, "dynamite", 1, true)
        or string.find(cls, "slam", 1, true)
    then
        return true
    end
    -- Catch HL2 / Sandbox explosive props (red barrels, gas cans, propane tanks)
    if cls == "prop_physics" or cls == "prop_physics_multiplayer" then
        local mdl = string.lower(ent:GetModel() or "")
        if string.find(mdl, "explosive", 1, true)
            or string.find(mdl, "gascan", 1, true)
            or string.find(mdl, "propane", 1, true)
            or string.find(mdl, "oildrum001_explosive", 1, true)
            or string.find(mdl, "dynamite", 1, true)
            or string.find(mdl, "bomb", 1, true)
            or string.find(mdl, "c4", 1, true)
            or string.find(mdl, "tnt", 1, true)
        then
            return true
        end
    end
    return false
end

function ENT:SpawnFunction(ply, tr, ClassName)
    if not tr.Hit then return end
    local ent = ents.Create(ClassName)
    ent:SetPos(tr.HitPos)
    ent:SetAngles(Angle(0, ply:EyeAngles().y + 180, 0))
    ent:Spawn()
    ent:Activate()
    return ent
end

function ENT:SnapToFloor()
    local pos = self:GetPos()
    local me = self
    local function floorFilter(e)
        return e ~= me and not e:IsPlayer() and not TBMG_IsNPC(e)
    end
    for _, zOff in ipairs({ 64, 140, 240 }) do
        local tr = util.TraceLine({
            start  = Vector(pos.x, pos.y, pos.z + zOff),
            endpos = Vector(pos.x, pos.y, pos.z - 256),
            filter = floorFilter,
            mask   = MASK_SOLID,
        })
        if tr.Hit and not tr.StartSolid then
            self:SetPos(tr.HitPos)
            return
        end
    end
end

function ENT:Initialize()
    self.IsDekuLike           = true
    self.IsDead               = false
    self.PrintName            = "Deku Like"
    self.TrappedEnt           = NULL
    self.AllowInternalBlast   = false
    self.BombAttacker         = NULL
    self.NextChewDmg          = 0
    self.NextStruggleAt       = 0
    self.NextImmuneHintAt     = 0
    self.NextBombBeepAt       = 0
    self.Bullseye             = nil
    self.NextRelRefresh       = CurTime() + math.Rand(0.5, 1.5)
    self.SpawnGraceUntil      = CurTime() + 1.2
    self.SavedMoveType        = MOVETYPE_WALK

    self:SetModel("models/hunter/misc/sphere075x075.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    -- Compact waist/body height (54u) so players can cleanly jump onto or fall into the top mouth!
    self:SetCollisionBounds(Vector(-32, -32, 0), Vector(32, 32, 54))
    self:SetCollisionGroup(COLLISION_GROUP_NONE)
    self:DrawShadow(false)
    self:SetMaxHealth(200)
    self:SetHealth(200)

    self:SetDekuState(DSTATE_IDLE)
    self:SetStateStart(CurTime())
    self:SetHeadExpand(0.0)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_NEEDED)
    self:SetLastBumpZone(1)
    self:SetBumpSeq(0)
    self:SetLastBumpTime(0)
    self:SetFlinchEnd(0)
    self:SetBombExplodeAt(0)
    self:SetTrappedVictim(NULL)

    self:SnapToFloor()
    timer.Simple(0, function() if IsValid(self) and not self.IsDead then self:SnapToFloor() end end)
    timer.Simple(0.05, function()
        if IsValid(self) and not self.IsDead then
            self:CreateTargetBullseye()
        end
    end)
end

function ENT:CreateTargetBullseye()
    if IsValid(self.Bullseye) then return end
    local bull = ents.Create("npc_bullseye")
    if not IsValid(bull) then return end
    bull:SetPos(self:GetPos() + Vector(0, 0, 36))
    bull:SetKeyValue("spawnflags", "65536")
    bull:SetKeyValue("health", "99999")
    bull:Spawn()
    bull:Activate()
    bull:SetSolid(SOLID_BBOX)
    bull:SetCollisionBounds(Vector(-24, -24, -20), Vector(24, 24, 28))
    bull:SetCollisionGroup(COLLISION_GROUP_WEAPON)
    bull:SetNoDraw(true)
    bull:SetHealth(99999)
    bull:SetMaxHealth(99999)
    bull.BG_BullseyeOwner = self
    bull.DoNotDuplicate   = true
    self.Bullseye = bull
end

function ENT:IsVictimSelfImmune(ent, now)
    return ent.TBMG_DekuSelfImmuneTrap == self and now < (ent.TBMG_DekuSelfImmuneUntil or 0)
end

function ENT:GetMouthTopPos()
    return self:GetPos() + Vector(0, 0, 66)
end

function ENT:CaptureVictim(ent)
    if not IsValid(ent) then return false end
    if IsValid(self.TrappedEnt) then return false end -- Strict capacity of 1!
    local now = CurTime()

    -- If Global Eating is OFF -> snap shut, bite for 35 damage, and launch player up & out!
    if ent:IsPlayer() and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()) then
        self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 95, math.random(86, 98), 1.0, CHAN_WEAPON)
        local away = ent:GetPos() - self:GetPos()
        away.z = 0
        if away:LengthSqr() < 4 then
            away = self:GetForward()
        else
            away:Normalize()
        end
        local dmg = DamageInfo()
        dmg:SetDamage(35)
        dmg:SetDamageType(DMG_SLASH)
        dmg:SetAttacker(self)
        dmg:SetInflictor(self)
        dmg:SetDamagePosition(ent:WorldSpaceCenter())
        ent:TakeDamageInfo(dmg)
        if ent:Alive() then
            ent:SetVelocity(away * 280 + Vector(0, 0, 310))
            ent:ViewPunch(Angle(10, math.Rand(-8, 8), 0))
        end
        ent.TBMG_DekuSelfImmuneTrap  = self
        ent.TBMG_DekuSelfImmuneUntil = now + 2.2
        if TBMG_SendNotice then
            TBMG_SendNotice(ent, "[Deku Like] CHOMP! The Deku Like bit you for 35 damage!", "235,170,80", 2.6)
        end
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Deku Like chomp]", 2.2, 1100, "235,170,80", "deku_chomp", 0.5)
        end
        self:SetDekuState(DSTATE_SPITOUT)
        self:SetStateStart(now)
        self:SetHeadExpand(0.35)
        return true
    end

    self.TrappedEnt = ent
    self:SetTrappedVictim(ent)
    self:SetDekuState(DSTATE_CHOMPING)
    self:SetStateStart(now)
    self:SetHeadExpand(0.18)
    self:SetStruggleCount(0)
    self:SetStruggleNeeded(STRUGGLES_NEEDED)
    self.NextChewDmg = now + 1.35

    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 95, 86, 1.0, CHAN_WEAPON)
    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 92, 92, 1.0, CHAN_VOICE)

    if ent:IsPlayer() then
        self.SavedMoveType = ent:GetMoveType()
        ent:SetMoveType(MOVETYPE_NONE)
        ent:SetNoDraw(true)
        ent:SetNotSolid(true)
        ent:SetPos(self:GetPos() + Vector(0, 0, 34))
        ent:SetNWBool("TBMG_DekuTrapped", true)
        ent:SetNWEntity("TBMG_DekuTrapEnt", self)
        ent.TBMG_DekuLastBtns = 0
        local wep = ent:GetActiveWeapon()
        if IsValid(wep) then
            wep:SetNextPrimaryFire(now + 999)
            wep:SetNextSecondaryFire(now + 999)
        end
        ent:ViewPunch(Angle(12, math.Rand(-9, 9), 0))
        if TBMG_SendGuide then
            TBMG_SendGuide(ent, "[Deku Like] Mash [CLICK], [E], or [SPACE] to punch and kick free out of its mouth!")
        end
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Deku Like swallows prey]", 2.4, 1200, "235,170,80", "deku_chomp", 0.5)
        end
    elseif TBMG_IsNPC(ent) then
        ent:SetNoDraw(true)
        ent:SetNotSolid(true)
        local w = ent:GetActiveWeapon()
        if IsValid(w) then w:SetNoDraw(true) end
        ent:SetPos(self:GetPos() + Vector(0, 0, 34))
        ent.TBMG_DekuCaptured = true
    end

    return true
end

function ENT:ReleaseVictim(escapedByStruggle)
    local ent = self.TrappedEnt
    self.TrappedEnt = NULL
    self:SetTrappedVictim(NULL)
    self:SetStruggleCount(0)

    local now = CurTime()
    local spitDir = self:GetForward()
    if IsValid(ent) and ent:IsPlayer() then
        local aim = ent:EyeAngles():Forward()
        aim.z = 0
        if aim:LengthSqr() > 0.01 then spitDir = aim:GetNormalized() end
    end

    local exitOrigin = self:GetPos() + spitDir * 52 + Vector(0, 0, 82)
    local tr = util.TraceHull({
        start  = self:GetPos() + Vector(0, 0, 74),
        endpos = exitOrigin,
        mins   = Vector(-16, -16, 0),
        maxs   = Vector(16, 16, 72),
        filter = { self, ent },
        mask   = MASK_PLAYERSOLID,
    })
    local exitPos = tr.Hit and (tr.HitPos - spitDir * 14) or exitOrigin

    if IsValid(ent) then
        if ent:IsPlayer() then
            ent:SetNWBool("TBMG_DekuTrapped", false)
            ent:SetNWEntity("TBMG_DekuTrapEnt", NULL)
            ent.TBMG_DekuLastBtns = nil
            local wep = ent:GetActiveWeapon()
            if IsValid(wep) then
                wep:SetNextPrimaryFire(now + 0.25)
                wep:SetNextSecondaryFire(now + 0.25)
            end
            ent:SetNoDraw(false)
            ent:SetNotSolid(false)
            ent:SetMoveType(MOVETYPE_WALK)
            ent:SetPos(exitPos)
            ent:SetVelocity(spitDir * 290 + Vector(0, 0, 320))
            ent.TBMG_DekuSelfImmuneTrap  = self
            ent.TBMG_DekuSelfImmuneUntil = now + 0.95
            if escapedByStruggle and TBMG_SendNotice then
                TBMG_SendNotice(ent, "[Deku Like] You burst free out of the Deku Like!", "235,185,95", 2.8)
            end
        elseif TBMG_IsNPC(ent) then
            ent.TBMG_DekuCaptured = nil
            ent:SetNoDraw(false)
            ent:SetNotSolid(false)
            local w = ent:GetActiveWeapon()
            if IsValid(w) then w:SetNoDraw(false) end
            ent:SetPos(exitPos)
            ent:SetVelocity(spitDir * 240 + Vector(0, 0, 260))
            ent.TBMG_DekuSelfImmuneTrap  = self
            ent.TBMG_DekuSelfImmuneUntil = now + 0.95
        end
    end

    if not self.IsDead then
        self:SetDekuState(DSTATE_SPITOUT)
        self:SetStateStart(now)
        self:SetHeadExpand(0.85)
        self:EmitSound("npc/barnacle/barnacle_bark2.wav", 94, 78, 1.0, CHAN_VOICE)
        self:EmitSound("ambient/water/water_splash1.wav", 88, math.random(92, 104), 0.85, CHAN_AUTO)
        if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
            BARNACLE_GIANT.EmitCaption(self, "[Deku Like spits victim out]", 2.2, 1100, "235,185,95", "deku_spit", 0.5)
        end
    end
end

function ENT:SwallowExplosive(bombEnt)
    if self.IsDead or self:GetDekuState() == DSTATE_BOMB_SWALLOW then return end
    if IsValid(self.TrappedEnt) then return end -- Strict capacity of 1!
    local now = CurTime()

    -- Remember whoever threw/owned the bomb for kill credit
    local att = NULL
    if IsValid(bombEnt) then
        att = bombEnt:GetOwner()
        if not IsValid(att) and bombEnt.GetPhysicsAttacker then
            att = bombEnt:GetPhysicsAttacker(5)
        end
        if not IsValid(att) and bombEnt.GetCreator then
            att = bombEnt:GetCreator()
        end
        bombEnt:Remove()
    end

    self.BombAttacker = IsValid(att) and att or self
    self:SetDekuState(DSTATE_BOMB_SWALLOW)
    self:SetStateStart(now)
    self:SetHeadExpand(0.15)
    self:SetBombExplodeAt(now + 1.35)
    self.NextBombBeepAt = now + 0.12

    self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 95, 86, 1.0, CHAN_VOICE)
    self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 90, 92, 1.0, CHAN_WEAPON)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "[Deku Like swallows explosive!]", 2.2, 1200, "255,155,65", "deku_bomb", 0.4)
    end
end

function ENT:DetonateSwallowedBomb()
    if self.IsDead then return end
    local pos = self:GetPos() + Vector(0, 0, 48)
    local att = IsValid(self.BombAttacker) and self.BombAttacker or self

    local ed = EffectData()
    ed:SetOrigin(pos)
    ed:SetMagnitude(2.0)
    ed:SetScale(1.6)
    util.Effect("Explosion", ed, true, true)
    self:EmitSound("ambient/explosions/explode_4.wav", 105, math.random(95, 108), 1.0, CHAN_AUTO)
    self:EmitSound("npc/barnacle/barnacle_die1.wav", 96, 86, 1.0, CHAN_VOICE)

    -- Apply lethal internal explosion damage (the ONLY damage that bypasses Deku Like's outer shell!)
    self.AllowInternalBlast = true
    local dmg = DamageInfo()
    dmg:SetDamage(200)
    dmg:SetDamageType(DMG_BLAST)
    dmg:SetAttacker(att)
    dmg:SetInflictor(self)
    dmg:SetDamagePosition(pos)
    self:TakeDamageInfo(dmg)
    self.AllowInternalBlast = false
end

function ENT:TriggerStruggleBump(ply)
    if self.IsDead or self:GetDekuState() ~= DSTATE_CHOMPING then return end
    if ply and self.TrappedEnt ~= ply then return end
    local now = CurTime()
    if now < (self.NextStruggleAt or 0) then return end
    self.NextStruggleAt = now + 0.13

    local prevZone = self:GetLastBumpZone()
    local nextZone = math.random(1, 6)
    if nextZone == prevZone then nextZone = (nextZone % 6) + 1 end

    self:SetLastBumpZone(nextZone)
    self:SetBumpSeq(self:GetBumpSeq() + 1)
    self:SetLastBumpTime(now)
    self:SetFlinchEnd(now + 0.24)

    self:EmitSound("physics/rubber/rubber_tire_impact_soft" .. math.random(1, 3) .. ".wav", 90, math.random(92, 110), 0.95, CHAN_AUTO)
    self:EmitSound("physics/wood/wood_solid_impact_soft" .. math.random(1, 3) .. ".wav", 82, math.random(84, 98), 0.65, CHAN_WEAPON)

    local cnt = self:GetStruggleCount() + 1
    self:SetStruggleCount(cnt)
    if cnt >= STRUGGLES_NEEDED then
        self:ReleaseVictim(true)
    end
end

-- Block weapon fire while trapped inside Deku Like & route punch/kick keys purely to struggle escape!
local STRUGGLE_MASK = bit.bor(IN_ATTACK, IN_ATTACK2, IN_USE, IN_JUMP, IN_RELOAD)

hook.Add("StartCommand", "TBMG_DekuLikeBlockWeapons", function(ply, cmd)
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_DekuTrapped", false) then return end
    local btns = cmd:GetButtons()
    local prev = ply.TBMG_DekuLastBtns or 0
    local newlyPressed = bit.band(btns, bit.bnot(prev))
    ply.TBMG_DekuLastBtns = btns

    if bit.band(newlyPressed, STRUGGLE_MASK) ~= 0 then
        local trap = ply:GetNWEntity("TBMG_DekuTrapEnt", NULL)
        if IsValid(trap) and trap.TriggerStruggleBump then
            trap:TriggerStruggleBump(ply)
        end
    end

    local wep = ply:GetActiveWeapon()
    if IsValid(wep) then
        local lockUntil = CurTime() + 1.0
        if wep:GetNextPrimaryFire() < lockUntil then wep:SetNextPrimaryFire(lockUntil) end
        if wep:GetNextSecondaryFire() < lockUntil then wep:SetNextSecondaryFire(lockUntil) end
    end
    cmd:RemoveKey(IN_ATTACK)
    cmd:RemoveKey(IN_ATTACK2)
    cmd:RemoveKey(IN_RELOAD)
end)

hook.Add("PlayerSwitchWeapon", "TBMG_DekuLikeLockSwitch", function(ply)
    if IsValid(ply) and ply:GetNWBool("TBMG_DekuTrapped", false) then
        return true
    end
end)

hook.Add("KeyPress", "TBMG_DekuLikeStruggleKey", function(ply, key)
    if key ~= IN_USE and key ~= IN_JUMP then return end
    if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("TBMG_DekuTrapped", false) then return end
    local trap = ply:GetNWEntity("TBMG_DekuTrapEnt", NULL)
    if IsValid(trap) and trap.TriggerStruggleBump then
        trap:TriggerStruggleBump(ply)
    end
end)

local function ClearDekuTrappedPlayer(ply)
    if not IsValid(ply) or not ply:GetNWBool("TBMG_DekuTrapped", false) then return end
    local trap = ply:GetNWEntity("TBMG_DekuTrapEnt", NULL)
    if IsValid(trap) and trap.ReleaseVictim then
        trap:ReleaseVictim(false)
    else
        ply:SetNWBool("TBMG_DekuTrapped", false)
        ply:SetNWEntity("TBMG_DekuTrapEnt", NULL)
        ply:SetNoDraw(false)
        ply:SetNotSolid(false)
    end
end

hook.Add("PlayerDeath",        "TBMG_DekuLikeReleaseOnDeath",       ClearDekuTrappedPlayer)
hook.Add("PlayerSilentDeath",  "TBMG_DekuLikeReleaseOnSilentDeath", ClearDekuTrappedPlayer)
hook.Add("PlayerSpawn",        "TBMG_DekuLikeClearOnSpawn",         ClearDekuTrappedPlayer)
hook.Add("PlayerDisconnected", "TBMG_DekuLikeClearOnDisconnect",    ClearDekuTrappedPlayer)

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end

    -- Deku Like can ONLY be damaged when an explosive device lands INSIDE its mouth!
    if not self.AllowInternalBlast then
        local now = CurTime()
        -- If an explosive projectile (RPG / AR2 grenade) hits directly near the top mouth, swallow it!
        local inf = dmginfo:GetInflictor()
        local dmgPos = dmginfo:GetDamagePosition()
        local mouthPos = self:GetMouthTopPos()
        if self:GetDekuState() ~= DSTATE_CHOMPING and self:GetDekuState() ~= DSTATE_BOMB_SWALLOW then
            local isBlast = dmginfo:IsExplosionDamage() or IsExplosiveEntity(inf)
            if isBlast and dmgPos:DistToSqr(mouthPos) <= 68 * 68 and dmgPos.z >= (self:GetPos().z + 32) then
                -- Direct blast right inside the open top mouth counts as an explosive landing inside!
                self.AllowInternalBlast = true
                local att = dmginfo:GetAttacker()
                self.BombAttacker = IsValid(att) and att or self
                self:TakeDamageInfo(dmginfo)
                self.AllowInternalBlast = false
                return
            end
        end

        -- Deflect all bullets, melee, and outside explosions!
        self:SetFlinchEnd(now + 0.16)
        self:EmitSound("physics/wood/wood_solid_impact_hard" .. math.random(1, 3) .. ".wav", 78, math.random(82, 98), 0.75, CHAN_AUTO)
        local att = dmginfo:GetAttacker()
        if IsValid(att) and att:IsPlayer() and now >= (self.NextImmuneHintAt or 0) then
            self.NextImmuneHintAt = now + 4.5
            if TBMG_SendGuide then
                TBMG_SendGuide(att, "[Deku Like] Impervious from outside! Throw a grenade or explosive INTO its top mouth!")
            end
        end
        return
    end

    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.35)

    local ed = EffectData()
    ed:SetOrigin(dmginfo:GetDamagePosition())
    ed:SetColor(1)
    util.Effect("BloodImpact", ed, true, true)

    if self:Health() <= 0 then
        self.IsDead = true
        self:SetDekuState(DSTATE_DEAD)
        self:SetStateStart(CurTime())
        self:SetSolid(SOLID_NONE)
        if IsValid(self.TrappedEnt) then
            self:ReleaseVictim(false)
        end
        self:EmitSound("npc/barnacle/barnacle_die1.wav", 96, 84, 1.0, CHAN_VOICE)
        timer.Simple(2.6, function() if IsValid(self) then self:Remove() end end)
    end
end

function ENT:OnRemove()
    if IsValid(self.TrappedEnt) then
        self:ReleaseVictim(false)
    end
    if IsValid(self.Bullseye) then
        self.Bullseye:Remove()
        self.Bullseye = nil
    end
end

-- Scan strictly ABOVE & ON TOP of the Deku Like for falling/jumping prey or explosives!
function ENT:ScanOverhead()
    local pos      = self:GetPos()
    local mouthPos = self:GetMouthTopPos()
    local now      = CurTime()
    local ignorePly = TBMG_IgnorePlayers and TBMG_IgnorePlayers() or false

    local overheadDetected = false
    local fallenVictim     = nil
    local fallenBomb       = nil

    for _, ent in ipairs(ents.FindInSphere(mouthPos, 170)) do
        if IsValid(ent) and ent ~= self then
            -- 1. Check explosive devices hovering over or landing inside the top mouth!
            if IsExplosiveEntity(ent) then
                local ePos = ent:WorldSpaceCenter()
                local dx, dy = ePos.x - pos.x, ePos.y - pos.y
                local hDist2 = dx * dx + dy * dy
                local dz = ePos.z - pos.z
                if hDist2 <= 95 * 95 and dz >= 24 and dz <= 190 then
                    overheadDetected = true
                end
                if hDist2 <= 50 * 50 and dz >= 26 and dz <= 94 then
                    fallenBomb = ent
                end
            else
                -- 2. Check Players / NPCs jumping over or landing on top of the Deku Like!
                local isPly = ent:IsPlayer()
                local isNpc = (not isPly) and TBMG_IsNPC(ent)
                if isPly or isNpc then
                    local valid = false
                    if isPly then
                        valid = (not ignorePly) and ent:Alive()
                            and ent:GetMoveType() ~= MOVETYPE_NOCLIP
                            and not ent:InVehicle()
                            and not ent:GetNWBool("TBMG_DekuTrapped", false)
                            and not ent:GetNWBool("TBMG_VenusTrapped", false)
                            and not ent:GetNWBool("TBMG_HiddenInBush", false)
                            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerTrappedAnywhere and BARNACLE_GIANT.IsPlayerTrappedAnywhere(ent))
                            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(ent))
                            and not self:IsVictimSelfImmune(ent, now)
                    else
                        valid = ent:Health() > 0
                            and not ent.BG_BullseyeOwner
                            and not ent.TBMG_DekuCaptured
                            and not ent.TBMG_VenusCaptured
                            and ent:GetClass() ~= "npc_barnacle"
                            and ent:GetClass() ~= "npc_bullseye"
                            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed(ent))
                            and not self:IsVictimSelfImmune(ent, now)
                    end

                    if valid then
                        local ePos = ent:GetPos()
                        local dx, dy = ePos.x - pos.x, ePos.y - pos.y
                        local hDist2 = dx * dx + dy * dy
                        local dz = ePos.z - pos.z
                        -- Above/jumping over the Deku Like -> swell head HUGE & open mouth wide!
                        if hDist2 <= 96 * 96 and dz >= 18 and dz <= 200 then
                            overheadDetected = true
                        end
                        -- Actually landing ON TOP of or falling INTO the mouth!
                        local groundEnt = isPly and ent:GetGroundEntity() or NULL
                        local standingOnTop = (groundEnt == self)
                        if standingOnTop or (hDist2 <= 46 * 46 and dz >= 26 and dz <= 90) then
                            fallenVictim = ent
                        end
                    end
                end
            end
        end
    end

    return overheadDetected, fallenVictim, fallenBomb
end

function ENT:Think()
    local now = CurTime()
    local dt  = 0.05
    if self.IsDead or (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then
        self:NextThink(now + 0.25)
        return true
    end

    if now >= (self.NextRelRefresh or 0) and IsValid(self.Bullseye) then
        self.NextRelRefresh = now + math.Rand(2.0, 3.0)
        self.Bullseye:SetPos(self:GetPos() + Vector(0, 0, 36))
        for _, npc in ipairs(ents.FindInSphere(self:GetPos(), 1100)) do
            if IsValid(npc) and npc:IsNPC() and npc ~= self.Bullseye and npc:Health() > 0 and not npc.BG_BullseyeOwner then
                npc:AddEntityRelationship(self.Bullseye, D_HT, 92)
            end
        end
    end

    local st      = self:GetDekuState()
    local elapsed = now - (self:GetStateStart() or now)

    if st == DSTATE_IDLE or st == DSTATE_OPEN then
        local overhead, victim, bomb = self:ScanOverhead()

        -- Explosives falling into the mouth take top priority!
        if IsValid(bomb) then
            self:SwallowExplosive(bomb)
            self:NextThink(now + 0.04)
            return true
        end

        -- Victim landed on top / fell into the open mouth (capacity = 1)!
        if IsValid(victim) and now >= (self.SpawnGraceUntil or 0) then
            self:CaptureVictim(victim)
            self:NextThink(now + 0.04)
            return true
        end

        if overhead then
            if st ~= DSTATE_OPEN then
                self:SetDekuState(DSTATE_OPEN)
                self:SetStateStart(now)
                self:EmitSound("npc/barnacle/barnacle_bark1.wav", 86, 86, 0.9, CHAN_VOICE)
            end
            self:SetHeadExpand(math.Approach(self:GetHeadExpand(), 1.0, dt * 6.5))
            dt = 0.04
        else
            if st ~= DSTATE_IDLE then
                self:SetDekuState(DSTATE_IDLE)
                self:SetStateStart(now)
            end
            self:SetHeadExpand(math.Approach(self:GetHeadExpand(), 0.0, dt * 3.8))
            dt = 0.08
        end

    elseif st == DSTATE_CHOMPING then
        local victim = self.TrappedEnt
        local alive = IsValid(victim) and ((victim:IsPlayer() and victim:Alive()) or (TBMG_IsNPC(victim) and victim:Health() > 0))
        if not alive then
            self:ReleaseVictim(false)
            self:NextThink(now + dt)
            return true
        end

        -- Rhythmic chewing inflation pulse while holding 1 victim
        local chewWave = math.max(0, math.sin(now * 6.0))
        self:SetHeadExpand(0.12 + chewWave * chewWave * 0.22)
        victim:SetPos(self:GetPos() + Vector(0, 0, 34))

        -- NPCs struggle automatically inside the Deku Like
        if TBMG_IsNPC(victim) and now >= (self.NextStruggleAt or 0) + 0.38 then
            self:TriggerStruggleBump(nil)
        end

        -- Periodic chew damage
        if now >= (self.NextChewDmg or 0) then
            self.NextChewDmg = now + 1.35
            self:EmitSound("npc/barnacle/barnacle_crunch2.wav", 88, math.random(82, 96), 0.92, CHAN_AUTO)
            local dmg = DamageInfo()
            dmg:SetDamage(victim:IsPlayer() and 6 or 18)
            dmg:SetDamageType(DMG_SLASH)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            victim:TakeDamageInfo(dmg)
        end

    elseif st == DSTATE_SPITOUT then
        self:SetHeadExpand(Lerp(math.Clamp(elapsed / 0.55, 0, 1), 0.85, 0.0))
        if elapsed >= 0.55 then
            self:SetDekuState(DSTATE_IDLE)
            self:SetStateStart(now)
            self:SetHeadExpand(0.0)
        end

    elseif st == DSTATE_BOMB_SWALLOW then
        dt = 0.04
        local explodeAt = self:GetBombExplodeAt() or (now + 1.0)
        local remain    = explodeAt - now
        if now >= (self.NextBombBeepAt or 0) and remain > 0.05 then
            self.NextBombBeepAt = now + math.Clamp(remain * 0.28, 0.10, 0.28)
            self:EmitSound("weapons/c4/c4_beep1.wav", 88, math.Clamp(100 + (1.35 - remain) * 45, 95, 165), 0.9, CHAN_AUTO)
        end
        local swell = math.Clamp(1.0 - remain / 1.35, 0, 1)
        self:SetHeadExpand(0.10 + swell * 0.35)
        if remain <= 0 then
            self:DetonateSwallowedBomb()
        end
    end

    self:NextThink(now + dt)
    return true
end
