----------------------------------------------------------------------
-- Route.lua -- the best route through a dungeon, drawn on the map, and as steps in the Path tab.
-- The user, 2026-11-19: "this pug group has no idea where to go ... drawing a line and explaining these type of
-- details and they show in the dungeon map".
--
-- Data/Routes.lua (tools/cmd/vdungeon-routes): per dungeon, the steps in the best order, each with the line that
-- leads to it on its Atlas map, a note, and a warning for traps (the Celebras ritual in Maraudon).
-- Inside the dungeon the next step is the first one whose boss is still alive in this run: its leg of the line is
-- bright, finished legs are grey.
--
-- ns.DRoute:Draw(canvas, mapTex, size, key)   from Canvas:Refresh
-- ns.DRoute:PathEntries(out)                    from Side.lua's Path tab
----------------------------------------------------------------------
if (select(2, ...) or {}).dungeonOff then return end   -- VoidMap Dungeon/Gate.lua: retail, or the old VoidDungeon addon is still running
local _, ns = ...
local J = ns.J

-- The live dungeon map (this file's Locate: it steers the game's hidden waypoint marker to find you) steps aside
-- when another dungeon map addon that steers the same marker is loaded: two would fight over it and both go wrong
-- (memory project-dungeon-live-position: owed before going public, built 12-28). Kept here, not in the generated
-- Data/GameMaps.lua, so it stays when that file is regenerated or its private lock goes. Said once per session.
local OTHER_MARKER_ADDONS = { "DungeonNav" }
function ns.LiveOtherAddon()
    if not (C_AddOns and C_AddOns.IsAddOnLoaded) then return nil end
    for _, a in ipairs(OTHER_MARKER_ADDONS) do if C_AddOns.IsAddOnLoaded(a) then return a end end
end
local toldOther
-- may the live map run (for dungeon d, when given)?
function ns.LiveOK(d)
    if not (ns.LiveAllowed and ns.LiveAllowed()) then return false end
    if ns.LiveOtherAddon() then
        if d and ns.LiveMaps and ns.LiveMaps[d.name] and not toldOther then
            toldOther = true
            J:Print("another dungeon map addon is running, so VoidMap's live dungeon map stays off (both would steer the same hidden marker).")
        end
        return false
    end
    return true
end

local R = {}
ns.DRoute = R

-- the Atlas row of a step's boss (for "killed in this run")
local function rowFor(s)
    local m = s.npc and ns.Atlas[s.map]
    if not m then return nil end
    for _, r in ipairs(m.rows) do
        if r.npc == s.npc then return r end
    end
end
R.RowFor = rowFor

local function inside() return J.cur and J.cur == J.inside end

local function killed(s)
    local r = rowFor(s)
    return r and J.IsKilled and J:IsKilled(r) and true or false
end

