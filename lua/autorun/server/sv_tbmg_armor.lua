--[[ Suit 2 (see autorun/sh_tbmg_armor.lua): putting a vest on, soaking up damage, breaking. ]]

if not SERVER then return end

local A = TBMG_ARMOR

-- what a vest does not stop
local NOT_SOAKED = bit.bor(DMG_FALL, DMG_DROWN, DMG_DROWNRECOVER or 0, DMG_POISON, DMG_RADIATION, DMG_NERVEGAS, DMG_ACID, DMG_PARALYZE or 0)

--- put a fresh set of armour (a tier: light, medium, medium2, heavy, juggernaut) on somebody
function A.Put(ply, tier)
    local info = A.VESTS[tier]
    if not (IsValid(ply) and ply:IsPlayer() and ply:Alive()) or not info then return false end
    local maxVal = A.MaxOf(tier)
    if TBMG_SYNC then TBMG_SYNC.SetSuit2(ply, maxVal, maxVal, tier) end
    -- putting armor on also gives the regular suit its 200 armor
    if not ply:IsSuitEquipped() then ply:EquipSuit() end
    ply:SetMaxArmor(200)
    ply:SetArmor(200)
    if info.health and info.health > 0 then
        ply:SetMaxHealth(info.health)
        ply:SetHealth(info.health)
        ply.TBMG_ArmorHealthBoost = true
    end
    ply:EmitSound("items/ammo_pickup.wav", 70, info.soakAll and 72 or 90)
    return true
end

--- take it off them without a trace (death, respawn)
function A.Clear(ply)
    if not IsValid(ply) then return end
    if TBMG_SYNC then TBMG_SYNC.SetSuit2(ply, 0, 0, "") end
end

local function ResetArmorOnSpawn(ply)
    A.Clear(ply)
    if IsValid(ply) and ply.TBMG_ArmorHealthBoost then
        ply.TBMG_ArmorHealthBoost = nil
        ply:SetMaxHealth(100)
    end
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
    if left <= 0 then return end
    local info = A.VESTS[A.Style(ply)]
    local soakAll = info and info.soakAll == true
    if (not soakAll) and dmg:IsDamageType(NOT_SOAKED) then return end
    local hit = dmg:GetDamage()
    if hit <= 0 then return end
    local absorb = (info and info.absorb) or A.ABSORB
    local soaked = math.min(left, hit * absorb)
    local remainder = hit - soaked
    dmg:SetDamage(remainder)
    left = left - soaked
    if left < 0.5 then
        A.Break(ply)
    else
        if TBMG_SYNC then TBMG_SYNC.SetSuit2(ply, math.ceil(left), A.Max(ply), A.Style(ply)) end
        ply:EmitSound("physics/metal/metal_solid_impact_bullet" .. math.random(1, 4) .. ".wav", 62, soakAll and 105 or 130, 0.6)
    end
    if remainder <= 0 then return true end
end)

hook.Add("PlayerSpawn", "TBMG_Armor_Fresh", ResetArmorOnSpawn)
hook.Add("PlayerDeath", "TBMG_Armor_Fresh", A.Clear)
hook.Add("PlayerDisconnected", "TBMG_Armor_Fresh", A.Clear)
