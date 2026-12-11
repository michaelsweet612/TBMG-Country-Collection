AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- ============================================================================
-- CLASSIC GTA FLOATING GREEN CASH BRICK PICKUP (`ent_tbmg_cash_drop`)
--   • Floats & spins smoothly up-and-down above the ground where an NPC died
--   • Walk over it (or press [E]) to collect straight into your pocket cash!
--   • Respects the Pocket Cash Limit if enabled (never wastes cash if full)
--   • Auto-despawns after 90s with classic GTA fade-warning blink in last 10s
-- ============================================================================

local MAX_ACTIVE_CASH_DROPS = 45
local ActiveCashDrops = {}

function ENT:Initialize()
    self.PrintName     = "Cash Stack"
    self.Collected     = false
    self.SpawnTime     = CurTime()
    self.DespawnAt     = self.SpawnTime + 90.0
    self.CashAmt       = math.max(1, math.floor(tonumber(self.InitialCash) or math.random(25, 145)))

    self:SetModel("models/hunter/blocks/cube025x025x025.mdl")
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_BBOX)
    self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    self:SetCollisionBounds(Vector(-14, -14, 0), Vector(14, 14, 32))
    self:SetUseType(SIMPLE_USE)
    self:DrawShadow(false)

    -- Snap cleanly to the floor surface right beneath the spawn point so it floats at the exact GTA height!
    local gTr = util.TraceLine({
        start  = self:GetPos() + Vector(0, 0, 48),
        endpos = self:GetPos() - Vector(0, 0, 260),
        filter = { self },
        mask   = MASK_SOLID_BRUSHONLY,
    })
    if gTr.Hit and not gTr.StartSolid then
        self:SetPos(gTr.HitPos)
    end

    self:SetCashAmount(self.CashAmt)
    self:SetDespawnTime(self.DespawnAt)

    -- Soft global cap so huge firefights stay lag-free
    ActiveCashDrops[#ActiveCashDrops + 1] = self
    while #ActiveCashDrops > MAX_ACTIVE_CASH_DROPS do
        local oldest = table.remove(ActiveCashDrops, 1)
        if IsValid(oldest) and oldest ~= self then
            oldest:Remove()
        end
    end
end

function ENT:OnRemove()
    for i = #ActiveCashDrops, 1, -1 do
        if ActiveCashDrops[i] == self or not IsValid(ActiveCashDrops[i]) then
            table.remove(ActiveCashDrops, i)
        end
    end
end

function ENT:TryCollectBy(ply)
    if self.Collected or not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
    local amt = math.max(1, self:GetCashAmount())

    -- Rich Civilian $1,000,000 drops route straight into Bank of TBMG (bypasses physical pocket cap!)
    if self.DirectToBank and TBMG_BANK and TBMG_BANK.CreditBank then
        self.Collected = true
        local credited, newBank = TBMG_BANK.CreditBank(ply, amt, "RICH CIVILIAN ($1M PICKUP)")
        ply:EmitSound("items/ammo_pickup.wav", 78, 128, 0.85, CHAN_ITEM)
        ply:EmitSound("buttons/button14.wav", 74, 136, 0.72, CHAN_AUTO)
        local fmtGain = TBMG_FormatMoney and TBMG_FormatMoney(credited) or ("$" .. string.Comma(credited))
        local fmtBank = TBMG_FormatMoney and TBMG_FormatMoney(newBank) or ("$" .. string.Comma(newBank))
        if TBMG_SendNotice then
            TBMG_SendNotice(ply, "+" .. fmtGain .. " Auto-Deposited to Bank of TBMG!", "255,218,72", 4.0)
        end
        if TBMG_NotifyMoney then
            TBMG_NotifyMoney(ply, "[Bank of TBMG] +" .. fmtGain .. " deposited straight into your Bank account! (Bank: " .. fmtBank .. ")")
        end
        self:Remove()
        return true
    end

    local limitOn = (TBMG_IsPocketLimitEnabled == nil) or TBMG_IsPocketLimitEnabled()
    local cap = TBMG_GetMaxPocketCash and TBMG_GetMaxPocketCash() or 999999
    local cur = (TBMG_GetPlayerPocketExact and TBMG_GetPlayerPocketExact(ply)) or (ply.MCPD_Cash or 0)

    if limitOn and cur >= cap then
        local now = CurTime()
        if now >= (ply.TBMG_NextFullPickupWarn or 0) then
            ply.TBMG_NextFullPickupWarn = now + 4.0
            ply:EmitSound("buttons/button10.wav", 68, 95, 0.65, CHAN_ITEM)
            if TBMG_NotifyMoney then
                local fmt = TBMG_FormatMoney and TBMG_FormatMoney(cap) or ("$" .. string.Comma(cap))
                TBMG_NotifyMoney(ply, "[Cash Pickup] Your physical pocket is full (" .. fmt .. " max)! Deposit cash at a nearby ATM to pick up more!")
            end
        end
        return false
    end

    self.Collected = true
    local before = cur
    if MCPD_POLICE and MCPD_POLICE.AddPlayerCash then
        MCPD_POLICE.AddPlayerCash(ply, amt)
    else
        ply.MCPD_Cash = math.min(cap, cur + amt)
        ply:SetNWInt("MCPD_Cash", math.min(ply.MCPD_Cash, 2147483647))
    end
    local after = (TBMG_GetPlayerPocketExact and TBMG_GetPlayerPocketExact(ply)) or (ply.MCPD_Cash or 0)
    local gained = math.max(1, after - before)

    -- Classic crisp GTA cash pickup sound!
    ply:EmitSound("items/ammo_pickup.wav", 74, math.random(124, 134), 0.78, CHAN_ITEM)
    ply:EmitSound("buttons/button14.wav", 70, math.random(132, 142), 0.55, CHAN_AUTO)

    local fmtGain = TBMG_FormatMoney and TBMG_FormatMoney(gained) or ("$" .. string.Comma(gained))
    local fmtBal  = TBMG_FormatMoney and TBMG_FormatMoney(after) or ("$" .. string.Comma(after))
    if TBMG_SendNotice then
        TBMG_SendNotice(ply, "+" .. fmtGain .. " Cash Picked Up!", "95,255,135", 2.2)
    end
    if TBMG_NotifyMoney then
        TBMG_NotifyMoney(ply, "[Cash Pickup] +" .. fmtGain .. " (Pocket: " .. fmtBal .. ")")
    end

    self:Remove()
    return true
end

function ENT:Use(activator, caller)
    self:TryCollectBy(activator)
end

function ENT:Think()
    local now = CurTime()
    if self.Collected or now >= (self.DespawnAt or 0) then
        self:Remove()
        return true
    end

    -- Walk-over auto-pickup just like original GTA!
    local myPos = self:GetPos()
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local pPos = ply:GetPos()
            local dx = pPos.x - myPos.x
            local dy = pPos.y - myPos.y
            local dz = math.abs(pPos.z - myPos.z)
            if (dx * dx + dy * dy) <= (52 * 52) and dz <= 58 then
                if self:TryCollectBy(ply) then
                    return true
                end
            end
        end
    end

    self:NextThink(now + 0.12)
    return true
end