-- More than one way in (Maraudon: orange or purple first; the user, 2026-11-19: "this run they started on purple
-- side"). Data/Routes.lua: the dungeon's first route + others = { {side, enter, steps} }. Which one:
--   1. the side kept with this run (picked from where you came in, or switched in the Path tab);
--   2. else the side whose order the dead bosses follow furthest (a run from before this, a missed sub zone);
--   3. else outside: the side last picked in the Path tab; else the first.
local function sides(base)
    local t = { base }
    for _, o in ipairs(base.others or {}) do t[#t + 1] = o end
    return t
end
R.Sides = sides

-- main bosses dead in a row from the start of this side's order
local function lead(rt)
    local n = 0
    for _, s in ipairs(rt.steps) do
        if s.npc and not s.opt then
            if not killed(s) then break end
            n = n + 1
        end
    end
    return n
end

local function bySide(base, name)
    if not name then return nil end
    for _, rt in ipairs(sides(base)) do
        if rt.side == name then return rt end
    end
end

-- No planned route (every live dungeon but the few in Data/Routes.lua): its LIVE map's bosses in the map's own order
-- make one, so every live dungeon gets a Next boss and the walked line to it (the user 12-28: "we were still building
-- maps for the GPS inside the dungeon ... there's still work to be done"). The numbered rows only; a rare or a summon is
-- optional, so it never holds the route up. Only while the live map may show (ns.LiveOK: private for now).
local autoRoutes = {}
-- bosses that only show at the end of a dungeon's event (checked facts): Mutanus the Devourer comes after the Disciple
-- of Naralex's escort in Wailing Caverns
local LAST_BOSS = { [3654] = true }
local function autoRoute(cur)
    local key = cur and ns.LiveMaps and ns.LiveMaps[cur.name]
    local a = key and ns.Atlas and ns.Atlas[key]
    if not (a and a.rows and ns.LiveOK and ns.LiveOK(cur)) then return nil end
    if autoRoutes[key] ~= nil then return autoRoutes[key] or nil end
    -- a real fight only: a boss encounter (enc) or a rare. Not a friendly NPC the map numbers too (Wailing Caverns' Disciple
    -- of Naralex is its "1": the route would wait on him all run). A wanderer ("Varies"), a rare, a summon: optional.
    -- A boss that only comes at the very end (an event: Mutanus after the Naralex escort) goes last.
    local steps, last, seen = {}, {}, {}
    for _, r in ipairs(a.rows) do
        local name = type(r[2]) == "string" and r[2] or ""
        if r.npc and not seen[r.npc] and (r.enc or r.rare) then
            seen[r.npc] = true
            local opt = r.rare or name:find("Rare") or name:find("Varies") or name:find("Summon") or name:find("Optional")
            local s = { map = key, npc = r.npc, label = (name:gsub("%s*%(.-%)", "")), opt = opt and true or nil }
            if LAST_BOSS[r.npc] then last[#last + 1] = s else steps[#steps + 1] = s end
        end
    end
    for _, s in ipairs(last) do steps[#steps + 1] = s end
    autoRoutes[key] = #steps > 0 and { side = "bosses in map order", start = "main", steps = steps, auto = true } or false
    return autoRoutes[key] or nil
end
R.AutoRoute = autoRoute   -- (tests)

-- goal = true: a run for one boss ("Willey run"), only when you pick it yourself
function R.For(cur)
    local base = cur and ns.Routes and ns.Routes[cur.name] or nil
    if not base then return autoRoute(cur) end
    if not base.others then return base end
    local pref = bySide(base, VoidMapDungeonDB and VoidMapDungeonDB.routeSide and VoidMapDungeonDB.routeSide[cur.name])
    if inside() then
        local rt = bySide(base, J.RunSide and J:RunSide())
        if rt then return rt end
        if pref and pref.goal then return pref end
        local best, bn, tie = base, lead(base), false
        for _, o in ipairs(base.others) do
            local n = o.goal and 0 or lead(o)
            if n > bn then best, bn, tie = o, n, false elseif n == bn and not o.goal then tie = true end
        end
        if bn > 0 and not tie then
            if J.SetRunSide then J:SetRunSide(best.side, true) end   -- keep it (quiet: we're mid-draw)
            return best
        end
    end
    return pref or base
end

-- the side you came in by, from the sub zone (Maraudon: The Wicked Grotto = purple, Foulspore Cavern = orange). Only
-- while no boss of this run is dead: later the wings join and a sub zone says nothing about the way in.
function R:WatchEntry()
    if not (inside() and J.RunSide and not J:RunSide()) then return end
    local base = ns.Routes and ns.Routes[J.cur.name]
    if not (base and base.others) then return end
    for _, rt in ipairs(sides(base)) do
        for _, s in ipairs(rt.steps) do
            if s.npc and killed(s) then return end   -- any boss dead = mid-run (Sol)
        end
    end
    local sub = GetSubZoneText and GetSubZoneText() or ""
    if sub == "" or (issecretvalue and issecretvalue(sub)) then return end
    for _, rt in ipairs(sides(base)) do
        for _, z in ipairs(rt.enter or {}) do
            if z == sub then J:SetRunSide(rt.side); return end
        end
    end
end

-- the Path tab's switch: the next side in the list (inside: this run; outside: what you'd like to see)
function R:NextSide()
    local base = J.cur and ns.Routes and ns.Routes[J.cur.name]
    if not (base and base.others) then return end
    local all, cur = sides(base), R.For(J.cur)
    local nx = all[1]
    for i, rt in ipairs(all) do
        if rt == cur then nx = all[i % #all + 1] end
    end
    if inside() then
        J:SetRunSide(nx.side)
    else
        VoidMapDungeonDB = VoidMapDungeonDB or {}
        VoidMapDungeonDB.routeSide = VoidMapDungeonDB.routeSide or {}
        VoidMapDungeonDB.routeSide[J.cur.name] = nx.side
        if J.Changed then J:Changed("live") end
    end
end

if CreateFrame then
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
        ev:RegisterEvent(e)
    end
    ev:SetScript("OnEvent", function()
        -- after Core.lua has set J.inside for this zone
        if C_Timer then C_Timer.After(0.5, function() R:WatchEntry() end) else R:WatchEntry() end
    end)
end

-- the next step: the first main (not optional) step whose boss isn't dead in this run. Optional stops (a quest
-- ghost, a skippable boss) never hold the route up. nil = outside; past the end = all done.
function R.NextIndex(route)
    if not (route and inside()) then return nil end
    for i, s in ipairs(route.steps) do
        if s.npc and not s.opt and not killed(s) then return i end
    end
    return #route.steps + 1
end

-- "done", "next" or "todo" (outside the dungeon: everything "todo"). An optional stop is "done" only once its boss
-- is dead.
function R.State(route, i)
    local n = R.NextIndex(route)
    if not n then return "todo" end
    local s = route.steps[i]
    if s.opt then return (s.npc and killed(s)) and "done" or "todo" end
    -- dead is done, wherever it sits in the order (a group that went another way)
    if i < n or (s.npc and killed(s)) then return "done" end
    if i == n then return "next" end
    return "todo"
end

----------------------------------------------------------------------
-- on the map
----------------------------------------------------------------------
local layer
local lines, badges = {}, {}

local STYLE = {
    done = { 0.55, 0.55, 0.6, 0.45, 2 },
    next = { 1, 0.85, 0.1, 1, 4 },
    todo = { 1, 0.3, 0.2, 0.85, 2.5 },
    opt  = { 0.45, 0.75, 1, 0.8, 2 },
}

local function badge(i)
    local b = badges[i]
    if b then return b end
    b = CreateFrame("Frame", nil, layer)
    b:SetSize(15, 15)
    b.bg = b:CreateTexture(nil, "ARTWORK")
    b.bg:SetAllPoints()
    b.bg:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
    b.t = b:CreateFontString(nil, "OVERLAY")
    b.t:SetFont(J.FONT, 9, "OUTLINE")
    b.t:SetPoint("CENTER", 0, 0)
    badges[i] = b
    return b
end

-- the colour key in the map's top-left corner (the user, 2026-11-19: "why is there a blue and red lines" / "yes add
-- the key"): a short line in each colour + what it means
-- (no "done": a done leg's line goes away, 2026-11-25)
local KEY = { { "todo", "main route" }, { "opt", "optional" }, { "next", "next" } }
local keyBox
local function colourKey()
    if keyBox then return keyBox end
    keyBox = CreateFrame("Frame", nil, layer)
    keyBox:SetFrameLevel(layer:GetFrameLevel() + 3)
    local bg = keyBox:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.6)
    local y, w = -5, 0
    for _, k in ipairs(KEY) do
        local st = STYLE[k[1]]
        local sw = keyBox:CreateTexture(nil, "ARTWORK")
        sw:SetSize(16, math.max(2, math.floor(st[5] + 0.5)))
        sw:SetPoint("LEFT", keyBox, "TOPLEFT", 6, y - 6)
        sw:SetColorTexture(st[1], st[2], st[3], 1)
        local t = keyBox:CreateFontString(nil, "OVERLAY")
        t:SetFont(J.FONT, 10, "OUTLINE")
        t:SetPoint("LEFT", sw, "RIGHT", 5, 0)
        t:SetText(k[2])
        t:SetTextColor(0.9, 0.9, 0.92)
        w = math.max(w, (t:GetStringWidth() or 50) + 33)
        y = y - 13
    end
    keyBox:SetSize(math.max(w, 80), -y + 3)
    return keyBox
end
R.ColourKey = colourKey

function R:Draw(canvas, mapTex, size, key)
    if not layer then
        layer = CreateFrame("Frame", nil, canvas)
        -- under the boss markers (canvas + 5), over the picture
        layer:SetFrameLevel(canvas:GetFrameLevel() + 3)
    end
    layer:ClearAllPoints()
    layer:SetAllPoints(mapTex)
    for _, l in ipairs(lines) do l:Hide() end
    for _, b in ipairs(badges) do b:Hide() end
    if keyBox then keyBox:Hide() end
    local route = R.For(J.cur)
    local m = ns.Atlas[key]
    -- a game map (Canvas.lua: the game's own minimap, no Atlas picture): stops + lines come from your pins
    -- and the walkable ground (C.GameView); a step not pinned yet is left off
    local view = not (m and m.img) and ns.Canvas and ns.Canvas.GameView and ns.Canvas.GameView(route, key)
    if not ((m and m.img and mapTex:IsShown()) or view) then return end
    local scale = size / 512
    local li, bi = 0, 0
    -- (the old one-off red line from Data/Way.lua went 12-28: that file isn't loaded since the dungeon guide moved into
    -- VoidMap, and ns.Way is now VoidMap's one arrow owner, so the branch could never run. A way to a boss is the live
    -- map's walked line now.)
    if not route then return end
    for i, s0 in ipairs(route.steps) do
        local s = s0
        if view then s = view[i] end
        if s and s.map == key then
            local state = R.State(route, i)
            local st = STYLE[(s.opt and state == "todo") and "opt" or state]
            -- a leg you've done goes away (the user, 2026-11-25: "when a boss is killed, the line to that boss can go
            -- away"); its number stays, grey, so the order still reads
            local ln = state ~= "done" and s.line
            if ln then
                for p = 1, #ln - 3, 2 do
                    li = li + 1
                    local l = lines[li]
                    if not l then
                        l = layer:CreateLine(nil, "ARTWORK")
                        lines[li] = l
                    end
                    l:SetThickness(st[5])
                    l:SetColorTexture(st[1], st[2], st[3], st[4])
                    l:SetStartPoint("TOPLEFT", mapTex, ln[p] * scale, -ln[p + 1] * scale)
                    l:SetEndPoint("TOPLEFT", mapTex, ln[p + 2] * scale, -ln[p + 3] * scale)
                    l:Show()
                end
            end
            -- the step's number in the route, beside its stop
            bi = bi + 1
            local b = badge(bi)
            b:ClearAllPoints()
            b:SetSize(15, 15)
            b:SetPoint("CENTER", mapTex, "TOPLEFT", s.x * scale + 13, -s.y * scale + 11)
            b.bg:SetVertexColor(st[1] * 0.35, st[2] * 0.35, st[3] * 0.35, 0.95)
            b.t:SetText(i)
            b.t:SetTextColor(st[1], st[2], st[3])
            b:Show()
        end
    end
    -- the key, whenever this map shows route steps
    if bi > 0 then
        local kb = colourKey()
        kb:ClearAllPoints()
        kb:SetPoint("TOPLEFT", mapTex, "TOPLEFT", 6, -6)
        kb:Show()
    end
end

----------------------------------------------------------------------
-- the Path tab
----------------------------------------------------------------------
function R:PathEntries(out)
    local route = R.For(J.cur)
    if not route then return false end
    out[#out + 1] = { head = "Best route" .. (route.side and (": " .. route.side:lower()) or "") }
    -- more than one way in: say which one and let a click switch it
    local base = ns.Routes and ns.Routes[J.cur.name]
    if base and base.others then
        local why = not inside() and "the way you plan to go in"
            or (J.RunSide and J:RunSide()) and "the way this run went in" or "the usual way, until we see where you went in"
        out[#out + 1] = { text = route.side .. " (" .. why .. ").  |cff8cc8ffClick: show " ..
            ((function()
                local all = sides(base)
                for k, rt in ipairs(all) do if rt == route then return all[k % #all + 1].side:lower() end end
                return all[1].side:lower()
            end)()) .. "|r",
            r = 0.75, g = 0.85, b = 1, wrap = true, click = function() R:NextSide() end }
    end
    for i, s in ipairs(route.steps) do
        local state = R.State(route, i)
        local c = state == "done" and { 0.45, 0.45, 0.5 } or state == "next" and { 1, 0.82, 0 }
            or s.opt and { 0.55, 0.75, 1 } or { 0.92, 0.92, 0.95 }
        local right = state == "done" and "|cff33ff33done|r" or state == "next" and "|cffffd200next|r"
            or s.opt and "|cff8c8c9eoptional|r" or ""
        out[#out + 1] = { text = i .. ". " .. s.label, r = c[1], g = c[2], b = c[3], right = right,
            row = rowFor(s), mapKey = s.map, wrap = true }
        if state ~= "done" then
            if s.note then out[#out + 1] = { text = "      " .. s.note, r = 0.62, g = 0.62, b = 0.68, wrap = true } end
            if s.warn then out[#out + 1] = { text = "      |cffff5050!|r " .. s.warn, r = 1, g = 0.5, b = 0.42, wrap = true } end
        end
    end
    return true
end

----------------------------------------------------------------------
-- Locate: where you stand inside a dungeon (2026-12-19, the user: "we need to find a way to do the same" /
-- "yes start on it, do stratholme first").
-- In a dungeon the game hides your position from addons, but it still draws the tracked map pin's marker on screen.
-- Track one far flight point after another, note where each marker lands, and the camera's place and direction follow
-- from plain projection: a point d away from the camera shows at u = f * right / ahead, v = f * up / ahead.
-- Our own maths, flight points from Blizzard's TaxiNodes table, edge rules measured on our own recordings. Checked
-- against the true spots in combat logs (Stratholme) and outdoors: 1-3 yards. Tests: tools/cmd/vdungeon-live-test.
-- If the game ever hides the marker too, LOC.blocked says so and the box falls back to the area's name.
----------------------------------------------------------------------
do
local LOC = {}

-- { node id, north, west, height, continent }
LOC.NODES = {
    {1,-8889.0,-0.5,94.4,0}, {2,-8832.8,478.6,109.6,0}, {4,-10628.9,1036.7,34.1,0}, {5,-9429.1,-2231.4,68.7,0},
    {6,-4821.8,-1155.4,502.2,0}, {7,-3792.3,-783.3,9.1,0}, {8,-5421.9,-2930.0,347.3,0}, {9,-14271.8,299.9,31.1,0},
    {10,478.9,1536.6,131.3,0}, {11,1568.6,268.0,-43.1,0}, {12,-10515.5,-1261.7,41.3,0}, {13,-0.1,-859.9,58.8,0},
    {14,-711.5,-515.5,26.1,0}, {15,2253.4,-5344.9,83.4,0}, {16,-1240.5,-2515.1,22.2,0}, {17,-916.3,-3496.9,70.4,0},
    {18,-14444.3,509.6,26.2,0}, {19,-14473.0,464.1,36.4,0}, {20,-12414.2,146.3,3.3,0}, {21,-6634.0,-2180.1,244.1,0},
    {22,-1197.2,29.7,176.9,1}, {23,1677.6,-4315.7,61.2,1}, {24,-6666.0,-2222.3,278.6,0}, {25,-441.8,-2596.1,96.1,1},
    {26,6341.4,557.7,16.3,1}, {27,8643.6,841.0,23.3,1}, {28,2827.3,-289.2,107.2,1}, {29,966.6,1040.3,104.3,1},
    {30,-5407.7,-2414.3,90.3,1}, {31,-4491.9,-775.9,-39.5,1}, {32,-3825.4,-4516.6,10.4,1}, {33,2681.1,1461.7,232.9,1},
    {34,-1965.2,-5824.3,-1.1,1}, {35,1320.1,-4649.2,21.6,1}, {36,-8644.6,433.3,59.5,0}, {37,139.2,1325.8,193.5,1},
    {38,-1767.6,3263.9,4.9,1}, {39,-7224.0,-3734.6,8.4,1}, {40,-7048.9,-3780.4,10.2,1}, {41,-4373.8,3338.6,12.3,1},
    {42,-4419.9,199.3,25.1,1}, {43,283.7,-2002.8,194.7,0}, {44,3661.5,-4390.4,113.1,1}, {45,-11112.3,-3435.7,79.1,0},
    {46,-986.4,-547.9,-3.9,0}, {47,-12418.8,235.4,1.1,0}, {48,5068.4,-337.2,367.4,1}, {49,7458.5,-2487.2,462.3,1},
    {52,6799.2,-4742.4,701.5,1}, {53,6813.1,-4611.1,710.7,1}, {54,-4203.9,3284.0,-12.9,1}, {55,-3147.4,-2842.2,34.6,1},
    {56,-10457.0,-3279.3,21.4,0}, {57,8701.5,991.4,14.2,1}, {58,3374.7,997.0,5.2,1}, {61,2302.4,-2524.6,104.4,1},
    {62,7793.6,-2403.5,489.3,1}, {63,7787.7,-2404.1,489.6,1}, {64,2722.0,-3880.6,100.9,1}, {65,6205.9,-1949.6,571.3,1},
    {66,931.3,-1430.1,64.7,0}, {67,2271.1,-5340.8,87.1,0}, {68,2327.4,-5286.9,81.8,0}, {69,7470.4,-2123.4,492.3,1},
    {70,-7504.0,-2187.5,165.5,0}, {71,-8364.6,-2738.4,185.5,0}, {72,-6811.4,836.7,49.8,1}, {73,-6761.8,772.0,88.9,1},
    {74,-6552.6,-1168.3,309.3,0}, {75,-6554.9,-1100.1,309.6,0}, {76,-635.3,-4720.5,5.4,0}, {77,-2380.7,-1882.7,95.8,1},
    {78,3133.3,-3399.9,139.5,0}, {79,-6113.8,-1142.7,-187.6,1}, {80,-894.6,-3773.0,11.5,1}, {84,2998.7,-3050.1,117.2,0},
    {85,3109.3,-4285.1,109.4,0}, {86,2499.2,-4742.9,93.5,0}, {87,1857.6,-3658.5,143.7,0}, {559,5283.2,-3306.7,1658.9,1},
    {2913,-5167.3,-2788.5,89.7,1}, {2914,-5459.7,-2468.3,89.3,1}, {2930,7470.7,-2126.8,492.4,1}, {3203,-7923.7,-4783.0,21.6,0},
    {3205,-4375.7,864.8,32.7,0}, {3206,-6554.9,-1100.1,309.6,0}, {3207,-711.5,-515.5,26.1,0}, {3208,-894.6,-3773.0,11.5,1},
    {3242,4393.5,-2836.4,1108.1,1}, {3260,73.1,224.2,107.5,0}, {3261,-5167.3,-2788.5,89.7,1}, {3262,-4491.9,-775.9,-39.5,1},
    {3274,-8157.2,-5724.7,3.1,0}, {3275,-8180.0,-5616.3,4.1,0}, {3276,-9104.1,-4830.5,23.2,0},
}

local sin, cos, tan, atan, sqrt, abs, min, max, pi = math.sin, math.cos, math.tan, math.atan, math.sqrt, math.abs, math.min, math.max, math.pi
local atan2 = math.atan2

-- the marker's place on screen, from its middle (right, up), and how far ahead it is
function LOC.Project(q, zoom, t)
    local x, y, z, yaw, p, f = q[1], q[2], q[3], q[4], q[5], q[6]
    local cy, sy, cp, sp = cos(yaw), sin(yaw), cos(p), sin(p)
    local dx = t[2] - x + zoom * cp * cy
    local dy = t[3] - y + zoom * cp * sy
    local dz = t[4] - z - zoom * sp
    local level = dx * cy + dy * sy
    local right = dx * sy - dy * cy
    local ahead = level * cp - dz * sp
    local up = level * sp + dz * cp
    return f * right / ahead, f * up / ahead, ahead, right, up
end

-- solve a * s = b (n x n, small), Gauss with pivoting; nil when it can't
local N = 11   -- x, y, z, yaw, pitch, f, then per second: yaw, pitch, x, y; last: how fast the turning changes
-- the unknowns as they were when a reading was taken (dt = seconds before now, 0 or less)
local at = {}
local function moment(q, dt)
    at[1], at[2], at[3] = q[1] + q[9] * dt, q[2] + q[10] * dt, q[3]
    at[4], at[5], at[6] = q[4] + q[7] * dt + q[11] * dt * dt / 2, q[5] + q[8] * dt, q[6]
    return at
end

local function linear(a, b, n)
    for i = 1, n do
        local piv = i
        for r = i + 1, n do if abs(a[r][i]) > abs(a[piv][i]) then piv = r end end
        if abs(a[piv][i]) < 1e-12 then return nil end
        a[i], a[piv], b[i], b[piv] = a[piv], a[i], b[piv], b[i]
        for r = i + 1, n do
            local m = a[r][i] / a[i][i]
            if m ~= 0 then
                for c = i, n do a[r][c] = a[r][c] - m * a[i][c] end
                b[r] = b[r] - m * b[i]
            end
        end
    end
    local s = {}
    for i = n, 1, -1 do
        local v = b[i]
        for c = i + 1, n do v = v - a[i][c] * s[c] end
        s[i] = v / a[i][i]
    end
    return s
end

-- A marker that doesn't fit on screen is put on its edge, and that still tells something. Measured on our own Stratholme
-- runs (12-19, places known from free markers; 70 and 18 readings, 0.08 px and under 1 px off):
--   behind you: on the bottom edge, as far from the middle as the target is from straight behind, EDGE.k px per radian;
--   above the screen: on the top edge, on the line to its true place from a point EDGE.pad under the middle.
-- The left and right edges say too little. All lengths in pixels from the middle of the screen.
local EDGE = { k = 590.48, pad = 8, half = 384 }
LOC.EDGE = EDGE
-- what a reading is: "free", "back" (bottom edge), "top", or nil (no use)
function LOC.Kind(u, v, clamped)
    if not clamped then return "free" end
    local side = EDGE.wide - EDGE.pad - 12
    if abs(u) > side then return nil end
    if abs(v + EDGE.half - EDGE.pad) < 0.7 then return "back" end
    if abs(v - EDGE.half + EDGE.pad) < 0.7 then return "top" end
    return nil
end
EDGE.wide = 965
-- where a reading of this kind should be: across, up (free only), ahead, right, up in yards; nil = impossible there
function LOC.Expect(m, r)
    local u, v, ah, ri, up = LOC.Project(m, r.zoom, r.node)
    if r.kind == "back" then
        if ah > 0 and ah > abs(ri) then return nil end
        return EDGE.k * atan2(ri, -ah), nil, ah, ri, up
    elseif r.kind == "top" then
        local d = m[6] * up + EDGE.pad * ah
        if ah < 1 or d < 1 then return nil end
        return EDGE.half * m[6] * ri / d, nil, ah, ri, up
    end
    if ah < 1 then return nil end
    return u, v, ah, ri, up
end

-- how loosely each unknown is tied to its first guess (yards, radians, share of f)
local LOOSE = { 3000, 3000, 300, 10, 10, 0.05, 4, 2, 0.05, 0.05, 8 }   -- (9, 10 = your speed, set for each answer)

local function cost(q, q0, rows)
    local e = 0
    for _, r in ipairs(rows) do
        if r.use then
            local u, v = LOC.Expect(moment(q, r.dt or 0), r)
            if not u then return math.huge end
            e = e + ((u - r.u) ^ 2 + (v and (v - r.v) ^ 2 or 0)) * LOC.weight
        end
    end
    for i = 1, N do
        local w = i == 6 and LOOSE[6] * q0[6] or LOOSE[i]
        e = e + ((q[i] - q0[i]) / w) ^ 2
    end
    return e
end

LOC.weight = 1
-- damped least squares from the guess q0; returns the answer and its cost
local function fit(q0, rows, rounds)
    local q, lam = {}, 1e-3
    for i = 1, N do q[i] = q0[i] end
    local e = cost(q, q0, rows)
    if e == math.huge then return nil end
    for _ = 1, rounds do
        if LOC.slice then LOC.slice() end
        local a, b = {}, {}
        for i = 1, N do
            a[i] = {}
            for c = 1, N do a[i][c] = 0 end
            local w = i == 6 and LOOSE[6] * q0[6] or LOOSE[i]
            a[i][i] = 1 / (w * w)
            b[i] = (q0[i] - q[i]) / (w * w)
        end
        for _, r in ipairs(rows) do
            if r.use then
                local dt = r.dt or 0
                local m = moment(q, dt)
                local cy, sy, cp, sp = cos(m[4]), sin(m[4]), cos(m[5]), sin(m[5])
                local u, v, ah, ri, up = LOC.Expect(m, r)
                local f, zm = q[6], r.zoom
                -- each unknown's pull on ahead, right, up
                local A = { -cp * cy, -cp * sy, sp, -cp * ri, -up }
                local R = { -sy, cy, 0, -zm * cp + ah * cp + up * sp, 0 }
                local U = { -sp * cy, -sp * sy, -cp, -sp * ri, ah - zm }
                local ju, jv = {}, {}
                if r.kind == "back" then
                    local w = EDGE.k / (ri * ri + ah * ah)
                    for i = 1, 5 do ju[i], jv[i] = w * (ri * A[i] - ah * R[i]), 0 end
                    ju[6], jv[6] = 0, 0
                elseif r.kind == "top" then
                    local d = f * up + EDGE.pad * ah
                    for i = 1, 5 do ju[i], jv[i] = EDGE.half * f * (R[i] - ri * (f * U[i] + EDGE.pad * A[i]) / d) / d, 0 end
                    ju[6], jv[6] = EDGE.half * ri * (1 - f * up / d) / d, 0
                else
                    for i = 1, 5 do
                        ju[i] = f * (R[i] - ri * A[i] / ah) / ah
                        jv[i] = f * (U[i] - up * A[i] / ah) / ah
                    end
                    ju[6], jv[6] = ri / ah, up / ah
                end
                for i, from in ipairs({ 4, 5, 1, 2 }) do ju[6 + i], jv[6 + i] = ju[from] * dt, jv[from] * dt end
                ju[11], jv[11] = ju[4] * dt * dt / 2, jv[4] * dt * dt / 2
                local eu, ev = r.u - u, v and r.v - v or 0
                for i = 1, N do
                    for c = 1, N do a[i][c] = a[i][c] + (ju[i] * ju[c] + jv[i] * jv[c]) * LOC.weight end
                    b[i] = b[i] + (ju[i] * eu + jv[i] * ev) * LOC.weight
                end
            end
        end
        LOC.normal = a   -- (how sure the answer is, see Spread)
        local done = false
        for _ = 1, 8 do
            local m, w = {}, {}
            for i = 1, N do
                m[i] = {}
                for c = 1, N do m[i][c] = a[i][c] end
                m[i][i] = m[i][i] * (1 + lam)
                w[i] = b[i]
            end
            local s = linear(m, w, N)
            if s then
                local n = {}
                for i = 1, N do n[i] = q[i] + s[i] end
                local e2 = cost(n, q0, rows)
                if e2 < e then
                    done = e - e2 < 1e-6 * (1 + e)
                    q, e, lam = n, e2, max(lam * 0.2, 1e-9)
                    break
                end
            end
            lam = lam * 8
            if lam > 1e9 then done = true break end
        end
        if done then break end
    end
    return q, e
end

-- rows: { node, u, v, zoom } seen free on screen (not pushed to its edge). guess: { x, y, z }; f: the focal length to
-- start from; warm: the last answer. Returns the answer, the typical miss in pixels, how many pins agreed.
-- speed: how fast you move, yards a second. tie: how many yards you can be from warm (its own doubt plus your way since).
-- noise: how many pixels a reading is off by (more while the camera turns: readings a few frames apart don't line up).
function LOC.Solve(rows, guess, f, warm, speed, tie, noise)
    if #rows < 4 then return nil end
    LOC.weight = 1 / (noise or 1) ^ 2
    LOOSE[1], LOOSE[2], LOOSE[3] = tie or 3000, tie or 3000, tie or 300
    LOOSE[9] = 0.05 + (speed or 0)
    LOOSE[10] = LOOSE[9]
    for _, r in ipairs(rows) do r.use = true end
    local starts = {}
    if warm then
        -- only the place and the speed: the direction comes from this moment's readings
        guess = warm
    end
    -- far pins lie near the horizon: the tilt is how high the free ones show (none free: a few tilts to try); the
    -- direction is each pin's bearing plus how far right of the view it is; the middle value of all pins
    local tilts = {}
    for _, r in ipairs(rows) do if r.kind ~= "back" and r.kind ~= "top" then tilts[#tilts + 1] = atan(r.v / f) end end
    table.sort(tilts)
    local tries = #tilts > 0 and { tilts[math.floor((#tilts + 1) / 2)] } or warm and { warm[5] } or { 0.45, 0.25, 0.8, 1.1 }
    for _, p in ipairs(tries) do
        local turns = {}
        for _, r in ipairs(rows) do
            local right
            if r.kind == "back" then right = (r.u < 0 and -1 or 1) * (pi - abs(r.u) / EDGE.k)
            elseif r.kind ~= "top" then right = atan2(r.u / f, cos(p) + sin(p) * r.v / f) end
            if right then turns[#turns + 1] = atan2(r.node[3] - guess[2], r.node[2] - guess[1]) + right end
        end
        if #turns == 0 and warm then turns[1] = warm[4] end
        for _, first in ipairs(#turns > 0 and { 1, math.floor((#turns + 1) / 2), #turns } or {}) do
            local off = {}
            for i, t in ipairs(turns) do off[i] = (t - turns[first] + pi) % (2 * pi) - pi end
            table.sort(off)
            starts[#starts + 1] = { guess[1], guess[2], guess[3], turns[first] + off[math.floor((#off + 1) / 2)], p, f,
                warm and warm[7] or 0, warm and warm[8] or 0, warm and warm[9] or 0, warm and warm[10] or 0, 0 }
        end
    end
    local best, bestE
    for _, s in ipairs(starts) do
        local q, e = fit(s, rows, 25)
        if q and (not bestE or e < bestE) then best, bestE = q, e end
    end
    if not best then return nil end
    -- leave out pins that don't fit (another continent, a marker caught mid-move), then once more
    for _ = 1, 3 do
        local miss = {}
        for i, r in ipairs(rows) do
            local u, v = LOC.Expect(moment(best, r.dt or 0), r)
            r.miss = u and sqrt((u - r.u) ^ 2 + (v and (v - r.v) ^ 2 or 0)) or math.huge
            miss[i] = r.miss
        end
        table.sort(miss)
        local line, n, changed = max(2 * max(1, noise or 1), 4 * miss[math.floor((#miss + 1) / 2)]), 0, false
        for _, r in ipairs(rows) do
            local use = r.miss <= line
            if use ~= r.use then changed = true end
            r.use = use
            if use then n = n + 1 end
        end
        if n < 4 then return nil end
        if not changed then break end
        local q = fit(best, rows, 25)
        if not q then return nil end
        best = q
    end
    local sum, n = 0, 0
    for _, r in ipairs(rows) do if r.use then sum, n = sum + r.miss ^ 2, n + 1 end end
    best[4] = best[4] % (2 * pi)
    return best, sqrt(sum / n), n
end

-- how many yards the last answer may be off, from how well the readings pinned it down
function LOC.Spread()
    local out = 0
    for i = 1, 2 do
        local m, w = {}, {}
        for r = 1, N do
            m[r], w[r] = {}, r == i and 1 or 0
            for c = 1, N do m[r][c] = LOC.normal[r][c] end
        end
        local s = linear(m, w, N)
        if not s or s[i] < 0 then return 3000 end
        out = out + s[i]
    end
    return sqrt(out)
end

-- Keeping track from one moment to the next. st = { rows = every reading { node, u, v, zoom, t }, guess, focal,
-- fix = the last answer, at, good = when it was last measured, spread }. Returns what this moment gave:
--   "good" measured; "held" the camera turns too unevenly to measure, so the spot stays where it was (you can't be far)
--   and only the direction follows; "none" nothing yet; "few" under 5 pins. Then miss, pins used, pins seen.
-- Tuned on the first Stratholme run (12-19): steady looks fit to 0.1 px and were 0-3 yd off; fast turning misfits by
-- 4-12 px and used to throw the spot 50-150 yd.
LOC.T = { span = { 0.28, 0.14 }, find = 1.2, fine = 0.5, pace = 1.15 }
local function gather(st, now, span)
    local rows, have, n = {}, {}, 0
    for i = #st.rows, 1, -1 do
        local s = st.rows[i]
        if now - s.t > span or #rows >= 28 then break end
        s.dt = s.t - now
        rows[#rows + 1] = s
        if not have[s.node] then have[s.node] = true; n = n + 1 end
    end
    return rows, n
end
-- up to 28 pins worth asking from this spot and direction, nearest first, at most 4 in each eighth of the circle
function LOC.Useful(pins, q, zoom)
    local out, near = {}, {}
    for _, p in ipairs(pins) do near[#near + 1] = { p, (p[2] - q[1]) ^ 2 + (p[3] - q[2]) ^ 2 } end
    table.sort(near, function(a, b) return a[2] < b[2] end)
    local eighth = {}
    for _, n in ipairs(near) do
        local p = n[1]
        local u, v, ah, ri = LOC.Project(q, zoom, p)
        local a = abs(atan2(ri, ah))
        -- not the stretch at your sides: those markers stick to the left and right edge
        local ok = a > 1.65 or (ah > 1 and abs(u) < EDGE.wide - 25 and v > -EDGE.half + 12)
        local e = math.floor((atan2(p[3] - q[2], p[2] - q[1]) + pi) / (pi / 4))
        if ok and (eighth[e] or 0) < 4 and n[2] > 100 * 100 then
            eighth[e] = (eighth[e] or 0) + 1
            out[#out + 1] = p
            if #out >= 28 then break end
        end
    end
    return out
end
function LOC.Track(st, now, speed)
    local T = LOC.T
    if not st.fix then
        -- finding it: exact, and twice in a row at the same place
        local rows, n = gather(st, now, T.find)
        for _, span in ipairs({ 0.3, 0.6 }) do
            local r, k = gather(st, now, span)
            if k >= 8 then rows, n = r, k break end
        end
        if n < 5 then return "few", nil, 0, n end
        for _, r in ipairs(rows) do r.dt = r.t - now end
        local q, miss, used = LOC.Solve(rows, st.guess, st.focal, nil, speed, nil, 0.4)
        if not q or miss > T.fine or used < 5 then st.maybe = nil return "none", miss, used, n end
        local spread = LOC.Spread()
        local m = st.maybe
        st.maybe = { q[1], q[2], now }
        if spread > 25 or not m or now - m[3] > 1 or sqrt((q[1] - m[1]) ^ 2 + (q[2] - m[2]) ^ 2) > 4 + speed * 1.5 * (now - m[3]) + spread * 0.3 then
            return "none", miss, used, n
        end
        st.fix, st.at, st.good, st.spread = q, now, now, max(1, spread)
        return "good", miss, used, n
    end
    local tie = max(0.3, st.spread) + speed * T.pace * (now - st.at)
    local best, bestMiss, bestUsed, seen
    for _, span in ipairs(T.span) do
        local rows, n = gather(st, now, span)
        seen = seen or n
        if n >= 5 then
            local q, miss, used = LOC.Solve(rows, st.fix, st.focal, st.fix, speed, tie, 0.3)
            if q and used >= 5 and used >= 0.6 * #rows and (not bestMiss or miss < bestMiss) then
                best, bestMiss, bestUsed = q, miss, used
                st.maySpread = LOC.Spread() * max(0.15, 2 * miss) / 0.3
            end
            if bestMiss and bestMiss < T.fine then break end
        end
    end
    if best and bestMiss < T.fine and sqrt((best[1] - st.fix[1]) ^ 2 + (best[2] - st.fix[2]) ^ 2) <= 1.5 + 2 * tie then
        st.fix, st.at, st.good, st.spread = best, now, now, min(tie, max(0.3, st.maySpread))
        return "good", bestMiss, bestUsed, seen
    end
    -- held: the same readings with the spot (nearly) nailed down give the direction
    if now - st.good > 8 or tie > 45 then st.fix, st.maybe = nil, nil return "none", bestMiss, bestUsed, seen or 0 end
    local rows, n = gather(st, now, 0.12)
    if n >= 2 then
        for _, r in ipairs(rows) do r.use = true end
        local q, miss = LOC.Solve(rows, st.fix, st.focal, st.fix, speed, 0.2, 3)
        if q then
            local f = st.fix
            st.fix = { f[1], f[2], f[3], q[4], q[5], f[6], q[7], q[8], f[9], f[10], 0 }
        end
    end
    st.spread, st.at = tie, now
    return "held", bestMiss, bestUsed or 0, seen or n
end

-- The part that runs in the game ------------------------------------------------------------------
-- While something shows it (Want), the game's waypoint marker is put on one flight point after another, invisible (the
-- game itself hides the marker for 0.2 s after every change), and read the next frame. Your own waypoint comes back when
-- it stops, and whenever the world map is open. The maths runs in slices of 2 ms a frame.
ns.Locate = LOC
local YARDS = 1600 / 3   -- a map tile
local TAXI = Enum and Enum.SuperTrackingMapPinType and Enum.SuperTrackingMapPinType.TaxiNode
local function hidden(v) return issecretvalue and issecretvalue(v) or false end

local run, driver        -- run = { key, g, st, view, show, ... } while it works
local wanted = {}        -- who shows it: box, map
local kept, mine = nil, false
LOC.DELAY = 0.1          -- the marker shows where the camera was this long ago (measured 12-19, outdoors)
LOC.YAW_TAU = 0.3       -- the arrow follows small camera changes over this long (was 0.04 for all: it twitched, 12-22)
LOC.YAW_TURN = 0.35      -- more than this (radians, ~20 deg) off = a real turn: followed in 0.04 s
LOC.YAW_KEEP = 3         -- the arrow follows the middle of the 3 latest pin readings, 12-23 (test: twitch 9 -> 3 deg/s, snaps 22 -> 0-1)

function LOC.ToTile(g, north, west) return 32 - west / YARDS - g.x0, 32 - north / YARDS - g.y0 end
function LOC.ToWorld(g, tx, ty) return (32 - g.y0 - ty) * YARDS, (32 - g.x0 - tx) * YARDS end

local function keepTracking()
    kept = { pinType = nil }
    kept.pinType, kept.pinId = C_SuperTrack.GetSuperTrackedMapPin()
    kept.quest = C_SuperTrack.GetSuperTrackedQuestID()
    kept.way = C_SuperTrack.IsSuperTrackingUserWaypoint()
end
local function giveTracking()
    local k = kept
    kept = nil
    if not k then return end
    mine = true
    C_SuperTrack.ClearSuperTrackedMapPin()
    mine = false
    -- (our other addons listen to this one again: it's really your waypoint now)
    _G.VoidLocateBusy = nil
    if k.way then C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    elseif k.pinType and k.pinId then C_SuperTrack.SetSuperTrackedMapPin(k.pinType, k.pinId)
    elseif k.quest and k.quest ~= 0 then C_SuperTrack.SetSuperTrackedQuestID(k.quest) end
end
-- you (or an addon) pick another waypoint while it works: that's the one to give back
local hooked
local function listen()
    if hooked then return end
    hooked = true
    hooksecurefunc(C_SuperTrack, "SetSuperTrackedUserWaypoint", function(on) if kept and not mine then kept = { way = on or nil } end end)
    hooksecurefunc(C_SuperTrack, "SetSuperTrackedQuestID", function(q) if kept and not mine then kept = { quest = q } end end)
    hooksecurefunc(C_SuperTrack, "SetSuperTrackedMapPin", function(t, id) if kept and not mine then kept = { pinType = t, pinId = id } end end)
end

-- the screen: its size in the marker's pixels, the focal length, and the edge rules for it
local function screen()
    local s = WorldFrame:GetEffectiveScale()
    local w, h = WorldFrame:GetWidth() * s, WorldFrame:GetHeight() * s
    local fov = tonumber(C_CVar and C_CVar.GetCVar("cameraFov")) or 90
    EDGE.half, EDGE.wide = h / 2, w / 2
    run.st.focal = h / 2 / tan(0.3 * fov * pi / 180)
    -- the bottom edge rule was measured on one screen shape; on another one it's worked out from free markers first
    local id = ("%.2f:%d"):format(w / h, fov)
    local saved = VoidMapDungeonDB and VoidMapDungeonDB.locateEdge and VoidMapDungeonDB.locateEdge[id]
    EDGE.k = (w / 2 - EDGE.pad) * (saved or 0.61701)
    EDGE.sure = saved ~= nil or (abs(w / h - 2.513) < 0.02 and fov == 90)
    run.edge = { id = id, r = {} }
end
-- another screen shape: how far along the bottom edge per radian, from moments when free markers alone gave the spot
local function learnEdge(u, v, zoom, node)
    local e, q = run.edge, run.st.fix
    if EDGE.sure or not (VoidMapDungeonDB and e and q and run.state == "good") or abs(v + EDGE.half) > 30 or abs(u) > EDGE.wide - 30 then return end
    local _, _, ah, ri = LOC.Project(q, zoom, node)
    local a = atan2(ri, -ah)
    if abs(a) < 0.3 or abs(a) > 1.3 or abs(run.yawRate or 0) > 0.05 then return end
    e.r[#e.r + 1] = u / a / (EDGE.wide - EDGE.pad)
    if #e.r < 40 then return end
    table.sort(e.r)
    if e.r[32] - e.r[8] < 0.006 then
        VoidMapDungeonDB.locateEdge = VoidMapDungeonDB.locateEdge or {}
        VoidMapDungeonDB.locateEdge[e.id] = e.r[20]
        EDGE.k, EDGE.sure = (EDGE.wide - EDGE.pad) * e.r[20], true
    end
    e.r = {}
end

-- where the marker is, from the middle of the screen; nil = nothing yet, false = the game hides it
local function readMarker()
    local f = C_Navigation.GetFrame()
    if not f then return nil end
    if f.IsAnchoringRestricted and f:IsAnchoringRestricted() then return false end
    local x, y = f:GetCenter()
    if x == nil then return nil end
    if hidden(x) then return false end
    local s, ws = f:GetEffectiveScale(), WorldFrame:GetEffectiveScale()
    local wx, wy = WorldFrame:GetCenter()
    return x * s - wx * ws, y * s - wy * ws, C_Navigation.WasClampedToScreen() and true or false, C_Navigation.HasValidScreenPosition() and true or false
end

local function nextPin()
    run.turn = run.turn + 1
    if #run.view >= 6 and run.turn % 8 ~= 0 then
        run.viewAt = run.viewAt % #run.view + 1
        return run.view[run.viewAt]
    end
    run.allAt = run.allAt % #LOC.NODES + 1
    return LOC.NODES[run.allAt]
end

local function finished(state, now)
    run.state = state
    local q = run.st.fix
    if state == "good" then
        run.goods = (run.goods or 0) + 1
        run.lastGood = now
        -- (private, VoidDev only: one good fix a second with the camera's height, pitch and zoom, so a dungeon's levels can
        -- be told apart; the user 12-28 in Wailing Caverns: the line led into a wall that's another level. VoidDevDB.liveZ)
        local dev = rawget(_G, "VoidDevDB")
        -- (every good fix while a sonar scan runs: VoidDev Sonar.lua, 12-28; 4 a second while you move: walls pushing the
        -- camera in as you run are the scanner too, the user 12-28: "how we can do this type of scan while someone is moving")
        local mv = IsPlayerMoving and IsPlayerMoving()
        if hidden(mv) then mv = true end
        local gap = mv and 0.25 or 1
        if type(dev) == "table" and (rawget(_G, "VoidDevSonarActive") or now - (run.zAt or 0) >= gap) then
            run.zAt = now
            dev.liveZ = dev.liveZ or {}
            local list = dev.liveZ[run.key]
            if not list then list = {}; dev.liveZ[run.key] = list end
            if #list < 60000 then
                local sub = GetSubZoneText and GetSubZoneText() or ""
                if hidden(sub) then sub = "?" end
                -- (8th field 12-28: the camera's direction, so a wall pushing the camera in can be told apart by direction)
                -- 9th: the time to 1/100 s (the path between fixes); 10th: your speed (0 = standing; the game's, 7 if it hides it)
                local sp = GetUnitSpeed and GetUnitSpeed("player")
                if hidden(sp) or type(sp) ~= "number" then sp = mv and 7 or 0 end
                -- 11th: the solve's focal length as a share of the screen width (the field of view, for painting the 3D map from
                -- the recordings, 12-28)
                list[#list + 1] = ("%d,%.1f,%.1f,%.1f,%.3f,%.1f,%s,%.3f,%.2f,%.1f,%.4f"):format(time(), q[1], q[2], q[3], q[5] or 0, GetCameraZoom() or 0, sub, q[4] or 0, now, sp, (q[6] or 0) / math.max(1, WorldFrame:GetWidth() * WorldFrame:GetEffectiveScale()))
            end
        end
        run.view = LOC.Useful(LOC.NODES, q, GetCameraZoom())
        -- the way you're going, smoothed over ~0.5 s: one answer's speed is too rough to push the dot with (12-22 jitter)
        local vn, vw = q[9], q[10]
        local v = sqrt(vn ^ 2 + vw ^ 2)
        if v > 9 then vn, vw = vn * 9 / v, vw * 9 / v end
        local a = run.at and min(1, (now - run.at) / 0.5) or 1
        run.vn = (run.vn or vn) + (vn - (run.vn or vn)) * a
        run.vw = (run.vw or vw) + (vw - (run.vw or vw)) * a
        run.at = now
    end
    -- (held: the way you were going stays; the dot walks on along it 0.25 s at most: further overshot corners, see glide)
    run.yawRate = q and q[7] or 0
end

-- are you moving? true / false, nil = the game won't say (then: as if moving)
local function moving()
    if not IsPlayerMoving then return nil end
    local m = IsPlayerMoving()
    if hidden(m) then return nil end
    return m and true or false
end
LOC.STILL_TAU = 1.5   -- standing: the dot settles on the average of the answers this slowly (12-22: it jittered 3 yd/s)
LOC.MOVE_TAU = 0.15
LOC.SPEED_CAP = 1.6   -- the dot never moves faster than this times your speed (+2 yd/s)

-- what's shown glides after what's known, so a correction isn't a jump. Standing still it barely moves; walking it's
-- pushed ahead along the way you're going at your real pace (the game's speed, 7 when it hides it in a fight)
local function glide(now, dt)
    local q = run.st.fix
    if not (q and run.lastGood) then return end
    local mv = moving()
    local n, w = q[1], q[2]
    local speed = GetUnitSpeed and GetUnitSpeed("player")
    if hidden(speed) or type(speed) ~= "number" or speed <= 0 then speed = 7 end
    speed = min(speed, 15)
    if mv ~= false then
        local vn, vw = run.vn or 0, run.vw or 0
        local v = sqrt(vn ^ 2 + vw ^ 2)
        if v > 2 then
            local ahead = min(0.25, now - (run.at or now)) + LOC.DELAY
            n, w = n + vn / v * speed * ahead, w + vw / v * speed * ahead
        end
    end
    local s = run.show
    if not s then
        s = { n = n, w = w, yaw = q[4] }
        run.show = s
    end
    local far = sqrt((n - s.n) ^ 2 + (w - s.w) ^ 2)
    -- one wild answer doesn't move you; three in a row at the new place do
    if far > 25 then
        run.far = run.far or run.goods
        if run.goods - run.far < 2 then return end
    end
    run.far = nil
    local k = far > 25 and 1 or 1 - math.exp(-dt / (mv == false and LOC.STILL_TAU or LOC.MOVE_TAU))
    local dn, dw = (n - s.n) * k, (w - s.w) * k
    -- never faster than you can run (a little over): a brief wrong answer drags the dot a few yards, not 15 (12-22)
    local step, cap = sqrt(dn * dn + dw * dw), (speed * LOC.SPEED_CAP + 2) * dt
    if far <= 25 and step > cap then dn, dw = dn * cap / step, dw * cap / step end
    s.n, s.w = s.n + dn, s.w + dw
end

local slice = 0
LOC.slice = function() if coroutine.running() and debugprofilestop() > slice then coroutine.yield() end end

local function step(now, dt)
    -- the world map redraws its quest list on every waypoint change: rest while it's open
    if WorldMapFrame and WorldMapFrame:IsShown() then
        if not run.resting then run.resting, run.node, run.job = true, nil, nil; giveTracking() end
        return
    end
    if run.resting or not kept then
        run.resting = nil
        keepTracking()
        _G.VoidLocateBusy = true
    end
    if run.node then
        local u, v, clamped, valid = readMarker()
        if u == false then LOC.blocked = now; LOC.Stop() return end   -- (tried again later, see Want)
        local kind, id = C_SuperTrack.GetSuperTrackedMapPin()
        if u and valid and kind == TAXI and id == run.node[1] then
            local zoom = GetCameraZoom()
            if clamped then
                -- how far the edge is from the screen's: the smallest seen (8 on ours)
                local d = EDGE.half - abs(v)
                if d > 1 and d < 30 and abs(u) < EDGE.wide - 40 and abs(d - EDGE.pad) > 0.5 then
                    run.padN = (run.pad and abs(run.pad - d) < 0.05) and (run.padN or 0) + 1 or 0
                    run.pad = d
                    if run.padN > 20 then EDGE.pad = d; screen() end
                end
                learnEdge(u, v, zoom, run.node)
            end
            local k = LOC.Kind(u, v, clamped)
            if k == "back" and not EDGE.sure then k = nil end
            if k then
                local rows = run.st.rows
                rows[#rows + 1] = { node = run.node, kind = k, u = u, v = v, zoom = zoom, t = now }
                if #rows > 160 then table.remove(rows, 1) end
                -- the place known, every marker tells the direction by itself: the arrow turns with the camera
                local q, s = run.st.fix, run.show
                if q and s and k ~= "top" then
                    local right = k == "back" and (u < 0 and -1 or 1) * (pi - abs(u) / EDGE.k) or atan2(u / q[6], cos(q[5]) + sin(q[5]) * v / q[6])
                    local cn, cw = q[1] - zoom * cos(q[5]) * cos(q[4]), q[2] - zoom * cos(q[5]) * sin(q[4])
                    -- this pin's heading; the arrow follows the MIDDLE of the last few (12-23, the user: "the arrow
                    -- seems to be jittery again"): every pin carries its own small error, so following each reading
                    -- in turn made the arrow step back and forth as the pins took turns
                    local buf = run.yawBuf or {}
                    run.yawBuf = buf
                    buf[#buf + 1] = atan2(run.node[3] - cw, run.node[2] - cn) + right
                    if #buf > LOC.YAW_KEEP then table.remove(buf, 1) end
                    local offs = {}
                    for i = 1, #buf do offs[i] = (buf[i] - s.yaw + pi) % (2 * pi) - pi end
                    table.sort(offs)
                    local off = offs[math.floor((#offs + 1) / 2)]
                    -- small differences are marker wobble (smoothed); a real turn is followed at once
                    s.yaw = s.yaw + off * min(1, dt / (abs(off) > LOC.YAW_TURN and 0.04 or LOC.YAW_TAU))
                end
            end
        end
    end
    run.node = nextPin()
    mine = true
    C_SuperTrack.SetSuperTrackedMapPin(TAXI, run.node[1])
    mine = false
    if not run.job and now - run.solved > 0.18 then
        run.solved = now
        -- (in a fight the game hides your speed: then you run)
        local speed = GetUnitSpeed("player")
        if hidden(speed) or type(speed) ~= "number" then speed = 7 end
        run.job = coroutine.create(function() return LOC.Track(run.st, now, speed) end)
    end
    if run.job then
        slice = debugprofilestop() + 2
        local ok, state = coroutine.resume(run.job)
        if not ok then
            run.job = nil
            error(state, 0)
        elseif coroutine.status(run.job) == "dead" then
            run.job = nil
            finished(state, now)
        end
    end
    glide(now, dt)
end

function LOC.Stop()
    if not run then return end
    run = nil
    driver:Hide()
    giveTracking()
    _G.VoidLocateBusy = nil
end

-- who: "box"; on: shown right now. Works in a dungeon with a live map (GameMaps[key].live) only.
function LOC.Want(who, on)
    wanted[who] = on and true or nil
    local d = J.inside
    local key = d and ns.LiveMaps and ns.LiveOK and ns.LiveOK(d) and ns.LiveMaps[d.name]
    local g = key and ns.GameMaps and ns.GameMaps[key]
    if LOC.blocked and GetTime() - LOC.blocked > 20 then LOC.blocked = nil end   -- the game may have hidden it for a moment only
    local can = g and next(wanted) and not LOC.blocked and not LOC.broken and not (VoidMapDungeonDB and VoidMapDungeonDB.liveOff)
        and TAXI and C_SuperTrack and C_SuperTrack.SetSuperTrackedMapPin and C_Navigation and C_Navigation.GetFrame
    if not can then LOC.Stop() return false end
    if run and run.key == key then return true end
    LOC.Stop()
    listen()
    local north, west = LOC.ToWorld(g, g.crop[1] + g.crop[3] / 2, g.crop[2] + g.crop[3] / 2)
    run = { key = key, g = g, st = { rows = {}, guess = { north, west, g.height or 100 }, focal = 700 }, view = {}, viewAt = 0, allAt = 0,
        turn = 0, solved = 0, state = "none" }
    screen()
    if not driver then
        driver = CreateFrame("Frame")
        driver:SetScript("OnUpdate", function(_, dt)
            if not run then return end
            local ok, err = pcall(step, GetTime(), dt)
            if not ok then
                -- an error here must not cost you your waypoint, or come back every frame
                LOC.broken = true
                LOC.Stop()
                geterrorhandler()(err)
            end
        end)
        for _, e in ipairs({ "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED", "PLAYER_LOGOUT", "CVAR_UPDATE" }) do pcall(driver.RegisterEvent, driver, e) end
        driver:SetScript("OnEvent", function(_, e, name)
            if e == "PLAYER_LOGOUT" then LOC.Stop() return end
            if run and (e ~= "CVAR_UPDATE" or (type(name) == "string" and name:lower() == "camerafov")) then
                -- (a sum still running over several frames is dropped too: it would go on with the spot gone and
                -- index a nil fix, live 12-24 08:26 DungeonRoute.lua:753)
                run.st.rows, run.st.fix, run.job = {}, nil, nil
                screen()
            end
        end)
    end
    driver:Show()
    return true
end

-- where you are: { x, y in tiles of the live map, yaw (0 = north, left turns up), state, age = seconds since measured }
local here = {}
function LOC.Here()
    local s = run and run.show
    if not s then return nil end
    here.key, here.g, here.yaw, here.state = run.key, run.g, s.yaw, run.state
    here.x, here.y = LOC.ToTile(run.g, s.n, s.w)
    here.north, here.west = s.n, s.w
    here.age = GetTime() - (run.lastGood or 0)
    return here
end
function LOC.Running() return run ~= nil end

-- The way to a spot -------------------------------------------------------------------------------
-- One flood over the walkable floor from where you're going (in slices); after that the way from wherever you stand is
-- just downhill, so walking off the line costs nothing. Keeps a step away from walls where it can.
local flood   -- { id, c, dist, job, gx, gy }
local function floorAt(c, tx, ty)
    local W = ns.Canvas._walk
    local x0, y0 = math.floor(tx * c.per) - c.x, math.floor(ty * c.per) - c.y
    for r = 0, 14 do
        local best, bd
        for dy = -r, r do
            for dx = -r, r do
                if (abs(dx) == r or abs(dy) == r) and W.open(c, x0 + dx, y0 + dy) then
                    local d = dx * dx + dy * dy
                    if not bd or d < bd then best, bd = { x0 + dx, y0 + dy }, d end
                end
            end
        end
        if best then return best[1], best[2] end
    end
end
LOC.FloorAt = floorAt
local function spread(f)
    local c, open = f.c, ns.Canvas._walk.open
    local w, dist = c.w, f.dist
    local hn, hp, n = { f.gy * w + f.gx }, { 0 }, 1
    dist[hn[1]] = 0
    local done, count = {}, 0
    while n > 0 do
        local cur, pr = hn[1], hp[1]
        hn[1], hp[1] = hn[n], hp[n]; hn[n], hp[n] = nil, nil; n = n - 1
        local k = 1
        while true do
            local l, m = k * 2, k
            if l <= n and hp[l] < hp[m] then m = l end
            if l + 1 <= n and hp[l + 1] < hp[m] then m = l + 1 end
            if m == k then break end
            hn[m], hn[k], hp[m], hp[k] = hn[k], hn[m], hp[k], hp[m]
            k = m
        end
        if not done[cur] then
            done[cur] = true
            count = count + 1
            if count % 40 == 0 then LOC.slice() end
            local cx, cy = cur % w, math.floor(cur / w)
            for dy = -1, 1 do
                for dx = -1, 1 do
                    local nx, ny = cx + dx, cy + dy
                    if (dx ~= 0 or dy ~= 0) and open(c, nx, ny) and (dx == 0 or dy == 0 or (open(c, nx, cy) and open(c, cx, ny))) then
                        local nb = ny * w + nx
                        local wall = (open(c, nx - 1, ny) and open(c, nx + 1, ny) and open(c, nx, ny - 1) and open(c, nx, ny + 1)) and 1 or 1.8
                        local d = pr + ((dx ~= 0 and dy ~= 0) and 1.4142 or 1) * wall
                        if not done[nb] and (not dist[nb] or d < dist[nb]) then
                            dist[nb] = d
                            n = n + 1
                            local i = n
                            while i > 1 do
                                local p = math.floor(i / 2)
                                if hp[p] <= d then break end
                                hn[i], hp[i] = hn[p], hp[p]
                                i = p
                            end
                            hn[i], hp[i] = nb, d
                        end
                    end
                end
            end
        end
    end
    f.ready = true
end
-- a slice of the flood (the box calls it every frame: a new goal is ready in well under a second)
function LOC.Pump()
    if not (flood and flood.job) or flood.ready or flood.none then return end
    slice = debugprofilestop() + 2
    local ok, err = coroutine.resume(flood.job)
    if not ok then flood.none = true; geterrorhandler()(err) end
end
-- from (tx, ty) to (gx, gy), both in tiles: points { x, y } in tiles and the way's length in yards; nil = still working,
-- false = no way there
function LOC.Way(key, g, tx, ty, gx, gy)
    local W = ns.Canvas and ns.Canvas._walk
    local c = W and W.walkOf(key, g)
    if not c then return false end
    local id = key .. ":" .. math.floor(gx * c.per) .. "," .. math.floor(gy * c.per)
    if not flood or flood.id ~= id then
        local x, y = floorAt(c, gx, gy)
        flood = { id = id, c = c, dist = {}, gx = x, gy = y, none = not x }
        if x then
            local f = flood
            f.job = coroutine.create(function() spread(f) end)
        end
    end
    if flood.none then return false end
    if not flood.ready then
        LOC.Pump()
        if flood.none then return false end
        if not flood.ready then return nil end
    end
    local x, y = floorAt(c, tx, ty)
    if not x then return false end
    local w, dist = c.w, flood.dist
    local at = y * w + x
    if not dist[at] then return false end
    if flood.from == at then
        flood.pts[1][1], flood.pts[1][2] = tx, ty   -- a step within the same cell
        return flood.pts, flood.yards
    end
    -- downhill
    local cells = { { x, y } }
    while dist[at] > 0 and #cells < 12000 do
        local best, bd, bx, by = nil, dist[at], nil, nil
        for dy = -1, 1 do
            for dx = -1, 1 do
                local nx, ny = x + dx, y + dy
                if (dx ~= 0 or dy ~= 0) and nx >= 0 and ny >= 0 and nx < w and ny < c.h then
                    local d = dist[ny * w + nx]
                    if d and d < bd and (dx == 0 or dy == 0 or (W.open(c, nx, y) and W.open(c, x, ny))) then best, bd, bx, by = ny * w + nx, d, nx, ny end
                end
            end
        end
        if not best then break end
        at, x, y = best, bx, by
        cells[#cells + 1] = { x, y }
    end
    -- straight where nothing is in the way
    local pts, k, yards = { { tx, ty } }, 1, 0
    while k < #cells do
        local j = k + 1
        while j < #cells and j - k < 60 and W.clear(c, cells[k][1], cells[k][2], cells[j + 1][1], cells[j + 1][2]) do j = j + 1 end
        pts[#pts + 1] = { (c.x + cells[j][1] + 0.5) / c.per, (c.y + cells[j][2] + 0.5) / c.per }
        k = j
    end
    for i = 2, #pts do yards = yards + sqrt((pts[i][1] - pts[i - 1][1]) ^ 2 + (pts[i][2] - pts[i - 1][2]) ^ 2) * YARDS end
    local px, py = floorAt(c, tx, ty)
    flood.from, flood.pts, flood.yards = py * w + px, pts, yards
    return pts, yards
end
end
