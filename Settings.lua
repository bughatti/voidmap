----------------------------------------------------------------------
-- Settings.lua — VoidMap's settings window.
--
-- Opened from the Settings button on the map's title bar, the Void hub icon by
-- the minimap, or /vmap. Same look as the other Void addons: dark panel,
-- cyan title bar, x or Esc to close, drag the title bar to move. Every
-- change shows on the map at once.
----------------------------------------------------------------------
-- Borders are one screen pixel (tools/cmd/pixelfix, 2026-11-09). WoW snaps each border
-- piece to the pixel grid, and a thin line on a fractional position can snap to 0 px: a side
-- of a box vanishes. VoidPX() asks for one real pixel, and the hook below (installed once, by
-- the first Void addon loaded) turns snapping off on the edges of flat WHITE8X8 borders, like
-- Blizzard's NineSliceUtil.DisableSharpening, so a 1 px line always covers a pixel. It also
-- moves the border 1/8 px up-left: a side sitting exactly on a pixel's middle (a box centred
-- in an odd-width window) covered no pixel and vanished (2026-11-12).
local function VoidPX()
    local s = UIParent and UIParent:GetEffectiveScale()
    if s and s > 0 and PixelUtil and PixelUtil.GetPixelToUIUnitFactor then return PixelUtil.GetPixelToUIUnitFactor() / s end
    return 1
end
if not _G.__VoidBorderHook2 and hooksecurefunc and NineSliceUtil and NineSliceUtil.ApplyLayout then
    _G.__VoidBorderHook2 = true
    local EDGES = { "TopEdge", "BottomEdge", "LeftEdge", "RightEdge",
                    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner" }
    hooksecurefunc(NineSliceUtil, "ApplyLayout", function(c)
        local i = type(c) == "table" and c.backdropInfo
        local e = i and i.edgeFile
        if type(e) ~= "string" or not e:lower():find("white8x8", 1, true) or (tonumber(i.edgeSize) or 0) > 3 then return end
        for _, k in ipairs(EDGES) do
            local t = c[k]
            if t and t.SetSnapToPixelGrid then
                t:SetSnapToPixelGrid(false)
                t:SetTexelSnappingBias(0)
            end
        end
        -- the corners hold the box's own points; the edges and the background hang off them
        local sc = c.GetEffectiveScale and c:GetEffectiveScale()
        if not (sc and sc > 0 and PixelUtil and PixelUtil.GetPixelToUIUnitFactor) then return end
        local d = PixelUtil.GetPixelToUIUnitFactor() / sc / 8
        for n = 5, 8 do
            local t = c[EDGES[n]]
            if t and t.GetNumPoints and t:GetNumPoints() == 1 then
                local p, rel, rp, x, y = t:GetPoint(1)
                if rel == c then
                    t:ClearAllPoints()
                    t:SetPoint(p, c, rp, (x or 0) - d, (y or 0) + d)
                end
            end
        end
    end)
end
local _, ns = ...
local M = ns.M
local S = {}
ns.Settings = S

-- The settings window became the VoidMap window (Window\Main.lua, 2026-12-21: "build the one window with tabs"): /vmap,
-- the map's title-bar Settings button and the Void hub launcher open it (World map tab: these same settings). What stays
-- here: the hooks the window's World map tab and the Void hub read.
local function applyMap()
    if ns.Frame then ns.Frame:Layout() end
end
local function cfg() return M:Config() end

function S:Refresh()
    if M.RefreshWindow then M:RefreshWindow() end
end

function S:Toggle()
    if M.ToggleWindow then M:ToggleWindow("map") end
end

----------------------------------------------------------------------
-- The Void hub launcher
----------------------------------------------------------------------
VoidHubLaunchers = VoidHubLaunchers or {}
VoidHubLaunchers.VoidMap = {
    icon = "Interface\\Icons\\INV_Misc_Map_01",
    -- the Void panel lists the parts that run as lines under VoidMap, each opening its tab of the VoidMap window, and
    -- hides the old Quests / GPS entries they replace (the user, 12-26: tidy it like VoidBars). The dungeon guide keeps
    -- its own Dungeons entry: its switches (marking board, fight results, boss card) live there.
    parts = function()
        local run, out = M.partRunning or {}, {}
        local function add(key, label, addon)
            if key == "map" or run[key] then
                out[#out + 1] = { label = label, addon = addon,
                    onClick = function() if M.OpenWindow then M:OpenWindow(key) end end }
            end
        end
        add("map", "World map")
        add("quest", "Quest guide", "VoidQuest")
        add("gps", "GPS", "VoidGPS")
        -- retail: the boss sheets (was VoidCheatSheet, 12-31)
        if rawget(_G, "VoidCheatSheet_Toggle") and not ns.oldSheets then
            out[#out + 1] = { label = "Cheat sheets", addon = "VoidCheatSheet", onClick = function() VoidCheatSheet_Toggle() end }
        end
        return out
    end,
    onClick = function() if M.ToggleWindow then M:ToggleWindow() end end,
}

-- Read-only hooks (2026-11-24): the World map settings (the window's tab, and the hub's page on older hubs) read and
-- write the same config (M:Config) and call the same map functions.
M.Hub = {
    Config = cfg, Apply = applyMap,
    ToggleQuests = function() if ns.Frame then ns.Frame:ToggleQuests() end end,
    ResetGeo = function() if ns.Frame then ns.Frame:ResetGeo() end end,
}
