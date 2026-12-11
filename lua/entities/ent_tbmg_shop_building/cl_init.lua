include("shared.lua")

-- ============================================================================
-- TBMG DEDICATED SHOPKEEPER BUILDING — CLIENT 3D ARCHITECTURE & SIGNAGE
--   • Per-shop-type color palette, textured walls, front counter, angled roof
--     awning, glowing overhead storefront sign, and themed counter props!
-- ============================================================================

surface.CreateFont("TBMG_ShopSignBig", {
    font      = "Roboto",
    size      = 42,
    weight    = 900,
    antialias = true,
})
surface.CreateFont("TBMG_ShopSignSub", {
    font      = "Roboto",
    size      = 22,
    weight    = 700,
    antialias = true,
})

local SHOP_THEMES = {
    shop_normal = {
        title      = "TBMG GENERAL STORE",
        sub        = "PROPS  •  FURNITURE  •  EVERYDAY GOODS  [E]",
        wallCol    = Color(224, 218, 204),
        trimCol    = Color(42, 94, 162),
        roofCol    = Color(58, 72, 92),
        counterCol = Color(138, 96, 62),
        awningA    = Color(44, 108, 186),
        awningB    = Color(242, 245, 250),
        signBg     = Color(20, 44, 78),
        signAccent = Color(102, 188, 255),
        signText   = Color(255, 255, 255),
        wallMat    = "phoenix_storms/concrete1",
        props      = {
            { mdl = "models/props_lab/desklamp01.mdl",              pos = Vector(38, -42, 42), ang = Angle(0, 25, 0),  sc = 1.0 },
            { mdl = "models/props_junk/garbage_coffeemug001a.mdl",  pos = Vector(36, -18, 45), ang = Angle(0, 40, 0),  sc = 1.0 },
            { mdl = "models/items/item_item_crate.mdl",             pos = Vector(-44, 44, 0),  ang = Angle(0, -15, 0), sc = 0.82 },
            { mdl = "models/items/item_item_crate.mdl",             pos = Vector(-44, -44, 0), ang = Angle(0, 12, 0),  sc = 0.82 },
        },
    },
    shop_computer = {
        title      = "TBMG COMPUTER & TECH",
        sub        = "PCs  •  MONITORS  •  KEYBOARDS  •  SERVERS  [E]",
        wallCol    = Color(42, 48, 60),
        trimCol    = Color(0, 182, 232),
        roofCol    = Color(26, 32, 44),
        counterCol = Color(56, 66, 82),
        awningA    = Color(18, 134, 188),
        awningB    = Color(28, 42, 62),
        signBg     = Color(10, 22, 36),
        signAccent = Color(56, 228, 255),
        signText   = Color(190, 248, 255),
        wallMat    = "phoenix_storms/metalset_1-2",
        props      = {
            { mdl = "models/props_lab/monitor02.mdl",              pos = Vector(36, -34, 42), ang = Angle(0, 18, 0),  sc = 0.88 },
            { mdl = "models/props_c17/computer01_keyboard.mdl",    pos = Vector(42, 2, 42.5), ang = Angle(0, 0, 0),   sc = 0.92 },
            { mdl = "models/props_lab/harddrive02.mdl",            pos = Vector(36, 38, 42),  ang = Angle(0, -22, 0), sc = 0.92 },
            { mdl = "models/props_lab/monitor02.mdl",              pos = Vector(-48, -42, 54), ang = Angle(0, 8, 0),  sc = 0.85 },
        },
    },
    shop_detonate = {
        title      = "TBMG DETONATE & BLAST",
        sub        = "EXPLOSIVE BARRELS  •  MINES  •  DEMOLITION  [E]",
        wallCol    = Color(64, 52, 46),
        trimCol    = Color(236, 168, 28),
        roofCol    = Color(46, 36, 32),
        counterCol = Color(86, 68, 52),
        awningA    = Color(224, 152, 24),
        awningB    = Color(32, 32, 34),
        signBg     = Color(42, 16, 12),
        signAccent = Color(255, 192, 42),
        signText   = Color(255, 222, 118),
        wallMat    = "phoenix_storms/metalfloor_2-3",
        props      = {
            { mdl = "models/props_c17/oildrum001_explosive.mdl",   pos = Vector(-46, -46, 0),  ang = Angle(0, 0, 0),   sc = 0.92 },
            { mdl = "models/props_c17/oildrum001_explosive.mdl",   pos = Vector(-46, 46, 0),   ang = Angle(0, 35, 0),  sc = 0.92 },
            { mdl = "models/items/item_item_crate.mdl",            pos = Vector(36, 40, 42),   ang = Angle(0, -18, 0), sc = 0.56 },
            { mdl = "models/weapons/w_c4_planted.mdl",             pos = Vector(38, -28, 43),  ang = Angle(0, 12, 0),  sc = 1.15 },
        },
    },
    shop_sketchy = {
        title      = "??? BACK-ALLEY GOODS",
        sub        = "C4  •  CONTRABAND  •  NO QUESTIONS ASKED  [E]",
        wallCol    = Color(48, 42, 46),
        trimCol    = Color(168, 48, 92),
        roofCol    = Color(34, 30, 34),
        counterCol = Color(62, 52, 46),
        awningA    = Color(74, 34, 56),
        awningB    = Color(36, 32, 36),
        signBg     = Color(24, 12, 22),
        signAccent = Color(240, 86, 146),
        signText   = Color(255, 190, 218),
        wallMat    = "models/props_debris/plasterwall021a",
        sketchy    = true,
        props      = {
            { mdl = "models/props_c17/briefcase001a.mdl",          pos = Vector(38, -32, 45),  ang = Angle(0, 22, 90), sc = 0.95 },
            { mdl = "models/weapons/w_c4_planted.mdl",             pos = Vector(39, 14, 43),   ang = Angle(0, -15, 0), sc = 1.2 },
            { mdl = "models/items/item_item_crate.mdl",            pos = Vector(-46, 44, 0),   ang = Angle(0, 24, 0),  sc = 0.85 },
        },
    },
    gun_dealer = {
        title      = "TBMG ARMORY & GUNS",
        sub        = "LICENSED FIREARMS  •  AMMO  •  ARMOR  [E]",
        wallCol    = Color(58, 68, 82),
        trimCol    = Color(214, 172, 68),
        roofCol    = Color(34, 42, 54),
        counterCol = Color(78, 62, 48),
        awningA    = Color(38, 66, 108),
        awningB    = Color(214, 178, 84),
        signBg     = Color(16, 28, 46),
        signAccent = Color(235, 192, 78),
        signText   = Color(255, 244, 206),
        wallMat    = "phoenix_storms/metalset_1-2",
        props      = {
            { mdl = "models/items/boxmrounds.mdl",                 pos = Vector(38, -38, 42),  ang = Angle(0, 15, 0),  sc = 1.1 },
            { mdl = "models/weapons/w_smg1.mdl",                   pos = Vector(38, 12, 45),   ang = Angle(0, 82, 90), sc = 1.0 },
            { mdl = "models/items/item_item_crate.mdl",            pos = Vector(-46, -42, 0),  ang = Angle(0, 10, 0),  sc = 0.84 },
        },
    },
    sketchy_gun_dealer = {
        title      = "BLACK MARKET ARMS",
        sub        = "HEAVY WEAPONS  •  WATCH OUT FOR MCPD  [E]",
        wallCol    = Color(44, 38, 40),
        trimCol    = Color(196, 46, 46),
        roofCol    = Color(28, 24, 26),
        counterCol = Color(64, 46, 42),
        awningA    = Color(128, 28, 32),
        awningB    = Color(34, 30, 32),
        signBg     = Color(28, 10, 12),
        signAccent = Color(248, 72, 72),
        signText   = Color(255, 205, 205),
        wallMat    = "phoenix_storms/metalfloor_2-3",
        sketchy    = true,
        props      = {
            { mdl = "models/items/boxmrounds.mdl",                 pos = Vector(38, -36, 42),  ang = Angle(0, -18, 0), sc = 1.1 },
            { mdl = "models/props_c17/briefcase001a.mdl",          pos = Vector(38, 30, 45),   ang = Angle(0, -14, 90), sc = 0.95 },
            { mdl = "models/items/item_item_crate.mdl",            pos = Vector(-46, 42, 0),   ang = Angle(0, -24, 0), sc = 0.85 },
        },
    },
}

