--[[===========================================================================
    MCPD Command Terminal — Shared Definition
    ---------------------------------------------------------------------------
    Admin-Restricted Dispatch & Judgment Waiver Command Console for
    "TbMg's Country Collection".
===========================================================================--]]

ENT.Type        = "anim"
ENT.Base        = "base_anim"
ENT.PrintName   = "MCPD Terminal"
ENT.Author      = "TbMg's Country Collection"
ENT.Category    = "TbMg's Country Collection"
ENT.Spawnable   = true
ENT.AdminOnly   = true
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Bool", 0, "CivilWarActive")
    self:NetworkVar("Int",  0, "WantedCount")
    self:NetworkVar("Int",  1, "PoliceCount")
end
