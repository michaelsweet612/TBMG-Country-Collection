AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

util.AddNetworkString("TBMG_Juniper_Tiny")

local I = TBMG_INSIDES
local RIDE_TIME = { 2.4, 1.8 }

--- Walk, jump and look as something a fifth your size (or go back to normal).
local function Shrink(ply, on)
    if on then
        local walk, run, jump = TBMG_SLOW.Normal(ply)
        ply.TBMG_Big = ply.TBMG_Big or { walk = walk, run = run, jump = jump, step = ply:GetStepSize() }
        ply:SetModelScale(I.TINY, 0)
        ply:SetHull(Vector(-3.2, -3.2, 0), Vector(3.2, 3.2, 14.4))
        ply:SetHullDuck(Vector(-3.2, -3.2, 0), Vector(3.2, 3.2, 7.2))
        ply:SetViewOffset(Vector(0, 0, 12.8))
        ply:SetViewOffsetDucked(Vector(0, 0, 5.6))
        ply:SetStepSize(4)
        ply:SetWalkSpeed(62)
        ply:SetRunSpeed(105)
        ply:SetJumpPower(105)
    else
        local b = ply.TBMG_Big or { walk = 200, run = 400, jump = 200, step = 18 }
        ply.TBMG_Big = nil
        ply:SetModelScale(1, 0)
        ply:ResetHull()
        ply:SetViewOffset(Vector(0, 0, 64))
        ply:SetViewOffsetDucked(Vector(0, 0, 28))
        ply:SetStepSize(b.step)
        ply:SetWalkSpeed(b.walk)
        ply:SetRunSpeed(b.run)
        ply:SetJumpPower(b.jump)
    end
    ply:SetNWBool("TBMG_InDragon", on)
    net.Start("TBMG_Juniper_Tiny")
    net.WriteBool(on)
    net.Send(ply)
end