local SharedBoxMdl = nil
local SharedPropModels = {}
local WhiteMat = Material("models/debug/debugwhite")

local function GetBoxMdl()
    if not IsValid(SharedBoxMdl) then
        SharedBoxMdl = ClientsideModel("models/hunter/blocks/cube025x025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(SharedBoxMdl) then
            SharedBoxMdl:SetNoDraw(true)
        end
    end
    return SharedBoxMdl
end

local function GetPropMdl(path)
    local m = SharedPropModels[path]
    if not IsValid(m) then
        m = ClientsideModel(path, RENDERGROUP_OPAQUE)
        if IsValid(m) then
            m:SetNoDraw(true)
            SharedPropModels[path] = m
        end
    end
    return m
end

-- `cube025x025x025.mdl` is 11.8625 x 11.8625 x 11.8625 units centered at (0,0,0)
local CUBE_UNIT = 11.8625

local function DrawBoxPart(basePos, baseAng, localPos, localAng, sx, sy, sz, col, matOverride)
    local mdl = GetBoxMdl()
    if not IsValid(mdl) then return end
    local wPos, wAng = LocalToWorld(localPos, localAng, basePos, baseAng)
    mdl:SetPos(wPos)
    mdl:SetAngles(wAng)
    local m = Matrix()
    m:Scale(Vector(sx / CUBE_UNIT, sy / CUBE_UNIT, sz / CUBE_UNIT))
    mdl:EnableMatrix("RenderMultiply", m)
    if matOverride then
        render.MaterialOverride(matOverride)
    else
        render.MaterialOverride(WhiteMat)
    end
    render.SetColorModulation((col.r or 255) / 255, (col.g or 255) / 255, (col.b or 255) / 255)
    mdl:DrawModel()
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-95, -95, -8), Vector(95, 95, 165))
end

