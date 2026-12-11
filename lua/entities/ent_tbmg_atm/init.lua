AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- MAIN CITY BANK ATM (`ent_tbmg_atm`)
--   • Press [E] to deposit/withdraw cash & view SteamID64 depositor records.
--   • Automatically embeds the complete SteamID64 account ledger inside GMod
--     Saves (.gms) and Duplicator (.dupe) files via PreEntityCopy / PostEntityPaste
--     so sharing a save/dupe OR `garrysmod/data/tbmg_atm_accounts.json` with
--     another person still remembers every depositor when they join!
-- ============================================================================

local ATM_MINS = Vector(-14, -20, 0)
local ATM_MAXS = Vector( 14,  20, 82)

function ENT:SpawnFunction(ply, tr, className)
    if not tr.Hit then return end
    local ent = ents.Create(className)
    if not IsValid(ent) then return end

    local yaw = IsValid(ply) and (ply:EyeAngles().y + 180) or 0
    ent:SetPos(tr.HitPos + tr.HitNormal * 2)
    ent:SetAngles(Angle(0, yaw, 0))
    ent:Spawn()
    ent:Activate()
    return ent
end

function ENT:Initialize()
    self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
    self:PhysicsInitBox(ATM_MINS, ATM_MAXS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetCollisionBounds(ATM_MINS, ATM_MAXS)
    self:SetUseType(SIMPLE_USE)
    self:DrawShadow(true)

    local phys = self:GetPhysicsObject()
    if IsValid(phys) then
        phys:SetMass(320)
        phys:SetMaterial("metal")
        phys:EnableMotion(false) -- Planted solidly upright until physgunned!
        phys:Wake()
    end

    -- Snap upright to floor on initial spawn
    local gTr = util.TraceLine({
        start  = self:GetPos() + Vector(0, 0, 28),
        endpos = self:GetPos() - Vector(0, 0, 120),
        filter = { self },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if gTr.Hit and not gTr.StartSolid then
        self:SetPos(gTr.HitPos)
    end
end

function ENT:Use(activator)
    if not IsValid(activator) or not activator:IsPlayer() or not activator:Alive() then return end
    local now = CurTime()
    if now < (activator.TBMG_NextATMUse or 0) then return end
    activator.TBMG_NextATMUse = now + 0.45

    self:EmitSound("buttons/button9.wav", 74, 112, 0.8)
    if TBMG_BANK and TBMG_BANK.SendATMMenu then
        TBMG_BANK.SendATMMenu(activator, self)
    end
end

-- Embed the complete SteamID64 bank ledger into GMod Saves & Duplicator files!
function ENT:PreEntityCopy()
    if TBMG_BANK and TBMG_BANK.Ledger then
        self.TBMG_PortableLedgerJSON = util.TableToJSON(TBMG_BANK.Ledger, false)
        duplicator.StoreEntityModifier(self, "TBMG_ATM_Ledger", {
            json = self.TBMG_PortableLedgerJSON,
        })
    end
end

function ENT:PostEntityPaste(ply, ent, createdEntities)
    if self.TBMG_PortableLedgerJSON and TBMG_BANK and TBMG_BANK.MergeExternalLedger then
        TBMG_BANK.MergeExternalLedger(self.TBMG_PortableLedgerJSON)
    end
end

duplicator.RegisterEntityModifier("TBMG_ATM_Ledger", function(ply, ent, data)
    if istable(data) and isstring(data.json) and TBMG_BANK and TBMG_BANK.MergeExternalLedger then
        TBMG_BANK.MergeExternalLedger(data.json)
    end
end)
