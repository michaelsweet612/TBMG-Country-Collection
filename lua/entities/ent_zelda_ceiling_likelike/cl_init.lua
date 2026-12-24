include("shared.lua")

-- ============================================================================
-- AUTHENTIC ZELDA (TEARS OF THE KINGDOM) CEILING LIKE LIKE RENDERER
--   • Smooth procedural organic mesh: pale sandy-beige / dusty-ochre
--     accordion-ringed worm tube anchored cleanly to the ceiling.
--   • Classic 4-lobe peeling TotK Like Like maw (pale tan outside, wet
--     coral-red fleshy inside, chunky pale-ivory tooth nubs).
--   • Iconic glowing bumpy orange-amber Like Like weak-point stone orb
--     extending out of the deep crimson throat!
-- ============================================================================

local SkinMeshMat = CreateMaterial("tbmg_clikelike_skin_v1", "UnlitGeneric", {
    ["$basetexture"] = "color/white",
    ["$vertexcolor"] = 1,
    ["$nocull"]      = 1,
})

local WhiteMat = Material("models/debug/debugwhite")
local FleshMat = Material("models/flesh")
local SlimeMat = Material("effects/slime1")

local CL_HESITATE = 1
local CL_LUNGE    = 2
local CL_SWALLOW  = 3
local CL_CHEWING  = 5
local CL_STAGGER  = 6

local SUN_DIR = Vector(0.42, 0.28, 0.86):GetNormalized()

local function EvalBezier(p0, p1, p2, t)
    local u = 1 - t
    return p0 * (u * u) + p1 * (2 * u * t) + p2 * (t * t)
end

local function ShadeOrganic(worldNormal, viewDir, r, g, b, dampSpec, ambLum)
    local ndotl = worldNormal:Dot(SUN_DIR)
    local wrap  = ndotl * 0.40 + 0.60
    local rim   = math.pow(1.0 - math.abs(worldNormal:Dot(viewDir)), 2.5) * 0.24
    local spec  = math.pow(math.max(0, worldNormal:Dot((SUN_DIR + viewDir):GetNormalized())), 14) * (dampSpec or 0.16)
    local shade = (wrap + rim) * ambLum
    return
        math.Clamp(r * shade + spec * 0.85, 0, 1) * 255,
        math.Clamp(g * shade + spec * 0.82, 0, 1) * 255,
        math.Clamp(b * shade + spec * 0.78, 0, 1) * 255
end

function ENT:Initialize()
    self:SetRenderBounds(Vector(-280, -280, -600), Vector(280, 280, 48))
    self.SphereMdl  = nil
    self.SmallMdl   = nil
    self.DroolBeads = {}
    self.NextDrool  = 0
end

function ENT:OnRemove()
    if IsValid(self.SphereMdl) then self.SphereMdl:Remove() end
    if IsValid(self.SmallMdl)  then self.SmallMdl:Remove()  end
end

