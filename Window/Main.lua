----------------------------------------------------------------------
-- VoidMap window (the merge, 2026-12-21; the user: "build the one window with tabs"). One window for every part, the
-- same Void look and icon tabs down its right edge as the VoidBars window: Home (the parts), World map (its settings),
-- then Quests, GPS and Dungeons while those parts run. On WoW Forever the part tabs show the Void hub's own pages for
-- that part (Quest Book, Zone quests, Route, Legacy, Settings / Find, Settings / Dungeons) as sub-tabs: the hub lends
-- each page's one panel to whichever window shows it (VoidHub Window.lua, Shared). Without the hub (retail) a part tab
-- shows a short front door instead.
--   M:AddTab{ key, label, icon, build(host) -> panel, available() }   panels are built once, on first show
--   M:OpenWindow(key) / M:ToggleWindow(key) / M:HideWindow() / M:RefreshWindow()
--   M:HandOff(frame)   a window a tab opens takes this window's spot and gets "< VoidMap" in its title bar
-- Sized for the hub's pages (their content area is ~980 x 470).
----------------------------------------------------------------------
local _, ns = ...
local M = ns.M
local K = ns.Kit
-- drawn with the kit only (VoidKit: K.Box = the rounded Void panel, the K.* colours), like every page in it
local TITLE = K.ICE .. "%s|r"

