----------------------------------------------------------------------
-- Reserve.lua — soft reserve for WoW Forever raids and dungeons.
--
-- The user, 2026-11-13: a guildie's Classic add-on "where when people raid, they can request what
-- they want to roll on ... to stop people from just grabbing shit that doesn't belong to them,
-- like a tank rolling on a DPS weapon". That's soft reserve (softres.it + Gargul in Classic).
-- Decisions (the user, 2026-11-13): it lives in VoidDungeon; softres.it lists can be imported;
-- an item that doesn't fit the player is flagged and the leader decides.
--
--   * The leader (or an assistant) opens reserves: 1-3 per person. Everyone with VoidDungeon
--     reserves from the Loot tab (right-click an item: main spec or off spec); anyone else
--     whispers the leader "!sr [item]"; a softres.it list can be pasted in.
--   * Fit: each player's own client checks the item against the game's own tooltip (red text =
--     can't use it: armor type, weapon skill, class) and sends that along. No class tables of ours.
--   * Loot: when an item comes up for a roll, everyone sees who reserved it ("press Need" for you,
--     "Greed or pass" for the rest); the leader can call out in group chat anyone who presses
--     Need on an item others reserved. With master loot (if Forever's servers allow it: asked
--     live) the master looter rolls an item among its reservers, main spec first, and gives it.
--   * Gold never comes into it (Forever bans gold-bid raids).
--
-- Addon messages (prefix VDSR, group channel), kept short:
--   S|id|max            leader: reserves are open (or changed)
--   X|id                leader: closed
--   R|id|CLASS|items    a player's whole reserve list (items = 12345m1,23456o0: id, m/o spec, fit 1/0/u)
--   L|id|name|CLASS|items|src   leader: someone's list (whispered / imported), or the list again
--   Q|id                asks the leader for the whole list (after a /reload or joining late)
----------------------------------------------------------------------
-- Borders are one screen pixel (tools/cmd/pixelfix, 2026-11-09). WoW snaps each border
-- piece to the pixel grid, and a thin line on a fractional position can snap to 0 px: a side
-- of a box vanishes. VoidPX() asks for one real pixel, and the hook below (installed once, by
-- the first Void addon loaded) turns snapping off on the edges of flat WHITE8X8 borders, like
-- Blizzard's NineSliceUtil.DisableSharpening, so a 1 px line always covers a pixel. It also
-- moves the border 1/8 px up-left: a side sitting exactly on a pixel's middle (a box centred
-- in an odd-width window) covered no pixel and vanished (2026-11-12).
if (select(2, ...) or {}).dungeonOff then return end   -- VoidMap Dungeon/Gate.lua: retail, or the old VoidDungeon addon is still running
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
local J = ns.J
local R = {}
ns.Reserve = R
J.Reserve = R

local PREFIX = "VDSR"
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end

local function cdb()
    VoidMapDungeonCharDB = VoidMapDungeonCharDB or {}
    return VoidMapDungeonCharDB
end
function R:Session() return cdb().sr end

local function realm() return GetNormalizedRealmName and GetNormalizedRealmName() or "" end
-- Names. On WoW Forever everyone is "First Surname": UnitName gives the surname where a realm would be, and chat lines
-- and addon messages say "First Surname" with a space (VoidNet, measured). So a name from anywhere is looked up among
-- the people in the group first: by both parts, else by the first name when only one member has it. The key everything
-- is stored under is "First-Surname". (Before 2026-12-18 a spaced name got the hidden realm glued on and matched nobody.)
local function parts(name)
    local a, b = name:match("^([^%s%-]+)[%s%-]+([^%s%-]+)")
    return a or name, b
end
local function eachMember(fn)
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    local raid = IsInRaid()
    if not raid or n == 0 then fn("player") end
    for i = 1, raid and n or n - 1 do fn((raid and "raid" or "party") .. i) end
end
-- { unit, first, last, key, twin = another member has the same first name }, or nil
local function find(name)
    if type(name) ~= "string" or name == "" or (issecretvalue and issecretvalue(name)) then return nil end
    local a, b = parts(name)
    if b == realm() then b = nil end   -- a softres.it list: only a first name was known
    a, b = a:lower(), b and b:lower()
    local exact, byFirst, n = nil, nil, 0
    eachMember(function(unit)
        local f, l = UnitName(unit)
        if type(f) ~= "string" or (issecretvalue and issecretvalue(f)) then return end
        if l == "" then l = nil end
        if f:lower() ~= a then return end
        n = n + 1
        local e = { unit = unit, first = f, last = l, key = f .. "-" .. (l or realm()) }
        byFirst = e
        if b and l and l:lower() == b then exact = e end
    end)
    local e = exact or (not b and n == 1 and byFirst) or nil
    if e then e.twin = n > 1 end
    return e
end
R.Find = find
local function key(name)
    if not name or name == "" then return nil end
    local e = find(name)
    if e then return e.key end
    local n, r = parts(name)
    if n:byte(1) and n:byte(1) < 128 then n = n:sub(1, 1):upper() .. n:sub(2):lower() end
    return n .. "-" .. (r or realm())
end
local function me()
    local n, r = UnitFullName("player")
    return n .. "-" .. (r and r ~= "" and r or realm())
end
-- what people are called on screen, and in a roll: the first name, with the surname when two in the group share it
local function short(name)
    local e = find(name)
    if e then return e.twin and e.last and (e.first .. " " .. e.last) or e.first end
    return Ambiguate and Ambiguate(name or "?", "short") or name
end
R.short = short

local function changed()
    if ns.Side and ns.Side.Refresh then ns.Side:Refresh() end
    if R.Loot and R.Loot.Paint then R.Loot:Paint() end
    if R.Loot and R.Loot.Watch then R.Loot:Watch() end
end

