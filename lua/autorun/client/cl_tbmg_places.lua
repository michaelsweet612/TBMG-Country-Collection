--[[===========================================================================
    What you see and hear of TbMg City's working places: the fountain's water, the bank's alarm, the
    bedroom in the Haunted Mansion, and its mirrors (which only work while you are on its grounds).

    The server half is sv_tbmg_places.lua.
===========================================================================--]]

if not CLIENT then return end

local ours
local function ourMap()
    if ours == nil then ours = string.StartWith(game.GetMap(), "tbmg_main_city") end
    return ours
end

local function within(pos, a, b)
    return pos.x >= math.min(a.x, b.x) and pos.x <= math.max(a.x, b.x)
        and pos.y >= math.min(a.y, b.y) and pos.y <= math.max(a.y, b.y)
        and pos.z >= math.min(a.z, b.z) and pos.z <= math.max(a.z, b.z)
end

-- ============================================================================
-- THE FOUNTAIN AND THE ALARM
-- ============================================================================
local water, alarm, waterAt, alarmAt, nextDrop, emitter

local function speaker(pos)
    local e = ClientsideModel("models/hunter/plates/plate.mdl")
    e:SetPos(pos)
    e:SetNoDraw(true)
    return e
end

local function loop(current, holder, on, pos, path, level, volume)
    if on and not current then
        if not IsValid(holder) then holder = speaker(pos) end
        current = CreateSound(holder, path)
        current:SetSoundLevel(level)
        current:PlayEx(volume, 100)
    elseif not on and current then
        current:Stop()
        current = nil
    end
    return current, holder
end

hook.Add("Think", "TBMG_PlacesSounds", function()
    if not ourMap() then return end
    local now = CurTime()
    local fountain = GetGlobalVector("tbmg_fountain_pos", vector_origin)
    local running = GetGlobalBool("tbmg_fountain", false)
    water, waterAt = loop(water, waterAt, running, fountain, "ambient/water/water_flow_loop1.wav", 75, 1)

    local ringing = now < GetGlobalFloat("tbmg_alarm_until", 0)
    local vault = GetGlobalVector("tbmg_vault_pos", vector_origin)
    alarm, alarmAt = loop(alarm, alarmAt, ringing, vault, "ambient/alarms/combine_bank_alarm_loop4.wav", 95, 1)
    if ringing then
        local light = DynamicLight(4571)
        if light then
            light.pos = vault
            light.r, light.g, light.b = 255, 20, 10
            light.brightness = (math.sin(now * 8) > 0) and 4 or 0
            light.Size, light.Decay, light.DieTime = 600, 0, now + 0.1
        end
    end

    if running and now >= (nextDrop or 0) and LocalPlayer():GetPos():DistToSqr(fountain) < 3000 * 3000 then
        nextDrop = now + 0.04
        emitter = emitter or ParticleEmitter(fountain)
        if not emitter then return end
        for _ = 1, 5 do
            local a = math.Rand(0, math.pi * 2)
            local p = emitter:Add("effects/splash2", fountain)
            if p then
                p:SetVelocity(Vector(math.cos(a) * math.Rand(25, 70), math.sin(a) * math.Rand(25, 70), math.Rand(90, 180)))
                p:SetGravity(Vector(0, 0, -420))
                p:SetDieTime(1.15)
                p:SetStartSize(3)
                p:SetEndSize(9)
                p:SetStartAlpha(190)
                p:SetEndAlpha(0)
                p:SetColor(190, 215, 240)
            end
        end
    end
end)

-- ============================================================================
-- THE BEDROOM: covered in blood, until you have left it and looked away. Then it never was.
-- ============================================================================
local blood = { round = -1, entered = false, gone = false }
local bloodMat
local splats

