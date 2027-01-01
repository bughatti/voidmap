----------------------------------------------------------------------
-- VoidMap window: World map. The map window's settings (what the old settings box held: window, look, trails), plus
-- buttons to open the map and put it back at its default spot. Every change shows on the map at once.
----------------------------------------------------------------------
local _, ns = ...
local M = ns.M
local K = ns.Kit

local function build(host)
    local H = M.Hub
    local function c() return H.Config() end
    local function pick(k) return function() return c()[k] end, function(v) c()[k] = v; H.Apply() end end
    local scaleG, scaleS = pick("scale")
    local alphaG, alphaS = pick("mapAlpha")
    local page = K.SettingsPage(host, {
        { title = "Window", items = {
            { "check", "Move the map by dragging its title bar", function() return c().movable end, function(on) c().movable = on; H.Apply() end,
              "Drag the title bar to put the map anywhere; drag the corner at the bottom right to size it." },
            { "check", "Quest list beside the map", function() return c().questPanel end, function() H.ToggleQuests() end,
              "Your quests, the ones on the map you're looking at first. Also the Quests button on the map." },
        } },
        { title = "Look", items = {
            { "choice", "Scale", { { 0.8, "80%" }, { 0.9, "90%" }, { 1.0, "100%" }, { 1.15, "115%" }, { 1.3, "130%" } }, scaleG, scaleS },
            { "choice", "Map opacity", { { 0.5, "50%" }, { 0.7, "70%" }, { 0.85, "85%" }, { 1.0, "100%" } }, alphaG, alphaS },
            { "check", "Fade the map while you move (Blizzard's setting)", function() return GetCVarBool("mapFade") end,
              function(on) SetCVar("mapFade", on and "1" or "0") end,
              "Blizzard's own fade: the map turns see-through while you walk and comes back when you stop or point at it." },
            { "check", "Coordinates at the bottom (you and the cursor)", function() return c().coords end, function(on) c().coords = on; H.Apply() end },
        } },
        { title = "Trails (for the GPS)", items = {
            { "check", "Record where I walk", function() return c().trails end, function(on) c().trails = on; H.Apply() end,
              "Saves the paths you walk and ride (not flying, taxis, boats or instances), for every character. The GPS routes along them, around mountains and cliffs. Stays on this computer." },
            { "note", "Settings are per character." },
        } },
    }, 420)
    local open = K.Button(page, "Open the map", 130, function() M:OpenMap() end)
    open:SetPoint("BOTTOMLEFT", 16, 14)
    local reset = K.Button(page, "Default spot and size", 170, function() H.ResetGeo() end)
    reset:SetPoint("LEFT", open, "RIGHT", 8, 0)
    reset:SetScript("OnEnter", function(s)
        K.Recolor(s, nil, { K.A[1], K.A[2], K.A[3], 1 })
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:AddLine("Default spot and size")
        GameTooltip:AddLine("Puts the map back in the middle of the screen at its starting size.", 0.8, 0.8, 0.8, true); GameTooltip:Show()
    end)
    reset:SetScript("OnLeave", function(s) K.Recolor(s, nil, { K.A[1], K.A[2], K.A[3], 0.55 }); GameTooltip:Hide() end)
    return page
end

M.BuildMapSettings = build   -- the Settings home's World map section (PartTabs.lua, 2027-01-01)
M:AddTab({ key = "map", label = "Map settings", icon = "Interface\\Icons\\INV_Misc_Map02", build = build, hub = true, rail = false,
    available = function() return M.Hub ~= nil end })
