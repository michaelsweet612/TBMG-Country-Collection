AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- TBMG DEDICATED SHOPKEEPER BUILDING (`ent_tbmg_shop_building`)
--   • Spawns automatically around every Shopkeeper NPC:
--       - shop_normal        ("TBMG GENERAL STORE")
--       - shop_computer      ("TBMG COMPUTER & TECH")
--       - shop_detonate      ("TBMG DETONATE & BLAST")
--       - shop_sketchy       ("??? BACK-ALLEY GOODS")
--       - gun_dealer         ("TBMG ARMORY & GUNS")
--       - sketchy_gun_dealer ("BLACK MARKET ARMS")
--   • Real frozen VPhysics collision for front counter, back wall, side walls,
--     and roof so players & bullets collide naturally with the building while
--     the open storefront lets customers walk up and press [E] to shop!
-- ============================================================================

local PRECACHE_MODELS = {
    "models/hunter/blocks/cube025x025x025.mdl",
    "models/hunter/plates/plate2x3.mdl",
    "models/hunter/plates/plate3x3.mdl",
    "models/props_lab/monitor02.mdl",
    "models/props_lab/harddrive02.mdl",
    "models/props_c17/computer01_keyboard.mdl",
    "models/props_c17/oildrum001_explosive.mdl",
    "models/items/item_item_crate.mdl",
    "models/items/boxmrounds.mdl",
    "models/props_c17/briefcase001a.mdl",
    "models/props_lab/desklamp01.mdl",
    "models/props_junk/garbage_coffeemug001a.mdl",
    "models/weapons/w_c4_planted.mdl",
    "models/weapons/w_smg1.mdl",
    "models/weapons/w_rif_ak47.mdl",
    "models/weapons/w_pistol.mdl",
}
for i = 1, #PRECACHE_MODELS do
    util.PrecacheModel(PRECACHE_MODELS[i])
end

function ENT:CreateSolidCollider(localPos, localAng, mdl)
    local p = ents.Create("prop_physics")
    if not IsValid(p) then return nil end
    local wPos, wAng = LocalToWorld(localPos, localAng, self:GetPos(), self:GetAngles())
    p:SetModel(mdl)
    p:SetPos(wPos)
    p:SetAngles(wAng)
    p:Spawn()
    p:Activate()
    p:SetNoDraw(true)
    p:DrawShadow(false)
    p:SetCollisionGroup(COLLISION_GROUP_NONE)
    p.DoNotDuplicate = true
    p.TBMG_ShopColliderOwner = self
    local phys = p:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(false)
        phys:SetMaterial("concrete")
        phys:Sleep()
    end
    self.ColliderParts[#self.ColliderParts + 1] = p
    return p
end

function ENT:Initialize()
    self.PrintName     = "TBMG Shop Building"
    self.ColliderParts = {}

    self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
    -- Solid front counter physics box (local +X is storefront front!)
    -- Counter sits from X = 26..50, Y = -66..66, Z = 0..42
    self:PhysicsInitBox(Vector(24, -68, 0), Vector(52, 68, 42))
    self:SetSolid(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-72, -78, 0), Vector(68, 78, 136))
    self:SetUseType(SIMPLE_USE)
    self:DrawShadow(true)

    -- Snap cleanly to floor
    local gTr = util.TraceLine({
        start  = self:GetPos() + Vector(0, 0, 56),
        endpos = self:GetPos() - Vector(0, 0, 260),
        filter = function(e) return e ~= self and not e:IsPlayer() and not e:IsNPC() end,
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if gTr.Hit and not gTr.StartSolid then
        self:SetPos(gTr.HitPos)
    end

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(false)
        phys:SetMaterial("wood")
        phys:SetPos(self:GetPos())
        phys:SetAngles(self:GetAngles())
        phys:Wake()
    end

    -- Build lightweight frozen solid walls & roof (`plate2x3.mdl` ~ 95 x 142 x 3, `plate3x3.mdl` ~ 142 x 142 x 3)
    -- Back wall (X = -68, vertical along Y, height ~114)
    self:CreateSolidCollider(Vector(-68, 0, 62), Angle(90, 0, 0), "models/hunter/plates/plate2x3.mdl")
    -- Left wall (Y = -74, vertical along X)
    self:CreateSolidCollider(Vector(-10, -74, 62), Angle(90, 90, 0), "models/hunter/plates/plate2x3.mdl")
    -- Right wall (Y = +74, vertical along X)
    self:CreateSolidCollider(Vector(-10,  74, 62), Angle(90, 90, 0), "models/hunter/plates/plate2x3.mdl")
    -- Roof slab (Z = 114, flat horizontal)
    self:CreateSolidCollider(Vector(-4, 0, 114), Angle(0, 0, 0), "models/hunter/plates/plate3x3.mdl")
end

function ENT:Use(activator)
    if not IsValid(activator) or not activator:IsPlayer() then return end
    local keeper = self:GetShopkeeper()
    if IsValid(keeper) and keeper:Health() > 0 then
        if TBMG_CIVILIANS and TBMG_CIVILIANS.OpenShopMenuForDealer then
            TBMG_CIVILIANS.OpenShopMenuForDealer(activator, keeper)
        end
    else
        if TBMG_NotifyEvent then
            TBMG_NotifyEvent(activator, "[TBMG Shop] This shop is currently unmanned (the shopkeeper left or was defeated).")
        end
    end
end

function ENT:OnRemove()
    if self.ColliderParts then
        for i = 1, #self.ColliderParts do
            local p = self.ColliderParts[i]
            if IsValid(p) then p:Remove() end
        end
        self.ColliderParts = nil
    end
    local keeper = self:GetShopkeeper()
    if IsValid(keeper) and keeper.TBMG_ShopBuilding == self then
        keeper.TBMG_ShopBuilding = nil
    end
end
