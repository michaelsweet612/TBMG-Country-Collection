include("shared.lua")

local FLAG_TEXTURE = "tbmg/flags/tbmg_country_usa_flag.png"

function ENT:Initialize()
    self:SetRenderBounds(Vector(-24, -40, -6), Vector(148, 40, 256))
    self.PoleCyl      = nil
    self.PoleCube     = nil
    self.FinialSphere = nil
end

function ENT:OnRemove()
    if TBMG_FLAGPOLE and TBMG_FLAGPOLE.Cleanup then
        TBMG_FLAGPOLE.Cleanup(self)
    end
end

function ENT:Draw()
    if TBMG_FLAGPOLE and TBMG_FLAGPOLE.Draw then
        -- Native 1.903 aspect ratio (118 x 62)
        TBMG_FLAGPOLE.Draw(self, FLAG_TEXTURE, 118, 62)
    end
end
