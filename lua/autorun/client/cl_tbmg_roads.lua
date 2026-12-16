--[[ Seeing the road paths (autorun/server/sv_tbmg_roads.lua): blue lines with arrows the way cars
     will go, green curves where they can turn, and the line you are recording in yellow. ]]

if not CLIENT then return end

local roads, turns = {}, {}
local live, liveLines = {}, {}
local recording, metres = false, 0
local parts = {}

local function Unpack(list)
    local out = {}
    for i, flat in ipairs(list or {}) do
        local pts = {}
        for j = 1, #flat - 2, 3 do pts[#pts + 1] = Vector(flat[j], flat[j + 1], flat[j + 2] + 10) end
        out[i] = pts
    end
    return out
end

net.Receive("TBMG_Roads", function()
    local i, total, len = net.ReadUInt(8), net.ReadUInt(8), net.ReadUInt(16)
    if i == 1 then parts = {} end
    parts[i] = net.ReadData(len)
    if i < total then return end
    local data = util.JSONToTable(util.Decompress(table.concat(parts)) or "") or {}
    roads, turns = Unpack(data.roads), Unpack(data.turns)
    live, liveLines = {}, {}
end)

net.Receive("TBMG_RoadLive", function()
    local state = net.ReadUInt(2)
    if state == 2 then
        local p = net.ReadVector() + Vector(0, 0, 10)
        live[#live + 1] = p
    elseif state == 3 then
        if #live > 0 then liveLines[#liveLines + 1] = live end
        live = {}
    end
    metres = net.ReadUInt(20)
    if state == 1 then recording, live, liveLines = true, {}, {} end
    if state == 0 then recording = false end
end)

local BLUE, GREEN, YELLOW = Color(60, 150, 255), Color(70, 235, 120), Color(255, 205, 30)

local function Line(pts, col, arrows)
    local eye = EyePos()
    for i = 2, #pts do
        local a, b = pts[i - 1], pts[i]
        if a:DistToSqr(eye) < 5000 * 5000 then
            render.DrawLine(a, b, col, true)
            if arrows and i % 3 == 0 then
                local dir = b - a
                dir:Normalize()
                local side = dir:Cross(Vector(0, 0, 1))
                render.DrawLine(b, b - dir * 22 + side * 14, col, true)
                render.DrawLine(b, b - dir * 22 - side * 14, col, true)
            end
        end
    end
end

hook.Add("PostDrawTranslucentRenderables", "TBMG_Roads_Draw", function(depth, sky)
    if sky or (#roads == 0 and #live == 0 and #liveLines == 0) then return end
    render.SetColorMaterial()
    for _, pts in ipairs(roads) do Line(pts, BLUE, true) end
    for _, pts in ipairs(turns) do Line(pts, GREEN, false) end
    for _, pts in ipairs(liveLines) do Line(pts, YELLOW, true) end
    Line(live, YELLOW, true)
end)

hook.Add("HUDPaint", "TBMG_Roads_Recording", function()
    if not recording then return end
    local text = "RECORDING ROAD  " .. metres .. " m     drive in your lane     type !road to stop"
    surface.SetFont("DermaLarge")
    local w = surface.GetTextSize(text)
    local x = ScrW() / 2
    draw.RoundedBox(8, x - w / 2 - 34, 22, w + 68, 44, Color(20, 16, 12, 225))
    if math.floor(RealTime() * 2) % 2 == 0 then draw.RoundedBox(8, x - w / 2 - 22, 36, 16, 16, Color(230, 40, 30)) end
    draw.SimpleText(text, "DermaLarge", x + 8, 44, Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)
