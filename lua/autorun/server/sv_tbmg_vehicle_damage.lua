--[[===========================================================================
    TbMg vehicle damage: a hurt vehicle smokes, then its engine catches fire,
    the fire finishes it off and it blows up (a small car blast, nothing like
    the fuel tanker). The smoke and flames are cl_tbmg_vehicle_damage.lua.
    Stage (NWInt "TBMG_DamageStage"): 0 fine, 1 smoking, 2 on fire, 3 blown up.
===========================================================================--]]

TBMG_VEHDMG = TBMG_VEHDMG or {}

local SMOKE_AT    = 0.6     -- health left (fraction) when it starts smoking
local FIRE_AT     = 0.3     -- ... and when the engine catches fire
local BURN_TIME   = 9       -- seconds the fire takes to finish it off
local FUSE        = 2.5     -- seconds between being wrecked and the bang
local STEP        = 0.25

local CLASSES = {
    "ent_mcpd_apc", "ent_mcpd_cruiser", "ent_mcpd_semi", "ent_mcpd_suspect_car", "ent_mcpd_swat_van",
    "ent_tbmg_ambulance", "ent_tbmg_civilian_car", "ent_tbmg_coroner_van", "ent_tbmg_detective_car", "ent_tbmg_dot_truck",
    "ent_tbmg_firetruck", "ent_tbmg_taxi", "ent_tbmg_truck_driver", "ent_tbmg_van",
}
TBMG_VEHDMG.Classes = CLASSES

function TBMG_VEHDMG.Explode(ent)
    ent.TBMG_Blown = true
    ent.IsDestroyed = true
    ent:SetNWInt("TBMG_DamageStage", 3)

    local driver = ent.PlayerDriver
    if IsValid(driver) and driver:InVehicle() then driver:ExitVehicle() end

    local pos = ent:WorldSpaceCenter()
    local ed = EffectData()
    ed:SetOrigin(pos)
    ed:SetScale(1)
    util.Effect("Explosion", ed, true, true)
    sound.Play("ambient/explosions/explode_4.wav", pos, 90, 112, 0.9)
    util.BlastDamage(ent, ent, pos, 210, 55)

    local phys = ent:GetPhysicsObject()
    if IsValid(phys) then
        phys:EnableMotion(true)
        phys:Wake()
        phys:SetVelocity(phys:GetVelocity() + Vector(0, 0, 170))
    end
end

local function Burn(ent, amount)
    local dmg = DamageInfo()
    dmg:SetDamage(amount)
    dmg:SetDamageType(DMG_GENERIC)          -- DMG_BURN would be shrugged off by the fire truck
    dmg:SetAttacker(game.GetWorld())
    dmg:SetInflictor(game.GetWorld())
    dmg:SetDamagePosition(ent:GetPos())
    dmg:SetDamageForce(Vector(0, 0, 1))
    ent:TakeDamageInfo(dmg)
end

local function Check(ent, now)
    if ent.TBMG_Blown then return end
    if ent.Detonated then                   -- a fuel tanker does its own, much bigger, explosion
        ent.TBMG_Blown = true
        ent:SetNWInt("TBMG_DamageStage", 3)
        return
    end

    local max = ent:GetMaxHealth()
    if not max or max <= 0 then return end
    local left = ent:Health() / max
    local wrecked = ent.IsDestroyed or left <= 0

    local stage = 0
    if wrecked or left <= FIRE_AT then stage = 2 elseif left <= SMOKE_AT then stage = 1 end
    if ent:GetNWInt("TBMG_DamageStage", 0) ~= stage then
        ent:SetNWInt("TBMG_DamageStage", stage)
        local driver = ent.PlayerDriver
        if stage == 2 and IsValid(driver) then driver:ChatPrint("Your engine is on fire! Get out!") end
    end

    if wrecked then
        if ent:GetClass() == "ent_mcpd_apc" then return end      -- the APC blows itself up
        ent.TBMG_BlowAt = ent.TBMG_BlowAt or now + FUSE
        if now >= ent.TBMG_BlowAt then TBMG_VEHDMG.Explode(ent) end
    elseif stage == 2 then
        Burn(ent, max * FIRE_AT / BURN_TIME * STEP)
    end
end

timer.Create("TBMG_VehicleDamage", STEP, 0, function()
    if TBMG_BG and not TBMG_BG.On("vehicle_damage") then return end
    local now = CurTime()
    for _, class in ipairs(CLASSES) do
        for _, ent in ipairs(ents.FindByClass(class)) do
            if IsValid(ent) then Check(ent, now) end
        end
    end
end)
