--[[===========================================================================
    MCPD name tags. Every officer gets one when they report for duty: most are
    McGees, the rest wear a unit number. Read by cl_tbmg_vest.lua.
===========================================================================--]]

local FIRST = {
    "Magee", "Waffles", "Spaghetti", "Toaster", "Biscuit", "Thunderpants", "Chicken Nugget", "Sir Honks", "Yeetus", "Beans",
    "Microwave", "Pickles", "Lasagna", "Kevin 2", "Soggy", "Chaos", "Gravy", "Doorknob", "Pancake", "Goblin",
    "Sprinkles", "Bonkers", "Meatball", "Turbo", "Crouton", "Noodle", "Moist", "Air Fryer", "Wet Sock", "Cheese Wheel",
    "Mayonnaise", "Trash Panda", "Stapler", "Tax Evasion", "Flip Flop", "Dr. Yeehaw", "Grandma", "Boomstick",
    "Unsupervised", "Banana Hammer", "Lord Fart", "Sneeze", "Kazoo", "Bucket", "Toenail", "Discount Batman",
}

local function NameTag()
    local roll = math.random()
    if roll < 0.2 then return "UNIT\n" .. math.random(1, 9) .. "-" .. math.random(10, 99) end
    if roll < 0.35 then return "Magee\nMcGee" end           -- there are a lot of Magee McGees
    return FIRST[math.random(#FIRST)] .. "\nMcGee"
end

function TBMG_GiveNameTag(npc)
    if IsValid(npc) and npc:GetNWString("MCPD_NameTag", "") == "" then
        npc:SetNWString("MCPD_NameTag", NameTag())
    end
end
