--[[===========================================================================
    MCPD — Main City Police Department (Client Uniform Stripes, Surrender/Bribe,
    Prison Guard Menu, 4-Difficulty Tic-Tac-Toe, & Unified TBMG Settings)
    ---------------------------------------------------------------------------
    Handles:
      1. Regular HL2 Metrocop appearance + ONLY clean 1/2/3 arm rank stripes
         (NO black tint, NO extra helmet, NO chest badge!) + holstered SMG on
         back + holstered Manhack on hip
      2. Surrender / Bribe ($5,000) Derma popup on Strike 3 (1* non-combat)
      3. Prison Countdown HUD + Guard Menu (Bribe / Request Food / Tic-Tac-Toe / Never Mind)
      4. 4-Difficulty Tic-Tac-Toe vs MCPD Guard (Easy [Default], Medium, Hard, Impossible)
      5. Unified Hold-C "TBMG Settings" icon with custom TBMG logo (`icon64/tbmg_settings.png`)
      6. Top-right 5-Star HUD, 3rd-person floating head stars, & PA anti-spam
===========================================================================--]]

if not CLIENT then return end

MCPD_POLICE = MCPD_POLICE or {}
local CONFIG = MCPD_POLICE.Config

-- ============================================================================
-- CLIENT ENTITY NAME SYNC
-- ============================================================================

local function SyncMCPDClientName(ent)
    if not IsValid(ent) or not TBMG_SYNC then return end
    if TBMG_SYNC.HasFlag(ent, TBMG_SYNC.F_MCPD_UNIT) then
        local rank = TBMG_SYNC.GetRank(ent, 1)
        local info = CONFIG.Ranks[rank] or CONFIG.Ranks[1]
        local customName = TBMG_SYNC.GetName(ent)

        ent.IsMCPDUnit = true
        ent.MCPDRank   = rank
        ent.PrintName  = (customName ~= "") and customName or info.name
        ent.NPCName    = info.key
    end
end

hook.Add("OnEntityCreated", "MCPD_ClientNameSync", function(ent)
    if not IsValid(ent) then return end
    timer.Simple(0.2, function() SyncMCPDClientName(ent) end)
    timer.Simple(1.0, function() SyncMCPDClientName(ent) end)
end)

-- ============================================================================
-- UNIFIED HOLD 'C' -> "TBMG Settings" WITH CUSTOM TBMG LOGO!
-- ============================================================================

local function SendOwnerConVar(cvarName, val)
    if not (TBMG_IsServerOwner and TBMG_IsServerOwner(LocalPlayer())) then return end
    net.Start("TBMG_OwnerSetConVar")
        net.WriteString(cvarName)
        net.WriteString(tostring(val))
    net.SendToServer()
end

local function OwnerCheckBox(form, label, cvarName)
    local cb = form:CheckBox(label)
    local cv = GetConVar(cvarName)
    cb:SetValue(cv and cv:GetBool() and 1 or 0)
    cb.OnChange = function(_, bVal)
        SendOwnerConVar(cvarName, bVal and "1" or "0")
    end
    return cb
end

local function OwnerNumSlider(form, label, cvarName, minVal, maxVal, decimals)
    local sl = form:NumSlider(label, nil, minVal, maxVal, decimals or 0)
    local cv = GetConVar(cvarName)
    if cv then sl:SetValue(cv:GetFloat()) end
    local lastSent = cv and cv:GetFloat() or minVal
    sl.OnValueChanged = function(_, num)
        local dec = decimals or 0
        local rounded = (dec == 0) and math.Round(num) or math.Round(num, dec)
        if rounded ~= lastSent then
            lastSent = rounded
            SendOwnerConVar(cvarName, tostring(rounded))
        end
    end
    return sl
end

local function OwnerComboBox(form, label, cvarName, choices)
    local combo = form:ComboBox(label)
    local cv = GetConVar(cvarName)
    local curVal = cv and string.lower(cv:GetString()) or ""
    for _, ch in ipairs(choices) do
        local isSel = (string.lower(tostring(ch[2])) == curVal)
        combo:AddChoice(ch[1], ch[2], isSel)
    end
    combo.OnSelect = function(_, _, _, data)
        if data ~= nil then
            SendOwnerConVar(cvarName, tostring(data))
        end
    end
    return combo
end

local function AddCollapsibleSubForm(parentForm, parentScroll, title)
    local sub = vgui.Create("DForm", parentForm)
    sub:SetName(title)
    sub:SetAnimTime(0)
    sub:SetExpanded(false)
    local oldToggle = sub.OnToggle
    sub.OnToggle = function(self, expanded)
        if oldToggle then oldToggle(self, expanded) end
        local function RelayoutSub()
            if not IsValid(self) then return end
            self:InvalidateLayout(true)
            local line = self:GetParent()
            if IsValid(line) then line:InvalidateLayout(true) end
            if IsValid(parentForm) then parentForm:InvalidateLayout(true) end
            if IsValid(parentScroll) then parentScroll:InvalidateLayout(true) end
        end
        RelayoutSub()
        timer.Simple(0, RelayoutSub)
    end
    parentForm:AddItem(sub)
    return sub
end

