----------------------------------------------------------------------
-- Data/Lookup.lua — VoidMap's data layer: the questions every part asks of the ONE copy of each kind of data
-- (merge stage 4, 2026-12-26; the user: "having the data in just one place for everything to access is the proper
-- way"). Loaded whatever parts run, so turning the dungeon guide off no longer hides entrances from the GPS, the
-- Quest Book or the Legacy page.
--
--   ns.Data.EntranceOf(name)   -> { {uiMap, x, y}, ... }, learned | nil   a dungeon's or raid's entrances (Data/Entrances.lua,
--                                  plus the ones learned by walking in, which the dungeon guide adds to that list);
--                                  "Scarlet Monastery" = the doors of all its wings; learned = true when the spots came
--                                  from players walking in (not shipped)
--   ns.Data.Dungeon(name)      -> { name, min, max, size, at } | nil   its levels and group size (the challenge texts'
--                                  spellings too: "Dire Maul: North" = "Dire Maul (North)", "The " optional)
--   ns.Data.IsClosed(name)     -> true for a raid WoW Forever hasn't opened yet (ONE list: the Quest Book and the
--                                  GPS each kept their own)
----------------------------------------------------------------------
local _, ns = ...
local D = ns.Data or {}
ns.Data = D

local FOREVER = (select(4, GetBuildInfo()) or 0) < 100000

-- Raids WoW Forever hasn't opened yet: the dungeon guide knows their loot, but nobody can go there (seen 2026-12-20:
-- "16+ slot bag" offered Zul'Gurub). Take one out here when it opens (VoidGear's OPEN_RAIDS is the same list the
-- other way round).
D.CLOSED = FOREVER and { ["Molten Core"] = true, ["Blackwing Lair"] = true, ["Zul'Gurub"] = true, ["Ahn'Qiraj"] = true,
    ["Ruins of Ahn'Qiraj"] = true, ["Temple of Ahn'Qiraj"] = true, ["Naxxramas"] = true } or {}
function D.IsClosed(name)
    return D.CLOSED[((name or ""):gsub("^The ", ""))] and true or false
end

-- The other faction's capitals: a spot there is never a place to send you (HARD rule: never the other faction's towns).
-- Class quests come in pairs that share their mobs, objects and items (Investigate the Alchemist Shop, Undercity =
-- Investigate the Blue Recluse, Stormwind), so the shared spawn list holds both towns; the user, 2026-12-28: "nothing
-- is telling me what to do" (every stop sat in Stormwind and was hidden). D.EnemyCity(uiMap) -> true for those maps.
local CITY_SIDE = { [1453] = "Alliance", [1455] = "Alliance", [1457] = "Alliance",   -- Stormwind, Ironforge, Darnassus
                    [1454] = "Horde", [1456] = "Horde", [1458] = "Horde" }          -- Orgrimmar, Thunder Bluff, Undercity
function D.EnemyCity(mapID)
    local side = CITY_SIDE[mapID]
    if not side then return false end
    local mine = UnitFactionGroup and UnitFactionGroup("player")
    return (mine == "Horde" or mine == "Alliance") and mine ~= side or false
end

