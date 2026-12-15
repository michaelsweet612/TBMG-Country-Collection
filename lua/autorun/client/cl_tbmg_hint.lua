-- Guides (how to get out of something, what a key does) show as the game's own hints, not in chat.

net.Receive("TBMG_Hint", function()
    local text = net.ReadString()
    notification.AddLegacy("Hint: " .. text, NOTIFY_HINT, 9)
    surface.PlaySound("ambient/water/drip" .. math.random(1, 4) .. ".wav")
end)
