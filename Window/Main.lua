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

local W, H, TAB = 1000, 560, 30
M.TABS = {}
function M:AddTab(def) M.TABS[#M.TABS + 1] = def end

local F, host
local buttons, panels = {}, {}
local current

local function shown(def) return not def.available or def.available() end
local function charDB()
    VoidMapCharDB = type(VoidMapCharDB) == "table" and VoidMapCharDB or {}
    return VoidMapCharDB
end

local function select(key)
    local def
    for _, d in ipairs(M.TABS) do if d.key == key and shown(d) then def = d end end
    def = def or M.TABS[1]
    current = def.key
    charDB().winTab = current
    for k, p in pairs(panels) do if k ~= current then p:Hide() end end
    if not panels[current] then
        panels[current] = def.build(host)
        panels[current]:Hide()   -- built under a shown window it never got OnShow (VoidBars, Codex 12-20): show it fresh
    end
    panels[current]:Show()
    F.title:SetText("|cff00c7ffVoidMap|r  " .. K.GREY .. def.label .. "|r")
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

-- the close button: a 24 px box centred in the 31 px title bar, the cross drawn from two lines (as VoidBars)
function M:CloseX(parent, onClick)
    local x = K.Button(parent, "", 24, onClick)
    x:SetHeight(24)
    x:SetPoint("TOPRIGHT", -4, -4)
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

local function build()
    F = CreateFrame("Frame", "VoidMapWindow", UIParent)
    F:SetSize(W, H)
    F:SetPoint("CENTER", 0, 30)
    F:SetFrameStrata("HIGH")
    F:SetToplevel(true)
    F:SetClampedToScreen(true)
    F:SetClampRectInsets(0, TAB + 2, 0, 0)   -- the tabs stay on screen too
    F:EnableMouse(true)
    K.Box(F, K.BG, K.EDGE)
    tinsert(UISpecialFrames, "VoidMapWindow")   -- Esc closes it

    local icon = F:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16); icon:SetPoint("TOPLEFT", 10, -8)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01"); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    F.title = K.Text(F, "GameFontNormal"); F.title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    M:CloseX(F, function() F:Hide() end)
    local line = F:CreateTexture(nil, "ARTWORK"); line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetVertexColor(K.EDGE[1], K.EDGE[2], K.EDGE[3], 1); line:SetHeight(1)
    line:SetPoint("TOPLEFT", 1, -31); line:SetPoint("TOPRIGHT", -1, -31)

    host = CreateFrame("Frame", nil, F)
    host:SetPoint("TOPLEFT", 1, -32); host:SetPoint("BOTTOMRIGHT", -1, 1)

    for _, def in ipairs(M.TABS) do
        local b = CreateFrame("Button", nil, F)
        b:SetSize(TAB, TAB)
        b.key, b.def = def.key, def
        K.Box(b, K.BG, K.EDGE)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 3, -3); b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
        b.icon:SetTexture(def.icon); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.bar = b:CreateTexture(nil, "OVERLAY"); b.bar:SetTexture("Interface\\Buttons\\WHITE8X8")
        b.bar:SetVertexColor(K.A[1], K.A[2], K.A[3], 1); b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT"); b.bar:SetWidth(2)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.12)
        function b:SetOn(on)
            self.bar:SetShown(on)
            self.icon:SetDesaturated(not on); self.icon:SetAlpha(on and 1 or 0.75)
        end
        b:SetScript("OnClick", function(s) select(s.key) end)
        b:SetScript("OnEnter", function(s)
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:SetText(def.label); GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        buttons[#buttons + 1] = b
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
    if F and F:IsShown() and (not key or key == current) then F:Hide() else M:OpenWindow(key) end
end

function M:WindowShown() return F and F:IsShown() or false end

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
