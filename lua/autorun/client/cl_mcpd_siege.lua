--[[===========================================================================
    Client Visuals for MCPD Active Search Mode, Megaphone Officer, & SWAT C4
    - Draws a sculpted 3D Police Megaphone in the right hand of any officer
      with `GetNWBool("MCPD_HoldingMegaphone", false)`.
    - Draws a crisp blinking red LED & pulsing dynamic light on planted SWAT
      breaching C4 charges (`GetNWBool("MCPD_SiegeC4", false)`).
    - Renders dramatic C4 door-breach blast particles on `MCPD_SiegeBlastFX`.
    - Shows a clean top-center megaphone / negotiation / search status banner
      on `MCPD_MegaphoneCallout`.
===========================================================================--]]

if not CLIENT then return end

local MegaphoneParts = nil
local MatSpriteGlow  = Material("sprites/light_glow02_add")

local Banner = {
    speaker = "",
    message = "",
    mode    = "demand",
    untilT  = 0,
    startT  = 0,
}

local MODE_COLORS = {
    demand    = Color(55, 145, 255),
    negotiate = Color(255, 195, 45),
    mirror    = Color(80, 240, 150),
    swat      = Color(245, 70, 55),
    c4        = Color(255, 85, 30),
    search    = Color(255, 175, 45),
    giveup    = Color(110, 215, 130),
}

local function CreateMegaphoneModels()
    if MegaphoneParts then return MegaphoneParts end
    local function mk(mdl, mat, col)
        local e = ClientsideModel(mdl, RENDERGROUP_OPAQUE)
        if not IsValid(e) then return nil end
        e:SetNoDraw(true)
        if mat then e:SetMaterial(mat) end
        if col then e:SetColor(col) end
        return e
    end

    MegaphoneParts = {
        -- White megaphone cone / bell
        cone   = mk("models/hunter/misc/cone1x1.mdl", "models/debug/debugwhite", Color(235, 238, 244)),
        -- Police navy blue body housing
        body   = mk("models/hunter/tubes/tube1x1x1.mdl", "models/debug/debugwhite", Color(34, 62, 118)),
        -- Dark rubber pistol grip handle
        handle = mk("models/hunter/blocks/cube025x025x025.mdl", "models/debug/debugwhite", Color(38, 40, 44)),
        -- Red/dark front rim
        rim    = mk("models/hunter/tubes/tube1x1x1.mdl", "models/debug/debugwhite", Color(42, 46, 54)),
    }
    return MegaphoneParts
end

local function DrawMegaphoneOnOfficer(npc)
    local parts = CreateMegaphoneModels()
    if not parts then return end

    local bone = npc:LookupBone("ValveBiped.Bip01_R_Hand")
    local pos, ang
    if bone then
        local m = npc:GetBoneMatrix(bone)
        if m then
            pos, ang = m:GetTranslation(), m:GetAngles()
        end
    end
    if not pos then
        pos = npc:EyePos() + npc:GetForward() * 14 - Vector(0, 0, 12)
        ang = npc:GetAngles()
    else
        -- Aim megaphone forward toward where the officer is facing (held up near mouth/shoulder)
        local faceAng = npc:GetAngles()
        pos = npc:EyePos() + faceAng:Forward() * 13 + faceAng:Right() * 5 - Vector(0, 0, 5)
        ang = Angle(faceAng.p - 6, faceAng.y, 0)
    end

    local fwd, right, up = ang:Forward(), ang:Right(), ang:Up()

    -- Draw cone bell pointing forward
    if IsValid(parts.cone) then
        local m = Matrix()
        m:Scale(Vector(0.22, 0.22, 0.26))
        parts.cone:EnableMatrix("RenderMultiply", m)
        local cAng = Angle(ang.p, ang.y, ang.r)
        cAng:RotateAroundAxis(right, -90)
        parts.cone:SetPos(pos + fwd * 8.5)
        parts.cone:SetAngles(cAng)
        parts.cone:SetupBones()
        render.SetColorModulation(0.92, 0.94, 0.98)
        parts.cone:DrawModel()
    end

    -- Draw blue cylindrical rear speaker housing
    if IsValid(parts.body) then
        local m = Matrix()
        m:Scale(Vector(0.11, 0.11, 0.14))
        parts.body:EnableMatrix("RenderMultiply", m)
        local bAng = Angle(ang.p, ang.y, ang.r)
        bAng:RotateAroundAxis(right, 90)
        parts.body:SetPos(pos + fwd * 0.5)
        parts.body:SetAngles(bAng)
        parts.body:SetupBones()
        render.SetColorModulation(0.14, 0.26, 0.52)
        parts.body:DrawModel()
    end

    -- Draw pistol grip handle below housing
    if IsValid(parts.handle) then
        local m = Matrix()
        m:Scale(Vector(0.22, 0.16, 0.58))
        parts.handle:EnableMatrix("RenderMultiply", m)
        parts.handle:SetPos(pos + fwd * 1.5 - up * 4.5)
        parts.handle:SetAngles(ang + Angle(14, 0, 0))
        parts.handle:SetupBones()
        render.SetColorModulation(0.16, 0.17, 0.19)
        parts.handle:DrawModel()
    end

    render.SetColorModulation(1, 1, 1)
