--[[ Everything that slows a player (taser, beanbag) goes through here, so their real speed is
     remembered once and comes back when the last effect ends. Before, a second hit remembered
     the already slowed speed as normal and left them crawling. ]]

TBMG_SLOW = TBMG_SLOW or {}

--- the player's own walk, run and jump, whatever is slowing them right now
function TBMG_SLOW.Normal(ply)
    local s = ply.TBMG_Slow
    if s then return s.walk, s.run, s.jump end
    return ply:GetWalkSpeed(), ply:GetRunSpeed(), ply:GetJumpPower()
end

--- the slowest of the effects on them, or their own speed when there are none
local function Settle(ply)
    local s = ply.TBMG_Slow
    if not s then return end
    local walk, run, jump = s.walk, s.run, s.jump
    for _, e in pairs(s.by) do
        walk, run, jump = math.min(walk, e[1]), math.min(run, e[2]), math.min(jump, e[3])
    end
    ply:SetWalkSpeed(walk)
    ply:SetRunSpeed(run)
    ply:SetJumpPower(jump)
    if next(s.by) == nil then ply.TBMG_Slow = nil end
end

function TBMG_SLOW.Apply(ply, key, walk, run, jump)
    local s = ply.TBMG_Slow
    if not s then
        s = { walk = ply:GetWalkSpeed(), run = ply:GetRunSpeed(), jump = ply:GetJumpPower(), by = {} }
        -- if they are already crawling (a slowdown nobody recorded, left over from something else), do not take that as normal
        local home = ply.TBMG_SlowHome
        if home and CurTime() - (ply.TBMG_SlowHomeAt or 0) < 300 and s.walk < home.walk * 0.6 then
            s.walk, s.run, s.jump = home.walk, home.run, home.jump
        end
        ply.TBMG_Slow = s
        ply.TBMG_SlowHome, ply.TBMG_SlowHomeAt = { walk = s.walk, run = s.run, jump = s.jump }, CurTime()
    end
    s.by[key] = { walk, run, jump }
    Settle(ply)
end

function TBMG_SLOW.Clear(ply, key)
    local s = ply.TBMG_Slow
    if not s or not s.by[key] then return end
    s.by[key] = nil
    Settle(ply)
end

-- ------------------------------------------------------------------ the safety net
-- However two effects overlapped (tased and beanbagged together, one of them ended oddly, a death in the middle),
-- nobody stays slow: an effect that is not really still on them is dropped, and somebody left crawling after the last
-- one is put back to their own speed.

local STILL = {
    taser   = function(ply) return MCPD_TASER and MCPD_TASER.IsEntityTased and MCPD_TASER.IsEntityTased(ply) end,
    beanbag = function(ply) return MCPD_BEANBAG and MCPD_BEANBAG.IsEntityDazed and MCPD_BEANBAG.IsEntityDazed(ply) end,
}

local nextCheck = 0
hook.Add("Think", "TBMG_Slow_Watch", function()
    local now = CurTime()
    if now < nextCheck then return end
    nextCheck = now + 0.5
    for _, ply in ipairs(player.GetAll()) do
        local s = ply.TBMG_Slow
        if s then
            for key in pairs(s.by) do
                local on = STILL[key]
                if on and not on(ply) then TBMG_SLOW.Clear(ply, key) end
            end
        else
            local home = ply.TBMG_SlowHome
            if home and now - (ply.TBMG_SlowHomeAt or 0) < 300 and ply:Alive() and ply:GetWalkSpeed() < home.walk * 0.6
                and not ply:GetNWBool("TBMG_InDragon", false) and not ply:GetNWBool("BG_Swallowed", false)
                and not (STILL.taser(ply) or STILL.beanbag(ply)) then
                ply:SetWalkSpeed(home.walk)
                ply:SetRunSpeed(home.run)
                ply:SetJumpPower(home.jump)
            end
        end
    end
end)

-- a fresh life starts at full speed: the gamemode sets it, so only forget the old effects
hook.Add("PlayerSpawn", "TBMG_Slow_Fresh", function(ply) ply.TBMG_Slow, ply.TBMG_SlowHome = nil, nil end)