local function PopulateTBMGSettings(parentScroll)
    -- Each player's own choice, so it sits above the owner-only check
    if TBMG_AddUnitsForm then TBMG_AddUnitsForm(parentScroll) end

    -- Strict Server-Owner-Only Gate (Non-owners cannot view or alter settings!)
    if not (TBMG_IsServerOwner and TBMG_IsServerOwner(LocalPlayer())) then
        local lockPanel = vgui.Create("DPanel", parentScroll)
        lockPanel:Dock(TOP)
        lockPanel:DockMargin(8, 12, 8, 8)
        lockPanel:SetTall(110)
        lockPanel.Paint = function(_, w, h)
            draw.RoundedBox(8, 0, 0, w, h, Color(28, 22, 24, 240))
            surface.SetDrawColor(215, 75, 75, 220)
            surface.DrawOutlinedRect(0, 0, w, h, 2)
        end

        local titleLbl = vgui.Create("DLabel", lockPanel)
        titleLbl:Dock(TOP)
        titleLbl:DockMargin(14, 14, 14, 4)
        titleLbl:SetFont("DermaDefaultBold")
        titleLbl:SetTextColor(Color(255, 115, 110))
        titleLbl:SetText("SERVER OWNER ONLY")

        local descLbl = vgui.Create("DLabel", lockPanel)
        descLbl:Dock(FILL)
        descLbl:DockMargin(14, 0, 14, 12)
        descLbl:SetWrap(true)
        descLbl:SetTextColor(Color(225, 230, 238))
        descLbl:SetText("Only the server host / owner (SuperAdmin) can control TBMG Settings. All owner selections are saved automatically across sessions.")
        return
    end

    local ownerBanner = vgui.Create("DLabel", parentScroll)
    ownerBanner:Dock(TOP)
    ownerBanner:DockMargin(8, 4, 8, 4)
    ownerBanner:SetFont("DermaDefaultBold")
    ownerBanner:SetTextColor(Color(115, 225, 155))
    ownerBanner:SetText("Server Owner Controls — Changes auto-save across rejoins & restarts.")

    -- Background systems: everything the mod does by itself, each with its own switch
    local bgForm = vgui.Create("DForm", parentScroll)
    bgForm:Dock(TOP)
    bgForm:DockMargin(4, 4, 4, 8)
    bgForm:SetName("Background systems (turn off to save performance)")
    bgForm:ControlHelp("Things the mod does on its own even when you have not spawned anything. Most are on to begin with; ambient traffic, parked car suspension, police radio chatter and the black figure director start off. Turn on or off whatever you want.")
    local bgBoxes = {}
    for _, item in ipairs(TBMG_BG and TBMG_BG.List or {}) do
        bgBoxes[#bgBoxes + 1] = { OwnerCheckBox(bgForm, item[2], "tbmg_bg_" .. item[1]), item[1] }
        bgForm:ControlHelp(item[3])
    end
    local allOff = bgForm:Button("Turn ALL background systems OFF")
    allOff.DoClick = function()
        for _, b in ipairs(bgBoxes) do if IsValid(b[1]) then b[1]:SetValue(0) end end
    end
    local allOn = bgForm:Button("Turn ALL background systems ON")
    allOn.DoClick = function()
        for _, b in ipairs(bgBoxes) do if IsValid(b[1]) then b[1]:SetValue(1) end end
    end

    -- Section 0: Sandbox & AI Controls
    local sandboxForm = vgui.Create("DForm", parentScroll)
    sandboxForm:Dock(TOP)
    sandboxForm:DockMargin(4, 4, 4, 8)
    sandboxForm:SetName("Sandbox & AI Controls")

    OwnerCheckBox(sandboxForm, "Disable All NPC AI (ai_disabled)", "ai_disabled")
    OwnerCheckBox(sandboxForm, "NPCs Ignore Players (ai_ignoreplayers)", "ai_ignoreplayers")
    sandboxForm:ControlHelp("All custom TBMG creatures, police vehicles, and NPCs respect both ai_disabled and ai_ignoreplayers.")

    local btnCleanCreatures = sandboxForm:Button("Remove All TBMG Creatures")
    btnCleanCreatures.DoClick = function() RunConsoleCommand("tbmg_cleanup_creatures") end

    local btnCleanVehs = sandboxForm:Button("Remove All TBMG Vehicles")
    btnCleanVehs.DoClick = function() RunConsoleCommand("tbmg_cleanup_vehicles") end

    local btnRebuildIcons = sandboxForm:Button("Rebuild Real 3D Spawnmenu Icons")
    btnRebuildIcons.DoClick = function() RunConsoleCommand("tbmg_rebuild_icons") end
    sandboxForm:ControlHelp("All TBMG NPC, creature, prop, and vehicle spawnicons are captured automatically in 3D from their real in-game models. Click above to re-snap fresh portraits anytime.")

    -- Section 1: Wanted System (Max Stars Slider, GTA 6 After Searches, Escape Timers, & Quick Controls)
    local wantedForm = vgui.Create("DForm", parentScroll)
    wantedForm:Dock(TOP)
    wantedForm:DockMargin(4, 4, 4, 8)
    wantedForm:SetName("Wanted System")

    OwnerNumSlider(wantedForm, "Max Wanted Stars (1 - 8)", "mcpd_max_wanted_stars", 1, 8, 0)
    wantedForm:ControlHelp("Click and drag to limit the highest wanted level reachable (default 8). Setting this to 5 makes 6★ impossible.")

    OwnerCheckBox(wantedForm, "After Searches (GTA 6 Post-Escape Search)", "mcpd_after_searches")
    wantedForm:ControlHelp("When enabled, after your flashing stars clear, police keep patrolling and looking for you — getting spotted resumes the chase!")
    OwnerNumSlider(wantedForm, "After Search Duration (Sec)", "mcpd_after_search_duration", 10, 180, 0)

    OwnerNumSlider(wantedForm, "1-2★ Escape Cooldown (Sec)", "mcpd_escape_time_low", 8, 120, 0)
    OwnerNumSlider(wantedForm, "3-5★ Escape Cooldown (Sec)", "mcpd_escape_time_high", 12, 180, 0)
    OwnerNumSlider(wantedForm, "6-8★ Escape Cooldown (Sec)", "mcpd_escape_time_military", 20, 300, 0)
    OwnerCheckBox(wantedForm, "Stop Players Who Brake Check Police (15s Pull-Over)", "mcpd_speeding_pullovers")
    OwnerNumSlider(wantedForm, "Stop Wait Before Bail-Out (Sec)", "mcpd_stop_bail_seconds", 5, 120, 0)
    OwnerCheckBox(wantedForm, "Auto-Start Civil War (>15 Wanted Individuals)", "mcpd_civil_war_auto")
    wantedForm:ControlHelp("When enabled, having more than 15 wanted individuals automatically starts a Civil War (Judgment Waiver). Can always be started/stopped manually at an MCPD Terminal.")
    OwnerNumSlider(wantedForm, "Civil War Max Continuous Police Units", "mcpd_civil_war_police_cap", 4, 24, 0)
    OwnerCheckBox(wantedForm, "Civil War Officers Spawn With Gear & Weapons", "mcpd_civil_war_cop_gear")

    local btn2s = wantedForm:Button("Set Wanted Level: 2★ (Police)")
    btn2s.DoClick = function() RunConsoleCommand("tbmg_set_stars", "2") end
    local btn4s = wantedForm:Button("Set Wanted Level: 4★ (SWAT)")
    btn4s.DoClick = function() RunConsoleCommand("tbmg_set_stars", "4") end
    local btn6s = wantedForm:Button("Set Wanted Level: 6★ (Military)")
    btn6s.DoClick = function() RunConsoleCommand("tbmg_set_stars", "6") end
    local btn8s = wantedForm:Button("Set Wanted Level: 8★ (Code Omega)")
    btn8s.DoClick = function() RunConsoleCommand("tbmg_set_stars", "8") end

    local clearBtn = wantedForm:Button("Clear Wanted / After Search / Leave Prison")
    clearBtn.DoClick = function()
        RunConsoleCommand("mcpd_clear_wanted")
    end

    -- Section 2: MCPD Police & Prison
    local mcpdForm = vgui.Create("DForm", parentScroll)
    mcpdForm:Dock(TOP)
    mcpdForm:DockMargin(4, 4, 4, 8)
    mcpdForm:SetName("MCPD Police & Prison")

    OwnerCheckBox(mcpdForm, "Global Feature", "tbmg_global_truce_feature")
    mcpdForm:ControlHelp("When enabled, random high-kill NPCs also trigger Global Emergency Truce (Hydra Boss is always ON; random NPCs default OFF).")
    OwnerCheckBox(mcpdForm, "Enable MCPD Reinforcements (3+ Stars)", "mcpd_reinforcements")
    mcpdForm:ControlHelp("WARNING: Higher NPCs will cause the game to lag. (Tested by the owner)")
    OwnerNumSlider(mcpdForm, "Max Active MCPD Officers", "mcpd_max_reinforcements", 2, 20, 0)
    OwnerNumSlider(mcpdForm, "Max Cop Cars (Cruisers/Interceptors/SUVs)", "mcpd_max_cop_cars", 0, 12, 0)
    OwnerNumSlider(mcpdForm, "Max Armored SWAT Vans (BearCats)", "mcpd_max_swat_vans", 0, 8, 0)
    OwnerNumSlider(mcpdForm, "Max MCPD Police Transport Vans", "mcpd_max_police_vans", 0, 8, 0)
    OwnerNumSlider(mcpdForm, "Max MCPD Police Semi Trucks", "mcpd_max_police_semis", 0, 6, 0)
    OwnerNumSlider(mcpdForm, "Max Parking Enforcement Cars", "mcpd_max_parking_cars", 0, 6, 0)
    OwnerNumSlider(mcpdForm, "6-8★ Max Military Soldiers", "mcpd_max_military_soldiers", 4, 80, 0)
    OwnerNumSlider(mcpdForm, "6-8★ Max Combine Choppers", "mcpd_max_military_choppers", 0, 20, 0)
    OwnerNumSlider(mcpdForm, "6-8★ Max Combine APCs", "mcpd_max_military_apcs", 0, 10, 0)
    mcpdForm:ControlHelp("Cop cars & police vehicles ONLY spawn when you are driving a vehicle OR after you leave your original wanted area on foot (then stop once backup arrives). Set any vehicle slider to 0 to disable it.")

    OwnerComboBox(mcpdForm, "Guard Tic-Tac-Toe Difficulty", "mcpd_ttt_difficulty", {
        { "Easy (Officer is clueless)", "easy" },
        { "Medium (Default — Balanced)", "medium" },
        { "Hard (Blocks 2x then slips up)", "hard" },
        { "Impossible (Unbeatable Minimax)", "impossible" },
    })

    OwnerCheckBox(mcpdForm, "Allow Manhacks (Normal Policing — Never in Civil War)", "mcpd_allow_manhacks")
    OwnerCheckBox(mcpdForm, "Try to use non-lethal to arrest Players (Default OFF)", "tbmg_mcpd_nonlethal_arrest_players")
    mcpdForm:ControlHelp("When OFF (default), MCPD shoots first at 2+ stars like usual. When ON, at 2 stars officers aim & command you to surrender first, then deploy Tasers & Beanbag Shotguns (spam [SPACE] 5x to resist) before handcuffing you (BUSTED -> Prison).")
    OwnerCheckBox(mcpdForm, "Try to use non-lethal to arrest NPCs (Default OFF)", "tbmg_mcpd_nonlethal_arrest_npcs")
    mcpdForm:ControlHelp("When OFF (default), MCPD shoots wanted NPCs on sight. When ON, officers order 1-2★ wanted NPCs to surrender and use Tasers & Beanbag Shotguns to handcuff/arrest them non-lethally unless they shoot back lethally.")
    OwnerCheckBox(mcpdForm, "Police Open Fire on Criminals Caught Stealing", "mcpd_police_stop_criminals")
    OwnerCheckBox(mcpdForm, "Allow [E] Officer Wanted Payoff While Wanted", "mcpd_officer_payoff_enabled")
    OwnerCheckBox(mcpdForm, "Track Crime Charges ('What was my crimes?' Rap Sheet)", "mcpd_track_crime_charges")
    OwnerCheckBox(mcpdForm, "C4 Explosions Alert Nearby MCPD Police", "tbmg_c4_alerts_police")

    OwnerCheckBox(mcpdForm, "Spawn Random Wanted People (Auto-Populate Suspects)", "mcpd_random_wanted_spawns")
    OwnerNumSlider(mcpdForm, "Max Auto-Spawned Wanted Suspects", "mcpd_random_wanted_max", 1, 10, 0)
    local spawnWantedBtn = mcpdForm:Button("Spawn Random Wanted Suspect Now")
    spawnWantedBtn.DoClick = function()
        RunConsoleCommand("mcpd_spawn_random_wanted")
    end

    -- SWAT
    local swatForm = vgui.Create("DForm", parentScroll)
    swatForm:Dock(TOP)
    swatForm:DockMargin(4, 4, 4, 8)
    swatForm:SetName("MCPD SWAT Settings")
    OwnerCheckBox(swatForm, "SWAT arrest you instead of killing you (Default OFF)", "tbmg_swat_always_arrest")
    swatForm:ControlHelp("When ON, SWAT use Beanbag Shotguns at EVERY wanted level and take you to prison. While SWAT are close, police officers hold their fire so the arrest can happen. Military soldiers still shoot.")

    -- DOT
    local dotForm = vgui.Create("DForm", parentScroll)
    dotForm:Dock(TOP)
    dotForm:DockMargin(4, 4, 4, 8)
    dotForm:SetName("DOT Settings")
    OwnerCheckBox(dotForm, "DOT trucks haul away destroyed vehicles (Default ON)", "tbmg_dot_cleanup")
    dotForm:ControlHelp("A tow truck (or the heavy wrecker for big rigs) comes, cones off the wreck, loads it, drives away and despawns.")
    OwnerCheckBox(dotForm, "DOT crews clear props you leave on the road (Default ON)", "tbmg_dot_litter")
    OwnerNumSlider(dotForm, "Seconds before DOT is called", "tbmg_dot_litter_wait", 5, 120)
    dotForm:ControlHelp("A DOT truck closes a lane (the whole road only if it has to), loads your props one by one and drives off. Welded builds are left alone.")
    OwnerCheckBox(dotForm, "Heavy wrecker drags away big props (Default ON)", "tbmg_dot_drag_big")
    OwnerNumSlider(dotForm, "Big means longer than", "tbmg_dot_drag_size", 60, 400)
    dotForm:ControlHelp("Props longer than this are roped to the wrecker and dragged off. 90 is about as long as a person is tall.")
    OwnerCheckBox(dotForm, "WILD MODE: wrecker drags EVERY road prop (Default OFF)", "tbmg_dot_drag_wild")
    dotForm:ControlHelp("Any size. The wrecker rushes in, drags it all through the city while it glitches like crazy, then it vanishes.")

    -- Section 2A: Player Police (All settings for playing as an on-duty MCPD Officer!)
    local plyPoliceForm = vgui.Create("DForm", parentScroll)
    plyPoliceForm:Dock(TOP)
    plyPoliceForm:DockMargin(4, 4, 4, 8)
    plyPoliceForm:SetName("Player Police")

    local joinMcpdBtn = plyPoliceForm:Button("Join / Leave MCPD Force (Toggle On-Duty Officer Mode)")
    joinMcpdBtn.DoClick = function()
        RunConsoleCommand("mcpd_toggle_duty")
    end
    plyPoliceForm:ControlHelp("While On Duty, MCPD & Military treat you as an ally, you auto-equip the Portable MCPD MDT Tablet (Slot 6) + MCPD Glock, attackers who shoot you become Wanted, and wanted NPCs flee from you on sight! (!joinmcpd / !leavemcpd)")

    OwnerCheckBox(plyPoliceForm, "ROE Punishments", "tbmg_mcpd_roe_punishments")
    plyPoliceForm:ControlHelp("The dispatcher will crash out at you for not following your ROE.")

    OwnerNumSlider(plyPoliceForm, "Police Radio Style (0 = Normal English, 1 = Real Police 10-Codes)", "tbmg_mcpd_radio_codes", 0, 1, 0)
    plyPoliceForm:ControlHelp("0 = Normal English without codes (e.g. 'Okay, I'm in service, ready for calls.').  1 = Proper Police Radio Codes (e.g. '10-4, I'm 10-8 ready for service.').")

    local radioVolSlider = plyPoliceForm:NumSlider("MCPD Radio Voice Volume (%)", "tbmg_mcpd_radio_volume", 0, 100, 0)
    if IsValid(radioVolSlider) then radioVolSlider:SetDecimals(0) end
    plyPoliceForm:ControlHelp("Controls how loud MCPD Metrocop radio voice chatter is when you are on MCPD duty or using an active MCPD Scanner (Default: 40%, 0% = Off, 100% = Max).")

    OwnerNumSlider(plyPoliceForm, "MCPD Backup Response ETA (Seconds)", "tbmg_mcpd_backup_eta", 3, 60, 0)
    plyPoliceForm:ControlHelp("Controls how far away & how quickly Code-3 MCPD backup arrives when requested (default 15s; e.g. 50s spawns far across the map).")

    OwnerCheckBox(plyPoliceForm, "Auto-Call Backup When Shot At (Officers Only — Default OFF)", "tbmg_mcpd_auto_backup")
    plyPoliceForm:ControlHelp("When ON and you are on MCPD duty, taking enemy fire makes your officer automatically radio in Code-3 backup.")

    OwnerCheckBox(plyPoliceForm, "Auto-Report Dead Bodies Near You (Officers Only — Default OFF)", "tbmg_mcpd_auto_report_bodies")
    plyPoliceForm:ControlHelp("When ON and you are on MCPD duty, walking near a dead body automatically calls in EMS / The Coroner.")

    OwnerCheckBox(plyPoliceForm, "Civilians Ask You For Assistance (Popup & Guide — Default ON)", "tbmg_mcpd_civ_ask_player")
    plyPoliceForm:ControlHelp("When ON and you are on MCPD duty, civilians who spot bodies or threats run up to you with an interactive Help / Decline popup, guide you there, point it out, and flee to safety.")

    OwnerCheckBox(plyPoliceForm, "Civilian Ambushes, Fake Reports & Bribes (Default ON)", "tbmg_mcpd_civ_traps")
    plyPoliceForm:ControlHelp("When ON and you are on MCPD duty, civilians have a random chance to pull a gun on you, lure you with a fake report to a secluded spot to rob/shoot you, or offer a bribe (Lethal Force Authorized).")

    OwnerCheckBox(plyPoliceForm, "Auto-Give 'Surrender' Weapon on Spawn (Default ON)", "tbmg_auto_give_surrender")
    plyPoliceForm:ControlHelp("Gives all players the Surrender weapon automatically on spawn. Equipping/clicking raises your hands so MCPD officers immediately cease fire and arrest you peacefully.")

    OwnerCheckBox(plyPoliceForm, "Wanted Suspects Can Surrender (Hands Up — [E] Arrest)", "tbmg_mcpd_suspect_surrender")
    plyPoliceForm:ControlHelp("Armed criminals shoot back immediately, with an occasional chance to put both hands up. Lethal force stays authorized, or press [E] to arrest them for +$350!")

    OwnerCheckBox(plyPoliceForm, "Random Civilians Help Criminals During Shootouts", "tbmg_mcpd_civ_side_criminals")
    plyPoliceForm:ControlHelp("Random chance for nearby civilians to randomly pull a weapon and side with a criminal against players and MCPD during a shootout.")

    OwnerCheckBox(plyPoliceForm, "Good Samaritan Civilians Help Officers During Shootouts", "tbmg_mcpd_civ_help_cops")
    plyPoliceForm:ControlHelp("Random chance for a brave citizen to help shoot a criminal during a shootout. Walk up and press [E] on them to say 'Good job, citizen!' or give them a $200 reward!")

    local openMdtBtn = plyPoliceForm:Button("Open MCPD iPad Portable Terminal (!terminal)")
    openMdtBtn.DoClick = function() RunConsoleCommand("mcpd_open_terminal") end

    local checkRecBtn = plyPoliceForm:Button("Check Target Criminal Records — Lethal Force Auth (!records)")
    checkRecBtn.DoClick = function() RunConsoleCommand("mcpd_check_records") end

    local reqBackupBtn = plyPoliceForm:Button("Request MCPD Code-3 Backup (!backup)")
    reqBackupBtn.DoClick = function() RunConsoleCommand("mcpd_request_backup") end

    local repBodyBtn = plyPoliceForm:Button("Report Dead Body in Crosshair (!reportbody)")
    repBodyBtn.DoClick = function() RunConsoleCommand("mcpd_report_body") end

    local repSuspBtn = plyPoliceForm:Button("Report Suspicious Civilian (!reportsuspect)")
    repSuspBtn.DoClick = function() RunConsoleCommand("mcpd_report_suspect") end

    -- Section 2B: Plant Barnacle
    local barnForm = vgui.Create("DForm", parentScroll)
    barnForm:Dock(TOP)
    barnForm:DockMargin(4, 4, 4, 8)
    barnForm:SetName("Plant Barnacle")

    OwnerCheckBox(barnForm, "Spit HL2 Antlion Acid (Far Targets)", "barnacle_acid_spit")
    OwnerCheckBox(barnForm, "Chance to Miss Lunge (30% Player / 50% NPC)", "barnacle_can_miss")

    -- Section 2C: Hydra Plant Barnacle Boss (Non-Eating Boss Settings)
    local hydraForm = vgui.Create("DForm", parentScroll)
    hydraForm:Dock(TOP)
    hydraForm:DockMargin(4, 4, 4, 8)
    hydraForm:SetName("Hydra Plant Barnacle Boss")

    OwnerNumSlider(hydraForm, "Boss Max Health (Default 10,000)", "hydra_boss_health", 500, 50000, 0)
    OwnerCheckBox(hydraForm, "Enable Enraged / Aggro Phase", "hydra_enrage_enabled")
    OwnerNumSlider(hydraForm, "Enrage Health Threshold (%)", "hydra_enrage_percent", 10, 90, 0)
    OwnerCheckBox(hydraForm, "Enable Jump-Over Circular Acid Waves", "hydra_acid_waves")
    OwnerNumSlider(hydraForm, "Acid Wave Interval (Seconds)", "hydra_wave_interval", 1.0, 12.0, 1)
    OwnerNumSlider(hydraForm, "Acid Wave Damage", "hydra_wave_damage", 1, 100, 0)
    OwnerNumSlider(hydraForm, "Boss Grab / Lunge Range", "hydra_grab_range", 180, 950, 0)
    OwnerCheckBox(hydraForm, "Auto 2-Star Wanted", "hydra_auto_wanted")
    OwnerCheckBox(hydraForm, "Glowing Yellow Eyes on Heads", "hydra_glowing_eyes")

    -- Section 3: TBMG Civilians
    local civForm = vgui.Create("DForm", parentScroll)
    civForm:Dock(TOP)
    civForm:DockMargin(4, 4, 4, 8)
    civForm:SetName("TBMG Civilians")

    OwnerCheckBox(civForm, "Civilians Report Witnessed Crimes", "tbmg_civ_witness_reports")
    civForm:ControlHelp("Master switch for civilian crime reporting. Expand 'Reportable Crimes' below to choose which specific crimes civilians can report (Gunshots is OFF by default).")

    local crimeDrop = AddCollapsibleSubForm(civForm, parentScroll, "Reportable Crimes (Click to Expand / Collapse)")
    OwnerCheckBox(crimeDrop, "Gunshots / Firing a Weapon (Default OFF)", "tbmg_civ_report_gunfire")
    OwnerCheckBox(crimeDrop, "Assaulting a Civilian (Default ON)", "tbmg_civ_report_assault")
    OwnerCheckBox(crimeDrop, "Murdering a Civilian (Default ON)", "tbmg_civ_report_civ_murder")
    OwnerCheckBox(crimeDrop, "Murdering an MCPD Officer (Default ON)", "tbmg_civ_report_cop_murder")

    local crimDrop = AddCollapsibleSubForm(civForm, parentScroll, "Criminal NPC Settings (Click to Expand / Collapse)")
    OwnerCheckBox(crimDrop, "Criminals Can Rob / Pickpocket Players (Default ON)", "tbmg_crim_rob_players")
    crimDrop:ControlHelp("Turn OFF to stop Criminals from sneaking up behind you and stealing your money.")
    OwnerCheckBox(crimDrop, "Criminals Commit Random Crimes (Shoot Police / Mug Civs)", "tbmg_crim_random_crimes")
    OwnerNumSlider(crimDrop, "Criminal Pickpocket Amount ($)", "tbmg_crim_steal_amount", 1, 500, 0)

    local lifeDrop = AddCollapsibleSubForm(civForm, parentScroll, "Civilian Daily Life & Shops (Click to Expand / Collapse)")
    OwnerCheckBox(lifeDrop, "Civilians Line Up, Buy & Eat Hot Dogs", "tbmg_civ_hotdog_errands")
    OwnerCheckBox(lifeDrop, "Civilians & Rich Civilians Trade Bitcoin (Buy / Sell)", "tbmg_civ_bitcoin_trades")
    OwnerCheckBox(lifeDrop, "Rich Civilian Deposits $1,000,000 Into Bank on Death", "tbmg_rich_civ_million_drop")
    OwnerCheckBox(lifeDrop, "Civilians Report Hostile Creatures / Monsters", "tbmg_civ_report_creatures")
    OwnerCheckBox(lifeDrop, "Construction Workers Auto-Build Prop Structures", "tbmg_civ_construction_build")
    OwnerCheckBox(lifeDrop, "Friendly Civilian Greetings ('Hi!')", "tbmg_civ_friendly_greetings")
    OwnerCheckBox(lifeDrop, "Civilians Sometimes Open Carry (Legal)", "tbmg_civ_open_carry")
    OwnerCheckBox(lifeDrop, "Red Gang Starts Shootouts (MCPD & Green Gang)", "tbmg_gang_red_shootouts")
    OwnerCheckBox(lifeDrop, "Ballistic Shield SWAT At 5+ Stars", "tbmg_mcpd_ballistic")
    OwnerCheckBox(lifeDrop, "Police Flag Sketchy Gun & Shop Dealers on Sight", "tbmg_sketchy_police_aggro")

    OwnerCheckBox(civForm, "5% Random False Police Calls (Silly Accusations — Default OFF)", "tbmg_civ_random_call_cops")
    civForm:ControlHelp("When enabled, civilians have a rare 5% chance to call MCPD on you for random silly things (walking too fast, being a nuisance, etc.).")

    -- Section 4: Global Traffic (Works best on Big City!)
    local trafficForm = vgui.Create("DForm", parentScroll)
    trafficForm:Dock(TOP)
    trafficForm:DockMargin(4, 4, 4, 8)
    trafficForm:SetName("Global Traffic — Works best on Big City")

    local bannerImg = vgui.Create("DImage", trafficForm)
    bannerImg:SetImage("entities/tbmg_civilian_car.png")
    bannerImg:SetSize(128, 128)
    trafficForm:AddItem(bannerImg)

    trafficForm:ControlHelp("Spawns Autopilot road-following ambient traffic across any map (avoids obstacles & narrow doors, stops at red lights, uses turn signals, and pulls over for emergency sirens). Works best on Big City!")
    OwnerNumSlider(trafficForm, "Max Active Traffic Vehicles", "tbmg_traffic_max", 2, 14, 0)
    OwnerCheckBox(trafficForm, "Include Semi Trucks (Killable Drivers + Smart Autopilot)", "tbmg_traffic_trucks")
    OwnerCheckBox(trafficForm, "Include Civilian Vans", "tbmg_traffic_vans")
    OwnerCheckBox(trafficForm, "Smart Traffic Light Obedience (Learn & Stop at Red Lights)", "tbmg_autopilot_traffic_lights")

    local btnBoth = trafficForm:Button("Global Traffic: Police & Civilians")
    btnBoth.DoClick = function() RunConsoleCommand("tbmg_traffic_set", "both") end

    local btnCivs = trafficForm:Button("Global Traffic: Civilians Only")
    btnCivs.DoClick = function() RunConsoleCommand("tbmg_traffic_set", "civilians") end

    local btnCops = trafficForm:Button("Global Traffic: Police Only")
    btnCops.DoClick = function() RunConsoleCommand("tbmg_traffic_set", "police") end

    local btnSpawnTruck = trafficForm:Button("Spawn TBMG Truck Driver Nearby")
    btnSpawnTruck.DoClick = function() RunConsoleCommand("tbmg_spawn_truck_near") end

    local btnStop = trafficForm:Button("Stop & Clear Global Traffic")
    btnStop.DoClick = function() RunConsoleCommand("tbmg_traffic_clear") end

    -- Section 4A: Road paths (autorun/server/sv_tbmg_roads.lua)
    local roadForm = vgui.Create("DForm", parentScroll)
    roadForm:Dock(TOP)
    roadForm:DockMargin(4, 4, 4, 8)
    roadForm:SetName("Roads (cars find them and keep right)")
    roadForm:ControlHelp("Cars find the roads of the map by themselves and stay on the right. If a road is missed, press Record, drive it in your lane and type !road in chat to stop.")
    OwnerCheckBox(roadForm, "Find The Map's Roads Automatically", "tbmg_roads_auto")
    OwnerCheckBox(roadForm, "Traffic Lights On TbMg Maps", "tbmg_signals")
    roadForm:Button("Show / Hide Road Lines (!road show)").DoClick = function() RunConsoleCommand("tbmg_road", "show") end
    roadForm:Button("Record A Missing Road / Stop (!road)").DoClick = function() RunConsoleCommand("tbmg_road", "record") end
    roadForm:Button("Undo Last Recorded Road (!road undo)").DoClick = function() RunConsoleCommand("tbmg_road", "undo") end
    roadForm:Button("Delete My Recorded Roads On This Map").DoClick = function()
        Derma_Query("Delete the roads you recorded on this map?", "Roads",
            "Delete", function() RunConsoleCommand("tbmg_road", "clear", "yes") end, "Keep", function() end)
    end

    -- Section 4B: Emergency Services (EMS Ambulance & Fire Department)
    local emergencyForm = vgui.Create("DForm", parentScroll)
    emergencyForm:Dock(TOP)
    emergencyForm:DockMargin(4, 4, 4, 8)
    emergencyForm:SetName("Emergency Services (EMS & Fire)")

    OwnerCheckBox(emergencyForm, "Enable EMS Body Dispatch (Witness -> MCPD -> Ambulance)", "tbmg_ems_enabled")
    emergencyForm:ControlHelp("Needs GMod's Keep Corpses ticked, or there is no body to come for. When ON: Civilians report bodies to MCPD -> MCPD inspects -> EMS kneels to check & try to revive (very low survival chance; survivors either walk off or ride to the hospital; unrevived bodies trigger MCPD to call The Coroner!).")
    OwnerNumSlider(emergencyForm, "EMS Revival Survival Chance (0.0 - 1.0)", "tbmg_ems_revive_chance", 0.0, 1.0, 2)
    OwnerCheckBox(emergencyForm, "Auto-Dispatch The Coroner (MCPD Van) on Unrevived Bodies", "tbmg_coroner_enabled")
    OwnerCheckBox(emergencyForm, "Detective Investigates Before The Coroner", "tbmg_detective_enabled")
    OwnerNumSlider(emergencyForm, "Max Auto-Dispatched Coroner Vans", "tbmg_coroner_max_vans", 0, 6, 0)
    OwnerCheckBox(emergencyForm, "Auto-Dispatch Fire Trucks & Firefighters to Active Fires", "tbmg_fire_dispatch_enabled")
    OwnerNumSlider(emergencyForm, "Max Auto-Dispatched EMS Ambulances", "tbmg_ems_max_ambulances", 0, 6, 0)
    OwnerNumSlider(emergencyForm, "Max Auto-Dispatched Fire Trucks", "tbmg_fire_max_trucks", 0, 6, 0)
    OwnerNumSlider(emergencyForm, "Stop Tracking A Body After (Sec)", "tbmg_ems_keep_ragdoll_time", 20, 300, 0)
    emergencyForm:ControlHelp("Bodies follow GMod's Keep Corpses tickbox: the mod no longer removes them while it is ticked.")

    local btnAmb = emergencyForm:Button("Dispatch EMS Ambulance Nearby")
    btnAmb.DoClick = function() RunConsoleCommand("tbmg_dispatch_ambulance") end

    local btnCor = emergencyForm:Button("Dispatch The Coroner (MCPD Van) Nearby")
    btnCor.DoClick = function() RunConsoleCommand("tbmg_dispatch_coroner") end

    local btnFire = emergencyForm:Button("Dispatch Fire Truck Nearby")
    btnFire.DoClick = function() RunConsoleCommand("tbmg_dispatch_firetruck") end

    local btnClrEm = emergencyForm:Button("Clear Emergency Units & Dead Ragdolls")
    btnClrEm.DoClick = function() RunConsoleCommand("tbmg_clear_emergency") end

    -- Section 5: Information (Closed Captions vs. Chat vs. Guides — Strictly Separated!)
    local infoForm = vgui.Create("DForm", parentScroll)
    infoForm:Dock(TOP)
    infoForm:DockMargin(4, 4, 4, 8)
    infoForm:SetName("Information")

    OwnerCheckBox(infoForm, "All Notifications (Master On / Off Switch)", "tbmg_all_notifications")
    OwnerCheckBox(infoForm, "Bitcoin Whale Buy / Sell Alerts", "tbmg_bitcoin_notifications")
    infoForm:ControlHelp("Turn OFF 'All Notifications' to silence all TBMG chat & alert notifications at once, or toggle Bitcoin alerts individually.")

    OwnerCheckBox(infoForm, "Closed Captions: Spoken NPC Audio (Default ON)", "tbmg_captions_dialogue")
    OwnerCheckBox(infoForm, "Closed Captions: Creature & SFX Audio (Default ON)", "tbmg_captions_creatures")
    OwnerCheckBox(infoForm, "Closed Captions: Guns & Weapon Gear (Default ON)", "tbmg_captions_guns")
    infoForm:ControlHelp("Closed Captions are strictly for real NPC voices & sound effects — NPC audio never spams Chat.")

    OwnerCheckBox(infoForm, "Chat: Money, Rewards & Purchases (Default ON)", "tbmg_chat_money")
    OwnerCheckBox(infoForm, "Chat: Gameplay Guides & Escape Tips (Default OFF)", "tbmg_chat_guides")
    OwnerCheckBox(infoForm, "Chat: Misc Gameplay Events & Alerts (Default OFF)", "tbmg_chat_events")
    OwnerCheckBox(infoForm, "Chat: Menu & Cleanup Confirmations (Default ON)", "tbmg_chat_admin")
    infoForm:ControlHelp("Chat is only for money, optional guides, and optional alerts (guides & events default OFF).")

    OwnerCheckBox(infoForm, "HUD: Show Escape & Weak-Point Prompts", "tbmg_show_escape_hints")
    infoForm:ControlHelp("Toggle the orange/red on-screen escape & weak-point popups (Venus Flytrap, Barnacles, Hostile Furry, Ceiling Like Like).")

    infoForm:ControlHelp("Quick Controls: Press [E] on Civilian Cars, Vans, Cop Cars, SWAT Vans, or the Semi Truck to steal & drive (W/A/S/D, [SPACE] brake, [R] sirens/horn, [E] exit). Press [E] on MCPD Officers to pay bounty or frame targets. Mash [CLICK]/[E]/[SPACE] to punch/kick out of grabs.")

    -- Section 6: Anomalies & Stalker Figures (The Black Figure & The Missing Figure)
    local anomalyForm = vgui.Create("DForm", parentScroll)
    anomalyForm:Dock(TOP)
    anomalyForm:DockMargin(4, 4, 4, 8)
    anomalyForm:SetName("Anomalies & Stalker Figures")

    OwnerCheckBox(anomalyForm, "The Black Figure Auto-Spawn (Default ON)", "tbmg_black_figure_autospawn")
    anomalyForm:ControlHelp("Spawns a pure pitch-black G-Man silhouette far away watching you. Vanishes if you get too close.")

    OwnerCheckBox(anomalyForm, "Glitchy Red Error Chat Messages (Default OFF)", "tbmg_black_figure_glitch_chat")
    anomalyForm:ControlHelp("When enabled, occasionally prints creepy glitchy red error messages (like ERROR 7) in chat. Disabled by default.")

    OwnerCheckBox(anomalyForm, "The Missing Figure (On / Off — Default OFF)", "tbmg_missing_figure_autospawn")
    anomalyForm:ControlHelp("Toggle The Missing Figure on or off (does not spawn by default). Turns touched props into missing textures and breaks nearby glass when you aren't paying attention.")

    OwnerCheckBox(anomalyForm, "The G-Man Auto-Spawn (Default OFF — Manual Spawn)", "tbmg_the_g_autospawn")
    anomalyForm:ControlHelp("The G-Man normally spawns manually from the Spawnmenu. Speaks HL2 G-Man voice lines and assigns missions (including a $50,000 6-Star Escape mission!) when you press [E] on him.")

    local btnRestoreTex = anomalyForm:Button("Restore Corrupted Prop Textures")
    btnRestoreTex.DoClick = function() RunConsoleCommand("tbmg_restore_missing_textures") end

    local btnRemoveFigs = anomalyForm:Button("Remove All Figures Now")
    btnRemoveFigs.DoClick = function() RunConsoleCommand("tbmg_remove_figures") end

    -- Final Section (very bottom): Fetishes Controls (ALL Player & NPC Eating / Stomach Controls!)
    local voreForm = vgui.Create("DForm", parentScroll)
    voreForm:Dock(TOP)
    voreForm:DockMargin(4, 4, 4, 8)
    voreForm:SetName("Fetishes Controls")

    OwnerCheckBox(voreForm, "Global Eating", "tbmg_global_eating")
    voreForm:ControlHelp("This turns off the ability for all entities to eat the player.")
    OwnerCheckBox(voreForm, "Eat Other NPCs / Enemies (50% Eat Chance)", "barnacle_eat_npcs")
    OwnerCheckBox(voreForm, "Confiscate & Lock Weapons When Eaten", "barnacle_lock_weapons")
    OwnerCheckBox(voreForm, "Swallowed NPCs Explore Stomach", "barnacle_npc_explore_stomach")
    OwnerNumSlider(voreForm, "Damage Per Chew (Players)", "barnacle_chew_damage", 1, 50, 0)
    OwnerNumSlider(voreForm, "Punches Required To Escape", "barnacle_punches_escape", 3, 40, 0)
    OwnerNumSlider(voreForm, "Boss Stomach Capacity (Default 90)", "hydra_stomach_capacity", 2, 150, 0)
    OwnerNumSlider(voreForm, "Rapid NPC Digest Damage", "hydra_npc_digest_damage", 1, 100, 0)
    OwnerNumSlider(voreForm, "Rapid NPC Digest Speed (Sec)", "hydra_npc_digest_interval", 0.15, 5.0, 2)

    -- Section 10: General NPC Settings (Money Drops & Ammunition Drops)
    local generalNpcForm = vgui.Create("DForm", parentScroll)
    generalNpcForm:Dock(TOP)
    generalNpcForm:DockMargin(4, 4, 4, 8)
    generalNpcForm:SetName("General NPC Settings")

    OwnerCheckBox(generalNpcForm, "NPC Money Drops on Death", "tbmg_npc_cash_drops")
    generalNpcForm:ControlHelp("When ON, killed NPCs have a random chance to drop collectible floating cash bricks (Default ON).")

    OwnerCheckBox(generalNpcForm, "NPC Ammunition Drops on Death", "tbmg_npc_ammo_drops")
    generalNpcForm:ControlHelp("When ON, killed NPCs drop weapons and ammunition pickups on death. Turn OFF to prevent NPC ammo & weapon drops (Default ON).")

    -- Final Section (VERY BOTTOM): Money and Data (Pocket Limit Toggle, $999,999 Limit, Give Player Money, & Bank Data!)
    local moneyForm = vgui.Create("DForm", parentScroll)
    moneyForm:Dock(TOP)
    moneyForm:DockMargin(4, 4, 4, 8)
    moneyForm:SetName("Money and Data")

    OwnerCheckBox(moneyForm, "Enable Pocket Cash Limit", "tbmg_pocket_cash_limit_enabled")
    moneyForm:ControlHelp("When ON, physical pocket cash is limited to the cap below (default $999,999). Turn OFF to let players hold unlimited cash in their physical pockets!")

    OwnerNumSlider(moneyForm, "Max Pocket Cash Limit ($)", "tbmg_max_pocket_cash", 1000, 999999, 0)
    moneyForm:ControlHelp("Adjustable maximum physical pocket cash (default $999,999). Extra money can be stored via TBMG-Transfers at any Bank ATM.")

    OwnerCheckBox(moneyForm, "GTA-Style NPC Cash Drops on Death", "tbmg_npc_cash_drops")
    moneyForm:ControlHelp("Killed NPCs have a random chance to drop floating, spinning green cash bricks you can walk over to collect.")

    OwnerCheckBox(moneyForm, "Uncapped Bitcoin (TBMG Coin) Market Price (Default ON)", "tbmg_bitcoin_uncapped")
    moneyForm:ControlHelp("When ON, Bitcoin has no upper limit and whale deposits can push it arbitrarily high. Turn OFF to cap at $1,000,000.")

    OwnerCheckBox(moneyForm, "Free Sandbox Shopping Mode (All Gun & Prop Shops $0)", "tbmg_shops_free")
    moneyForm:ControlHelp("When ON, every Normal, Computer, Detonate, Sketchy, and Gun Shop item costs $0 (Default OFF).")

    local btnGivePlayer = moneyForm:Button("Give Player Money... (Cash or TBMG-Transfer)")
    btnGivePlayer.DoClick = function()
        net.Start("TBMG_OpenOwnerGiveMoney")
        net.SendToServer()
    end

    local btnCash5k = moneyForm:Button("Give Yourself +$5,000 Cash")
    btnCash5k.DoClick = function() RunConsoleCommand("tbmg_give_cash", "5000") end

    local btnCash50k = moneyForm:Button("Give Yourself +$50,000 Cash")
    btnCash50k.DoClick = function() RunConsoleCommand("tbmg_give_cash", "50000") end

    local btnExportBank = moneyForm:Button("Export TBMG-Transfers Bank Data (JSON)")
    btnExportBank.DoClick = function()
        net.Start("TBMG_ATM_ExportData")
        net.SendToServer()
    end
    moneyForm:ControlHelp("Owner settings save to data/tbmg_country_settings.json; persistent SteamID64 TBMG-Transfers bank accounts save to data/tbmg_atm_accounts.json.")

    -- Dedicated Final Section (VERY BOTTOM): Angel Companion & MCPD K-9 Settings!
    local angelForm = vgui.Create("DForm", parentScroll)
    angelForm:Dock(TOP)
    angelForm:DockMargin(4, 4, 4, 8)
    angelForm:SetName("Angel")

    OwnerCheckBox(angelForm, "Allow Angel to Follow Owner When Told [E] (Default ON)", "tbmg_angel_follow")
    OwnerCheckBox(angelForm, "Auto-Teleport to Owner When Lost (Default ON)", "tbmg_angel_teleport")
    OwnerCheckBox(angelForm, "Run on All Fours When Sprinting / Fetching (Default ON)", "tbmg_angel_quadruped")
    angelForm:ControlHelp("Angel waits in place on spawn until you press [E] on him to follow. He walks upright normally and drops onto all fours to sprint fast when catching up, fetching, or hunting suspects.")
    OwnerCheckBox(angelForm, "Allow Angel to Eat Player (Default OFF)", "tbmg_angel_can_eat_player")
    OwnerCheckBox(angelForm, "Enable Angel Hunger System (Default OFF — Requires Eat Player ON)", "tbmg_angel_hunger")
    angelForm:ControlHelp("Both OFF by default and linked: if 'Allow Angel to Eat Player' is OFF, Angel's hunger system does not exist and Extra Features -> Get Eaten is disabled.")
    OwnerCheckBox(angelForm, "MCPD K-9 Duty Mode (Vest, Holster & Hunt Suspects)", "tbmg_angel_mcpd_mode")
    angelForm:ControlHelp("While you are On MCPD Duty (or using the dedicated Police Angel K-9), Angel wears an MCPD tactical vest + thigh holster, actively intercepts wanted suspects & attackers, and asks 'Did I do a good job?'")
    OwnerCheckBox(angelForm, "Play Catch With Thrown Props & Live Grenades (Default ON)", "tbmg_angel_play_catch")
    angelForm:ControlHelp("Throw small/medium physics props (or a live frag grenade!) and Angel sprints on all fours to catch it in his mouth and bring it right back!")
    OwnerCheckBox(angelForm, "Auto-Equip c_hands 'Head Rubs' on Head [E] (Default ON)", "tbmg_angel_headpat_cutscene")
    angelForm:ControlHelp("Look at Angel's head and press [E] to automatically stow your weapon, snap to the c_hands Head Rubs weapon to pet him, and swap back afterward! You can also spawn Head Rubs to pet any random NPC.")

    -- All sections start COLLAPSED (click a header to open it). Every one is found on the
    -- panel itself, so a new section can't be forgotten.
    local function CollapseAll()
        if not IsValid(parentScroll) then return end
        for _, form in ipairs(parentScroll:GetCanvas():GetChildren()) do
            if form.SetExpanded then
                form:SetExpanded(false)
                form:InvalidateLayout(true)
            end
        end
        parentScroll:InvalidateLayout(true)
    end
    CollapseAll()
    timer.Simple(0, CollapseAll)
end

-- Replace the default Spawnmenu monkey/bricks category icons for "TbMg's Country Collection"
-- across NPCs, Entities, Weapons, Vehicles, and Context Menu with our custom TBMG logo!
list.Set("ContentCategoryIcons", "TbMg's Country Collection", "icon16/tbmg_logo.png")

-- Hold 'C' Context Menu Desktop Icon -> "TBMG Settings" with custom TBMG logo!
list.Set("DesktopWindows", "TBMG_Settings", {
    title     = "TBMG Settings",
    icon      = "icon64/tbmg_settings.png",
    width     = 430,
    height    = 620,
    onewindow = true,
    init      = function(icon, window)
        window:SetTitle("TBMG Settings — TbMg's Country Collection")
        window:SetIcon("icon16/tbmg_logo.png")
        window:SetSizable(true)
        window:Center()

        local scroll = vgui.Create("DScrollPanel", window)
        scroll:Dock(FILL)
        PopulateTBMGSettings(scroll)
    end,
})

-- Also accessible in Q -> Utilities -> TbMg's Country Collection -> TBMG Settings
hook.Add("PopulateToolMenu", "TBMG_UnifiedSettingsPanel", function()
    spawnmenu.AddToolMenuOption("Utilities", "TbMg's Country Collection", "TBMG_Settings", "TBMG Settings", "", "", function(panel)
        panel:ClearControls()
        local scroll = vgui.Create("DScrollPanel", panel)
        scroll:SetTall(520)
        panel:AddItem(scroll)
        PopulateTBMGSettings(scroll)
    end)
end)

-- ============================================================================
-- REGULAR HL2 METROCOP + ONLY 1/2/3 ARM RANK STRIPES + HOLSTERED SMG & MANHACK
-- ============================================================================

local WhiteMat       = Material("models/debug/debugwhite")
local StripeCube     = nil
local HolsterSMG     = nil
local HolsterPistol  = nil
local HolsterManhack = nil

local function EnsureGearModels()
    if not IsValid(StripeCube) then
        StripeCube = ClientsideModel("models/hunter/blocks/cube025x025x025.mdl", RENDERGROUP_OPAQUE)
        if IsValid(StripeCube) then
            StripeCube:SetNoDraw(true)
            StripeCube:SetMaterial("models/debug/debugwhite")
        end
    end
    if not IsValid(HolsterSMG) then
        HolsterSMG = ClientsideModel("models/weapons/w_smg1.mdl", RENDERGROUP_OPAQUE)
        if IsValid(HolsterSMG) then HolsterSMG:SetNoDraw(true) end
    end
    if not IsValid(HolsterPistol) then
        HolsterPistol = ClientsideModel("models/weapons/w_pistol.mdl", RENDERGROUP_OPAQUE)
        if IsValid(HolsterPistol) then HolsterPistol:SetNoDraw(true) end
    end
    if not IsValid(HolsterManhack) then
        HolsterManhack = ClientsideModel("models/manhack.mdl", RENDERGROUP_OPAQUE)
        if IsValid(HolsterManhack) then HolsterManhack:SetNoDraw(true) end
    end
end

local function DrawAccentPiece(bonePos, boneAng, localPos, localAng, scaleVec, r, g, b)
    if not IsValid(StripeCube) then return end
    local wPos, wAng = LocalToWorld(localPos, localAng, bonePos, boneAng)
    StripeCube:SetPos(wPos)
    StripeCube:SetAngles(wAng)
    local mat = Matrix()
    mat:Scale(scaleVec)
    StripeCube:EnableMatrix("RenderMultiply", mat)
    render.SetColorModulation(r, g, b)
    StripeCube:DrawModel()
end

local function DrawModelOnBone(mdl, bonePos, boneAng, localPos, localAng, scaleVec, r, g, b)
    if not IsValid(mdl) then return end
    local wPos, wAng = LocalToWorld(localPos, localAng, bonePos, boneAng)
    mdl:SetPos(wPos)
    mdl:SetAngles(wAng)
    local mat = Matrix()
    mat:Scale(scaleVec)
    mdl:EnableMatrix("RenderMultiply", mat)
    render.SetColorModulation(r, g, b)
    mdl:DrawModel()
end

-- the SWAT rifle lying flat across the back, magazine down
local function DrawSlungRifle(bonePos, boneAng)
    local wPos, wAng = LocalToWorld(Vector(1.5, -6.5, 0.8), Angle(-40, 0, 180), bonePos, boneAng)
    local mat = Matrix()
    mat:Translate(wPos)
    mat:Rotate(wAng)
    mat:Scale(Vector(0.82, 0.82, 0.82))
    mat:Translate(Vector(4, 0, 0.8))    -- the gun's middle
    TBMG_SWATGUN.Draw(mat)
end

local CachedMCPD = {}
local NextCacheRefresh = 0

local function GetVisibleMCPD()
    local now = CurTime()
    if now >= NextCacheRefresh then
        NextCacheRefresh = now + 0.25
        CachedMCPD = {}
        for _, cls in ipairs({ "npc_metropolice", "npc_combine_s", "npc_citizen" }) do
            for _, ent in ipairs(ents.FindByClass(cls)) do
                if IsValid(ent)
                    and not ent:IsDormant()
                    and not ent:GetNoDraw()
                    and TBMG_SYNC
                    and TBMG_SYNC.HasFlag(ent, TBMG_SYNC.F_MCPD_UNIT)
                    and TBMG_SYNC.IsAlive(ent)
                then
                    CachedMCPD[#CachedMCPD + 1] = ent
                end
            end
        end
    end
    return CachedMCPD
end

local function HasAnyLivingMCPD()
    if GetGlobalBool("MCPD_PoliceForceGrace", false) then return true end
    if GetGlobalInt("MCPD_ActiveCount", 0) > 0 then return true end
    if #GetVisibleMCPD() > 0 then return true end
    for _, cls in ipairs({ "ent_mcpd_cruiser", "ent_mcpd_swat_van", "ent_mcpd_semi", "ent_mcpd_apc", "ent_mcpd_chopper", "npc_metropolice" }) do
        if #ents.FindByClass(cls) > 0 then return true end
    end
    return false
end

--- a bone's number, looked up once per model instead of every frame
function TBMG_CachedBone(ent, name)
    local ids = ent.TBMG_BoneIds
    local model = ent:GetModel()
    if not ids or ids.model ~= model then ids = { model = model } ent.TBMG_BoneIds = ids end
    local id = ids[name]
    if id == nil then id = ent:LookupBone(name) or false ids[name] = id end
    return id or nil
end

hook.Add("PostDrawOpaqueRenderables", "MCPD_DrawRankStripesAndHolsters", function(bDepth, bSkybox)
    if bSkybox then return end
    if TBMG_BG and not TBMG_BG.On("gear") then return end
    local S = TBMG_SYNC
    if not S then return end

    -- only officers you can actually see get their little extras (stripes, holsters, slung rifle)
    local units, eye, look = {}, EyePos(), EyeAngles():Forward()
    for _, ent in ipairs(GetVisibleMCPD()) do
        if IsValid(ent) then
            local to = ent:GetPos() - eye
            local d2 = to:LengthSqr()
            if d2 < 2500 * 2500 and (d2 < 250 * 250 or to:Dot(look) > 0) then units[#units + 1] = ent end
        end
    end
    if #units == 0 then return end

    EnsureGearModels()

    -- PASS 1: Holstered SMG/Manhack on Officers + Back-Slung Assault Rifle & Thigh Pistol on SWAT!
    render.MaterialOverride(nil)
    for _, ent in ipairs(units) do
        if IsValid(ent) and not ent:IsDormant() then
            local f = S.GetFlags(ent)
            if bit.band(f, S.F_MCPD_DEAD) == 0 and bit.band(f, S.F_MCPD_NOGEAR) == 0 then
                local activeWep = ent:GetActiveWeapon()
                local activeCls = IsValid(activeWep) and activeWep:GetClass() or ""

                if bit.band(f, S.F_MCPD_UNDERCOVER) ~= 0 then
                    -- Undercover MCPD Officer: plain civilian clothes with pistol holstered upright & flush OUTSIDE right hip!
                    -- (`w_pistol.mdl` barrel=+X, grip=-Z, thin=+Y; `Bip01_R_Thigh` down=+X, fwd=+Y, outside=-Z -> Angle(8, 0, -90)!)
                    if activeCls ~= "weapon_pistol" and activeCls ~= "weapon_smg1" and activeCls ~= "weapon_mcpd_rifle" then
                        local rThigh = TBMG_CachedBone(ent, "ValveBiped.Bip01_R_Thigh")
                        if rThigh then
                            local tm = ent:GetBoneMatrix(rThigh)
                            if tm and tm:GetTranslation():LengthSqr() > 1 then
                                DrawModelOnBone(HolsterPistol, tm:GetTranslation(), tm:GetAngles(), Vector(2.4, 0.2, -6.4), Angle(8, 0, -90), Vector(0.95, 0.95, 0.95), 0.78, 0.80, 0.84)
                            end
                        end
                    end
                elseif bit.band(f, S.F_MCPD_SWAT) ~= 0 then
                    -- SWAT: the rifle is slung across the back whenever something else is in their hands.
                    -- (Helmet, pads and leg holster are in cl_tbmg_swat_gear.lua.)
                    if activeCls ~= "weapon_mcpd_rifle" and activeCls ~= "weapon_smg1" and bit.band(f, S.F_RIOT) == 0 and bit.band(f, S.F_BALLISTIC) == 0 then
                        local spine2 = TBMG_CachedBone(ent, "ValveBiped.Bip01_Spine2")
                        if spine2 then
                            local sm = ent:GetBoneMatrix(spine2)
                            if sm and sm:GetTranslation():LengthSqr() > 1 then
                                DrawSlungRifle(sm:GetTranslation(), sm:GetAngles())
                            end
                        end
                    end
                elseif bit.band(f, S.F_MCPD_JUGG) == 0 and bit.band(f, S.F_MCPD_PARKING) == 0 then
                    local holdingSMG = (activeCls == "weapon_smg1" or activeCls == "weapon_mcpd_rifle")
                    if not holdingSMG then
                        local spine2 = TBMG_CachedBone(ent, "ValveBiped.Bip01_Spine2")
                        if spine2 then
                            local sm = ent:GetBoneMatrix(spine2)
                            if sm and sm:GetTranslation():LengthSqr() > 1 then
                                DrawModelOnBone(HolsterSMG, sm:GetTranslation(), sm:GetAngles(), Vector(2.4, -6.8, 0.0), Angle(-42, 0, 0), Vector(0.92, 0.92, 0.92), 1, 1, 1)
                            end
                        end
                    end

                    if bit.band(f, S.F_MCPD_MANHACK) ~= 0 then
                        local waistBone = TBMG_CachedBone(ent, "ValveBiped.Bip01_Spine")
                        if waistBone then
                            local wm = ent:GetBoneMatrix(waistBone)
                            if wm and wm:GetTranslation():LengthSqr() > 1 then
                                DrawModelOnBone(HolsterManhack, wm:GetTranslation(), wm:GetAngles(), Vector(-1.8, 0.4, -7.8), Angle(0, 90, 0), Vector(0.34, 0.34, 0.34), 1, 1, 1)
                            end
                        end
                    end
                end
            end
        end
    end

    -- PASS 2: Riot Steel & Beacons (Juggernauts), Undercover Holster, Parking PDA, & Area Guard Stripes!
    if IsValid(StripeCube) then
        render.MaterialOverride(WhiteMat)
        local flashRed = (math.floor(CurTime() * 7.0) % 2 == 0)
        for _, ent in ipairs(units) do
            if IsValid(ent) and not ent:IsDormant() then
                local f = S.GetFlags(ent)
                if bit.band(f, S.F_MCPD_DEAD) == 0 then
                    if bit.band(f, S.F_MCPD_JUGG) ~= 0 then
                        -- Heavy Bolted Ballistic Chest Plate + Back Plate
                        local sp2 = TBMG_CachedBone(ent, "ValveBiped.Bip01_Spine2")
                        if sp2 then
                            local sm = ent:GetBoneMatrix(sp2)
                            if sm and sm:GetTranslation():LengthSqr() > 1 then
                                local p, a = sm:GetTranslation(), sm:GetAngles()
                                DrawAccentPiece(p, a, Vector(2.2, 6.2, 0), Angle(0, 0, 0), Vector(1.15, 0.28, 1.12), 0.16, 0.19, 0.25)
                                DrawAccentPiece(p, a, Vector(1.8, -6.4, 0), Angle(0, 0, 0), Vector(1.10, 0.26, 1.08), 0.15, 0.18, 0.23)
                            end
                        end
                        -- Oversized Steel Shoulder Pauldrons + Alternating Red/Blue Police Shoulder Beacons!
                        for idxArm, armBoneName in ipairs({ "ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_R_UpperArm" }) do
                            local armBone = TBMG_CachedBone(ent, armBoneName)
                            if armBone then
                                local m = ent:GetBoneMatrix(armBone)
                                if m and m:GetTranslation():LengthSqr() > 1 then
                                    local aPos, aAng = m:GetTranslation(), m:GetAngles()
                                    DrawAccentPiece(aPos, aAng, Vector(2.4, 0, 0), Angle(0, 0, 0), Vector(0.68, 0.72, 0.72), 0.18, 0.21, 0.28)
                                    if idxArm == 1 then
                                        DrawAccentPiece(aPos, aAng, Vector(0.6, 2.2, 3.6), Angle(0, 0, 0), Vector(0.24, 0.24, 0.24), flashRed and 1.0 or 0.25, 0.08, 0.08)
                                    else
                                        DrawAccentPiece(aPos, aAng, Vector(0.6, 2.2, -3.6), Angle(0, 0, 0), Vector(0.24, 0.24, 0.24), 0.08, 0.22, (not flashRed) and 1.0 or 0.25)
                                    end
                                end
                            end
                        end
                    elseif bit.band(f, S.F_MCPD_UNDERCOVER) ~= 0 then
                        -- Undercover Officer: ONLY a snug dark hip holster sleeve outside right hip (ZERO police stripes/badges/baton!)
                        local rThigh = TBMG_CachedBone(ent, "ValveBiped.Bip01_R_Thigh")
                        if rThigh then
                            local tm = ent:GetBoneMatrix(rThigh)
                            if tm and tm:GetTranslation():LengthSqr() > 1 then
                                DrawAccentPiece(tm:GetTranslation(), tm:GetAngles(), Vector(2.8, 0.2, -5.8), Angle(0, 0, 0), Vector(0.42, 0.24, 0.14), 0.09, 0.10, 0.12)
                            end
                        end
                    elseif bit.band(f, S.F_MCPD_PARKING) ~= 0 then
                        -- Parking vest is baked onto the uniform texture; draw handheld electronic ticket PDA in right hand
                        local rHand = TBMG_CachedBone(ent, "ValveBiped.Bip01_R_Hand")
                        if rHand then
                            local hm = ent:GetBoneMatrix(rHand)
                            if hm and hm:GetTranslation():LengthSqr() > 1 then
                                local hp, ha = hm:GetTranslation(), hm:GetAngles()
                                DrawAccentPiece(hp, ha, Vector(3.4, -1.6, 0.4), Angle(15, 0, 0), Vector(0.42, 0.14, 0.28), 0.12, 0.14, 0.18)
                                DrawAccentPiece(hp, ha, Vector(3.6, -2.3, 0.4), Angle(15, 0, 0), Vector(0.28, 0.06, 0.20), 0.28, 0.78, 0.96)
                            end
                        end
                    elseif bit.band(f, S.F_MCPD_AREAGUARD) ~= 0 then
                        -- MCPD Area Guard: amber/yellow checkpoint guard stripes on both shoulders!
                        for _, armBoneName in ipairs({ "ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_R_UpperArm" }) do
                            local armBone = TBMG_CachedBone(ent, armBoneName)
                            if armBone then
                                local m = ent:GetBoneMatrix(armBone)
                                if m and m:GetTranslation():LengthSqr() > 1 then
                                    local aPos, aAng = m:GetTranslation(), m:GetAngles()
                                    DrawAccentPiece(aPos, aAng, Vector(3.2, 0, 0), Angle(0, 0, 0), Vector(0.14, 0.46, 0.46), 1.0, 0.76, 0.08)
                                    DrawAccentPiece(aPos, aAng, Vector(4.6, 0, 0), Angle(0, 0, 0), Vector(0.06, 0.44, 0.44), 0.12, 0.12, 0.14)
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    render.SetColorModulation(1, 1, 1)
    render.MaterialOverride(nil)
end)

-- ============================================================================
-- SURRENDER / BRIBE ($5,000) POPUP + PRISON GUARD MENU + 4-DIFFICULTY TIC-TAC-TOE
-- ============================================================================

local PrisonClientState = {
    inPrison    = false,
    releaseTime = 0,
    reasonText  = "",
    cash        = 25000,
    guard       = NULL,
}

net.Receive("MCPD_PrisonState", function()
    PrisonClientState.inPrison    = net.ReadBool()
    local remSec                  = net.ReadFloat()
    PrisonClientState.releaseTime = CurTime() + remSec
    PrisonClientState.reasonText  = net.ReadString()
    PrisonClientState.cash        = net.ReadInt(32)
    PrisonClientState.guard       = net.ReadEntity()
end)

--- Instant Surrender / Bribe / $5 Breathing / Speeding / False Report Popup
--- Clicking the [X] button to dismiss ANY "Hold it right there!" popup -> INSTANT 2 STARS!
net.Receive("MCPD_SurrenderPrompt", function()
    local offense  = net.ReadString()
    local duration = net.ReadUInt(32)
    local cost     = net.ReadInt(32)
    local cash     = net.ReadDouble()
    local bankBal  = net.ReadDouble()
    local fmtM     = TBMG_FormatMoney or function(n) return "$" .. string.Comma(math.floor(tonumber(n) or 0)) end

    local didPick = false
    local function AttachRefusalOnClose(frame)
        frame.OnClose = function()
            if not didPick then
                net.Start("MCPD_SurrenderChoice")
                    net.WriteString("refuse_close")
                    net.WriteString("cash")
                net.SendToServer()
            end
        end
    end

    local function SendSurrenderPayment(choiceStr, payMethod, frame)
        didPick = true
        net.Start("MCPD_SurrenderChoice")
            net.WriteString(choiceStr)
            net.WriteString(payMethod)
        net.SendToServer()
        frame:Close()
    end

    -- Special Crime: Breathing Too Closely -> ONLY a $5 fine, Cash OR TBMG-Transfer!
    if offense == "breathing" then
        local frame = vgui.Create("DFrame")
        frame:SetSize(480, 214)
        frame:Center()
        frame:SetTitle("MCPD — CITATION ($5 VIOLATION)  |  Closing [X] = 2 Stars!")
        frame:MakePopup()
        frame:SetDeleteOnClose(true)
        AttachRefusalOnClose(frame)

        local info = vgui.Create("DLabel", frame)
        info:SetPos(18, 36)
        info:SetSize(444, 82)
        info:SetWrap(true)
        info:SetFont("DermaDefaultBold")
        info:SetText("MCPD Officer: \"Hold it right there! You're breathing way too closely next to me!\"\nViolation: Breathing Too Closely Next to an Officer   |   Penalty: " .. fmtM(cost) .. "\nCash: " .. fmtM(cash) .. "   |   TBMG-Transfer Bank: " .. fmtM(bankBal))

        local payCashBtn = vgui.Create("DButton", frame)
        payCashBtn:SetPos(18, 134)
        payCashBtn:SetSize(216, 52)
        payCashBtn:SetFont("DermaDefaultBold")
        payCashBtn:SetText("PAY " .. fmtM(cost) .. " WITH CASH")
        payCashBtn:SetTextColor(Color(255, 255, 255))
        payCashBtn.Paint = function(self, w, h)
            draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(46, 155, 76) or Color(34, 125, 60))
        end
        payCashBtn.DoClick = function() SendSurrenderPayment("pay_breathing", "cash", frame) end

        local payBankBtn = vgui.Create("DButton", frame)
        payBankBtn:SetPos(246, 134)
        payBankBtn:SetSize(216, 52)
        payBankBtn:SetFont("DermaDefaultBold")
        payBankBtn:SetText("PAY " .. fmtM(cost) .. " — TBMG-TRANSFER")
        payBankBtn:SetTextColor(Color(255, 255, 255))
        payBankBtn.Paint = function(self, w, h)
            draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(50, 142, 224) or Color(34, 108, 182))
        end
        payBankBtn.DoClick = function() SendSurrenderPayment("pay_breathing", "tbmg_transfer", frame) end
        return
    end

    -- Pointing a gun at an officer: a citation. Enough money: pay it, or go to prison. Not enough: the window goes red
    -- and the only thing left is prison (or the X, which makes you 2 stars).
    if offense == "gun_point" then
        local canCash, canBank = cash >= cost, bankBal >= cost
        local broke = not (canCash or canBank)
        local frame = vgui.Create("DFrame")
        frame:SetSize(480, broke and 220 or 270)
        frame:Center()
        frame:SetTitle("MCPD — CITATION  |  Closing [X] = 2 Stars!")
        frame:MakePopup()
        frame:SetDeleteOnClose(true)
        AttachRefusalOnClose(frame)
        if broke then
            frame.Paint = function(self, w, h)
                draw.RoundedBox(6, 0, 0, w, h, Color(128, 20, 24))
                draw.RoundedBoxEx(6, 0, 0, w, 24, Color(86, 10, 14), true, true, false, false)
            end
        end

        local info = vgui.Create("DLabel", frame)
        info:SetPos(18, 34)
        info:SetSize(444, 100)
        info:SetWrap(true)
        info:SetFont("DermaDefaultBold")
        if broke then info:SetTextColor(Color(255, 232, 232)) end
        local line = "MCPD Officer: \"Hold it right there!\"\nPointing a gun at an officer is illegal.\nCitation: " .. fmtM(cost) .. " or prison (" .. (duration >= 3600 and (math.floor(duration / 3600) .. " hours") or (math.max(1, math.floor(duration / 60)) .. " minutes")) .. ").\nCash: " .. fmtM(cash) .. "   |   TBMG-Transfer Bank: " .. fmtM(bankBal)
        if broke then line = line .. "\nYou can't afford it." end
        info:SetText(line)

        local y = 140
        local function Button(text, normal, hover, fn)
            local b = vgui.Create("DButton", frame)
            b:SetPos(18, y)
            b:SetSize(444, 46)
            b:SetFont("DermaDefaultBold")
            b:SetText(text)
            b:SetTextColor(Color(255, 255, 255))
            b.Paint = function(self, w, h) draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and hover or normal) end
            b.DoClick = fn
            y = y + 54
        end
        if canCash then Button("PAY " .. fmtM(cost) .. " WITH CASH", Color(34, 125, 60), Color(46, 155, 76), function() SendSurrenderPayment("pay_gunpoint", "cash", frame) end) end
        if canBank then Button("PAY " .. fmtM(cost) .. " WITH TBMG-TRANSFER", Color(34, 108, 182), Color(50, 142, 224), function() SendSurrenderPayment("pay_gunpoint", "tbmg_transfer", frame) end) end
        Button("GO TO PRISON", broke and Color(30, 8, 10) or Color(56, 66, 84), broke and Color(60, 14, 18) or Color(80, 92, 114), function()
            SendSurrenderPayment("go_prison_gunpoint", "cash", frame)
        end)
        return
    end

    -- Speeding Pull-Over Citation -> Pay $250 with Cash OR TBMG-Transfer, OR Surrender!
    if offense == "speeding" then
        local frame = vgui.Create("DFrame")
        frame:SetSize(480, 260)
        frame:Center()
        frame:SetTitle("MCPD — SPEEDING CITATION  |  Closing [X] = 2 Stars!")
        frame:MakePopup()
        frame:SetDeleteOnClose(true)
        AttachRefusalOnClose(frame)

        local info = vgui.Create("DLabel", frame)
        info:SetPos(18, 34)
        info:SetSize(444, 86)
        info:SetWrap(true)
        info:SetFont("DermaDefaultBold")
        info:SetText("MCPD Officer: \"Hold it right there! Good thing you pulled over.\"\nViolation: Brake Checking a Police Car   |   Ticket: " .. fmtM(cost) .. "\nCash: " .. fmtM(cash) .. "   |   TBMG-Transfer Bank: " .. fmtM(bankBal) .. "\n(Closing this window with [X] results in an instant 2-Star Wanted Level!)")

        local payCashBtn = vgui.Create("DButton", frame)
        payCashBtn:SetPos(18, 132)
        payCashBtn:SetSize(216, 48)
        payCashBtn:SetFont("DermaDefaultBold")
        payCashBtn:SetText("PAY " .. fmtM(cost) .. " WITH CASH")
        payCashBtn:SetTextColor(Color(255, 255, 255))
        payCashBtn.Paint = function(self, w, h)
            draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(46, 155, 76) or Color(34, 125, 60))
        end
        payCashBtn.DoClick = function() SendSurrenderPayment("pay_speeding", "cash", frame) end

        local payBankBtn = vgui.Create("DButton", frame)
        payBankBtn:SetPos(246, 132)
        payBankBtn:SetSize(216, 48)
        payBankBtn:SetFont("DermaDefaultBold")
        payBankBtn:SetText("PAY " .. fmtM(cost) .. " — TBMG-TRANSFER")
        payBankBtn:SetTextColor(Color(255, 255, 255))
        payBankBtn.Paint = function(self, w, h)
            draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(50, 142, 224) or Color(34, 108, 182))
        end
        payBankBtn.DoClick = function() SendSurrenderPayment("pay_speeding", "tbmg_transfer", frame) end

        local surrBtn = vgui.Create("DButton", frame)
        surrBtn:SetPos(18, 192)
        surrBtn:SetSize(444, 46)
        surrBtn:SetFont("DermaDefaultBold")
        surrBtn:SetText("SURRENDER (2 Minutes in Prison)")
        surrBtn:SetTextColor(Color(255, 255, 255))
        surrBtn.Paint = function(self, w, h)
            draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(80, 92, 114) or Color(56, 66, 84))
        end
        surrBtn.DoClick = function() SendSurrenderPayment("surrender", "cash", frame) end
        return
    end

    local frame = vgui.Create("DFrame")
    frame:SetSize(490, 274)
    frame:Center()
    frame:SetTitle(offense == "false_report" and "MCPD — YOU ARE NOW WANTED!" or "MCPD — SURRENDER OR BRIBE")
    frame:MakePopup()
    frame:SetDeleteOnClose(true)
    AttachRefusalOnClose(frame)

    local sentStr
    if duration >= 3600 then
        local hrs = math.floor(duration / 3600)
        sentStr = hrs .. (hrs == 1 and " Hour in Prison" or " Hours in Prison")
    else
        sentStr = math.max(1, math.floor(duration / 60)) .. " Minutes in Prison"
    end

    local offStr
    if offense == "gunfire" then
        offStr = "Discharging a Weapon"
    elseif offense == "civ_harass" then
        offStr = "Harassing an Innocent Civilian"
    elseif offense == "false_report" then
        offStr = "FALSE POLICE REPORT (Accused of Killing an Innocent MCPD Officer!)"
    else
        offStr = "Harassing an Officer"
    end

    local info = vgui.Create("DLabel", frame)
    info:SetPos(18, 34)
    info:SetSize(454, 98)
    info:SetWrap(true)
    info:SetFont("DermaDefaultBold")
    local headerLine = (offense == "false_report") and "YOU ARE NOW WANTED! MCPD Officer: \"Hold it right there!\"" or "MCPD Officer: \"Hold it right there!\""
    info:SetText(headerLine .. "\nOffense: " .. offStr .. "\nSentence: " .. sentStr .. "   |   Bribe: " .. fmtM(cost) .. "\nCash: " .. fmtM(cash) .. "   |   TBMG-Transfer Bank: " .. fmtM(bankBal))

    local bribeCashBtn = vgui.Create("DButton", frame)
    bribeCashBtn:SetPos(18, 146)
    bribeCashBtn:SetSize(221, 50)
    bribeCashBtn:SetFont("DermaDefaultBold")
    bribeCashBtn:SetText("BRIBE (" .. fmtM(cost) .. ") — CASH")
    bribeCashBtn:SetTextColor(Color(255, 255, 255))
    bribeCashBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(46, 155, 76) or Color(34, 125, 60))
    end
    bribeCashBtn.DoClick = function() SendSurrenderPayment("bribe", "cash", frame) end

    local bribeBankBtn = vgui.Create("DButton", frame)
    bribeBankBtn:SetPos(251, 146)
    bribeBankBtn:SetSize(221, 50)
    bribeBankBtn:SetFont("DermaDefaultBold")
    bribeBankBtn:SetText("BRIBE (" .. fmtM(cost) .. ") — TBMG-TRANSFER")
    bribeBankBtn:SetTextColor(Color(255, 255, 255))
    bribeBankBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(50, 142, 224) or Color(34, 108, 182))
    end
    bribeBankBtn.DoClick = function() SendSurrenderPayment("bribe", "tbmg_transfer", frame) end

    local surrBtn = vgui.Create("DButton", frame)
    surrBtn:SetPos(18, 208)
    surrBtn:SetSize(454, 46)
    surrBtn:SetFont("DermaDefaultBold")
    surrBtn:SetText("SURRENDER (" .. sentStr .. ")")
    surrBtn:SetTextColor(Color(255, 255, 255))
    surrBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(80, 92, 114) or Color(56, 66, 84))
    end
    surrBtn.DoClick = function() SendSurrenderPayment("surrender", "cash", frame) end