end

local function DrawMirrorGunOnSWAT(npc)
    local parts = CreateMegaphoneModels()
    if not parts then return end

    local faceAng = npc:GetAngles()
    local fwd, right = faceAng:Forward(), faceAng:Right()
    local basePos = npc:GetPos() + Vector(0, 0, 32) + fwd * 12 + right * 6
    local wandAng = Angle(38, faceAng.y, 0)
    local wFwd = wandAng:Forward()

    -- Glowing green handheld monitor
    if IsValid(parts.handle) then
        local m = Matrix()
        m:Scale(Vector(0.14, 0.42, 0.30))
        parts.handle:EnableMatrix("RenderMultiply", m)
        parts.handle:SetPos(basePos + Vector(0, 0, 4))
        parts.handle:SetAngles(Angle(-18, faceAng.y, 0))
        parts.handle:SetupBones()
        render.SetColorModulation(0.14, 0.92, 0.48)
        parts.handle:DrawModel()
    end

    -- Slim black fiber-optic rod angled down underneath the door!
    if IsValid(parts.body) then
        local m = Matrix()
        m:Scale(Vector(0.018, 0.018, 0.65))
        parts.body:EnableMatrix("RenderMultiply", m)
        local rAng = Angle(wandAng.p, wandAng.y, 0)
        rAng:RotateAroundAxis(rAng:Right(), 90)
        parts.body:SetPos(basePos + wFwd * 16)
        parts.body:SetAngles(rAng)
        parts.body:SetupBones()
        render.SetColorModulation(0.12, 0.13, 0.15)
        parts.body:DrawModel()
    end

    -- Glowing green camera lens tip right at floor gap under door
    local tipPos = basePos + wFwd * 34
    render.SetMaterial(MatSpriteGlow)
    render.DrawSprite(tipPos, 14, 14, Color(65, 255, 130, 225))
    render.SetColorModulation(1, 1, 1)
end

local function DrawBatteringRamOnSWAT(npc)
    local parts = CreateMegaphoneModels()
    if not parts then return end

    local faceAng = npc:GetAngles()
    local fwd, right = faceAng:Forward(), faceAng:Right()
    local ramPos = npc:GetPos() + Vector(0, 0, 42) + fwd * 16 + right * 4
    local rAng = Angle(faceAng.p, faceAng.y, 0)
    rAng:RotateAroundAxis(rAng:Right(), 90)

    -- Heavy black steel ram cylinder
    if IsValid(parts.body) then
        local m = Matrix()
        m:Scale(Vector(0.095, 0.095, 0.42))
        parts.body:EnableMatrix("RenderMultiply", m)
        parts.body:SetPos(ramPos)
        parts.body:SetAngles(rAng)
        parts.body:SetupBones()
        render.SetColorModulation(0.12, 0.13, 0.15)
        parts.body:DrawModel()

        -- High-vis yellow collar near impact head
        local ym = Matrix()
        ym:Scale(Vector(0.102, 0.102, 0.04))
        parts.body:EnableMatrix("RenderMultiply", ym)
        parts.body:SetPos(ramPos + fwd * 9)
        parts.body:SetAngles(rAng)
        parts.body:SetupBones()
        render.SetColorModulation(0.92, 0.72, 0.12)
        parts.body:DrawModel()
    end

    -- Flat impact face
    if IsValid(parts.handle) then
        local m = Matrix()
        m:Scale(Vector(0.18, 0.36, 0.36))
        parts.handle:EnableMatrix("RenderMultiply", m)
        parts.handle:SetPos(ramPos + fwd * 13)
        parts.handle:SetAngles(faceAng)
        parts.handle:SetupBones()
        render.SetColorModulation(0.24, 0.26, 0.30)
        parts.handle:DrawModel()
    end
    render.SetColorModulation(1, 1, 1)
end

