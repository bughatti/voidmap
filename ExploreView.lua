----------------------------------------------------------------------
-- ExploreView.lua — Explore Azeroth progress beside the map (WoW Forever)
--
-- The user, 2026-11-11: "do both, progress in voidmap and explore on the route". Explore Azeroth
-- (every zone on both continents) is a Legacy point. The title bar's "Explore" button turns the
-- side area into:
--   Explore Azeroth   Kalimdor 12/21 zones · Eastern Kingdoms 8/25 zones
--   <this zone>       9/12 areas; the ones still to find (click: the way there), then the found ones
--   <continent>       every zone with its count (click: open that zone's map)
-- While it's open, the map shows a marker on each area of the zone you're looking at that you
-- haven't discovered. The data: _shared/Explore.lua (the achievements) + ForeverAreas.lua.
----------------------------------------------------------------------
local _, ns = ...
local M = ns.M
local U = ns.UI
if (select(4, GetBuildInfo()) or 0) >= 100000 then return end   -- WoW Forever only

local X = {}
ns.Explore = X
local W, panel, child, scroll, btn
local rows, pins = {}, {}
local ROW_H = 18

local function E() return _G.VoidExplore end

local function goTo(a)
    if not (a and a.map and a.x) then return end
    -- VoidMap's one arrow owner (Way.lua, 12-26)
    ns.Way:Go({ name = a.name, sub = "discover (Explore " .. (a.zone or "") .. ")", map = a.map, x = a.x, y = a.y },
        { owner = "explore", gps = "prefer" })
end

local function row(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, child)
    r:SetHeight(ROW_H)
    r:SetPoint("LEFT", 0, 0); r:SetPoint("RIGHT", 0, 0)
    r.text = ns.Kit.Text(r, "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", 2, 0); r.text:SetPoint("RIGHT", -2, 0)
    r.text:SetJustifyH("LEFT"); r.text:SetWordWrap(false)
    r.right = ns.Kit.Text(r, "GameFontHighlightSmall"); r.right:SetPoint("RIGHT", -4, 0); r.right:SetJustifyH("RIGHT")
    r.dot = r:CreateTexture(nil, "OVERLAY"); r.dot:SetSize(9, 9); r.dot:SetPoint("LEFT", 3, 0)
    r.dot:SetTexture("Interface\\Common\\Indicator-Yellow"); r.dot:Hide()
    local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.07)
    r:SetScript("OnClick", function(s) if s.onClick then s.onClick() end end)
    r:SetScript("OnEnter", function(s)
        if not s.tip then return end
        GameTooltip:SetOwner(s, "ANCHOR_LEFT")
        for k, l in ipairs(s.tip) do GameTooltip:AddLine(l, 1, 1, 1, k > 1) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = r
    return r
end

local function zoneMapShown()
    local m = W and W.GetMapID and W:GetMapID()
    if not m then return nil end
    local info = C_Map.GetMapInfo(m)
    local ZONE = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    if info and info.mapType and info.mapType >= ZONE then return E():ZoneOf(m) end
    return nil
end

----------------------------------------------------------------------
-- Map markers: each undiscovered area of the zone you're looking at
----------------------------------------------------------------------
local function hidePins() for _, p in ipairs(pins) do p:Hide() end end
local function drawPins()
    hidePins()
    if not (X.on and E()) then return end
    local zm = zoneMapShown()
    if not zm or zm ~= (W:GetMapID() and E():ZoneOf(W:GetMapID())) or W:GetMapID() ~= zm then return end
    local canvas = W.GetCanvas and W:GetCanvas()
    if not canvas then return end
    local cw, ch = canvas:GetSize()
    for i, a in ipairs(E():Undiscovered(zm)) do
        local p = pins[i]
        if not p then
            p = CreateFrame("Button", nil, canvas)
            p:SetSize(28, 28)
            p.dot = p:CreateTexture(nil, "OVERLAY")
            p.dot:SetPoint("CENTER"); p.dot:SetSize(14, 14)
            p.dot:SetTexture("Interface\\Common\\Indicator-Yellow")
            p.label = p:CreateFontString(nil, "OVERLAY")
            p.label:SetFont(U.FONT, 12, "OUTLINE"); p.label:SetPoint("TOP", p, "BOTTOM", 0, 2)
            p.label:SetTextColor(1, 0.85, 0.3)
            p:SetScript("OnClick", function(s) goTo(s.area) end)
            p:SetScript("OnEnter", function(s)
                GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
                GameTooltip:AddLine(s.area.name, 1, 0.85, 0.3)
                GameTooltip:AddLine("Not discovered yet (Explore " .. (s.area.zone or "") .. ")", 1, 1, 1)
                GameTooltip:AddLine("Click: the way there", .6, .6, .6)
                GameTooltip:Show()
            end)
            p:SetScript("OnLeave", function() GameTooltip:Hide() end)
            pins[i] = p
        end
        p.area = a
        p:SetFrameLevel(canvas:GetFrameLevel() + 30)
        p:ClearAllPoints()
        p:SetPoint("CENTER", canvas, "TOPLEFT", a.x * cw, -a.y * ch)
        p.label:SetText(a.name)
        p:Show()
    end
end

----------------------------------------------------------------------
-- The side panel (the picked mockup "Map: Explore beside the map", 12-28): Explore Azeroth with a bar per continent,
-- then one card for the zone you're looking at: the areas still to find (a compass word from where you stand, click:
-- the way there), then "Found here" and "Other zones" folded away. Everything in the kit's look.
----------------------------------------------------------------------
local open = { found = false, zones = false }
local zoneCard, bars = nil, {}
local DIRS = { "east", "north-east", "north", "north-west", "west", "south-west", "south", "south-east" }
-- where an area lies from you on the zone map: "south", "far south" (more than 600 yards); nil when you're elsewhere
local function direction(zm, a)
    if not (a.x and a.y) then return nil end
    local ok, pos = pcall(C_Map.GetPlayerMapPosition, zm, "player")
    if not (ok and pos) then return nil end
    local px, py = pos:GetXY()
    if not (px and py) or (px == 0 and py == 0) then return nil end
    local w, h = C_Map.GetMapWorldSize(zm)
    if not (w and h and w > 0) then return nil end
    local dx, dy = (a.x - px) * w, (py - a.y) * h
    local yd = math.sqrt(dx * dx + dy * dy)
    if yd < 60 then return "here" end
    local i = math.floor(((math.atan2(dy, dx) / math.pi * 180 + 22.5) % 360) / 45) + 1
    return (yd > 600 and "far " or "") .. DIRS[i]