end)

-- ============================================================================
-- PRESS 'E' ON ANY MCPD OFFICER: PAY BOUNTY (CASH OR TBMG-TRANSFER) + BLAME WIZARD!
-- ============================================================================

local function OpenBlameTargetList(officer, cash, bankBal, mode, targetRows)
    local fmtM      = TBMG_FormatMoney or function(n) return "$" .. string.Comma(math.floor(tonumber(n) or 0)) end
    local isNPCMode = (mode == "npcs")
    local frame = vgui.Create("DFrame")
    frame:SetSize(540, 488)
    frame:Center()
    frame:SetTitle(isNPCMode and "MCPD — Blame / Frame an NPC on the Map" or "MCPD — Blame / Frame a Player")
    frame:MakePopup()
    frame:SetDeleteOnClose(true)

    local lbl = vgui.Create("DLabel", frame)
    lbl:SetPos(16, 30)
    lbl:SetSize(508, 22)
    lbl:SetFont("DermaDefaultBold")
    lbl:SetText("Cash: " .. fmtM(cash) .. "   |   TBMG-Transfer Bank: " .. fmtM(bankBal) .. "   |   Pick target, Stars (1-8★), & Payment")

    local listY = 56
    local selectedIdx = 0
    local selectedName = ""

    local starSlider, paySlider, confirmCashBtn, confirmBankBtn
    local updatingSliders = false
    local lastMinCost, lastMaxPay = -1, -1

    local function RefreshConfirmLabel()
        if not IsValid(starSlider) or not IsValid(paySlider) then return end
        local stars = math.Clamp(math.Round(starSlider:GetValue()), 1, 8)
        local pVal  = math.Round(paySlider:GetValue())
        local who   = (selectedName ~= "") and selectedName or "Select Target"
        if IsValid(confirmCashBtn) then
            confirmCashBtn:SetText("PAY CASH (" .. fmtM(pVal) .. ") -> " .. who .. " [" .. stars .. "★]")
        end
        if IsValid(confirmBankBtn) then
            confirmBankBtn:SetText("TBMG-TRANSFER (" .. fmtM(pVal) .. ") -> " .. who .. " [" .. stars .. "★]")
        end
    end

    local function RefreshMinCost()
        if updatingSliders then return end
        if not IsValid(starSlider) or not IsValid(paySlider) then return end
        updatingSliders = true

        local stars   = math.Clamp(math.Round(starSlider:GetValue()), 1, 8)
        local minCost = stars * (CONFIG.BlameCostPerStar or 500)
        local maxPay  = math.min(9999999, math.max(minCost, cash, bankBal))
        if minCost ~= lastMinCost then
            lastMinCost = minCost
            paySlider:SetMin(minCost)
        end
        if maxPay ~= lastMaxPay then
            lastMaxPay = maxPay
            paySlider:SetMax(maxPay)
        end
        if paySlider:GetValue() < minCost then
            paySlider:SetValue(minCost)
        end

        updatingSliders = false
        RefreshConfirmLabel()
    end

    local function SendBlame(isRandom, payMethod)
        if not isRandom and selectedIdx <= 0 then return end
        local stars = math.Clamp(math.Round(starSlider:GetValue()), 1, 8)
        local pay   = math.Round(paySlider:GetValue())
        net.Start("MCPD_OfficerAction")
            net.WriteEntity(officer)
            net.WriteString("blame_target")
            net.WriteBool(isRandom)
            net.WriteUInt(isRandom and 0 or selectedIdx, 16)
            net.WriteUInt(stars, 4)
            net.WriteDouble(pay)
            net.WriteString(payMethod)
        net.SendToServer()
        frame:Close()
    end

    if isNPCMode then
        local randCashBtn = vgui.Create("DButton", frame)
        randCashBtn:SetPos(16, 56)
        randCashBtn:SetSize(248, 34)
        randCashBtn:SetFont("DermaDefaultBold")
        randCashBtn:SetText("RANDOM NPC — PAY WITH CASH")
        randCashBtn:SetTextColor(Color(255, 255, 255))
        randCashBtn.Paint = function(self, w, h)
            draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(185, 118, 34) or Color(150, 92, 24))
        end
        randCashBtn.DoClick = function() SendBlame(true, "cash") end

        local randBankBtn = vgui.Create("DButton", frame)
        randBankBtn:SetPos(276, 56)
        randBankBtn:SetSize(248, 34)
        randBankBtn:SetFont("DermaDefaultBold")
        randBankBtn:SetText("RANDOM NPC — TBMG-TRANSFER")
        randBankBtn:SetTextColor(Color(255, 255, 255))
        randBankBtn.Paint = function(self, w, h)
            draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(50, 142, 224) or Color(34, 108, 182))
        end
        randBankBtn.DoClick = function() SendBlame(true, "tbmg_transfer") end
        listY = 98
    end

    local listView = vgui.Create("DListView", frame)
    listView:SetPos(16, listY)
    listView:SetSize(508, isNPCMode and 188 or 230)
    listView:SetMultiSelect(false)
    listView:AddColumn(isNPCMode and "NPC Name" or "Player Name")
    if isNPCMode then
        listView:AddColumn("Distance"):SetFixedWidth(86)
    end
    listView:AddColumn("Current Stars"):SetFixedWidth(96)

    for _, row in ipairs(targetRows) do
        local line
        if isNPCMode then
            line = listView:AddLine(row.name, row.dist .. "m", row.stars > 0 and (row.stars .. "★") or "0★")
        else
            line = listView:AddLine(row.name, row.stars > 0 and (row.stars .. "★") or "0★")
        end
        line.TargetEntIdx = row.entIdx
        line.TargetName   = row.name
    end

    listView.OnRowSelected = function(_, _, pnl)
        if IsValid(pnl) then
            selectedIdx  = pnl.TargetEntIdx or 0
            selectedName = pnl.TargetName or ""
            RefreshConfirmLabel()
        end
    end

    starSlider = vgui.Create("DNumSlider", frame)
    starSlider:SetPos(16, 298)
    starSlider:SetSize(508, 32)
    starSlider:SetText("Desired Wanted Level (1★ - 8★)")
    starSlider:SetMin(1)
    starSlider:SetMax(8)
    starSlider:SetDecimals(0)
    starSlider:SetValue(3)
    starSlider.OnValueChanged = function() RefreshMinCost() end

    paySlider = vgui.Create("DNumSlider", frame)
    paySlider:SetPos(16, 338)
    paySlider:SetSize(508, 32)
    paySlider:SetText("Bribe Payment Amount ($)")
    paySlider:SetMin(500)
    paySlider:SetMax(math.min(9999999, math.max(4000, cash, bankBal)))
    paySlider:SetDecimals(0)
    paySlider:SetValue(1500)
    paySlider.OnValueChanged = function() RefreshConfirmLabel() end

    confirmCashBtn = vgui.Create("DButton", frame)
    confirmCashBtn:SetPos(16, 384)
    confirmCashBtn:SetSize(248, 48)
    confirmCashBtn:SetFont("DermaDefaultBold")
    confirmCashBtn:SetTextColor(Color(255, 255, 255))
    confirmCashBtn.Paint = function(self, w, h)
        local canSend = (selectedIdx > 0)
        local bg = canSend and (self:IsHovered() and Color(46, 165, 82) or Color(34, 130, 64)) or Color(72, 76, 84)
        draw.RoundedBox(6, 0, 0, w, h, bg)
    end
    confirmCashBtn.DoClick = function() SendBlame(false, "cash") end

    confirmBankBtn = vgui.Create("DButton", frame)
    confirmBankBtn:SetPos(276, 384)
    confirmBankBtn:SetSize(248, 48)
    confirmBankBtn:SetFont("DermaDefaultBold")
    confirmBankBtn:SetTextColor(Color(255, 255, 255))
    confirmBankBtn.Paint = function(self, w, h)
        local canSend = (selectedIdx > 0)
        local bg = canSend and (self:IsHovered() and Color(50, 142, 224) or Color(34, 108, 182)) or Color(72, 76, 84)
        draw.RoundedBox(6, 0, 0, w, h, bg)
    end
    confirmBankBtn.DoClick = function() SendBlame(false, "tbmg_transfer") end

    local cancelBtn = vgui.Create("DButton", frame)
    cancelBtn:SetPos(16, 442)
    cancelBtn:SetSize(508, 32)
    cancelBtn:SetFont("DermaDefaultBold")
    cancelBtn:SetText("Cancel")
    cancelBtn:SetTextColor(Color(235, 238, 245))
    cancelBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(86, 92, 102) or Color(64, 68, 76))
    end
    cancelBtn.DoClick = function() frame:Close() end

    RefreshMinCost()