--- a stretch of open sky tall enough for all three rooms
function ENT:FindSpot(near)
    local tries = { near }
    for _, sp in ipairs(ents.FindByClass("info_player_start")) do tries[#tries + 1] = sp:GetPos() end
    for _, base in ipairs(tries) do
        for _, height in ipairs({ 1900, 1300, 900, 700 }) do
            for _, off in ipairs({ Vector(0, 0, 0), Vector(600, 0, 0), Vector(-600, 0, 0), Vector(0, 600, 0), Vector(0, -600, 0),
                Vector(900, 900, 0), Vector(-900, -900, 0) }) do
                local at = base + off + Vector(0, 0, height)
                local mins, maxs = Vector(-20, -110, -540), Vector(250, 170, 60)
                if util.IsInWorld(at + mins) and util.IsInWorld(at + maxs) and util.IsInWorld(at) then
                    local tr = util.TraceHull({ start = at, endpos = at, mins = mins, maxs = maxs, mask = MASK_SOLID })
                    local taken = false
                    for _, other in ipairs(ents.FindByClass("ent_tbmg_dragon_insides")) do
                        if other ~= self and other:GetPos():DistToSqr(at) < 700 * 700 then taken = true end
                    end
                    if not tr.Hit and not tr.StartSolid and not taken then return at end
                end
            end
        end
    end
    return near + Vector(0, 0, 1200)
end

local function Slab(self, mins, maxs)
    local w = ents.Create("ent_tbmg_dragon_wall")
    if not IsValid(w) then return end
    local mid = (mins + maxs) * 0.5
    w:SetPos(self:GetPos() + mid)
    w:Spawn()
    w:SetCollisionBounds(mins - mid, maxs - mid)
    self.Walls[#self.Walls + 1] = w
end

--- floor, ceiling and four walls round a room
local function Box(self, room)
    local a, b, t = room.mins, room.maxs, 8
    Slab(self, Vector(a.x - t, a.y - t, a.z - t), Vector(b.x + t, b.y + t, a.z))
    Slab(self, Vector(a.x - t, a.y - t, b.z), Vector(b.x + t, b.y + t, b.z + t))
    Slab(self, Vector(a.x - t, a.y - t, a.z), Vector(a.x, b.y + t, b.z))
    Slab(self, Vector(b.x, a.y - t, a.z), Vector(b.x + t, b.y + t, b.z))
    Slab(self, Vector(a.x, a.y - t, a.z), Vector(b.x, a.y, b.z))
    Slab(self, Vector(a.x, b.y, a.z), Vector(b.x, b.y + t, b.z))
end

function ENT:Initialize()
    self:SetModel("models/hunter/blocks/cube05x05x05.mdl")
    self:SetSolid(SOLID_NONE)
    self:SetMoveType(MOVETYPE_NONE)
    self:DrawShadow(false)
    self.DoNotDuplicate, self.PhysgunDisabled = true, true
    self.Walls = {}
    self:SetRide(0)
    Box(self, I.Mouth)
    Box(self, I.Stomach)
    Box(self, I.Gut)
    Slab(self, I.Block.mins, I.Block.maxs)
end

--- the visitor comes in by the front of her mouth
function ENT:Take(ply, dragon)
    self:SetVisitor(ply)
    self.Dragon = dragon
    ply.TBMG_Insides = self
    ply.TBMG_PopAt = ply:GetPos()
    self.Since = CurTime() + 1.5
    Shrink(ply, true)
    ply:SetMoveType(MOVETYPE_WALK)
    ply:SetVelocity(-ply:GetVelocity())
    ply:SetPos(self:GetPos() + I.Start)
    ply:SetEyeAngles(Angle(0, 0, 0))
    ply:ChatPrint("Juniper: This is my mouth. The way down is at the back. (Press R any time to get out.)")
end

--- out they pop, their own size again, beside her
function ENT:PopOut(quiet)
    local ply = self:GetVisitor()
    self:SetVisitor(NULL)
    if IsValid(ply) then
        ply.TBMG_Insides = nil
        Shrink(ply, false)
        if ply:Alive() then
            local d = self.Dragon
            local at = IsValid(d) and d:SafeSpot(ply) or (ply.TBMG_PopAt or self:GetPos() - Vector(0, 0, 1000))
            ply:SetMoveType(MOVETYPE_WALK)
            ply:SetVelocity(-ply:GetVelocity())
            ply:SetPos(at)
            ply:SetVelocity(Vector(0, 0, 200))
            if not quiet then
                local ed = EffectData()
                ed:SetOrigin(at + Vector(0, 0, 40))
                util.Effect("cball_explode", ed, true, true)
                ply:EmitSound("garrysmod/balloon_pop_cute.wav", 80, 100)
                ply:ChatPrint("*POP!* Back outside, good as new.")
            end
        end
    end
    self:Remove()
end

function ENT:OnRemove()
    local ply = self:GetVisitor()
    if IsValid(ply) then
        ply.TBMG_Insides = nil
        Shrink(ply, false)
        local d = self.Dragon
        if ply:Alive() then ply:SetMoveType(MOVETYPE_WALK) ply:SetPos(IsValid(d) and d:GetPos() + Vector(0, 0, 170) or ply:GetPos()) end
    end
    for _, w in ipairs(self.Walls or {}) do
        if IsValid(w) then w:Remove() end
    end
end

local function Curve(a, b, c, t)
    return LerpVector(t, LerpVector(t, a, b), LerpVector(t, b, c))
end

function ENT:Think()
    local now = CurTime()
    local ply = self:GetVisitor()
    if not IsValid(ply) or not ply:Alive() then
        self:PopOut(true)
        return
    end
    local base = self:GetPos()
    local at = ply:GetPos() - base
    local ride = self:GetRide()

    if ply:KeyDown(IN_RELOAD) and now > (self.Since or 0) then
        self:PopOut()
        return
    end

    if ride == 0 then
        local mouth, stom, gut = I.Mouth, I.Stomach, I.Gut
        if at.z > mouth.mins.z - 20 and at.x >= I.Throat and math.abs(at.y) < 20 then
            self:StartRide(1, ply, "[Gulp]")
        elseif at.z > stom.mins.z - 20 and at.z < stom.maxs.z and at.x >= I.ToGut and math.abs(at.y) < 30 then
            self:StartRide(2, ply, "[Gurgle]")
        elseif at.z < gut.maxs.z and ply:GetPos():Distance(base + I.GutEnd) < 16 then
            self:PopOut()
            return
        end
    else
        local t = math.Clamp((now - self:GetRideStart()) / RIDE_TIME[ride], 0, 1)
        local from = self.RideFrom
        local goal = ride == 1 and I.Drop or I.GutIn
        -- down through the back of the room, then across into the next one
        local mid = Vector(from.x + 46, 0, (from.z + goal.z) * 0.5)
        ply:SetPos(base + Curve(from, mid, goal + Vector(0, 0, 2), t * t * (3 - 2 * t)))
        if t >= 1 then
            self:SetRide(0)
            ply:SetMoveType(MOVETYPE_WALK)
            ply:SetVelocity(-ply:GetVelocity())
            if ride == 1 then
                ply:ChatPrint("Juniper: Welcome to the pantry. Carry on out the far end when you're done.")
            else
                ply:ChatPrint("Juniper: Long way round now. Follow it to the light.")
            end
        end
    end
    self:NextThink(now)
    return true
end

function ENT:StartRide(ride, ply, sound)
    self:SetRide(ride)
    self:SetRideStart(CurTime())
    self.RideFrom = ply:GetPos() - self:GetPos()
    ply:SetMoveType(MOVETYPE_NONE)
    ply:EmitSound("npc/barnacle/barnacle_gulp" .. ride .. ".wav", 75, 100)
    if BARNACLE_GIANT and BARNACLE_GIANT.EmitCaption then
        BARNACLE_GIANT.EmitCaption(ply, sound, 2, 0, "110,230,210", "juniper_ride", 0.5, ply)
    end
end

-- weapons stay put away inside, and R is only the way out
hook.Add("StartCommand", "TBMG_Juniper_Inside", function(ply, cmd)
    if not ply:GetNWBool("TBMG_InDragon", false) then return end
    cmd:RemoveKey(IN_ATTACK)
    cmd:RemoveKey(IN_ATTACK2)
end)

local function Gone(ply)
    local tour = IsValid(ply) and ply.TBMG_Insides
    if tour and IsValid(tour) then tour:PopOut(true) end
end
hook.Add("PlayerDeath", "TBMG_Juniper_Inside", Gone)
hook.Add("PlayerDisconnected", "TBMG_Juniper_Inside", Gone)
hook.Add("PlayerSpawn", "TBMG_Juniper_Inside", Gone)
hook.Add("PlayerNoClip", "TBMG_Juniper_Inside", function(ply, want)
    if want and ply:GetNWBool("TBMG_InDragon", false) then return false end
end)
