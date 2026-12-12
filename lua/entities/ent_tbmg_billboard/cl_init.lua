include("shared.lua")

local CANVAS_W, CANVAS_H = 1200, 600
local STEEL, DARK, BACK = Color(120, 126, 138), Color(46, 48, 56), Color(84, 88, 98)

function ENT:Initialize()
    local w, top = self.BoardWidth / 2 + 10, self.BoardBottom + self.BoardHeight + 24
    self:SetRenderBounds(Vector(-20, -w, 0), Vector(30, w, top))
end

-- a flat-shaded box in the billboard's own space
local function Box(ent, x0, y0, z0, x1, y1, z1, col)
    local p = {}
    for i = 0, 7 do
        p[i + 1] = ent:LocalToWorld(Vector(i % 2 == 0 and x0 or x1, math.floor(i / 2) % 2 == 0 and y0 or y1, i < 4 and z0 or z1))
    end
    -- corners: 1 ---, 2 +--, 3 -+-, 4 ++-, 5 --+, 6 +-+, 7 -++, 8 +++
    local quads = {
        { 2, 4, 8, 6, 1.00 }, { 3, 1, 5, 7, 0.62 }, { 4, 3, 7, 8, 0.82 },
        { 1, 2, 6, 5, 0.74 }, { 5, 6, 8, 7, 1.12 }, { 3, 4, 2, 1, 0.48 },
    }
    for _, q in ipairs(quads) do
        local s = q[5]
        local c = Color(math.min(255, col.r * s), math.min(255, col.g * s), math.min(255, col.b * s))
        render.DrawQuad(p[q[1]], p[q[4]], p[q[3]], p[q[2]], c)     -- clockwise from outside
    end
end

function ENT:Draw()
    local w, bottom, d, post = self.BoardWidth / 2, self.BoardBottom, self.BoardDepth, self.PostY
    local top = bottom + self.BoardHeight

    render.SetColorMaterial()
    for _, s in ipairs({ -1, 1 }) do
        Box(self, -d, s * post - 6, 0, 0, s * post + 6, bottom, STEEL)
        Box(self, -d - 4, s * post - 10, 0, 4, s * post + 10, 6, DARK)
    end
    Box(self, -d, -w, bottom, -0.5, w, top, BACK)
    Box(self, -d - 1, -w - 6, top, 3, w + 6, top + 6, DARK)                 -- frame
    Box(self, -d - 1, -w - 6, bottom - 6, 3, w + 6, bottom, DARK)
    Box(self, -d - 1, -w - 6, bottom, 3, -w, top, DARK)
    Box(self, -d - 1, w, bottom, 3, w + 6, top, DARK)
    for _, y in ipairs({ -w * 0.6, 0, w * 0.6 }) do                          -- lamps over the top
        Box(self, -2, y - 2, top + 6, 2, y + 2, top + 18, DARK)
        Box(self, 0, y - 2, top + 16, 20, y + 2, top + 19, DARK)
        Box(self, 16, y - 8, top + 11, 24, y + 8, top + 17, STEEL)
    end

    local seed = self:GetAdSeed()
    if seed == 0 or not (TBMG_ADS and TBMG_ADS.Paint) then return end
    if EyePos():DistToSqr(self:GetPos()) > 81000000 then return end          -- 9000 units
    if (EyePos() - self:LocalToWorld(Vector(0, 0, bottom))):Dot(self:GetForward()) <= 0 then return end

    cam.Start3D2D(self:LocalToWorld(Vector(0, -w, top)), self:LocalToWorldAngles(Angle(0, 90, 90)), self.BoardWidth / CANVAS_W)
        TBMG_ADS.Paint(seed, CANVAS_W, CANVAS_H)
    cam.End3D2D()
end
