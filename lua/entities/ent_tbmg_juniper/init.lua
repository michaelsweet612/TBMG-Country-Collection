AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- JUNIPER. Peaceful until somebody attacks her, and then only that somebody:
--   grab    she holds them in one hand and licks them; fight free or be swallowed
--   stomp   she pins them under a foot; lie still and she sits on them
--   stomach punch your way up, then out of her throat, and she brings you back up
-- Press E on her to chat, or to be shrunk and shown round her insides.
-- A held player uses the Venus Flytrap's "held in a mouth" flags, so the keys,
-- camera and every other creature's "already taken" check apply.
-- ============================================================================

util.AddNetworkString("TBMG_Juniper_Menu")
util.AddNetworkString("TBMG_Juniper_Pick")

local REACH     = 150         -- close enough to grab or stomp
local CALM_TIME = 30          -- she forgets a foe after this long without being hit
local WALK, RUN = 100, 235
local HOLD_TIME, PIN_STILL, SIT_TIME, THROAT_TIME = 6.0, 3.2, 9.0, 8.0
local NEED = { [JUNIPER_HOLD] = 8, [JUNIPER_PIN] = 5, [JUNIPER_SIT] = 10, [JUNIPER_THROAT] = 14 }
local THROAT_GRACE = 1.2      -- punches still being thrown in her stomach do not count up here

local TIPS = {
    "A big flat leaf that starts shaking? Jump off. Quick.",
    "Those stalk plants don't chew. They just wait. Punch your way out.",
    "The Red Gang picks fights. The Blue ones just run for it.",
    "Be nice to me and I'm nice back. Hit me and you're going in my hand.",
    "Ended up in my tummy? Punch. Then punch again when you're in my throat.",
    "Venus flytraps. So rude. I at least ask first.",
    "Regular metro cops mind their own business these days.",
    "Want the tour? I've got a potion. You'll be fine. Mostly snacks in there.",
}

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
    local tr = util.TraceLine({ start = pos + Vector(0, 0, 80), endpos = pos - Vector(0, 0, 400),
        filter = self, mask = MASK_SOLID_BRUSHONLY })
    if tr.Hit and not tr.StartSolid then self:SetPos(tr.HitPos) end
end

function ENT:Initialize()
    self:SetModel("models/hunter/blocks/cube1x1x1.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-52, -52, 0), Vector(52, 52, 262))
    self:DrawShadow(false)
    self:SetMaxHealth(800)
    self:SetHealth(800)
    self:SetUseType(SIMPLE_USE)
    self.Home = self:GetPos()
    self.Gulped = {}          -- creatures in her belly: ent -> when they come back up
    self:Enter(JUNIPER_IDLE)
    self:SetAimYaw(self:GetAngles().y)
    self:SnapToFloor()
    timer.Simple(0, function() if IsValid(self) then self:SnapToFloor() self.Home = self:GetPos() end end)
end

function ENT:Enter(act)
    self:SetAct(act)
    self:SetStateStart(CurTime())
    self:SetStruggleCount(0)
    self:SetWalking(false)
end

function ENT:Elapsed() return CurTime() - self:GetStateStart() end

function ENT:Say(ply, line)
    if IsValid(ply) then ply:ChatPrint("Juniper: " .. line) end
    self:EmitSound("npc/antlion_guard/angry" .. math.random(1, 3) .. ".wav", 66, math.random(150, 170), 0.35, CHAN_VOICE)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, "Juniper: " .. line, 4.5, 500, "110,230,210", "juniper_say", 0.5)
    end
end

--- a closed caption for something she just did, heard round her
function ENT:Heard(text, key)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(self, text, 2.4, 1100, self.CaptionColor, "juniper_" .. (key or text), 1.0)
    end
end

local function Alive(e)
    if not IsValid(e) then return false end
    if e:IsPlayer() then return e:Alive() end
    return TBMG_IsNPC(e) and e:Health() > 0
end