end

local function OpenBlameCategoryQuestion(officer, cash, bankBal, playersList, npcsList)
    local frame = vgui.Create("DFrame")
    frame:SetSize(430, 210)
    frame:Center()
    frame:SetTitle("MCPD Officer — Report / Frame Someone")
    frame:MakePopup()
    frame:SetDeleteOnClose(true)

    local q = vgui.Create("DLabel", frame)
    q:SetPos(18, 36)
    q:SetSize(394, 42)
    q:SetWrap(true)
    q:SetFont("DermaDefaultBold")
    q:SetText("MCPD Officer: \"Alright, who are we putting a warrant out on?\nAre you talking about Players or NPCs?\"")

    local plyBtn = vgui.Create("DButton", frame)
    plyBtn:SetPos(20, 92)
    plyBtn:SetSize(188, 52)
    plyBtn:SetFont("DermaDefaultBold")
    plyBtn:SetText("PLAYERS (" .. #playersList .. ")")
    plyBtn:SetTextColor(Color(255, 255, 255))
    plyBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(58, 126, 212) or Color(42, 96, 168))
    end
    plyBtn.DoClick = function()
        frame:Close()
        OpenBlameTargetList(officer, cash, bankBal, "players", playersList)
    end

    local npcBtn = vgui.Create("DButton", frame)
    npcBtn:SetPos(222, 92)
    npcBtn:SetSize(188, 52)
    npcBtn:SetFont("DermaDefaultBold")
    npcBtn:SetText("NPCs (" .. #npcsList .. ")")
    npcBtn:SetTextColor(Color(255, 255, 255))
    npcBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(205, 118, 36) or Color(165, 92, 26))
    end
    npcBtn.DoClick = function()
        frame:Close()
        OpenBlameTargetList(officer, cash, bankBal, "npcs", npcsList)
    end

    local backBtn = vgui.Create("DButton", frame)
    backBtn:SetPos(20, 156)
    backBtn:SetSize(390, 36)
    backBtn:SetFont("DermaDefaultBold")
    backBtn:SetText("Never Mind")
    backBtn:SetTextColor(Color(235, 238, 245))
    backBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(86, 92, 102) or Color(64, 68, 76))
    end
    backBtn.DoClick = function() frame:Close() end