hook.Add("PostDrawOpaqueRenderables", "MCPD_Siege_DrawMegaphoneAndC4", function()
    local now = CurTime()

    -- Draw megaphone, mirror gun, or battering ram on SWAT/MCPD officers
    for _, ent in ipairs(ents.FindByClass("npc_metropolice")) do
        if IsValid(ent) then
            if ent:GetNWBool("MCPD_HoldingMegaphone", false) then
                DrawMegaphoneOnOfficer(ent)
            elseif ent:GetNWBool("MCPD_UsingMirrorGun", false) then
                DrawMirrorGunOnSWAT(ent)
            elseif ent:GetNWBool("MCPD_HoldingBatteringRam", false) then
                DrawBatteringRamOnSWAT(ent)
            end
        end
    end

    -- Draw blinking red armed LED on planted SWAT breaching C4 charges
    for _, ent in ipairs(ents.FindByClass("prop_dynamic")) do
        if IsValid(ent) and ent:GetNWBool("MCPD_SiegeC4", false) then
            local detTime = ent:GetNWFloat("MCPD_SiegeC4DetTime", now + 2)
            local rem = math.max(0.05, detTime - now)
            local rate = math.Clamp(3.5 + (3.4 - rem) * 3.8, 3.5, 16)
            local blink = math.sin(now * rate * math.pi) > 0
            if blink then
                local ledPos = ent:GetPos() + ent:GetUp() * 2.5
                render.SetMaterial(MatSpriteGlow)
                render.DrawSprite(ledPos, 18, 18, Color(255, 35, 25, 240))
                render.DrawSprite(ledPos, 8, 8, Color(255, 220, 200, 255))

                local dl = DynamicLight(ent:EntIndex())
                if dl then
                    dl.pos        = ledPos
                    dl.r          = 255
                    dl.g          = 35
                    dl.b          = 20
                    dl.brightness = 2.6
                    dl.decay      = 1200
                    dl.size       = 110
                    dl.dietime    = now + 0.1
                end
            end
        end
    end
end)

net.Receive("MCPD_MegaphoneCallout", function()
    local speaker = net.ReadString()
    local message = net.ReadString()
    local mode    = net.ReadString()
    local now     = CurTime()

    Banner.speaker = speaker
    Banner.message = message
    Banner.mode    = mode
    Banner.startT  = now
    Banner.untilT  = now + 6.2

    surface.PlaySound(mode == "giveup" and "buttons/button15.wav" or "npc/metropolice/vo/on1.wav")
end)

net.Receive("MCPD_SiegeBlastFX", function()
    local pos = net.ReadVector()
    local dir = net.ReadVector()

    local dl = DynamicLight(math.random(70000, 79999))
    if dl then
        dl.pos        = pos
        dl.r          = 255
        dl.g          = 165
        dl.b          = 65
        dl.brightness = 6.5
        dl.decay      = 2400
        dl.size       = 520
        dl.dietime    = CurTime() + 0.35
    end

    local em = ParticleEmitter(pos)
    if not em then return end

    for i = 1, 22 do
        local p = em:Add("particles/flamelet" .. math.random(1, 5), pos + VectorRand() * 14)
        if p then
            p:SetVelocity(dir * math.Rand(160, 460) + VectorRand() * 140)
            p:SetDieTime(math.Rand(0.3, 0.7))
            p:SetStartAlpha(255)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(24, 52))
            p:SetEndSize(math.Rand(75, 130))
            p:SetColor(255, math.random(140, 210), 65)
            p:SetAirResistance(140)
        end
    end

    for i = 1, 26 do
        local p = em:Add("particle/smokesprites_000" .. math.random(1, 9), pos + VectorRand() * 20)
        if p then
            p:SetVelocity(dir * math.Rand(90, 340) + VectorRand() * 110 + Vector(0, 0, 50))
            p:SetDieTime(math.Rand(1.4, 2.8))
            p:SetStartAlpha(185)
            p:SetEndAlpha(0)
            p:SetStartSize(math.Rand(35, 65))
            p:SetEndSize(math.Rand(130, 210))
            local g = math.random(42, 76)
            p:SetColor(g, g, g)
            p:SetAirResistance(95)
        end
    end

    em:Finish()
end)

hook.Add("HUDPaint", "MCPD_Siege_MegaphoneBanner", function()
    local now = CurTime()
    if now >= Banner.untilT or Banner.message == "" then return end

    local fadeIn  = math.Clamp((now - Banner.startT) / 0.22, 0, 1)
    local fadeOut = math.Clamp((Banner.untilT - now) / 0.65, 0, 1)
    local alpha   = math.min(fadeIn, fadeOut)
    if alpha <= 0.01 then return end

    local accent = MODE_COLORS[Banner.mode] or MODE_COLORS.demand
    local sw = ScrW()
    local boxW = math.min(760, sw - 80)
    local boxH = 68
    local x = math.floor((sw - boxW) * 0.5)
    local y = 76

    draw.RoundedBox(8, x, y, boxW, boxH, Color(14, 18, 26, math.floor(220 * alpha)))
    surface.SetDrawColor(accent.r, accent.g, accent.b, math.floor(245 * alpha))
    surface.DrawRect(x, y, 6, boxH)
    surface.DrawOutlinedRect(x, y, boxW, boxH, 1)

    draw.SimpleText(Banner.speaker, "DermaDefaultBold", x + 18, y + 12, Color(accent.r, accent.g, accent.b, math.floor(255 * alpha)), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    draw.SimpleText(Banner.message, "DermaDefault", x + 18, y + 34, Color(240, 244, 250, math.floor(255 * alpha)), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
end)