--- not already inside or held by something
local function Free(e)
    if not Alive(e) then return false end
    if e:IsPlayer() then
        return not e:GetNWBool("TBMG_VenusTrapped", false) and not e:GetNWBool("TBMG_InDragon", false)
            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerTrappedAnywhere and BARNACLE_GIANT.IsPlayerTrappedAnywhere(e))
            and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(e))
            and e:GetMoveType() ~= MOVETYPE_NOCLIP and not (TBMG_IgnorePlayers and TBMG_IgnorePlayers())
    end
    return not e.TBMG_VenusCaptured and not (BARNACLE_GIANT and BARNACLE_GIANT.IsNPCSwallowed(e))
end

-- ------------------------------------------------------------------ holding somebody

--- a held player watches from in front of her, a little to the side of her holding hand
function ENT:FaceCamera()
    self:SetAimYaw(math.NormalizeAngle(self:GetAngles().y - 40))
end

function ENT:Capture(ent)
    if not Free(ent) or IsValid(self.Caught) then return false end
    if ent:IsPlayer() and ent:InVehicle() then ent:ExitVehicle() end
    self.Caught = ent
    self:SetTrappedVictim(ent)
    ent:SetNotSolid(true)
    if ent:IsPlayer() then
        ent:SetMoveType(MOVETYPE_NONE)
        ent:SetNWBool("TBMG_VenusTrapped", true)
        ent:SetNWEntity("TBMG_VenusTrapEnt", self)
        ent.TBMG_VenusLastBtns = bit.bor(IN_ATTACK, IN_ATTACK2, IN_USE, IN_JUMP)      -- no punch from the key that got you here
    else
        ent.TBMG_VenusCaptured = true
        ent.JunMoveType = ent:GetMoveType()
        ent:SetMoveType(MOVETYPE_NONE)
    end
    self:FaceCamera()
    return true
end

--- Let go of whoever she is holding and put them down at `at`, with a push.
function ENT:LetGo(at, vel)
    local ent = self.Caught
    self.Caught = nil
    self:SetTrappedVictim(NULL)
    if not IsValid(ent) then return end
    ent:SetNotSolid(false)
    ent:SetNoDraw(false)
    at = at or self:SafeSpot(ent)
    ent:SetPos(at)
    if ent:IsPlayer() then
        if ent:GetModelScale() < 1 then ent:SetModelScale(1, 0) end       -- the potion wears off
        ent:SetNWBool("TBMG_VenusTrapped", false)
        ent:SetNWEntity("TBMG_VenusTrapEnt", NULL)
        ent.TBMG_VenusLastBtns = nil
        ent:SetMoveType(MOVETYPE_WALK)
        ent.BG_ImmuneUntil = CurTime() + 2
    else
        ent.TBMG_VenusCaptured = nil
        ent:SetMoveType(ent.JunMoveType or MOVETYPE_STEP)
    end
    ent:SetVelocity(vel or Vector(0, 0, 80))
end