end

net.Receive("MCPD_OpenOfficerMenu", function()
    local officer       = net.ReadEntity()
    local cash          = net.ReadDouble()
    local bankBal       = net.ReadDouble()
    local stars         = net.ReadUInt(4)
    local isFalseReport = net.ReadBool()
    local isOnDuty      = net.ReadBool()
    local fmtM          = TBMG_FormatMoney or function(n) return "$" .. string.Comma(math.floor(tonumber(n) or 0)) end

    local plyCount = net.ReadUInt(8)
    local playersList = {}
    for i = 1, plyCount do
        playersList[i] = {
            entIdx = net.ReadUInt(16),
            name   = net.ReadString(),
            stars  = net.ReadUInt(4),
        }
    end

    local npcCount = net.ReadUInt(8)
    local npcsList = {}
    for i = 1, npcCount do
        npcsList[i] = {
            entIdx = net.ReadUInt(16),
            name   = net.ReadString(),
            dist   = net.ReadUInt(16),
            stars  = net.ReadUInt(4),
        }
    end

    local frame = vgui.Create("DFrame")
    frame:SetSize(492, 344)
    frame:Center()
    frame:SetTitle("MCPD Officer — Citizen Interaction")
    frame:MakePopup()
    frame:SetDeleteOnClose(true)

    local info = vgui.Create("DLabel", frame)
    info:SetPos(18, 34)
    info:SetSize(456, 62)
    info:SetWrap(true)
    info:SetFont("DermaDefaultBold")
    if isOnDuty then
        info:SetText("MCPD Officer: \"Good to see you on patrol, Officer! Stay sharp out there.\"\nStatus: MCPD ON DUTY (Allied with MCPD & Military)\nCash: " .. fmtM(cash) .. "   |   TBMG-Transfer Bank: " .. fmtM(bankBal))
    elseif isFalseReport then
        info:SetText("URGENT: False Police Report active on you! Pay off your bounty now before officers escalate to 2 Stars!\nCash: " .. fmtM(cash) .. "   |   TBMG-Transfer Bank: " .. fmtM(bankBal))
    else
        info:SetText("MCPD Officer: \"Keep it brief, citizen. What do you need?\"\nStatus: " .. (stars > 0 and (stars .. "★ Wanted") or "Not Wanted (0★)") .. "\nCash: " .. fmtM(cash) .. "   |   TBMG-Transfer Bank: " .. fmtM(bankBal))
    end

    local costVal = stars > 0 and (CONFIG.BribeCost or 5000) or (CONFIG.ZeroStarTipCost or 500)
    local payDesc = stars > 0 and ("Off Wanted (" .. fmtM(costVal) .. ")") or ("Tip (" .. fmtM(costVal) .. ")")

    local payCashBtn = vgui.Create("DButton", frame)
    payCashBtn:SetPos(18, 108)
    payCashBtn:SetSize(222, 48)
    payCashBtn:SetFont("DermaDefaultBold")
    payCashBtn:SetText("Pay " .. payDesc .. " — CASH")
    payCashBtn:SetTextColor(Color(255, 255, 255))
    payCashBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(48, 158, 78) or Color(34, 125, 60))
    end
    payCashBtn.DoClick = function()
        net.Start("MCPD_OfficerAction")
            net.WriteEntity(officer)
            net.WriteString("pay_bounty")
            net.WriteString("cash")
        net.SendToServer()
        frame:Close()
    end

    local payBankBtn = vgui.Create("DButton", frame)
    payBankBtn:SetPos(252, 108)
    payBankBtn:SetSize(222, 48)
    payBankBtn:SetFont("DermaDefaultBold")
    payBankBtn:SetText("Pay " .. payDesc .. " — TBMG-TRANSFER")
    payBankBtn:SetTextColor(Color(255, 255, 255))
    payBankBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(50, 142, 224) or Color(34, 108, 182))
    end
    payBankBtn.DoClick = function()
        net.Start("MCPD_OfficerAction")
            net.WriteEntity(officer)
            net.WriteString("pay_bounty")
            net.WriteString("tbmg_transfer")
        net.SendToServer()
        frame:Close()
    end

    local blameBtn = vgui.Create("DButton", frame)
    blameBtn:SetPos(18, 168)
    blameBtn:SetSize(456, 46)
    blameBtn:SetFont("DermaDefaultBold")
    blameBtn:SetText("Blame / Frame Someone (Pay with Cash or TBMG-Transfer!)")
    blameBtn:SetTextColor(Color(255, 255, 255))
    blameBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(195, 118, 36) or Color(158, 92, 24))
    end
    blameBtn.DoClick = function()
        frame:Close()
        OpenBlameCategoryQuestion(officer, cash, bankBal, playersList, npcsList)
    end

    local dutyBtn = vgui.Create("DButton", frame)
    dutyBtn:SetPos(18, 224)
    dutyBtn:SetSize(456, 46)
    dutyBtn:SetFont("DermaDefaultBold")
    local joinBtnText
    if isOnDuty then
        joinBtnText = "Leave MCPD Force (Go Off Duty)"
    elseif stars > 0 then
        joinBtnText = "Join MCPD Force (Pay Off " .. fmtM(CONFIG.BribeCost or 5000) .. " Bounty First!)"
    else
        joinBtnText = "Join MCPD Force (Go On Duty — Suspects Flee From You)"
    end
    dutyBtn:SetText(joinBtnText)
    dutyBtn:SetTextColor(Color(255, 255, 255))
    dutyBtn.Paint = function(self, w, h)
        if isOnDuty then
            draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(186, 56, 56) or Color(148, 38, 38))
        elseif stars > 0 then
            draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(214, 138, 36) or Color(176, 108, 22))
        else
            draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(38, 118, 214) or Color(24, 88, 174))
        end
    end
    dutyBtn.DoClick = function()
        net.Start("MCPD_OfficerAction")
            net.WriteEntity(officer)
            net.WriteString("toggle_mcpd_duty")
            net.WriteString("")
        net.SendToServer()
        frame:Close()
    end

    local closeBtn = vgui.Create("DButton", frame)
    closeBtn:SetPos(18, 282)
    closeBtn:SetSize(456, 42)
    closeBtn:SetFont("DermaDefaultBold")
    closeBtn:SetText("Never Mind")
    closeBtn:SetTextColor(Color(235, 238, 245))
    closeBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(86, 92, 102) or Color(64, 68, 76))
    end
    closeBtn.DoClick = function() frame:Close() end
