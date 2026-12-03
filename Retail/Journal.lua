if (select(2, ...) or {}).retailOff then return end   -- VoidMap Dungeon/Gate.lua: the retail guide, off on WoW Forever
----------------------------------------------------------------------
-- Retail\Journal.lua: the retail dungeon guide's data, all from the game's own Adventure Guide (the Encounter
-- Journal API) and the Mythic+ API. Nothing is shipped or guessed (the user, 2026-12-03: "go ahead with the retail
-- dungeons"; 2026-12-02: "i do want retail dungeons in it and when someone is on forever it doesnt load retail").
--
-- The journal's selection (tier, instance, difficulty, loot filter, slot filter) is one global state that
-- Blizzard's Adventure Guide uses too. Every read here goes through withEJ(): it reads nothing while the
-- Adventure Guide is open, and puts every one of those back afterwards.
--
-- Read once, kept (feedback-static-build-once-apply-changes): the dungeon list, each dungeon's bosses, each boss's
-- overview, each loot list. Live reads only for what changes: bosses killed, your Mythic+ runs.
----------------------------------------------------------------------
local _, ns = ...
local R = {}
ns.Retail = R

local EJ = C_EncounterJournal
local OVERVIEW = 3                                     -- headerType of an overview section (Blizzard_EncounterJournal)
local ROLE_FLAG = { TANK = 0, DAMAGER = 1, HEALER = 2 } -- GetSectionIconFlags()[1] per role (flagsByRole there)
R.ROLE_NAME = { [0] = "Tanks", [1] = "Damage", [2] = "Healers" }
-- DifficultyUtil.ID; the journal's own list (EJ_DIFFICULTIES) has the legacy raid sizes too (Sol 12-03)
R.DIFF_DUNGEON = { { 1, "Normal" }, { 2, "Heroic" }, { 23, "Mythic" }, { 8, "Mythic+" }, { 24, "Timewalking" } }
R.DIFF_RAID = { { 17, "LFR" }, { 7, "LFR" }, { 14, "Normal" }, { 15, "Heroic" }, { 16, "Mythic" },
    { 3, "10N" }, { 4, "25N" }, { 5, "10H" }, { 6, "25H" }, { 9, "40" }, { 33, "Timewalking" }, { 250, "World" } }
R.MAX_MAP_ID = 5000   -- 12.1.5's highest seen: ~2620 (map numbers read once, only when the journal gives no map)

local cache = { inst = {}, bosses = {}, overview = {}, loot = {} }
R._cache = cache   -- the test reads it

function R:Available() return EJ_GetInstanceInfo ~= nil and EJ ~= nil end

-- Blizzard's Adventure Guide is open: reading would change what it shows.
function R:Busy() return EncounterJournal and EncounterJournal.IsShown and EncounterJournal:IsShown() or false end

local function withEJ(fn, ...)
    if R:Busy() then return nil end
    local tier = EJ_GetCurrentTier and EJ_GetCurrentTier()
    local diff = EJ_GetDifficulty and EJ_GetDifficulty()
    local fClass, fSpec
    if EJ_GetLootFilter then fClass, fSpec = EJ_GetLootFilter() end
    local slot = EJ.GetSlotFilter and EJ.GetSlotFilter()
    local res = { pcall(fn, ...) }
    if tier and EJ_SelectTier and EJ_GetCurrentTier() ~= tier then EJ_SelectTier(tier) end
    -- the journal's instance and boss (it keeps them while closed)
    local J = EncounterJournal
    if J and J.instanceID and EJ_SelectInstance then
        EJ_SelectInstance(J.instanceID)
        if J.encounterID and EJ_SelectEncounter then EJ_SelectEncounter(J.encounterID) end
    end
    if diff and EJ_SetDifficulty and EJ_GetDifficulty() ~= diff then pcall(EJ_SetDifficulty, diff) end
    if EJ_SetLootFilter and fClass then EJ_SetLootFilter(fClass, fSpec or 0) end
    if slot and EJ.SetSlotFilter and EJ.GetSlotFilter() ~= slot then EJ.SetSlotFilter(slot) end
    if not res[1] then geterrorhandler()(res[2]) return nil end
    return unpack(res, 2)
end
R._withEJ = withEJ

----------------------------------------------------------------------
-- The dungeon list: this season's Mythic+ dungeons, then every expansion's dungeons and raids
----------------------------------------------------------------------
local function instanceRow(id, name)
    return { id = id, name = name }
end

-- This season's keystone dungeons (empty until the game sent the season: C_MythicPlus.RequestMapInfo)
function R:Season()
    local out = {}
    if not (C_ChallengeMode and C_ChallengeMode.GetMapTable) then return out end
    for _, cm in ipairs(C_ChallengeMode.GetMapTable() or {}) do
        local name, _, timeLimit, _, _, mapID = C_ChallengeMode.GetMapUIInfo(cm)
        local jid = mapID and EJ.GetInstanceForGameMap and EJ.GetInstanceForGameMap(mapID)
        if name then
            out[#out + 1] = { id = jid, name = name, cm = cm, timeLimit = timeLimit, gameMap = mapID }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Season dungeon by journal id (the Keys tab, the menu)
function R:SeasonOf(jid)
    if not jid then return nil end
    for _, s in ipairs(self:Season()) do if s.id == jid then return s end end
    return nil
end

-- Every tier (expansion) with its dungeons and raids, newest first. Read once.
function R:Tiers()
    if cache.tiers then return cache.tiers end
    local tiers = withEJ(function()
        local out = {}
        for t = 1, (EJ_GetNumTiers and EJ_GetNumTiers() or 0) do
            EJ_SelectTier(t)
            local tier = { name = EJ_GetTierInfo(t), dungeons = {}, raids = {} }
            for _, kind in ipairs({ { "dungeons", false }, { "raids", true } }) do
                local i = 1
                while true do
                    local id, name = EJ_GetInstanceByIndex(i, kind[2])
                    if not id then break end
                    local list = tier[kind[1]]
                    list[#list + 1] = instanceRow(id, name)
                    i = i + 1
                end
            end
            if #tier.dungeons + #tier.raids > 0 then table.insert(out, 1, tier) end
        end
        return out
    end)
    if tiers and #tiers > 0 then cache.tiers = tiers end
    return tiers or {}
end

----------------------------------------------------------------------
-- One dungeon: its map, its bosses
----------------------------------------------------------------------
function R:Instance(jid)
    if not jid then return nil end
    if cache.inst[jid] then return cache.inst[jid] end
    local name, _, _, _, _, _, areaMap, _, _, gameMap, _, isRaid = EJ_GetInstanceInfo(jid)
    if not name then return nil end
    local d = { id = jid, name = name, map = (areaMap or 0) > 0 and areaMap or nil, gameMap = gameMap,
        isRaid = isRaid and true or false }
    cache.inst[jid] = d
    return d
end

function R:Bosses(jid)
    if cache.bosses[jid] then return cache.bosses[jid] end
    local list = withEJ(function()
        EJ_SelectInstance(jid)
        local out, i = {}, 1
        while true do
            local name, _, eid, root = EJ_GetEncounterInfoByIndex(i, jid)
            if not eid then break end
            out[#out + 1] = { id = eid, name = name, root = root, n = i }
            i = i + 1
        end
        return out
    end)
    if list and #list > 0 then cache.bosses[jid] = list end
    return list or {}
end

-- The dungeon's map when the journal gives none (dungeonAreaMapID 0: Altar of Fangs, live 12-03): the dungeon map
-- whose boss pins (the game's own, GetEncountersOnMap) are this dungeon's bosses. Every dungeon map is read once.
function R:MapOf(d)
    if not d then return nil end
    if d.map then return d.map end
    if d.noMap then return nil end
    if not cache.bossMap then
        -- by map number, not under the world map: Midnight's dungeon maps (Altar of Fangs 2588-2590) aren't
        -- children of the cosmic map (live 12-03, VoidMap probe: found by number, missed by GetMapChildrenInfo)
        cache.bossMap = {}
        local want = { [Enum.UIMapType.Dungeon] = true, [Enum.UIMapType.Micro] = true, [Enum.UIMapType.Orphan] = true }
        for id = 1, R.MAX_MAP_ID do
            local mi = C_Map.GetMapInfo(id)
            if mi and want[mi.mapType] then
                for _, e in ipairs(EJ.GetEncountersOnMap and EJ.GetEncountersOnMap(id) or {}) do
                    if not cache.bossMap[e.encounterID] then cache.bossMap[e.encounterID] = id end
                end
            end
        end
    end
    for _, b in ipairs(self:Bosses(d.id)) do
        local m = cache.bossMap[b.id]
        if m then
            -- the floor group's first map, so the floor picker starts at the top
            local group = C_Map.GetMapGroupID(m)
            local first = group and C_Map.GetMapGroupMembersInfo(group)
            d.map = first and first[1] and first[1].mapID or m
            return d.map
        end
    end
    -- "no map" only once the bosses were really read (the Adventure Guide open = no read, ask again later; Sol)
    if cache.bosses[d.id] then d.noMap = true end
    return nil
end

-- Bosses killed: this lockout (the game's own check, as the Adventure Guide shows it)
function R:Killed(eid)
    return EJ.IsEncounterComplete and EJ.IsEncounterComplete(eid) or false
end

-- Which floor of the dungeon map a boss stands on (Blizzard's own boss pins), and where.
function R:BossSpot(d, eid)
    if not (d and d.map and EJ.GetEncountersOnMap) then return nil end
    local maps = { d.map }
    local group = C_Map.GetMapGroupID(d.map)
    for _, m in ipairs(group and C_Map.GetMapGroupMembersInfo(group) or {}) do
        if m.mapID ~= d.map then maps[#maps + 1] = m.mapID end
    end
    -- a dungeon whose maps aren't one floor group (Altar of Fangs: one map per boss): the boss-pin index
    local other = cache.bossMap and cache.bossMap[eid]
    if other then maps[#maps + 1] = other end
    for _, m in ipairs(maps) do
        for _, e in ipairs(EJ.GetEncountersOnMap(m) or {}) do
            if e.encounterID == eid then return m, e.mapX, e.mapY end
        end
    end
end

----------------------------------------------------------------------
-- A boss's overview: the Adventure Guide's "Overview" text, per role
----------------------------------------------------------------------
-- "intro $bullet;one $bullet;two" -> intro, { "one", "two" }
function R.Bullets(text)
    text = (text or ""):gsub("|cffffffff(.-)|r", "%1")
    local intro = text:match("^(.-)%$bullet;") or text
    local bullets = {}
    for b in text:gmatch("%$bullet;([^$]+)") do
        b = strtrim and strtrim(b) or b:match("^%s*(.-)%s*$")
        if b ~= "" then bullets[#bullets + 1] = b end
    end
    intro = strtrim and strtrim(intro) or intro:match("^%s*(.-)%s*$")
    return intro, bullets
end

-- { overview = bool, parts = { { flag, title, intro, bullets } }, abilities = { names }, waiting = { spellID } }, key
-- Read at a difficulty the dungeon has (diff, else its first valid one): the sections are filtered by the journal's
-- difficulty, and a dungeon difficulty left selected hid every section of a raid boss (The Voidspire, live 12-03).
function R:Overview(boss, d, diff)
    local key = boss.id .. ":" .. (diff or 0)
    if cache.overview[key] then return cache.overview[key], key end
    local o = withEJ(function()
        if d then
            EJ_SelectInstance(d.id)
            local want = diff
            if not (want and EJ_IsValidInstanceDifficulty(want)) then
                want = nil
                for _, e in ipairs(d.isRaid and R.DIFF_RAID or R.DIFF_DUNGEON) do
                    if EJ_IsValidInstanceDifficulty(e[1]) then want = e[1] break end
                end
            end
            if want and EJ_GetDifficulty() ~= want then
                EJ_SetDifficulty(want)
                -- Blizzard's Adventure Guide (loaded, even hidden) answers EJ_DIFFICULTY_UPDATE by selecting its own
                -- dungeon again (EncounterJournal_Refresh): ours goes back before anything is read (Sol 12-03)
                EJ_SelectInstance(d.id)
            end
        end
        return R:ReadOverview(boss)
    end)
    if not o then return { parts = {}, abilities = {}, waiting = {} }, key end
    if not next(o.waiting) then cache.overview[key] = o end   -- complete: kept; else read again when it's in
    return o, key
end

function R:ReadOverview(boss)
    local o = { parts = {}, abilities = {}, waiting = {} }
    local root = boss.root and boss.root > 0 and EJ.GetSectionInfo(boss.root)
    if root and root.headerType == OVERVIEW then
        o.overview = true
        local id = root.firstChildSectionID
        local guard = 0
        while id and guard < 40 do
            guard = guard + 1
            local s = EJ.GetSectionInfo(id)
            if not s then break end
            if not s.filteredByDifficulty then
                local flags = EJ.GetSectionIconFlags and EJ.GetSectionIconFlags(id)
                local intro, bullets = R.Bullets(s.description)
                if not s.description and s.spellID and s.spellID > 0 then o.waiting[s.spellID] = true end
                o.parts[#o.parts + 1] = { flag = flags and flags[1] or -1, title = s.title, intro = intro, bullets = bullets }
            end
            id = s.siblingSectionID
        end
        -- the abilities after the overview: their names
        local sib, g2 = root.siblingSectionID, 0
        while sib and g2 < 40 do
            g2 = g2 + 1
            local s = EJ.GetSectionInfo(sib)
            if not s then break end
            if s.headerType ~= OVERVIEW and not s.filteredByDifficulty and s.title and s.title ~= "" then
                o.abilities[#o.abilities + 1] = s.title
            end
            sib = s.siblingSectionID
        end
    elseif root then
        -- older content: no overview, only the ability headers
        local id, guard = boss.root, 0
        while id and guard < 40 do
            guard = guard + 1
            local s = EJ.GetSectionInfo(id)
            if not s then break end
            if not s.filteredByDifficulty and s.title and s.title ~= "" then o.abilities[#o.abilities + 1] = s.title end
            id = s.siblingSectionID
        end
    end
    return o
end

-- The player's role flag (0 tank, 1 damage, 2 healer)
function R:MyRoleFlag()
    local spec = GetSpecialization and GetSpecialization()
    local role = spec and GetSpecializationRole and GetSpecializationRole(spec)
    return ROLE_FLAG[role or ""] or 1
end

----------------------------------------------------------------------
-- Loot (your spec by default), per difficulty
----------------------------------------------------------------------
function R:SpecFilter()
    local spec = GetSpecialization and GetSpecialization()
    local specID = spec and GetSpecializationInfo and GetSpecializationInfo(spec)
    return select(3, UnitClass("player")), specID or 0
end

function R:Diffs(d)
    cache.diffs = cache.diffs or {}
    if cache.diffs[d.id] then return cache.diffs[d.id] end
    local valid = withEJ(function()
        EJ_SelectInstance(d.id)
        local out = {}
        for _, e in ipairs(d.isRaid and R.DIFF_RAID or R.DIFF_DUNGEON) do
            if EJ_IsValidInstanceDifficulty(e[1]) then out[#out + 1] = e end
        end
        return out
    end)
    if valid and #valid > 0 then cache.diffs[d.id] = valid end
    return valid or {}
end

-- items = { { id, name, link, icon, slot, armor, boss } }, missing = ids still loading
function R:Loot(d, diff, allClasses)
    local classID, specID = 0, 0
    if not allClasses then classID, specID = self:SpecFilter() end
    local key = table.concat({ d.id, diff or 0, classID, specID }, ":")
    if cache.loot[key] then return cache.loot[key], key end
    local res = withEJ(function()
        EJ_SelectInstance(d.id)
        if diff and EJ_IsValidInstanceDifficulty(diff) and EJ_GetDifficulty() ~= diff then
            EJ_SetDifficulty(diff)
            EJ_SelectInstance(d.id)   -- the Adventure Guide re-selected its own on EJ_DIFFICULTY_UPDATE (see Overview)
        end
        EJ_SetLootFilter(classID, specID)
        if EJ.ResetSlotFilter then EJ.ResetSlotFilter() end
        local items, missing = {}, {}
        for i = 1, (EJ_GetNumLoot and EJ_GetNumLoot() or 0) do
            local info = EJ.GetLootInfoByIndex(i)
            if info and info.itemID then
                items[#items + 1] = { id = info.itemID, name = info.name, link = info.link, icon = info.icon,
                    slot = info.slot, armor = info.armorType, boss = info.encounterID, quality = info.itemQuality }
                if not info.link then missing[info.itemID] = true end
            end
        end
        return { items = items, missing = missing }
    end)
    -- kept only when complete: every item has its link, and there is at least one (an empty list can be one the
    -- game is still sending: EJ_LOOT_DATA_RECIEVED without an item id, Sol 12-03)
    if res then res.complete = #res.items > 0 and not next(res.missing) end
    if res and res.complete then cache.loot[key] = res end
    return res, key
end

----------------------------------------------------------------------
-- Mythic+: time limit, your best this season, this week's affixes
----------------------------------------------------------------------
function R:Keys(s)
    if not (s and s.cm) then return nil end
    local k = { timeLimit = s.timeLimit }
    if C_MythicPlus and C_MythicPlus.GetSeasonBestForMap then
        local inTime, overTime = C_MythicPlus.GetSeasonBestForMap(s.cm)
        k.inTime, k.overTime = inTime, overTime
    end
    if C_MythicPlus and C_MythicPlus.GetSeasonBestAffixScoreInfoForMap then
        local _, best = C_MythicPlus.GetSeasonBestAffixScoreInfoForMap(s.cm)
        k.score = best
    end
    return k
end

function R:Affixes()
    local out = {}
    if not (C_MythicPlus and C_MythicPlus.GetCurrentAffixes and C_ChallengeMode.GetAffixInfo) then return out end
    for _, a in ipairs(C_MythicPlus.GetCurrentAffixes() or {}) do
        local name, desc = C_ChallengeMode.GetAffixInfo(a.id)
        if name then out[#out + 1] = { name = name, desc = desc } end
    end
    return out
end

----------------------------------------------------------------------
-- Entrances: where each dungeon's door is (the game's own entrance pins on zone maps). Found on the first ask,
-- for every dungeon at once, and kept.
----------------------------------------------------------------------
function R:Entrance(jid)
    if not cache.doors then
        -- by map number (Midnight's zones aren't under the world map: The Voidspire's door in Voidstorm was missed,
        -- live 12-03); a zone map's pin first, a city / sub-zone map's only when no zone shows that door
        cache.doors = {}
        local T = Enum.UIMapType
        local rank = { [T.Zone] = 1, [T.Micro] = 2, [T.Orphan] = 2 }
        for id = 1, R.MAX_MAP_ID do
            local mi = C_Map.GetMapInfo(id)
            local r = mi and rank[mi.mapType]
            if r then
                for _, e in ipairs(EJ.GetDungeonEntrancesForMap(id) or {}) do
                    local j, have = e.journalInstanceID, nil
                    have = j and cache.doors[j]
                    if j and e.position and (not have or have.rank > r) then
                        local x, y = e.position:GetXY()
                        cache.doors[j] = { map = id, zone = mi.name, x = x, y = y, name = e.name, rank = r }
                    end
                end
            end
        end
    end
    return cache.doors[jid]
end

-- A new item / spell text came in: forget the lists that waited for it (read again on the next draw)
function R:Forget(kind, key)
    if kind == "loot" then cache.loot[key] = nil
    elseif kind == "overview" then cache.overview[key] = nil end
end
