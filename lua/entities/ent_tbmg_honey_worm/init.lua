AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- HONEY WORM (ent_tbmg_honey_worm) — Pearled Hive Caterpillar (Echidna Wars DX)
--   • Deceptively fast crawling rush (`255u/s`)
--   • Vulnerable to stagger when attacked from range (>165u)!
--   • Hyper-Armor Counter-Lunge when target is at jump distance (<=175u)!
--   • Escaping its hold launches you upward cleanly (velocity impulse, NO gravity mods!)
--   • Splits/releases 1–2 Honey Bees on death (capped globally so zero spam!)
-- ============================================================================

local MODEL = "models/tbmg/echidna/honey_worm.mdl"
local ST_RUSH, ST_LUNGE, ST_STAGGER, ST_HOLD, ST_DEAD = 0, 1, 2, 3, 4

function ENT:SnapToFloor()
    local gz, hit = TBMG_ECHIDNA.GetGroundZ(self, self:GetPos(), 90, 420)
    if hit then self:SetPos(Vector(self:GetPos().x, self:GetPos().y, gz)) end
end

function ENT:Initialize()
    util.PrecacheModel(MODEL)
    self:SetModel(MODEL)
    self:PhysicsInitBox(Vector(-32, -16, 0), Vector(34, 16, 34))
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-32, -16, 0), Vector(34, 16, 34))
    self:SetCollisionGroup(COLLISION_GROUP_NPC)

    self:SetMaxHealth(210)
    self:SetHealth(210)
    self:SetMobState(ST_RUSH)
    self:SetStateStart(CurTime())
    self:SetStruggleNeeded(7)
    self.IsDead = false
    self.NextLungeAt = CurTime() + 1.0
    self.NextTickAt = 0
    self:SnapToFloor()
end

function ENT:EnterState(st)
    self:SetMobState(st)
    self:SetStateStart(CurTime())
    self.DidHit = false
end

function ENT:OnTakeDamage(dmginfo)
    if self.IsDead then return end
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    self:SetHealth(self:Health() - dmg)
    self:SetFlinchEnd(CurTime() + 0.14)
    self:EmitSound("npc/antlion_grub/squashed.wav", 74, math.random(105, 130), 0.8)

    local atk = dmginfo:GetAttacker()
    local st = self:GetMobState()
    if IsValid(atk) and st == ST_RUSH then
        local d = atk:GetPos():Distance(self:GetPos())
        if d > 165 then
            -- Wiki mechanic: vulnerable to stagger when hit from range!
            self:EnterState(ST_STAGGER)
        elseif d <= 175 and CurTime() >= self.NextLungeAt then
            -- Wiki mechanic: hyper-armor counter-lunge when attacked at jump distance!
            self:EnterState(ST_LUNGE)
            self:EmitSound("npc/antlion/attack_single3.wav", 82, 128, 0.9)
        end
    end

    if self:Health() <= 0 then self:Die(dmginfo) end
end

function ENT:OnVictimStruggle(ply)
    if self:GetMobState() ~= ST_HOLD or ply ~= self:GetTrappedVictim() then return end
    local c = self:GetStruggleCount() + 1
    self:SetStruggleCount(c)
    self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 78, 120, 0.85)
    if c >= self:GetStruggleNeeded() then
        self:ReleaseTrappedVictim(true, false)
    end
end

function ENT:ReleaseTrappedVictim(escaped, silent)
    -- Authentic wiki escape bounce: crisp upward velocity launch (pure velocity, zero gravity mutation!)
    TBMG_ECHIDNA.ReleaseMobTrap(self, escaped, { pushFwd = 260, pushUp = 360, ejectDist = 72, honeyOnEscape = 2.5 })
    if not silent and not self.IsDead then
        self:EnterState(ST_RUSH)
        self.NextLungeAt = CurTime() + 1.5
    end
end

function ENT:Die(dmginfo)
    if self.IsDead then return end
    self.IsDead = true
    self:ReleaseTrappedVictim(false, true)
    self:EnterState(ST_DEAD)
    self:SetSolid(SOLID_NONE)
    self:EmitSound("npc/antlion/distract1.wav", 84, 132, 0.9)

    -- Wiki mechanic: spawns 1–2 Honey Bees on death (globally capped at 10 live hive bees!)
    local liveBees = #ents.FindByClass("ent_tbmg_honey_bee") + #ents.FindByClass("ent_tbmg_killer_bee")
    local count = math.min(math.random(1, 2), math.max(0, 10 - liveBees))
    for i = 1, count do
        local bee = ents.Create("ent_tbmg_honey_bee")
        if IsValid(bee) then
            bee:SetPos(self:GetPos() + Vector(math.Rand(-24, 24), math.Rand(-24, 24), 34 + i * 10))
            bee:SetAngles(Angle(0, self:GetAngles().y, 0))
            bee:Spawn()
        end
    end

    SafeRemoveEntityDelayed(self, 2.4)
