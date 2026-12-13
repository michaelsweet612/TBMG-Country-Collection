--[[===========================================================================
    Smoke and flames for damaged vehicles (stages set by
    sv_tbmg_vehicle_damage.lua): 1 smoking, 2 engine fire, 3 burnt-out wreck.
===========================================================================--]]

local CLASSES = {
    "ent_mcpd_apc", "ent_mcpd_cruiser", "ent_mcpd_semi", "ent_mcpd_suspect_car", "ent_mcpd_swat_van",
    "ent_tbmg_ambulance", "ent_tbmg_civilian_car", "ent_tbmg_coroner_van", "ent_tbmg_detective_car", "ent_tbmg_dot_truck",
    "ent_tbmg_firetruck", "ent_tbmg_taxi", "ent_tbmg_truck_driver", "ent_tbmg_van",
}

local hurt, sounds, emitter = {}, {}, nil

local function Hush(ent)
    if sounds[ent] then
        sounds[ent]:Stop()
        sounds[ent] = nil
    end
end

timer.Create("TBMG_VehicleSmoke_Find", 0.5, 0, function()
    local list, burning = {}, {}
    local eye = EyePos()
    for _, class in ipairs(CLASSES) do
        for _, ent in ipairs(ents.FindByClass(class)) do
            local stage = ent:GetNWInt("TBMG_DamageStage", 0)
            if stage > 0 and not ent:IsDormant() and ent:GetPos():DistToSqr(eye) < 16000000 then
                list[#list + 1] = ent
                if stage == 2 then
                    burning[ent] = true
                    if not sounds[ent] then
                        sounds[ent] = CreateSound(ent, "ambient/fire/fire_small_loop1.wav")
                        if sounds[ent] then sounds[ent]:PlayEx(0.6, 100) end
                    end
                end
            end
        end
    end
    for ent in pairs(sounds) do
        if not IsValid(ent) or not burning[ent] then Hush(ent) end
    end
    hurt = list
end)

-- where the engine is: just behind the nose (the semis point along x, everything else along y)
local function EnginePos(ent)
    local mins, maxs = ent:GetModelBounds()
    local z = mins.z + (maxs.z - mins.z) * 0.42
    if maxs.x - mins.x > maxs.y - mins.y then return ent:LocalToWorld(Vector(maxs.x - 28, 0, z)) end
    return ent:LocalToWorld(Vector(0, maxs.y - 28, z))
end

local function Puff(mat, pos, vel, life, size0, size1, alpha, shade)
    local p = emitter:Add(mat, pos)
    if not p then return end
    p:SetVelocity(vel)
    p:SetDieTime(life)
    p:SetStartAlpha(alpha)
    p:SetEndAlpha(0)
    p:SetStartSize(size0)
    p:SetEndSize(size1)
    p:SetRoll(math.Rand(0, 360))
    p:SetRollDelta(math.Rand(-0.8, 0.8))
    p:SetColor(shade, shade, shade)
    p:SetAirResistance(30)
    p:SetGravity(Vector(0, 0, 18))
end

local function Smoke(pos, vel, life, size0, size1, alpha, shade)
    Puff("particle/smokesprites_000" .. math.random(1, 9), pos, vel, life, size0, size1, alpha, shade)
end

hook.Add("Think", "TBMG_VehicleSmoke", function()
    if #hurt == 0 then return end
    local now = CurTime()
    for _, ent in ipairs(hurt) do
        if IsValid(ent) and now >= (ent.TBMG_NextPuff or 0) then
            local stage = ent:GetNWInt("TBMG_DamageStage", 0)
            ent.TBMG_NextPuff = now + (stage == 1 and 0.1 or 0.06)
            emitter = emitter or ParticleEmitter(EyePos())
            if emitter then
                local pos = EnginePos(ent)
                local drift = ent:GetVelocity() * 0.35
                local jitter = VectorRand() * 9
                jitter.z = 0
                if stage == 1 then
                    Smoke(pos + jitter, drift + Vector(0, 0, 45), 1.6, 6, 32, 110, math.random(130, 175))
                elseif stage == 2 then
                    Smoke(pos + jitter + Vector(0, 0, 14), drift + Vector(0, 0, 60), 2.2, 10, 48, 180, math.random(28, 55))
                    Puff("sprites/flamelet" .. math.random(1, 5), pos + jitter, drift + Vector(0, 0, 40), math.Rand(0.3, 0.55), 13, 3, 255, 255)
                    local light = DynamicLight(ent:EntIndex())
                    if light then
                        light.pos, light.r, light.g, light.b = pos + Vector(0, 0, 20), 255, 130, 40
                        light.brightness, light.size, light.decay, light.dietime = 2, math.random(180, 240), 900, now + 0.2
                    end
                else
                    Smoke(ent:WorldSpaceCenter() + VectorRand() * 26, Vector(0, 0, 40), 2.6, 12, 46, 120, math.random(20, 40))
                end
            end
        end
    end
end)