local W, H, TAB = 1000, 560, 30
M.TABS = {}
function M:AddTab(def) M.TABS[#M.TABS + 1] = def end

local F, host
local buttons, panels = {}, {}
local current
-- One window with the map (the user 12-28: "all the stuff ... I access when I hit M ... why would it not just replace
-- it?"). The map stays Blizzard's own frame (its engine: pins, zoom, quest details) and this window holds the pages;
-- both carry the same tabs down their right edge, Map among them, and swap at the same spot, so they act as one.
-- M always means the map ("when I hit M, it should open the map part ... not go to the now part"): with this window
-- open on another tab, the map takes its place; M again closes the map. In a fight nothing swaps (our code moving the
-- map mid-fight is what got its pins blocked before): the tabs wait for the fight to end.
local MAPVIEW = "mapview"
local switching = false
local mapButtons = {}
local function mapFrame() return rawget(_G, "WorldMapFrame") end

-- rail = false: not on the rail (Home and Map settings live in the Settings home since 01-01), still a hub page
local function shown(def) return def.rail ~= false and (not def.available or def.available()) end
local function charDB()
    VoidMapCharDB = type(VoidMapCharDB) == "table" and VoidMapCharDB or {}
    return VoidMapCharDB
end

local function select(key)
    local def
    -- the old Home / Map settings keys open the Settings home at that section (01-01)
    if key == "home" or key == "map" then
        M.settingsPick = key == "map" and "map" or "parts"
        key = "settings"
    end
    for _, d in ipairs(M.TABS) do if d.key == key and shown(d) then def = d end end
    if not def then for _, d in ipairs(M.TABS) do if shown(d) and not d.switch then def = d; break end end end
    def = def or M.TABS[1]
    if def.switch then   -- the Map tab: the map itself takes this window's place
        if not InCombatLockdown() and def.switch() then return end
        local stay
        for _, d in ipairs(M.TABS) do
            if not d.switch and shown(d) and (d.key == current or not stay) then stay = d end
        end
        def = stay
        if not def then return end
    end
    current = def.key
    charDB().winTab = current
    for k, p in pairs(panels) do if k ~= current then p:Hide() end end
    if not panels[current] then
        panels[current] = def.build(host)
        panels[current]:Hide()   -- built under a shown window it never got OnShow (VoidBars, Codex 12-20): show it fresh
    end
    panels[current]:Show()
    -- already on the Settings home (no new OnShow): go to the section asked for now (Sol 01-01)
    if current == "settings" and M.settingsPick and M.SettingsPanel and M.SettingsPanel:IsVisible() then
        M.SettingsPanel.pick(M.settingsPick)
        M.settingsPick = nil
    end
    F.title:SetText(TITLE:format("VoidMap") .. "  " .. K.GREY .. def.label .. "|r")
    for _, b in ipairs(buttons) do b:SetOn(b.key == current) end
end

local function layoutTabs()
    local y = -36
    for _, b in ipairs(buttons) do
        b:ClearAllPoints()
        if shown(b.def) then
            b:SetPoint("TOPLEFT", F, "TOPRIGHT", -1, y)
            b:Show()
            y = y - (TAB + 4)
        else
            b:Hide()
        end
    end
end

-- the close button: a 24 px rounded box in the 31 px title bar, the cross drawn from two lines (as VoidBars)
function M:CloseX(parent, onClick)
    local x = K.Button(parent, "", 24, onClick)
    x:SetHeight(24)
    x:SetPoint("TOPRIGHT", -6, -4)
    for _, angle in ipairs({ math.pi / 4, -math.pi / 4 }) do
        local l = x:CreateTexture(nil, "OVERLAY")
        l:SetTexture("Interface\\Buttons\\WHITE8X8")
        l:SetSize(14, 2)
        l:SetPoint("CENTER")
        l:SetRotation(angle)
        l:SetVertexColor(0.85, 0.85, 0.9)
    end
    return x
end

-- a side tab (the window's and the map's are made the same way)
local function makeTab(parent, def, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(TAB, TAB)
    b.key, b.def = def.key, def
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 4, -4); b.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    b.icon:SetTexture(def.icon); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetPoint("TOPLEFT", 2, -2); hl:SetPoint("BOTTOMRIGHT", -2, 2); hl:SetColorTexture(1, 1, 1, 0.12)
    -- a rounded tab; the open one gets the full icy rim and its glow
    K.Box(b, K.ROW, K.EDGE, 7, true)
    function b:SetOn(on)
        K.Recolor(self, on and K.SEL or K.ROW, on and { K.A[1], K.A[2], K.A[3], 1 } or K.EDGE)
        if self._box and self._box.SetGlow then self._box:SetGlow(K.A, on and 0.45 or 0) end
        self.icon:SetDesaturated(not on); self.icon:SetAlpha(on and 1 or 0.7)
    end
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:SetText(def.label)
        if InCombatLockdown() and (def.switch or parent == mapFrame()) then GameTooltip:AddLine("After the fight", 0.62, 0.72, 0.82) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function build()
    F = CreateFrame("Frame", "VoidMapWindow", UIParent)
    F:SetSize(W, H)
    F:SetPoint("CENTER", 0, 30)
    F:SetFrameStrata("HIGH")
    F:SetToplevel(true)
    F:SetClampedToScreen(true)
    F:SetClampRectInsets(0, TAB + 2, 0, 0)   -- the tabs stay on screen too
    F:EnableMouse(true)
    K.Box(F, K.BG, { K.A[1], K.A[2], K.A[3], 0.85 }, 14, true)   -- the window: rounded, icy rim + glow
    tinsert(UISpecialFrames, "VoidMapWindow")   -- Esc closes it

    local icon = F:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16); icon:SetPoint("TOPLEFT", 10, -8)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01"); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    F.title = K.Text(F, "GameFontNormal"); F.title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    M:CloseX(F, function() F:Hide() end)
    local line = F:CreateTexture(nil, "ARTWORK"); line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetPoint("TOPLEFT", 14, -31); line:SetPoint("TOPRIGHT", -14, -31)
    line:SetVertexColor(K.A[1], K.A[2], K.A[3], 0.25); K.Hairline(line, "h")

    host = CreateFrame("Frame", nil, F)
    host:SetPoint("TOPLEFT", 1, -32); host:SetPoint("BOTTOMRIGHT", -1, 1)

    for _, def in ipairs(M.TABS) do
        buttons[#buttons + 1] = makeTab(F, def, function(s) select(s.key) end)
    end

    if ns.Move then ns.Move(F, { db = function() return VoidMapDB end, key = "window" }) end
    F:SetScript("OnShow", function() layoutTabs(); select(current or charDB().winTab or "home") end)
    F:Hide()
end

function M:OpenWindow(key)
    if not F then build() end
    if key then current = key end
    if F:IsShown() then layoutTabs(); select(current) else F:Show() end
end

function M:HideWindow() if F then F:Hide() end end

function M:RefreshWindow()
    if not (F and F:IsShown() and current) then return end
    if panels[current] then panels[current]:Hide() end   -- Show() on a shown panel fires no OnShow (Codex Sol 12-21)
    select(current)
end

-- key given: open on that tab, or close if it's already the one showing
function M:ToggleWindow(key)
    local k = (key == "home" or key == "map") and "settings" or key   -- (both live in the Settings home since 01-01)
    if F and F:IsShown() and (not key or k == current) then F:Hide() else M:OpenWindow(key) end
end

function M:WindowShown() return F and F:IsShown() or false end

-- the Map tab: the map opens where this window is (its top-left corner), and this window steps aside
function M:ShowMapTab()
    local Wm = mapFrame()
    if not Wm or InCombatLockdown() then return false end
    local c = M.Config and M:Config()
    if c and F and F:IsShown() and not c.big then
        local l, t, es = F:GetLeft(), F:GetTop(), F:GetEffectiveScale()
        if l and t and es then c.geo = type(c.geo) == "table" and c.geo or {}; c.geo.x, c.geo.y = l * es, t * es end
    end
    charDB().winTab = MAPVIEW
    switching = true
    if F then F:Hide() end
    if not Wm:IsShown() then if ShowUIPanel then ShowUIPanel(Wm) else Wm:Show() end end
    switching = false
    return true
end

-- a tab clicked on the map (or M with another tab last): this window opens on the map's spot and size, the map steps aside
function M:OpenFromMap(key)
    local Wm = mapFrame()
    if not Wm or InCombatLockdown() then return end
    if not F then build() end
    local l, t = Wm:GetLeft(), Wm:GetTop()
    local fs = F:GetEffectiveScale()
    if l and t and fs and fs > 0 then
        local k = Wm:GetEffectiveScale() / fs
        F:ClearAllPoints()
        F:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l * k, t * k)
        F:SetSize(math.max(W, (Wm:GetWidth() or 0) * k), math.max(H, (Wm:GetHeight() or 0) * k))
    end
    switching = true
    if HideUIPanel then HideUIPanel(Wm) else Wm:Hide() end
    switching = false
    M:OpenWindow(key)
end

-- the map's own row of tabs (made on its first open), Map lit
local function layoutMapRail()
    local Wm = mapFrame()
    if not Wm then return end
    if not mapButtons[1] then
        for _, def in ipairs(M.TABS) do
            local b = makeTab(Wm, def, function(s)
                if s.key == MAPVIEW or InCombatLockdown() then return end
                M:OpenFromMap(s.key)
            end)
            mapButtons[#mapButtons + 1] = b
        end
    end
    local y = -36
    for _, b in ipairs(mapButtons) do
        b:ClearAllPoints()
        if shown(b.def) then
            b:SetPoint("TOPLEFT", Wm, "TOPRIGHT", -1, y)
            b:SetFrameLevel(Wm:GetFrameLevel() + 40)
            b:SetOn(b.key == MAPVIEW)
            b:Show()
            y = y - (TAB + 4)
        else
            b:Hide()
        end
    end
end

-- VoidMap's own "open the map" (Home, Map settings, the dungeon guide): the game's panel show (it runs through
-- Blizzard's secure panel manager), never ToggleWorldMap from our code, and never in a fight (Codex Astra 12-28).
-- Not the M key, so it isn't bounced back to this window. -> true when the map is up.
function M:OpenMap()
    local Wm = mapFrame()
    if not Wm or InCombatLockdown() then return false end
    if F then F:Hide() end
    if not Wm:IsShown() then if ShowUIPanel then ShowUIPanel(Wm) else Wm:Show() end end
    return true
end

-- M (the game's ToggleWorldMap: the key and the minimap's map button) opens the map as always; this only tidies the
-- window around it. L, a click on a tracked quest and the like don't come here.
local function onToggleMap()
    if switching then return end
    local Wm = mapFrame()
    if not (Wm and F and F:IsShown()) then return end
    if not Wm:IsShown() then   -- M closed the map while the window was open too (Codex Astra 12-28): close both
        F:Hide()
        return
    end
    -- M opened the map while the window shows another tab: the map takes the window's place (its spot, out of combat)
    local c = M.Config and M:Config()
    if c and not c.big and not InCombatLockdown() then
        local l, t, es = F:GetLeft(), F:GetTop(), F:GetEffectiveScale()
        if l and t and es then
            c.geo = type(c.geo) == "table" and c.geo or {}; c.geo.x, c.geo.y = l * es, t * es
            if ns.Frame and ns.Frame.Layout then ns.Frame:Layout() end
        end
    end
    charDB().winTab = MAPVIEW
    F:Hide()
end
if type(ToggleWorldMap) == "function" and hooksecurefunc then hooksecurefunc("ToggleWorldMap", onToggleMap) end
if M.OnReady then
    M:OnReady(function()
        local Wm = mapFrame()
        if Wm then Wm:HookScript("OnShow", layoutMapRail) end
    end)
end

-- A window of its own that a tab opens (the quest settings, ...): it opens right where this window was and gets a
-- "< VoidMap" button in its own title bar, left of its close button, back to the tab you came from. Only when it was
-- opened from here; call it AFTER showing the other window.
local backs = {}
function M:HandOff(frame, right, top)
    if not (frame and F and F:IsShown()) then return end
    local tab = current
    local l, t = F:GetLeft(), F:GetTop()
    if l and t then
        local k = F:GetEffectiveScale() / frame:GetEffectiveScale()
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l * k, t * k)
    end
    F:Hide()
    local b = backs[frame]
    if not b then
        b = K.Button(frame, "< VoidMap", 80)
        b:SetHeight(20)
        b:SetFrameLevel(frame:GetFrameLevel() + 30)
        b:SetScript("OnClick", function(s) s:Hide(); frame:Hide(); M:OpenWindow(s.tab) end)
        frame:HookScript("OnHide", function() b:Hide() end)
        backs[frame] = b
    end
    b.tab = tab
    b:ClearAllPoints()
    b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(right or 34), -(top or 6))
    b:Show()
end

----------------------------------------------------------------------
-- VoidHub (WoW Forever): VoidMap's page shows the window's Home and World map tabs, built by the same functions (the
-- part tabs have hub entries of their own: Quests, GPS, Dungeons). Registered after the hub loads; replaces the older
-- VoidMap page from the hub's Pages\Travel.lua.
----------------------------------------------------------------------
local reg = CreateFrame("Frame")
reg:RegisterEvent("PLAYER_LOGIN")
reg:SetScript("OnEvent", function()
    local hub = _G.VoidHubWin
    if not (hub and hub.RegisterPage) then return end
    local sections = {}
    for _, def in ipairs(M.TABS) do
        if def.hub then sections[#sections + 1] = { key = def.key, label = def.label, build = def.build, available = def.available } end
    end
    hub.RegisterPage("VoidMap", { available = function() return true end, sections = sections })
end)
