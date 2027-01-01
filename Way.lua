----------------------------------------------------------------------
-- Way.lua — VoidMap's ONE owner of the game's waypoint arrow (merge stage 4, 2026-12-26).
--
-- The quest guide, the GPS, the dungeon guide, the map and Explore each set Blizzard's waypoint on their own, so they
-- fought: a GPS route made the quest guide say "you set your own pin", and a click on the quest panel stopped the GPS
-- route with "another waypoint was set" (the user, 12-26: "merged properly and function together properly").
--
--   ns.Way:Go(target, opts)   the ONE "guide me there" for every VoidMap part
--       target = { map, x = 0-1, y = 0-1, name, zone | sub, npc, fallback }   (or { name, unit }: GPS only)
--       opts   = { owner = "quest" | "dungeon" | "explore" | "legacy" | "map" | ...,
--                  gps = "prefer" (a GPS route when the GPS part runs, else the router) | nil (the router; it hands a
--                  trip to another continent with no portal to the GPS on WoW Forever),
--                  arrive, say, silent }
--       -> true, "gps" | "route"   |   false, reason
--   ns.Way:Mark(owner, map, x, y, explicit)   a VoidMap part is about to set the waypoint there (call it BEFORE
--       SetUserWaypoint: the game's waypoint events can fire inside that call)
--   ns.Way:OwnerNow()   -> owner, explicit   for the waypoint up now, when a VoidMap part set it (else nil)
--   ns.Way:NameOf(owner) -> "the quest guide", "a GPS route", ...
--
-- The rule between parts: a way you asked for (a GPS route, a click on "guide me there") wins over the quest guide's
-- automatic steps, and the guide waits quietly until it ends; it never calls a VoidMap pin "your own pin". A newer
-- request you make replaces an older one, and the part that lost it says which part took over.
-- Route.lua (a shared file, one copy per Void addon) stays the pin + portal router underneath; the GPS route stays the
-- long-distance engine.
----------------------------------------------------------------------
local _, ns = ...
local M = ns.M
local W = {}
ns.Way = W
M.Way = W
M.Route = ns.Route   -- (the router: VoidMap.Route:Hop(map, x, y) answers "which portal first?" for other addons and checks)

local NAMES = {
    quest = "the quest guide", gps = "a GPS route", dungeon = "the dungeon guide", explore = "Explore",
    legacy = "the Legacy page", map = "the map", route = "VoidMap", book = "the Quest Book", plan = "the route plan",
    now = "the Now page",
}
function W:NameOf(owner) return NAMES[owner] or "VoidMap" end

local mark   -- { owner, map, x, y, explicit }

function W:Mark(owner, map, x, y, explicit)
    if not (map and x and y) then return end
    mark = { owner = owner or "map", map = map, x = x, y = y, explicit = explicit and true or false }
end

function W:OwnerNow()
    if not mark or not (C_Map and C_Map.GetUserWaypoint and C_Map.GetUserWaypoint()) then return nil end
    local pos = C_Map.GetUserWaypointPositionForMap and C_Map.GetUserWaypointPositionForMap(mark.map)
    if not pos then return nil end
    local x, y = pos:GetXY()
    if math.abs(x - mark.x) < 0.002 and math.abs(y - mark.y) < 0.002 then return mark.owner, mark.explicit end
    return nil
end

-- a GPS route is running now
function W:GPSActive()
    local G = ns.gpsOn and ns.GPS and ns.GPS.Guide
    return G and G.Active and G:Active() and true or false
end

function W:Go(t, opts)
    opts = opts or {}
    if type(t) ~= "table" then return false, "no location" end
    local owner = opts.owner or "map"
    local G = ns.gpsOn and _G.VoidGPS
    local gps = G and G.RouteTo
    if t.unit then   -- a group member: only the GPS follows a player
        if gps and G:RouteTo(t) then return true, "gps" end
        return false, "following a player needs the GPS part"
    end
    if not (t.map and t.x and t.y) then return false, "no location" end
    -- (every field goes on to the GPS: goal = a quest line it continues by itself, npc = a person to look for)
    local gt = {}
    for k, v in pairs(t) do gt[k] = v end
    gt.name, gt.sub = t.name or "target", t.sub or t.zone
    -- the GPS found no way at all (no known boat or zeppelin yet, live 12-03): stop that empty route
    local function gpsFoundNothing()
        local a = gps and ns.GPS.Guide.Active and ns.GPS.Guide:Active()
        if a and a.blocked and not a.route then ns.GPS.Guide:Stop() return true end
        return false
    end
    local triedGPS = false
    if opts.gps == "prefer" and gps and G:RouteTo(gt) then
        if not gpsFoundNothing() then return true, "gps" end
        triedGPS = true
    end
    if not ns.Route then return false, "no router" end
    local ro = { arrive = opts.arrive, say = opts.say, silent = opts.silent, owner = owner, noGPS = triedGPS }
    local before = gps and ns.GPS.Guide.Active and ns.GPS.Guide:Active()
    local ok, why = ns.Route:Go(t, ro)
    -- the router hands a trip to another continent with no portal to the GPS (WoW Forever): only a route THIS call
    -- started counts (one already running isn't this answer). When it found nothing, a plain pin so something is on
    -- the map (Codex Sol 12-26: it reported "route" with no pin)
    local after = gps and ns.GPS.Guide.Active and ns.GPS.Guide:Active()
    if ok and not triedGPS and after and after ~= before then
        if not gpsFoundNothing() then return true, "gps" end
        ro.noGPS = true
        ok, why = ns.Route:Go(t, ro)
    end
    return ok, ok and "route" or why
end