function ENT:EnsureModels()
    if not IsValid(self.SphereMdl) then
        self.SphereMdl = ClientsideModel("models/hunter/misc/sphere075x075.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.SphereMdl) then self.SphereMdl:SetNoDraw(true) end
    end
    if not IsValid(self.SmallMdl) then
        self.SmallMdl = ClientsideModel("models/hunter/misc/sphere025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(self.SmallMdl) then self.SmallMdl:SetNoDraw(true) end
    end
end

local function DrawPart(mdl, pos, ang, scaleVec, r, g, b)
    mdl:SetPos(pos)
    mdl:SetAngles(ang)
    local m = Matrix()
    m:Scale(scaleVec)
    mdl:EnableMatrix("RenderMultiply", m)
    render.SetColorModulation(r, g, b)
    mdl:DrawModel()
end

function ENT:Think()
    if not self:GetTongueExposed() then return end
    local dlight = DynamicLight(self:EntIndex() + 9750)
    if dlight then
        local hurt = CurTime() < (self:GetTongueHurtEnd() or 0)
        dlight.pos        = self:GetExposedTonguePos()
        dlight.r          = 255
        dlight.g          = hurt and 220 or 132
        dlight.b          = hurt and 160 or 40
        dlight.brightness = hurt and 4.0 or 2.8
        dlight.Decay      = 1000
        dlight.Size       = 340
        dlight.DieTime    = CurTime() + 0.14
    end
end

-- Renders the seamless Zelda Like Like ceiling suction anchor + 5-ring accordion worm tube!
local function DrawAccordionBody(p0, p1, p2, now, breath, chewPulse, ambLum, viewDir)
    local vSteps = 22
    local uSteps = 18
    local rings  = {}
    local norms  = {}
    local colors = {}

    for iv = 0, vSteps do
        local t = iv / vSteps
        local center = EvalBezier(p0, p1, p2, t)
        local tPrev = math.max(0, t - 0.03)
        local tNext = math.min(1, t + 0.03)
        local tangent = (EvalBezier(p0, p1, p2, tNext) - EvalBezier(p0, p1, p2, tPrev))
        if tangent:LengthSqr() > 0.001 then tangent:Normalize() else tangent = Vector(0, 0, -1) end

        local refUp = (math.abs(tangent.z) > 0.92) and Vector(1, 0, 0) or Vector(0, 0, 1)
        local rAxis = tangent:Cross(refUp):GetNormalized()
        local fAxis = rAxis:Cross(tangent):GetNormalized()

        -- Profile: flared ceiling suction skirt at top -> 5 puffy Zelda accordion rings -> plump neck collar!
        local baseR
        if t < 0.14 then
            local k = t / 0.14
            baseR = Lerp(k * k, 64, 38)
        else
            local bodyT = (t - 0.14) / 0.86
            local taper = Lerp(bodyT, 42, 34)
            local ringWave = math.sin(bodyT * 5.0 * math.pi * 2 - now * 2.2)
            local puff = 1.0 + ringWave * 0.21 + chewPulse * math.sin(bodyT * math.pi)
            baseR = taper * puff * breath
        end

        -- Color transition: dusty cave-rock beige at ceiling anchor -> pale sandy-tan crests & warm crease grooves!
        local bodyT = math.max(0, (t - 0.14) / 0.86)
        local crest = (t < 0.14) and 0.35 or (0.5 + 0.5 * math.sin(bodyT * 5.0 * math.pi * 2 - now * 2.2))
        local br = Lerp(crest, 0.50, 0.80)
        local bg = Lerp(crest, 0.43, 0.72)
        local bb = Lerp(crest, 0.34, 0.56)
        if t < 0.12 then
            br, bg, bb = br * 0.78, bg * 0.80, bb * 0.76
        end

        rings[iv]  = {}
        norms[iv]  = {}
        colors[iv] = {}
        for iu = 0, uSteps do
            local a = (iu / uSteps) * math.pi * 2
            local radial = rAxis * math.cos(a) + fAxis * math.sin(a)
            rings[iv][iu]  = center + radial * baseR
            norms[iv][iu]  = radial
            local cr, cg, cb = ShadeOrganic(radial, viewDir, br, bg, bb, 0.16, ambLum)
            colors[iv][iu] = { cr, cg, cb }
        end
    end

    mesh.Begin(MATERIAL_TRIANGLES, vSteps * uSteps * 2)
    for iv = 0, vSteps - 1 do
        for iu = 0, uSteps - 1 do
            local p00, p10 = rings[iv][iu],     rings[iv][iu + 1]
            local p01, p11 = rings[iv + 1][iu], rings[iv + 1][iu + 1]
            local c00, c10 = colors[iv][iu],     colors[iv][iu + 1]
            local c01, c11 = colors[iv + 1][iu], colors[iv + 1][iu + 1]

            mesh.Position(p00) mesh.Color(c00[1], c00[2], c00[3], 255) mesh.AdvanceVertex()
            mesh.Position(p10) mesh.Color(c10[1], c10[2], c10[3], 255) mesh.AdvanceVertex()
            mesh.Position(p11) mesh.Color(c11[1], c11[2], c11[3], 255) mesh.AdvanceVertex()

            mesh.Position(p00) mesh.Color(c00[1], c00[2], c00[3], 255) mesh.AdvanceVertex()
            mesh.Position(p11) mesh.Color(c11[1], c11[2], c11[3], 255) mesh.AdvanceVertex()
            mesh.Position(p01) mesh.Color(c01[1], c01[2], c01[3], 255) mesh.AdvanceVertex()
        end
    end
    mesh.End()
end

-- Renders the iconic 4-lobe peeling Zelda TotK Like Like maw (pale tan outside, wet coral-red inside!)
local function DrawZeldaFourLobeMaw(headPos, downDir, rightDir, upOrtho, flare, ambLum, viewDir)
    local lobeCount = 4
    local segsAlong = 5
    local segsArc   = 5

    -- 1. Deep dark-crimson inner throat funnel
    local funnelSteps = 16
    local throatR = Lerp(flare, 18, 36)
    local throatApex = headPos - downDir * 30
    mesh.Begin(MATERIAL_TRIANGLES, funnelSteps)
    for i = 0, funnelSteps - 1 do
        local a0 = (i / funnelSteps) * math.pi * 2
        local a1 = ((i + 1) / funnelSteps) * math.pi * 2
        local r0 = headPos + (rightDir * math.cos(a0) + upOrtho * math.sin(a0)) * throatR + downDir * 4
        local r1 = headPos + (rightDir * math.cos(a1) + upOrtho * math.sin(a1)) * throatR + downDir * 4
        mesh.Position(throatApex) mesh.Color(42 * ambLum, 7 * ambLum, 9 * ambLum, 255) mesh.AdvanceVertex()
        mesh.Position(r0)         mesh.Color(158 * ambLum, 36 * ambLum, 40 * ambLum, 255) mesh.AdvanceVertex()
        mesh.Position(r1)         mesh.Color(158 * ambLum, 36 * ambLum, 40 * ambLum, 255) mesh.AdvanceVertex()
    end
    mesh.End()

    -- 2. Four thick curved lobes (Outer pale-tan shell + Inner wet coral-red lip lining!)
    local trisPerLobe = segsAlong * segsArc * 4 -- 2 tris outer + 2 tris inner per quad
    mesh.Begin(MATERIAL_TRIANGLES, lobeCount * trisPerLobe)
    for lobe = 0, lobeCount - 1 do
        local baseA = (lobe / lobeCount) * math.pi * 2 + math.pi * 0.25
        local halfArc = 0.68 -- Wide rounded fleshy lobe covering ~78 degrees

        local outGrid = {}
        local inGrid  = {}
        for iv = 0, segsAlong do
            local v = iv / segsAlong -- 0 = base collar, 1 = curved lobe tip
            outGrid[iv] = {}
            inGrid[iv]  = {}
            -- Curvature: closed curls inward (-0.55 rad); open peels outward & curls back (+1.15 rad)!
            local curlAng = Lerp(flare, -0.58 * v, 1.12 * v * v + 0.35 * v)
            local distOut = v * 46.0
            local thickness = Lerp(v, 9.5, 4.2)
            local widthScale = math.sin(math.Clamp(v * 0.85 + 0.15, 0, 1) * math.pi * 0.88)

            for iu = 0, segsArc do
                local u = (iu / segsArc) * 2 - 1 -- -1..+1 across lobe width
                local a = baseA + u * halfArc * (0.45 + 0.55 * widthScale)
                local radDir = rightDir * math.cos(a) + upOrtho * math.sin(a)
                local baseR  = Lerp(flare, 30, 36)

                local along = math.cos(curlAng) * distOut
                local outR  = baseR + math.sin(curlAng) * distOut
                -- Slight cup rounding across the lobe width
                local cup   = (1 - u * u) * 5.0

                local pOuter = headPos + radDir * (outR + cup) + downDir * along
                local pInner = pOuter - radDir * thickness - downDir * (thickness * 0.25)

                outGrid[iv][iu] = { pos = pOuter, norm = radDir }
                inGrid[iv][iu]  = { pos = pInner, norm = -radDir }
            end
        end

        for iv = 0, segsAlong - 1 do
            for iu = 0, segsArc - 1 do
                -- Outer pale sandy-tan skin
                local o00, o10 = outGrid[iv][iu],     outGrid[iv][iu + 1]
                local o01, o11 = outGrid[iv + 1][iu], outGrid[iv + 1][iu + 1]
                local or0, og0, ob0 = ShadeOrganic(o00.norm, viewDir, 0.78, 0.69, 0.54, 0.14, ambLum)
                local or1, og1, ob1 = ShadeOrganic(o01.norm, viewDir, 0.82, 0.71, 0.56, 0.16, ambLum)

                mesh.Position(o00.pos) mesh.Color(or0, og0, ob0, 255) mesh.AdvanceVertex()
                mesh.Position(o10.pos) mesh.Color(or0, og0, ob0, 255) mesh.AdvanceVertex()
                mesh.Position(o11.pos) mesh.Color(or1, og1, ob1, 255) mesh.AdvanceVertex()

                mesh.Position(o00.pos) mesh.Color(or0, og0, ob0, 255) mesh.AdvanceVertex()
                mesh.Position(o11.pos) mesh.Color(or1, og1, ob1, 255) mesh.AdvanceVertex()
                mesh.Position(o01.pos) mesh.Color(or1, og1, ob1, 255) mesh.AdvanceVertex()

                -- Inner wet coral-red fleshy mouth lining
                local i00, i10 = inGrid[iv][iu],     inGrid[iv][iu + 1]
                local i01, i11 = inGrid[iv + 1][iu], inGrid[iv + 1][iu + 1]
                local ir0, ig0, ib0 = ShadeOrganic(i00.norm, viewDir, 0.72, 0.18, 0.22, 0.28, ambLum)
                local ir1, ig1, ib1 = ShadeOrganic(i01.norm, viewDir, 0.88, 0.28, 0.30, 0.32, ambLum)

                mesh.Position(i00.pos) mesh.Color(ir0, ig0, ib0, 255) mesh.AdvanceVertex()
                mesh.Position(i11.pos) mesh.Color(ir1, ig1, ib1, 255) mesh.AdvanceVertex()
                mesh.Position(i10.pos) mesh.Color(ir0, ig0, ib0, 255) mesh.AdvanceVertex()

                mesh.Position(i00.pos) mesh.Color(ir0, ig0, ib0, 255) mesh.AdvanceVertex()
                mesh.Position(i01.pos) mesh.Color(ir1, ig1, ib1, 255) mesh.AdvanceVertex()
                mesh.Position(i11.pos) mesh.Color(ir1, ig1, ib1, 255) mesh.AdvanceVertex()
            end
        end
    end
    mesh.End()
end

function ENT:Draw()
    self:EnsureModels()
    if not IsValid(self.SphereMdl) then return end

    local now      = CurTime()
    local origin   = self:GetPos()
    local st       = self:GetCLState()
    local elapsed  = now - (self:GetStateStart() or now)
    local exposed  = self:GetTongueExposed()
    local hurt     = now < (self:GetTongueHurtEnd() or 0)
    local fullness = self:GetBellyFullness() or 0
    local aimYaw   = self:GetAimYaw()

    local breath    = 1.0 + math.sin(now * 2.4 + self:EntIndex()) * 0.04 + fullness * 0.14
    local chewPulse = (st == CL_CHEWING) and (math.sin(now * 13) * 0.14) or 0

    local S = 1.85
    local headOffset = Vector(0, 0, -96 * S)
    local flare = 0.0
    if st == CL_HESITATE then
        local t = math.Clamp(elapsed / 0.45, 0, 1)
        local tPos = self:GetExposedTonguePos()
        headOffset = (tPos - origin) + Vector(0, 0, 38)
        flare = math.sin(t * math.pi * 0.5)
    elseif st == CL_STAGGER then
        local tPos = self:GetExposedTonguePos()
        local shake = Vector(math.sin(now * 26) * 16, math.cos(now * 22) * 16, 0)
        headOffset = (tPos - origin) + Vector(0, 0, 38) + shake
        flare = 1.0
    elseif st == CL_LUNGE then
        local frac = math.Clamp(elapsed / 0.30, 0, 1)
        headOffset = LerpVector(frac, Vector(0, 0, -100 * S), self:GetStrikeTargetPos() - origin)
        flare = 0.92
    elseif st == CL_SWALLOW then
        local frac = math.Clamp(elapsed / 0.85, 0, 1)
        headOffset = LerpVector(frac, self:GetStrikeTargetPos() - origin, Vector(0, 0, -92 * S))
        flare = Lerp(frac, 0.80, 0.12)
    elseif self:GetHasWatchTarget() then
        local wDir = (self:GetWatchPos() - (origin + Vector(0, 0, -52 * S)))
        if wDir:LengthSqr() > 4 then
            wDir:Normalize()
            headOffset = Vector(wDir.x * 46, wDir.y * 46, -94 * S)
        end
        flare = 0.22 + math.sin(now * 3.0) * 0.05
    end

    local headPos = origin + headOffset
    self.LastHeadPos = headPos
    self.LastFlare   = flare

    local midCtrl  = LerpVector(0.45, origin, headPos) + Vector(math.sin(now * 1.8) * 6, math.cos(now * 1.6) * 6, -12)
    local neckDir  = (headPos - midCtrl)
    local downDir  = (neckDir:LengthSqr() > 4) and neckDir:GetNormalized() or Vector(0, 0, -1)
    local rightDir = downDir:Cross(Vector(0, 0, 1))
    if rightDir:LengthSqr() < 0.01 then rightDir = Vector(1, 0, 0) else rightDir:Normalize() end
    local upOrtho  = rightDir:Cross(downDir):GetNormalized()
    local neckAng  = downDir:Angle()

    local lightCol = render.GetLightColor(headPos)
    local ambLum   = math.Clamp(math.max(lightCol.x, lightCol.y, lightCol.z) * 1.35 + 0.38, 0.44, 1.15)
    local viewDir  = (EyePos() - headPos)
    if viewDir:LengthSqr() > 1 then viewDir:Normalize() else viewDir = Vector(1, 0, 0) end

    -- 1. Seamless Pale-Tan Segmented Zelda Accordion Body + 4-Lobe Peeling Coral-Red Maw!
    render.SetMaterial(SkinMeshMat)
    DrawAccordionBody(origin - Vector(0, 0, 2), midCtrl, headPos, now, breath, chewPulse, ambLum, viewDir)
    DrawZeldaFourLobeMaw(headPos, downDir, rightDir, upOrtho, flare, ambLum, viewDir)

    -- 2. Chunky Creamy-Ivory Blunt Tooth Nubs ringing the inner mouth lip (visible when opening!)
    if IsValid(self.SmallMdl) and flare > 0.12 then
        render.MaterialOverride(WhiteMat)
        local toothR = Lerp(flare, 20, 38)
        for i = 0, 11 do
            local a = (i / 12) * math.pi * 2 + 0.26
            local rad = rightDir * math.cos(a) + upOrtho * math.sin(a)
            local tPos = headPos + rad * toothR + downDir * Lerp(flare, 12, 22)
            local tDir = (downDir - rad * 0.25):GetNormalized()
            DrawPart(self.SmallMdl, tPos, tDir:Angle() + Angle(90, 0, 0), Vector(0.42, 0.42, 0.72), 0.94, 0.90, 0.78)
        end
    end

    -- 3. Iconic Glowing Orange-Amber Zelda Like Like Weak-Point Orb + Pink Tongue Stalk!
    if exposed then
        local tPos  = self:GetExposedTonguePos()
        local pulse = 1.0 + math.sin(now * 16.0) * 0.10
        local cr = 1.0
        local cg = hurt and 0.92 or (0.50 + math.sin(now * 10) * 0.08)
        local cb = hurt and 0.72 or 0.14

        -- Thick fleshy pink-red tongue stalk connecting orb up into the throat
        render.MaterialOverride(FleshMat)
        for sIdx = 1, 3 do
            local sf = sIdx / 4
            local sp = LerpVector(sf, headPos - downDir * 8, tPos)
            DrawPart(self.SmallMdl, sp, neckAng, Vector(0.95, 0.95, 1.35), 0.82, 0.26, 0.26)
        end

        -- Glowing bumpy orange-amber Like Like Stone Orb!
        render.MaterialOverride(WhiteMat)
        DrawPart(self.SphereMdl, tPos, Angle(0, now * 45, 0), Vector(0.92 * S * pulse, 0.92 * S * pulse, 0.92 * S * pulse), cr, cg, cb)
        if IsValid(self.SmallMdl) then
            for i = 0, 9 do
                local a = (i / 10) * math.pi * 2 + now * 0.8
                local zOff = ((i % 2 == 0) and (7 * S) or (-7 * S))
                local bPos = tPos + Vector(math.cos(a) * (13 * S), math.sin(a) * (13 * S), zOff)
                DrawPart(self.SmallMdl, bPos, Angle(0, 0, 0), Vector(0.55 * S * pulse, 0.55 * S * pulse, 0.55 * S * pulse), 1.0, hurt and 0.95 or 0.66, hurt and 0.80 or 0.22)
            end
        end
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end

function ENT:DrawTranslucent()
    local now = CurTime()
    local hp = self.LastHeadPos
    if not hp then return end

    -- Clear glossy saliva droplets dripping from the open Zelda Like Like maw
    if (self.LastFlare or 0) > 0.18 and now >= (self.NextDrool or 0) then
        self.NextDrool = now + math.Rand(0.18, 0.38)
        local a = math.Rand(0, math.pi * 2)
        local r = math.Rand(14, 34)
        self.DroolBeads[#self.DroolBeads + 1] = {
            pos  = hp + Vector(math.cos(a) * r, math.sin(a) * r, -16),
            born = now,
            life = math.Rand(0.85, 1.45),
            size = math.Rand(5.0, 9.0),
        }
    end

    render.SetMaterial(SlimeMat)
    for i = #self.DroolBeads, 1, -1 do
        local d = self.DroolBeads[i]
        local age = now - d.born
        if age >= d.life then
            table.remove(self.DroolBeads, i)
        else
            local zOff = -210 * age * age
            local alpha = math.Clamp((1 - age / d.life) * 195, 0, 195)
            render.DrawSprite(d.pos + Vector(0, 0, zOff), d.size, d.size * 1.5, Color(235, 225, 215, alpha))
        end
    end
end

-- Crisp 3D Weak-Point Indicator right next to the glowing Tongue Orb ONLY while exposed!
local cachedCeilingLikeLikes = {}
local nextCeilingLikeLikeScan = 0

hook.Add("PostDrawTranslucentRenderables", "CeilingLikeLike_WeakPointMarker", function(bDepth, bSkybox)
    if bSkybox then return end
    if BARNACLE_GIANT and BARNACLE_GIANT.ShowEscapeHints and not BARNACLE_GIANT.ShowEscapeHints() then return end
    local lp = LocalPlayer()
    if not IsValid(lp) then return end
    local now = CurTime()
    if now >= nextCeilingLikeLikeScan then
        nextCeilingLikeLikeScan = now + 0.25
        cachedCeilingLikeLikes = ents.FindByClass("ent_zelda_ceiling_likelike")
    end
    if #cachedCeilingLikeLikes == 0 then return end
    local eyeAng = EyeAngles()

    for _, ent in ipairs(cachedCeilingLikeLikes) do
        if IsValid(ent) and not ent:IsDormant() and ent:GetTongueExposed() then
            local tPos = ent:GetExposedTonguePos()
            if tPos:DistToSqr(lp:GetPos()) <= (950 * 950) then
                local hp    = math.max(0, ent:GetTongueHP() or 180)
                local maxHP = math.max(1, ent:GetTongueMaxHP() or 180)
                local frac  = math.Clamp(hp / maxHP, 0, 1)

                local ang = Angle(0, eyeAng.y - 90, 90)
                cam.Start3D2D(tPos + Vector(0, 0, -24), ang, 0.14)
                    draw.RoundedBox(6, -110, -24, 220, 40, Color(20, 12, 8, 220))
                    surface.SetDrawColor(255, 145, 50, 245)
                    surface.DrawOutlinedRect(-110, -24, 220, 40, 2)
                    draw.SimpleText("SHOOT TONGUE WEAK POINT!", "DermaDefaultBold", 0, -11, Color(255, 185, 75), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                    draw.RoundedBox(3, -96, 1, 192, 10, Color(45, 24, 16, 220))
                    draw.RoundedBox(3, -96, 1, 192 * frac, 10, Color(255, 120, 42, 245))
                cam.End3D2D()
            end
        end
    end
end)
