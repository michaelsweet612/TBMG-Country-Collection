AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- TBMG HOT DOG STAND ("50% OFF!! Originally $100 -> Now $20.99!!")
--   • Street hot dog cart with a GIANT rotating `models/food/hotdog.mdl` on top!
--   • Spawns a custom Hot Dog Vendor NPC behind the counter.
--   • Press [E] on the cart OR the vendor to open the custom Hot Dog Order Menu!
-- ============================================================================

util.PrecacheModel("models/food/hotdog.mdl")

local VENDOR_MODELS = {
    "models/humans/group01/male_02.mdl",
    "models/humans/group01/male_04.mdl",
    "models/humans/group01/male_07.mdl",
    "models/humans/group01/female_02.mdl",
}

function ENT:Initialize()
    self.PrintName     = "Hot Dog Stand"
    self.VendorNPC     = NULL
    self.VendorFled    = false
    self.NextCallout   = CurTime() + 4.0
    self.NextSelfServe = 0

    self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
    -- Real frozen VPhysics counter box (matches visual stainless-steel counter top at Z = 46.1)
    -- so purchased & self-serve VPhysics hot dogs sit SOLIDLY on top and NEVER fall through!
    self:PhysicsInitBox(Vector(-44, -27, 0), Vector(44, 27, 46.5))
    self:SetSolid(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-44, -27, 0), Vector(44, 27, 108))
    self:SetUseType(SIMPLE_USE)
    self:DrawShadow(true)
    self:SetVendorAvailable(false)

    local gTr = util.TraceLine({
        start  = self:GetPos() + Vector(0, 0, 48),
        endpos = self:GetPos() - Vector(0, 0, 220),
        filter = { self },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if gTr.Hit and not gTr.StartSolid then
        self:SetPos(gTr.HitPos)
    end

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(false)
        phys:SetMaterial("metal")
        phys:SetPos(self:GetPos())
        phys:SetAngles(self:GetAngles())
        phys:Wake()
    end

    self:SpawnVendorNPC()
end

function ENT:HasActiveVendor()
    if self.VendorFled then return false end
    return IsValid(self.VendorNPC) and not self.VendorNPC.IsDead and not self.VendorNPC.Panicking and self.VendorNPC:Health() > 0
end

function ENT:SpawnVendorNPC()
    if IsValid(self.VendorNPC) then return end
    local npc = ents.Create("ent_tbmg_hotdog_vendor")
    if not IsValid(npc) then return end

    local backPos = self:LocalToWorld(Vector(0, -45, 0))
    npc.InitialModel     = VENDOR_MODELS[math.random(1, #VENDOR_MODELS)]
    npc.TBMG_HotdogStand = self
    npc:SetPos(backPos)
    npc:SetAngles(Angle(0, self:GetAngles().y + 90, 0))
    npc:Spawn()
    npc:Activate()

    self.VendorNPC  = npc
    self.VendorFled = false
    self:SetVendorNPC(npc)
    self:SetVendorAvailable(true)
end

--- Called when someone shoots the Hot Dog Stand or attacks/kills the Vendor NPC:
---   • Vendor panics & flees, shutting down paid customer service (`VendorAvailable = false`)
---   • Witnessed Crime check: ONLY grants wanted stars if an MCPD officer/car actually watches!
function ENT:AbandonStand(attacker, reason)
    local wasActive = self:HasActiveVendor()
    self.VendorFled = true
    self:SetVendorAvailable(false)

    if wasActive and IsValid(self.VendorNPC) and not self.VendorNPC.IsDead and self.VendorNPC:Health() > 0 then
        if self.VendorNPC.StartPanicFlee then
            self.VendorNPC:StartPanicFlee(attacker)
        end
    end

    if IsValid(attacker) and attacker:IsPlayer() and attacker:Alive() then
        if wasActive and TBMG_NotifyEvent then
            TBMG_NotifyEvent(attacker, "[Hot Dog Stand] The vendor fled! You can no longer buy hot dogs — walk behind the counter and press [E] to make a FREE one yourself.")
        end
        if MCPD_POLICE and MCPD_POLICE.ReportWitnessedCrime then
            MCPD_POLICE.ReportWitnessedCrime(attacker, self, 2, "[MCPD] Police witnessed you shooting the Hot Dog Stand! (2 Stars)", 1450)
        end
    end
end

function ENT:OnTakeDamage(dmginfo)
    local dmg = dmginfo:GetDamage()
    if dmg <= 0 then return end
    local ed = EffectData()
    ed:SetOrigin(dmginfo:GetDamagePosition())
    ed:SetNormal(Vector(0, 0, 1))
    util.Effect("MetalSpark", ed, true, true)
    self:EmitSound("physics/metal/metal_box_impact_bullet" .. math.random(1, 3) .. ".wav", 78, math.random(95, 108), 0.85, CHAN_AUTO)
    self:AbandonStand(dmginfo:GetAttacker(), "stand_shot")
end

function ENT:OnRemove()
    if IsValid(self.VendorNPC) then
        self.VendorNPC:Remove()
        self.VendorNPC = NULL
    end
end

function ENT:OpenOrderMenuFor(ply)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
    if not self:HasActiveVendor() then
        if TBMG_SendNotice then
            TBMG_SendNotice(ply, "[Hot Dog Stand] No vendor! Walk BEHIND the counter and press [E] to make a FREE hot dog!", "255,195,75", 3.6)
        end
        return
    end
    local cash = (MCPD_POLICE and MCPD_POLICE.GetPlayerCash) and MCPD_POLICE.GetPlayerCash(ply) or (ply.MCPD_Cash or 5000)
    net.Start("TBMG_OpenHotdogMenu")
        net.WriteEntity(self)
        net.WriteInt(math.floor(cash), 32)
    net.Send(ply)
end

function ENT:Use(activator, caller)
    if not IsValid(activator) or not activator:IsPlayer() or not activator:Alive() then return end

    -- Sync VendorAvailable in case vendor died just before [E]
    if self:GetVendorAvailable() and not self:HasActiveVendor() then
        self.VendorFled = true
        self:SetVendorAvailable(false)
    end

    if self:HasActiveVendor() then
        self:OpenOrderMenuFor(activator)
        return
    end

    -- Stand is unmanned! Check if player walked around BEHIND the counter (`localPos.y <= -8`)
    local localPlyPos = self:WorldToLocal(activator:GetPos())
    if localPlyPos.y <= -8 then
        local now = CurTime()
        if now < (self.NextSelfServe or 0) then return end
        self.NextSelfServe = now + 1.15

        local dog = ents.Create("ent_tbmg_hotdog")
        if IsValid(dog) then
            local offX = math.Rand(-18, 18)
            local offY = math.Rand(-6, 10)
            dog:SetPos(self:LocalToWorld(Vector(offX, offY, 50.5)))
            dog:SetAngles(Angle(0, math.Rand(0, 360), 0))
            dog:Spawn()
            dog:Activate()
            local dphys = dog:GetPhysicsObject()
            if IsValid(dphys) then
                dphys:SetVelocity(Vector(0, 0, 4))
            end
        end
        self:EmitSound("ambient/fire/mtov_flame2.wav", 72, math.random(120, 138), 0.55, CHAN_AUTO)
        self:EmitSound("buttons/button14.wav", 72, 118, 0.75, CHAN_ITEM)
        if TBMG_SendNotice then
            TBMG_SendNotice(activator, "[Hot Dog Stand] Made a FREE self-serve Hot Dog on the counter! Press [E] on it to eat (+25 HP).", "120,255,150", 3.2)
        end
    else
        self:EmitSound("buttons/button10.wav", 72, 95, 0.65, CHAN_ITEM)
        if TBMG_SendNotice then
            TBMG_SendNotice(activator, "[Hot Dog Stand] Vendor is gone — purchases closed! Walk around BEHIND the counter and press [E] to make a FREE hot dog!", "255,185,75", 4.0)
        end
    end
end

function ENT:Think()
    local now = CurTime()
    if self:GetVendorAvailable() and not self:HasActiveVendor() then
        self.VendorFled = true
        self:SetVendorAvailable(false)
    end

    self:NextThink(now + 0.5)
    return true
end