function D.EntranceOf(name)
    if not name then return nil end
    for _, e in ipairs(ns.Entrances or {}) do
        if e.dungeon == name or e.name == name then return e.at, e.learned and true or nil end
    end
    -- "Scarlet Monastery" = the doors of all its wings ("Scarlet Monastery: Armory" ...): its quests share that name
    local all
    for _, e in ipairs(ns.Entrances or {}) do
        if (e.dungeon or ""):find(name .. ": ", 1, true) == 1 then
            all = all or {}
            for _, at in ipairs(e.at or {}) do all[#all + 1] = at end
        end
    end
    return all
end

local function bare(s) return (s or ""):gsub("^The ", "") end
function D.Dungeon(text)
    if not text then return nil end
    local list = ns.Entrances or {}
    local function find(n)
        for _, e in ipairs(list) do if e.name == n or e.dungeon == n then return e end end
        for _, e in ipairs(list) do if bare(e.name) == bare(n) then return e end end
    end
    -- the challenge text names some dungeons differently from the dungeon list ("Dire Maul: North" / "Dire Maul (North)")
    return find(text) or find((text:gsub(": (%a+)$", " (%1)"))) or find((text:gsub(":.*$", "")))
end

----------------------------------------------------------------------
-- Who gives and who takes back a quest: VoidMap's ONE giver store, Data/Givers.lua (tools/cmd/vmap-givers; the quest
-- guide and the dungeon guide each shipped their own copy until 12-26).
--   ns.Data.Giver(qid)   -> the record (giver, m, x, y, how, turnin, tm, tx, ty, gk, gid, gdrop, gin, ... ) | nil
--   ns.Data.Start(qid)   -> { kind "n"/"o"/"i", id, name, uiMap, x, y [, instance, atlas map, number] } | nil
--   ns.Data.TurnIn(qid)  -> the same for who takes it back
--   (the dungeon guide's format; an item start names the NPC that drops it; uiMap 0 = inside an instance)
----------------------------------------------------------------------
function D.Giver(qid) return qid and ns.Givers and ns.Givers[qid] or nil end

function D.Start(qid)
    local r = D.Giver(qid)
    if not r then return nil end
    if r.gk == "i" then   -- (src: where the item comes from, see ItemStart; "n" when an NPC drops it)
        return { "i", r.gid or 0, r.gdrop or "", r.gdm or 0, r.gdx or 0, r.gdy or 0, r.gin, r.gat, r.gnum, src = r.gsrc or "n" }
    end
    if not r.giver or r.giver == "" then return nil end
    local kind = r.gk or (r.how == "object" and "o" or "n")
    if r.gin then return { kind, r.gid or 0, r.giver, 0, 0, 0, r.gin, r.gat, r.gnum } end
    return { kind, r.gid or 0, r.giver, r.m or 0, r.x or 0, r.y or 0 }
end

-- An ITEM starts the quest (12-26, the user at Burning Shadows: the map and GPS sent him to a spot in Orgrimmar where
-- someone had opened the Eye of Burning Shadow; it drops from Gazz'uz in Skull Rock). Nobody stands anywhere: say where
-- the item comes from, and send people to that NPC or object when it has a spot.
--   ns.Data.ItemStart(qid)     -> { item = itemID, name = the item's name, from = the source's name, src = "n" an NPC
--                                  drops it / "o" found in an object / "c" comes out of an item / "q" a quest's reward /
--                                  "" unknown, m, x, y = the source's spot (nil without one), rq = the rewarding quest,
--                                  inside = the instance the dropper is in } | nil when no item starts it
--   ns.Data.ItemStartText(qid) -> "Eye of Burning Shadow (drops from Gazz'uz)" | nil
function D.ItemStart(qid)
    local r = D.Giver(qid)
    if not (r and r.gk == "i") then return nil end
    local spot = (r.gdm or 0) > 0 and r.gdx and r.gdy
    return { item = r.gid, name = r.giver, from = r.gdrop, src = r.gsrc or (r.gdrop and "n") or "",
        m = spot and r.gdm or nil, x = spot and r.gdx or nil, y = spot and r.gdy or nil, rq = r.grq, inside = r.gin }
end

local FROM = { n = "drops from %s", o = "found in %s", c = "comes out of %s", q = "reward from %s" }
-- "drops from Gazz'uz" / "found in Half-Buried Bottle" ... (src as ItemStart gives it) | nil
function D.ItemFrom(src, from)
    return from and from ~= "" and FROM[src or "n"] and FROM[src or "n"]:format(from) or nil
end
function D.ItemStartText(qid)
    local s = D.ItemStart(qid)
    if not s then return nil end
    local how = D.ItemFrom(s.src, s.from)
    if how and s.inside then how = how .. ", in " .. s.inside end
    return (s.name or "An item") .. " (" .. (how or "an item") .. ")"
end

function D.TurnIn(qid)
    local r = D.Giver(qid)
    if not (r and r.turnin and r.turnin ~= "") then return nil end
    local kind = r.tk or "n"
    if r.tin then return { kind, r.tid or 0, r.turnin, 0, 0, 0, r.tin, r.tat, r.tnum } end
    return { kind, r.tid or 0, r.turnin, r.tm or 0, r.tx or 0, r.ty or 0 }
end

----------------------------------------------------------------------
-- A quest's targets for the dungeon guide, { {role, id, name, item}, ... } (role k kill, o use, d / do drops the item
-- from an NPC / object, e / eo takes it back): VoidMap's ONE target table (Data/Mobs.lua ns.Targets), the ones it can't
-- place (Dungeon/Data/Quests.lua ns.TargetsInside: mobs inside a dungeon) and who takes it back (the giver store).
-- The dungeon guide shipped its own copy (QT) until merge stage 4 D3, 12-28. Built once per quest (the data never
-- changes; the dungeon guide asks while drawing).
----------------------------------------------------------------------
local ROLE = { k = "k", c = "k", o = "o", u = "o", d = "d", r = "d" }
local targetsOf = {}
function D.Targets(qid)
    if not qid then return {} end
    local out = targetsOf[qid]
    if out then return out end
    out = {}
    local seen = {}
    -- out = true: a dropper with a world spot (out in the open: VoidMap places it on the world map), not inside the dungeon
    local function add(role, id, name, item, out_)
        local k = role .. ":" .. id
        if seen[k] or type(name) ~= "string" or name == "" then return end
        seen[k] = true
        out[#out + 1] = { role, id, name, (item and item ~= 0) and item or nil, out = out_ or nil }
    end
    for _, r in ipairs(ns.Targets and ns.Targets[qid] or {}) do
        local role, key = ROLE[r[1]], r[2]
        local kind = type(key) == "string" and key:sub(1, 1)
        local id = type(key) == "string" and tonumber(key:sub(2))
        if role and id and (kind == "n" or kind == "o") then
            local obj = kind == "o"
            if role == "d" and obj then role = "do" end
            if (role == "k" and not obj) or (role == "o" and obj) or role == "d" or role == "do" then
                add(role, id, ns.MobNames and ns.MobNames[key], r[3], role == "d" or role == "do")
            end
        end
    end
    for _, t in ipairs(ns.TargetsInside and ns.TargetsInside[qid] or {}) do add(t[1], t[2], t[3], t[4]) end
    local ti = D.TurnIn(qid)
    if ti and type(ti[2]) == "number" and ti[2] ~= 0 then add(ti[1] == "o" and "eo" or "e", ti[2], ti[3]) end
    targetsOf[qid] = out
    return out
end

----------------------------------------------------------------------
-- A class's trainers, { {name, uiMap, x, y (0..1), faction A / H / AH}, ... }: from VoidMap's ONE place list
-- (Data/Places.lua ns.NPCS, rows titled "<Class> Trainer" with the trainer flag), the rule tools/cmd/vq-trainer used to
-- write a copy of (Quest/ForeverTrainer.lua's Trainers, until merge stage 4 D9, 12-28). Built once per class.
----------------------------------------------------------------------
local CLASS_TITLE = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
    SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }
local FACTIONS = { A = true, H = true, AH = true }
local trainersOf = {}
function D.ClassTrainers(classFile)
    local title = CLASS_TITLE[classFile or ""]
    if not title then return {} end
    local out = trainersOf[classFile]
    if out then return out end
    out = {}
    local want = title .. " Trainer"
    for _, r in ipairs(ns.NPCS or {}) do
        if r[2] == want and r[7] == 1 and FACTIONS[r[6]] then
            out[#out + 1] = { r[1], r[3], r[4] / 10000, r[5] / 10000, r[6] }
        end
    end
    table.sort(out, function(a, b) return a[1] < b[1] end)   -- (by name, as the old copy listed them)
    trainersOf[classFile] = out
    return out
end

----------------------------------------------------------------------
-- Object-first steps (the quest guide's ForeverSteps: load the Ruined Lifeboat before Negolash comes out): the step is
-- done once you hand in the object's little quest, for 20 minutes (the boss despawns, then it's the object again).
-- Kept per character in VoidMapGPSDB.stepDone["<player GUID>:<questID>"] = time(). The GPS search and the quest guide's
-- route plan both read it (merge stage 4, learned data, 12-28: only the GPS knew, and only while the GPS part ran).
--   ns.Data.StepDone(qid) -> true while the step counts as done
--   ns.Data.NoteStep(questID) -> the parent quest whose step that hand-in finished, or nil
----------------------------------------------------------------------
local STEP_FRESH = 20 * 60
local function stepKey(qid) return tostring(UnitGUID and UnitGUID("player") or "?") .. ":" .. tostring(qid) end
function D.StepDone(qid)
    local t = qid and VoidMapGPSDB and VoidMapGPSDB.stepDone and VoidMapGPSDB.stepDone[stepKey(qid)]
    return t and time() - t < STEP_FRESH or false
end
function D.NoteStep(questID)
    local vq = rawget(_G, "VoidQuest")
    local steps = vq and vq.ForeverSteps
    if not (steps and questID and VoidMapGPSDB) then return nil end
    for parent, s in pairs(steps) do
        local inLog = C_QuestLog and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(parent)
        if s.child == questID and inLog then
            local db = VoidMapGPSDB.stepDone or {}
            VoidMapGPSDB.stepDone = db
            for k, t in pairs(db) do if time() - t >= STEP_FRESH then db[k] = nil end end
            db[stepKey(parent)] = time()
            return parent
        end
    end
end
-- with the GPS part off, nobody else listens: note it here (the GPS's own listener notes it and turns its arrow)
if CreateFrame then
    local stepEv = CreateFrame("Frame")
    stepEv:RegisterEvent("QUEST_TURNED_IN")
    stepEv:SetScript("OnEvent", function(_, _, questID)
        if not ns.gpsOn then pcall(D.NoteStep, questID) end
    end)
end

----------------------------------------------------------------------
-- What a quest needs: VoidMap's ONE rules store, Data/Rules.lua (tools/cmd/vq-rules: lv, ml, r, c, pa, py, bf, ...)
-- and Data/Faction.lua (A / H / X). The dungeon guide shipped its own copy of these fields until 12-26.
--   ns.Data.Races(qid) -> the race bit mask, from the rules, else the one side the faction list gives it, else 0
----------------------------------------------------------------------
local SIDE_RACES = { A = 77, H = 178 }   -- Human, Dwarf, Night Elf, Gnome / Orc, Undead, Tauren, Troll (bit = race ID - 1)
function D.Races(qid)
    local r = ns.Rules and ns.Rules[qid]
    if r and r.r and r.r ~= 0 then return r.r end
    local side = ns.Faction and ns.Faction[qid]
    return SIDE_RACES[side] or 0
end

-- races bit mask -> "H" (Horde races only), "A" (Alliance races only) or "" (both / unknown)
local function sideOfMask(m)
    if not m or m <= 0 then return "" end
    local function has(race) return math.floor(m / 2 ^ (race - 1)) % 2 == 1 end
    local h = has(2) or has(5) or has(6) or has(8)
    local a = has(1) or has(3) or has(4) or has(7)
    if h and not a then return "H" elseif a and not h then return "A" end
    return ""
end

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local function split(s, sep)
    local out, i = {}, 1
    while true do
        local j = s:find(sep, i, true)
        out[#out + 1] = s:sub(i, (j or 0) - 1)
        if not j then return out end
        i = j + #sep
    end
end

-- a quest's reward names paired with its item IDs (ns.Quests fields 10 and 11, same order): "A, B", "choose: A / B",
-- "A; choose: B / C" (given first, then the choices), "unsplit: A / B" (which are a choice unknown: never "pick one").
-- -> { [itemID] = { name, pick } } | nil when there are more names than IDs. More IDs than names (12-30): items the quest
-- window showed that we have no name for go at the END of the list (tools/cmd/forever-quests), so the names pair with
-- the IDs from the front and the extras are left out.
local function rewardsOf(names, ids)
    local given, chosen = names, ""
    local u = names:match("^unsplit: (.*)$")
    if u then
        given = u:gsub(" / ", ", ")
    else
        local i = names:find("choose: ", 1, true)
        if i then given, chosen = trim(names:sub(1, i - 1)):gsub(";$", ""), names:sub(i + #"choose: ") end
    end
    local parts = {}
    for _, g in ipairs(split(given, ", ")) do g = trim(g); if g ~= "" then parts[#parts + 1] = { g, false } end end
    if chosen ~= "" then
        for _, c in ipairs(split(chosen, " / ")) do c = trim(c); if c ~= "" then parts[#parts + 1] = { c, true } end end
    end
    local idl = split(ids, ",")
    if #parts == 0 or #parts > #idl then return nil end
    local out = {}
    for i = 1, #parts do
        local id = idl[i]:match("^%d+$") and tonumber(idl[i])
        if id then out[id] = parts[i] end
    end
    return out
end

----------------------------------------------------------------------
-- Which quest gives an item (the GPS search: "Sword of Omen" -> the quest, its giver). Built from the ONE quest file
-- (Data/QuestInfo.lua rewards) and the giver store the first time it is asked; the GPS shipped its own generated
-- copy (GPS/Rewards.lua, tools/cmd/vgps-rewards) until 12-26.
--   ns.Data.RewardRows() -> { { item name, itemID, quest title, questID, min level, side "H"/"A"/"", pick one 1/0 }, ... }
--   sorted by item name, then quest; only quests whose giver has a spot (the GPS has nowhere to send you otherwise)
----------------------------------------------------------------------
local rewardRows
function D.RewardRows()
    if rewardRows then return rewardRows end
    rewardRows = {}
    local rules = ns.Rules or {}
    for qid, q in pairs(ns.Quests or {}) do
        local names, ids, g = q[10], q[11], D.Giver(qid)
        if type(names) == "string" and names ~= "" and type(ids) == "string" and ids ~= ""
            and g and g.giver and g.giver ~= "" and (g.m or 0) > 0 and g.x and g.y then
            local side = q[3] ~= "" and q[3] or sideOfMask(D.Races(qid))
            local minL = rules[qid] and rules[qid].ml or 0
            for item, p in pairs(rewardsOf(names, ids) or {}) do
                rewardRows[#rewardRows + 1] = { p[1], item, q[1], qid, minL, side, p[2] and 1 or 0 }
            end
        end
    end
    table.sort(rewardRows, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        return a[4] < b[4]
    end)
    return rewardRows
end

-- the dungeon guide's quest table ships without givers, turn-ins and rules (Dungeon/Data/Quests.lua fields 2-5, 6, 7,
-- 10, 13, 14): filled here from the one stores, in its own format, so its code reads them as before
-- (fields 1, 8, 9 since 12-26: the title and the rewards come from the one quest file, Data/QuestInfo.lua; a dungeon
-- quest that file lacks ships its own title, and no rewards)
function D.FillQuests(QI)
    local rules, quests = ns.Rules or {}, ns.Quests or {}
    for qid, q in pairs(QI or {}) do
        local r = rules[qid] or {}
        local f = quests[qid]
        if f then q[1] = f[1] end
        q[8], q[9] = f and f[10] or "", f and f[11] or ""
        q[2], q[3], q[4], q[5] = r.lv or 0, r.ml or 0, D.Races(qid), r.c or 0
        q[6] = D.Start(qid)
        q[7] = r.pa
        q[10] = r.py
        q[13] = r.bf
        q[14] = D.TurnIn(qid)
    end
end