local function count(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end
R.count = count

----------------------------------------------------------------------
-- Sending
----------------------------------------------------------------------
-- nil unless someone else is really in the group. After a layer hop's guest leaves, Forever keeps IsInGroup() true
-- with 1 member for a while; a PARTY message then gets "You aren't in a party." (VoidDev noParty probe, 12-14..12-16:
-- every VoidMap record was "grouped: true, 1 in group", the "Q|" ask 3 s after joining).
local function groupChannel()
    if (GetNumGroupMembers and GetNumGroupMembers() or 0) < 2 then return nil end
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
end
R.groupChannel = groupChannel

local GROUP_CHAN = { PARTY = true, RAID = true, INSTANCE_CHAT = true }
local queue, busy = {}, false
local function pump()
    local m = table.remove(queue, 1)
    if not m then busy = false; return end
    -- queued group messages wait 0.2 s each: the group may be gone (or shrunk to 1) by now
    if GROUP_CHAN[m[2]] then m[2] = groupChannel() end
    if m[2] then pcall(C_ChatInfo.SendAddonMessage, PREFIX, m[1], m[2], m[3]) end
    C_Timer.After(0.2, pump)
end
local function send(msg, chan, target)
    chan = chan or groupChannel()
    if not chan then return end
    queue[#queue + 1] = { msg, chan, target }
    if not busy then busy = true; pump() end
end

-- a visible line in group chat (announcements the leader asked for)
local function say(text)
    local chan = groupChannel()
    if chan then SendChatMessage(text, chan) else J:Print(text) end
end

local function isLeader()
    if not IsInGroup() then return true end
    return UnitIsGroupLeader("player") or (IsInRaid() and UnitIsGroupAssistant("player")) or false
end
R.isLeader = isLeader
function R:IAmLeader()
    local s = self:Session()
    return s and s.leader == me() or false
end

----------------------------------------------------------------------
-- Items: encode / decode, fit
----------------------------------------------------------------------
local function encode(items)
    local t = {}
    for id, it in pairs(items or {}) do
        t[#t + 1] = id .. (it.spec == "os" and "o" or "m") .. (it.fit == true and "1" or it.fit == false and "0" or "u")
    end
    table.sort(t)
    return table.concat(t, ",")
end
local function decode(s)
    local out = {}
    for id, sp, fit in (s or ""):gmatch("(%d+)([mo])([01u])") do
        local f   -- ("0" and false) or nil would be nil: "can't use" got lost (Sol review)
        if fit == "1" then f = true elseif fit == "0" then f = false end
        out[tonumber(id)] = { spec = sp == "o" and "os" or "ms", fit = f }
    end
    return out
end

-- Can I use it? The game's own tooltip: a red line or red right-hand text (armor type, weapon
-- skill not learned, class, level) = no. nil = the tooltip isn't loaded yet.
local function isRed(c)
    return c and type(c.r) == "number" and not (issecretvalue and issecretvalue(c.r))
        and c.r > 0.9 and c.g < 0.25 and c.b < 0.25
end
function R:FitsMe(id)
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
    local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
    if not (ok and data and data.lines and #data.lines > 1) then return nil end
    for _, line in ipairs(data.lines) do
        if isRed(line.leftColor) or isRed(line.rightColor) then return false end
    end
    return true
end

----------------------------------------------------------------------
-- The session
----------------------------------------------------------------------
local function entry(s, name, class, src)
    local e = s.list[name]
    local first, last = parts(name)
    local one = last and last ~= realm() and find(first)   -- nil when two in the group share that first name
    if not e and one and one.key == name and s.list[first .. "-" .. realm()] then
        e = s.list[first .. "-" .. realm()]
        s.list[first .. "-" .. realm()] = nil
        s.list[name] = e
    end
    if not e then
        e = { class = class, items = {}, src = src or "addon" }
        s.list[name] = e
    end
    if class and class ~= "" and class ~= "?" then e.class = class end
    if src then e.src = src end
    return e
end

function R:Start(max)
    if not isLeader() then
        J:Print("Only the group leader or a raid assistant can open reserves.")
        return
    end
    local d = cdb()
    d.sr = { id = tostring(time()), leader = me(), max = max or 2, list = {}, callout = true }
    send(("S|%s|%d"):format(d.sr.id, d.sr.max))
    if IsInGroup() then
        say(("Soft reserve is open: %d per person. With VoidMap: right-click an item on its Loot tab. Without it: whisper me !sr [item link] (add os for off spec)."):format(d.sr.max))
    end
    changed()
end

function R:SetMax(max)
    local s = self:Session()
    if not (s and self:IAmLeader()) then return end
    s.max = max
    send(("S|%s|%d"):format(s.id, s.max))
    changed()
end

function R:Close()
    local s = self:Session()
    if not s then return end
    if self:IAmLeader() then send("X|" .. s.id) end
    cdb().sr = nil
    changed()
end

-- My own reserve: spec "ms" / "os", or nil to remove it.
function R:Set(id, spec)
    local s = self:Session()
    if not s then
        J:Print("No reserve is open. The group leader opens one on VoidMap's dungeon Reserve tab.")
        return
    end
    local e = entry(s, me(), select(2, UnitClass("player")), "addon")
    if spec then
        if not e.items[id] and count(e.items) >= (s.max or 1) then
            J:Print(("You've used all %d of your reserves: remove one first (right-click it again)."):format(s.max or 1))
            return
        end
        e.items[id] = { spec = spec, fit = self:FitsMe(id) }
        if e.items[id].fit == false then
            local _, link = C_Item.GetItemInfo(id)
            J:Print((link or ("item " .. id)) .. ": the game says you can't use it (yet). Reserved anyway; your leader sees that.")
        end
    else
        e.items[id] = nil
    end
    send(("R|%s|%s|%s"):format(s.id, e.class or "?", encode(e.items)))
    changed()
end

-- Who reserved an item: { { name, spec, fit, src, class }, ... } main spec first, then by name.
function R:Who(id)
    local s = self:Session()
    local out = {}
    if not (s and id) then return out end
    for name, e in pairs(s.list) do
        local it = e.items[id]
        if it then out[#out + 1] = { name = name, spec = it.spec, fit = it.fit, src = e.src, class = e.class } end
    end
    table.sort(out, function(a, b)
        if a.spec ~= b.spec then return a.spec == "ms" end
        return a.name < b.name
    end)
    return out
end
function R:Mine(id)
    local s = self:Session()
    local e = s and s.list[me()]
    return e and e.items[id] or nil
end

-- in my group right now (by full name)
local function inGroup(name)
    if find(name) then return true end
    local u = short(name)
    return UnitInParty(u) or UnitInRaid(u) or name == me()
end

-- "A (MS), B (OS, can't use)"
function R:WhoText(id, onlyHere)
    local parts = {}
    for _, w in ipairs(self:Who(id)) do
        if not onlyHere or inGroup(w.name) then
            local bits = { w.spec == "os" and "OS" or "MS" }
            if w.fit == false then bits[#bits + 1] = "|cffff6060can't use|r" end
            parts[#parts + 1] = short(w.name) .. " (" .. table.concat(bits, ", ") .. ")"
        end
    end
    return table.concat(parts, ", "), #parts
end

-- Right-hand tag for a Loot-tab row: "|cff33ff33SR 2|r" (+ a star when it's yours)
function R:Tag(id)
    local s = self:Session()
    if not s then return "" end
    local n = #self:Who(id)
    local mine = self:Mine(id)
    if n == 0 then return "" end
    return (mine and "|cffffd200*|r" or "") .. "|cff33ff33SR " .. n .. "|r  "
end

----------------------------------------------------------------------
-- Receiving
----------------------------------------------------------------------
local function fromLeader(s, sender) return s and sender == s.leader end

-- in my group, and its leader or a raid assistant: only they open / close reserves (Sol review: an
-- addon whisper from outside the group could replace the session)
local function memberOf(sender)
    if find(sender) then return true end
    local u = short(sender)
    return UnitInParty(u) or UnitInRaid(u) or false
end
local function canLead(sender)
    local e = find(sender)
    local u = e and e.unit or short(sender)
    return memberOf(sender) and (UnitIsGroupLeader(u) or (IsInRaid() and UnitIsGroupAssistant(u))) or false
end

local function handle(msg, sender, raw)
    raw = raw or sender   -- whispers back go to the name as the game gave it
    local kind, a, b, c, d, e = strsplit("|", msg)
    local d0 = cdb()
    local s = d0.sr
    if kind ~= "Q" and not memberOf(sender) then return end
    if kind == "N" or kind == "P" or kind == "E" then R.Loot:OnMsg(kind, sender, a, b, c, d, e) return end
    if kind == "S" then
        if not canLead(sender) then return end
        local max = tonumber(b) or 2
        if not s or s.id ~= a then
            d0.sr = { id = a, leader = sender, max = max, list = {} }
            J:Print(("%s opened soft reserve: %d per person. Right-click an item on the Loot tab to reserve it."):format(short(sender), max))
            send("Q|" .. a)
        else
            s.max, s.leader = max, sender
        end
    elseif kind == "X" then
        if s and s.id == a and fromLeader(s, sender) then
            d0.sr = nil
            J:Print(short(sender) .. " closed soft reserve.")
        end
    elseif kind == "R" then
        if s and s.id == a and sender ~= me() then
            local en = entry(s, sender, b, "addon")
            en.items = decode(c)
            if R:IAmLeader() and count(en.items) > (s.max or 1) then
                J:Print(("%s reserved %d items (limit %d)."):format(short(sender), count(en.items), s.max or 1))
            end
        end
    elseif kind == "L" then
        if s and s.id == a and fromLeader(s, sender) and b then
            if b == me() then
                -- what the leader has for me (a softres.it list, a whisper, "!sr clear", a spec
                -- change) is my list: so my next change neither wipes nor brings back anything (Sol)
                local mine = entry(s, me(), select(2, UnitClass("player")), "addon")
                mine.items = decode(d)
            else
                local en = entry(s, b, c, e)
                en.items = decode(d)
                if not next(en.items) then s.list[b] = nil end
            end
        end
    elseif kind == "Q" then
        -- "Q|?" = someone who joined late asks whether a reserve is open; an old id (a reserve
        -- saved from another night) gets the current one too (Sol review)
        if s and R:IAmLeader() and memberOf(sender) then
            send(("S|%s|%d"):format(s.id, s.max), "WHISPER", raw)
            for name, en in pairs(s.list) do
                send(("L|%s|%s|%s|%s|%s"):format(s.id, name, en.class or "?", encode(en.items), en.src or "addon"), "WHISPER", raw)
            end
        end
    end
    changed()
end

-- the leader passes on a list that didn't come from the player's own add-on
local function relay(s, name)
    local en = s.list[name]
    send(("L|%s|%s|%s|%s|%s"):format(s.id, name, en and en.class or "?", en and encode(en.items) or "", en and en.src or "addon"))
end

----------------------------------------------------------------------
-- Whispers to the leader: "!sr [item]" (os = off spec), "!sr clear", "!sr" = what I have
----------------------------------------------------------------------
local function whisper(msg, sender)
    local s = R:Session()
    if not (s and R:IAmLeader()) then return end
    local body = msg:match("^%s*!sr(.*)$")
    if not body then return end
    local who = key(sender)
    local found = find(who)
    local unit = found and found.unit or short(who)
    local class = (UnitExists(unit) and select(2, UnitClass(unit))) or (s.list[who] and s.list[who].class) or "?"
    local e = entry(s, who, class, "whisper")
    if body:lower():find("clear", 1, true) then
        e.items = {}
    else
        local spec = (" " .. body:lower() .. " "):find("[^%a]os[^%a]") and "os" or "ms"
        for id in body:gmatch("|Hitem:(%d+)") do
            id = tonumber(id)
            if e.items[id] or count(e.items) < (s.max or 1) then
                e.items[id] = { spec = spec }
            end
        end
    end
    relay(s, who)
    local parts = {}
    for id, it in pairs(e.items) do
        local _, link = C_Item.GetItemInfo(id)
        parts[#parts + 1] = (link or ("item " .. id)) .. (it.spec == "os" and " (off spec)" or "")
    end
    local reply = #parts > 0 and ("Your reserves (%d/%d): %s"):format(#parts, s.max or 1, table.concat(parts, ", "))
        or ("No reserves. Whisper !sr [item link] (up to %d; add os for off spec)."):format(s.max or 1)
    if #reply > 250 then reply = ("Your reserves: %d of %d."):format(#parts, s.max or 1) end
    SendChatMessage(reply, "WHISPER", nil, sender)
    changed()
end

----------------------------------------------------------------------
-- softres.it import (the leader): its "Gargul export" (Base64 -> zlib -> JSON, decoded by the
-- game's own C_EncodingUtil) or its older CSV (header ItemId,Name,Class,Note,Plus). Format
-- checked 2026-11-13 against softres.it's open-source importer.
----------------------------------------------------------------------
local function classToken(c)
    c = (c or ""):upper():gsub("%s+", "")
    return c ~= "" and c or "?"
end

function R:Import(text)
    text = strtrim(text or "")
    if text == "" then return nil, "Paste the export from softres.it first." end
    local s = self:Session()
    if not s then
        if not isLeader() then return nil, "Only the group leader or a raid assistant can do that." end
        self:Start(2)
        s = self:Session()
    end
    local got = {}
    if text:find(",", 1, true) then
        local cols
        for line in text:gmatch("[^\r\n]+") do
            local seg = { strsplit(",", line) }
            if not cols then
                cols = {}
                for i, v in ipairs(seg) do cols[strtrim(v)] = i end
            else
                local id = tonumber(seg[cols.ItemId or 0] or "")
                local name = strtrim(seg[cols.Name or 0] or "")
                if id and id > 0 and name ~= "" then
                    got[#got + 1] = { name = key(name), class = classToken(seg[cols.Class or 0]), id = id }
                end
            end
        end
    else
        local E = C_EncodingUtil
        if not (E and E.DecodeBase64 and E.DecompressString and E.DeserializeJSON) then
            return nil, "This game client can't read that export; use softres.it's CSV export instead."
        end
        local zlib = (Enum.CompressionMethod and Enum.CompressionMethod.Zlib) or 1
        local ok, data = pcall(function()
            return E.DeserializeJSON(E.DecompressString(E.DecodeBase64(text), zlib))
        end)
        if not (ok and type(data) == "table" and type(data.softreserves) == "table") then
            return nil, "That isn't a softres.it export. On softres.it, click the Gargul export button and paste all of it."
        end
        for _, sr in pairs(data.softreserves) do
            if type(sr) == "table" and type(sr.items) == "table" and sr.name then
                for _, it in pairs(sr.items) do
                    local id = type(it) == "table" and tonumber(it.id) or tonumber(it)
                    if id and id > 0 then got[#got + 1] = { name = key(sr.name), class = classToken(sr.class), id = id } end
                end
            end
        end
    end
    if #got == 0 then return nil, "No reserves found in that text." end
    local people = {}
    for _, g in ipairs(got) do
        local e = entry(s, g.name, g.class, (s.list[g.name] and s.list[g.name].src == "addon") and "addon" or "softres")
        if not e.items[g.id] then e.items[g.id] = { spec = "ms" } end
        people[g.name] = true
    end
    for name in pairs(people) do relay(s, name) end
    changed()
    return #got, count(people)
end

----------------------------------------------------------------------
-- Loot
----------------------------------------------------------------------
local function idOf(link) return link and tonumber(link:match("|Hitem:(%d+)")) end
R.idOf = idOf
-- the item and its random suffix ("of the Owl" / "of the Bear" share an id): the item string up
-- to the suffix
local function linkKey(link)
    local str = link and link:match("|H(item:[^|]+)|h")
    if not str then return nil end
    local f = { strsplit(":", str) }
    return table.concat(f, ":", 1, math.min(#f, 8))
end

-- "A, B, C +4": names joined, cut to fit a chat line (255 characters) with room for `room` more
local function capped(names, room)
    local out, len = {}, 0
    for i, n in ipairs(names) do
        if len + #n + 2 > 250 - (room or 0) then
            return table.concat(out, ", ") .. " +" .. (#names - i + 1)
        end
        out[#out + 1] = n
        len = len + #n + 2
    end
    return table.concat(out, ", ")
end
R.capped = capped

-- "%s has selected Need for: %s" -> a pattern (the game's own string, so it works in any language)
local function pattern(fmt)
    if not fmt then return nil end
    fmt = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    fmt = fmt:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    return "^" .. fmt .. "$"
end
local NEED = pattern(LOOT_ROLL_NEED or "%s has selected Need for: %s")
local ROLL = pattern(RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)")

local calledOut = {}   -- [rollKey] = true: one call-out per player and item

local function onRollStart(rollID)
    local s = R:Session()
    if not s then return end
    local link = GetLootRollItemLink and GetLootRollItemLink(rollID)
    local id = idOf(link)
    if not id then return end
    local text, n = R:WhoText(id, true)
    if n == 0 then return end
    if R:Mine(id) then
        J:Print("|cff33ff33You reserved " .. link .. ": press Need.|r" .. (n > 1 and (" Also reserved by: " .. text) or ""))
    else
        J:Print(link .. " is reserved by " .. text .. ": Greed or pass.")
    end
    if R:IAmLeader() and s.callout ~= false then
        local line = ("SR %s: %s. Only they press Need."):format(link, (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
        if #line > 250 then line = ("SR %s: reserved by %d players. Only they press Need."):format(link, n) end
        say(line)
    end
end

local function onLootMsg(msg)
    local s = R:Session()
    if not (s and NEED and R:IAmLeader()) then return end
    local who, link = msg:match(NEED)
    local id = idOf(link)
    if not (who and id) then return end
    local list = R:Who(id)
    local here, reserved = 0, false
    for _, w in ipairs(list) do
        if inGroup(w.name) then here = here + 1 end
        if short(w.name) == short(who) then reserved = true end
    end
    if here == 0 or reserved then return end
    local k = who .. "|" .. id
    if calledOut[k] then return end
    calledOut[k] = true
    local text = R:WhoText(id, true):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    J:Print(("|cffff8040%s pressed Need on %s, reserved by %s.|r"):format(who, link, text))
    if s.callout ~= false then
        local names = {}
        for _, w in ipairs(list) do if inGroup(w.name) then names[#names + 1] = short(w.name) end end
        say(("%s is soft reserved by %s. %s, please pass."):format(link, capped(names, #link + #who + 40), who))
    end
end

-- Master loot: { { slot, link, id }, ... } while the loot window is open and I'm the master looter
R.ml = nil
----------------------------------------------------------------------
-- Loot rolls (the user, 2026-12-18, in a raid: "when something drops that they can just click and it pops up in the raid
-- ... that says what to roll for, and then other people that have it will have a button to just click roll"; "it's always
-- 1 to 100"; "some do master loot, off loot, +1 ... so that can be set within this also for the raid leader").
--   * The one who runs the loot (leader, assistant or master looter) has a window with what dropped; one click calls the
--     roll: a raid warning for everyone, and a box with roll buttons for everyone with VoidMap.
--   * Who wins, in this order: reservers only (soft reserve), main spec over off spec, fewest +1, highest roll; a tie
--     rolls again. Rolls come from the game's own "X rolls N (1-100)" line, so they can't be made up.
--   * Off spec: the box's button says so to the runner; without VoidMap, /roll 99 means off spec.
--   * Nothing is ever rolled, passed or given by itself.
-- Addon messages: N|rid|itemstring|secs|flags|names  a roll starts (flags m = main over off spec, names = who may roll)
--                 P|rid|m / o / p                    my answer: main spec, off spec, pass
--                 E|rid|winner|roll                  it's over
-- 2026-12-19 (the user: "how we could make it better, more seamless"; ideas from what other loot addons do):
--   * the box also opens when ANY leader calls a roll in chat (RL:OnChat), with or without an addon of their own;
--   * it shows what you wear there and whether the item beats it (RL:Compare, VoidGear's score);
--   * a won item goes into the trade window when the winner opens a trade (RL:OnTrade), with a warning before the
--     game's trade time runs out; on Forever the master looter may get everything straight into the bags (a guide says
--     so, another addon says the corpse works too), so both ways are there: Give (corpse) and Trade (bags);
--   * Roll all runs every drop in turn, and one chat line says when 5 seconds are left.
----------------------------------------------------------------------
local RL = { items = {}, queue = {} }
R.Loot = RL

local DEFAULT_RULES = { msos = true, plus = 0, secs = 20, auto = true, last5 = true }
function RL:Rules()
    local d = cdb()
    d.rollRules = d.rollRules or {}
    for k, v in pairs(DEFAULT_RULES) do if d.rollRules[k] == nil then d.rollRules[k] = v end end
    return d.rollRules
end
function RL:RuleText()
    local r = self:Rules()
    local t = { r.msos and "Main spec over off spec" or "Highest roll wins" }
    if r.plus > 0 then t[#t + 1] = "+" .. r.plus end
    local s = R:Session()
    if s then t[#t + 1] = (s.max or 1) .. " soft reserve" .. ((s.max or 1) > 1 and "s" or "") end
    return table.concat(t, ", ")
end

-- main-spec items won on open rolls: { ["First-Surname"] = n }, for this group (gone when you leave it). Read and
-- changed by name through RL:Won / RL:AddWin: a second Bob joining mustn't lose the first one's count.
local function wins()
    local d = cdb()
    d.wins = d.wins or {}
    return d.wins
end
RL.wins = wins
function RL:Won(name) return wins()[key(name)] or 0 end
function RL:AddWin(name, by)
    local k = key(name)
    local n = (wins()[k] or 0) + by
    wins()[k] = n > 0 and n or nil
end
-- "+1": every win counts. "+2": the first one is free, and so on.
local function counted(name)
    local plus = RL:Rules().plus
    if plus <= 0 then return 0 end
    return math.max(0, RL:Won(name) - (plus - 1))
end

local function iAmMasterLooter()
    if not (C_PartyInfo and C_PartyInfo.GetLootMethod and Enum.LootMethod) then return false end
    local method, party, raid = C_PartyInfo.GetLootMethod()
    if method ~= Enum.LootMethod.Masterlooter then return false end
    if party == 0 then return true end
    if raid and UnitIsUnit("raid" .. raid, "player") then return true end
    return false
end
R.iAmMasterLooter = iAmMasterLooter
function RL:CanRun() return isLeader() or iAmMasterLooter() end

-- a hard-reserved item: nobody rolls. { [id] = short name, or true for "the leader decides" }
local function hard()
    local d = cdb()
    d.hardRes = d.hardRes or {}
    return d.hardRes
end
RL.hard = hard

local function onLootOpened()
    R.ml = nil
    local ml = iAmMasterLooter()
    local method = C_PartyInfo and C_PartyInfo.GetLootMethod and C_PartyInfo.GetLootMethod()
    -- free for all: the leader picks it up and rolls it out. With group loot the game's own boxes do the job.
    -- Raids only: in a small group the leader's every green opened the window.
    local ffa = not ml and IsInRaid() and isLeader() and Enum.LootMethod and method == Enum.LootMethod.Freeforall
    if not (ml or ffa) then return end
    local list, new = {}, false
    for slot = 1, GetNumLootItems() do
        local link = GetLootSlotLink(slot)
        local _, _, _, _, q = GetLootSlotInfo(slot)
        if link and (q or 0) >= (GetLootThreshold and GetLootThreshold() or 2) then
            local m = { slot = slot, link = link, id = idOf(link), key = linkKey(link) }
            list[#list + 1] = m
            -- the same corpse opened again isn't a second drop
            local src = GetLootSourceInfo and GetLootSourceInfo(slot)
            if type(src) ~= "string" or (issecretvalue and issecretvalue(src)) then src = "?" end
            if RL:Add(link, src .. ":" .. slot .. ":" .. tostring(m.key), slot) then new = true end
        end
    end
    if ml and #list > 0 then R.ml = list end
    if new and RL:Rules().auto then RL:Open() end
    changed()
end

-- an item on the runner's list; nil when it was there already (then only its slot is refreshed)
function RL:Add(link, uid, slot)
    local id = idOf(link)
    if not id then return nil end
    for _, it in ipairs(self.items) do
        if uid and it.uid == uid then it.slot = slot; return nil end
    end
    local it = { id = id, link = link, key = linkKey(link), slot = slot, uid = uid }
    self.items[#self.items + 1] = it
    while #self.items > 30 do table.remove(self.items, 1) end
    return it
end

R.rolling = nil
-- everyone who rolled, best first by the rules above
function RL:Ranking(r)
    local msos, out = self:Rules().msos, {}
    for name, v in pairs(r.rolls) do
        local w = r.eligible and r.eligible[name]
        local spec = w and w.spec or r.spec[name] or "ms"
        out[#out + 1] = { name = name, roll = v, spec = spec, off = (r.reserved or msos) and spec == "os" and 1 or 0,
            plus = r.reserved and 0 or counted(name) }
    end
    table.sort(out, function(a, b)
        if a.off ~= b.off then return a.off < b.off end
        if a.plus ~= b.plus then return a.plus < b.plus end
        if a.roll ~= b.roll then return a.roll > b.roll end
        return a.name < b.name
    end)
    return out
end

-- a raid warning when you may send one, else group chat
local function shout(text)
    local chan = groupChannel()
    if chan == "RAID" and isLeader() then SendChatMessage(text, "RAID_WARNING") else say(text) end
end

-- each roll's own timer finishes only that roll (a second roll started early mustn't be cut short
-- by the first one's timer); a tie at the top rolls again among the tied (Sol review)
local function finishRoll(r)
    if not r or r ~= R.rolling or r.done then return end
    r.done = true
    local list = RL:Ranking(r)
    local best, tied = list[1], {}
    for _, x in ipairs(list) do
        if x.off == best.off and x.plus == best.plus and x.roll == best.roll then tied[#tied + 1] = x.name end
    end
    local it = r.item
    if #tied > 1 then
        local again = {}
        for _, n in ipairs(tied) do again[n] = (r.eligible and r.eligible[n]) or { spec = r.spec[n] or "ms" } end
        say(("Tie for %s: %s. Roll again."):format(r.link, capped(tied, #r.link + 30)))
        R:Roll({ link = r.link, id = r.id, slot = r.slot, key = r.key, item = it, reserved = r.reserved }, again)
        return
    elseif best then
        r.winner = best.name
        local why = best.off == 1 and ", off spec" or ""
        if best.spec == "ms" and not r.reserved then
            RL:AddWin(best.name, 1)
            if it then it.plusTo = best.name end
            if RL:Rules().plus > 0 then why = why .. (", now +%d"):format(RL:Won(best.name)) end
        end
        say(("%s goes to %s (rolled %d%s)."):format(r.link, best.name, best.roll, why))
    else
        say(("Nobody rolled for %s."):format(r.link))
    end
    if it then
        it.state, it.winner, it.roll, it.spec = "done", r.winner, best and best.roll, best and best.spec
        it.to = r.winner and key(r.winner) or nil   -- by both names: the trade is matched on it, also after a /reload
    end
    send(("E|%s|%s|%s"):format(r.rid, r.winner or "", best and best.roll or ""))
    RL:PopupDone(r.rid, r.winner, best and best.roll)
    changed()
    RL:Next()
end

local rollCount = 0
-- only: { [short name] = { spec } } to roll among (a tie), else the item's reservers in the group
function R:Roll(entryML, only)
    local eligible, reserved = only, entryML.reserved or false
    if not eligible then
        for _, w in ipairs(self:Who(entryML.id)) do
            if inGroup(w.name) then
                eligible = eligible or {}
                eligible[short(w.name)] = w
                reserved = true
            end
        end
    end
    local rules = RL:Rules()
    local text, names = nil, {}
    if eligible then
        local shown = {}
        for n, w in pairs(eligible) do
            shown[#shown + 1] = n .. (w.spec == "os" and " (OS)" or "")
            names[#names + 1] = n
        end
        table.sort(shown)
        table.sort(names)
        text = reserved and ("Roll for %s, reserved by %s: /roll now (main spec wins over off spec)."):format(entryML.link, capped(shown, #entryML.link + 75))
            or ("Roll for %s: %s, /roll now."):format(entryML.link, capped(shown, #entryML.link + 40))
    else
        text = ("Roll for %s: /roll now, %d seconds."):format(entryML.link, rules.secs)
        local more = (rules.msos and " Off spec: /roll 99." or "") .. (rules.plus > 0 and (" +%d counts."):format(rules.plus) or "")
        if #text + #more <= 250 then text = text .. more end
    end
    rollCount = rollCount + 1
    local r = { link = entryML.link, id = entryML.id, key = entryML.key or linkKey(entryML.link), slot = entryML.slot,
        item = entryML.item, reserved = reserved, rid = rollCount .. "-" .. (time() % 100000),
        eligible = eligible, rolls = {}, spec = {}, passed = {}, ends = GetTime() + rules.secs }
    self.rolling = r
    if r.item then r.item.state, r.item.winner = "rolling", nil end
    shout(text)
    local list = table.concat(names, ",")
    if #list > 120 then list = "*" end   -- too long to send: each client asks its own copy of the reserves
    local str = tostring(entryML.link):match("|H(item:[^|]+)|h") or ("item:" .. tostring(entryML.id))
    local over = rules.msos or reserved
    send(("N|%s|%s|%d|%s|%s"):format(r.rid, str:sub(1, 90), rules.secs, over and "m" or "-", list))
    RL:Popup({ rid = r.rid, link = r.link, id = r.id, secs = rules.secs, msos = over, names = eligible and list or "" })
    C_Timer.After(rules.secs, function() finishRoll(r) end)
    if rules.last5 and rules.secs >= 15 then
        C_Timer.After(rules.secs - 5, function()
            if r == R.rolling and not r.done then say(("5 seconds left to roll for %s."):format(r.link)) end
        end)
    end
    changed()
end

-- everyone who may roll has answered: no need to wait for the clock
local function allIn(r)
    if not r.eligible then return false end
    for n in pairs(r.eligible) do if not (r.rolls[n] or r.passed[n]) then return false end end
    return true
end

function RL:OnAnswer(r, who, what)
    if what == "p" then r.passed[who], r.rolls[who] = true, nil
    elseif what == "o" then r.spec[who] = "os"
    elseif what == "m" then r.spec[who] = "ms" end
    if allIn(r) then finishRoll(r) end
    changed()
end

local function onSystem(msg)
    if not ROLL or (issecretvalue and issecretvalue(msg)) or type(msg) ~= "string" then return end
    local who, roll, lo, hi = msg:match(ROLL)
    roll, lo, hi = tonumber(roll), tonumber(lo), tonumber(hi)
    if not (who and roll and lo == 1) then return end
    who = short(who)
    local called = RL.pop and RL.pop.o and RL.pop.o.chat and RL.pop.o.osMax
    if hi == 100 or hi == 99 or hi == called then RL:PopupRoll(who, roll, hi) end
    if hi ~= 100 and hi ~= 99 then return end
    local r = R.rolling
    if not r or r.done then return end
    if r.eligible and not r.eligible[who] then return end
    if r.rolls[who] then return end
    r.rolls[who], r.passed[who] = roll, nil
    if hi == 99 and not r.spec[who] then r.spec[who] = "os" end
    if allIn(r) then C_Timer.After(1, function() finishRoll(r) end) end
    changed()
end

function R:Give(it)
    local r = it or self.rolling
    if not (r and r.winner and r.slot) then return end
    -- the loot window must still be open on that item, in that slot (another corpse's loot can
    -- sit in the same slot: Sol review)
    local slot
    if self.ml then
        for i = 1, GetNumLootItems() do
            -- the same item with the same suffix as the one rolled for (Sol review)
            local l = GetLootSlotLink(i)
            if idOf(l) == r.id and (not r.key or linkKey(l) == r.key) then slot = i; break end
        end
    end
    if not slot then
        J:Print("Open the loot window with " .. r.link .. " in it again, then give it.")
        return
    end
    r.slot = slot
    for i = 1, 40 do
        local name = GetMasterLootCandidate(r.slot, i)
        if name and short(name) == short(r.winner) then
            GiveMasterLoot(r.slot, i)
            if it then it.state = "given" end
            -- bags full or too far away: the item stays on the corpse, so it isn't given after all
            local item, was, gave, corpse = it or r.item, self.rolling, r.slot, self.ml
            C_Timer.After(2, function()
                if not self.ml or self.ml ~= corpse or linkKey(GetLootSlotLink(gave)) ~= (r.key or linkKey(r.link)) then return end
                if item and item.state == "given" then item.state = "done" end
                if not self.rolling then self.rolling = was end
                J:Print(("%s didn't get %s (too far away, or their bags are full). Give it again, or loot it yourself and trade it."):format(r.winner, r.link))
                changed()
            end)
            if not it or (self.rolling and self.rolling.item == it) then
                if self.rolling and self.rolling.item then self.rolling.item.state = "given" end
                self.rolling = nil
            end
            changed()
            return
        end
    end
    J:Print(r.winner .. " can't be given that item (not eligible for this loot).")
end

-- The runner's buttons. One roll at a time: the game's roll line doesn't say which item it's for.
function RL:Start(it)
    if not self:CanRun() then
        J:Print("Only the group leader, a raid assistant or the master looter can call a roll.")
        return
    end
    if R.rolling and R.rolling.item == it and not R.rolling.done then return end
    local hr = hard()[it.id]
    if hr then
        self:TakeBack(it)
        it.state, it.winner, it.roll = "done", type(hr) == "string" and hr or nil, nil
        it.to = it.winner and key(it.winner) or nil
        shout(("%s is hard reserved%s: no roll."):format(it.link, type(hr) == "string" and (" for " .. hr) or ""))
        changed()
        return
    end
    self:TakeBack(it)
    if R.rolling and not R.rolling.done then
        if it.state ~= "queued" then
            it.state = "queued"
            self.queue[#self.queue + 1] = it
        end
        changed()
        return
    end
    R:Roll({ link = it.link, id = it.id, slot = it.slot, key = it.key, item = it })
end
function RL:Unqueue(it)
    for i, x in ipairs(self.queue) do if x == it then table.remove(self.queue, i) break end end
    if it.state == "queued" then it.state = nil end
    changed()
end
function RL:Next()
    local it = table.remove(self.queue, 1)
    if not it then return end
    C_Timer.After(2, function()
        if it.state == "queued" then
            it.state = nil
            self:Start(it)
        else
            self:Next()
        end
    end)
end
function RL:EndNow() if R.rolling and not R.rolling.done then finishRoll(R.rolling) end end
-- a win that didn't happen (rolled again, given to someone else): its +1 goes away
function RL:TakeBack(it)
    local n = it.plusTo
    if not n then return end
    it.plusTo = nil
    self:AddWin(n, -1)
end
function RL:SetWinner(it, name)
    local r, live = R.rolling, false
    if r and r.item == it and not r.done then
        r.done, live = true, true
        send(("E|%s|%s|"):format(r.rid, name))
        self:PopupDone(r.rid, name)
    end
    self:Unqueue(it)
    if it.plusTo and it.plusTo ~= name then
        self:TakeBack(it)
        self:AddWin(name, 1)
        it.plusTo = name
    end
    if it.winner ~= name then it.roll = nil end
    it.winner, it.state, it.to = name, "done", key(name)
    changed()
    if live then self:Next() end
end
function RL:SetHard(id, who)
    hard()[id] = who or nil
    changed()
end
function RL:Remove(it)
    if R.rolling and R.rolling.item == it and not R.rolling.done then return end
    self:Unqueue(it)
    for i, x in ipairs(self.items) do if x == it then table.remove(self.items, i) break end end
    changed()
end
function RL:PostRules()
    say("Loot rules: " .. self:RuleText() .. ". Roll 1-100" .. (self:Rules().msos and " (off spec without VoidMap: /roll 99)." or "."))
    local hr = {}
    for id, who in pairs(hard()) do
        local _, link = C_Item.GetItemInfo(id)
        hr[#hr + 1] = (link or ("item " .. id)) .. (type(who) == "string" and (" (" .. who .. ")") or "")
    end
    for i = 1, #hr, 2 do say("Hard reserved: " .. hr[i] .. (hr[i + 1] and (", " .. hr[i + 1]) or "")) end
end

-- Every drop in turn, oldest first: the first one starts, the rest wait their turn.
function RL:RollAll()
    if not self:CanRun() then
        J:Print("Only the group leader, a raid assistant or the master looter can call a roll.")
        return
    end
    local list = {}
    for i, it in ipairs(self.items) do list[i] = it end
    for _, it in ipairs(list) do if not it.state then self:Start(it) end end
end
function RL:StopAll()
    for i = #self.queue, 1, -1 do
        if self.queue[i].state == "queued" then self.queue[i].state = nil end
        self.queue[i] = nil
    end
    changed()
end

-- Handing it over: won items in your bags ---------------------------------------------------------
local function hidden(v) return issecretvalue and issecretvalue(v) or false end
-- "You may trade this item with players that were also eligible to loot this item for the next 1 hour 59 min."
local TRADE_TIME = pattern(type(BIND_TRADE_TIME_REMAINING) == "string" and BIND_TRADE_TIME_REMAINING
    or "You may trade this item with players that were also eligible to loot this item for the next %s.")
local UNIT_SECS = { d = 86400, h = 3600, m = 60, s = 1 }
-- seconds a bound item can still be traded, or nil
local function tradeLeft(bag, slot)
    if not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then return nil end
    local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
    if not (ok and type(data) == "table" and data.lines) then return nil end
    for _, line in ipairs(data.lines) do
        local t = line.leftText
        if type(t) == "string" and not hidden(t) then
            local left = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match(TRADE_TIME)
            if left then
                local secs = 0
                for n, u in left:gmatch("(%d+)%s*(%a)") do secs = secs + n * (UNIT_SECS[u:lower()] or 0) end
                return secs
            end
        end
    end
    return nil
end
-- the copy of an item in your bags that can be traded: bag, slot, seconds left (nil = not bound).
-- Nothing tradeable: nil, plus true when you only have copies that are bound for good.
local function bagCopy(it, used)
    local bag, slot, left, bound = nil, nil, nil, false
    for b = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        for i = 1, C_Container.GetContainerNumSlots(b) or 0 do
            local info = C_Container.GetContainerItemInfo(b, i)
            -- (used: filling a trade; a locked copy is in the trade already)
            if info and info.itemID == it.id and not (used and (used[b .. ":" .. i] or info.isLocked))
                and (not info.hyperlink or linkKey(info.hyperlink) == it.key) then
                local secs = info.isBound and tradeLeft(b, i) or nil
                if info.isBound and not secs then bound = true
                -- the raid's copy (it has the timer) before one of your own
                elseif not bag or (secs and not left) then bag, slot, left = b, i, secs end
            end
        end
    end
    if bag then return bag, slot, left end
    return nil, bound
end
RL.BagCopy = bagCopy
local function timeText(secs)
    local h, m = math.floor(secs / 3600), math.floor(secs % 3600 / 60)
    return h > 0 and ("%dh %dm"):format(h, m) or ("%d min"):format(math.max(1, m))
end
-- won by someone else and not handed over yet
function RL:Owed(it) return it.state == "done" and it.to and it.to ~= me() or false end

-- is this trade partner / target the winner?
local function isFor(it, first, last)
    if type(first) ~= "string" or hidden(first) or first == "" then return false end
    local a, b = parts(it.to)
    if a:lower() ~= first:lower() then return false end
    if type(last) ~= "string" or hidden(last) or last == "" or not b or b == realm() then
        local e = find(a)   -- only a first name to go by: fine while one player here has it
        return not e or not e.twin
    end
    return b:lower() == last:lower()
end

-- click: ask the winner for a trade; what they won goes in by itself once it opens
function RL:Trade(it)
    if InCombatLockdown() then J:Print("Trading works after the fight.") return end
    local e = find(it.to)
    local unit = e and e.unit
    if not unit and isFor(it, UnitName("target")) then unit = "target" end
    if not unit then J:Print(it.winner .. " isn't in your group. Target them and click Trade again.") return end
    if CheckInteractDistance and not CheckInteractDistance(unit, 2) then
        J:Print(it.winner .. " is too far away to trade.")
        return
    end
    InitiateTrade(unit)
end

local trade   -- { first, last, snap = { [item key] = n }, both = both pressed Trade } while a trade is open
local function inTrade()
    local out, n = {}, 0
    for i = 1, 6 do
        local link = GetTradePlayerItemLink(i)
        local k = type(link) == "string" and linkKey(link)
        if k then out[k] = (out[k] or 0) + 1; n = n + 1 end
    end
    return out, n
end
local function fillTrade(t)
    if trade ~= t or InCombatLockdown() then return end
    local have, n = inTrade()
    local used, plan, names = {}, {}, {}
    for _, it in ipairs(RL.items) do
        if RL:Owed(it) and isFor(it, t.first, t.last) then
            if (have[it.key] or 0) > 0 then have[it.key] = have[it.key] - 1   -- dragged in by hand already
            elseif n + #plan < 6 then
                local bag, slot = bagCopy(it, used)
                if bag then
                    used[bag .. ":" .. slot] = true
                    plan[#plan + 1] = { bag = bag, slot = slot, key = it.key, link = it.link, tries = 0 }
                end
            end
        end
    end
    if #plan == 0 then return end
    -- one at a time: every pickup locks its bag slot for a moment
    local function step()
        if trade ~= t then return end
        local p = plan[1]
        if not p then
            if #names > 0 then J:Print("In the trade for " .. t.first .. ": " .. table.concat(names, ", ") .. ". Check it, then press Trade.") end
            return
        end
        local info = C_Container.GetContainerItemInfo(p.bag, p.slot)
        if (CursorHasItem() or (info and info.isLocked)) and p.tries < 12 then   -- you hold something, or the bag is busy
            p.tries = p.tries + 1
        else
            table.remove(plan, 1)
            if info and info.hyperlink and linkKey(info.hyperlink) == p.key and not info.isLocked and not CursorHasItem() then
                for i = 1, 6 do
                    if not GetTradePlayerItemLink(i) then
                        C_Container.PickupContainerItem(p.bag, p.slot)
                        local held = CursorHasItem()
                        if held then ClickTradeButton(i) end
                        if CursorHasItem() then ClearCursor() elseif held then names[#names + 1] = p.link end
                        break
                    end
                end
            end
        end
        C_Timer.After(0.25, step)
    end
    step()
end
local closing   -- the trade that just closed: its "Trade complete" line can come a moment later
-- check = the game never said "complete": only what really left your bags counts
local function traded(t, check)
    if not t or t.counted or not t.snap then return end
    t.counted = not check
    for _, it in ipairs(RL.items) do
        if RL:Owed(it) and isFor(it, t.first, t.last) and (t.snap[it.key] or 0) > 0 and not (check and bagCopy(it)) then
            t.snap[it.key] = t.snap[it.key] - 1
            it.state = "given"
        end
    end
    changed()
end
function RL:OnTrade(event, a1, a2)
    if event == "TRADE_SHOW" then
        local first, last = UnitName("NPC")
        trade = nil
        if type(first) ~= "string" or hidden(first) then return end
        trade = { first = first, last = last }
        local t = trade
        C_Timer.After(0.3, function() fillTrade(t) end)   -- (an item dropped on the player lands in the trade first)
    elseif event == "TRADE_ACCEPT_UPDATE" and trade then
        local mine, theirs = tonumber(a1) or 0, tonumber(a2) or 0
        local snap, n = inTrade()
        if mine == 1 or theirs == 1 then trade.snap = n > 0 and snap or nil end   -- (taken out again = not traded)
        trade.both = mine == 1 and theirs == 1
    elseif event == "UI_INFO_MESSAGE" then
        if type(a2) == "string" and not hidden(a2) and a2 == ERR_TRADE_COMPLETE then traded(trade or closing) end
    elseif event == "TRADE_CLOSED" then
        local t = trade
        trade, closing = nil, t
        if t then
            C_Timer.After(1.5, function()
                if t.both then traded(t, true) end
                if closing == t then closing = nil end
            end)
        end
    end
end

-- A warning before the trade time runs out, in the middle of your own screen (nobody else sees it).
local watching
function RL:CheckTime()
    local any = false
    for _, it in ipairs(self.items) do
        if self:Owed(it) then
            any = true
            local bag, _, left = bagCopy(it)
            local step = bag and left and (left <= 600 and 1 or left <= 1800 and 2) or nil
            if step and step < (it.warned or 3) then
                it.warned = step
                local text = ("%s for %s: %s left to trade it."):format(it.link, it.winner, timeText(left))
                J:Print(text)
                if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
                    RaidNotice_AddMessage(RaidWarningFrame, text, ChatTypeInfo.RAID_WARNING)
                end
            end
        end
    end
    return any
end
function RL:Watch()
    if watching then return end
    local any = false
    for _, it in ipairs(self.items) do if self:Owed(it) then any = true break end end
    if not any then return end
    watching = true
    local function tick()
        if not RL:CheckTime() then watching = nil return end
        RL:Paint()   -- the time left in the window
        C_Timer.After(60, tick)
    end
    C_Timer.After(1, tick)
end

-- what's still to hand over survives a /reload or a disconnect (a day at most)
function RL:Save()
    local out = {}
    for _, it in ipairs(self.items) do
        if self:Owed(it) then
            out[#out + 1] = { id = it.id, link = it.link, winner = it.winner, to = it.to, roll = it.roll, spec = it.spec,
                warned = it.warned, at = it.at or time() }
        end
    end
    cdb().owed = #out > 0 and out or nil
end
function RL:Load()
    local old = cdb().owed
    cdb().owed = nil
    for _, o in ipairs(type(old) == "table" and old or {}) do
        if type(o.link) == "string" and type(o.to) == "string" and time() - (o.at or 0) < 86400 then
            self.items[#self.items + 1] = { id = o.id, link = o.link, key = linkKey(o.link), winner = o.winner, to = o.to,
                roll = o.roll, spec = o.spec, warned = o.warned, at = o.at, state = "done" }
        end
    end
    self:Watch()
end

-- The one who runs the loot looted something: on the list when the loot window didn't show it (WoW Forever may put
-- the master looter's items straight into the bags).
local GOT = pattern(type(LOOT_ITEM_SELF) == "string" and LOOT_ITEM_SELF or "You receive loot: %s.")
function RL:OnLoot(msg)
    if hidden(msg) or type(msg) ~= "string" then return end
    local link = msg:match(GOT)
    local id = idOf(link)
    if not id or not IsInRaid() then return end
    local ml = iAmMasterLooter()
    local method = C_PartyInfo and C_PartyInfo.GetLootMethod and C_PartyInfo.GetLootMethod()
    if not (ml or (isLeader() and Enum.LootMethod and method == Enum.LootMethod.Freeforall)) then return end
    local q = C_Item.GetItemQualityByID(id)
    if (q or 0) < (GetLootThreshold and GetLootThreshold() or 2) then return end
    local k = linkKey(link)
    for _, it in ipairs(self.items) do
        if it.key == k and it.slot and not it.got then it.got = true; changed() return end   -- listed from the corpse
    end
    local it = self:Add(link)
    if it then it.got = true end
    if self:Rules().auto then self:Open() end
    changed()
end

-- Is it better than what you wear? ----------------------------------------------------------------
-- VoidGear's score when VoidGear is there (the same one everywhere), else item levels. The same rules as VoidQuest's
-- quest reward advice: the weaker ring / trinket / weapon is the one it would replace, a two-hander counts both hands.
local function slotsFor(loc)
    local dual = CanDualWield and CanDualWield()
    return ({
        INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
        INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
        INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
        INVTYPE_WEAPON = dual and { 16, 17 } or { 16 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
        INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 },
        INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
    })[loc or ""]
end
local function statScore(link)
    local Sc = type(_G.VoidGear) == "table" and _G.VoidGear.Scorer
    if type(Sc) ~= "table" or not (Sc.ScoreLink and Sc.GetActiveContext) then return nil end
    local ok, w, primary = pcall(Sc.GetActiveContext, Sc)
    if not (ok and w) then return nil end
    local ok2, v = pcall(Sc.ScoreLink, Sc, link, w, primary)
    return ok2 and type(v) == "number" and v or nil
end
local function level(link) return C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(link) or 0 end
local function worn(slot)
    local link = GetInventoryItemLink("player", slot)
    return type(link) == "string" and link or nil
end
local function equipLoc(link) return (select(4, C_Item.GetItemInfoInstant(link))) end
-- a line for the box, nil when it isn't gear; false while the game is still loading the item
function RL:Compare(link)
    if not (C_Item.GetItemInfoInstant and link) then return nil end
    local loc = equipLoc(link)
    local slots = slotsFor(loc)
    if not slots then return nil end
    if not C_Item.GetItemInfo(link) then return false end
    local score = statScore(link)
    local stats = score and score > 0
    local function value(l) return l and (stats and (statScore(l) or 0) or not stats and level(l)) or 0 end
    local new, cur, over = value(link), nil, nil
    local mh, oh = worn(16), worn(17)
    if loc == "INVTYPE_2HWEAPON" then
        over = mh or oh
        if stats then cur = value(mh) + value(oh)
        else cur = (value(mh) + value(oh)) / math.max(1, (mh and 1 or 0) + (oh and 1 or 0)) end
    elseif mh and (slots[1] == 16 or slots[1] == 17) and equipLoc(mh) == "INVTYPE_2HWEAPON" then
        over, cur = mh, value(mh)
    else
        for _, sl in ipairs(slots) do
            local l = worn(sl)
            local v = value(l)
            if not cur or v < cur then cur, over = v, l end
        end
    end
    if not over then return "|cff33ff33You wear nothing in that slot.|r" end
    if over:match("|H(item:%d+)") == link:match("(item:%d+)") and math.abs(new - cur) < 0.01 then return "You already wear this." end
    local diff = new - cur
    local word
    if stats then
        local pct = cur > 0 and math.floor(math.abs(diff) / cur * 100 + 0.5) or nil
        if pct == 0 then word = "|cffffd100About the same as|r"
        elseif diff > 0 then word = "|cff33ff33" .. (pct and (pct .. "% better") or "Better") .. " than|r"
        else word = "|cffff8040" .. pct .. "% worse than|r" end
    else
        local d = math.floor(math.abs(diff) + 0.5)
        if d == 0 then word = "|cffffd100Same item level as|r"
        else word = (diff > 0 and "|cff33ff33%d item levels above|r" or "|cffff8040%d item levels below|r"):format(d) end
    end
    return word .. " " .. over
end

-- Rolls called in chat by anyone ------------------------------------------------------------------
-- The leader may use another loot addon or none: "Roll for [item]" in a raid warning or group chat opens the same box.
-- Only the words are read (English); nothing is rolled until you click.
local CALL_WORDS = { " roll ", " rolls ", " rolling ", " reroll ", " rolloff ", " rnd ", " /roll ", " /rnd " }
local OVER_WORDS = { " won ", " goes to ", " awarded ", " awarding ", " given to ", " rolled ", " received ",
    " winner is ", " receives ", " congrats ", " congratulations ", " grats ", " gz ", " no roll ", " don t roll ", " dont roll ",
    " stop roll", " hard reserve", " nobody ", " no one ", " traded " }
local function has(w, list)
    for _, x in ipairs(list) do if w:find(x, 1, true) then return true end end
    return false
end
-- chat text -> the one item link in it (nil when none or several), and its words: lower case, single spaces
local function readChat(text)
    local link, many
    for l in text:gmatch("|Hitem:[^|]+|h%[.-%]|h") do
        if link and linkKey(l) ~= linkKey(link) then many = true end   -- ("of the Owl" or "of the Bear" too)
        link = link or l
    end
    local w = text:gsub("|H.-|h.-|h", " "):gsub("|c%x%x%x%x%x%x%x%x", " "):gsub("|cn[^:|]*:", " "):gsub("|[rR]", " "):gsub("{.-}", " ")
    w = " " .. w:lower():gsub("[^%w/?]+", " ") .. " "
    w = w:gsub("%?", " ? "):gsub("%s+", " "):gsub(" off spec ", " os "):gsub(" offspec ", " os "):gsub(" main spec ", " ms "):gsub(" mainspec ", " ms ")
    return not many and link or nil, w, many
end
-- the call in a chat line: { link, str, id, secs, osMax, msOnly, again }, or nil
function RL:ReadCall(text, warning)
    local link, w, many = readChat(text)
    if many or not link then return nil end
    if has(w, OVER_WORDS) or (w:find(" wins ", 1, true) and not (w:find(" highest ", 1, true) or w:find(" ms wins ", 1, true))) then return nil end
    -- "Winner: Bob"; but "roll for it, winner trades me" is a call
    local after = w:match(" winner (%a+) ")
    if w:find(" winner ", 1, true) and not (after and (" trade trades gets takes pays will opens can "):find(" " .. after .. " ", 1, true)) then return nil end
    local bare = w:gsub("%s", "") == ""
    local call = has(w, CALL_WORDS) or (warning and (bare or w:find(" ms ", 1, true) or w:find(" os ", 1, true) or w:find(" need ", 1, true)))
    if not call then return nil end
    local secs = tonumber(w:match(" (%d+) ?secs? ") or w:match(" (%d+) ?seconds? ") or w:match(" (%d+) ?s "))
    -- off spec: "/roll 99", "os 98", "98 for os"; 99 when the call doesn't say
    local os = tonumber(w:match(" os /?roll 1 (%d+) ") or w:match(" os /?roll (%d+) ") or w:match(" os 1 (%d+) ")
        or w:match(" os (%d+) ") or w:match(" (%d+) for os ") or w:match(" (%d+) os "))
    if not os or os < 50 or os > 99 then os = 99 end
    return { link = link, str = link:match("|H(item:[^|]+)|h"), id = idOf(link), osMax = os, words = w,
        secs = math.max(5, math.min(120, secs or 30)), msOnly = w:find(" ms only ", 1, true) ~= nil,
        again = has(w, { " left ", " remaining ", " last call ", " last chance " }) }
end
-- people of your group named in the words, you included
local function named(w)
    local out, mine, firsts = {}, false, {}
    eachMember(function(unit)
        local f = UnitName(unit)
        if type(f) == "string" and not hidden(f) then firsts[f] = (firsts[f] or 0) + 1 end
    end)
    eachMember(function(unit)
        local f, l = UnitName(unit)
        if type(f) ~= "string" or hidden(f) then return end
        -- two people called Ann: only "Ann Jones" says which
        if firsts[f] > 1 and type(l) == "string" and not hidden(l) and l ~= "" then f = f .. " " .. l end
        if w:find(" " .. f:lower() .. " ", 1, true) then
            if UnitIsUnit(unit, "player") then mine = true else out[#out + 1] = f end
        end
    end)
    return out, mine
end

local pop
local calls, seen = {}, {}   -- calls waiting for the box; [item id] = when a call for it was last seen
local fresh = {}             -- calls of the last moment, not in the box yet: "Bob won it" right after ends them too
local callCount = 0
local function live() local o = pop and pop.o return o and pop:IsShown() and not o.over and GetTime() < o.ends and o or nil end
function RL:NextCall()
    local o = live()
    if o and not o.answer then return end
    while #calls > 0 do
        local c = table.remove(calls, 1)
        if c.till - GetTime() > 2 then
            c.secs = c.till - GetTime()
            self:Popup(c)
            return
        end
    end
end
function RL:DropCalls(from, id)
    for i = #calls, 1, -1 do if calls[i].from == from and calls[i].id == id then table.remove(calls, i) end end
    for c in pairs(fresh) do if c.from == from and c.id == id then fresh[c] = nil end end
end
local function callOver(from, w, link)
    local o = pop and pop.o
    RL:DropCalls(from, link and idOf(link))
    if not (o and o.chat and not o.over and o.from == from) then return end
    if link and idOf(link) ~= o.id then return end
    local who, mine = named(w)
    local winner = mine and #who == 0 and short(me()) or (#who == 1 and not mine and who[1]) or nil
    RL:PopupDone(o.rid, winner, nil, "The roll is over.")
end
function RL:OnChat(text, sender, event)
    if hidden(text) or hidden(sender) or type(text) ~= "string" or type(sender) ~= "string" then return end
    if cdb().chatCalls == false or not IsInGroup() then return end
    local low = text:lower()
    if not (text:find("|Hitem:", 1, true) or low:find("roll", 1, true)) then return end
    local from = key(sender)
    local lead = canLead(sender) or self:IsMasterLooter(sender) or (from == me() and self:CanRun())
    local c = self:ReadCall(text, event == "CHAT_MSG_RAID_WARNING")
    if not c then
        local link, w, many = readChat(text)
        if lead and not many and ((link and (has(w, OVER_WORDS) or w:find(" wins ", 1, true)))
            or (not link and has(w, { " stop roll", " rolls closed ", " rolling closed ", " roll ended ", " rolling ended ", " rolling is over " }))) then
            callOver(from, w, link)
        end
        return
    end
    -- in a 5-player group whoever looted it may call it, but a question isn't a call
    if not lead and (IsInRaid() or c.words:find(" ? ", 1, true) or c.words:find(" i ", 1, true) or c.words:find(" can ", 1, true)) then return end
    if c.again and seen[c.id] and GetTime() - seen[c.id] < 120 then return end
    -- a moment for the caller's own VoidMap: its box message says more (who may roll, the exact time)
    c.from = from
    fresh[c] = true
    C_Timer.After(0.7, function()
        if not fresh[c] then return end
        fresh[c] = nil
        if from == me() and R.rolling and not R.rolling.done then return end
        local now, o = GetTime(), pop and pop.o
        if o and o.id == c.id and not o.over and now < o.ends + 3 then return end   -- up already, or said twice
        for _, x in ipairs(calls) do if x.id == c.id then return end end
        seen[c.id] = now
        callCount = callCount + 1
        local who, mine = named(c.words)
        local others = not mine and #who > 0 and has(c.words, { " reserv", " sr ", " tie ", " tied ", " again ", " reroll ", " only " })
        local call = { rid = "chat" .. callCount, chat = true, link = C_Item.GetItemInfo(c.str) and select(2, C_Item.GetItemInfo(c.str)) or c.link,
            str = c.str, id = c.id, secs = c.secs, till = now + c.secs, msos = not c.msOnly, osMax = c.osMax, names = "",
            from = from, others = others and table.concat(who, ", ") or nil }
        local busy = live()
        if busy and not busy.answer and busy.mine then calls[#calls + 1] = call return end
        self:Popup(call)
    end)
end

-- Everyone's side ---------------------------------------------------------------------------------
function RL:OnMsg(kind, sender, rid, b, c, d, e)
    if kind == "P" then
        local r = R.rolling
        if r and not r.done and r.rid == rid then
            local who = short(sender)
            if not r.eligible or r.eligible[who] then self:OnAnswer(r, who, b) end
        end
    elseif kind == "N" then
        -- from whoever may run the loot: leader, assistant, or the master looter
        if not (canLead(sender) or self:IsMasterLooter(sender)) then return end
        local id = tonumber((b or ""):match("^item:(%d+)"))
        if not id then return end
        local _, link = C_Item.GetItemInfo(b)
        local old = pop and pop.o
        local said = old and old.chat and old.id == id and old.from == sender and not old.over and GetTime() - old.at < 3 and old.answer or nil
        self:DropCalls(sender, id)   -- the same roll's chat line
        self:Popup({ rid = rid, link = link or b, str = b, id = id, secs = math.max(5, math.min(120, tonumber(c) or 20)),
            msos = d == "m", names = e or "", from = sender })
        if said and pop.o.mine then   -- answered the chat line's box a moment ago: that roll counts here
            pop.o.answer = said
            send(("P|%s|%s"):format(rid, said))
            if said == "p" then pop:Hide() else self:Answered(said) end
        end
    elseif kind == "E" then
        if pop and pop.o and pop.o.from == sender then self:PopupDone(rid, b ~= "" and b or nil, tonumber(c)) end
    end
end
function RL:IsMasterLooter(sender)
    if not (C_PartyInfo and C_PartyInfo.GetLootMethod and Enum.LootMethod) then return false end
    local method, party, raid = C_PartyInfo.GetLootMethod()
    if method ~= Enum.LootMethod.Masterlooter then return false end
    local unit = raid and ("raid" .. raid) or (party and (party > 0 and ("party" .. party) or "player")) or nil
    local e = find(sender)
    return unit and UnitIsUnit(unit, e and e.unit or short(sender)) or false
end

-- a floating box, the kit's (titled = the caller makes it the kit's window; else the kit's popup)
local function box(name, w, h, titled)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(w, h)
    f:SetFrameStrata("DIALOG")
    if not titled then ns.Kit.Popup(f) end
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    return f
end
local function itemButton(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetAllPoints()
    b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.link)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        if self.link and HandleModifiedItemClick then HandleModifiedItemClick(self.link) end
    end)
    return b
end
local function paintName(fs, id, link)
    local name, q = J:Item(id)
    local full = link and C_Item.GetItemInfo(link)   -- with its suffix
    local c = ITEM_QUALITY_COLORS[q or 1] or { r = 1, g = 1, b = 1 }
    fs:SetText(full or name or ("item " .. id))
    fs:SetTextColor(c.r, c.g, c.b)
end

local POP_W = 320
local function makePopup()
    local f = box("VoidMapLootRoll", POP_W, 112)
    f:SetPoint("TOP", 0, -190)
    f.icon = itemButton(f, 36)
    f.icon:SetPoint("TOPLEFT", 10, -10)
    f.name = J.text(f, 13, "OUTLINE")
    f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, -1)
    f.name:SetPoint("RIGHT", -56, 0)
    f.name:SetWordWrap(false)
    f.sub = J.text(f, 10)
    f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -4)
    f.sub:SetPoint("RIGHT", -10, 0)
    f.sub:SetWordWrap(false)
    f.x = ns.Kit.Close(f, function() f:Hide() end)   -- the kit's close cross
    f.x:HookScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Close this box", 1, 1, 1)
        GameTooltip:AddLine("You can still type /roll.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    f.x:HookScript("OnLeave", function() GameTooltip:Hide() end)
    f.gear = J.text(f, 11)   -- better or worse than what you wear
    f.gear:SetPoint("TOPLEFT", 10, -60)
    f.gear:SetPoint("RIGHT", -10, 0)
    f.gear:SetWordWrap(false)
    f.num = J.text(f, 11, "OUTLINE")   -- seconds left
    f.num:SetPoint("TOPRIGHT", -32, -11)
    f.bar = J.fill(f, J.A[1], J.A[2], J.A[3], 0.8, "ARTWORK")
    f.bar:SetPoint("TOPLEFT", 10, -52)
    f.bar:SetSize(POP_W - 20, 3)
    f.main = J.button(f, "Main spec", function() RL:Answer("m") end, { "Roll 1-100" })
    f.main:SetPoint("TOPLEFT", 10, -62)
    f.off = J.button(f, "Off spec", function() RL:Answer("o") end, { "Roll for your off spec", "Any main spec roll wins over it." })
    f.off:SetPoint("LEFT", f.main, "RIGHT", 8, 0)
    f.pass = J.button(f, "Pass", function() RL:Answer("p") end, { "You don't want it" })
    f.pass:SetPoint("TOPRIGHT", -10, -62)
    f.rolls = J.text(f, 10)
    f.rolls:SetPoint("BOTTOMLEFT", 10, 9)
    f.rolls:SetPoint("RIGHT", -10, 0)
    f.rolls:SetWordWrap(false)
    f.rolls:SetTextColor(0.75, 0.75, 0.8)
    f:SetScript("OnUpdate", function(self)
        local o = self.o
        if not o or o.over then return end
        local left = o.ends - GetTime()
        if left <= -5 then self:Hide() return end   -- the end never came (the runner left or reloaded)
        self.bar:SetWidth(math.max(1, (POP_W - 20) * math.max(0, left) / o.secs))
        local n = math.max(0, math.ceil(left))
        if n ~= self.shownNum then
            self.shownNum = n
            self.num:SetText(n)
            local last = n <= 5
            self.num:SetTextColor(1, last and 0.35 or 0.82, last and 0.25 or 0)
            self.bar:SetColorTexture(last and 1 or J.A[1], last and 0.35 or J.A[2], last and 0.25 or J.A[3], 0.8)
        end
    end)
    f:HookScript("OnHide", function() C_Timer.After(0.2, function() RL:NextCall() end) end)
    if ns.Move then ns.Move(f, { db = function() return VoidMapDungeonDB end, key = "lootRoll" }) end
    f:Hide()
    return f
end

-- The gear line: the box is 18 taller with it.
function RL:PopupGear(o, try)
    if not (pop and pop.o == o) then return end
    local text = o.mine and not o.cant and self:Compare(o.str or o.link)
    if text == false then
        if try <= 4 then C_Timer.After(0.4 * try, function() self:PopupGear(o, try + 1) end) end
        text = nil
    end
    o.gear = text or nil
    pop.gear:SetText(text or "")
    local y = text and -80 or -62
    pop.main:ClearAllPoints(); pop.main:SetPoint("TOPLEFT", 10, y)
    pop.pass:ClearAllPoints(); pop.pass:SetPoint("TOPRIGHT", -10, y)
    pop:SetHeight(text and 130 or 112)
end

-- o: { rid, link, str, id, secs, msos, names ("" = everyone, "*" = look at the reserves), from;
--      chat = called in chat: till, osMax (off spec rolls 1-osMax), others (the people it names) }
function RL:Popup(o)
    pop = pop or makePopup()
    self.pop = pop
    o.at = GetTime()
    o.ends = o.at + o.secs
    pop.shownNum = nil
    o.rolls = {}
    local mine, text = true, nil
    if o.names == "*" then
        mine, text = R:Mine(o.id) ~= nil, "Reserved"
    elseif o.names ~= "" then
        mine = ("," .. o.names .. ","):find("," .. short(me()) .. ",", 1, true) ~= nil
        text = "Only: " .. o.names:gsub(",", ", ")
    end
    o.mine = mine
    pop.o = o
    pop.icon.link = o.str or o.link
    local _, _, icon = J:Item(o.id)
    pop.icon.tex:SetTexture(icon)
    paintName(pop.name, o.id, o.link)
    if not mine then text = (text or "Reserved") .. ". Not yours to roll."
    elseif R:FitsMe(o.id) == false then o.cant = true; text = "|cffff6060The game says you can't use this.|r"
    elseif o.others then text = "|cffff8040Called for " .. o.others .. ", not you?|r"
    elseif o.chat then text = "Called by " .. short(o.from)
    elseif not text then text = o.msos and "Main spec wins over off spec" or "Highest roll wins" end
    pop.sub:SetText(text)
    pop.main:SetLabel(o.msos and "Main spec" or "Roll 1-100")
    pop.main:SetShown(mine)
    pop.off:SetShown(mine and o.msos)
    pop.pass:SetShown(mine)
    pop.rolls:SetText("")
    self:PopupGear(o, 1)
    pop:Show()
end
function RL:Answer(what)
    local o = pop and pop.o
    if not o or o.over or o.answer or not o.mine then return end
    o.answer = what
    local r = R.rolling
    if what == "p" then pop:Hide() end
    if r and r.rid == o.rid then self:OnAnswer(r, short(me()), what)
    elseif not o.chat then send(("P|%s|%s"):format(o.rid, what)) end
    if what == "p" then return end
    -- someone else's call: the off spec roll is told apart by its range, as everybody does it by hand
    RandomRoll(1, o.chat and what == "o" and o.osMax or 100)
    self:Answered(what)
    if o.chat and #calls > 0 then C_Timer.After(1.5, function() self:NextCall() end) end
end
function RL:Answered(what)
    pop.main:Hide()
    pop.off:Hide()
    pop.pass:Hide()
    pop.sub:SetText(what == "o" and "You rolled for off spec." or "You rolled.")
end
function RL:PopupRoll(who, roll, max)
    local o = pop and pop.o
    if not o or o.over or o.rolls[who] then return end
    o.rolls[who] = roll
    o.off = o.off or {}
    if max and max ~= 100 then o.off[who] = 1 end
    local t = {}
    for n, v in pairs(o.rolls) do t[#t + 1] = { n, v, o.off[n] or 0 } end
    table.sort(t, function(a, b)
        if a[3] ~= b[3] then return a[3] < b[3] end
        if a[2] ~= b[2] then return a[2] > b[2] end
        return a[1] < b[1]
    end)
    for i, x in ipairs(t) do t[i] = x[1] .. " " .. x[2] .. (x[3] == 1 and " OS" or "") end
    pop.rolls:SetText(table.concat(t, "  "))
end
function RL:PopupDone(rid, winner, roll, none)
    local o = pop and pop.o
    if not o or o.rid ~= rid then return end
    o.over = true
    pop.main:Hide()
    pop.off:Hide()
    pop.pass:Hide()
    pop.bar:SetWidth(1)
    pop.num:SetText("")
    local text = none or "Nobody rolled."
    if winner == short(me()) then
        text = "|cff33ff33You win" .. (roll and (" with " .. roll) or "") .. "!|r"
        -- not on master loot: whoever called it has it, and their VoidMap puts it in the trade
        local m = C_PartyInfo and C_PartyInfo.GetLootMethod and C_PartyInfo.GetLootMethod()
        if o.from and o.from ~= me() and Enum.LootMethod and m == Enum.LootMethod.Freeforall then
            text = text .. " Open a trade with " .. short(o.from) .. "."
        end
    elseif winner then text = "|cff33ff33" .. winner .. " wins" .. (roll and (" with " .. roll) or "") .. "|r" end
    pop.sub:SetText(text)
    C_Timer.After(#calls > 0 and 2 or 6, function() if pop.o == o then pop:Hide() end end)
end

-- The runner's window -----------------------------------------------------------------------------
local win
local ROWS, ROW_H, WIN_W = 8, 34, 400
local function groupNames()
    local out = {}
    eachMember(function(unit)
        local f, l = UnitName(unit)
        if f then out[#out + 1] = short(l and l ~= "" and (f .. " " .. l) or f) end
    end)
    table.sort(out)
    return out
end
function RL:RowMenu(owner, it)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(it.link)
        if it.state == "done" or it.state == "given" then root:CreateButton("Roll it again", function() RL:Start(it) end) end
        if it.state ~= "rolling" then
            local give = root:CreateButton("It goes to...")
            for _, n in ipairs(groupNames()) do give:CreateButton(n, function() RL:SetWinner(it, n) end) end
            local hr = root:CreateButton("Hard reserve (no roll)")
            hr:CreateButton("Nobody rolls: I decide", function() RL:SetHard(it.id, true) end)
            for _, n in ipairs(groupNames()) do hr:CreateButton("For " .. n, function() RL:SetHard(it.id, n) end) end
            if hard()[it.id] then hr:CreateButton("Not hard reserved any more", function() RL:SetHard(it.id, nil) end) end
        end
        if it.plusTo then root:CreateButton("Take back " .. it.plusTo .. "'s +1", function() RL:TakeBack(it); changed() end) end
        if it.state ~= "rolling" then root:CreateButton("Take it off this list", function() RL:Remove(it) end) end
    end)
end
function RL:RulesMenu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local r = self:Rules()
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("Loot rules")
        root:CreateCheckbox("Main spec over off spec", function() return r.msos end, function() r.msos = not r.msos; changed() end)
        local plus = root:CreateButton("+1: who won before goes last")
        for _, p in ipairs({ { 0, "Off" }, { 1, "+1: every item counts" }, { 2, "+2: the first item is free" }, { 3, "+3: the first two are free" } }) do
            plus:CreateRadio(p[2], function(v) return r.plus == v end, function(v) r.plus = v; changed() end, p[1])
        end
        local secs = root:CreateButton("Time to roll")
        for _, s in ipairs({ 10, 15, 20, 30, 45, 60 }) do
            secs:CreateRadio(s .. " seconds", function(v) return r.secs == v end, function(v) r.secs = v; changed() end, s)
        end
        local names = {}
        for n in pairs(wins()) do names[#names + 1] = n end
        table.sort(names)
        if #names > 0 then
            local w = root:CreateButton("Items won so far")
            for _, n in ipairs(names) do
                w:CreateButton(("%s: %d (click: one less)"):format(short(n), wins()[n]), function()
                    RL:AddWin(n, -1)
                    changed()
                end)
            end
            w:CreateButton("Start over at 0", function() cdb().wins = nil; changed() end)
        end
        root:CreateCheckbox("Say in chat when 5 seconds are left", function() return r.last5 end, function() r.last5 = not r.last5 end)
        root:CreateCheckbox("Open this window when I loot", function() return r.auto end, function() r.auto = not r.auto end)
        root:CreateButton("Post the rules in group chat", function() RL:PostRules() end)
    end)
end

local function dropItem()
    local kind, _, link = GetCursorInfo()
    if kind ~= "item" or not link then return end
    ClearCursor()
    RL:Add(link)
    changed()
end
RL.DropItem = dropItem

local function makeWindow()
    local f = box("VoidMapLootWindow", WIN_W, 200, true)
    f:SetPoint("CENTER", 320, 60)
    local K = ns.Kit
    K.Window(f, { title = K.ICE .. "Loot rolls|r" })   -- the Void look: the kit's window (title bar, close cross)
    local rules = J.button(f, "Rules", function(b) RL:RulesMenu(b) end, { "Loot rules", "Main spec, +1, time to roll, items won so far." })
    rules:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
    f.rules = J.text(f, 10)
    f.rules:SetPoint("TOPLEFT", 10, -(f.top + 6))
    f.rules:SetPoint("RIGHT", -10, 0)
    f.rules:SetWordWrap(false)
    f.note = J.text(f, 10)
    f.note:SetPoint("TOPLEFT", 10, -(f.top + 20))
    f.note:SetPoint("RIGHT", -10, 0)
    f.note:SetWordWrap(false)
    f.note:SetTextColor(0.6, 0.6, 0.65)
    f.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, f)
        r:SetHeight(ROW_H - 4)
        r:SetPoint("TOPLEFT", 8, -(f.top + 38) - (i - 1) * ROW_H)
        r:SetPoint("RIGHT", -8, 0)
        K.Box(r, K.ROW, K.EDGE, 6)   -- a row: the kit's row box
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnClick", function(self, button)
            if GetCursorInfo() then dropItem() elseif button == "RightButton" and self.it then RL:RowMenu(self, self.it) end
        end)
        r:SetScript("OnReceiveDrag", dropItem)
        r.icon = itemButton(r, ROW_H - 8)
        r.icon:SetPoint("LEFT", 2, 0)
        r.go = J.button(r, "Roll", function() RL:RowClick(r.it) end)
        r.go:SetPoint("RIGHT", -4, 0)
        r.name = J.text(r, 12)
        r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 0)
        r.name:SetPoint("RIGHT", -70, 0)
        r.name:SetWordWrap(false)
        r.info = J.text(r, 10)
        r.info:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 6, 0)
        r.info:SetPoint("RIGHT", -70, 0)
        r.info:SetWordWrap(false)
        f.rows[i] = r
    end
    f.drop = CreateFrame("Button", nil, f)
    f.drop:SetHeight(24)
    f.drop:SetPoint("BOTTOMLEFT", 8, 8)
    f.drop:SetPoint("BOTTOMRIGHT", -130, 8)
    K.Box(f.drop, K.FIELD, K.EDGE, 6)   -- the drop field: the kit's input box
    local dt = J.text(f.drop, 10)
    dt:SetPoint("CENTER")
    dt:SetTextColor(0.65, 0.65, 0.7)
    dt:SetText("Drop an item from your bags here to roll it out")
    f.drop:SetScript("OnReceiveDrag", dropItem)
    f.drop:SetScript("OnClick", dropItem)
    local clear = J.button(f, "Clear", function()
        for i = #RL.items, 1, -1 do RL:Remove(RL.items[i]) end
    end, { "Empty this list", "A roll that's running stays. The +1 counts stay too." })
    clear:SetPoint("BOTTOMRIGHT", -8, 10)
    f.all = J.button(f, "Roll all", function() if #RL.queue > 0 then RL:StopAll() else RL:RollAll() end end,
        { "Roll all: every item on the list, one after another", "Stop: the ones still waiting stay on the list." })
    f.all:SetPoint("RIGHT", clear, "LEFT", -6, 0)
    if ns.Move then ns.Move(f, { db = function() return VoidMapDungeonDB end, key = "lootWindow" }) end
    f:Hide()
    return f
end

-- what a row's button does now: label, or nil for none
function RL:RowLabel(it)
    if it.state == "rolling" then return "End now" end
    if it.state == "queued" then return "Waiting" end
    if it.state == "given" then return nil end
    if it.state == "done" then
        if not it.winner then return "Roll" end
        if it.to == me() and not (R.ml and it.slot and not it.got) then return nil end   -- yours, and you have it
        if R.ml and it.slot and not it.got then return "Give" end
        return self:Owed(it) and bagCopy(it) and "Trade" or nil
    end
    return "Roll"
end
function RL:RowClick(it)
    if not it then return end
    local l = self:RowLabel(it)
    if l == "End now" then self:EndNow()
    elseif l == "Waiting" then self:Unqueue(it)
    elseif l == "Give" then R:Give(it)
    elseif l == "Trade" then self:Trade(it)
    elseif l == "Roll" then self:Start(it) end
end
function RL:RowInfo(it)
    if it.state == "given" then return "|cff33ff33Given to " .. it.winner .. "|r" end
    if it.state == "done" then
        if not it.winner then return hard()[it.id] and "Hard reserved: you decide (right-click)" or "Nobody rolled" end
        local text = ("|cff33ff33%s%s|r%s"):format(it.winner, it.roll and (" won with " .. it.roll) or "", it.spec == "os" and it.roll and " (off spec)" or "")
        if it.to == me() or (R.ml and it.slot and not it.got) then return text end
        local bag, slot, left = bagCopy(it)
        if bag then return text .. (left and (", " .. timeText(left) .. " left to trade") or ", trade it over") end
        return text .. (slot and ", |cffff6060can't be traded any more|r" or ", not in your bags")
    end
    if it.state == "rolling" then
        local r, t = R.rolling, {}
        for i, x in ipairs(r and self:Ranking(r) or {}) do
            if i > 4 then break end
            t[i] = x.name .. " " .. x.roll .. (x.off == 1 and " OS" or "") .. (x.plus > 0 and (" +" .. x.plus) or "")
        end
        return #t > 0 and table.concat(t, "  ") or "Waiting for rolls..."
    end
    if it.state == "queued" then return "Rolls next" end
    local hr = hard()[it.id]
    if hr then return "|cffff8040Hard reserved" .. (type(hr) == "string" and (" for " .. hr) or "") .. "|r" end
    local who, n = R:WhoText(it.id, true)
    return n > 0 and ("Reserved by " .. who) or ""
end
-- whether the game's own loot boxes are handing things out, in words
function RL:MethodText()
    if not IsInGroup() then return "You're not in a group: rolls show only to you." end
    if iAmMasterLooter() then return "You're the master looter: drops show up here when you loot." end
    local m = C_PartyInfo and C_PartyInfo.GetLootMethod and C_PartyInfo.GetLootMethod()
    local L = Enum.LootMethod or {}
    if m == L.Masterlooter then return "Someone else is the master looter." end
    if m == L.Freeforall then return "Free for all: drops show up here when you loot." end
    return "Not on master loot: the game's own boxes share out the drops."
end
function RL:Paint()
    if not win or not win:IsShown() then return end
    win.rules:SetText(self:RuleText() .. ", " .. self:Rules().secs .. " seconds")
    win.note:SetText(self:MethodText())
    win.all:SetLabel(#self.queue > 0 and "Stop" or "Roll all")
    local n = #self.items
    local shown = math.min(n, ROWS)
    for i, r in ipairs(win.rows) do
        local it = i <= shown and self.items[n - i + 1] or nil   -- newest first
        r.it = it
        r:SetShown(it ~= nil)
        if it then
            local _, _, icon = J:Item(it.id)
            r.icon.link = it.link
            r.icon.tex:SetTexture(icon)
            paintName(r.name, it.id, it.link)
            r.info:SetText(self:RowInfo(it))
            local l = self:RowLabel(it)
            r.go:SetShown(l ~= nil)
            if l then r.go:SetLabel(l) end
        end
    end
    -- grow downward: hung from its middle, every new item moved the buttons under the mouse (2026-12-19, live)
    local h, left, top = 70 + math.max(1, shown) * ROW_H + 36, win:GetLeft(), win:GetTop()
    if type(left) == "number" and type(top) == "number" and h ~= self.winH then
        win:ClearAllPoints()
        win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
    self.winH = h
    win:SetHeight(h)
end
function RL:Open()
    win = win or makeWindow()
    self.win = win
    win:Show()
    self:Paint()
end
-- what this client's raids use, for us to read later (is master loot allowed on WoW Forever?)
function RL:NoteMethod()
    if not (IsInGroup() and C_PartyInfo and C_PartyInfo.GetLootMethod and Enum.LootMethod) then return end
    local can = C_PartyInfo.IsLootMethodAvailable and C_PartyInfo.IsLootMethodAvailable(Enum.LootMethod.Masterlooter)
    cdb().lootSeen = { method = (C_PartyInfo.GetLootMethod()), master = can, leader = UnitIsGroupLeader("player") and true or false, at = time() }
end

----------------------------------------------------------------------
-- Announce the whole list in group chat (leader)
----------------------------------------------------------------------
function R:Announce()
    local s = self:Session()
    if not s then return end
    local byItem = {}
    for name, e in pairs(s.list) do
        for id in pairs(e.items) do
            byItem[id] = byItem[id] or {}
            table.insert(byItem[id], short(name))
        end
    end
    local lines, line = {}, "SR:"
    for id, names in pairs(byItem) do
        table.sort(names)
        local _, link = C_Item.GetItemInfo(id)
        local item = " " .. (link or ("item " .. id)) .. " "
        local part = item .. table.concat(names, ", ") .. ";"
        if #part > 240 then   -- one item with a long list: as many names as fit, then "+N" (Sol review)
            local shown = {}
            for i, nm in ipairs(names) do
                if #item + #table.concat(shown, ", ") + #nm + 8 > 240 then
                    part = item .. table.concat(shown, ", ") .. " +" .. (#names - i + 1) .. ";"
                    break
                end
                shown[#shown + 1] = nm
            end
        end
        if #line + #part > 250 then lines[#lines + 1] = line; line = "SR:" end
        line = line .. part
    end
    if line ~= "SR:" then lines[#lines + 1] = line end
    if #lines == 0 then say("Soft reserve: nothing reserved yet."); return end
    for i, l in ipairs(lines) do C_Timer.After((i - 1) * 0.4, function() say(l) end) end
end

----------------------------------------------------------------------
-- Right-click menu on a Loot-tab item
----------------------------------------------------------------------
function R:ItemMenu(owner, id)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local s = self:Session()
    local _, link = C_Item.GetItemInfo(id)
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle(link or ("item " .. id))
        if self.Loot:CanRun() and IsInGroup() then
            local on = self.Loot.hard()[id]
            root:CreateButton(on and "Not hard reserved any more" or "Hard reserve: nobody rolls on it", function() self.Loot:SetHard(id, not on and true or nil) end)
        end
        if not s then
            root:CreateButton("No reserve open: the leader opens one on the Reserve tab", function() end)
            return
        end
        local mine = self:Mine(id)
        if not mine or mine.spec ~= "ms" then root:CreateButton("Reserve: main spec", function() R:Set(id, "ms") end) end
        if not mine or mine.spec ~= "os" then root:CreateButton("Reserve: off spec", function() R:Set(id, "os") end) end
        if mine then root:CreateButton("Remove my reserve", function() R:Set(id, nil) end) end
        local text, n = self:WhoText(id)
        if n > 0 then root:CreateTitle("Reserved by: " .. text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    end)
end

----------------------------------------------------------------------
-- Import box (movable, kept where it's left: VoidMove.lua)
----------------------------------------------------------------------
local importBox
function R:ShowImport()
    if not importBox then
        local f = CreateFrame("Frame", "VoidDungeonImport", UIParent)
        f:SetSize(420, 240)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        local K = ns.Kit
        K.Window(f, { title = K.ICE .. "Import from softres.it|r", onClose = function() f.eb:ClearFocus(); f:Hide() end })   -- the kit's window
        local hint = J.text(f, 10)
        hint:SetPoint("TOPLEFT", 10, -(f.top + 6))
        hint:SetPoint("RIGHT", -10, 0)
        hint:SetWordWrap(true)
        hint:SetTextColor(0.7, 0.7, 0.75)
        hint:SetText("On softres.it, click the Gargul export button (or the CSV export), copy all of it and paste it here.")
        local field = CreateFrame("Frame", nil, f)   -- the paste field: the kit's input box
        field:SetPoint("TOPLEFT", 6, -(f.top + 34))
        field:SetPoint("BOTTOMRIGHT", -26, 36)
        K.Box(field, K.FIELD, K.EDGE, 6)
        local sf = K.Scroll(f)   -- the kit's scroll box (a long paste)
        sf:SetPoint("TOPLEFT", 10, -(f.top + 38))
        sf:SetPoint("BOTTOMRIGHT", -30, 40)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject(ChatFontNormal)
        eb:SetWidth(370)
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
        sf:SetScrollChild(eb)
        f.eb = eb
        local status = J.text(f, 10)
        status:SetPoint("BOTTOMLEFT", 10, 14)
        status:SetPoint("RIGHT", -170, 0)
        status:SetWordWrap(true)
        f.status = status
        local ok = K.GoldButton(f, "Import", 56, 22, function()   -- the one action here
            local n, people = R:Import(eb:GetText())
            if n then
                status:SetTextColor(0.4, 1, 0.4)
                status:SetText(("Imported %d reserves from %d players."):format(n, people))
                eb:SetText("")
                eb:ClearFocus()
            else
                status:SetTextColor(1, 0.4, 0.4)
                status:SetText(people)
            end
        end)
        ok:SetPoint("BOTTOMRIGHT", -70, 10)
        local close = J.button(f, "Close", function() eb:ClearFocus(); f:Hide() end)
        close:SetPoint("BOTTOMRIGHT", -10, 10)
        f:EnableMouse(true)
        if ns.Move then ns.Move(f, { db = function() return VoidMapDungeonDB end, key = "srImport" }) end
        importBox = f
    end
    importBox.status:SetText("")
    importBox:Show()
    importBox.eb:SetFocus()
end

----------------------------------------------------------------------
-- The Reserve tab (Side.lua draws the rows)
----------------------------------------------------------------------
local A = J.A
local function act(text, fn, r, g, b)
    return { text = text, r = r or A[1], g = g or A[2], b = b or A[3], click = fn }
end

function R:Entries(out)
    local s = self:Session()
    local function rolls()
        out[#out + 1] = { head = "Loot rolls" }
        out[#out + 1] = act("Roll box when a roll is called in chat: " .. (cdb().chatCalls ~= false and "on" or "off"), function()
            cdb().chatCalls = cdb().chatCalls == false
            changed()
        end)
        if not self.Loot:CanRun() then return end
        out[#out + 1] = act("Open the roll window", function() self.Loot:Open() end)
        out[#out + 1] = { text = self.Loot:RuleText() .. ". " .. self.Loot:MethodText(), r = 0.6, g = 0.6, b = 0.65, wrap = true }
    end
    out[#out + 1] = { head = "Soft reserve" }
    if not s then
        out[#out + 1] = { text = "No reserve is open. With one open, everyone reserves the items they'll roll on, and only they press Need.", r = 0.75, g = 0.75, b = 0.8, wrap = true }
        if isLeader() then
            for _, n in ipairs({ 1, 2, 3 }) do
                out[#out + 1] = act(("Open reserves: %d per person"):format(n), function() R:Start(n) end)
            end
            out[#out + 1] = act("Import a softres.it list", function() R:ShowImport() end)
        else
            out[#out + 1] = { text = "Your group leader opens it (they need VoidMap), or uses softres.it.", r = 0.6, g = 0.6, b = 0.65, wrap = true }
        end
        rolls()
        return
    end
    local leaderMe = self:IAmLeader()
    rolls()
    out[#out + 1] = { text = ("%d per person · leader %s"):format(s.max or 1, short(s.leader)), r = 0.8, g = 0.8, b = 0.85 }
    -- mine
    local mine = s.list[me()]
    local n = mine and count(mine.items) or 0
    out[#out + 1] = { head = ("Your reserves (%d/%d)"):format(n, s.max or 1) }
    if n == 0 then
        out[#out + 1] = { text = "Right-click an item on the Loot tab: main spec or off spec.", r = 0.6, g = 0.6, b = 0.65, wrap = true }
    else
        for id, it in pairs(mine.items) do
            local name, q, icon = J:Item(id)
            local c = ITEM_QUALITY_COLORS[q or 1] or { r = 1, g = 1, b = 1 }
            out[#out + 1] = { text = name or ("item " .. id), r = c.r, g = c.g, b = c.b, icon = icon, item = id,
                right = (it.spec == "os" and "OS" or "MS") .. (it.fit == false and " |cffff6060can't use|r" or ""),
                menu = function(owner) R:ItemMenu(owner, id) end }
        end
    end
    -- master loot: roll and give
    if self.ml then
        out[#out + 1] = { head = "Loot window (you're the master looter)" }
        for _, m in ipairs(self.ml) do
            local text, k = self:WhoText(m.id, true)
            out[#out + 1] = act(("Roll %s%s"):format(m.link, k > 0 and (" (" .. text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. ")") or ""), function() R:Roll(m) end, 0.95, 0.95, 0.95)
        end
        local r = self.rolling
        if r then
            local names = {}
            for name, v in pairs(r.rolls) do names[#names + 1] = name .. " " .. v end
            table.sort(names)
            out[#out + 1] = { text = (r.done and "Rolled: " or "Rolling: ") .. (#names > 0 and table.concat(names, ", ") or "waiting for /roll"), r = 0.8, g = 0.8, b = 0.85, wrap = true }
            if r.winner then out[#out + 1] = act("Give " .. r.link .. " to " .. r.winner, function() R:Give() end, 0.4, 1, 0.4) end
        end
    end
    -- everyone's, by item
    local byItem, order = {}, {}
    for name, e in pairs(s.list) do
        for id in pairs(e.items) do
            if not byItem[id] then byItem[id] = true; order[#order + 1] = id end
        end
    end
    table.sort(order)
    out[#out + 1] = { head = ("Everyone's reserves (%d items)"):format(#order) }
    for _, id in ipairs(order) do
        local name, q, icon = J:Item(id)
        local c = ITEM_QUALITY_COLORS[q or 1] or { r = 1, g = 1, b = 1 }
        local text = self:WhoText(id)
        out[#out + 1] = { text = name or ("item " .. id), r = c.r, g = c.g, b = c.b, icon = icon, item = id, right = "|cff33ff33" .. #self:Who(id) .. "|r",
            menu = function(owner) R:ItemMenu(owner, id) end }
        out[#out + 1] = { text = "   " .. text, r = 0.75, g = 0.75, b = 0.8, wrap = true }
    end
    -- who hasn't reserved yet (in the group)
    if IsInGroup() then
        local missing = {}
        for i = 1, GetNumGroupMembers() do
            local unit = IsInRaid() and ("raid" .. i) or (i == 1 and "player" or ("party" .. (i - 1)))
            local nm, rl = UnitName(unit)
            if nm then
                local full = nm .. "-" .. (rl and rl ~= "" and rl or realm())
                if not (s.list[full] and next(s.list[full].items)) then missing[#missing + 1] = nm end
            end
        end
        if #missing > 0 then
            table.sort(missing)
            out[#out + 1] = { text = "No reserve yet: " .. table.concat(missing, ", "), r = 0.6, g = 0.6, b = 0.65, wrap = true }
        end
    end
    if leaderMe then
        out[#out + 1] = { head = "Leader" }
        out[#out + 1] = act("Post the list in group chat", function() R:Announce() end)
        out[#out + 1] = act("Call out Need on others' reserves: " .. (s.callout ~= false and "on" or "off"), function()
            s.callout = s.callout == false
            changed()
        end)
        out[#out + 1] = act("Import a softres.it list", function() R:ShowImport() end)
        for _, k in ipairs({ 1, 2, 3 }) do
            if k ~= s.max then out[#out + 1] = act(("Change to %d per person"):format(k), function() R:SetMax(k) end) end
        end
        out[#out + 1] = act("Close reserves", function() R:Close() end, 1, 0.5, 0.4)
    else
        out[#out + 1] = act("Leave this reserve (forget it here)", function() cdb().sr = nil; changed() end, 0.7, 0.7, 0.75)
    end
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:RegisterEvent("CHAT_MSG_WHISPER")
ev:RegisterEvent("START_LOOT_ROLL")
ev:RegisterEvent("CHAT_MSG_LOOT")
ev:RegisterEvent("CHAT_MSG_SYSTEM")
ev:RegisterEvent("LOOT_OPENED")
ev:RegisterEvent("LOOT_CLOSED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("GROUP_LEFT")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:RegisterEvent("TRADE_SHOW")
ev:RegisterEvent("TRADE_ACCEPT_UPDATE")
ev:RegisterEvent("TRADE_CLOSED")
ev:RegisterEvent("UI_INFO_MESSAGE")
local CALL_EVENTS = { CHAT_MSG_RAID_WARNING = true, CHAT_MSG_RAID_LEADER = true, CHAT_MSG_RAID = true, CHAT_MSG_PARTY_LEADER = true,
    CHAT_MSG_PARTY = true, CHAT_MSG_INSTANCE_CHAT_LEADER = true, CHAT_MSG_INSTANCE_CHAT = true }
for e in pairs(CALL_EVENTS) do ev:RegisterEvent(e) end
local TRADE_EVENTS = { TRADE_SHOW = true, TRADE_ACCEPT_UPDATE = true, TRADE_CLOSED = true, UI_INFO_MESSAGE = true }
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
    if CALL_EVENTS[event] then R.Loot:OnChat(a1, a2, event) return end
    if TRADE_EVENTS[event] then R.Loot:OnTrade(event, a1, a2) return end
    if event == "PLAYER_LOGOUT" then R.Loot:Save() return end
    if event == "PLAYER_LOGIN" then R.Loot:Load() end
    if event == "CHAT_MSG_ADDON" then
        if a1 == PREFIX and type(a2) == "string" and a4 and key(a4) ~= me() then handle(a2, key(a4), a4) end
    elseif event == "CHAT_MSG_WHISPER" then
        if type(a1) == "string" and type(a2) == "string" then whisper(a1, a2) end
    elseif event == "START_LOOT_ROLL" then
        onRollStart(a1)
    elseif event == "CHAT_MSG_LOOT" then
        if type(a1) == "string" then
            onLootMsg(a1)
            R.Loot:OnLoot(a1)
        end
    elseif event == "CHAT_MSG_SYSTEM" then
        onSystem(a1)
    elseif event == "LOOT_OPENED" then
        R.Loot:NoteMethod()
        onLootOpened()
    elseif event == "LOOT_CLOSED" then
        R.ml = nil
        changed()
    elseif event == "PLAYER_LOGIN" or event == "GROUP_ROSTER_UPDATE" then
        -- back after a /reload in a group, or just joined one: ask whether a reserve is open, once
        -- per group (a late joiner found nothing before: Sol review)
        if not IsInGroup() then R.askedGroup = nil; return end
        if R.askedGroup then return end
        R.askedGroup = true
        local s = R:Session()
        if s and R:IAmLeader() then return end
        C_Timer.After(3, function() send("Q|" .. (s and s.id or "?")) end)
    elseif event == "GROUP_LEFT" then
        -- left the group: a reserve that wasn't ours ends here
        R.askedGroup = nil
        cdb().wins = nil   -- the +1s belong to that group
        local s = R:Session()
        if s and not R:IAmLeader() then cdb().sr = nil; changed() end
    end
end)
