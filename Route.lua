----------------------------------------------------------------------
-- Route.lua — this addon's own waypoint router (a private copy: every Void addon
-- that pins places ships this same file in its own namespace; there is no shared
-- library and no shared state). Source of truth: wow-addons/_shared/Route.lua —
-- copy changes into each addon (see _shared/README).
--
-- Blizzard's arrow can't point into another WORLD (instance map: Eastern Kingdoms,
-- Kalimdor, Voidstorm, Harandar ...). Route:Go() pins the target if you're in its
-- world; otherwise it finds a way through PORTALS (breadth-first over worlds), pins
-- the first portal, and moves to the next leg on its own after
-- each zone change. A pin clears itself within `arrive` yards, and a pin someone else
-- set is never touched. (User rule, 2026-11-01.)
--
--   ns.Route:Go({ map = uiMapID, x = 0-1, y = 0-1, name = "...", zone = "...",
--                 fallback = <target used when map can't hold a pin> },
--               { arrive = yards, say = function(msg) end, silent = bool })
--     -> true | false, reason
--   ns.Route:Clear()   -- removes the pin only if it's ours
--   ns.Route:Hop(map, x, y)  -- the portal to pin instead (for addons that place their own pins)
--   opts.owner (VoidMap Way.lua): which part asked; only VoidMap reads it. opts.noGPS: never hand it to VoidGPS
--   ns.Route.WorldOf(mapID, x, y)   -- the world (instance) a map point is in
----------------------------------------------------------------------
if (select(2, ...) or {}).routeOff then return end   -- the carrier says nothing here routes (VoidBags Parts.lua: Professions off)
local _, ns = ...
local Route = {}
ns.Route = Route

local ARRIVE = 20   -- yards

-- Permanent portals between worlds, x, y on 0-100. Silvermoon / Orgrimmar / Stormwind
-- from warcraft.wiki.gg (2026-11-01; full list in _shared/portals-reference.lua);
-- Silvermoon, Voidstorm and Harandar spots are the game's own map markers (area POIs),
-- recorded by VoidDev's scanner in game 2026-11-01 (they confirm the wiki's numbers).
-- Portals inside one world (Stormwind <-> Silvermoon) are skipped automatically.
local PORTALS = {
    { map = 2393, x = 52.17, y = 65.2,  toMap = 85,   faction = "Horde",    name = "Portal Room (Orgrimmar)",   zone = "Silvermoon City" },
    { map = 2393, x = 52.6,  y = 64.6,  toMap = 84,   faction = "Alliance", name = "portal to Stormwind",       zone = "Silvermoon City" },
    { map = 2393, x = 35.29, y = 66.07, toMap = 2405,                       name = "portal to Voidstorm",       zone = "Silvermoon City" },
    { map = 2393, x = 36.74, y = 68.22, toMap = 2413,                       name = "Rootway to Harandar",       zone = "Silvermoon City" },
    { map = 2405, x = 51.62, y = 70.32, toMap = 2393,                       name = "portals to Silvermoon and Harandar", zone = "Voidstorm" },
    { map = 2405, x = 51.62, y = 70.32, toMap = 2413,                       name = "portals to Silvermoon and Harandar", zone = "Voidstorm" },
    { map = 2413, x = 53.34, y = 55.47, toMap = 2395,                       name = "Eversong Rootway",          zone = "Harandar" },
    { map = 2413, x = 52.99, y = 55.74, toMap = 2405,                       name = "portal to Voidstorm",       zone = "Harandar" },
    { map = 85,   x = 56.0,  y = 88.2,  toMap = 2393, faction = "Horde",    name = "portal to Silvermoon City", zone = "Orgrimmar" },
    { map = 84,   x = 48.7,  y = 95.1,  toMap = 2393, faction = "Alliance", name = "portal to Silvermoon City", zone = "Stormwind City" },
    { map = 84,   x = 43.6,  y = 87.2,  toMap = 103,  faction = "Alliance", name = "portal to the Exodar",      zone = "Stormwind City" },
    -- the capitals' portal rooms (12-31): the game lists only "Stormwind Portal Room" / "Portal Room" markers for them,
    -- not the portals inside, so these come from _shared/portals-reference.lua (warcraft.wiki.gg, 11-01). Measured on
    -- retail 12-31: without them no route reached Dornogal.
    { map = 85,   x = 58.6, y = 91.3, toMap = 2339, faction = "Horde",    name = "portal to Dornogal", zone = "Orgrimmar (Pathfinder's Den)" },
    { map = 85,   x = 57.1, y = 87.3, toMap = 2112, faction = "Horde",    name = "portal to Valdrakken", zone = "Orgrimmar (Pathfinder's Den)" },
    { map = 85,   x = 58.3, y = 87.9, toMap = 1670, faction = "Horde",    name = "portal to Oribos", zone = "Orgrimmar (Pathfinder's Den)" },
    { map = 85,   x = 57.5, y = 92.3, toMap = 371, faction = "Horde",    name = "portal to the Jade Forest", zone = "Orgrimmar (Pathfinder's Den)" },
    { map = 85,   x = 56.2, y = 91.7, toMap = 125, faction = "Horde",    name = "portal to Dalaran", zone = "Orgrimmar (Pathfinder's Den)" },
    { map = 85,   x = 57.2, y = 88.3, toMap = 630, faction = "Horde",    name = "portal to Azsuna", zone = "Orgrimmar (Pathfinder's Den)" },
    { map = 85,   x = 57.8, y = 89.9, toMap = 862, faction = "Horde",    name = "portal to Zuldazar", zone = "Orgrimmar (Pathfinder's Den)" },
    { map = 85,   x = 57.4, y = 91.6, toMap = 111, faction = "Horde",    name = "portal to Shattrath", zone = "Orgrimmar (Pathfinder's Den)" },
    { map = 85,   x = 56.4, y = 92.5, toMap = 71, faction = "Horde",    name = "portal to the Caverns of Time", zone = "Orgrimmar (Pathfinder's Den)" },
    { map = 85,   x = 55.2, y = 92.0, toMap = 624, faction = "Horde",    name = "portal to Warspear", zone = "Orgrimmar (Pathfinder's Den)" },
    { map = 84,   x = 49.1, y = 92.0, toMap = 2339, faction = "Alliance", name = "portal to Dornogal", zone = "Stormwind City (Wizard's Sanctum)" },
    { map = 84,   x = 48.8, y = 93.5, toMap = 2112, faction = "Alliance", name = "portal to Valdrakken", zone = "Stormwind City (Wizard's Sanctum)" },
    { map = 84,   x = 47.6, y = 94.9, toMap = 1670, faction = "Alliance", name = "portal to Oribos", zone = "Stormwind City (Wizard's Sanctum)" },
    { map = 84,   x = 45.7, y = 87.2, toMap = 371, faction = "Alliance", name = "portal to the Jade Forest", zone = "Stormwind City (Wizard's Sanctum)" },
    { map = 84,   x = 44.4, y = 89.7, toMap = 125, faction = "Alliance", name = "portal to Dalaran", zone = "Stormwind City (Wizard's Sanctum)" },
    { map = 84,   x = 44.9, y = 85.7, toMap = 111, faction = "Alliance", name = "portal to Shattrath", zone = "Stormwind City (Wizard's Sanctum)" },
    { map = 84,   x = 43.7, y = 85.4, toMap = 71, faction = "Alliance", name = "portal to the Caverns of Time", zone = "Stormwind City (Wizard's Sanctum)" },
    { map = 84,   x = 42.0, y = 91.4, toMap = 630, faction = "Alliance", name = "portal to Azsuna", zone = "Stormwind City (Wizard's Sanctum)" },
    { map = 84,   x = 40.9, y = 92.7, toMap = 1161, faction = "Alliance", name = "portal to Boralus", zone = "Stormwind City (Wizard's Sanctum)" },
    { map = 84,   x = 41.3, y = 90.0, toMap = 622, faction = "Alliance", name = "portal to Stormshield", zone = "Stormwind City (Wizard's Sanctum)" },
}