end

local function bar(i)
    local b = bars[i]
    if b then return b end
    local K = ns.Kit
    b = CreateFrame("Frame", nil, child)
    b:SetHeight(18)
    b.name = K.Text(b, "GameFontHighlightSmall"); b.name:SetPoint("TOPLEFT", 2, 0)
    b.n = K.Text(b, "GameFontHighlightSmall"); b.n:SetPoint("TOPRIGHT", -2, 0)
    b.track = CreateFrame("Frame", nil, b); b.track:SetPoint("BOTTOMLEFT", 2, 0); b.track:SetPoint("BOTTOMRIGHT", -2, 0); b.track:SetHeight(4)
    K.Box(b.track, K.FIELD, { 0, 0, 0, 0 }, 2)
    b.fill = b.track:CreateTexture(nil, "ARTWORK"); b.fill:SetTexture("Interface\\Buttons\\WHITE8X8")
    b.fill:SetPoint("TOPLEFT"); b.fill:SetPoint("BOTTOMLEFT"); b.fill:SetVertexColor(K.A[1], K.A[2], K.A[3], 0.9)
    bars[i] = b
    return b
end

function X:Render()
    if not (panel and panel:IsShown() and E()) then return end
    local K = ns.Kit
    for _, r in ipairs(rows) do r:Hide(); r.onClick, r.tip = nil, nil end
    for _, b in ipairs(bars) do b:Hide() end
    if zoneCard then zoneCard:Hide() end
    local n, nb, y = 0, 0, 0
    local function line(text, onClick, tip, opts)
        n = n + 1
        local r = row(n)
        opts = opts or {}
        local h = opts.h or ROW_H
        r:SetHeight(h)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", child, "TOPLEFT", opts.indent or 0, -y)
        r:SetPoint("RIGHT", child, "RIGHT", -(opts.indent or 0), 0)
        r.text:SetFontObject("GameFontHighlightSmall"); r.text:SetTextColor(1, 1, 1); r.text:SetWordWrap(false)
        r.text:SetText(text)
        r.right:SetText(opts.right or "")
        r.dot:SetShown(opts.dot and true or false)
        r.text:ClearAllPoints()
        r.text:SetPoint("LEFT", opts.dot and 16 or 2, 0); r.text:SetPoint("RIGHT", r.right, "LEFT", -4, 0)
        r.onClick, r.tip = onClick, tip
        r:Show()
        y = y + h
        return r
    end
    local function gap(px) y = y + px end
    local all = E():Overall()
    if not all then
        line(K.GREY .. "The Explore achievements aren't loaded yet. Open this again in a moment.|r")
        child:SetHeight(y)
        return
    end
    -- Explore Azeroth: a bar per continent
    line(K.ICE .. "EXPLORE AZEROTH|r", nil, { "Explore Azeroth", "Every zone on both continents. Having it on any character gives a Legacy point." },
        { right = all.done and "|cff73d973done|r" or (K.GREY .. "1 Legacy point|r") })
    gap(4)
    for _, c in ipairs(all.conts) do
        nb = nb + 1
        local b = bar(nb)
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y); b:SetPoint("RIGHT", child, "RIGHT", 0, 0)
        b.name:SetText(c.name); b.n:SetText(("|cffe6f6ff%d|r%s/%d zones|r"):format(c.zonesDone, K.GREY, c.total))
        local frac = c.total > 0 and c.zonesDone / c.total or 0
        b.fill:SetWidth(math.max(1, ((child:GetWidth() or 5) - 4) * frac)); b.fill:SetShown(frac > 0)
        b:Show()
        y = y + 24
    end
    -- the zone you're looking at: one card
    local zm = zoneMapShown()
    local z = zm and E():Zone(zm)
    if z then
        gap(10)
        local top = y
        if not zoneCard then
            zoneCard = CreateFrame("Frame", nil, child)
            zoneCard:SetFrameLevel(child:GetFrameLevel())
            K.Box(zoneCard, K.CARD, { K.A[1], K.A[2], K.A[3], 0.6 }, 12, true)
        end
        gap(8)
        local left, found = {}, {}
        for _, a in ipairs(z.areas) do if a.done then found[#found + 1] = a else left[#left + 1] = a end end
        line("|cffe9eef5" .. z.name .. "|r", nil, nil, { indent = 10, h = 20 })
        rows[n].text:SetFontObject("GameFontNormal"); rows[n].text:SetTextColor(0.92, 0.94, 0.96)
        line(z.complete and "|cff73d973Every area found|r" or (K.GREY .. ("%d area%s still to find|r"):format(#left, #left == 1 and "" or "s")), nil, nil, { indent = 10 })
        gap(4)
        for _, a in ipairs(left) do
            local area = { name = a.name, map = a.map, x = a.x, y = a.y, zone = z.name }
            local dir = direction(zm, a)
            line("|cffffd200" .. a.name .. "|r", a.x and function() goTo(area) end or nil,
                { a.name, "Not discovered yet." .. (a.x and " Click: the way there." or " Its place isn't known.") },
                { indent = 10, dot = true, right = dir and (K.GREY .. dir .. "|r") or (a.x and "" or (K.GREY .. "place not known|r")) })
        end
        if #left > 0 then line(K.GREY .. "Click one: the way there|r", nil, nil, { indent = 10 }) end
        gap(2)
        if #found > 0 then
            line(("|cffc2cfddFound here (%d)  |r%s"):format(#found, open.found and K.ARROW_DOWN or K.ARROW_RIGHT),
                function() open.found = not open.found; X:Render() end, nil, { indent = 10 })
            if open.found then
                for _, a in ipairs(found) do line("|cff8394a8" .. a.name .. "|r", nil, nil, { indent = 22 }) end
            end
        end
        gap(8)
        zoneCard:ClearAllPoints()
        zoneCard:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -top); zoneCard:SetPoint("RIGHT", child, "RIGHT", 0, 0)
        zoneCard:SetHeight(y - top)
        zoneCard:Show()
    end
    -- the continent's other zones, folded
    local contName
    local m = W:GetMapID()
    local info = m and C_Map.GetMapInfo(m)
    for _ = 1, 6 do
        if not info then break end
        if info.mapType == (Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2) then contName = info.name; break end
        info = info.parentMapID and C_Map.GetMapInfo(info.parentMapID)
    end
    for _, c in ipairs(all.conts) do
        if c.name == contName then
            gap(8)
            line(("|cffc2cfddOther zones  |r%s"):format(open.zones and K.ARROW_DOWN or K.ARROW_RIGHT),
                function() open.zones = not open.zones; X:Render() end, nil, { indent = 10 })
            if open.zones then
                table.sort(c.zones, function(a, b)
                    if a.done ~= b.done then return not a.done end
                    return a.name < b.name
                end)
                for _, zz in ipairs(c.zones) do
                    local zd = zz.map and E():Zone(zz.map)
                    line((zz.done and "|cff73d973" or "|cffe9eef5") .. zz.name .. "|r",
                        zz.map and function() W:SetMapID(zz.map) end or nil,
                        zz.map and { zz.name, zz.done and "Explored." or "Click: open its map." } or nil,
                        { indent = 22, right = zd and (K.GREY .. ("%d/%d"):format(zd.done, zd.total) .. "|r") or nil })
                end
            end
        end
    end
    gap(10)
    line(K.GREY .. "Gold rings on the map: areas you haven't found yet (only while Explore is open)|r", nil, nil, { h = 28 })
    rows[n].text:SetWordWrap(true)
    child:SetHeight(math.max(1, y))
    drawPins()
end

function X:SetOn(on)
    X.on = on and true or false
    if not panel then return end
    M:SetSideOwner(X.on and panel or nil)
    if btn then btn:SetSelected(X.on) end
    if X.on then X:Render() else hidePins() end
end

M:OnReady(function()
    if not (M.SetSideOwner and M.AddTitleButton) then return end
    W = WorldMapFrame
    panel = CreateFrame("Frame", nil, W)
    panel:SetFrameLevel(W.ScrollContainer:GetFrameLevel() + 40)
    panel:EnableMouse(true)
    U.Card(panel)
    panel:Hide()
    scroll = CreateFrame("ScrollFrame", nil, panel)
    scroll:SetPoint("TOPLEFT", 8, -6); scroll:SetPoint("BOTTOMRIGHT", -6, 6)
    child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    scroll:SetScript("OnSizeChanged", function(_, w)
        local was = child:GetWidth()
        child:SetWidth(w)
        if math.abs((was or 0) - w) > 0.5 and X.on then X:Render() end   -- (the bars follow the width)
    end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(s, d)
        local max = math.max(0, child:GetHeight() - s:GetHeight())
        s:SetVerticalScroll(math.max(0, math.min(max, s:GetVerticalScroll() - d * 3 * ROW_H)))
    end)
    btn = M:AddTitleButton("Explore", { "Explore Azeroth", "Your exploring progress: zones and the areas you haven't discovered, with markers on the map. Explore Azeroth gives a Legacy point." },
        function() if not X.on then X:SetOn(true) end end, 3)   -- (a segment of the title's switch: Quests leaves it)
    -- another view took the side area (VoidDungeon): off
    hooksecurefunc(M, "SetSideOwner", function(_, frame)
        if X.on and frame ~= panel then X.on = false; hidePins(); if btn then btn:SetSelected(false) end end
    end)
    if W.OnMapChanged then hooksecurefunc(W, "OnMapChanged", function() if X.on then X:Render() end end) end
    W:HookScript("OnHide", function() if X.on then X:SetOn(false) end end)
    if E() and E().OnChange then E():OnChange(function() if X.on then X:Render() end end) end
end)