function ENT:Draw()
    local themeKey = self:GetShopType()
    local theme = SHOP_THEMES[themeKey] or SHOP_THEMES.shop_normal

    local pos = self:GetPos()
    local ang = self:GetAngles()

    -- Floor base platform
    DrawBoxPart(pos, ang, Vector(-6, 0, 1.5), Angle(0, 0, 0), 132, 152, 3, Color(52, 54, 58))

    -- Back wall, Left wall, Right wall (solid storefront enclosure)
    DrawBoxPart(pos, ang, Vector(-68, 0, 58),  Angle(0, 0, 0), 6, 152, 114, theme.wallCol)
    DrawBoxPart(pos, ang, Vector(-10, -74, 58), Angle(0, 0, 0), 122, 6, 114, theme.wallCol)
    DrawBoxPart(pos, ang, Vector(-10,  74, 58), Angle(0, 0, 0), 122, 6, 114, theme.wallCol)

    -- Front corner pillars
    DrawBoxPart(pos, ang, Vector(50, -72, 58), Angle(0, 0, 0), 8, 8, 114, theme.trimCol)
    DrawBoxPart(pos, ang, Vector(50,  72, 58), Angle(0, 0, 0), 8, 8, 114, theme.trimCol)

    -- Interior back shelf
    DrawBoxPart(pos, ang, Vector(-52, 0, 50), Angle(0, 0, 0), 22, 134, 4, theme.counterCol)

    -- Front Service Counter + Counter Top overhang
    DrawBoxPart(pos, ang, Vector(37, 0, 20),  Angle(0, 0, 0), 22, 136, 40, theme.counterCol)
    DrawBoxPart(pos, ang, Vector(39, 0, 41),  Angle(0, 0, 0), 28, 140, 3.5, theme.trimCol)

    -- Roof slab + Front Fascia / Signboard Backing
    DrawBoxPart(pos, ang, Vector(-4, 0, 115), Angle(0, 0, 0), 140, 160, 7, theme.roofCol)
    DrawBoxPart(pos, ang, Vector(58, 0, 132), Angle(0, 0, 0), 6, 150, 28, theme.signBg)
    -- Signboard top & bottom accent bars
    DrawBoxPart(pos, ang, Vector(60, 0, 146.5), Angle(0, 0, 0), 7, 152, 2.5, theme.signAccent)
    DrawBoxPart(pos, ang, Vector(60, 0, 117.5), Angle(0, 0, 0), 7, 152, 2.5, theme.signAccent)

    -- Striped front awning slats
    local stripeCount = 7
    local stripeW = 148 / stripeCount
    for i = 0, stripeCount - 1 do
        local yOff = -74 + stripeW * (i + 0.5)
        local sc = (i % 2 == 0) and theme.awningA or theme.awningB
        DrawBoxPart(pos, ang, Vector(60, yOff, 108), Angle(24, 0, 0), 22, stripeW - 0.5, 3, sc)
    end

    -- Sketchy boarded slats on upper doorway for extra back-alley character
    if theme.sketchy then
        DrawBoxPart(pos, ang, Vector(52, -46, 94), Angle(0, 0, 9),  3, 44, 6, Color(84, 64, 44))
        DrawBoxPart(pos, ang, Vector(52,  48, 92), Angle(0, 0, -7), 3, 42, 6, Color(76, 58, 42))
    end

    render.MaterialOverride(nil)
    render.SetColorModulation(1, 1, 1)

    -- Themed Counter & Interior Display Props
    if theme.props then
        for i = 1, #theme.props do
            local pd = theme.props[i]
            local pm = GetPropMdl(pd.mdl)
            if IsValid(pm) then
                local wPos, wAng = LocalToWorld(pd.pos, pd.ang, pos, ang)
                pm:SetPos(wPos)
                pm:SetAngles(wAng)
                local sc = pd.sc or 1.0
                local m = Matrix()
                m:Scale(Vector(sc, sc, sc))
                pm:EnableMatrix("RenderMultiply", m)
                pm:DrawModel()
            end
        end
    end
