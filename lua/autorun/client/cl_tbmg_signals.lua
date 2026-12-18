--[[===========================================================================
    The lit lamp of each traffic light built into tbmg_main_city.  The poles and heads are part of the map;
    sv_tbmg_signals.lua says which way is green, and this draws one glow on the right lamp.  Where the lights
    are comes from sh_tbmg_mapdata.lua.
===========================================================================--]]

if not CLIENT then return end

-- measured on models/props_c17/traffic_light001a.mdl: how far out the glass is, and how high each lamp sits
local OUT = 10
local LAMPS = { [2] = { 12, Color(255, 50, 40) }, [1] = { 0, Color(255, 190, 40) }, [0] = { -12, Color(60, 255, 120) } }
local glow = Material("sprites/light_glow02_add")
local white = Color(255, 255, 255, 200)

hook.Add("PostDrawTranslucentRenderables", "TBMG_MapSignals", function(depth, sky)
    if depth or sky or not TBMG_MAPDATA or game.GetMap() ~= "tbmg_main_city" then return end
    local eye = EyePos()
    for index, spot in ipairs(TBMG_MAPDATA.signals) do
        local state = GetGlobalInt("tbmg_sig_" .. index, 0)
        if state > 0 and (eye.x - spot.x) ^ 2 + (eye.y - spot.y) ^ 2 < 4500 * 4500 then
            local phase, stage = math.floor(state / 4), state % 4
            render.SetMaterial(glow)
            for _, post in ipairs(spot.posts) do
                local forward = Angle(0, post.yaw, 0):Forward()
                if (eye - post.pos):Dot(forward) > 0 then                        -- only from the side the lamps face
                    local lamp = LAMPS[post.phase == phase and stage or 2]
                    local at = post.pos + forward * OUT + Vector(0, 0, lamp[1])
                    render.DrawSprite(at, 22, 22, lamp[2])
                    render.DrawSprite(at, 9, 9, white)
                end
            end
        end
    end
end)