--- the held player died (the Venus Flytrap's death hook asks for this)
function ENT:ReleaseVictim()
    self:LetGo()
    self:Enter(JUNIPER_IDLE)
end

--- a clear spot in front of her to set somebody down
function ENT:SafeSpot(ent)
    local base = self:GetPos()
    for k = 0, 7 do
        local turn = math.rad(self:GetAngles().y + math.ceil(k / 2) * (k % 2 == 0 and -45 or 45))
        local at = base + Vector(math.cos(turn), math.sin(turn), 0) * 128 + Vector(0, 0, 6)
        local tr = util.TraceHull({ start = base + Vector(0, 0, 60), endpos = at, mins = Vector(-16, -16, 0),
            maxs = Vector(16, 16, 72), filter = { self, ent }, mask = MASK_PLAYERSOLID })
        if not tr.Hit then return at end
    end
    return base + Vector(0, 0, 275)
end

function ENT:TriggerStruggleBump(ply)
    local act = self:GetAct()
    local need = NEED[act]
    if not need or not IsValid(self.Caught) or (ply and self.Caught ~= ply) then return end
    local now = CurTime()
    if now < (self.NextStruggle or 0) then return end
    if act == JUNIPER_THROAT and self:Elapsed() < THROAT_GRACE then return end
    self.NextStruggle = now + 0.13
    self.LastStruggle = now
    self:SetLastBumpTime(now)
    self:SetStruggleCount(self:GetStruggleCount() + 1)
    self:EmitSound("physics/rubber/rubber_tire_impact_soft" .. math.random(1, 3) .. ".wav", 80, math.random(100, 120), 0.8, CHAN_AUTO)
    self:Heard(act == JUNIPER_THROAT and "[Muffled squirming in Juniper's throat]" or "[Somebody squirming against Juniper]", "squirm")
    if self:GetStruggleCount() < need then return end

    local victim = self.Caught
    if act == JUNIPER_THROAT then
        self:Enter(JUNIPER_SPIT)
    else
        local dir = self:GetForward()
        self:LetGo(nil, dir * 260 + Vector(0, 0, 180))
        self:Forgive(victim)
        self:Enter(JUNIPER_IDLE)
        self:Say(victim:IsPlayer() and victim or nil, "Oof! Alright, alright. Go on.")
    end
end

-- ------------------------------------------------------------------ temper

--- She has had her answer: that one is forgiven.
function ENT:Forgive(who)
    if self.Foe == who then self.Foe = nil end
end

function ENT:OnTakeDamage(dmg)
    if self:GetAct() == JUNIPER_DOWN or dmg:GetDamage() <= 0 then return end
    local att = dmg:GetAttacker()
    -- whoever she is holding, or has swallowed, can only squirm
    if IsValid(att) and (att == self.Caught or (att:IsPlayer() and (att:GetNWBool("TBMG_VenusTrapped", false)
        or (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(att))))) then return end

    self:SetHealth(self:Health() - dmg:GetDamage())
    local ed = EffectData()
    ed:SetOrigin(dmg:GetDamagePosition())
    ed:SetColor(1)
    util.Effect("BloodImpact", ed, true, true)

    if IsValid(att) and att ~= self and (att:IsPlayer() or TBMG_IsNPC(att)) then
        if self.Foe ~= att then self:Say(att:IsPlayer() and att or nil, "Hey! You started it.") end
        self.Foe = att
        self.FoeUntil = CurTime() + CALM_TIME
        if self:GetAct() == JUNIPER_IDLE or self:GetAct() == JUNIPER_TALK then self:Enter(JUNIPER_CHASE) end
    end

    if self:Health() <= 0 then
        self:LetGo()
        self:ReleaseBelly()
        self.Foe = nil
        self:Enter(JUNIPER_DOWN)
        self:SetSolid(SOLID_NONE)
        self:EmitSound("npc/antlion_guard/antlion_guard_die1.wav", 80, 140, 0.7)
        self:Heard("[Juniper flops over, knocked out]")
        timer.Simple(5, function() if IsValid(self) then self:Remove() end end)
    end
end

-- ------------------------------------------------------------------ her stomach (the BARNACLE_GIANT system)

function ENT:HasCapacityFor() return true end
function ENT:RegisterSwallowedVictim() end
function ENT:UnregisterSwallowedVictim() end
function ENT:OnVictimPunch() self:SetLastBumpTime(CurTime()) end

function ENT:Stomach()
    if IsValid(self.StomachEnt) then return self.StomachEnt end
    local stom = ents.Create("ent_tbmg_dragon_stomach")
    if not IsValid(stom) then return nil end
    stom:SetPos(stom:FindSafeChamberPos(self:GetPos()))
    stom:Spawn()
    stom:Activate()
    self.StomachEnt = stom
    return stom
end

function ENT:GetSpitOutTransform()
    return self:SafeSpot(), self:GetForward() * 200 + Vector(0, 0, 160)
end

--- punched out of the stomach: they are only as far as the throat
function ENT:OnVictimEscaped(ply)
    timer.Simple(0, function()
        if not IsValid(self) or not IsValid(ply) or not ply:Alive() then return end
        ply.BG_ImmuneUntil = 0
        if IsValid(self.Caught) or self:GetAct() == JUNIPER_DOWN or not self:Capture(ply) then return end
        ply:SetNoDraw(true)
        self:Enter(JUNIPER_THROAT)
        self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 80, 80)
        self:Heard("[Juniper chokes: somebody is stuck in her throat]")
        self:Say(ply, "Hrk! You're stuck in my throat! Wiggle!")
        if TBMG_SendGuide then
            TBMG_SendGuide(ply, "[Juniper] Stuck in her throat! Mash [CLICK], [E] or [SPACE] or she swallows you back down!")
        end
    end)
