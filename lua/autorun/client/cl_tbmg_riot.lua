--[[ The riot line's shields and batons. The shield stands in front of each officer:
     a tall black panel with a clear viewing slot and MCPD across it. ]]

surface.CreateFont("TBMG_RiotShield", { font = "Arial Black", size = 92, weight = 900, antialias = true })

local officers = {}
timer.Create("TBMG_Riot_Find", 0.5, 0, function()
    local list_ = {}
    for _, npc in ipairs(ents.FindByClass("npc_metropolice")) do
        if npc:GetNWBool("TBMG_Riot", false) then list_[#list_ + 1] = npc end
    end
    officers = list_
end)

local RIM, FACE, GLASS = Color(22, 24, 28), Color(38, 44, 54, 245), Color(150, 190, 215, 120)
local WHITE = Color(236, 240, 244)

--- the panel, 300 by 520, drawn about its middle
local function Panel(front)
    draw.RoundedBox(38, -150, -260, 300, 520, RIM)
    draw.RoundedBox(30, -138, -248, 276, 496, FACE)
    draw.RoundedBox(10, -112, -218, 224, 92, GLASS)
    if front then
        surface.SetDrawColor(236, 240, 244)
        surface.DrawRect(-138, -92, 276, 6)
        surface.DrawRect(-138, 42, 276, 6)
        draw.SimpleText("MCPD", "TBMG_RiotShield", 0, -22, WHITE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    else
        draw.RoundedBox(8, -22, -70, 44, 150, RIM)                        -- the grip
    end
end

hook.Add("PostDrawTranslucentRenderables", "TBMG_Riot_Shields", function(depth, sky)
    if depth or sky then return end
    local eye = EyePos()
    for _, npc in ipairs(officers) do
        if IsValid(npc) and not npc:IsDormant() and not npc:GetNoDraw() and eye:DistToSqr(npc:GetPos()) < 3200 * 3200 then
            local yaw = npc:GetAngles().y
            local forward = Angle(0, yaw, 0):Forward()
            local at = npc:GetPos() + forward * 19 + Angle(0, yaw, 0):Right() * -3 + Vector(0, 0, 40)
            local front = (eye - at):Dot(forward) > 0
            cam.Start3D2D(front and at + forward * 0.7 or at - forward * 0.7, Angle(0, yaw + (front and 90 or -90), 90), 0.104)
            Panel(front)
            cam.End3D2D()

            local since = CurTime() - npc:GetNWFloat("TBMG_BatonAt", -10)
            if since >= 0 and since < 0.55 then                            -- the baton swinging over the shield
                local k = since / 0.55
                local hand = npc:GetPos() + forward * 20 + Angle(0, yaw, 0):Right() * 12 + Vector(0, 0, 62)
                local tip = hand + forward * (math.sin(k * math.pi) * 34) + Vector(0, 0, 24 - k * 44)
                render.SetColorMaterial()
                render.DrawBeam(hand, tip, 2.6, 0, 1, RIM)
            end
        end
    end
end)
