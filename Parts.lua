----------------------------------------------------------------------
-- VoidMap parts (the second merge, 2026-12-21, after VoidBars 2.0). VoidMap becomes ONE addon for "where am I, where
-- do I go, what do I do there": the world map, the dungeon guide (moved in 12-02, was VoidDungeon), the GPS (was
-- VoidGPS) and, next, the quest guide (VoidQuest). Same rules as VoidBars: one addon, one save, and the player checks
-- or unchecks the parts they want (the user, 12-20: "the ability for a person to check and uncheck which pieces they
-- want to keep").
--
-- A part is either INSIDE VoidMap (M.PART_MOVED[key]) or still its OWN addon until it moves:
--   inside   on / off saved per character (VoidMapCharDB.parts); an off part runs nothing
--   own      the game's own addon switch for this character (C_AddOns.EnableAddOn / DisableAddOn)
-- Either way a change takes a /reload. Turning a part off never deletes its settings.
--
-- "## LoadSavedVariablesFirst: 1" (VoidMap.toc): the saved data is there before the files run, so the parts are
-- decided here at file load and a part's files stand down on their first line (ns.gpsOn, ns.dungeonOff).
----------------------------------------------------------------------
local _, ns = ...
VoidMap = VoidMap or {}
local M = VoidMap

M.PARTS = {
    { key = "map", label = "World map", always = true, icon = "Interface\\Icons\\INV_Misc_Map_01",
      desc = "The world map in a Void window, with your quest list beside it." },
    { key = "dungeon", label = "Dungeon guide", icon = "Interface\\Icons\\INV_Misc_Book_09",
      desc = "Dungeon maps, bosses, loot, quests and marking the pack." },
    { key = "quest", label = "Quest guide", old = "VoidQuest", icon = "Interface\\Icons\\INV_Misc_Note_01",
      desc = "Your next step, where quests start and what they are worth." },
    { key = "gps", label = "GPS", old = "VoidGPS", icon = "Interface\\Icons\\INV_Misc_Spyglass_03",
      desc = "Type a place, an NPC or a service: a route there, through zones." },
}
M.PART_MOVED = { map = true, dungeon = true, gps = true, quest = true }   -- the parts whose code lives inside VoidMap now
M.OLD_STUB = { VoidGPS = 2, VoidQuest = 1 }   -- from this version on the old addon is only a stub that hands its data over
M.partRunning = {}                -- what runs this session (fixed at load: a change needs a reload)
M.partStart = {}                  -- each checkbox as it was when this session loaded (pending = moved since)
M.svFirst = type(VoidMapDB) == "table" or type(VoidMapCharDB) == "table"

-- the character for the game's addon switches: its GUID, as Blizzard's own AddOns list passes (a NAME is silently
-- ignored on WoW Forever, seen 12-20 in the VoidBars merge)
local function me() return (UnitGUID and UnitGUID("player")) or (UnitName and UnitName("player")) end

-- The old FULL addon (before its stub version) is installed and on for this character: the part's copy inside
-- VoidMap stays idle so nothing runs twice.
local function oldFullOn(name)
    local A = C_AddOns
    if not (A and A.GetAddOnMetadata) then return false end
    local ok, v = pcall(A.GetAddOnMetadata, name, "Version")
    if not ok or not v then return false end                                         -- not installed
    if (tonumber(tostring(v):match("^(%d+)")) or 0) >= (M.OLD_STUB[name] or 999) then return false end   -- the stub
    local ok2, st = pcall(A.GetAddOnEnableState, name, me())
    if not ok2 or type(st) ~= "number" then return false end
    return st > 0
end
M.oldGPS = oldFullOn("VoidGPS")
M.oldQuest = oldFullOn("VoidQuest")
M.OLD_RUNNING = { gps = M.oldGPS, quest = M.oldQuest }

-- installed in this game (GetAddOnInfo answers "MISSING" for an addon the list knows but the folder lacks)
local function installed(name)
    if not (C_AddOns and C_AddOns.GetAddOnInfo) then return false end
    local ok, n, _, _, _, reason = pcall(C_AddOns.GetAddOnInfo, name)
    return ok and n ~= nil and reason ~= "MISSING"
end

-- the game's own switch for an addon, this character (true = enabled)
local function addonEnabled(name)
    if not (C_AddOns and C_AddOns.GetAddOnEnableState) then return false end
    local ok, st = pcall(C_AddOns.GetAddOnEnableState, name, me())
    return ok and (tonumber(st) or 0) > 0
end

local function charParts()
    VoidMapCharDB = type(VoidMapCharDB) == "table" and VoidMapCharDB or {}
    if type(VoidMapCharDB.parts) ~= "table" then VoidMapCharDB.parts = {} end
    return VoidMapCharDB.parts
end

function M:PartByKey(key)
    for _, p in ipairs(M.PARTS) do if p.key == key then return p end end
end

-- state of a part: wanted (the checkbox), running (this session), where ("inside" / "own" / "old" / "missing")
function M:PartState(p)
    if p.always then return { wanted = true, running = true, where = "inside" } end
    if M.PART_MOVED[p.key] then
        if M.OLD_RUNNING[p.key] then return { wanted = true, running = true, where = "old" } end   -- on, by the old addon
        local w = charParts()[p.key]
        return { wanted = w ~= false, running = M.partRunning[p.key] and true or false, where = "inside",
                 start = M.partStart[p.key] }
    end
    if not installed(p.old) then return { wanted = false, running = false, where = "missing" } end
    local running = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(p.old) and true or false
    return { wanted = addonEnabled(p.old), running = running, where = "own", start = M.partStart[p.key] }
end

function M:SetPartWanted(p, on)
    if p.always then return end
    if M.PART_MOVED[p.key] then
        charParts()[p.key] = on and true or false
    elseif C_AddOns then
        if on then C_AddOns.EnableAddOn(p.old, me()) else C_AddOns.DisableAddOn(p.old, me()) end
    end
end

function M:PartChanged(s)
    return s.where ~= "missing" and s.start ~= nil and s.wanted ~= s.start
end

-- parts whose checkbox moved since this session loaded: a reload applies them
function M:PartsPending()
    local n = 0
    for _, p in ipairs(M.PARTS) do
        if M:PartChanged(M:PartState(p)) then n = n + 1 end
    end
    return n
end

-- the first time a part is inside VoidMap for this character:
--   dungeon  on (it has been part of VoidMap since 0.4.0)
--   gps      on if this character had VoidGPS on, or VoidMap is brand new here (nothing saved yet); off for a
--            character that used VoidMap without VoidGPS (no search box and rare alerts it never asked for)
local fresh = type(VoidMapDB) ~= "table"
local function firstTime(p)
    if p.key == "dungeon" then return true end
    if p.old and addonEnabled(p.old) then return true end
    return fresh
end

function M:OnLoadParts()
    local parts = charParts()
    for _, p in ipairs(M.PARTS) do
        if M.PART_MOVED[p.key] and not p.always and M.OLD_RUNNING[p.key] then
            M.partRunning[p.key] = false   -- the old full addon runs it
        elseif M.PART_MOVED[p.key] and not p.always then
            if parts[p.key] == nil then parts[p.key] = firstTime(p) end
            M.partRunning[p.key] = parts[p.key] and true or false
            M.partStart[p.key] = M.partRunning[p.key]
        elseif not p.always then
            M.partStart[p.key] = addonEnabled(p.old)
        end
    end
end
M:OnLoadParts()

-- read by the first line of every GPS\*.lua (they keep their own table: ns.GPS, which falls back to VoidMap's for the
-- shared helpers: ns.Move, ns.ItemFind, ns.CharSettings)
ns.gpsOn = M.partRunning.gps and not M.oldGPS or false
ns.GPS = setmetatable({}, { __index = ns })
-- read by Dungeon\Gate.lua
ns.dungeonPartOff = M.partRunning.dungeon == false
-- read by the first line of every Quest\*.lua: `if (select(2, ...) or {}).questOff then return end` (an "off" flag like
-- dungeonOff, so the tools that load a quest file with a bare table still run it). The quest code shares VoidMap's ns
-- (its own state lives in the global VoidQuest table); Dungeon\Gate.lua also reads it for the network files (netOff).
ns.questOff = not (M.partRunning.quest and not M.oldQuest)

----------------------------------------------------------------------
-- The GPS's saved data, handed over from VoidGPS once. VoidMap lists VoidGPS in OptionalDeps, so its 2.0 stub loads
-- FIRST and VoidGPSDB is already here: the first session runs on your own recent searches, errands, costs and rare log.
-- Top level only: a whole entry VoidMap lacks comes over; one it has stays as it is.
----------------------------------------------------------------------
local function copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copy(x) end
    return t
end
if ns.gpsOn then
    VoidMapGPSDB = type(VoidMapGPSDB) == "table" and VoidMapGPSDB or {}
    if not VoidMapGPSDB.fromVoidGPS and type(VoidGPSDB) == "table" then
        for k, v in pairs(VoidGPSDB) do
            if VoidMapGPSDB[k] == nil and k ~= "movedToMap" then VoidMapGPSDB[k] = copy(v) end
        end
        VoidMapGPSDB.fromVoidGPS = time and time() or true
        M.gpsHandedOver = true
    end
end

----------------------------------------------------------------------
-- The quest guide's saved data, handed over from VoidQuest once (its 1.0 stub loads first: OptionalDeps).
-- VoidQuestDB can be 5 MB (learned givers, crowd data, legacy), so it is MOVED, not copied: VoidMap takes the table
-- itself and the stub's own copy shrinks to a marker ({ movedToMap = time }), so the data isn't saved twice. When
-- VoidMap already has quest data of its own (another character used the quest part first), only what it lacks comes
-- over (top level, VoidMap's own keys win). Account-wide once; per character once per character.
----------------------------------------------------------------------
local function takeOver(oldName, newName, flag)
    local old = rawget(_G, oldName)
    if type(old) ~= "table" or old.movedToMap then return false end
    local new = rawget(_G, newName)
    if type(new) ~= "table" or next(new) == nil then
        rawset(_G, newName, old)                       -- the table itself: nothing copied
        new = old
    else
        for k, v in pairs(old) do
            if new[k] == nil then new[k] = v end         -- the old table is dropped right after: no copy needed
        end
    end
    new[flag] = time and time() or true
    rawset(_G, oldName, { movedToMap = time and time() or true })
    return true
end
if not ns.questOff then
    local a = takeOver("VoidQuestDB", "VoidMapQuestDB", "fromVoidQuest")
    local c = takeOver("VoidQuestCharDB", "VoidMapQuestCharDB", "fromVoidQuest")
    M.questHandedOver = a or c
end
