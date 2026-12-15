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
        ply.TBMG_Slow = s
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

-- a fresh life starts at full speed: the gamemode sets it, so only forget the old effects
hook.Add("PlayerSpawn", "TBMG_Slow_Fresh", function(ply) ply.TBMG_Slow = nil end)
