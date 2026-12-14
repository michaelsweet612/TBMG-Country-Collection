AddCSLuaFile()

-- The Fire Baba's fireball: one slow, glowing red-orange ball with a yellow heart.

ENT.Type        = "anim"
ENT.Base        = "base_anim"
ENT.PrintName   = "Fire Baba Fireball"
ENT.Spawnable   = false
ENT.RenderGroup = RENDERGROUP_TRANSLUCENT

local SPEED    = 400
local LIFE     = 2.2
local HULL     = 7
local HIT_SIZE = 62
local DAMAGE   = 22

if SERVER then
    function ENT:Initialize()
        self:SetModel("models/hunter/misc/sphere025x025.mdl")
        self:SetMoveType(MOVETYPE_NONE)
        self:SetSolid(SOLID_NONE)
        self:DrawShadow(false)
        self.DieAt    = CurTime() + LIFE
        self.LastMove = CurTime()
        self.Dir      = self.Dir or self:GetForward()
    end

    function ENT:Launch(baba, dir)
        self.Baba = baba
        self.Dir  = dir
    end

    function ENT:Burst(hitPos)
        if self.Done then return end
        self.Done = true
        local baba = IsValid(self.Baba) and self.Baba or nil

        local ed = EffectData()
        ed:SetOrigin(hitPos)
        ed:SetScale(1.1)
        util.Effect("ManhackSparks", ed, true, true)
        self:EmitSound("ambient/fire/ignite.wav", 85, math.random(96, 112), 0.9, CHAN_AUTO)

        for _, vic in ipairs(ents.FindInSphere(hitPos, HIT_SIZE)) do
            if IsValid(vic) and vic ~= baba and vic ~= self and not (baba and vic == baba.Bullseye) then
                if (vic:IsPlayer() and vic:Alive()) or (TBMG_IsNPC and TBMG_IsNPC(vic) and vic:Health() > 0) then
                    local dmg = DamageInfo()
                    dmg:SetDamage(DAMAGE)
                    dmg:SetDamageType(DMG_BURN)
                    dmg:SetAttacker(baba or self)
                    dmg:SetInflictor(self)
                    dmg:SetDamagePosition(hitPos)
                    vic:TakeDamageInfo(dmg)
                    if not vic:IsPlayer() or vic:Alive() then
                        vic:Ignite(2.2)
                    end
                end
            end
        end
        self:Remove()
    end

    function ENT:Think()
        if self.Done then return end
        local now = CurTime()
        local dt = math.min(now - self.LastMove, 0.1)
        self.LastMove = now

        local from = self:GetPos()
        local to = from + self.Dir * (SPEED * dt)
        local me, baba = self, self.Baba
        local bull = IsValid(baba) and baba.Bullseye or nil
        local tr = util.TraceHull({
            start  = from,
            endpos = to,
            mins   = Vector(-HULL, -HULL, -HULL),
            maxs   = Vector(HULL, HULL, HULL),
            mask   = MASK_SHOT,
            filter = function(e) return e ~= me and e ~= baba and e ~= bull end,
        })
        if tr.Hit then
            self:Burst(tr.HitPos)
            return
        end
        self:SetPos(to)
        if now >= self.DieAt then
            self:Remove()
            return
        end
        self:NextThink(now)
        return true
    end

    return
end

local BallMat = Material("sprites/sent_ball")
local GlowMat = Material("sprites/light_glow02_add")
local TAIL = 7

function ENT:Initialize()
    self:SetRenderBounds(Vector(-64, -64, -64), Vector(64, 64, 64))
    self.Tail = {}
end

function ENT:Draw()
end

function ENT:DrawTranslucent()
    local pos = self:GetPos()
    local now = CurTime()
    local tail = self.Tail
    if now >= (self.NextTail or 0) then
        self.NextTail = now + 0.025
        table.insert(tail, 1, pos)
        tail[TAIL + 1] = nil
    end

    local flick = 1 + math.sin(now * 40) * 0.08

    render.SetMaterial(BallMat)
    for i = #tail, 1, -1 do
        local k = 1 - i / (TAIL + 1)
        render.DrawSprite(tail[i], 22 * k, 22 * k, Color(215, 40, 12, 190 * k))
    end

    render.SetMaterial(GlowMat)
    render.DrawSprite(pos, 62 * flick, 62 * flick, Color(255, 70, 20, 255))

    render.SetMaterial(BallMat)
    render.DrawSprite(pos, 27 * flick, 27 * flick, Color(225, 38, 8, 250))
    render.DrawSprite(pos, 19 * flick, 19 * flick, Color(255, 105, 15, 250))
    render.DrawSprite(pos, 10, 10, Color(255, 224, 80, 255))

    local dl = DynamicLight(self:EntIndex())
    if dl then
        dl.pos = pos
        dl.r, dl.g, dl.b = 255, 110, 35
        dl.brightness = 2
        dl.size = 170
        dl.decay = 1000
        dl.dietime = now + 0.1
    end
end