end

function ENT:OnRemove()
    self:ReleaseTrappedVictim(false, true)
end

function ENT:Think()
    local now = CurTime()
    local dt = 0.05
    self:NextThink(now + dt)
    if self.IsDead then return true end

    local state = self:GetMobState()
    local elapsed = now - self:GetStateStart()
    local pos = self:GetPos()

    if state == ST_HOLD then
        local vic = self:GetTrappedVictim()
        if not IsValid(vic) or not vic:Alive() then
            self:ReleaseTrappedVictim(false, false)
            return true
        end
        vic:SetPos(pos + self:GetForward() * 20 + Vector(0, 0, 22))
        if now >= self.NextTickAt then
            self.NextTickAt = now + 0.78
            local dmg = DamageInfo()
            dmg:SetDamage(8)
            dmg:SetDamageType(DMG_ACID)
            dmg:SetAttacker(self)
            dmg:SetInflictor(self)
            vic:TakeDamageInfo(dmg)
            self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 76, 126, 0.8)
        end
        return true
    end

    if state == ST_STAGGER then
        if elapsed >= 0.42 then
            self:EnterState(ST_RUSH)
        end
        return true
    end

    local target, dist = TBMG_ECHIDNA.FindNearestTarget(self, 1400, true)
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        if flat:LengthSqr() > 4 then
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, flat:Angle().y, 260 * dt), 0))
        end
    end

    if state == ST_LUNGE then
        local dir = self:GetForward()
        local nextP = pos + dir * (440 * dt)
        local tr = util.TraceHull({
            start = pos + Vector(0, 0, 18),
            endpos = nextP + Vector(0, 0, 18),
            mins = Vector(-18, -16, -14),
            maxs = Vector(18, 16, 14),
            filter = self,
            mask = MASK_SOLID_BRUSHONLY,
        })
        if not tr.Hit then
            local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 60, 160)
            if hitG then self:SetPos(Vector(nextP.x, nextP.y, gz)) end
        end

        if not self.DidHit and IsValid(target) and self:GetPos():Distance(target:GetPos()) < 72 then
            self.DidHit = true
            if target:IsPlayer() and TBMG_ECHIDNA.BeginMobTrap(self, target, "HONEY WORM — WRAPPED IN STICKY SILK!", 7, Vector(20, 0, 22)) then
                self.NextTickAt = now + 0.72
                self:EnterState(ST_HOLD)
                self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 80, 118, 0.85)
                return true
            else
                local dmg = DamageInfo()
                dmg:SetDamage(18)
                dmg:SetDamageType(DMG_CLUB)
                dmg:SetAttacker(self)
                dmg:SetInflictor(self)
                target:TakeDamageInfo(dmg)
                target:SetVelocity(dir * 290 + Vector(0, 0, 180))
                self:EmitSound("physics/flesh/flesh_squishy_impact_hard3.wav", 80, 110, 0.9)
            end
        end

        if elapsed >= 0.56 then
            self:EnterState(ST_RUSH)
            self.NextLungeAt = now + math.Rand(1.3, 2.0)
        end
        return true
    end

    -- Deceptively fast caterpillar crawl!
    if IsValid(target) then
        local flat = target:GetPos() - pos
        flat.z = 0
        local fd = flat:Length()
        if fd > 52 then
            local nextP = pos + flat:GetNormalized() * (255 * dt)
            local tr = util.TraceHull({
                start = pos + Vector(0, 0, 18),
                endpos = nextP + Vector(0, 0, 18),
                mins = Vector(-18, -16, -14),
                maxs = Vector(18, 16, 14),
                filter = self,
                mask = MASK_SOLID_BRUSHONLY,
            })
            if not tr.Hit then
                local gz, hitG = TBMG_ECHIDNA.GetGroundZ(self, nextP, 60, 160)
                if hitG then self:SetPos(Vector(nextP.x, nextP.y, gz)) end
            end
        end
        if fd <= 165 and now >= self.NextLungeAt then
            self:EnterState(ST_LUNGE)
            self:EmitSound("npc/antlion/attack_single1.wav", 78, 134, 0.85)
        end
    end

    return true
end
