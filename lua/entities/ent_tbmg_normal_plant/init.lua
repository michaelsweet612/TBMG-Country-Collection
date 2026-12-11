AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- NORMAL PLANT (Walk-In Stealth Hiding Bush!)
-- Allows players to hide inside from MCPD & all NPCs — UNLESS an officer/NPC
-- physically SAW you enter the bush (or you open fire from inside it)!
-- ============================================================================

local HIDE_RADIUS = 52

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
    local me = self
    local function floorFilter(e)
        return e ~= me and not e:IsPlayer() and not e:IsNPC()
    end
    for _, zOff in ipairs({ 64, 140, 240 }) do
        local tr = util.TraceLine({
            start  = Vector(pos.x, pos.y, pos.z + zOff),
            endpos = Vector(pos.x, pos.y, pos.z - 256),
            filter = floorFilter,
            mask   = MASK_SOLID,
        })
        if tr.Hit and not tr.StartSolid then
            self:SetPos(tr.HitPos)
            return
        end
    end
end

function ENT:Initialize()
    self.IsNormalPlant = true
    self.PrintName     = "Normal Plant"
    self.HiddenPlayers = {} -- [ply] = true

    -- Non-solid walk-through foliage bush (physgunnable via SOLID_BBOX + COLLISION_GROUP_IN_VEHICLE!)
    self:SetModel("models/props_foliage/shrub_01a.mdl")
    self:SetSolid(SOLID_BBOX)
    self:SetMoveType(MOVETYPE_NONE)
    self:SetCollisionBounds(Vector(-38, -38, 0), Vector(38, 38, 68))
    self:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE) -- Players walk right inside cleanly!
    self:DrawShadow(true)

    self:SnapToFloor()
    timer.Simple(0, function()
        if IsValid(self) then
            self:SnapToFloor()
        end
    end)
end

local function RevealPlayerInBush(ply, witnessList)
    ply.TBMG_BushExposedBy = ply.TBMG_BushExposedBy or {}
    for _, npc in ipairs(witnessList or {}) do
        if IsValid(npc) then
            ply.TBMG_BushExposedBy[npc] = true
        end
    end
end

function ENT:OnPlayerEnterBush(ply)
    self.HiddenPlayers[ply] = true
    ply.TBMG_ActiveBush = self
    ply.TBMG_BushExposedBy = {}

    -- Check which NPCs / MCPD officers physically SAW the player step into this bush!
    local witnesses = {}
    local plyPos = ply:GetPos()
    for _, ent in ipairs(ents.FindInSphere(plyPos, 1450)) do
        if IsValid(ent) and ent ~= self and ent ~= ply then
            local canWitness = (ent:IsNPC() and ent:Health() > 0 and not ent.BG_BullseyeOwner)
                or (ent.IsHostileFurry and not ent.IsDead)
            if canWitness then
                local saw = false
                if ent.Visible and ent:Visible(ply) then
                    -- Must actually be facing roughly toward the player OR already hunting them!
                    local toPly = (plyPos - ent:GetPos()):GetNormalized()
                    local facing = ent:GetForward():Dot(toPly) >= 0.25
                    local alreadyHunting = (ent.GetEnemy and ent:GetEnemy() == ply) or ent.IsHostileFurry
                    if facing or alreadyHunting then
                        saw = true
                    end
                end
                if saw then
                    witnesses[#witnesses + 1] = ent
                end
            end
        end
    end

    RevealPlayerInBush(ply, witnesses)
    ply:SetNWBool("TBMG_HiddenInBush", true)
    ply:EmitSound("player/footsteps/grass" .. math.random(1, 4) .. ".wav", 70, math.random(92, 108), 0.75, CHAN_AUTO)

    if #witnesses > 0 then
        if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[Normal Bush] You hid in the bush — but " .. #witnesses .. " unit(s) saw you!") end
    else
        if TBMG_NotifyEvent then TBMG_NotifyEvent(ply, "[Normal Bush] Hidden inside the bush!") end
    end
end

function ENT:OnPlayerLeaveBush(ply)
    self.HiddenPlayers[ply] = nil
    if IsValid(ply) and ply.TBMG_ActiveBush == self then
        ply.TBMG_ActiveBush = nil
        ply.TBMG_BushExposedBy = nil
        ply:SetNWBool("TBMG_HiddenInBush", false)
        ply:SetNoTarget(false)
    end
end

function ENT:OnRemove()
    for ply, _ in pairs(self.HiddenPlayers or {}) do
        self:OnPlayerLeaveBush(ply)
    end
end

-- Firing a gun from inside a bush immediately exposes your hiding spot to nearby NPCs!
hook.Add("EntityFireBullets", "TBMG_BushGunfireExpose", function(attacker)
    if not IsValid(attacker) or not attacker:IsPlayer() then return end
    if not attacker:GetNWBool("TBMG_HiddenInBush", false) then return end
    attacker.TBMG_BushExposedBy = attacker.TBMG_BushExposedBy or {}
    for _, npc in ipairs(ents.FindInSphere(attacker:GetPos(), 1400)) do
        if IsValid(npc) and npc:IsNPC() and npc:Health() > 0 then
            attacker.TBMG_BushExposedBy[npc] = true
        end
    end
    attacker:SetNoTarget(false)
end)

function ENT:Think()
    local now = CurTime()
    local pos = self:GetPos()
    local r2  = HIDE_RADIUS * HIDE_RADIUS

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) then
            local inside = ply:Alive()
                and not (BARNACLE_GIANT and BARNACLE_GIANT.IsPlayerSwallowed(ply))
                and Vector(ply:GetPos().x - pos.x, ply:GetPos().y - pos.y, 0):LengthSqr() <= r2
                and math.abs(ply:GetPos().z - pos.z) <= 58

            if inside then
                if not self.HiddenPlayers[ply] then
                    self:OnPlayerEnterBush(ply)
                end

                -- Any NPC who did NOT witness you entering loses enemy lock cleanly!
                local exposed = ply.TBMG_BushExposedBy or {}
                local anyWitnessAlive = false
                for npc, _ in pairs(exposed) do
                    if IsValid(npc) and ((npc:IsNPC() and npc:Health() > 0) or (npc.IsHostileFurry and not npc.IsDead)) then
                        anyWitnessAlive = true
                    else
                        exposed[npc] = nil
                    end
                end

                ply:SetNoTarget(not anyWitnessAlive)
                for _, npc in ipairs(ents.FindInSphere(pos, 1800)) do
                    if IsValid(npc) and npc:IsNPC() and npc:Health() > 0 and not exposed[npc] then
                        if npc:GetEnemy() == ply then
                            npc:SetEnemy(NULL)
                            npc:ClearEnemyMemory(ply)
                            npc:ClearSchedule()
                        end
                    end
                end
            elseif self.HiddenPlayers[ply] then
                self:OnPlayerLeaveBush(ply)
            end
        end
    end

    self:NextThink(now + 0.15)
    return true
end
