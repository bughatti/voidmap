-- ItemFind.lua -- what an item IS, for every search box (the user, 2026-12-19: "i cant search for 18 slot bags ...
-- anything like this i cant really search"). The boxes matched names only. Shared: edit _shared/ItemFind.lua, then
-- sync-libs -file _shared/ItemFind.lua copies it into each addon that carries it.
--
--   "18 slot bag", "18-slot", "16+ slot"    bags by size
--   "leather boots", "trinket", "recipe"    type and slot
--   "agility", "spell power", "food"        anything on the tooltip (deep = true: items you hold, not whole lists)
-- Every word has to fit; a name that holds exactly what you typed always counts, as before.
local _, ns = ...
local F = {}
ns.ItemFind = F

-- bag sizes, for bags the game hasn't loaded: WoW Forever's item table, ns.ForeverBags[itemID] = { slots, family,
-- questReward } from ForeverBags.lua (a shared file this addon carries next to this one; one table since 2026-12-28)

local function secret(v) return issecretvalue and issecretvalue(v) end

-- lower case, punctuation = a space, and sizes as one word: "18-Slot Bag" -> "18slot bag", "16+ slots" -> "min16slot"
function F.Norm(s)
    s = (s or ""):lower():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    s = (" " .. s .. " "):gsub("(%W)(%d+)%s*%+%s*%-?%s*slots?(%A)", "%1min%2slot%3"):gsub("(%W)(%d+)%s*%-?%s*slots?(%A)", "%1%2slot%3")
    s = s:gsub("'", ""):gsub("[^%w%s]", " ")
    s = s:gsub("off%s+hand", "offhand"):gsub("main%s+hand", "mainhand"):gsub("one%s+hand", "onehand"):gsub("two%s+hand", "twohand")
    return s
end

function F.Terms(q)
    local t = {}
    for w in F.Norm(q):gmatch("%S+") do t[#t + 1] = w end
    return t
end

-- "16+ slot leather bag" -> 16, true, "leather bag" (size, "or more", the rest); nil = no size asked for.
-- Fourth: the rest as typed ("traveler's backpack"), for a search the game does by name.
function F.Size(q)
    local n, plus, rest = nil, false, {}
    for _, w in ipairs(F.Terms(q)) do
        local a, b = w:match("^(%d+)slot$"), w:match("^min(%d+)slot$")
        if a or b then n, plus = tonumber(a or b), b ~= nil else rest[#rest + 1] = w end
    end
    local raw = n and (" " .. (q or ""):lower() .. " "):gsub("(%W)%d+%s*%+?%s*%-?%s*slots?(%A)", "%1%2", 1):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "") or nil
    return n, plus, table.concat(rest, " "), raw
end

local WORN = {
    INVTYPE_HEAD = "head helm helmet", INVTYPE_SHOULDER = "shoulder shoulders", INVTYPE_CHEST = "chest", INVTYPE_ROBE = "chest robe",
    INVTYPE_WAIST = "waist belt", INVTYPE_LEGS = "legs pants", INVTYPE_FEET = "feet boots", INVTYPE_WRIST = "wrist bracers",
    INVTYPE_HAND = "hands gloves", INVTYPE_NECK = "neck necklace amulet", INVTYPE_CLOAK = "back cloak cape",
    INVTYPE_FINGER = "finger ring", INVTYPE_TRINKET = "trinket", INVTYPE_SHIELD = "offhand shield",
    INVTYPE_HOLDABLE = "offhand", INVTYPE_WEAPONOFFHAND = "offhand weapon", INVTYPE_WEAPONMAINHAND = "mainhand weapon",
    INVTYPE_WEAPON = "onehand weapon", INVTYPE_2HWEAPON = "twohand weapon",
}
local QUALITY = { [0] = "poor grey gray junk", "common white", "uncommon green", "rare blue", "epic purple", "legendary orange" }

-- the tooltip's own words; nil while the game hasn't loaded the item
local function tipText(id, link)
    if not C_TooltipInfo then return nil end
    local ok, data
    if link and C_TooltipInfo.GetHyperlink then ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
    elseif id and C_TooltipInfo.GetItemByID then ok, data = pcall(C_TooltipInfo.GetItemByID, id) end
    if not (ok and type(data) == "table" and type(data.lines) == "table") then return nil end
    local out = {}
    for _, l in ipairs(data.lines) do
        for _, t in ipairs({ l.leftText or false, l.rightText or false }) do
            if t and not secret(t) and type(t) == "string" then
                if RETRIEVING_ITEM_INFO and t == RETRIEVING_ITEM_INFO then return nil end
                out[#out + 1] = t
            end
        end
    end
    return #out > 0 and table.concat(out, " ") or nil
end

-- how many slots a bag has, or nil
function F.Slots(id, link)
    local known = id and ns.ForeverBags and ns.ForeverBags[id]
    if known then return known[1] end
    local class = id and select(6, C_Item.GetItemInfoInstant(id))
    if class ~= 1 and class ~= 11 then return nil end
    local t = tipText(id, link)
    local n = t and F.Norm(t):match("(%d+)slot ")
    if t and not n and type(CONTAINER_SLOTS) == "string" then   -- other languages: the game's own line ("%d Platz %s")
        local p = CONTAINER_SLOTS:gsub("%%%d?%$?([ds])", "\1%1"):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("\1d", "(%%d+)"):gsub("\1s", ".")
        n = t:match(p)
    end
    return n and tonumber(n) or nil
end

local function words(id, link, deep)
    local bits = {}
    local ok, _, itemType, subType, equip, _, class = pcall(C_Item.GetItemInfoInstant, id)
    if ok then
        bits[1], bits[2], bits[3] = itemType or "", subType or "", WORN[equip or ""] or ""
        if class == 1 then bits[#bits + 1] = "bag" end
    end
    local q = C_Item.GetItemQualityByID and select(2, pcall(C_Item.GetItemQualityByID, id))
    local full = type(q) == "number" and not secret(q)
    if full then bits[#bits + 1] = QUALITY[q] or "" end
    local slots = F.Slots(id, link)
    if slots then
        bits[#bits + 1] = slots .. "slot"
        for n = 4, slots do bits[#bits + 1] = "min" .. n .. "slot" end
    elseif class == 1 or class == 11 then
        full = false      -- a bag whose size isn't known yet: ask again next time
    end
    if deep then
        local t = tipText(id, link)
        if t then bits[#bits + 1] = t else full = false end
    end
    return " " .. F.Norm(table.concat(bits, " ")):gsub("%s+", " ") .. " ", full
end

local cache = { {}, {} }
local part = { {}, {} }     -- when an answer without the item's quality (game hasn't loaded it) was last worked out
local PART_LIVE = 10        -- seconds it's good for: a list of thousands asks again on every letter typed
local nameCache = {}
local function normName(name)
    local n = nameCache[name]
    if not n then n = " " .. F.Norm(name) .. " "; nameCache[name] = n end
    return n
end
-- Does this item fit what was typed? terms = F.Terms(text), raw = the text in lower case.
-- deep: read its tooltip too (bags, bank, guild bank); leave it off for lists of thousands.
function F.Match(terms, raw, name, id, link, deep)
    name = (name or ""):lower()
    if raw and raw ~= "" and name:find(raw, 1, true) then return true end
    if not id or #terms == 0 then return false end
    local lvl = deep and 2 or 1
    local c, p, k = cache[lvl], part[lvl], deep and link or id
    local text, now = c[k], GetTime and GetTime() or 0
    if text and p[k] and now - p[k] > PART_LIVE and not deep then
        -- still not loaded: nothing new to learn, so a list of thousands isn't worked out again
        local q = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
        if type(q) ~= "number" then p[k] = now end
    end
    if not text or (p[k] and now - p[k] > PART_LIVE) then
        local full
        text, full = words(id, link, deep)
        c[k], p[k] = text, not full and now or nil      -- for good once the game has the whole item
    end
    local nm = normName(name)
    for _, w in ipairs(terms) do
        local whole = w:find("%d") ~= nil  -- "18" isn't "180"
        local find = " " .. w .. (whole and " " or "")
        if not nm:find(find, 1, true) then
            -- one or two letters: the name only, or half your bags light up while you type
            if #w < 3 and not whole then return false end
            if not text:find(find, 1, true)
                and not (w:sub(-1) == "s" and #w > 3 and text:find(" " .. w:sub(1, -2) .. " ", 1, true)) then return false end
        end
    end
    return true
end