local function makeSplats(a, b)
    local rng = 1
    local function rand(lo, hi)
        rng = (rng * 16807) % 2147483647
        return lo + (hi - lo) * (rng / 2147483647)
    end
    local x0, x1 = math.min(a.x, b.x), math.max(a.x, b.x)
    local y0, y1 = math.min(a.y, b.y), math.max(a.y, b.y)
    local z0, z1 = a.z, b.z
    local out = {}
    local function add(pos, normal, size) out[#out + 1] = { pos = pos, normal = normal, size = size, turn = rand(0, 360) } end
    for i = 1, 26 do add(Vector(rand(x0 + 20, x1 - 20), rand(y0 + 20, y1 - 20), z0 + 1.2 + i * 0.01), Vector(0, 0, 1), rand(40, 110)) end
    for i = 1, 10 do add(Vector(rand(x0 + 30, x1 - 30), rand(y0 + 30, y1 - 30), z1 - 1 - i * 0.01), Vector(0, 0, -1), rand(30, 90)) end
    for i = 1, 14 do
        add(Vector(rand(x0 + 20, x1 - 20), y0 + 1 + i * 0.01, rand(z0 + 20, z1 - 20)), Vector(0, 1, 0), rand(36, 100))
        add(Vector(rand(x0 + 20, x1 - 20), y1 - 1 - i * 0.01, rand(z0 + 20, z1 - 20)), Vector(0, -1, 0), rand(36, 100))
        add(Vector(x1 - 1 - i * 0.01, rand(y0 + 20, y1 - 20), rand(z0 + 20, z1 - 20)), Vector(-1, 0, 0), rand(36, 100))
        add(Vector(x0 + 1 + i * 0.01, rand(y0 + 20, y1 - 20), rand(z0 + 20, z1 - 20)), Vector(1, 0, 0), rand(36, 100))
    end
    return out
end

hook.Add("PostDrawTranslucentRenderables", "TBMG_Blood", function(depth, sky)
    if depth or sky or not ourMap() then return end
    local a, b = GetGlobalVector("tbmg_blood_a", vector_origin), GetGlobalVector("tbmg_blood_b", vector_origin)
    if a == vector_origin then return end
    local round = GetGlobalInt("tbmg_haunt_round", 0)
    if blood.round ~= round then blood.round, blood.entered, blood.gone, splats = round, false, false, nil end
    if blood.gone then return end
    local eye = EyePos()
    local mid = (a + b) / 2
    if eye:DistToSqr(mid) > 900 * 900 then
        if blood.entered then blood.gone = true end
        return
    end
    if within(eye, a, b) then
        blood.entered = true
    elseif blood.entered and EyeAngles():Forward():Dot((mid - eye):GetNormalized()) < 0.35 then
        blood.gone = true                                   -- out of the room and looking elsewhere
        return
    end
    bloodMat = bloodMat or Material("tbmg/fx/blood")
    splats = splats or makeSplats(a, b)
    local c = render.GetLightColor(mid)
    local glow = math.Clamp((c.x + c.y + c.z) / 3 * 2.2 + 0.35, 0.3, 1)
    local tint = Color(255 * glow, 255 * glow, 255 * glow, 255)
    render.SetMaterial(bloodMat)
    for _, s in ipairs(splats) do
        render.DrawQuadEasy(s.pos, s.normal, s.size, s.size, tint, s.turn)
    end
end)

-- ============================================================================
-- THE MIRRORS
-- ============================================================================
local MIRRORS = { "tbmg_mirror_bath", "tbmg_mirror_ritual", "tbmg_mirror_hall" }
local HALF_W, HALF_H = 26, 38

local rt, mirrorMat
local drawing = false            -- true while the reflected view is being rendered
local active                     -- { name, pos, normal } of the mirror that is working
local stare = 0
local ghost, ghostUntil          -- the face in the bathroom mirror
local asked = 0

local function pick()
    local a, b = GetGlobalVector("tbmg_haunt_a", vector_origin), GetGlobalVector("tbmg_haunt_b", vector_origin)
    local ply = LocalPlayer()
    if a == vector_origin or not IsValid(ply) or not within(ply:GetPos(), a, b) then return nil end
    local eye, look = EyePos(), EyeAngles():Forward()
    local best, bestDist
    for _, name in ipairs(MIRRORS) do
        local pos = GetGlobalVector(name, vector_origin)
        local normal = Angle(0, GetGlobalInt(name .. "_yaw", 0), 0):Forward()
        local to = pos - eye
        local dist = to:LengthSqr()
        if pos ~= vector_origin and dist < 420 * 420 and (eye - pos):Dot(normal) > 2 and look:Dot(to:GetNormalized()) > 0.3
            and (not best or dist < bestDist) then
            local tr = util.TraceLine({ start = eye, endpos = pos + normal * 4, mask = MASK_OPAQUE, filter = ply })
            if tr.Fraction > 0.96 then best, bestDist = { name = name, pos = pos, normal = normal }, dist end
        end
    end
    return best
end

local function corners(m)
    local right = m.normal:Angle():Right()
    local up = Vector(0, 0, 1)
    local at = m.pos + m.normal * 0.4
    return at + right * HALF_W + up * HALF_H, at - right * HALF_W + up * HALF_H,
        at - right * HALF_W - up * HALF_H, at + right * HALF_W - up * HALF_H
end

hook.Add("RenderScene", "TBMG_Mirror", function(origin, angles, fov)
    if drawing or not ourMap() then return end
    active = pick()
    if not active then return end
    rt = rt or GetRenderTargetEx("tbmg_mirror_rt", ScrW(), ScrH(), RT_SIZE_FULL_FRAME_BUFFER, MATERIAL_RT_DEPTH_SEPARATE, 0, 0, IMAGE_FORMAT_BGRA8888)
    local n, p = active.normal, active.pos
    local from = origin - n * (2 * (origin - p):Dot(n))
    local f, u = angles:Forward(), angles:Up()
    f = f - n * (2 * f:Dot(n))
    u = u - n * (2 * u:Dot(n))

    drawing = true
    render.PushRenderTarget(rt)
    render.Clear(0, 0, 0, 255, true, true)
    local was = render.EnableClipping(true)
    render.PushCustomClipPlane(n, n:Dot(p) + 0.6)
    render.RenderView({ origin = from, angles = f:AngleEx(u), fov = fov, x = 0, y = 0, w = ScrW(), h = ScrH(),
        drawviewmodel = false, drawhud = false, dopostprocess = false, zfar = 1600 })      -- only the room and what is near it
    render.PopCustomClipPlane()
    render.EnableClipping(was)
    render.PopRenderTarget()
    drawing = false
end)

-- you can see yourself in them
hook.Add("ShouldDrawLocalPlayer", "TBMG_Mirror", function()
    if drawing then return true end
end)

hook.Add("PostDrawOpaqueRenderables", "TBMG_Mirror", function(depth, sky)
    if depth or sky then return end
    if drawing then
        -- the thing behind you exists only in the reflection
        if IsValid(ghost) and active and active.name == "tbmg_mirror_bath" then
            render.SetBlend(0.7)
            ghost:DrawModel()
            render.SetBlend(1)
        end
        return
    end
    if not active or not rt then return end
    mirrorMat = mirrorMat or CreateMaterial("tbmg_mirror_glass", "UnlitGeneric", { ["$basetexture"] = "tbmg_mirror_rt", ["$ignorez"] = 1 })
    mirrorMat:SetTexture("$basetexture", rt)
    local a, b, c, d = corners(active)

    render.ClearStencil()
    render.SetStencilEnable(true)
    render.SetStencilWriteMask(255)
    render.SetStencilTestMask(255)
    render.SetStencilReferenceValue(1)
    render.SetStencilCompareFunction(STENCIL_ALWAYS)
    render.SetStencilPassOperation(STENCIL_REPLACE)
    render.SetStencilFailOperation(STENCIL_KEEP)
    render.SetStencilZFailOperation(STENCIL_KEEP)
    render.OverrideColorWriteEnable(true, false)
    render.SetColorMaterial()
    render.DrawQuad(a, b, c, d, color_white)
    render.OverrideColorWriteEnable(false)
    render.SetStencilCompareFunction(STENCIL_EQUAL)
    render.SetStencilPassOperation(STENCIL_KEEP)
    cam.Start2D()
    surface.SetMaterial(mirrorMat)
    surface.SetDrawColor(214, 222, 228, 255)
    surface.DrawTexturedRectUV(0, 0, ScrW(), ScrH(), 1, 0, 0, 1)       -- a mirror swaps left and right
    cam.End2D()
    render.SetStencilEnable(false)
end)

local function gone()
    if IsValid(ghost) then ghost:Remove() end
    ghost, ghostUntil = nil, nil
end

hook.Add("Think", "TBMG_MirrorStare", function()
    if not ourMap() then return end
    local ply = LocalPlayer()
    if IsValid(ghost) and (not active or active.name ~= "tbmg_mirror_bath" or CurTime() > ghostUntil) then
        gone()
        stare = -8                                  -- not again straight away
    end
    if not active or not IsValid(ply) or not ply:Alive() then stare = math.min(stare, 0) return end
    local to = (active.pos - EyePos()):GetNormalized()
    if EyeAngles():Forward():Dot(to) < 0.94 or EyePos():DistToSqr(active.pos) > 220 * 220 then
        stare = math.min(stare, 0)
        return
    end
    stare = stare + FrameTime()
    if active.name == "tbmg_mirror_bath" and stare > 5 and not IsValid(ghost) then
        ghost = ClientsideModel("models/player/corpse1.mdl", RENDERGROUP_OTHER)
        if IsValid(ghost) then
            local back = EyeAngles():Forward()
            back.z = 0
            back:Normalize()
            local side = back:Angle():Right()
            local at = ply:GetPos() - back * 52 + side * 18
            ghost:SetPos(at)
            ghost:SetAngles(Angle(0, back:Angle().y, 0))
            ghost:SetNoDraw(true)
            ghost:SetSequence(ghost:LookupSequence("idle_all_01"))
            ghostUntil = CurTime() + 3.5
            surface.PlaySound("ambient/levels/citadel/strange_talk" .. math.random(3, 6) .. ".wav")
        end
    elseif active.name == "tbmg_mirror_ritual" and stare > 4.5 and CurTime() > asked then
        asked = CurTime() + 20
        net.Start("tbmg_ghost_stare")
        net.SendToServer()
    end
end)
