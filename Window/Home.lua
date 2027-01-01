----------------------------------------------------------------------
-- VoidMap window: Home. Which parts you use (check / uncheck; a change takes a reload), a button that opens each one,
-- and what VoidMap is. Instance-based: the window and VoidHub each build their own copy.
----------------------------------------------------------------------
local _, ns = ...
local M = ns.M
local K = ns.Kit

local function statusText(p, s)
    if p.always then return "|cff73d973on|r " .. K.GREY .. "(always)|r" end
    if s.where == "missing" then return K.GREY .. "not installed|r" end
    if s.where == "old" then return "|cffffd100your old " .. (p.old or "") .. " addon runs it|r" end
    if M:PartChanged(s) then return "|cffffd100" .. (s.wanted and "on after a reload" or "off after a reload") .. "|r" end
    if s.wanted and not s.running then return "|cffffd100on, but didn't load|r " .. K.GREY .. "(see the AddOns list)|r" end
    if not s.running then return K.GREY .. "off|r" end
    return s.where == "own" and "|cff73d973on|r " .. K.GREY .. "(still its own addon)|r" or "|cff73d973on|r"
end

-- what each part's Open button does (nil = nothing to open right now)
local OPEN = {
    map = function() M:OpenMap() end,
    quest = function() M:OpenWindow("quest") end,
    gps = function() M:OpenWindow("gps") end,
    dungeon = function() M:OpenWindow("dungeon") end,
}

local function build(host)
    local P = CreateFrame("Frame", nil, host)
    P:SetAllPoints()
    local x = 16
    local hd = K.Text(P, "GameFontNormal", "|cff8fd6ffParts|r"); hd:SetPoint("TOPLEFT", x, -14)
    local sub = K.Text(P, "GameFontDisableSmall", "Uncheck what you don't want. A part that's off runs nothing, and its settings are kept. A change takes a reload.")
    sub:SetPoint("TOPLEFT", x, -32); sub:SetPoint("RIGHT", -16, 0); sub:SetJustifyH("LEFT")

    P.rows = {}
    for i, p in ipairs(M.PARTS) do
        local r = CreateFrame("Frame", nil, P)
        r:SetHeight(50)
        r:SetPoint("TOPLEFT", x - 4, -54 - (i - 1) * 56); r:SetPoint("RIGHT", -12, 0)
        K.Box(r, K.ROW, K.EDGE)
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(32, 32); r.icon:SetPoint("LEFT", 9, 0)
        r.icon:SetTexture(p.icon); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.check = K.Check(r, "", function(_, on)
            M:SetPartWanted(p, on)
            P:Sync()
        end)
        r.check:SetPoint("LEFT", r.icon, "RIGHT", 12, 7)
        r.name = K.Text(r, "GameFontHighlight", p.label); r.name:SetPoint("LEFT", r.check, "RIGHT", 6, 0)
        r.desc = K.Text(r, "GameFontDisableSmall", p.desc); r.desc:SetPoint("TOPLEFT", r.check, "BOTTOMLEFT", 0, -5)
        r.desc:SetPoint("RIGHT", -330, 0); r.desc:SetJustifyH("LEFT"); r.desc:SetWordWrap(false)
        r.open = K.Button(r, "Open", 80, function() if OPEN[p.key] then OPEN[p.key]() end end)
        r.open:SetPoint("RIGHT", -10, 0)
        r.state = K.Text(r, "GameFontHighlightSmall"); r.state:SetPoint("RIGHT", r.open, "LEFT", -14, 0); r.state:SetJustifyH("RIGHT")
        r.p = p
        P.rows[i] = r
    end

    local bar = CreateFrame("Frame", nil, P)
    bar:SetHeight(30)
    bar:SetPoint("BOTTOMLEFT", x - 4, 36); bar:SetPoint("RIGHT", -12, 0)
    K.Box(bar, K.SEL, { K.A[1], K.A[2], K.A[3], 0.8 })
    bar.text = K.Text(bar, "GameFontHighlight"); bar.text:SetPoint("LEFT", 10, 0)
    bar.btn = K.Button(bar, "Reload now", 110, function() ReloadUI() end); bar.btn:SetPoint("RIGHT", -6, 0)
    P.bar = bar

    local ver = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("VoidMap", "Version") or "?"
    local foot = K.Text(P, "GameFontDisableSmall", "VoidMap " .. tostring(ver) .. "  ·  /vmap opens this window  ·  /vq quest guide  ·  /gps search  ·  /vdungeon dungeon guide")
    foot:SetPoint("BOTTOMLEFT", x, 12); foot:SetPoint("RIGHT", -16, 0); foot:SetJustifyH("LEFT")

    function P:Sync()
        for _, r in ipairs(self.rows) do
            local p, s = r.p, M:PartState(r.p)
            local fixed = p.always or s.where == "missing" or s.where == "old"
            r.check:SetChecked(s.wanted)
            r.check:SetEnabled(not fixed)
            r.check:SetAlpha(fixed and 0.4 or 1)
            r.name:SetTextColor(s.where == "missing" and 0.55 or 1, s.where == "missing" and 0.55 or 1, s.where == "missing" and 0.6 or 1)
            r.state:SetText(statusText(p, s))
            -- Open only for what runs this session (an unchecked part opens nothing until the reload)
            r.open:SetShown(s.running and OPEN[p.key] ~= nil)
        end
        local n = M:PartsPending()
        self.bar:SetShown(n > 0)
        self.bar.text:SetText(n == 1 and "1 change: needs a reload" or (n .. " changes: need a reload"))
    end
    P:SetScript("OnShow", P.Sync)
    return P
end

-- the map itself (second on the rail, after Now): clicking it swaps this window for the game's map at the same spot
-- (Window\Main.lua M:ShowMapTab: one window with the map)
M:AddTab({ key = "mapview", label = "Map", icon = "Interface\\Icons\\INV_Misc_Map_01", switch = function() return M:ShowMapTab() end })
M.BuildParts = build   -- the Settings home's Parts section (PartTabs.lua, 2027-01-01)
M:AddTab({ key = "home", label = "Home", icon = "Interface\\Icons\\INV_Misc_Gear_01", build = build, hub = true, rail = false })
