if (select(2, ...) or {}).retailOff then return end   -- VoidMap Dungeon/Gate.lua: the retail guide, off on WoW Forever
----------------------------------------------------------------------
-- Retail\Guide.lua: the retail dungeon guide beside the map. "Dungeons" in the title bar.
--
-- The map is Blizzard's own dungeon map (with its boss pins and floors); the side shows, for the dungeon you pick
-- (or the one you're in):
--   Bosses  every boss (killed ones marked), click one: the Adventure Guide's overview for your role first, then
--           what everyone needs, and the map turns to the boss's floor
--   Loot    what drops for your spec (or every class), per boss, at the difficulty you pick
--   Keys    this season's Mythic+ dungeons: the time limit, your best run, your rating here, this week's affixes
-- "Entrance" sets a pin (or a VoidGPS route) on the dungeon's door. Data: Retail\Journal.lua.
----------------------------------------------------------------------
local _, ns = ...
local M, U, R = ns.M, ns.UI, ns.Retail
if not (M and U and R) then return end
local G = {}
ns.RetailGuide = G

local PAD = 8
local W, panel, scroll, content, lootBar, tabs, title, info, doorBtn
local tool, toolPick, floorBtn   -- the dungeon toolbar (over VoidMap's World / Continent / Zone bar while a dungeon shows)
local lines = {}
G.open, G.closedHere, G.waitLoot, G.waitSpell, G.lootTries = {}, {}, {}, {}, {}

local function cfg() return M:Config() end

----------------------------------------------------------------------
-- Where you are
----------------------------------------------------------------------
local function insideJID()
    local _, itype, _, _, _, _, _, gameMap = GetInstanceInfo()
    if itype ~= "party" and itype ~= "raid" then return nil end
    return gameMap and C_EncounterJournal.GetInstanceForGameMap and C_EncounterJournal.GetInstanceForGameMap(gameMap)
end

----------------------------------------------------------------------
-- The list: lines that wrap
----------------------------------------------------------------------
local function line(i)
    if lines[i] then return lines[i] end
    local l = CreateFrame("Button", nil, content)
    l:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    l.hl = U.Fill(l, 1, 1, 1, 0.06, "HIGHLIGHT")
    l.hl:SetAllPoints()
    l.icon = l:CreateTexture(nil, "ARTWORK")
    l.icon:SetSize(16, 16)
    l.text = U.Text(l, 11)
    l.text:SetWordWrap(true)
    l.text:SetNonSpaceWrap(false)
    l.right = U.Text(l, 10)
    l.right:SetJustifyH("RIGHT")
    l.right:SetPoint("TOPRIGHT", -4, -2)
    l:SetScript("OnEnter", function(self)
        local e = self.e
        if not e then return end
        if e.link then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetHyperlink(e.link)
            GameTooltip:Show()
        elseif e.tip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(e.tip[1], 1, 1, 1)
            for k = 2, #e.tip do GameTooltip:AddLine(e.tip[k], 0.8, 0.8, 0.8, true) end
            GameTooltip:Show()
        end
    end)
    l:SetScript("OnLeave", function() GameTooltip:Hide() end)
    l:SetScript("OnClick", function(self, button)
        local e = self.e
        if not e then return end
        if e.link and IsModifiedClick then
            if IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(e.link) return end
            if IsModifiedClick("DRESSUP") and DressUpItemLink then DressUpItemLink(e.link) return end
        end
        if e.click then e.click(button) end
    end)
    lines[i] = l
    return l
end

local function layout(list)
    local w = math.max(100, (scroll:GetWidth() or 300) - 6)
    content:SetWidth(w)
    local y = 0
    for i, e in ipairs(list) do
        local l = line(i)
        l.e = e
        local indent = (e.indent or 0) * 12 + 4
        l.icon:SetShown(e.icon ~= nil)
        l.text:ClearAllPoints()
        if e.icon then
            l.icon:SetTexture(e.icon)
            l.icon:ClearAllPoints()
            l.icon:SetPoint("TOPLEFT", indent, -2)
            l.text:SetPoint("TOPLEFT", indent + 20, -3)
        else
            l.text:SetPoint("TOPLEFT", indent, -3)
        end
        l.right:SetText(e.right or "")
        local rw = e.right and (l.right:GetStringWidth() + 10) or 0
        l.text:SetWidth(w - indent - (e.icon and 20 or 0) - rw - 6)
        l.text:SetFont(U.FONT, e.head and 11 or (e.size or 11), e.head and "OUTLINE" or "")
        l.text:SetText(e.text or "")
        if e.head then l.text:SetTextColor(U.A[1], U.A[2], U.A[3])
        else l.text:SetTextColor(e.r or 0.9, e.g or 0.9, e.b or 0.92) end
        local h = math.max(e.icon and 20 or 16, math.ceil(l.text:GetStringHeight()) + 6)
        l:SetHeight(h)
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", 0, -y)
        l:SetPoint("RIGHT", content, "RIGHT", 0, 0)
        l:EnableMouse(e.click ~= nil or e.link ~= nil or e.tip ~= nil)
        l:Show()
        y = y + h + (e.gap or 0)
    end
    for i = #list + 1, #lines do lines[i]:Hide(); lines[i].e = nil end
    content:SetHeight(math.max(1, y))
end

----------------------------------------------------------------------
-- The tabs' contents
----------------------------------------------------------------------
local function bossLines(out, d)
    local bosses = R:Bosses(d.id)
    if #bosses == 0 then
        out[#out + 1] = { text = R:Busy() and "Close the Adventure Guide to read this dungeon here."
            or "The Adventure Guide lists no bosses here.", r = 0.6, g = 0.6, b = 0.65 }
        return
    end
    local mine = R:MyRoleFlag()
    -- the next boss to kill is open by default (once per dungeon)
    if G.open[d.id] == nil then
        G.open[d.id] = {}
        for _, b in ipairs(bosses) do
            if not R:Killed(b.id) then G.open[d.id][b.id] = true break end
        end
    end
    local open = G.open[d.id]
    for _, b in ipairs(bosses) do
        local killed = R:Killed(b.id)
        out[#out + 1] = { text = ("%s%d  %s"):format(open[b.id] and "|cff4fd8ff-|r " or "|cff4fd8ff+|r ", b.n, b.name),
            r = killed and 0.5 or 1, g = killed and 0.62 or 0.82, b = killed and 0.5 or 0.3, gap = 1,
            right = killed and "|cff55cc55killed|r" or nil,
            tip = { b.name, "Click: the Adventure Guide's tips for your role, and the map turns to its floor." },
            click = function()
                open[b.id] = not open[b.id] or nil
                local m = R:BossSpot(d, b.id)
                if m and G.mode and W:GetMapID() ~= m and not InCombatLockdown() then W:SetMapID(m) end
                G:Draw()
            end }
        if open[b.id] then
            local o, okey = R:Overview(b, d, G:Diff(d))
            for sid in pairs(o.waiting) do G.waitSpell[sid] = okey end
            local function part(p, label)
                out[#out + 1] = { text = label, indent = 1, r = 0.55, g = 0.85, b = 1, size = 10 }
                if p.intro and p.intro ~= "" then out[#out + 1] = { text = p.intro, indent = 1, r = 0.88, g = 0.88, b = 0.9 } end
                for _, bl in ipairs(p.bullets) do out[#out + 1] = { text = "- " .. bl, indent = 2, r = 0.85, g = 0.85, b = 0.88 } end
            end
            local others = {}
            for _, p in ipairs(o.parts) do
                if p.flag == mine then part(p, "For you (" .. (R.ROLE_NAME[mine] or "you") .. ")") end
            end
            for _, p in ipairs(o.parts) do
                if p.flag ~= mine and not R.ROLE_NAME[p.flag] then part(p, p.title or "Everyone") end
            end
            for _, p in ipairs(o.parts) do
                if p.flag ~= mine and R.ROLE_NAME[p.flag] then
                    if G.allRoles then part(p, R.ROLE_NAME[p.flag]) else others[#others + 1] = R.ROLE_NAME[p.flag] end
                end
            end
            if #others > 0 then
                out[#out + 1] = { text = "Show the tips for " .. table.concat(others, ", "), indent = 1, r = 0.45, g = 0.7, b = 0.9, size = 10,
                    click = function() G.allRoles = true; G:Draw() end }
            end
            if #o.abilities > 0 then
                out[#out + 1] = { text = "Abilities: " .. table.concat(o.abilities, ", "), indent = 1, r = 0.6, g = 0.6, b = 0.66, size = 10 }
            end
            if #o.parts == 0 and #o.abilities == 0 then
                out[#out + 1] = { text = "The Adventure Guide has nothing on this boss.", indent = 1, r = 0.55, g = 0.55, b = 0.6, size = 10 }
            end
            -- our own boss sheet (Retail\Sheets: was VoidCheatSheet until 12-31): the short version and the tip for your role,
            -- and a line that opens the whole sheet (the user: "The cheat sheet is going to move into void map completely")
            local sh = G.Sheet(b.name)
            if sh then
                out[#out + 1] = { text = "Our cheat sheet", indent = 1, r = 1, g = 0.82, b = 0.3, size = 10 }
                if sh.tldr and sh.tldr ~= "" then out[#out + 1] = { text = sh.tldr, indent = 1, r = 0.88, g = 0.88, b = 0.9 } end
                local tip = (mine == 0 and sh.tank) or (mine == 2 and sh.healer) or sh.dps
                if tip and tip ~= "" then
                    out[#out + 1] = { text = (R.ROLE_NAME[mine] or "You") .. ": " .. tip, indent = 2, r = 0.85, g = 0.85, b = 0.88 }
                end
                out[#out + 1] = { text = "Open the full cheat sheet", indent = 1, r = 0.45, g = 0.7, b = 0.9, size = 10,
                    tip = { sh.name, "Every ability, the phases, positioning, wipes and the tips for each role." },
                    click = function() if SlashCmdList and SlashCmdList.VOIDCHEATSHEET then SlashCmdList.VOIDCHEATSHEET(sh.name) end end }
            end
            out[#out].gap = 6
        end
    end
end

-- our boss sheet for a boss name (Retail\Sheets\*.lua, VoidCheatSheetData), or nil: exact name first, then the
-- loose key the sheets use (lower case, spaces gone)
function G.Sheet(name)
    local D = rawget(_G, "VoidCheatSheetData")
    if not (D and type(name) == "string") then return nil end
    local e = D.byExactName and D.byExactName[name]
    if e then return e end
    local low = name:lower()
    return D.byName and (D.byName[low] or D.byName[(low:gsub("%s+", ""))]) or nil
end

local function lootLines(out, d)
    local res, key = R:Loot(d, G:Diff(d), cfg().ejAllClasses)
    if not res then
        out[#out + 1] = { text = R:Busy() and "Close the Adventure Guide to read the loot here." or "No loot here.", r = 0.6, g = 0.6, b = 0.65 }
        return
    end
    for id in pairs(res.missing) do G.waitLoot[id] = key end
    G.lootKey, G.lootComplete = key, res.complete
    if #res.items == 0 then
        out[#out + 1] = { text = cfg().ejAllClasses and "The Adventure Guide lists no loot here at this difficulty."
            or "Nothing here for your spec at this difficulty.", r = 0.6, g = 0.6, b = 0.65 }
        return
    end
    -- per boss, in the boss order
    local order, byBoss = {}, {}
    for _, b in ipairs(R:Bosses(d.id)) do order[#order + 1] = b; byBoss[b.id] = {} end
    local other = {}
    for _, it in ipairs(res.items) do
        local list = it.boss and byBoss[it.boss] or other
        list[#list + 1] = it
    end
    local function items(list)
        for _, it in ipairs(list) do
            local kind = it.slot or ""
            if it.armor and it.armor ~= "" then kind = kind ~= "" and (kind .. ", " .. it.armor) or it.armor end
            out[#out + 1] = { icon = it.icon, text = it.link or it.name or "loading...", link = it.link, indent = 1,
                right = kind ~= "" and ("|cff8c8c9e" .. kind .. "|r") or nil }
        end
    end
    for _, b in ipairs(order) do
        if #byBoss[b.id] > 0 then
            out[#out + 1] = { head = true, text = b.n .. "  " .. b.name }
            items(byBoss[b.id])
        end
    end
    if #other > 0 then
        out[#out + 1] = { head = true, text = "Any boss" }
        items(other)
    end
    out[#out + 1] = { text = "Shift-click: link it · Ctrl-click: try it on", r = 0.45, g = 0.45, b = 0.5, size = 9 }
end

----------------------------------------------------------------------
-- Quests (the user, 12-03: "are there no quests for dungeons in retail?"). The Adventure Guide has no quest
-- data and the game has no "this dungeon's quests" list; what it does tell addons, per map:
--   * your quest log: quests under the dungeon's heading, or with objectives / their map in the dungeon
--   * the quests on offer on the dungeon's map for this character (C_QuestLine.GetAvailableQuestLines: the same
--     data as the "!" pins Blizzard's own map draws there), after C_QuestLine.RequestQuestLinesForMap
----------------------------------------------------------------------
local asked = {}
local function floorsOf(d)
    local home = R:MapOf(d)
    if not home then return {} end
    local g = C_Map.GetMapGroupID(home)
    local out = {}
    for _, f in ipairs(g and C_Map.GetMapGroupMembersInfo(g) or {}) do out[#out + 1] = f.mapID end
    if #out == 0 then out[1] = home end
    return out
end

local function questProgress(qid)
    if C_QuestLog.IsComplete(qid) then return "|cff33ff33Done|r" end
    local objs = C_QuestLog.GetQuestObjectives(qid) or {}
    local done = 0
    for _, o in ipairs(objs) do if o.finished then done = done + 1 end end
    return #objs > 0 and ("|cff8c8c9e%d/%d|r"):format(done, #objs) or nil
end

local function questLines(out, d)
    local floors, isFloor = floorsOf(d), {}
    for _, m in ipairs(floors) do isFloor[m] = true end
    -- 1) in your log
    local onMap = {}
    for _, m in ipairs(floors) do
        for _, q in ipairs(C_QuestLog.GetQuestsOnMap and C_QuestLog.GetQuestsOnMap(m) or {}) do onMap[q.questID] = true end
    end
    local mine, want, header = {}, d.name:lower(), nil
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info then
            if info.isHeader then
                header = (info.title or ""):lower()
            elseif info.questID and not info.isHidden then
                local qm = GetQuestUiMapID and GetQuestUiMapID(info.questID)
                if header == want or onMap[info.questID] or (qm and isFloor[qm]) then mine[#mine + 1] = info end
            end
        end
    end
    out[#out + 1] = { head = true, text = "In your quest log" }
    for _, info in ipairs(mine) do
        local c = GetQuestDifficultyColor and GetQuestDifficultyColor(info.level or 0)
        local qid = info.questID
        out[#out + 1] = { text = ("[%d] %s"):format(info.level or 0, info.title or "?"), r = c and c.r, g = c and c.g, b = c and c.b,
            right = questProgress(qid),
            tip = { info.title or "?", "Click: track it (the arrow and the map point to it). Shift-click: link it in chat." },
            click = function()
                if IsShiftKeyDown() then
                    local link = GetQuestLink and GetQuestLink(qid)
                    if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
                    return
                end
                if C_QuestLog.AddQuestWatch then C_QuestLog.AddQuestWatch(qid) end
                C_SuperTrack.SetSuperTrackedQuestID(qid)
            end }
        for _, o in ipairs(C_QuestLog.GetQuestObjectives(qid) or {}) do
            if o.text and o.text ~= "" then
                out[#out + 1] = { text = o.text, indent = 1, size = 10, r = o.finished and 0.4 or 0.75, g = o.finished and 0.8 or 0.75, b = o.finished and 0.4 or 0.8 }
            end
        end
    end
    if #mine == 0 then out[#out + 1] = { text = "None for this dungeon.", r = 0.55, g = 0.55, b = 0.6 } end
    out[#out].gap = 6
    -- 2) on offer on the dungeon's map: only shown when the game lists any (live 12-03, a level 90 at Neltharion's
    -- Lair and Altar of Fangs, a level 10 at Deadmines: none; an always-empty heading was just noise)
    local seen, n, offers = {}, 0, {}
    for _, m in ipairs(floors) do
        if not asked[m] and C_QuestLine.RequestQuestLinesForMap then
            asked[m] = true
            C_QuestLine.RequestQuestLinesForMap(m)
        end
        for _, q in ipairs(C_QuestLine.GetAvailableQuestLines and C_QuestLine.GetAvailableQuestLines(m) or {}) do
            if not q.isHidden and not q.inProgress and q.questID and not seen[q.questID] then
                seen[q.questID] = true
                n = n + 1
                local floor = m
                offers[#offers + 1] = { text = q.questName or "?", r = 1, g = 0.82, b = 0.3,
                    right = q.questLineName and q.questLineName ~= "" and ("|cff8c8c9e" .. q.questLineName .. "|r") or nil,
                    tip = { q.questName or "?", "Click: the map turns to where it starts (the ! on the map)." },
                    click = function() if not InCombatLockdown() then W:SetMapID(floor) end end }
            end
        end
    end
    if n > 0 then
        out[#out + 1] = { head = true, text = "To pick up here" }
        for _, e in ipairs(offers) do out[#out + 1] = e end
    end
end

local function clock(sec)
    sec = math.floor(sec or 0)
    return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end

local function keyLines(out, d)
    local s = R:SeasonOf(d.id)
    if not s then
        out[#out + 1] = { text = "Not a Mythic+ dungeon this season.", r = 0.6, g = 0.6, b = 0.65 }
        return
    end
    local k = R:Keys(s)
    out[#out + 1] = { text = "Time limit: |cffffffff" .. clock(k.timeLimit) .. "|r" }
    if k.inTime then
        out[#out + 1] = { text = ("Your best: |cff55ff55+%d in %s|r (in time)"):format(k.inTime.level, clock(k.inTime.durationSec)) }
    end
    if k.overTime and not (k.inTime and k.inTime.level >= k.overTime.level) then
        out[#out + 1] = { text = ("Highest over time: |cffff9955+%d in %s|r"):format(k.overTime.level, clock(k.overTime.durationSec)) }
    end
    if not (k.inTime or k.overTime) then
        out[#out + 1] = { text = "No run here this season yet.", r = 0.6, g = 0.6, b = 0.65 }
    end
    if k.score and k.score > 0 then
        out[#out + 1] = { text = ("Your rating here: |cffffd200%d|r"):format(k.score) }
    end
    local aff = R:Affixes()
    if #aff > 0 then
        out[#out].gap = 6
        out[#out + 1] = { head = true, text = "This week" }
        for _, a in ipairs(aff) do
            out[#out + 1] = { text = a.name, r = 1, g = 0.82, b = 0.3, tip = { a.name, a.desc } }
            if a.desc and a.desc ~= "" then out[#out + 1] = { text = a.desc, indent = 1, r = 0.7, g = 0.7, b = 0.74, size = 10 } end
        end
    end
end

----------------------------------------------------------------------
-- Draw
----------------------------------------------------------------------
function G:Diff(d)
    local want = d.isRaid and cfg().ejDiffRaid or cfg().ejDiffDungeon
    local valid = R:Diffs(d)
    for _, e in ipairs(valid) do if e[1] == want then return want end end
    -- default: Mythic+ for this season's dungeons, else the highest the dungeon has
    if not d.isRaid and R:SeasonOf(d.id) then
        for _, e in ipairs(valid) do if e[1] == 8 then return 8 end end
    end
    return valid[#valid] and valid[#valid][1] or nil
end

local function drawLootBar(d)
    for _, b in ipairs(lootBar.btns) do b:Hide() end
    if G.tab ~= "loot" then lootBar:Hide() return end
    lootBar:Show()
    local cur = G:Diff(d)
    local x = 0
    for i, e in ipairs(R:Diffs(d)) do
        local b = lootBar.btns[i]
        if not b then
            b = U.Button(lootBar, "", nil, 18)
            lootBar.btns[i] = b
        end
        b:SetLabel(e[2])
        b:SetSelected(e[1] == cur)
        b:ClearAllPoints()
        b:SetPoint("LEFT", x, 0)
        b:SetScript("OnClick", function()
            if d.isRaid then cfg().ejDiffRaid = e[1] else cfg().ejDiffDungeon = e[1] end
            wipe(G.lootTries)
            G:Draw()
        end)
        b:Show()
        x = x + b:GetWidth() + 3
    end
    lootBar.spec:SetLabel(cfg().ejAllClasses and "Every class" or "My spec")
end

function G:Draw()
    if not (panel and panel:IsShown()) then return end
    G.lootQueued = nil
    if not self.cur then
        -- the season's list came in after the guide opened: start at its first dungeon
        local first = R:Season()[1]
        if first and first.id then return self:Show(first) end
    end
    local d = self.cur and R:Instance(self.cur.id)
    wipe(G.waitLoot); wipe(G.waitSpell)
    if not d then
        title:SetText("Dungeons")
        info:SetText("|cff8c8c9ePick a dungeon (the button on the right).|r")
        layout({})
        lootBar:Hide()
        return
    end
    title:SetText(d.name)
    local s = R:SeasonOf(d.id)
    local bits = {}
    if s then bits[#bits + 1] = "|cffffd200Mythic+ this season|r" end
    bits[#bits + 1] = d.isRaid and "raid" or "dungeon"
    local nb = #R:Bosses(d.id)
    if nb > 0 then
        local k = 0
        for _, b in ipairs(R:Bosses(d.id)) do if R:Killed(b.id) then k = k + 1 end end
        bits[#bits + 1] = k > 0 and (("%d/%d bosses killed"):format(k, nb)) or (nb .. " bosses")
    end
    if not R:MapOf(d) then bits[#bits + 1] = "no map in the game" end
    info:SetText("|cff8c8c9e" .. table.concat(bits, " · ") .. "|r")
    tabs.keys:SetShown(s ~= nil)
    if G.tab == "keys" and not s then G.tab = "bosses" end
    for k, b in pairs(tabs) do b:SetSelected(k == G.tab) end
    drawLootBar(d)
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, lootBar:IsShown() and -104 or -80)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 6)
    local out = {}
    if G.tab == "loot" then lootLines(out, d)
    elseif G.tab == "quests" then questLines(out, d)
    elseif G.tab == "keys" then keyLines(out, d)
    else bossLines(out, d) end
    layout(out)
end

----------------------------------------------------------------------
-- Picking a dungeon, the mode
----------------------------------------------------------------------
function G:Show(row)
    if not row or not row.id then return end
    wipe(G.lootTries)
    self.cur = row
    local d = R:Instance(row.id)
    if self.mode then
        local m = R:MapOf(d)
        -- the title names the dungeon only while its map is shown (no "Altar of Fangs" over Stormwind)
        if m and not InCombatLockdown() then W:SetMapID(m) end
        M:SetTitleOverride(m and W:GetMapID() == m and (d and d.name) or nil)
    end
    if scroll then scroll:SetVerticalScroll(0) end
    self:RefreshTool()
    self:Draw()
end

function G:SetMode(on)
    on = on and true or false
    if not panel then return end
    self.mode = on
    if on and not self.cur then
        local j = insideJID()
        local season = R:Season()
        self.cur = j and { id = j } or season[1]
    end
    M:SetSideOwner(on and panel or nil)
    if G.btn then G.btn:SetSelected(on) end
    self:RefreshTool()
    if on then
        if C_MythicPlus and C_MythicPlus.RequestMapInfo and not G.asked then
            G.asked = true
            C_MythicPlus.RequestMapInfo()
            -- this week's affixes are a separate ask (Blizzard_ChallengesUI asks both; Sol 12-03)
            if C_MythicPlus.RequestCurrentAffixes then C_MythicPlus.RequestCurrentAffixes() end
        end
        self:Show(self.cur)
    else
        M:SetTitleOverride(nil)
        -- back to where you are
        local here = C_Map.GetBestMapForUnit("player")
        if here and W:IsShown() and not InCombatLockdown() then W:SetMapID(here) end
    end
end

local function pickMenu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    GameTooltip:Hide()
    local curID = G.cur and G.cur.id
    local function isCur(row) return row.id == curID end
    local function pick(row) G:Show(row) end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        local season = R:Season()
        if #season > 0 then
            root:CreateTitle("Mythic+ this season")
            for _, s in ipairs(season) do
                if s.id then root:CreateRadio(s.name, isCur, pick, s) end
            end
        end
        for _, t in ipairs(R:Tiers()) do
            local sub = root:CreateButton(t.name or "?")
            if #t.dungeons > 0 then
                sub:CreateTitle("Dungeons")
                for _, row in ipairs(t.dungeons) do sub:CreateRadio(row.name, isCur, pick, row) end
            end
            if #t.raids > 0 then
                sub:CreateTitle("Raids")
                for _, row in ipairs(t.raids) do sub:CreateRadio(row.name, isCur, pick, row) end
            end
        end
        if R:Busy() then root:CreateTitle("(close the Adventure Guide to list every expansion)") end
    end)
end

local function goToDoor()
    local d = G.cur and R:Instance(G.cur.id)
    if not d then return end
    local door = R:Entrance(d.id)
    if not door then
        M:Print("The game shows no entrance for " .. d.name .. " on any zone map.")
        return
    end
    -- VoidMap's one arrow owner (Way.lua, 12-26): the GPS route when the GPS part runs; when it has no way there
    -- ("no known boat or zeppelin", live 12-03) or is off, the game's pin, so something is always on the map. (It used to
    -- set the pin AND start the route, and the route's first pin replaced it at once.)
    local ok, how = ns.Way:Go({ name = d.name, sub = "Entrance", map = door.map, x = door.x, y = door.y, zone = door.zone },
        { owner = "dungeon", gps = "prefer", silent = true })
    if ok and how == "route" then
        M:Print(("Map pin set: %s entrance, %s (%.1f, %.1f)."):format(d.name, door.zone or "?", door.x * 100, door.y * 100))
    elseif not ok then M:Print(d.name .. ": " .. (how or "the game won't take a pin there")) end
end

----------------------------------------------------------------------
-- The dungeon toolbar: "< World map", the dungeon picker, its floors. A dungeon map under VoidMap's World /
-- Continent / Zone bar showed every map above it, each with a dropdown (Azeroth v, Eastern Kingdoms v,
-- Quel'Thalas v, The Coiled Isle v, Vaults of Atal'Utek v, Altar of Fangs; the user, 12-03: "a whole bunch of
-- diff dropdowns at the top for dungeons"). Same bar as the WoW Forever dungeon view.
----------------------------------------------------------------------
-- the floors of the shown map, when it is this dungeon's map (its group)
local function dungeonFloors()
    local d = G.cur and R:Instance(G.cur.id)
    local home = d and R:MapOf(d)
    local m = W:GetMapID()
    if not (home and m) then return {}, m end
    local g = C_Map.GetMapGroupID(home)
    local list = g and C_Map.GetMapGroupMembersInfo(g) or {}
    for _, f in ipairs(list) do if f.mapID == m then return list, m end end
    return {}, m
end

local function floorMenu(owner)
    local list = dungeonFloors()
    if #list < 2 or not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    GameTooltip:Hide()
    MenuUtil.CreateContextMenu(owner, function(_, root)
        for _, f in ipairs(list) do
            root:CreateRadio(f.name, function(id) return id == W:GetMapID() end,
                function(id) if not InCombatLockdown() then W:SetMapID(id) end end, f.mapID)
        end
    end)
end

function G:RefreshTool()
    if not tool then return end
    tool:SetShown(self.mode and true or false)
    if not self.mode then return end
    local d = self.cur and R:Instance(self.cur.id)
    toolPick:SetLabel((d and d.name or "Pick a dungeon") .. "  v")
    local list, m = dungeonFloors()
    if #list > 1 then
        local name = "?"
        for _, f in ipairs(list) do if f.mapID == m then name = f.name end end
        floorBtn:SetLabel("Floor: " .. name .. "  v")
        floorBtn:Show()
    else
        floorBtn:Hide()
    end
end

----------------------------------------------------------------------
-- Build
----------------------------------------------------------------------
local function build()
    W = WorldMapFrame
    panel = CreateFrame("Frame", nil, W)
    panel:SetFrameLevel(W.ScrollContainer:GetFrameLevel() + 20)
    U.Card(panel)
    panel:Hide()

    title = U.Text(panel, 13, "OUTLINE")
    title:SetPoint("TOPLEFT", PAD + 2, -8)
    title:SetTextColor(U.A[1], U.A[2], U.A[3])
    title:SetPoint("RIGHT", -PAD, 0)
    info = U.Text(panel, 10)
    info:SetPoint("TOPLEFT", PAD + 2, -30)
    info:SetPoint("RIGHT", -PAD, 0)

    tabs = {}
    local function tab(key, label, tip, anchor)
        local b = U.Button(panel, label, nil, 20, function() G.tab = key; wipe(G.lootTries); scroll:SetVerticalScroll(0); G:Draw() end, tip)
        if anchor then b:SetPoint("LEFT", anchor, "RIGHT", 3, 0) else b:SetPoint("TOPLEFT", PAD, -50) end
        tabs[key] = b
        return b
    end
    local a = tab("bosses", "Bosses", { "Bosses", "Every boss, and the Adventure Guide's tips for your role." })
    a = tab("quests", "Quests", { "Quests", "Your quests for this dungeon, and the ones the game offers you on its map." }, a)
    a = tab("loot", "Loot", { "Loot", "What drops here for your spec (or every class), per boss." }, a)
    tab("keys", "Keys", { "Mythic+", "Time limit, your best run this season, your rating here, this week's affixes." }, a)
    doorBtn = U.Button(panel, "Entrance", nil, 20, goToDoor,
        { "Entrance", "A pin on the dungeon's door (a GPS route when the GPS part is on)." })
    doorBtn:SetPoint("TOPRIGHT", -PAD, -50)

    lootBar = CreateFrame("Frame", nil, panel)
    lootBar:SetPoint("TOPLEFT", PAD, -76)
    lootBar:SetPoint("RIGHT", -PAD, 0)
    lootBar:SetHeight(20)
    lootBar.btns = {}
    lootBar.spec = U.Button(lootBar, "My spec", nil, 18, function()
        cfg().ejAllClasses = not cfg().ejAllClasses or nil
        wipe(G.lootTries)
        G:Draw()
    end, { "Whose loot", "Your spec's loot, or every class's." })
    lootBar.spec:SetPoint("RIGHT", 0, 0)
    lootBar:Hide()

    scroll = CreateFrame("ScrollFrame", nil, panel)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(300, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 40)))
    end)
    scroll:SetScript("OnSizeChanged", function() if panel:IsShown() then G:Draw() end end)
    G.tab = "bosses"

    G.btn = M:AddTitleButton("Dungeons", { "Dungeon guide", "Every dungeon and raid: the map, the bosses with tips for your role, the loot for your spec, your Mythic+ runs." },
        function() if G.mode then G.closedHere[insideJID() or 0] = true; G:SetMode(false) else G:SetMode(true) end end, 2)

    -- the dungeon toolbar, over VoidMap's (as the WoW Forever dungeon view does)
    tool = CreateFrame("Frame", nil, M.toolbar)
    tool:SetAllPoints(M.toolbar)
    tool:SetFrameLevel(M.toolbar:GetFrameLevel() + 100)   -- over Blizzard's Pin / Filter buttons
    ns.Kit.Box(tool, ns.Kit.NAVY, { 0, 0, 0, 0 }, 2)   -- the window's navy, opaque: covers Blizzard's Pin / Filter buttons under it
    tool:EnableMouse(true)
    local back = U.Button(tool, "< World map", nil, 20,
        function() G.closedHere[insideJID() or 0] = true; G:SetMode(false) end,
        { "Back to the world map", "Dungeon view off. It comes back when you open the map in a dungeon." })
    back:SetPoint("LEFT", 6, 0)
    toolPick = U.Button(tool, "", nil, 20, function(self) pickMenu(self) end,
        { "Pick a dungeon", "This season's Mythic+ dungeons, and every expansion's dungeons and raids." })
    toolPick:SetPoint("LEFT", back, "RIGHT", 8, 0)
    floorBtn = U.Button(tool, "", nil, 20, function(self) floorMenu(self) end, { "Floor", "This dungeon has several levels." })
    floorBtn:SetPoint("LEFT", toolPick, "RIGHT", 8, 0)
    local zin = U.Button(tool, "+", 22, 20, function() W.ScrollContainer:ZoomIn() end, { "Zoom in" })
    zin:SetPoint("RIGHT", -6, 0)
    local zout = U.Button(tool, "-", 22, 20, function() W.ScrollContainer:ZoomOut() end, { "Zoom out" })
    zout:SetPoint("RIGHT", zin, "LEFT", -3, 0)
    tool:Hide()
    -- a boss click or Blizzard's own pins can turn the floor: the bar follows
    if W.OnMapChanged then hooksecurefunc(W, "OnMapChanged", function() if G.mode then G:RefreshTool() end end) end

    -- Opening the map inside a dungeon or raid: the guide, at that dungeon (unless turned off there this session)
    W:HookScript("OnShow", function()
        local j = insideJID()
        if j and not G.closedHere[j] then
            if not (G.cur and G.cur.id == j) then G.cur = { id = j } end
            G:SetMode(true)
        elseif G.mode then
            G:Draw()
        end
    end)
    -- closing the map ends the guide (the next open is the world map, or the dungeon you're in)
    W:HookScript("OnHide", function()
        if not G.mode then return end
        G.mode = false
        M:SetSideOwner(nil)
        M:SetTitleOverride(nil)
        if G.btn then G.btn:SetSelected(false) end
        if tool then tool:Hide() end
    end)

    -- live: bosses killed, loot and spell text arriving, the season's dungeons
    local pending
    local function later(delay)
        if pending then return end
        pending = true
        C_Timer.After(delay or 0.3, function() pending = nil; G:Draw() end)
    end
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "ENCOUNTER_END", "BOSS_KILL", "EJ_LOOT_DATA_RECIEVED", "SPELL_TEXT_UPDATE",
        "CHALLENGE_MODE_MAPS_UPDATE", "MYTHIC_PLUS_CURRENT_AFFIX_UPDATE", "PLAYER_SPECIALIZATION_CHANGED",
        "QUESTLINE_UPDATE", "QUEST_LOG_UPDATE" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", function(_, event, a1)
        if not (panel:IsShown() and G.mode) then return end
        if event == "EJ_LOOT_DATA_RECIEVED" then
            -- an item this panel waits for, or the whole list (no item id) while the Loot tab shows one not complete:
            -- one read again per batch of events, at most 3 per list, at most one a second (feedback-no-redraw-loops;
            -- Sol 12-03: count reads, not events, and don't drop the list-wide event)
            local key = a1 and G.waitLoot[a1]
                or (not a1 and G.tab == "loot" and not G.lootComplete and G.lootKey) or nil
            if not key or G.lootQueued then return end
            G.lootTries[key] = (G.lootTries[key] or 0) + 1
            if G.lootTries[key] > 3 then return end   -- still missing after 3 reads: shown as it is
            G.lootQueued = true
            later(1)
        elseif event == "SPELL_TEXT_UPDATE" then
            local boss = a1 and G.waitSpell[a1]
            if not boss then return end
            R:Forget("overview", boss)
            later(0.5)
        elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
            if a1 == "player" then later() end
        elseif event == "QUESTLINE_UPDATE" or event == "QUEST_LOG_UPDATE" then
            -- only while the Quests tab shows (the log fires often): one redraw, coalesced
            if G.tab == "quests" then later(0.5) end
        else
            later()
        end
    end)
end

M:OnReady(build)