end

--- send the held one down to the stomach; false if it could not be done
function ENT:Swallow()
    local ent = self.Caught
    if not IsValid(ent) then return false end
    if ent:IsPlayer() then
        if not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()) then return false end
        local at = self:SafeSpot(ent)
        self:LetGo(at, Vector(0, 0, 0))
        ent.BG_ImmuneUntil = 0
        if not BARNACLE_GIANT.BeginGrab(ent, self) then return true end
        BARNACLE_GIANT.EnterEatenState(ent, self, self:Stomach(), 0)
    else
        self.Caught = nil
        self:SetTrappedVictim(NULL)
        ent:SetNoDraw(true)
        ent:SetPos(self:GetPos() + Vector(0, 0, 100))
        self.Gulped[ent] = CurTime() + 12          -- creatures get brought back up after a while
    end
    return true
end

function ENT:ReleaseBelly()
    for ent in pairs(self.Gulped) do
        if IsValid(ent) then
            ent:SetNoDraw(false)
            ent:SetNotSolid(false)
            ent.TBMG_VenusCaptured = nil
            ent:SetMoveType(ent.JunMoveType or MOVETYPE_STEP)
            ent:SetPos(self:SafeSpot(ent))
        end
        self.Gulped[ent] = nil
    end
    for _, ply in ipairs(player.GetAll()) do
        local st = BARNACLE_GIANT and BARNACLE_GIANT.GetSwallowState and BARNACLE_GIANT.GetSwallowState(ply)
        if st and st.barnacle == self then BARNACLE_GIANT.ReleaseVictim(ply, false, false) end
    end
end

function ENT:OnRemove()
    self:LetGo()
    self:ReleaseBelly()
    if IsValid(self.StomachEnt) then self.StomachEnt:Remove() end
end

-- ------------------------------------------------------------------ chatting

function ENT:Use(ply)
    if not (IsValid(ply) and ply:IsPlayer() and ply:Alive()) or not Free(ply) then return end
    local act = self:GetAct()
    if act ~= JUNIPER_IDLE and act ~= JUNIPER_TALK then return end
    if self.Foe == ply then return end
    self:Enter(JUNIPER_TALK)
    self.TalkWith = ply
    net.Start("TBMG_Juniper_Menu")
    net.WriteEntity(self)
    net.Send(ply)
end