end)

-- ============================================================================
-- BOUNTY PAYOFF GATE MODAL WHEN A WANTED PLAYER TRIES TO JOIN MCPD
-- ============================================================================

net.Receive("MCPD_PayBountyJoin_Open", function()
    local stars        = net.ReadUInt(4)
    local isImprisoned = net.ReadBool()
    local cost         = net.ReadInt(32)
    local cash         = net.ReadDouble()
    local bankBal      = net.ReadDouble()

    local fmtM = function(n) return "$" .. string.Comma(math.floor(tonumber(n) or 0)) end

    if IsValid(MCPD_POLICE._BountyJoinFrame) then
        MCPD_POLICE._BountyJoinFrame:Close()
    end

    local frame = vgui.Create("DFrame")
    MCPD_POLICE._BountyJoinFrame = frame
    frame:SetSize(486, 266)
    frame:Center()
    frame:SetTitle("")
    frame:ShowCloseButton(true)
    frame:MakePopup()
    frame:SetDeleteOnClose(true)

    frame.Paint = function(_, w, h)
        draw.RoundedBox(8, 0, 0, w, h, Color(14, 22, 36, 246))
        draw.RoundedBox(6, 2, 2, w - 4, 34, Color(142, 26, 26, 235))
        surface.SetDrawColor(235, 92, 74, 210)
        surface.DrawOutlinedRect(0, 0, w, h, 2)
        draw.SimpleText("MCPD RECRUITMENT BLOCKED — ACTIVE WARRANT", "DermaDefaultBold", 14, 19, Color(255, 240, 200), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    local statusStr = isImprisoned and "Currently Imprisoned" or (stars .. "★ Wanted")
    local info = vgui.Create("DLabel", frame)
    info:SetPos(18, 46)
    info:SetSize(450, 64)
    info:SetWrap(true)
    info:SetFont("DermaDefaultBold")
    info:SetTextColor(Color(236, 242, 252))
    info:SetText(
        "You cannot join the Main City Police Department while you have an active warrant (" .. statusStr .. ").\n" ..
        "Pay off your " .. fmtM(cost) .. " bounty first to clear your record and join MCPD!\n" ..
        "Pocket Cash: " .. fmtM(cash) .. "   |   TBMG-Transfer Bank: " .. fmtM(bankBal)
    )

    local cashBtn = vgui.Create("DButton", frame)
    cashBtn:SetPos(18, 120)
    cashBtn:SetSize(450, 42)
    cashBtn:SetFont("DermaDefaultBold")
    cashBtn:SetText("Pay Bounty (" .. fmtM(cost) .. ") — CASH & Join MCPD")
    cashBtn:SetTextColor(Color(255, 255, 255))
    cashBtn.Paint = function(self, w, h)
        local ok = cash >= cost
        local col = ok and (self:IsHovered() and Color(46, 168, 86) or Color(30, 132, 66)) or Color(92, 54, 54)
        draw.RoundedBox(6, 0, 0, w, h, col)
    end
    cashBtn.DoClick = function()
        net.Start("MCPD_PayBountyJoin_Confirm")
            net.WriteString("cash")
        net.SendToServer()
        frame:Close()
    end

    local bankBtn = vgui.Create("DButton", frame)
    bankBtn:SetPos(18, 170)
    bankBtn:SetSize(450, 42)
    bankBtn:SetFont("DermaDefaultBold")
    bankBtn:SetText("Pay Bounty (" .. fmtM(cost) .. ") — TBMG-TRANSFER & Join MCPD")
    bankBtn:SetTextColor(Color(255, 255, 255))
    bankBtn.Paint = function(self, w, h)
        local ok = bankBal >= cost
        local col = ok and (self:IsHovered() and Color(50, 146, 232) or Color(32, 108, 188)) or Color(54, 68, 92)
        draw.RoundedBox(6, 0, 0, w, h, col)
    end
    bankBtn.DoClick = function()
        net.Start("MCPD_PayBountyJoin_Confirm")
            net.WriteString("tbmg_transfer")
        net.SendToServer()
        frame:Close()
    end

    local cancelBtn = vgui.Create("DButton", frame)
    cancelBtn:SetPos(18, 220)
    cancelBtn:SetSize(450, 34)
    cancelBtn:SetFont("DermaDefaultBold")
    cancelBtn:SetText("Cancel (Stay Wanted)")
    cancelBtn:SetTextColor(Color(230, 235, 245))
    cancelBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(86, 92, 104) or Color(62, 66, 76))
    end
    cancelBtn.DoClick = function() frame:Close() end
end)

-- ============================================================================
-- 4-DIFFICULTY TIC-TAC-TOE AI VS MCPD GUARD (EASY / MEDIUM / HARD / IMPOSSIBLE)
-- ============================================================================

local TTT_WIN_LINES = {
    {1,2,3}, {4,5,6}, {7,8,9},
    {1,4,7}, {2,5,8}, {3,6,9},
    {1,5,9}, {3,5,7},
}

local function TTTCheckWinner(b)
    for _, line in ipairs(TTT_WIN_LINES) do
        local a, c, d = b[line[1]], b[line[2]], b[line[3]]
        if a ~= 0 and a == c and c == d then return a end
    end
    for i = 1, 9 do
        if b[i] == 0 then return 0 end -- ongoing
    end
    return 3 -- draw
end

local function TTTFindThreatCell(b, playerMark)
    for _, line in ipairs(TTT_WIN_LINES) do
        local count, emptyIdx = 0, nil
        for _, idx in ipairs(line) do
            if b[idx] == playerMark then count = count + 1
            elseif b[idx] == 0 then emptyIdx = idx end
        end
        if count == 2 and emptyIdx then return emptyIdx end
    end
    return nil
end

