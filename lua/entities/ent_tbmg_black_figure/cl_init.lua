include("shared.lua")

-- Pure pitch-black UnlitGeneric material: absorbs/reflects ZERO light,
-- completely immune to flashlights, dynamic lights, and map lighting!
local MAT_VOID_BLACK = CreateMaterial("tbmg_void_black_figure_v1", "UnlitGeneric", {
    ["$basetexture"] = "color/black",
    ["$color2"]      = "[0 0 0]",
    ["$model"]       = 1,
    ["$nolod"]       = 1,
    ["$nocull"]      = 0,
})

function ENT:Initialize()
    self:DrawShadow(false)
end

function ENT:Draw()
    render.SuppressEngineLighting(true)
    render.SetColorModulation(0, 0, 0)
    render.MaterialOverride(MAT_VOID_BLACK)

    self:DrawModel()

    render.MaterialOverride(nil)
    render.SetColorModulation(1, 1, 1)
    render.SuppressEngineLighting(false)
end