net.Receive("TBMG_Juniper_Pick", function(_, ply)
    local self, pick = net.ReadEntity(), net.ReadUInt(2)
    if not (IsValid(self) and self:GetClass() == "ent_tbmg_juniper") then return end
    if self:GetAct() ~= JUNIPER_TALK or self.TalkWith ~= ply or ply:GetPos():DistToSqr(self:GetPos()) > 320 * 320 then return end

    if pick == 1 then
        self.Tip = (self.Tip or math.random(#TIPS)) % #TIPS + 1
        self:Say(ply, TIPS[self.Tip])
        self:SetStateStart(CurTime())
        net.Start("TBMG_Juniper_Menu")
        net.WriteEntity(self)
        net.Send(ply)
    elseif pick == 2 then
        if not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()) then
            ply:EmitSound("buttons/button10.wav", 74, 92)
            ply:ChatPrint("[Error] Creatures eating you is turned off. To turn it on, go into the context menu.")
            self:Enter(JUNIPER_IDLE)
        elseif not (ply:InVehicle()) and self:Capture(ply) then
            self:Enter(JUNIPER_POTION)
            self:Say(ply, "A tour? Sure. Bottoms up, little one.")
        end
    else
        self:Say(ply, "See you around.")
        self:Enter(JUNIPER_IDLE)
    end
end)

-- ------------------------------------------------------------------ moving

function ENT:StepToward(goal, speed, dt)
    local pos = self:GetPos()
    local dir = Vector(goal.x - pos.x, goal.y - pos.y, 0)
    local dist = dir:Length2D()
    if dist < 4 then return false end
    dir:Normalize()
    self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, dir:Angle().y, 260 * dt), 0))
    local step = math.min(dist, speed * dt)
    local nextPos = pos + dir * step
    local wall = util.TraceHull({ start = pos + Vector(0, 0, 40), endpos = nextPos + Vector(0, 0, 40),
        mins = Vector(-36, -36, 0), maxs = Vector(36, 36, 70), filter = { self, self.Foe }, mask = MASK_SOLID_BRUSHONLY })
    if wall.Hit then return false end
    local floor = util.TraceLine({ start = nextPos + Vector(0, 0, 40), endpos = nextPos - Vector(0, 0, 90),
        filter = self, mask = MASK_SOLID_BRUSHONLY })
    if not floor.Hit then return false end            -- not off a ledge
    self:SetPos(floor.HitPos)
    self:SetWalking(true)
    return true
end

