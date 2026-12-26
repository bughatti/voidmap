----------------------------------------------------------------------
-- VoidMap's dungeon guide (WoW Forever). It was the separate VoidDungeon addon until VoidMap 0.4.0 (the user,
-- 2026-12-02: "no need to continue with voiddungeon separately, it needs to be in voidmap properly and if
-- someone is on retail it doesnt load forever stuff"). Same pattern as VoidBounty -> VoidHonor (11-27).
--
-- ns.dungeonOff: every Dungeon\*.lua and the WoW Forever network files at VoidMap's root (WhisperNet, VoidNet,
-- Layer, VoidLayerCore, LayerHelp, VoidSwarm, VoidSwarmLink) return at their first line while it is set:
--   * on retail: none of it is for retail, so none of it runs there;
--   * while the old full VoidDungeon addon (before 1.0) is installed and on for this character: it carries the
--     same code and runs it on top of VoidMap as before, so nothing runs twice (two dungeon maps, two network
--     members, two marking boards). VoidDungeon 1.0 is a stub that only keeps its saved data.
--
-- The data: VoidDungeon's saved file (VoidDungeonDB, VoidMarkDB, VoidDungeonCharDB) can only be read while
-- VoidDungeon (the 1.0 stub) is installed and on. The first time both are loaded it is copied into VoidMap's
-- own (VoidMapDungeonDB, VoidMapMarkDB, VoidMapDungeonCharDB), once per account and once per character;
-- anything VoidMap already has is kept. The stub then says the player can remove it.
----------------------------------------------------------------------
local ADDON, ns = ...
local RETAIL = (select(4, GetBuildInfo()) or 0) >= 100000

-- the old full VoidDungeon (0.x) will load after us (it needs VoidMap): installed, on for this character, < 1.0
local function oldDungeonOn()
    local A = C_AddOns
    if not A then return false end
    local function call(fn, ...) if not fn then return nil end local ok, a, b, c, d, e = pcall(fn, ...) if ok then return a, b, c, d, e end end
    if A.DoesAddOnExist and not call(A.DoesAddOnExist, "VoidDungeon") then return false end
    local v = call(A.GetAddOnMetadata, "VoidDungeon", "Version")
    if not v then return false end                                   -- not installed
    if (tonumber(tostring(v):match("^(%d+)")) or 0) >= 1 then return false end   -- the 1.0 stub runs no code
    local on
    if A.GetAddOnEnableState then
        local st = call(A.GetAddOnEnableState, "VoidDungeon", UnitName("player")) or 0
        on = st > ((Enum and Enum.AddOnEnableState and Enum.AddOnEnableState.None) or 0)
    else
        on = select(4, call(A.GetAddOnInfo, "VoidDungeon")) and true or false
    end
    return on
end

ns.oldDungeon = not RETAIL and oldDungeonOn() or false
-- ns.dungeonPartOff (Parts.lua): the player unchecked "Dungeon guide" in VoidMap's parts
ns.dungeonOff = RETAIL or ns.oldDungeon or ns.dungeonPartOff or false
-- and the other way round (the user, 2026-12-02: "when someone is on forever it doesnt load retail"): the retail
-- dungeon guide (Retail\*.lua, the game's own Adventure Guide data) returns at its first line on WoW Forever
ns.retailOff = not RETAIL or ns.dungeonPartOff or false
-- the shared network files at VoidMap's root (WhisperNet, VoidNet, Layer, VoidLayerCore, LayerHelp, VoidSwarm,
-- VoidSwarmLink) return at their first line while ns.netOff is set. They run for the quest guide (both games: it ran
-- them as VoidQuest too) and for the WoW Forever dungeon guide. Every other addon carrying them never sets it.
ns.netOff = ns.dungeonOff and (ns.questOff ~= false) or false

