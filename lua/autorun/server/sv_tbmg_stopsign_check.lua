-- Stop sign check: tells you whether the STOP signs are really in the map you are on, and takes you to the nearest one.
-- Console: tbmg_stopsigns          (report: map, model, how many signs the map should have, nearest one)
--          tbmg_stopsigns_goto     (teleports you next to the nearest sign; superadmin or singleplayer host)
if not SERVER then return end

local MODELS = {
    "models/tbmg/props/stopsign.mdl",
    "models/tbmg/props/stopsign_4way.mdl",
    "models/tbmg/props/yieldsign.mdl",
}

local function Say(ply, msg)
    if IsValid(ply) then ply:ChatPrint(msg) else print(msg) end
end

local function Nearest(pos)
    local best, bestD
    for _, s in ipairs((TBMG_MAPDATA and TBMG_MAPDATA.stops) or {}) do
        local d = (Vector(s.x, s.y, pos.z) - pos):Length2D()
        if not bestD or d < bestD then best, bestD = s, d end
    end
    return best, bestD
end

concommand.Add("tbmg_stopsigns", function(ply)
    local map = game.GetMap()
    local stops = (TBMG_MAPDATA and TBMG_MAPDATA.stops) or {}
    if map ~= "tbmg_main_city" then
        Say(ply, "[TBMG] You are on '" .. map .. "'. The STOP signs are only built into the map 'tbmg_main_city' (the optimized map is the older city and has none).")
        return
    end
    local missing = {}
    for _, mdl in ipairs(MODELS) do
        if not util.IsValidModel(mdl) then missing[#missing + 1] = mdl end
    end
    local modelStatus = (#missing == 0) and "all 3 sign models found (2-way STOP, 4-way STOP, YIELD)" or ("MISSING: " .. table.concat(missing, ", "))
    Say(ply, "[TBMG] Map tbmg_main_city. " .. modelStatus .. ". " .. #stops .. " traffic-controlled STOP approaches registered.")
    if IsValid(ply) then
        local s, d = Nearest(ply:GetPos())
        if s then Say(ply, string.format("[TBMG] Nearest sign: x=%d y=%d, %d units away. Run tbmg_stopsigns_goto to go there. If nothing is standing there, your maps/tbmg_main_city.bsp is an old copy: replace it with the new one.", s.x, s.y, d)) end
    end
end)

concommand.Add("tbmg_stopsigns_goto", function(ply)
    if not IsValid(ply) or not (ply:IsSuperAdmin() or game.SinglePlayer()) then return end
    local s = Nearest(ply:GetPos())
    if s then
        ply:SetPos(Vector(s.x, s.y, 40))
        Say(ply, "[TBMG] Moved next to a STOP sign.")
    end
end)