local function TTTGetEmptyCells(b)
    local out = {}
    for i = 1, 9 do if b[i] == 0 then out[#out + 1] = i end end
    return out
end

local function TTTMinimax(b, isMax)
    local res = TTTCheckWinner(b)
    if res == 2 then return 10 end
    if res == 1 then return -10 end
    if res == 3 then return 0 end

    if isMax then
        local best = -100
        for i = 1, 9 do
            if b[i] == 0 then
                b[i] = 2
                best = math.max(best, TTTMinimax(b, false))
                b[i] = 0
            end
        end
        return best
    else
        local best = 100
        for i = 1, 9 do
            if b[i] == 0 then
                b[i] = 1
                best = math.min(best, TTTMinimax(b, true))
                b[i] = 0
            end
        end
        return best
    end
end

local function TTTPickAIMove(b, diff, hardBlocksUsed)
    local empty = TTTGetEmptyCells(b)
    if #empty == 0 then return nil, hardBlocksUsed end

    diff = string.lower(diff or "easy")

    -- 1. EASY (Default): Officer is not very intelligent — places randomly in weak spots!
    if diff == "easy" then
        -- Actively avoids blocking most of the time so beating him is super easy!
        local threat = TTTFindThreatCell(b, 1)
        if threat and #empty > 1 and math.random() < 0.85 then
            local nonThreat = {}
            for _, idx in ipairs(empty) do
                if idx ~= threat then nonThreat[#nonThreat + 1] = idx end
            end
            if #nonThreat > 0 then
                return nonThreat[math.random(1, #nonThreat)], hardBlocksUsed
            end
        end
        return empty[math.random(1, #empty)], hardBlocksUsed
    end

    -- 2. MEDIUM: Less of everything — casually blocks ~45% or takes wins ~50%
    if diff == "medium" then
        local winCell = TTTFindThreatCell(b, 2)
        if winCell and math.random() < 0.50 then return winCell, hardBlocksUsed end
        local blkCell = TTTFindThreatCell(b, 1)
        if blkCell and math.random() < 0.45 then return blkCell, hardBlocksUsed end
        return empty[math.random(1, #empty)], hardBlocksUsed
    end

    -- 3. HARD: Blocks you 2 times, then tries to block weirdly ("a block back") leaving an open space!
    if diff == "hard" then
        local winCell = TTTFindThreatCell(b, 2)
        if winCell and math.random() < 0.70 then return winCell, hardBlocksUsed end

        local blkCell = TTTFindThreatCell(b, 1)
        if blkCell then
            if hardBlocksUsed < 2 then
                return blkCell, hardBlocksUsed + 1
            else
                -- Tries to block weirdly — places "one block back" / adjacent, leaving you a winning gap!
                local adjacent = {}
                for _, idx in ipairs(empty) do
                    if idx ~= blkCell and math.abs(idx - blkCell) <= 3 then
                        adjacent[#adjacent + 1] = idx
                    end
                end
                if #adjacent > 0 then
                    return adjacent[math.random(1, #adjacent)], hardBlocksUsed + 1
                end
                return empty[math.random(1, #empty)], hardBlocksUsed + 1
            end
        end
        if b[5] == 0 and math.random() < 0.65 then return 5, hardBlocksUsed end
        return empty[math.random(1, #empty)], hardBlocksUsed
    end

    -- 4. IMPOSSIBLE: Full unbeatable Minimax AI!
    local bestScore, bestMove = -999, empty[1]
    for _, idx in ipairs(empty) do
        b[idx] = 2
        local score = TTTMinimax(b, false)
        b[idx] = 0
        if score > bestScore then
            bestScore = score
            bestMove = idx
        end
    end
    return bestMove, hardBlocksUsed
end

local function OpenTicTacToeGame()
    local cv = GetConVar("mcpd_ttt_difficulty")
    local diff = cv and cv:GetString() or "easy"

    local frame = vgui.Create("DFrame")
    frame:SetSize(340, 420)
    frame:Center()
    frame:SetTitle("MCPD Prison — Tic-Tac-Toe (" .. string.upper(diff) .. ")")
    frame:MakePopup()
    frame:SetDeleteOnClose(true)

    local board = {0,0,0, 0,0,0, 0,0,0} -- 1 = Player (X), 2 = Officer (O)
    local gameOver = false
    local hardBlocksUsed = 0
    local cells = {}

    local statusLbl = vgui.Create("DLabel", frame)
    statusLbl:SetPos(16, 32)
    statusLbl:SetSize(308, 28)
    statusLbl:SetFont("DermaDefaultBold")
    statusLbl:SetContentAlignment(5)
    statusLbl:SetText("Beat the MCPD Officer to walk free! (You are X)")

    local function RefreshBoard()
        for i = 1, 9 do
            local v = board[i]
            cells[i]:SetText(v == 1 and "X" or (v == 2 and "O" or ""))
            cells[i]:SetTextColor(v == 1 and Color(80, 220, 120) or Color(255, 95, 95))
        end
    end

    local function ResetBoard()
        board = {0,0,0, 0,0,0, 0,0,0}
        gameOver = false
        hardBlocksUsed = 0
        statusLbl:SetText("Your turn! (You are X — Difficulty: " .. string.upper(diff) .. ")")
        RefreshBoard()
    end

    local gridSize = 90
    local startX, startY = 30, 68
    for i = 1, 9 do
        local row = math.floor((i - 1) / 3)
        local col = (i - 1) % 3
        local btn = vgui.Create("DButton", frame)
        btn:SetPos(startX + col * (gridSize + 6), startY + row * (gridSize + 6))
        btn:SetSize(gridSize, gridSize)
        btn:SetFont("DermaLarge")
        btn:SetText("")
        btn.Paint = function(self, w, h)
            local bg = self:IsHovered() and Color(46, 54, 68) or Color(32, 38, 48)
            draw.RoundedBox(6, 0, 0, w, h, bg)
            surface.SetDrawColor(85, 110, 145)
            surface.DrawOutlinedRect(0, 0, w, h, 1)
        end
        btn.DoClick = function()
            if gameOver or board[i] ~= 0 then return end
            board[i] = 1
            RefreshBoard()

            local res = TTTCheckWinner(board)
            if res == 1 then
                gameOver = true
                statusLbl:SetText("YOU WIN! The officer unlocks your cell!")
                net.Start("MCPD_PrisonAction")
                    net.WriteString("ttt_win")
                net.SendToServer()
                timer.Simple(0.9, function()
                    if IsValid(frame) then frame:Close() end
                end)
                return
            elseif res == 3 then
                gameOver = true
                statusLbl:SetText("DRAW! Click Play Again to try again.")
                return
            end

            -- Officer's turn
            local aiMove
            aiMove, hardBlocksUsed = TTTPickAIMove(board, diff, hardBlocksUsed)
            if aiMove then
                board[aiMove] = 2
                RefreshBoard()
            end

            res = TTTCheckWinner(board)
            if res == 2 then
                gameOver = true
                statusLbl:SetText("OFFICER WINS! Click Play Again.")
                net.Start("MCPD_PrisonAction")
                    net.WriteString("ttt_lose")
                net.SendToServer()
            elseif res == 3 then
                gameOver = true
                statusLbl:SetText("DRAW! Click Play Again.")
            end
        end
        cells[i] = btn
    end

    local retryBtn = vgui.Create("DButton", frame)
    retryBtn:SetPos(30, 368)
    retryBtn:SetSize(280, 36)
    retryBtn:SetFont("DermaDefaultBold")
    retryBtn:SetText("Play Again")
    retryBtn.DoClick = ResetBoard
end

--- Prison Guard: "What was my crimes?" Rap Sheet Window
local function OpenPrisonCrimesWindow(crimeList, onBack)
    local frame = vgui.Create("DFrame")
    frame:SetSize(460, 390)
    frame:Center()
    frame:SetTitle("MCPD Prison Guard — Your Crimes")
    frame:MakePopup()
    frame:SetDeleteOnClose(true)

    local hdr = vgui.Create("DLabel", frame)
    hdr:SetPos(18, 32)
    hdr:SetSize(424, 34)
    hdr:SetWrap(true)
    hdr:SetFont("DermaDefaultBold")
    hdr:SetText("Guard: \"Here's your full rap sheet, citizen. Every single charge on file:\"")

    local scroll = vgui.Create("DScrollPanel", frame)
    scroll:SetPos(18, 72)
    scroll:SetSize(424, 244)
    scroll.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, Color(16, 20, 28, 240))
        surface.SetDrawColor(70, 120, 200, 180)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
    end

    local totalCharges = 0
    local listToShow = (istable(crimeList) and #crimeList > 0) and crimeList or { { name = "Being Wanted", count = 1 } }
    for idx, entry in ipairs(listToShow) do
        local cnt = math.max(1, math.floor(tonumber(entry.count) or 1))
        totalCharges = totalCharges + cnt
        local row = scroll:Add("DPanel")
        row:Dock(TOP)
        row:SetTall(32)
        row:DockMargin(8, idx == 1 and 8 or 4, 8, 0)
        local isMurder = string.find(string.lower(entry.name or ""), "murder", 1, true) ~= nil
        row.Paint = function(self, w, h)
            draw.RoundedBox(4, 0, 0, w, h, isMurder and Color(68, 22, 24, 225) or Color(26, 34, 48, 225))
            draw.SimpleText((entry.name or "Crime") .. " " .. cnt .. "x", "DermaDefaultBold", 12, h * 0.5, isMurder and Color(255, 130, 130) or Color(235, 242, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
    end

    local footer = vgui.Create("DLabel", frame)
    footer:SetPos(18, 320)
    footer:SetSize(424, 20)
    footer:SetFont("DermaDefaultBold")
    footer:SetTextColor(Color(255, 220, 95))
    footer:SetText("Total Recorded Charges: " .. totalCharges .. "x")

    local closeBtn = vgui.Create("DButton", frame)
    closeBtn:SetPos(18, 344)
    closeBtn:SetSize(424, 34)
    closeBtn:SetFont("DermaDefaultBold")
    closeBtn:SetText("Close")
    closeBtn:SetTextColor(Color(255, 255, 255))
    closeBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(86, 92, 102) or Color(60, 66, 76))
    end
    closeBtn.DoClick = function()
        frame:Close()
        if isfunction(onBack) then onBack() end
    end
end

--- Prison Guard Interaction Menu (Press E on the Guard outside your bars!)
net.Receive("MCPD_OpenGuardMenu", function()
    local cash    = net.ReadDouble()
    local bankBal = net.ReadDouble()
    local rem     = net.ReadFloat()
    local cCount  = net.ReadUInt(8)
    local crimeList = {}
    for i = 1, cCount do
        crimeList[i] = {
            name  = net.ReadString(),
            count = net.ReadUInt(16),
        }
    end
    local fmtM    = TBMG_FormatMoney or function(n) return "$" .. string.Comma(math.floor(tonumber(n) or 0)) end

    local hrs  = math.floor(math.max(0, rem) / 3600)
    local mins = math.floor((math.max(0, rem) % 3600) / 60)
    local secs = math.floor(math.max(0, rem) % 60)
    local timeStr = (hrs > 0) and string.format("%02d:%02d:%02d", hrs, mins, secs) or string.format("%02d:%02d", mins, secs)

    local frame = vgui.Create("DFrame")
    frame:SetSize(470, 380)
    frame:Center()
    frame:SetTitle("MCPD Prison Guard")
    frame:MakePopup()
    frame:SetDeleteOnClose(true)

    local lbl = vgui.Create("DLabel", frame)
    lbl:SetPos(18, 34)
    lbl:SetSize(434, 52)
    lbl:SetWrap(true)
    lbl:SetFont("DermaDefaultBold")
    lbl:SetText("Guard: \"What do you want, citizen?\"\nPrison Time Left: " .. timeStr .. "\nCash: " .. fmtM(cash) .. "   |   TBMG-Transfer Bank: " .. fmtM(bankBal))

    local bribeCashBtn = vgui.Create("DButton", frame)
    bribeCashBtn:SetPos(18, 96)
    bribeCashBtn:SetSize(212, 48)
    bribeCashBtn:SetFont("DermaDefaultBold")
    bribeCashBtn:SetText("Bribe ($5,000) — CASH")
    bribeCashBtn:SetTextColor(Color(255, 255, 255))
    bribeCashBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(48, 158, 78) or Color(34, 125, 60))
    end
    bribeCashBtn.DoClick = function()
        net.Start("MCPD_PrisonAction") net.WriteString("bribe") net.WriteString("cash") net.SendToServer()
        frame:Close()
    end

    local bribeBankBtn = vgui.Create("DButton", frame)
    bribeBankBtn:SetPos(240, 96)
    bribeBankBtn:SetSize(212, 48)
    bribeBankBtn:SetFont("DermaDefaultBold")
    bribeBankBtn:SetText("Bribe ($5,000) — TBMG-TRANSFER")
    bribeBankBtn:SetTextColor(Color(255, 255, 255))
    bribeBankBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(50, 142, 224) or Color(34, 108, 182))
    end
    bribeBankBtn.DoClick = function()
        net.Start("MCPD_PrisonAction") net.WriteString("bribe") net.WriteString("tbmg_transfer") net.SendToServer()
        frame:Close()
    end

    local function AddChoice(y, text, col, hoverCol, fn)
        local b = vgui.Create("DButton", frame)
        b:SetPos(18, y)
        b:SetSize(434, 44)
        b:SetFont("DermaDefaultBold")
        b:SetText(text)
        b:SetTextColor(Color(255, 255, 255))
        b.Paint = function(self, w, h)
            draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and hoverCol or col)
        end
        b.DoClick = fn
    end

    AddChoice(154, "What was my crimes?",                           Color(158, 48, 52),  Color(198, 66, 70),  function()
        frame:Close()
        OpenPrisonCrimesWindow(crimeList)
    end)

    AddChoice(208, "Request Prison Food — Spawn Meal In Cell",    Color(158, 108, 34), Color(192, 134, 46), function()
        net.Start("MCPD_PrisonAction") net.WriteString("food") net.WriteString("cash") net.SendToServer()
        frame:Close()
    end)

    AddChoice(262, "Play Tic-Tac-Toe — Win To Skip Sentence!",    Color(42, 96, 168),  Color(60, 124, 210), function()
        frame:Close()
        OpenTicTacToeGame()
    end)

    AddChoice(316, "Never Mind",                                   Color(64, 68, 76),   Color(86, 92, 102), function()
        frame:Close()
    end)
end)

-- ============================================================================
-- CRISP VECTOR STAR DRAWING + ANTI-SPAM OVERWATCH PA + 3D STARS + HUD + PRISON HUD
-- ============================================================================

surface.CreateFont("MCPD_WantedTitleFont", { font = "Roboto", size = 17, weight = 900, antialias = true })
surface.CreateFont("MCPD_WantedSubFont",   { font = "Roboto", size = 14, weight = 700, antialias = true })
surface.CreateFont("MCPD_SixStarBigFont",  { font = "Roboto", size = 24, weight = 900, antialias = true })

local LocalWanted = { stars = 0, flashing = false }
local SixStarBannerUntil = 0
local PullOverClient = { active = false, endTime = 0 }
local SwatStandoffClient = { active = false, isLowStar = false }
local ActiveSwatFrame = nil
local FalseReportUntil = 0
local FalseReportClaim = "Being a public nuisance in their neighborhood!"
local FalseReportTitle = "FALSE POLICE REPORT FILED AGAINST YOU!"
local NextAllowedOverwatchPA = 0
local LastCaptionText = ""
local LastCaptionTime = 0

net.Receive("MCPD_SwatStandoffState", function()
    SwatStandoffClient.active    = net.ReadBool()
    SwatStandoffClient.isLowStar = net.ReadBool()
    if SwatStandoffClient.active then
        surface.PlaySound("buttons/button17.wav")
    end
end)

--- MCPD SWAT Surrender Popup (4*-5* Last Chance & 1*-2* Arrests!)
--- YES = Surrender (Recommended by owner!) | NO = Instant 6* (4*-5*) & Open Fire | [X] = INSTANT 8* CODE OMEGA!
net.Receive("MCPD_SwatSurrenderPrompt", function()
    local shouldOpen   = net.ReadBool()
    local totalSecs    = net.ReadUInt(32)
    local crimeSummary = net.ReadString()
    local curStars     = net.ReadUInt(4)
    local isLowStar    = net.ReadBool()

    if IsValid(ActiveSwatFrame) then
        ActiveSwatFrame._ServerClosing = true
        ActiveSwatFrame:Close()
        ActiveSwatFrame = nil
    end

    if not shouldOpen then return end

    local lp = LocalPlayer()
    if (not IsValid(lp)) or lp:GetNWInt("MCPD_WantedStars", 0) < 1 or GetGlobalBool("MCPD_ApexTruceActive", false) then
        return
    end

    local hrs  = math.floor(totalSecs / 3600)
    local mins = math.floor((totalSecs % 3600) / 60)
    local sentStr
    if hrs > 0 and mins > 0 then
        sentStr = hrs .. (hrs == 1 and " Hour " or " Hours ") .. mins .. " Min"
    elseif hrs > 0 then
        sentStr = hrs .. (hrs == 1 and " Hour" or " Hours")
    else
        sentStr = math.max(1, mins) .. " Minutes"
    end

    local didPick = false
    local frame = vgui.Create("DFrame")
    frame:SetSize(510, 315)
    frame:Center()
    frame:SetTitle("MCPD SWAT — LAST CHANCE TO SURRENDER  |  Closing [X] = 8 STARS!")
    frame:MakePopup()
    frame:SetDeleteOnClose(true)
    ActiveSwatFrame = frame

    frame.OnClose = function(self)
        if ActiveSwatFrame == self then ActiveSwatFrame = nil end
        if not didPick and not self._ServerClosing then
            net.Start("MCPD_SwatSurrenderChoice")
                net.WriteString("refuse_close_x")
            net.SendToServer()
        end
    end

    local header = vgui.Create("DLabel", frame)
    header:SetPos(18, 32)
    header:SetSize(474, 24)
    header:SetFont("MCPD_WantedTitleFont")
    header:SetTextColor(Color(110, 190, 255))
    header:SetText("MCPD SWAT: \"Hold it right there! Do not move!\"")

    local body = vgui.Create("DLabel", frame)
    body:SetPos(18, 60)
    body:SetSize(474, 128)
    body:SetWrap(true)
    body:SetFont("DermaDefaultBold")
    local noPenalty = isLowStar and "they will open fire immediately." or "they will open fire (INSTANT 6 STARS — Military Intervention!)."
    body:SetText(
        "Do you want to surrender to the MCPD SWAT team? (" .. curStars .. "★ Wanted)\n" ..
        "This will be your last chance to surrender. If you say No, " .. noPenalty .. "\n" ..
        "Recommended by the owner: Just surrender.\n\n" ..
        "Accumulated Charges: " .. (crimeSummary ~= "" and crimeSummary or sentStr) .. "\n" ..
        "WARNING: Hitting the [X] button = INSTANT 8-STAR CODE OMEGA!"
    )

    local yesBtn = vgui.Create("DButton", frame)
    yesBtn:SetPos(20, 198)
    yesBtn:SetSize(470, 48)
    yesBtn:SetFont("DermaDefaultBold")
    yesBtn:SetText("YES — SURRENDER TO MCPD SWAT (" .. sentStr .. " in Prison — Recommended)")
    yesBtn:SetTextColor(Color(255, 255, 255))
    yesBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(46, 168, 86) or Color(32, 134, 66))
    end
    yesBtn.DoClick = function()
        didPick = true
        net.Start("MCPD_SwatSurrenderChoice")
            net.WriteString("surrender")
        net.SendToServer()
        frame:Close()
    end

    local noBtn = vgui.Create("DButton", frame)
    noBtn:SetPos(20, 254)
    noBtn:SetSize(470, 44)
    noBtn:SetFont("DermaDefaultBold")
    noBtn:SetText(isLowStar and "NO — REFUSE & FIGHT (SWAT Opens Fire!)" or "NO — REFUSE & FIGHT (INSTANT 6 STARS — OPEN FIRE!)")
    noBtn:SetTextColor(Color(255, 255, 255))
    noBtn.Paint = function(self, w, h)
        draw.RoundedBox(6, 0, 0, w, h, self:IsHovered() and Color(215, 58, 52) or Color(176, 42, 38))
    end
    noBtn.DoClick = function()
        didPick = true
        net.Start("MCPD_SwatSurrenderChoice")
            net.WriteString("refuse_no")
        net.SendToServer()
        frame:Close()
    end
end)

local ActiveGTask = { active = false, label = "", progress = 0, goal = 1, reward = 0 }

net.Receive("TBMG_GTaskUpdate", function()
    ActiveGTask.active   = net.ReadBool()
    ActiveGTask.label    = net.ReadString()
    ActiveGTask.progress = net.ReadInt(32)
    ActiveGTask.goal     = math.max(1, net.ReadInt(32))
    ActiveGTask.reward   = net.ReadInt(32)
end)

hook.Add("HUDPaint", "TBMG_TheG_TaskTrackerHUD", function()
    if not ActiveGTask.active then return end
    local x, y, w, h = 22, 22, 330, 62
    draw.RoundedBox(6, x, y, w, h, Color(14, 20, 28, 220))
    surface.SetDrawColor(110, 195, 235, 220)
    surface.DrawOutlinedRect(x, y, w, h, 1)
    draw.SimpleText("THE G-MAN — MISSION  (+$" .. string.Comma(ActiveGTask.reward) .. ")", "MCPD_WantedSubFont", x + 12, y + 14, Color(140, 215, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(ActiveGTask.label .. "  [" .. ActiveGTask.progress .. " / " .. ActiveGTask.goal .. "]", "DermaDefaultBold", x + 12, y + 36, Color(240, 245, 250), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    local frac = math.Clamp(ActiveGTask.progress / ActiveGTask.goal, 0, 1)
    draw.RoundedBox(3, x + 12, y + 50, w - 24, 6, Color(34, 42, 54, 220))
    draw.RoundedBox(3, x + 12, y + 50, (w - 24) * frac, 6, Color(95, 215, 195, 240))
end)

net.Receive("TBMG_GlitchChat", function()
    local msg = net.ReadString()
    if not msg or msg == "" then return end
    chat.AddText(Color(235, 24, 24), msg)
    surface.PlaySound("buttons/button11.wav")
end)

net.Receive("MCPD_SixStarAlert", function()
    -- Military Intervention banner removed for clean GTA-style HUD!
    SixStarBannerUntil = 0
end)

net.Receive("MCPD_PullOverState", function()
    PullOverClient.active  = net.ReadBool()
    PullOverClient.endTime = net.ReadFloat()
    if PullOverClient.active then
        surface.PlaySound("buttons/button17.wav")
    end
end)

net.Receive("MCPD_FalseReportAlert", function()
    FalseReportUntil = net.ReadFloat()
    local claim = net.ReadString()
    local title = net.ReadString()
    FalseReportClaim = (claim and claim ~= "") and claim or "Being a public nuisance in their neighborhood!"
    FalseReportTitle = (title and title ~= "") and title or "FALSE POLICE REPORT FILED AGAINST YOU!"
    surface.PlaySound("buttons/button10.wav")
end)

net.Receive("MCPD_WantedUpdate", function()
    local stars    = net.ReadUInt(4)
    local flashing = net.ReadBool()
    local sndPath  = net.ReadString()
    local caption  = net.ReadString()

    LocalWanted.stars    = stars
    LocalWanted.flashing = flashing

    local now = CurTime()
    local isCW = GetGlobalBool("MCPD_CivilWarActive", false)
    if sndPath and sndPath ~= "" then
        local isOverwatch = string.find(string.lower(sndPath), "overwatch", 1, true) ~= nil
        if isOverwatch then
            if isCW and sndPath ~= "npc/overwatch/cityvoice/f_protectionresponse_5_spkr.wav" then
                caption = ""
            elseif now >= NextAllowedOverwatchPA then
                NextAllowedOverwatchPA = now + 15.0
                surface.PlaySound(sndPath)
            else
                caption = ""
            end
        else
            surface.PlaySound(sndPath)
        end
    end

    if caption and caption ~= "" then
        if caption ~= LastCaptionText or (now - LastCaptionTime) >= 15.0 then
            LastCaptionText = caption
            LastCaptionTime = now
            -- Audio/Overwatch voice lines go strictly to Closed Captions ONLY (never Chat!)
            local showDialogue = (not BARNACLE_GIANT) or (not BARNACLE_GIANT.ShowDialogueCaptions) or BARNACLE_GIANT.ShowDialogueCaptions()
            if showDialogue and gui and gui.AddCaption then
                local colorTag = (stars >= 5) and "255,95,95" or "120,210,255"
                gui.AddCaption("<norepeat:15><clr:" .. colorTag .. ">" .. caption, 6.0, false)
            end
        end
    end
end)

local function DrawStar(cx, cy, outerR, innerR, col)
    local pts = {}
    for i = 0, 9 do
        local ang = math.rad(-90 + i * 36)
        local r = (i % 2 == 0) and outerR or innerR
        pts[i + 1] = { x = cx + math.cos(ang) * r, y = cy + math.sin(ang) * r }
    end
    draw.NoTexture()
    surface.SetDrawColor(col)
    local center = { x = cx, y = cy }
    for i = 1, 10 do
        surface.DrawPoly({ center, pts[i], pts[(i % 10) + 1] })
    end
end

local function DrawFloatingStarsOverEntity(ent, stars, isFlashing, now, eyeAng)
    local pos
    if ent:IsPlayer() or ent:IsNPC() then
        pos = ent:EyePos() + Vector(0, 0, 20)
    else
        local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
        local topH = math.max(36, (maxs.z - mins.z) + 18)
        pos = ent:GetPos() + Vector(0, 0, topH)
    end
    local ang = Angle(0, eyeAng.y - 90, 90)
    local flashOn = (math.sin(now * 10.5) >= 0)

    cam.Start3D2D(pos, ang, 0.14)
        local spacing = 34
        local startX = -((stars - 1) * spacing) * 0.5
        for i = 1, stars do
            local sx = startX + (i - 1) * spacing
            local col = isFlashing and (flashOn and Color(255, 210, 40) or Color(255, 65, 65, 110))
                or (stars >= 5 and (flashOn and Color(255, 65, 65) or Color(255, 215, 45)) or Color(255, 210, 40))
            DrawStar(sx, 0, 14, 6, col)
        end
    cam.End3D2D()
end

-- who is wanted, looked up a few times a second (walking every entity each frame was a lag source)
local wantedList, nextWantedScan = {}, 0
local function WantedEntities(now)
    if now >= nextWantedScan then
        nextWantedScan = now + 0.25
        wantedList = {}
        for _, ent in ipairs(ents.GetAll()) do
            if IsValid(ent) and not ent:IsPlayer() and ent:GetNWInt("MCPD_WantedStars", 0) > 0 then
                wantedList[#wantedList + 1] = ent
            end
        end
    end
    return wantedList
end

hook.Add("PostDrawTranslucentRenderables", "MCPD_FloatingHeadStars", function(bDepth, bSkybox)
    if bSkybox then return end

    local lp = LocalPlayer()
    if not IsValid(lp) then return end
    if not HasAnyLivingMCPD() and not lp:GetNWBool("MCPD_PlayerOnDuty", false) then return end
    local now = CurTime()
    local eyeAng = EyeAngles()
    local lpThirdPerson = lp:ShouldDrawLocalPlayer()

    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            local stars = ply:GetNWInt("MCPD_WantedStars", 0)
            if stars > 0 and (ply ~= lp or lpThirdPerson) then
                DrawFloatingStarsOverEntity(ply, stars, ply:GetNWBool("MCPD_WantedFlashing", false), now, eyeAng)
            end
        end
    end

    for _, ent in ipairs(WantedEntities(now)) do
        if IsValid(ent) and not ent:IsDormant() then
            local stars = ent:GetNWInt("MCPD_WantedStars", 0)
            if stars > 0 then
                DrawFloatingStarsOverEntity(ent, stars, ent:GetNWBool("MCPD_WantedFlashing", false), now, eyeAng)
            end
        end
    end
end)

hook.Add("HUDPaint", "MCPD_WantedAndPrisonHUD", function()
    local sw = ScrW()
    local now = CurTime()

    -- 1. Prison Sentence Countdown HUD while inside MCPD Prison Cell
    if PrisonClientState.inPrison then
        local rem = math.max(0, (PrisonClientState.releaseTime or now) - now)
        local hrs = math.floor(rem / 3600)
        local mins = math.floor((rem % 3600) / 60)
        local secs = math.floor(rem % 60)
        local timeStr = (hrs > 0) and string.format("%02d:%02d:%02d", hrs, mins, secs) or string.format("%02d:%02d", mins, secs)

        local boxW, boxH = 380, 56
        local boxX = (sw - boxW) * 0.5
        local boxY = 24

        draw.RoundedBox(8, boxX, boxY, boxW, boxH, Color(14, 18, 26, 228))
        surface.SetDrawColor(80, 150, 240, 220)
        surface.DrawOutlinedRect(boxX, boxY, boxW, boxH, 2)

        draw.SimpleText("PRISON TIME: " .. timeStr, "MCPD_WantedTitleFont", boxX + boxW * 0.5, boxY + 19, Color(255, 220, 75), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText("Press [E] on the Guard outside your bars", "MCPD_WantedSubFont", boxX + boxW * 0.5, boxY + 40, Color(145, 225, 165), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        return
    end

    -- 2A. 15-Second Speeding Traffic Stop Pull-Over Countdown Banner!
    if PullOverClient.active then
        local rem = math.max(0, (PullOverClient.endTime or 0) - now)
        if rem <= 0.05 then
            PullOverClient.active = false
        else
            local flashRed = (math.floor(now * 7.5) % 2 == 0)
            local bW, bH = 620, 96
            local bX = (sw - bW) * 0.5
            local bY = 30
            draw.RoundedBox(8, bX, bY, bW, bH, Color(14, 16, 24, 238))
            local bCol = flashRed and Color(255, 45, 45, 255) or Color(45, 130, 255, 255)
            surface.SetDrawColor(bCol)
            surface.DrawOutlinedRect(bX, bY, bW, bH, 3)

            draw.SimpleText(string.format("MCPD TRAFFIC STOP — PULL OVER!  %.1fs", rem), "MCPD_SixStarBigFont", bX + bW * 0.5, bY + 24, flashRed and Color(255, 90, 90) or Color(110, 185, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText("Come to a complete stop within 15 seconds or you will be considered a wanted suspect (INSTANT 6 STARS)!", "MCPD_WantedSubFont", bX + bW * 0.5, bY + 54, Color(245, 246, 252), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

            -- Shrinking countdown bar
            local frac = math.Clamp(rem / (CONFIG.PullOverSeconds or 15.0), 0, 1)
            draw.RoundedBox(4, bX + 20, bY + 72, bW - 40, 14, Color(35, 40, 52, 220))
            draw.RoundedBox(4, bX + 20, bY + 72, (bW - 40) * frac, 14, bCol)
        end
    end

    -- 2B. False Police Report Alert Banner (while 1* active — race to press [E] on nearest officer!)
    if now < FalseReportUntil and (LocalWanted.stars or 0) == 1 then
        local rem = math.max(0, FalseReportUntil - now)
        local bW, bH = 650, 82
        local bX = (sw - bW) * 0.5
        local bY = PullOverClient.active and 136 or 30
        draw.RoundedBox(8, bX, bY, bW, bH, Color(20, 16, 14, 232))
        surface.SetDrawColor(255, 175, 45, 245)
        surface.DrawOutlinedRect(bX, bY, bW, bH, 2)

        draw.SimpleText(string.format("%s  (%.0fs)", FalseReportTitle or "POLICE REPORT FILED AGAINST YOU!", rem), "MCPD_WantedTitleFont", bX + bW * 0.5, bY + 20, Color(255, 200, 65), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText("Report: \"" .. (FalseReportClaim or "Being a public nuisance!") .. "\"", "MCPD_WantedSubFont", bX + bW * 0.5, bY + 42, Color(255, 115, 105), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText("Run to the nearest MCPD officer quickly and press [E] to pay off your wanted level BEFORE 2 Stars!", "MCPD_WantedSubFont", bX + bW * 0.5, bY + 62, Color(165, 230, 175), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    -- 3. Clean Compact GTA 5 / GTA 6 Style Top-Right Wanted Stars
    --    • Solid bright stars  = Active pursuit (police have sight of you)
    --    • Flashing stars      = Escaping (police lost sight — stay hidden!)
    --    • Slow-pulsing hollow amber stars = GTA 6 "After Search" (stars lost, police still patrolling & looking for you!)
    local lp              = LocalPlayer()
    if IsValid(lp) and lp:GetNWBool("MCPD_PlayerOnDuty", false) then
        local bW, bH = 166, 36
        local bX = sw - bW - 18
        local bY = 18
        local recBlink = (math.floor(now * 2.0) % 2 == 0)

        draw.RoundedBox(5, bX, bY, bW, bH, Color(10, 12, 16, 185))
        surface.SetDrawColor(255, 255, 255, 36)
        surface.DrawOutlinedRect(bX, bY, bW, bH, 1)

        -- Subtle blinking red bodycam REC dot next to MCPD
        local dotCol = recBlink and Color(235, 42, 42, 245) or Color(120, 24, 24, 150)
        draw.RoundedBox(4, bX + 10, bY + 9, 7, 7, dotCol)

        draw.SimpleText("MCPD", "MCPD_WantedTitleFont", bX + 23, bY + 12, Color(245, 248, 255, 240), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText("BODY CAM IS NOW LIVE", "MCPD_WantedSubFont", bX + 10, bY + 26, Color(210, 218, 230, 220), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        return
    end

    local stars           = LocalWanted.stars or 0
    local afterUntil      = IsValid(lp) and lp:GetNWFloat("MCPD_AfterSearchUntil", 0) or 0
    local inAfterSearch   = (stars <= 0) and (afterUntil > now)
    local afterStars      = IsValid(lp) and lp:GetNWInt("MCPD_AfterSearchStars", 0) or 0

    local isCivilWarHud   = GetGlobalBool("MCPD_CivilWarActive", false)
    if stars <= 0 and not inAfterSearch then return end
    if not isCivilWarHud and not HasAnyLivingMCPD() then
        LocalWanted.stars = 0
        LocalWanted.flashing = false
        return
    end

    local cvMax           = GetConVar("mcpd_max_wanted_stars")
    local maxDisplayStars = isCivilWarHud and 4 or math.Clamp(cvMax and cvMax:GetInt() or 8, 1, 8)
    local starSpacing     = 24
    local startX          = sw - 26 - ((maxDisplayStars - 1) * starSpacing)
    local starY           = 30
    local isFlashing      = LocalWanted.flashing == true
    local escapeBlink     = (math.sin(now * 9.5) >= 0)
    local searchPulse     = 0.35 + 0.65 * (math.sin(now * 3.2) * 0.5 + 0.5)

    for i = 1, maxDisplayStars do
        local sx = startX + (i - 1) * starSpacing
        DrawStar(sx + 1.5, starY + 1.5, 11.2, 4.8, Color(0, 0, 0, 175))

        if inAfterSearch then
            -- GTA 6 Post-Escape "After Search": sleek slowly pulsing hollow amber-gold stars
            if i <= afterStars then
                local a = math.floor(195 * searchPulse)
                DrawStar(sx, starY, 10.4, 4.5, Color(240, 185, 60, a))
                DrawStar(sx, starY, 6.4, 2.7, Color(20, 22, 28, 215))
            else
                DrawStar(sx, starY, 10.2, 4.4, Color(25, 28, 34, 110))
            end
        else
            local col
            if i <= stars then
                if isFlashing then
                    -- GTA Escaping Flash: unmistakably blinks bright white <-> dim grey!
                    col = escapeBlink and Color(255, 255, 255, 252) or Color(70, 76, 88, 130)
                elseif stars >= 6 then
                    -- Active 6-8★ Pursuit: intense solid crimson-gold (stays solid until you start escaping!)
                    col = Color(255, 82, 72, 252)
                else
                    -- Active 1-5★ Pursuit: crisp solid GTA white stars!
                    col = Color(255, 255, 255, 252)
                end
            else
                col = Color(25, 28, 34, 145)
            end
            DrawStar(sx, starY, 10.2, 4.4, col)
        end
    end
end)

-- ============================================================================
-- EMERGENCY TRUCE BANNER (NON-HYDRA APEX THREATS FROM ANY MOD OR STOCK HL2!)
-- (Hydra Plant Barnacle already displays the Truce subtitle on its Boss Bar!)
-- ============================================================================

hook.Add("HUDPaint", "MCPD_GlobalApexTruceBanner", function()
    if not GetGlobalBool("MCPD_ApexTruceActive", false) then return end
    if GetGlobalBool("MCPD_ApexIsHydra", false) then return end

    local threatName = GetGlobalString("MCPD_ApexThreatName", "Massive Threat")
    local sw = ScrW()
    local w = 520
    local h = 48
    local x = math.floor((sw - w) * 0.5)
    local y = 26

    draw.RoundedBox(8, x, y, w, h, Color(20, 14, 14, 224))
    local pulse = (math.floor(CurTime() * 3.5) % 2 == 0)
    surface.SetDrawColor(pulse and Color(255, 195, 65, 235) or Color(255, 95, 65, 235))
    surface.DrawOutlinedRect(x, y, w, h, 2)

    draw.SimpleText("EMERGENCY TRUCE — ALL CRIMES REVOKED", "MCPD_WantedTitleFont", x + w * 0.5, y + 15, Color(255, 215, 90), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText("ALL FACTIONS UNITED AGAINST: " .. string.upper(threatName), "MCPD_WantedSubFont", x + w * 0.5, y + 34, Color(245, 245, 250), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

-- ============================================================================
-- CIVIL WAR ("JUDGMENT WAIVER") TOP-OF-SCREEN HUD BANNER
-- ============================================================================

hook.Add("HUDPaint", "MCPD_CivilWarJudgmentBanner", function()
    if not GetGlobalBool("MCPD_CivilWarActive", false) then return end

    local sw    = ScrW()
    local now   = CurTime()
    local pulse = 0.5 + 0.5 * math.sin(now * 6.5)
    local w     = math.min(sw - 40, 680)
    local h     = 76
    local x     = math.floor((sw - w) * 0.5)
    local y     = 14

    local isPerm    = GetGlobalBool("MCPD_CivilWarPermanent", false)
    local wantedCnt = GetGlobalInt("MCPD_CivilWarWantedCount", 0)
    local policeCnt = GetGlobalInt("MCPD_ActiveCount", 0)

    draw.RoundedBox(8, x, y, w, h, isPerm and Color(34, 4, 22, 240) or Color(28, 6, 8, 236))
    surface.SetDrawColor(255, math.floor(42 + 45 * pulse), isPerm and math.floor(115 + 50 * pulse) or math.floor(38 + 30 * pulse), 250)
    surface.DrawOutlinedRect(x, y, w, h, 3)

    -- Inner pulsing crimson stripe
    draw.RoundedBox(4, x + 6, y + 6, w - 12, 28, isPerm and Color(148, 12, 68, math.floor(165 + 75 * pulse)) or Color(165, 16, 20, math.floor(155 + 75 * pulse)))
    draw.SimpleText(isPerm and "PERMANENT CIVIL WAR — WILL NEVER END" or "CIVIL WAR HAS NOW STARTED", "MCPD_SixStarBigFont", x + w * 0.5, y + 20, isPerm and Color(255, 205, 240) or Color(255, 242, 165), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(isPerm and "PERMANENT MODE — STOP MANUALLY AT MCPD TERMINAL" or "JUDGMENT WAIVER IS NOW IN EFFECT", "MCPD_WantedTitleFont", x + w * 0.5, y + 46, Color(255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(
        string.format("%s  •  4★ LOCKED  •  SHOOT ON SIGHT  •  WANTED: %d  |  MCPD UNITS: %d", isPerm and "PERMANENT" or "TEMPORARY", wantedCnt, policeCnt),
        "MCPD_WantedSubFont",
        x + w * 0.5,
        y + 64,
        Color(255, 195, 185),
        TEXT_ALIGN_CENTER,
        TEXT_ALIGN_CENTER
    )
end)