function ENT:Think()
    local now = CurTime()
    local dt = math.min(0.1, now - (self.LastThink or now))
    self.LastThink = now
    local act, t = self:GetAct(), self:Elapsed()

    for ent, when in pairs(self.Gulped) do
        if not IsValid(ent) then
            self.Gulped[ent] = nil
        elseif now >= when and act == JUNIPER_IDLE then
            self.Gulped[ent] = nil
            ent:SetNoDraw(false)
            ent:SetNotSolid(false)
            ent.TBMG_VenusCaptured = nil
            ent:SetMoveType(ent.JunMoveType or MOVETYPE_STEP)
            ent:SetPos(self:SafeSpot(ent))
            self:Enter(JUNIPER_SPIT)
            act, t = JUNIPER_SPIT, 0
        end
    end

    if act == JUNIPER_DOWN or (TBMG_IsAIDisabled and TBMG_IsAIDisabled()) then
        self:NextThink(now + 0.2)
        return true
    end

    -- somebody she was holding is gone
    local caught = self.Caught
    if NEED[act] or act == JUNIPER_GULP or act == JUNIPER_POTION or act == JUNIPER_REGULP then
        if not Alive(caught) then
            self:LetGo()
            self:Enter(JUNIPER_IDLE)
            act, t = JUNIPER_IDLE, 0
        else
            self:FaceCamera()
        end
    end

    local foe = self.Foe
    if foe and (not Alive(foe) or now > (self.FoeUntil or 0) or foe:GetPos():DistToSqr(self:GetPos()) > 2200 * 2200) then
        self.Foe, foe = nil, nil
    end

    self:SetWalking(false)
    if act == JUNIPER_IDLE then
        if foe and Free(foe) then
            self:Enter(JUNIPER_CHASE)
        elseif self.Goal then
            if not self:StepToward(self.Goal, WALK, dt) then self.Goal = nil end
        elseif now >= (self.NextWander or 0) then
            self.NextWander = now + math.Rand(5, 11)
            local a, far = math.Rand(0, math.pi * 2), math.Rand(80, 260)
            self.Goal = self.Home + Vector(math.cos(a) * far, math.sin(a) * far, 0)
        end
    elseif act == JUNIPER_TALK then
        local ply = self.TalkWith
        if IsValid(ply) then
            local to = ply:GetPos() - self:GetPos()
            self:SetAngles(Angle(0, math.ApproachAngle(self:GetAngles().y, to:Angle().y, 180 * dt), 0))
        end
        if t > 20 or not Alive(ply) or ply:GetPos():DistToSqr(self:GetPos()) > 380 * 380 then self:Enter(JUNIPER_IDLE) end
    elseif act == JUNIPER_CHASE then
        self.Goal = nil
        if not (foe and Free(foe)) then
            self:Enter(JUNIPER_IDLE)
        elseif foe:GetPos():DistToSqr(self:GetPos()) <= REACH * REACH and math.abs(foe:GetPos().z - self:GetPos().z) < 140 then
            local to = foe:GetPos() - self:GetPos()
            self:SetAngles(Angle(0, to:Angle().y, 0))
            if now >= (self.NextAttack or 0) then
                self.NextAttack = now + 2.5
                if math.random() < 0.6 and self:Capture(foe) then
                    self:Enter(JUNIPER_HOLD)
                    self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 80, 90)
                    self:Heard("[Juniper snatches somebody up]")
                    if foe:IsPlayer() and TBMG_SendGuide then
                        TBMG_SendGuide(foe, "[Juniper] She's got you! Mash [CLICK], [E] or [SPACE] to squirm free!")
                    end
                else
                    self:Enter(JUNIPER_STOMP)
                end
            end
        else
            self:StepToward(foe:GetPos(), RUN, dt)
        end
    elseif act == JUNIPER_STOMP then
        if t >= 0.55 then
            local spot = self:LocalToWorld(JUNIPER_FOOT)
            self:EmitSound("physics/concrete/boulder_impact_hard" .. math.random(1, 4) .. ".wav", 85, 90)
            util.ScreenShake(spot, 6, 8, 0.6, 500)
            self:Heard("[BOOM: Juniper stomps]")
            if foe and Free(foe) and foe:GetPos():Distance(spot) < 90 and self:Capture(foe) then
                self:Enter(JUNIPER_PIN)
                self.LastStruggle = now
                if foe:IsPlayer() and TBMG_SendGuide then
                    TBMG_SendGuide(foe, "[Juniper] Under her foot! Wriggle (CLICK / E / SPACE) before she sits down!")
                end
            else
                self:Enter(JUNIPER_CHASE)
            end
        end
    elseif act == JUNIPER_HOLD then
        caught:SetPos(self:LocalToWorld(JUNIPER_HAND) - Vector(0, 0, caught:IsPlayer() and 40 or 36))
        if now >= (self.NextLick or 0) then
            self.NextLick = now + 1.7
            self:SetLickAt(now)
            self:EmitSound("npc/barnacle/barnacle_digesting" .. math.random(1, 2) .. ".wav", 68, 130, 0.6)
            self:Heard("[Juniper slurps: a big friendly lick]", "lick")
        end
        if t >= HOLD_TIME then
            if caught:IsPlayer() and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerEatingEnabled()) then
                self:LetGo()
                self:Forgive(caught)
                self:Enter(JUNIPER_IDLE)
            else
                self:Enter(JUNIPER_GULP)
                self:EmitSound("npc/barnacle/barnacle_gulp1.wav", 85, 85)
                self:Heard("[Juniper swallows: GULP]")
            end
        end
    elseif act == JUNIPER_GULP then
        local up = math.Clamp((t - 0.2) / 0.5, 0, 1)
        caught:SetPos(self:LocalToWorld(LerpVector(up, JUNIPER_HAND, JUNIPER_MOUTH)) - Vector(0, 0, 40))
        if t >= 0.76 then caught:SetNoDraw(true) end            -- her mouth shuts over them
        if t >= 1.8 then
            self:Forgive(caught)
            if not self:Swallow() then self:LetGo() end
            self:Enter(JUNIPER_IDLE)
        end
    elseif act == JUNIPER_PIN then
        caught:SetNoDraw(true)                                  -- the client lays a copy of them down under the foot
        caught:SetPos(self:LocalToWorld(JUNIPER_FOOT))
        if now - (self.LastStruggle or now) >= PIN_STILL then
            self:Enter(JUNIPER_SIT)
            self:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 85, 70)
            util.ScreenShake(self:GetPos(), 8, 8, 0.7, 500)
            self:Heard("[WHUMP: Juniper sits down]")
            self:Say(caught:IsPlayer() and caught or nil, "Comfy. Stay put a while.")
        end
    elseif act == JUNIPER_SIT then
        caught:SetPos(self:GetPos() + Vector(0, 0, 2))
        caught:SetNoDraw(t > 0.4)
        if t >= SIT_TIME then
            self:LetGo()
            self:Forgive(caught)
            self:Enter(JUNIPER_IDLE)
        end
    elseif act == JUNIPER_THROAT then
        caught:SetPos(self:LocalToWorld(JUNIPER_NECK) - Vector(0, 0, 40))
        if t >= THROAT_TIME then                                    -- too slow: back down they go
            self:Enter(JUNIPER_REGULP)
            self:Say(caught:IsPlayer() and caught or nil, "Gulp. Back down you go.")
        end
    elseif act == JUNIPER_REGULP then
        caught:SetPos(self:LocalToWorld(JUNIPER_NECK) - Vector(0, 0, 40))
        if t >= 0.45 and self.Regulped ~= self:GetStateStart() then
            self.Regulped = self:GetStateStart()
            self:EmitSound("npc/barnacle/barnacle_gulp2.wav", 85, 75)
            self:Heard("[GULP: Juniper swallows you back down]")
        end
        if t >= 1.35 then
            self:Forgive(caught)
            if not self:Swallow() then self:LetGo() end
            self:Enter(JUNIPER_IDLE)
        end
    elseif act == JUNIPER_SPIT then
        if t >= 0.6 and IsValid(self.Caught) then
            local c = self.Caught
            self:LetGo(self:SafeSpot(c), self:GetForward() * 320 + Vector(0, 0, 200))
            self:Forgive(c)
            self:EmitSound("npc/barnacle/barnacle_bark1.wav", 85, 80)
            self:Heard("[BLECH: Juniper coughs somebody up]")
            if c:IsPlayer() then self:Say(c, "Bleh! There. Good as new.") end
        end
        if t >= 1.2 then self:Enter(JUNIPER_IDLE) end
    elseif act == JUNIPER_POTION then
        local ply = caught
        caught:SetPos(self:LocalToWorld(JUNIPER_HAND) - Vector(0, 0, 40 * ply:GetModelScale()))
        if t >= 1.4 and not self.Poured then
            self.Poured = true
            ply:SetModelScale(0.2, 1.4)
            self:EmitSound("ambient/water/water_splash1.wav", 70, 140, 0.7)
            self:EmitSound("items/suitchargeok1.wav", 70, 140, 0.6)
            self:Heard("[Potion pouring and fizzing]")
        end
        if t >= 3.3 and t < 4.4 then
            local up = math.Clamp((t - 3.5) / 0.6, 0, 1)
            caught:SetPos(self:LocalToWorld(LerpVector(up, JUNIPER_HAND, JUNIPER_MOUTH)) - Vector(0, 0, 8))
            if t >= 4.15 then caught:SetNoDraw(true) end
        end
        if t >= 4.4 then
            self.Poured = nil
            self:LetGo(self:SafeSpot(ply), Vector(0, 0, 0))
            local tour = ents.Create("ent_tbmg_dragon_insides")
            if IsValid(tour) then
                tour:SetPos(tour:FindSpot(self:GetPos()))
                tour:Spawn()
                tour:Activate()
                tour:Take(ply, self)
            else
                ply:SetModelScale(1, 0)
            end
            self:Enter(JUNIPER_IDLE)
        end
    end

    self:NextThink(now)
    return true
end