-- the marking keys are in VoidMap's Bindings.xml (a binding file can't be per game): name them on retail too
if RETAIL then
    BINDING_HEADER_VOIDMARK = "VoidMap: mark the pack (WoW Forever only, does nothing here)"
    for _, b in ipairs({ "VoidMarkButton", "VoidMarkHover", "VoidMarkApply", "VoidMarkBar1", "VoidMarkBar2", "VoidMarkBar3",
        "VoidMarkBar4", "VoidMarkBar5", "VoidMarkBar6", "VoidMarkBar7", "VoidMarkBar8", "VoidMarkBar9" }) do
        _G["BINDING_NAME_CLICK " .. b .. ":LeftButton"] = b:gsub("^VoidMark", "") .. " (WoW Forever only)"
    end
    return
end

----------------------------------------------------------------------
-- moving the old saved data in
----------------------------------------------------------------------
local function copy(v, seen)
    if type(v) ~= "table" then return v end
    seen = seen or {}
    if seen[v] then return seen[v] end
    local t = {}
    seen[v] = t
    for k, x in pairs(v) do t[copy(k, seen)] = copy(x, seen) end
    return t
end

-- old -> new, in place: missing keys copied; a table both have gets the old one's missing entries (pins per
-- dungeon, learned mobs, entrance spots, ...)
local function merge(new, old, skip)
    for k, v in pairs(old) do
        if k ~= "movedToMap" and not (skip and skip[k]) then
            if new[k] == nil then
                new[k] = copy(v)
            elseif type(new[k]) == "table" and type(v) == "table" then
                for sk, sv in pairs(v) do if new[k][sk] == nil then new[k][sk] = copy(sv) end end
            end
        end
    end
end

local PAIRS = {   -- old global -> VoidMap's
    { "VoidDungeonDB", "VoidMapDungeonDB" },
    { "VoidMarkDB", "VoidMapMarkDB" },
    { "VoidDungeonCharDB", "VoidMapDungeonCharDB" },
}

local function migrate()
    local moved = false
    for _, p in ipairs(PAIRS) do
        local old = rawget(_G, p[1])
        if type(old) == "table" and not old.movedToMap then
            local new = rawget(_G, p[2])
            if type(new) ~= "table" then new = {}; rawset(_G, p[2], new) end
            -- marking picks learned before learning became opt-in (learnV < 2) were test clicks: Mark.lua drops them
            -- at its load, which may already have run when the stub loads after VoidMap, so they never come in (Sol)
            local skip = p[1] == "VoidMarkDB" and (tonumber(old.learnV) or 0) < 2 and { learned = true, learnV = true } or nil
            merge(new, old, skip)
            old.movedToMap = time()
            moved = true
        end
    end
    return moved
end
ns.MigrateDungeon = migrate   -- the test calls it

local told = false
local function tell()
    if told then return end
    told = true
    C_Timer.After(8, function()
        print("|cff00c7ffVoidMap|r: your VoidDungeon data (pins, runs, marking, BoE list) is now in VoidMap's dungeon guide."
            .. " The BoE list is kept per character: log in once on each character that used it, then you can remove VoidDungeon.")
    end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self, event, name)
    if event == "PLAYER_LOGIN" then
        self:UnregisterAllEvents()
        if ns.oldDungeon then
            C_Timer.After(10, function()
                print("|cff00c7ffVoidMap|r: the dungeon guide is part of VoidMap now. Update VoidDungeon in the CurseForge app"
                    .. " (it becomes a small file that hands your dungeon data to VoidMap); until then the old VoidDungeon runs it.")
            end)
        end
        return
    end
    -- VoidMap's own load comes before the dungeon files' (this frame is made first), so a stub loaded earlier is
    -- moved in before they read their data; a stub loading after VoidMap is merged into the same tables
    if ns.oldDungeon then return end   -- the old full addon keeps writing its own data: not yet
    if name == ADDON or name == "VoidDungeon" then
        if migrate() then tell() end
    end
end)
