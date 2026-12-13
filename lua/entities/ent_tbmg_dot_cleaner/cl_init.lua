include("shared.lua")

local CONE = "models/props_junk/trafficcone001a.mdl"

function ENT:Initialize()
    self:SetRenderBounds(Vector(-40, -40, -4), Vector(60, 40, 170))
    self:AddCallback("BuildBonePositions", function(ent)
        if not ent.GetCarrying or not ent:GetCarrying() or not TBMG_ADS or not TBMG_ADS.Aim then return end
        local f, r, u = ent:GetForward(), ent:GetRight(), ent:GetUp()
        for side, out in pairs({ L = -1, R = 1 }) do                      -- elbows in, hands out in front
            local up = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_UpperArm")
            local fore = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_Forearm")
            local hand = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
            if up and fore and hand then
                TBMG_ADS.Aim(ent, up, fore, (f * 0.45 + r * (0.18 * out) - u * 0.87):GetNormalized())
                TBMG_ADS.Aim(ent, fore, hand, (f * 0.96 - r * (0.1 * out) + u * 0.1):GetNormalized())
            end
        end
    end)
end

function ENT:Draw()
    if self:GetWalking() then
        self:SetPoseParameter("move_x", 1)
        self:SetPoseParameter("move_y", 0)
    end
    self:InvalidateBoneCache()
    self:SetupBones()
    self:DrawModel()
    if TBMG_VEST then TBMG_VEST.Wear(self, "dot") end

    local n = self:GetCones()
    if n > 0 then
        if not IsValid(self.ConeMdl) then
            self.ConeMdl = ClientsideModel(CONE, RENDERGROUP_OPAQUE)
            if not IsValid(self.ConeMdl) then return end
            self.ConeMdl:SetNoDraw(true)
        end
        local base = self:LocalToWorld(Vector(18, 0, 46))
        for i = 0, n - 1 do
            self.ConeMdl:SetPos(base + Vector(0, 0, i * 3.5))      -- nested into each other
            self.ConeMdl:SetAngles(self:GetAngles())
            self.ConeMdl:SetupBones()
            self.ConeMdl:DrawModel()
        end
    end
end

function ENT:OnRemove()
    if IsValid(self.ConeMdl) then self.ConeMdl:Remove() end
end
