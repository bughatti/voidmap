if (select(2, ...) or {}).retailOff then return end   -- VoidMap Dungeon/Gate.lua: the retail dungeon guide (and its boss sheets) is off on WoW Forever or with the Dungeon guide part off
----------------------------------------------------------------------
-- Retail\Sheets\Move.lua: VoidCheatSheet's boss sheets are part of VoidMap's retail dungeon guide (2026-12-31; the user:
-- "The cheat sheet is going to move into void map completely"). Its saved data moves over once, here, before the sheet
-- files read it ("## LoadSavedVariablesFirst: 1"; VoidCheatSheet 3.0 is a stub that only keeps the old data loadable
-- and is in VoidMap's OptionalDeps, so it loads first):
--   VoidCheatSheetDB -> VoidMapSheetsDB, VoidCheatSheetCharDB -> VoidMapSheetsCharDB (VoidMap's own keys win; the same
--   deep merge as the VoidLayer / VoidScout groupings: a record differing only in nested data is kept).
-- An old FULL VoidCheatSheet (before 3.0) still loaded runs its own sheets: VoidMap's copy waits (Retail\Sheets\*.lua
-- check ns.oldSheets), so nothing shows twice.
----------------------------------------------------------------------
local _, ns = ...

local function oldFullLoaded()
    local A = C_AddOns
    if not (A and A.GetAddOnMetadata) then return false end
    local ok, v = pcall(A.GetAddOnMetadata, "VoidCheatSheet", "Version")
    if not ok or not v then return false end
    if (tonumber(tostring(v):match("^(%d+)")) or 0) >= 3 then return false end   -- the 3.0 stub runs no sheets
    local f = A.IsAddOnLoaded or IsAddOnLoaded
    local ok2, l = pcall(f, "VoidCheatSheet")
    return ok2 and l and true or false
end
ns.oldSheets = oldFullLoaded()
if ns.oldSheets then return end

local function recKey(r, depth)
    if type(r) ~= "table" then return type(r) .. ":" .. tostring(r) end
    depth = depth or 0
    if depth > 8 then return "table:" .. tostring(r) end
    local parts = {}
    for k, v in pairs(r) do parts[#parts + 1] = type(k) .. ":" .. tostring(k) .. "=" .. recKey(v, depth + 1) end
    table.sort(parts)
    return "{" .. table.concat(parts, "|") .. "}"
end
local function isList(t)   -- a sequence 1..n only (Astra 12-31: killed[encounterID] has number keys but is a map)
    if type(t) ~= "table" or next(t) == nil then return false end
    local n = 0
    for k in pairs(t) do
        if type(k) ~= "number" or k < 1 or k % 1 ~= 0 then return false end
        n = n + 1
    end
    for i = 1, n do if t[i] == nil then return false end end
    return true
end
local function mergeInto(new, old)
    if isList(new) and isList(old) then
        local have = {}
        for _, r in pairs(new) do have[recKey(r)] = true end
        for _, r in pairs(old) do
            local k = recKey(r)
            if not have[k] then new[#new + 1] = r; have[k] = true end
        end
        return
    end
    for k, v in pairs(old) do
        local cur = new[k]
        if cur == nil then new[k] = v
        elseif type(cur) == "table" and type(v) == "table" then mergeInto(cur, v) end
    end
end
local function takeOver(oldName, newName)
    local old = rawget(_G, oldName)
    if type(old) ~= "table" or old.movedToMap then return false end
    local new = rawget(_G, newName)
    if type(new) ~= "table" or next(new) == nil then
        rawset(_G, newName, old)
        new = old
    else
        mergeInto(new, old)
    end
    new.fromVoidCheatSheet = time and time() or true
    rawset(_G, oldName, { movedToMap = time and time() or true })
    return true
end
local a = takeOver("VoidCheatSheetDB", "VoidMapSheetsDB")
local c = takeOver("VoidCheatSheetCharDB", "VoidMapSheetsCharDB")
ns.sheetsHandedOver = a or c
VoidMapSheetsHandedOver = ns.sheetsHandedOver   -- (the VoidCheatSheet stub's chat line reads it)
