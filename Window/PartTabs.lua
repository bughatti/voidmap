----------------------------------------------------------------------
-- VoidMap window: the part tabs (Quests, GPS, Dungeons), one per part that runs this session.
--
-- Each tab is a row of sub-tabs over one content area. On WoW Forever the sub-tabs are the Void hub's own pages for
-- that part (VoidHubWin.Pages: VoidQuest = Quest Book / Zone quests / Route / Legacy / Settings, VoidGPS = Find /
-- Settings, VoidDungeon = Dungeons). The hub lends each page's ONE panel to whichever window shows it (VoidHub
-- Window.lua, Shared), so the window and the hub never build two copies that drift. Where the hub doesn't run (retail),
-- a part tab shows a short front door of its own instead. A few buttons on the right of the sub-tab row open the part's
-- own window or box (the quest guide box, the GPS search box, the dungeon map).
----------------------------------------------------------------------
local _, ns = ...
local M = ns.M
local K = ns.Kit
local FOREVER = (select(4, GetBuildInfo()) or 0) < 100000
local ROW = 30

local function running(key) return M.partRunning and M.partRunning[key] and true or false end

-- the hub's sections for a page, or nil (no hub, page not registered, or not available now)
local function hubSections(page)
    local hub = _G.VoidHubWin
    local def = hub and hub.Pages and hub.Pages[page]
    if not def or (def.available and not def.available()) then return nil end
    local list = type(def.sections) == "function" and def.sections() or def.sections
    local out = {}
    for _, s in ipairs(list or {}) do
        if s.build and (not s.available or s.available()) then out[#out + 1] = s end
    end
    return #out > 0 and out or nil
end

----------------------------------------------------------------------
-- a tab with sub-tabs: tabKey (saved choice), subs() -> { {key, label, build, hidden}... }, actions = { {label | icon, w, fn}... }
-- A hidden sub has no tab of its own but opens by key (a gear, a chip on Now). One visible sub and no actions = no tab
-- row at all (the page gets the whole height: cleaner, 12-28).
----------------------------------------------------------------------
local function SubTabs(host, tabKey, subs, actions)
    local P = CreateFrame("Frame", nil, host)
    P:SetAllPoints()
    local content = CreateFrame("Frame", nil, P)
    content:SetPoint("TOPLEFT", 0, -(ROW + 10)); content:SetPoint("BOTTOMRIGHT")
    local line = P:CreateTexture(nil, "ARTWORK"); line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetVertexColor(K.EDGE[1], K.EDGE[2], K.EDGE[3], 0.6); line:SetHeight(1)
    line:SetPoint("TOPLEFT", 8, -(ROW + 8)); line:SetPoint("TOPRIGHT", -8, -(ROW + 8))
    P.tabs, P.panels = {}, {}

    -- the buttons on the right (built once)
    local right = -10
    for i = #(actions or {}), 1, -1 do
        local a = actions[i]
        local b = K.Button(P, a.label or "", a.w or 120, function() a.fn(P) end)
        b:SetHeight(24)
        if a.icon then
            local t = b:CreateTexture(nil, "OVERLAY"); t:SetSize(16, 16); t:SetPoint("CENTER"); t:SetTexture(a.icon)
        end
        b.tipText = a.tip
        b:SetPoint("TOPRIGHT", right, -6)
        right = right - (a.w or 120) - 6
        if a.tip then
            b:HookScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_BOTTOM"); GameTooltip:AddLine(a.tip, 1, 1, 1, true); GameTooltip:Show() end)
            b:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end
    end

    local function charDB()
        VoidMapCharDB = type(VoidMapCharDB) == "table" and VoidMapCharDB or {}
        VoidMapCharDB.winSub = type(VoidMapCharDB.winSub) == "table" and VoidMapCharDB.winSub or {}
        return VoidMapCharDB.winSub
    end

    local list = {}
    local function pick(key)
        local s
        for _, x in ipairs(list) do if x.key == key then s = x end end
        s = s or list[1]
        if not s then return end
        charDB()[tabKey] = s.key
        for k, p in pairs(P.panels) do if k ~= s.key then p:Hide() end end
        local p = P.panels[s.key]
        if not p then
            p = s.build(content)
            p:Hide()   -- built hidden, then shown: its OnShow draws it on the very first open
            P.panels[s.key] = p
        end
        p:Show()
        for _, t in ipairs(P.tabs) do if t:IsShown() then t:Set(t.label, nil, t.key == s.key) end end
    end

    P.pick = function(key) pick(key) end
    P:SetScript("OnShow", function()
        list = subs() or {}
        local x, n = 8, 0
        for _, s in ipairs(list) do
            if not s.hidden then
                n = n + 1
                local t = P.tabs[n]
                if not t then
                    t = K.Tab(P, ROW - 4)
                    t:SetScript("OnClick", function(self) pick(self.key) end)
                    P.tabs[n] = t
                end
                t.key, t.label = s.key, s.label
                t:ClearAllPoints(); t:SetPoint("TOPLEFT", x, -6)
                t:Set(s.label, nil, false)
                t:Show()
                x = x + t:GetWidth() + 4
            end
        end
        for i = n + 1, #P.tabs do P.tabs[i]:Hide() end
        -- one page and nothing beside it: no tab row
        local bare = n <= 1 and #(actions or {}) == 0
        if n == 1 and bare then P.tabs[1]:Hide() end
        line:SetShown(not bare)
        content:ClearAllPoints()
        content:SetPoint("TOPLEFT", 0, bare and 0 or -(ROW + 10)); content:SetPoint("BOTTOMRIGHT")
        pick(charDB()[tabKey])
    end)
    return P
end

-- a front door: a heading, a line of text and a column of buttons (for a part with no hub page here)
local function FrontDoor(host, title, text, buttons, extra)
    local P = CreateFrame("Frame", nil, host)
    P:SetAllPoints()
    local hd = K.Text(P, "GameFontNormal", "|cff8fd6ff" .. title .. "|r"); hd:SetPoint("TOPLEFT", 16, -14)
    local t = K.Text(P, "GameFontHighlightSmall", text)
    t:SetPoint("TOPLEFT", 16, -36); t:SetPoint("RIGHT", -16, 0); t:SetJustifyH("LEFT")
    local y = -76
    for _, b in ipairs(buttons) do
        local btn = K.Button(P, b.label, 220, function() b.fn() end)
        btn:SetHeight(26)
        btn:SetPoint("TOPLEFT", 16, y)
        if b.tip then
            local d = K.Text(P, "GameFontDisableSmall", b.tip)
            d:SetPoint("LEFT", btn, "RIGHT", 12, 0); d:SetPoint("RIGHT", P, "RIGHT", -16, 0); d:SetJustifyH("LEFT")
        end
        y = y - 34
    end
    if extra then extra(P, y - 10) end
    return P
end

----------------------------------------------------------------------
-- Quests
----------------------------------------------------------------------
local function VQ() return rawget(_G, "VoidQuest") end
local function guideBox()
    local q = VQ()
    if q and q.Guide and q.Guide.ToggleShown then q.Guide:ToggleShown() end
end
local function questSettings()
    local q = VQ()
    local S = q and q.Settings
    if not (S and S.Toggle) then return end
    S:Toggle()
    if S.frame and S.frame:IsShown() then M:HandOff(S.frame) end
end

-- Forever: Quest Book, Zones, Legacy as tabs; Route (what Now does) and Settings (the gear) open by key (12-28)
local QUEST_HIDDEN = { route = true, settings = true }
local QUEST_LABEL = { zone = "Zones" }
local function questSubs()
    local hub = hubSections("VoidQuest")
    if hub then
        local out = {}
        for _, s in ipairs(hub) do
            out[#out + 1] = { key = s.key, label = QUEST_LABEL[s.key] or s.label, build = s.build, hidden = QUEST_HIDDEN[s.key] }
        end
        return out
    end
    return {
        { key = "guide", label = "Quest guide", build = function(h)
            return FrontDoor(h, "Quest guide", "Your next step and your quests in the guide box; where quests start, what they need first and what they're worth.", {
                { label = "Show / hide the guide box", fn = guideBox, tip = "The box with your next step (also /vq)." },
                { label = "Quest settings", fn = questSettings, tip = "Hands-free accept and turn-in, how much the guide shows, the arrow, the panel." },
            })
        end },
    }
end

M:AddTab({ key = "quest", label = "Quests", icon = "Interface\\Icons\\INV_Misc_Book_08",
    available = function() return running("quest") and VQ() ~= nil end,
    build = function(host)
        -- Forever: the gear opens the quest settings in place (the guide box switch is on Now's quick switches).
        -- Retail: its front door keeps the guide box button.
        local actions = FOREVER and hubSections("VoidQuest") and { { icon = "Interface\\Buttons\\UI-OptionsButton", w = 30,
            fn = function() M:OpenSettings("quest") end, tip = "Quest settings (in VoidMap's Settings)" } }
            or { { label = "Guide box", w = 110, fn = guideBox, tip = "Show or hide the guide box with your next step (also /vq)." } }
        return SubTabs(host, "quest", questSubs, actions)
    end })

----------------------------------------------------------------------
-- GPS
----------------------------------------------------------------------
local function G() return rawget(_G, "VoidGPS") end
local function GS() local g = G(); return g and g.SearchModule end
local function searchBox() local S = GS(); if S then M:HideWindow(); S:Open() end end
local function gpsDB() return rawget(_G, "VoidMapGPSDB") end

local function gpsSettings(h)
    return K.SettingsPage(h, {
        { title = "GPS", items = {
            { "check", "Rare alerts", function() local d = gpsDB(); return d and d.rareAlerts ~= false end,
              function(on) local g = G(); if g and g.SetRareAlerts then g:SetRareAlerts(on) end end,
              "A sound and \"<name> is up!\" when any rare shows on a nameplate, your target or your mouseover." },
            { "check", "Search box on screen", function() local S = GS(); return S and S:Docked() end,
              function(on) local S = GS(); if S then S:SetDocked(on) end end,
              "Keep the GPS search box on screen (drag it where you like). Off: it opens when you need it." },
            { "check", "Flight paths on the map", function() local d = gpsDB(); return d and d.flightPins ~= false end,
              function(on) local g = G(); if g and g.SetFlightPins then g:SetFlightPins(on) end end,
              "Every flight master of your faction on the world map: green = you have it, yellow = not yet. Click one to get a route there." },
        } },
    }, 380)
end

local function gpsSubs()
    local hub = hubSections("VoidGPS")
    if hub then   -- its Settings live in VoidMap's Settings home now (01-01): the gear opens them there
        local out = {}
        for _, s in ipairs(hub) do out[#out + 1] = { key = s.key, label = s.label, build = s.build, hidden = s.key == "settings" } end
        return out
    end
    return {
        { key = "search", label = "Search", build = function(h)
            return FrontDoor(h, "GPS", "Type a place, an NPC, a service or a party member: a route there along walked paths, flight paths, boats and zeppelins.", {
                { label = "Open the search box", fn = searchBox, tip = "Also /gps, or its key in Key Bindings." },
            })
        end },
        { key = "settings", label = "Settings", build = gpsSettings, hidden = true },   -- (in the Settings home since 01-01)
    }
end

M:AddTab({ key = "gps", label = "GPS", icon = "Interface\\Icons\\INV_Misc_Spyglass_03",
    available = function() return running("gps") and GS() ~= nil end,
    build = function(host)
        return SubTabs(host, "gps", gpsSubs, { { label = "Search box", w = 110, fn = searchBox, tip = "The GPS search box (also /gps)." },
            { icon = "Interface\\Buttons\\UI-OptionsButton", w = 30, fn = function() M:OpenSettings("gps") end, tip = "GPS settings (in VoidMap's Settings)" } })
    end })

----------------------------------------------------------------------
-- Dungeons
----------------------------------------------------------------------
local function openDungeonMap()
    M:HideWindow()
    local J = rawget(_G, "VoidDungeon")
    if FOREVER and J and J.Open then J:Open() return end
    if ns.RetailGuide then   -- retail: the map in dungeon-guide mode
        if M:OpenMap() then ns.RetailGuide:SetMode(true) end
    end
end

local function dungeonSubs()
    return hubSections("VoidDungeon") or {
        { key = "guide", label = "Dungeon guide", build = function(h)
            local text = FOREVER and "Every dungeon on WoW Forever: its map, bosses, loot, quests, the path and marking the pack."
                or "Retail dungeons from the game's Adventure Guide: bosses with tips for your role, loot for your spec and your Mythic+ runs."
            return FrontDoor(h, "Dungeon guide", text, {
                { label = "Open the dungeon map", fn = openDungeonMap, tip = "The world map in dungeon-guide mode (also its button on the map's toolbar)." },
            })
        end },
    }
end

M:AddTab({ key = "dungeon", label = "Dungeons", icon = "Interface\\Icons\\INV_Misc_Key_10",
    available = function() return running("dungeon") and (rawget(_G, "VoidDungeon") ~= nil or ns.RetailGuide ~= nil) end,
    build = function(host)
        -- Forever: one page (its card has "Open the dungeon map"), so no tab row; retail keeps its front door's button
        local actions = not hubSections("VoidDungeon") and { { label = "Dungeon map", w = 120, fn = openDungeonMap, tip = "The world map in dungeon-guide mode." } } or nil
        return SubTabs(host, "dungeon", dungeonSubs, actions)
    end })

----------------------------------------------------------------------
-- Settings: the one settings home (2027-01-01, the user picked the mockup). One list on the left (Parts, World map,
-- Quest guide, GPS, Dungeon guide, Cheat sheets on retail, Minimap and keys), that part's switches on the right. Each
-- section is the page that already existed (Home's parts, the Map settings tab, the hub's quest and GPS settings), so
-- nothing is drawn twice; a part that doesn't run this session has no section.
----------------------------------------------------------------------
local function hubSection(page, key)
    for _, s in ipairs(hubSections(page) or {}) do if s.key == key then return s end end
end

local function dungeonSettings(h)
    local items = {}
    for _, t in ipairs(rawget(_G, "VoidHubToggles") or {}) do
        if type(t.id) == "string" and t.id:find("^VoidDungeon%.") and t.get and t.set then
            items[#items + 1] = { "check", t.label, t.get, t.set, t.tip }
        end
    end
    if #items == 0 then items[1] = { "note", "The dungeon guide has no switches on this game." } end
    items[#items + 1] = { "note", "Settings are per character." }
    return K.SettingsPage(h, { { title = "Dungeon guide", items = items } }, 420)
end

local function sheetsSettings(h)
    local function db() return rawget(_G, "VoidMapSheetsDB") or {} end
    return K.SettingsPage(h, { { title = "Cheat sheets", items = {
        { "check", "Pop up the boss's sheet on pull", function() return db().autoPopup ~= false end,
          function(on) local f = SlashCmdList and SlashCmdList.VOIDCHEATSHEET; if f then f(on and "popup on" or "popup off") end end,
          "In raids, the Mythic+ pool and delves: the boss's cheat sheet opens when the fight starts." },
        { "note", "/cs opens a sheet by name any time." },
    } } }, 420)
end

local function minimapKeys(h)
    return K.SettingsPage(h, {
        { title = "Minimap", items = {
            { "check", "The Void hub button on the minimap", function() return not _G.VoidHub_ButtonShown or _G.VoidHub_ButtonShown() end,
              function(on) if _G.VoidHub_SetButtonShown then _G.VoidHub_SetButtonShown(on) end end,
              "The round Void button: every Void addon by name. Alt + click on it hides it too." },
        } },
        { title = "Keys and commands", items = {
            { "note", "Keys: Esc > Options > Key Bindings > AddOns > VoidMap (quest guide, GPS, marking).", h = 34 },
            { "note", "/vmap opens this window; /vmap help lists the commands of every part.", h = 34 },
        } },
    }, 420)
end

local function settingsSections()
    local out = { { key = "parts", label = "Parts", build = function(h) return M.BuildParts(h) end } }
    if M.BuildMapSettings and M.Hub then out[#out + 1] = { key = "map", label = "World map", build = function(h) return M.BuildMapSettings(h) end } end
    if running("quest") and VQ() then
        local hs = hubSection("VoidQuest", "settings")
        out[#out + 1] = { key = "quest", label = "Quest guide", build = hs and hs.build or function(h)
            return FrontDoor(h, "Quest guide", "Hands-free accept and turn-in, how much the guide shows, the arrow, the panel.", {
                { label = "Quest settings", fn = questSettings, tip = "Its settings box." },
                { label = "Show / hide the guide box", fn = guideBox, tip = "The box with your next step (also /vq)." },
            })
        end }
    end
    if running("gps") and GS() then
        local hs = hubSection("VoidGPS", "settings")
        out[#out + 1] = { key = "gps", label = "GPS", build = hs and hs.build or gpsSettings }
    end
    if running("dungeon") then out[#out + 1] = { key = "dungeon", label = "Dungeon guide", build = dungeonSettings } end
    if rawget(_G, "VoidCheatSheet_Toggle") and not ns.oldSheets then out[#out + 1] = { key = "sheets", label = "Cheat sheets", build = sheetsSettings } end
    out[#out + 1] = { key = "keys", label = "Minimap and keys", build = minimapKeys }
    return out
end

local NAV_W = 170
local function SettingsHome(host)
    local P = CreateFrame("Frame", nil, host)
    P:SetAllPoints()
    local content = CreateFrame("Frame", nil, P)
    content:SetPoint("TOPLEFT", NAV_W + 12, 0); content:SetPoint("BOTTOMRIGHT")
    local line = P:CreateTexture(nil, "ARTWORK"); line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetVertexColor(K.EDGE[1], K.EDGE[2], K.EDGE[3], 0.6); line:SetWidth(1)
    line:SetPoint("TOPLEFT", NAV_W + 6, -8); line:SetPoint("BOTTOMLEFT", NAV_W + 6, 8)
    local foot = K.Text(P, "GameFontDisableSmall", "Settings are per character.")
    foot:SetPoint("BOTTOMLEFT", 12, 12); foot:SetWidth(NAV_W - 16); foot:SetJustifyH("LEFT")
    P.tabs, P.panels = {}, {}
    local list = {}
    local function pick(key)
        local s
        for _, x in ipairs(list) do if x.key == key then s = x end end
        s = s or list[1]
        if not s then return end
        VoidMapCharDB = type(VoidMapCharDB) == "table" and VoidMapCharDB or {}
        VoidMapCharDB.settingsSection = s.key
        for k, p in pairs(P.panels) do if k ~= s.key then p:Hide() end end
        local p = P.panels[s.key]
        if not p then
            p = s.build(content)
            p:Hide()
            P.panels[s.key] = p
        end
        p:Show()
        for _, t in ipairs(P.tabs) do if t:IsShown() then t:Set(t.label, nil, t.key == s.key); t:SetWidth(NAV_W - 14) end end
    end
    P.pick = pick
    P:SetScript("OnShow", function()
        list = settingsSections()
        for i, s in ipairs(list) do
            local t = P.tabs[i]
            if not t then
                t = K.Tab(P, 30)
                t:SetScript("OnClick", function(self) pick(self.key) end)
                P.tabs[i] = t
            end
            t.key, t.label = s.key, s.label
            t:ClearAllPoints(); t:SetPoint("TOPLEFT", 10, -12 - (i - 1) * 36)
            t:Set(s.label, nil, false); t:SetWidth(NAV_W - 14)   -- (Set sizes a tab to its label: a list keeps one width)
            t:Show()
        end
        for i = #list + 1, #P.tabs do P.tabs[i]:Hide() end
        local want = M.settingsPick or (type(VoidMapCharDB) == "table" and VoidMapCharDB.settingsSection)
        M.settingsPick = nil
        pick(want)
    end)
    M.SettingsPanel = P
    return P
end

-- open the Settings home at one section ("parts", "map", "quest", "gps", "dungeon", "sheets", "keys")
function M:OpenSettings(section)
    M.settingsPick = section
    if M.SettingsPanel and M.SettingsPanel:IsVisible() then M.SettingsPanel.pick(section); M.settingsPick = nil; return end
    M:OpenWindow("settings")
end

M:AddTab({ key = "settings", label = "Settings", icon = "Interface\\Icons\\INV_Misc_Gear_01", build = SettingsHome })