end

function ENT:DrawTranslucent()
    local themeKey = self:GetShopType()
    local theme = SHOP_THEMES[themeKey] or SHOP_THEMES.shop_normal

    local pos = self:GetPos()
    local ang = self:GetAngles()

    -- Crisp 3D2D Storefront Sign facing outward (+X)
    local signPos, signAng = LocalToWorld(Vector(62.2, 0, 132), Angle(0, 90, 90), pos, ang)
    local flicker = 1.0
    if theme.sketchy then
        local t = CurTime()
        if math.sin(t * 17.3) * math.sin(t * 7.1) > 0.86 then
            flicker = 0.42
        end
    end

    cam.Start3D2D(signPos, signAng, 0.22)
        draw.RoundedBox(6, -330, -56, 660, 112, Color(theme.signBg.r, theme.signBg.g, theme.signBg.b, 240))
        surface.SetDrawColor(theme.signAccent.r, theme.signAccent.g, theme.signAccent.b, math.floor(230 * flicker))
        surface.DrawOutlinedRect(-326, -52, 652, 104, 3)

        local txCol = Color(
            math.floor(theme.signText.r * flicker),
            math.floor(theme.signText.g * flicker),
            math.floor(theme.signText.b * flicker),
            255
        )
        draw.SimpleText(theme.title, "TBMG_ShopSignBig", 0, -14, txCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(theme.sub, "TBMG_ShopSignSub", 0, 26, Color(theme.signAccent.r, theme.signAccent.g, theme.signAccent.b, math.floor(235 * flicker)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    cam.End3D2D()
end