-- WoW Forever: no portals, the Horde zeppelins (tower spots from VoidGPS's Places.lua, VoidDB).
-- Boats aren't listed: when no way is known, VoidGPS (if installed) routes it, and it learns
-- every boat you ride. Forever audit 2026-11-09: pins to another continent had no way at all.
if (select(4, GetBuildInfo()) or 0) < 100000 then
    PORTALS = {
        { map = 1411, x = 50.82, y = 13.54, toMap = 1420, faction = "Horde", name = "zeppelin to Undercity", zone = "the towers outside Orgrimmar" },
        { map = 1411, x = 50.69, y = 12.89, toMap = 1434, faction = "Horde", name = "zeppelin to Grom'gol", zone = "the towers outside Orgrimmar" },
        { map = 1420, x = 60.74, y = 58.87, toMap = 1411, faction = "Horde", name = "zeppelin to Orgrimmar", zone = "Tirisfal Glades" },
        { map = 1434, x = 31.54, y = 29.36, toMap = 1411, faction = "Horde", name = "zeppelin to Orgrimmar", zone = "Grom'gol, Stranglethorn Vale" },
    }
end

-- The world (instance) a map point is in; x, y on 0-1 (the map's middle when omitted).
-- Some maps (cities, micro-maps) don't convert: then the parent maps are tried.
local function worldOf(mapID, x, y)
    if not (mapID and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local m, px, py = mapID, x or 0.5, y or 0.5
    for _ = 1, 6 do
        local ok, w = pcall(C_Map.GetWorldPosFromMapPos, m, CreateVector2D(px, py))
        if ok and w then return w end
        local info = C_Map.GetMapInfo(m)
        m = info and info.parentMapID
        if not m or m <= 0 then return nil end
        px, py = 0.5, 0.5
    end
end
Route.WorldOf = worldOf

local function playerWorld()
    local m = C_Map.GetBestMapForUnit("player")
    local pos = m and C_Map.GetPlayerMapPosition(m, "player")
    if pos then return worldOf(m, pos:GetXY()) end
    return worldOf(m)
end

-- First portal on the way from world `from` to world `to` (breadth-first). Two ways straight
-- into the target's world (Orgrimmar's zeppelins to Undercity and to Grom'gol): the one landing
-- in the target's own zone (or a parent of it) wins.
local function inZone(map, zone)
    for _ = 1, 6 do
        if not map or map <= 0 then return false end
        if map == zone then return true end
        local info = C_Map.GetMapInfo(map)
        map = info and info.parentMapID
    end
    return false
end
-- WoW Forever inside VoidMap: the full zeppelin list (VoidMap/Data/Places.lua ns.ZEPPELINS, x / y x100; in the data layer
-- since 12-28, the GPS's own table before) when it's loaded, so VoidMap keeps ONE copy (merge stage 4, 12-26); the hand list
-- above stays for addons without it.
local gpsPortals

-- Retail (2026-12-31, the user: "in retail i can fly any direction i want"): inside one world the pin goes straight to
-- the target (you fly); between worlds the portals come from the GAME, not only the hand list above: every map's portal
-- links (C_Map.GetMapLinksForMap, the same list the world map's portal pins use: each names the map it leads to) and the
-- "Portal to <place>" markers of portal rooms (C_AreaPoiInfo; the place matched to the one map of that name). Read once,
-- only when a route crosses worlds, and again after a zone change (what the game shows you can change).
local gamePortals
local function readGamePortals()
    local list = {}
    for _, p in ipairs(PORTALS) do list[#list + 1] = p end
    if not (C_Map and C_Map.GetMapChildrenInfo) then return list end
    local okK, kids = pcall(C_Map.GetMapChildrenInfo, 946, nil, true)   -- every map under the Cosmic map
    if not okK or type(kids) ~= "table" then return list end
    local byName, dup = {}, {}
    for _, mi in ipairs(kids) do
        if mi.name and mi.mapType ~= 4 then   -- (not dungeon maps)
            local key = mi.name:lower()
            if key:sub(1, 4) == "the " then key = key:sub(5) end
            if byName[key] and byName[key] ~= mi.mapID then dup[key] = true end
            byName[key] = byName[key] or mi.mapID
        end
    end
    local function add(m, zone, x, y, toMap, name, faction)
        if m and toMap and x and y and x > 0 and y > 0 then
            list[#list + 1] = { map = m, x = x * 100, y = y * 100, toMap = toMap, name = name or "portal", zone = zone or "",
                faction = faction }
        end
    end
    for _, mi in ipairs(kids) do
        if mi.mapType ~= 4 then
            if C_Map.GetMapLinksForMap then
                local ok, links = pcall(C_Map.GetMapLinksForMap, mi.mapID)
                for _, l in ipairs(ok and links or {}) do
                    local x, y
                    if l.position and l.position.GetXY then x, y = l.position:GetXY() end   -- (an and-chain keeps one value)
                    add(mi.mapID, mi.name, x, y, l.linkedUiMapID, l.name)
                end
            end
            if C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOIForMap and C_AreaPoiInfo.GetAreaPOIInfo then
                local ok, ids = pcall(C_AreaPoiInfo.GetAreaPOIForMap, mi.mapID)
                for _, id in ipairs(ok and ids or {}) do
                    local ok2, info = pcall(C_AreaPoiInfo.GetAreaPOIInfo, mi.mapID, id)
                    -- the marker's own linked map first (any client language, Sol 12-31); else its name. Measured on retail
                    -- 12-31: teleport markers (atlas TaxiNode_Continent_*) carry NO linked map, only names like "Portal to
                    -- Voidstorm", "Rootway to Harandar", "Boat to Valiance Keep, Borean Tundra", "Boat to the Waking Shores,
                    -- Dragon Isles", "Portals to Silvermoon and Harandar": every part of the place that is one map's name
                    -- counts ("Portal Room" leads to a room, not a place: skipped)
                    local linked = ok2 and info and type(info.linkedUiMapID) == "number" and info.linkedUiMapID > 0 and info.linkedUiMapID
                    local x, y
                    if ok2 and info and info.position and info.position.GetXY then x, y = info.position:GetXY() end
                    if linked then
                        add(mi.mapID, mi.name, x, y, linked, info.name)
                    elseif ok2 and info and type(info.name) == "string" then
                        local teleport = type(info.atlasName) == "string" and info.atlasName:find("TaxiNode_Continent", 1, true)
                        -- the icon says whose it is (12-31: Stormwind's boats are TaxiNode_Continent_Alliance; a Horde
                        -- character must never be sent onto them)
                        local side = teleport and ((info.atlasName:find("_Alliance", 1, true) and "Alliance")
                            or (info.atlasName:find("_Horde", 1, true) and "Horde")) or nil
                        local where = info.name:match("^%a+s? to (.+)$")
                        if where and (teleport or info.name:find("^Portals? to ")) then
                            local done = {}
                            local rest = where:gsub(" and ", ", ") .. ", "
                            while rest ~= "" do   -- (a plain split: no gmatch, which the offline test's Lua can't run)
                                local cut = rest:find(", ", 1, true)
                                local part = rest:sub(1, cut - 1)
                                rest = rest:sub(cut + 2)
                                local key = part:lower()
                                if key:sub(1, 4) == "the " then key = key:sub(5) end
                                local to = (not dup[key]) and byName[key]
                                if to and not done[to] then done[to] = true; add(mi.mapID, mi.name, x, y, to, info.name, side) end
                            end
                        end
                    end
                end
            end
        end
    end
    return list
end

local function portals()
    local forever = (select(4, GetBuildInfo()) or 0) < 100000
    if not forever then
        if not gamePortals then gamePortals = readGamePortals() end
        return gamePortals
    end
    local G = forever and rawget(ns, "GPS")
    local Z = forever and (rawget(ns, "ZEPPELINS") or (type(G) == "table" and rawget(G, "ZEPPELINS")))
    if type(Z) ~= "table" or #Z == 0 then return PORTALS end
    if not gpsPortals then
        gpsPortals = {}
        for _, z in ipairs(Z) do
            local mi = C_Map.GetMapInfo(z[2])
            gpsPortals[#gpsPortals + 1] = { map = z[2], x = z[3] / 100, y = z[4] / 100, toMap = z[6],
                faction = (z[10] == "H" and "Horde") or (z[10] == "A" and "Alliance") or nil,
                name = "zeppelin to " .. tostring(z[9]), zone = mi and mi.name or "" }
        end
    end
    return gpsPortals
end
local edgeList, edgeFaction, edgeCache   -- the world graph, built once per portal list (retail's game list can be long)
local function firstHop(from, to, targetMap)
    local faction = UnitFactionGroup("player")
    local list = portals()
    local edges = (edgeList == list and edgeFaction == faction) and edgeCache
    if not edges then
        edges = {}
        for _, p in ipairs(list) do
            if not p.faction or p.faction == faction then
                local a, b = worldOf(p.map, p.x / 100, p.y / 100), worldOf(p.toMap)
                if a and b and a ~= b then
                    edges[a] = edges[a] or {}
                    table.insert(edges[a], { to = b, portal = p })
                end
            end
        end
        edgeList, edgeFaction, edgeCache = list, faction, edges
    end
    if targetMap then
        for _, e in ipairs(edges[from] or {}) do
            if e.to == to and inZone(targetMap, e.portal.toMap) then return e.portal end
        end
    end
    local queue, seen, firstOf, i = { from }, { [from] = true }, {}, 1
    while queue[i] do
        local c = queue[i]; i = i + 1
        if c == to then return firstOf[c] end
        for _, e in ipairs(edges[c] or {}) do
            if not seen[e.to] then
                seen[e.to] = true
                firstOf[e.to] = firstOf[c] or e.portal
                queue[#queue + 1] = e.to
            end
        end
    end
end

local state = {}

-- Any waypoint set after ours that we didn't set (the player, another addon, or
-- another Void addon's copy of this file, maybe at the very same portal) takes
-- it over: from then on it isn't ours, even at the same spot.
local settingOurs = false
hooksecurefunc(C_Map, "SetUserWaypoint", function(point)
    if settingOurs then return end
    -- only a call that really set it (the waypoint is now that point) counts
    local wp = C_Map.GetUserWaypoint()
    if wp and point and wp.uiMapID == point.uiMapID and wp.position and point.position
       and math.abs(wp.position.x - point.position.x) < 0.0001
       and math.abs(wp.position.y - point.position.y) < 0.0001 then
        state.lost = true
    end
end)

local function ours()
    if state.lost or not (state.map and C_Map.GetUserWaypoint()) then return false end
    local pos = C_Map.GetUserWaypointPositionForMap(state.map)
    if not pos then return false end
    local x, y = pos:GetXY()
    return math.abs(x - state.x) < 0.001 and math.abs(y - state.y) < 0.001
end

local function stopWatch()
    if state.ticker then state.ticker:Cancel() end
    state.ticker = nil
end

local function watch()
    -- cleared or replaced by someone else: leave it, and give up the route too
    if not ours() then stopWatch(); state.map, state.route = nil, nil; return end
    -- GetDistance() is to the SUPER-tracked target, which may be a quest now
    if C_SuperTrack and C_SuperTrack.IsSuperTrackingUserWaypoint
       and not C_SuperTrack.IsSuperTrackingUserWaypoint() then return end
    local d = C_Navigation and C_Navigation.GetDistance and C_Navigation.GetDistance()
    if d and d > 0 and d <= (state.arrive or ARRIVE) then
        C_Map.ClearUserWaypoint()
        stopWatch(); state.map = nil
        if not state.route and state.say then state.say("arrived, waypoint cleared") end
    end
end

local function pin(map, x, y, opts)
    -- VoidMap (Way.lua, 2026-12-26): note who asks, before the game's waypoint events fire inside SetUserWaypoint
    if ns.Way and ns.Way.Mark then ns.Way:Mark(opts.owner or "route", map, x, y, true) end
    settingOurs = true
    local ok, err = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(map, x, y))
    settingOurs = false
    if not ok then error(err, 2) end
    state.lost = false
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    stopWatch()
    state.map, state.x, state.y = map, x, y
    state.arrive, state.say = opts.arrive, opts.say
    state.ticker = C_Timer.NewTicker(0.5, watch)
end

function Route:Go(t, opts)
    opts = opts or {}
    if not (t and t.map and t.x and t.y) then return false, "no location" end
    local say = (not opts.silent) and opts.say or nil
    if not opts.leg then state.route = nil end   -- a new target replaces any old route

    local here, there = playerWorld(), worldOf(t.map, t.x, t.y)
    if here and there and here ~= there then
        local hop = firstHop(here, there, t.map)
        if hop and C_Map.CanSetUserWaypointOnMap(hop.map) then
            state.route = { target = t, opts = opts }
            pin(hop.map, hop.x / 100, hop.y / 100, { say = opts.say, owner = opts.owner })   -- portals: default distance
            if say then say(("%s is in another part of the world: first the %s (%s), then the arrow moves on."):format(
                t.name or "That", hop.name, hop.zone)) end
            return true
        end
        -- no way we know: VoidGPS knows flight paths and every boat you've ridden
        local GPS = _G.VoidGPS
        if not hop and not opts.noGPS and GPS and GPS.RouteTo and (select(4, GetBuildInfo()) or 0) < 100000   -- Forever only (Sol); noGPS: VoidMap Way.lua already tried it
           and GPS:RouteTo({ name = t.name or "target", sub = t.zone, map = t.map, x = t.x, y = t.y }) then
            if say then say(("%s is in another part of the world: the GPS shows the way."):format(t.name or "That")) end
            return true
        end
    end

    if not C_Map.CanSetUserWaypointOnMap(t.map) then
        if t.fallback then return self:Go(t.fallback, opts) end
        return false, "that map can't hold a waypoint"
    end
    state.route = nil
    pin(t.map, t.x, t.y, opts)
    if say then
        say(("navigating to %s%s"):format(t.name or "target",
            (here and there and here ~= there) and " (no portal route known from here: travel there first)" or ""))
    end
    return true
end

-- For addons that place their own pins (VoidQuest): the portal to pin INSTEAD of a
-- target in another world, as { map, x = 0-1, y = 0-1, name, zone }, or nil when the
-- target is in this world (or no route is known). x, y (0-1) locate the target.
function Route:Hop(map, x, y)
    local here, there = playerWorld(), worldOf(map, x, y)
    if not (here and there and here ~= there) then return nil end
    local hop = firstHop(here, there, map)
    if not (hop and C_Map.CanSetUserWaypointOnMap(hop.map)) then return nil end
    return { map = hop.map, x = hop.x / 100, y = hop.y / 100, name = hop.name, zone = hop.zone }
end

function Route:Clear()
    if ours() then C_Map.ClearUserWaypoint() end
    stopWatch(); state.map, state.route = nil, nil
end

-- Next leg after each zone change (taking a portal).
local f = CreateFrame("Frame")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:SetScript("OnEvent", function()
    gamePortals = nil   -- (retail: read again when next needed)
    local r = state.route
    if not r then return end
    C_Timer.After(1, function()   -- let the new zone's map settle
        if state.route ~= r then return end
        -- another pin was set (by the player or another addon): it wins, the route ends.
        -- (No pin = we cleared ours at the portal; our own pin still up = fine.)
        if state.lost or (C_Map.GetUserWaypoint() and not ours()) then state.route = nil; return end
        local o = {}
        for k, v in pairs(r.opts) do o[k] = v end
        o.leg = true
        Route:Go(r.target, o)
    end)
end)
