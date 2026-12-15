--[[ Suit 2 (see autorun/sh_tbmg_armor.lua): putting a vest on, soaking up damage, breaking. ]]

if not SERVER then return end

local A = TBMG_ARMOR

-- what a vest does not stop
local NOT_SOAKED = bit.bor(DMG_FALL, DMG_DROWN, DMG_DROWNRECOVER or 0, DMG_POISON, DMG_RADIATION, DMG_NERVEGAS, DMG_ACID, DMG_PARALYZE or 0)

--- put a fresh set of armour (a tier: light, medium, medium2, heavy) on somebody
function A.Put(ply, tier)
    if not (IsValid(ply) and ply:IsPlayer() and ply:Alive()) or not A.VESTS[tier] then return false end
    ply:SetNWInt("TBMG_Suit2", A.MaxOf(tier))
    ply:SetNWInt("TBMG_Suit2Max", A.MaxOf(tier))
    ply:SetNWString("TBMG_Suit2Style", tier)
    ply:EmitSound("items/ammo_pickup.wav", 70, 90)
    return true
end

--- take it off them without a trace (death, respawn)
function A.Clear(ply)
    if not IsValid(ply) then return end
    ply:SetNWInt("TBMG_Suit2", 0)
    ply:SetNWInt("TBMG_Suit2Max", 0)
    ply:SetNWString("TBMG_Suit2Style", "")
end

--- used up: it falls off, tumbles about for a few seconds and goes
function A.Break(ply)
    local style = A.Style(ply)
    A.Clear(ply)
    local info = A.VESTS[style]
    if not info then return end
    ply:EmitSound("physics/metal/metal_box_break1.wav", 74, 120)
    if ply.ChatPrint then ply:ChatPrint("Your armor is torn up. It falls off.") end
    local vest = ents.Create(info.class)
    if not IsValid(vest) then return end
    vest:SetPos(ply:GetPos() + Vector(0, 0, 44))
    vest:SetAngles(Angle(0, ply:EyeAngles().y, 0))
    vest:Spawn()
    vest:BecomeBroken(Vector(math.Rand(-60, 60), math.Rand(-60, 60), 140))
end

hook.Add("EntityTakeDamage", "TBMG_Armor_Suit2", function(ply, dmg)
    if not (IsValid(ply) and ply:IsPlayer()) then return end
    local left = A.Get(ply)
    if left <= 0 or dmg:IsDamageType(NOT_SOAKED) then return end
    local hit = dmg:GetDamage()
    if hit <= 0 then return end
    local soaked = math.min(left, hit * A.ABSORB)
    dmg:SetDamage(hit - soaked)
    left = left - soaked
    if left < 0.5 then
        A.Break(ply)
    else
        ply:SetNWInt("TBMG_Suit2", math.ceil(left))
        ply:EmitSound("physics/metal/metal_solid_impact_bullet" .. math.random(1, 4) .. ".wav", 62, 130, 0.6)
    end
end)

hook.Add("PlayerSpawn", "TBMG_Armor_Fresh", A.Clear)
hook.Add("PlayerDeath", "TBMG_Armor_Fresh", A.Clear)
hook.Add("PlayerDisconnected", "TBMG_Armor_Fresh", A.Clear)

-- the HEV suit gives 200 armor (on spawn, and when you pick the suit up)
local function SuitArmor(ply)
    if not (IsValid(ply) and ply:Alive() and ply:IsSuitEquipped()) then return end
    ply:SetMaxArmor(200)
    ply:SetArmor(200)
end
hook.Add("PlayerSpawn", "TBMG_Suit200", function(ply) timer.Simple(0.2, function() SuitArmor(ply) end) end)
hook.Add("PlayerCanPickupItem", "TBMG_Suit200", function(ply, item)
    if IsValid(item) and item:GetClass() == "item_suit" then timer.Simple(0.2, function() SuitArmor(ply) end) end
end)
