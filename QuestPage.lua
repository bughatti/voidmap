----------------------------------------------------------------------
-- QuestPage.lua — read a whole quest beside the map.
--
-- Click a quest in the list: this page covers the list with the quest's title,
-- objectives (done ones green), its whole text, and its rewards, with Track,
-- Share and Abandon at the bottom and "< Quests" to go back. Scroll with the
-- mouse wheel. Built from the quest APIs, never by opening Blizzard's quest log
-- from addon code (that path can taint the objective tracker's item buttons).
--
-- VoidMap.ShowQuest(questID): other addons (VoidQuest's right-click) open it.
--
-- 2027-01-01 (the user picked the "one quest list, one quest page" mockup): the ONE quest page. Any quest, in your log
-- or not (WoW Forever / retail quest data): where it starts, what comes first, worth it or not, rewards, other VoidMap
-- players on it here, and a gold "Show the way". Every quest row opens it (the Quest Book, the zone lists, the guide's
-- right-click); right-click on a row still shows the way at once.
----------------------------------------------------------------------
local _, ns = ...
local M = ns.M
local U = ns.UI
local P = {}
ns.QuestPage = P

local W, page, body, child, qid
local lines = {}

local function safe(fn, ...)
    if not fn then return nil end
    local ok, a, b, c, d, e = pcall(fn, ...)
    if ok then return a, b, c, d, e end
end
local function secret(v) return issecretvalue and issecretvalue(v) end
-- money as coins: the global GetCoinTextureString doesn't exist on WoW Forever (C_CurrencyInfo has it; Sol 01-01)
local function coins(money)
    local f = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or rawget(_G, "GetCoinTextureString") or rawget(_G, "GetMoneyString")
    return f and safe(f, money) or nil
end

local function levelColor(level)
    local c = GetQuestDifficultyColor and GetQuestDifficultyColor(level or 0)
    if c then return c.r, c.g, c.b end
    return 1, 0.82, 0
end

-- text blocks in the scroll child, top to bottom
local y
local function add(text, size, r, g, b, gap, flags)
    P.n = (P.n or 0) + 1
    local fs = lines[P.n]
    if not fs then
        fs = child:CreateFontString(nil, "OVERLAY")
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        fs:SetSpacing(2)
        lines[P.n] = fs
    end
    fs:SetFont(U.FONT, size or 11, flags or "")
    fs:SetTextColor(r or 0.9, g or 0.9, b or 0.92)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", child, "TOPLEFT", 0, y)
    fs:SetWidth(child:GetWidth())
    fs:SetText(text)
    fs:Show()
    y = y - fs:GetStringHeight() - (gap or 8)
    return fs
end

local function head(text) return add(text, 11, U.A[1], U.A[2], U.A[3], 4, "OUTLINE") end

local function rewardsOf(id)
    local out = {}
    local xp = safe(GetQuestLogRewardXP, id)
    local money = safe(GetQuestLogRewardMoney, id)
    local bits = {}
    if xp and not secret(xp) and xp > 0 then bits[#bits + 1] = ("%s XP"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or xp) end
    if money and not secret(money) and money > 0 and coins(money) then bits[#bits + 1] = coins(money) end
    if #bits > 0 then out[#out + 1] = table.concat(bits, "    ") end
    local function items(count, info, label, kind)
        local n = safe(count, id) or 0
        if n > 0 and label then out[#out + 1] = label end
        for i = 1, n do
            local name, tex, num, quality = safe(info, i, id)
            if name and not secret(name) then
                local c = type(quality) == "number" and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
                if c and c.hex then name = c.hex .. name .. "|r" end
                -- kind + index: the row gets a hover area with the item's tooltip (rewardItem)
                out[#out + 1] = { text = ("|T%s:16:16:0:0|t %s%s"):format(tex or 134400, name, (num and num > 1) and (" x" .. num) or ""),
                    kind = kind, index = i }
            end
        end
    end
    items(GetNumQuestLogRewards, GetQuestLogRewardInfo, nil, "reward")
    items(GetNumQuestLogChoices, GetQuestLogChoiceInfo, "|cffffd200Choose one:|r", "choice")
    return out
end

-- Hover areas over reward rows: the item's tooltip (with the compare tooltip, like Blizzard's
-- quest log, QuestInfoRewardItemMixin:OnEnter), shift-click links it, ctrl-click tries it on.
-- (the user, 2026-11-11: "items you get from the quest, they dont show a tooltip")
local hovers = {}
local function itemLink(self) return safe(GetQuestLogItemLink, self.kind, self.index, qid) end
local function hoverEnter(self)
    if not qid then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local ok = pcall(GameTooltip.SetQuestLogItem, GameTooltip, self.kind, self.index, qid)
    if not ok or GameTooltip:NumLines() == 0 then
        local link = itemLink(self)
        if link then pcall(GameTooltip.SetHyperlink, GameTooltip, link) end
    end
    if GameTooltip:NumLines() == 0 then GameTooltip:Hide(); return end
    if GameTooltip_ShowCompareItem then pcall(GameTooltip_ShowCompareItem, GameTooltip) end
    GameTooltip:Show()
    self.UpdateTooltip = hoverEnter   -- pressing shift redraws (compare), like Blizzard's
end
local function hoverLeave(self)
    self.UpdateTooltip = nil
    GameTooltip:Hide()
end
local function hoverClick(self)
    local link = itemLink(self)
    if link and HandleModifiedItemClick then HandleModifiedItemClick(link) end
end
local function hoverFor(i, fs, row)
    local h = hovers[i]
    if not h then
        h = CreateFrame("Button", nil, child)
        h:SetScript("OnEnter", hoverEnter)
        h:SetScript("OnLeave", hoverLeave)
        h:SetScript("OnClick", hoverClick)
        hovers[i] = h
    end
    h.kind, h.index = row.kind, row.index
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", fs, "TOPLEFT", 0, 1)
    h:SetSize(math.min(fs:GetWidth(), fs:GetStringWidth() + 4), math.max(16, fs:GetStringHeight() + 2))
    h:Show()
end

function P:Render()
    if not (page and page:IsShown() and qid) then return end
    -- never twice at once: laying out the text can resize the page, whose size handler
    -- draws again; a nested draw mid-way doubled the text (seen in game 2026-11-07)
    if P.rendering then return end
    P.rendering = true
    local ok, err = pcall(P.Draw, P)
    P.rendering = false
    if not ok then geterrorhandler()(err) end
end

function P:Draw()
    for i = 1, #lines do lines[i]:Hide() end
    for i = 1, #hovers do hovers[i]:Hide() end
    P.n, y = 0, -2
    local idx = safe(C_QuestLog.GetLogIndexForQuestID, qid)
    local info = idx and safe(C_QuestLog.GetInfo, idx)
    local VQ = rawget(_G, "VoidQuest")
    local F = VQ and VQ.Forever
    local fi = F and F.Info and safe(F.Info, F, qid)
    if not info and not fi then
        add("Nothing known about this quest yet.", 11, 0.7, 0.7, 0.75)
        child:SetHeight(-y + 4)
        P:Buttons(false)
        return
    end
    local level = (info and info.level) or (F and safe(F.Level, F, qid)) or 0
    local r, g, b = levelColor(level)
    add((info and info.title) or fi.title or "?", 14, r, g, b, 4, "OUTLINE")
    local mapID = safe(GetQuestUiMapID, qid)
    local where = mapID and mapID > 0 and C_Map.GetMapInfo(mapID)
    local zone = (where and where.name) or (fi and fi.zone)
    local me = UnitLevel and UnitLevel("player") or 0
    add(("%s%s%s"):format(level > 0 and ("Level " .. level) or "Level not known yet",
        (level > 0 and me > 0) and (" · you are " .. me) or "", zone and (" · " .. zone) or ""), 10, 0.6, 0.6, 0.66, 6)
    local status = info and (safe(C_QuestLog.IsComplete, qid) and "|cff73d973Ready to turn in|r" or "|cff8fd6ffIn your log|r")
        or (F and safe(F.Status, F, qid) == "done" and "|cff8c8c9eDone|r") or nil
    local from = F and F.FromText and safe(F.FromText, F, qid)
    if status or from then
        add(table.concat({ status or "", (status and from) and "  ·  " or "", from and ("|cffc2cfddStarts " .. from .. "|r") or "" }), 11, 0.85, 0.85, 0.88, 12)
    end
    if not info then P:DrawOpen(VQ, F, fi); return end

    head(safe(C_QuestLog.IsComplete, qid) and "Ready to turn in" or "Objectives")
    local desc, todo = safe(GetQuestLogQuestText, idx)
    local objs = safe(C_QuestLog.GetQuestObjectives, qid) or {}
    if #objs > 0 then
        for _, o in ipairs(objs) do
            if o.text and o.text ~= "" then
                if o.finished then add("|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t " .. o.text, 11, 0.4, 1, 0.4, 3)
                else add("- " .. o.text, 11, 0.92, 0.92, 0.95, 3) end
            end
        end
        y = y - 6
    end
    if todo and not secret(todo) and todo ~= "" then add(todo, 11, 1, 1, 1, 12) end
    -- with VoidQuest on WoW Forever: an item this quest needs comes from another quest (the user,
    -- 2026-11-12: Catch of the Day's fish come from Jinar'Zillen's "Fish in a Bucket")
    local VQF = VoidQuest and VoidQuest.Forever
    local src = VQF and VQF.ItemSourceNote and safe(VQF.ItemSourceNote, VQF, qid)
    if src then add(src, 11, 1, 0.82, 0, 12) end

    if desc and not secret(desc) and desc ~= "" then
        head("Description")
        add(desc, 11, 0.85, 0.85, 0.88, 12)
    end

    local rw = rewardsOf(qid)
    if #rw > 0 then
        head("Rewards")
        local nh = 0
        for _, l in ipairs(rw) do
            if type(l) == "table" then
                local fs = add(l.text, 11, 0.92, 0.92, 0.95, 4)
                nh = nh + 1
                hoverFor(nh, fs, l)
            else
                add(l, 11, 0.92, 0.92, 0.95, 4)
            end
        end
    end
    P:Extras(VQ)
    child:SetHeight(-y + 8)
    P:Buttons(true)
end

-- worth it or not (QuestWorth: the rest of the chain, reputation) and other VoidMap players on it here (GroupUp)
function P:Extras(VQ)
    local W = VQ and VQ.Worth
    local wl = W and W.Lines and safe(W.Lines, W, qid)
    if type(wl) == "table" and #wl > 0 then
        head("Worth it?")
        for _, l in ipairs(wl) do add(tostring(l), 11, 0.85, 0.85, 0.88, 3) end
        y = y - 8
    end
    local G = VQ and VQ.GroupUp
    local here = G and G.Here and safe(G.Here, G, qid) or 0
    if type(here) == "number" and here > 0 then
        add(("%d other VoidMap player%s here on this quest: Group up asks them."):format(here, here == 1 and "" or "s"), 11, 0.53, 0.8, 1, 10)
    end
end

-- a quest you haven't taken: what it asks, what comes first, rewards (WoW Forever / retail quest data)
function P:DrawOpen(VQ, F, fi)
    local how = VQ and VQ.ForeverHow and VQ.ForeverHow[qid]
    if type(how) == "table" and type(how.t) == "string" and how.t ~= "" then
        head("What to do")
        add(how.t, 11, 1, 1, 1, 12)
    end
    local steps = F and F.ChainSteps and safe(F.ChainSteps, F, qid)
    if type(steps) == "table" and #steps > 0 then
        head("First you have to do")
        for _, l in ipairs(steps) do add(l, 11, 0.92, 0.92, 0.95, 3) end
        y = y - 8
    end
    local bits = {}
    local xp, money = tonumber(fi.xp), tonumber(fi.money)
    if xp and xp > 0 then bits[#bits + 1] = ("%s XP"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or xp) end
    if money and money > 0 and coins(money) then bits[#bits + 1] = coins(money) end
    local items = F.RewardText and safe(F.RewardText, F, qid)
    if #bits > 0 or items then
        head("Rewards")
        if #bits > 0 then add(table.concat(bits, "    "), 11, 0.92, 0.92, 0.95, 4) end
        if items then add(items, 11, 0.92, 0.92, 0.95, 4) end
        y = y - 8
    end
    P:Extras(VQ)
    child:SetHeight(-y + 8)
    P:Buttons(false)
end

-- the buttons: Show the way always; Track, Share and Abandon for a quest in your log
function P:Buttons(inLog)
    page.way:Show()
    page.track:SetShown(inLog)
    page.abandon:SetShown(inLog)
    if inLog then
        page.track:SetLabel(C_SuperTrack.GetSuperTrackedQuestID() == qid and "Tracking" or "Track")
        page.track:SetSelected(C_SuperTrack.GetSuperTrackedQuestID() == qid)
    end
    page.share:SetShown(inLog and C_QuestLog.IsPushableQuest and safe(C_QuestLog.IsPushableQuest, qid) and IsInGroup() or false)
end

-- show the way: the quest guide's own (the arrow to the objective, or to where the quest starts), else track it
function P:Way()
    if not qid then return end
    local VQ = rawget(_G, "VoidQuest")
    local F = VQ and VQ.Forever
    if F and F.Go and F.Info and F:Info(qid) then
        local ok, err = pcall(F.Go, F, qid)
        if not ok then geterrorhandler()(err) end
    elseif safe(C_QuestLog.GetLogIndexForQuestID, qid) then
        if C_QuestLog.AddQuestWatch then C_QuestLog.AddQuestWatch(qid) end
        C_SuperTrack.SetSuperTrackedQuestID(qid)
    end
    P:Render()
end

function P:Show(id)
    if not page or not id then return false end
    qid = id
    page:Show()
    body:SetVerticalScroll(0)
    P:Render()
    return true
end

function P:Hide() if page then page:Hide() end end
function P:Shown() return page and page:IsShown() end

-- Called by Quests.lua on layout: the page covers the quest list exactly (only while it's on the map: opened over
-- another list, P:ShowOver, it stays there).
function P:Place(listPanel, shown)
    if not page or page:GetParent() ~= W then return end
    page:ClearAllPoints()
    page:SetAllPoints(listPanel)
    if not shown then page:Hide() end
end

-- Open over another list (the Quest Book, the zone lists, 2027-01-01): the page covers that list, where you clicked,
-- and "< Back" returns to it; the world map isn't touched.
function P:ShowOver(id, over)
    if not (page and id and over and over.GetParent) then return false end
    page:SetParent(over)   -- a child of the list it covers: closing that window (Esc) closes the page too (Astra 01-01)
    page:SetFrameStrata(over:GetFrameStrata())
    page:SetFrameLevel((over:GetFrameLevel() or 1) + 20)
    page:ClearAllPoints()
    page:SetAllPoints(over)
    page.back:SetLabel("< Back")
    return P:Show(id)
end

function M.ShowQuest(id)
    if not (id and page) then return false end
    if page:GetParent() ~= W then   -- back to its place beside the map (it may have been open over a list)
        page:Hide()
        page:SetParent(W)
        page:SetFrameStrata(W:GetFrameStrata())
        page:SetFrameLevel(W.ScrollContainer:GetFrameLevel() + 40)
        page.back:SetLabel("< Quests")
    end
    local VQ = rawget(_G, "VoidQuest")
    local F = VQ and VQ.Forever
    if not safe(C_QuestLog.GetLogIndexForQuestID, id) and not (F and F.Info and safe(F.Info, F, id)) then return false end
    local c = M:Config()
    if not c.questPanel then c.questPanel = true end
    local mapID = safe(GetQuestUiMapID, id)
    if not W:IsShown() then
        if InCombatLockdown() or not OpenWorldMap then return false end   -- the game won't open it in combat
        OpenWorldMap(mapID and mapID > 0 and mapID or nil)
        if not W:IsShown() then return false end
    elseif mapID and mapID > 0 and W.GetMapID and W:GetMapID() ~= mapID and W.SetMapID then
        -- already open: go to this quest's zone too (the user, 2026-11-09: right-clicking a second
        -- quest showed its page but left the map on the first quest's zone)
        pcall(W.SetMapID, W, mapID)
    end
    if ns.Frame then ns.Frame:Layout() end
    return P:Show(id)
end

-- A quest row was clicked (the Quest Book, the zone lists, 2027-01-01): left = its page, right = show the way at once
-- (the quest guide's Go: the arrow to the objective, or to where it starts). The page can't open (combat, no data):
-- show the way instead.
function M.QuestClick(id, button, over)
    if not id then return end
    local VQ = rawget(_G, "VoidQuest")
    local F = VQ and VQ.Forever
    if button ~= "RightButton" then
        if over and P:ShowOver(id, over) then return end
        if M.ShowQuest(id) then return end
    end
    if F and F.Go then F:Go(id) end
end

M:OnReady(function()
    W = WorldMapFrame
    page = CreateFrame("Frame", nil, W)
    page:SetFrameLevel(W.ScrollContainer:GetFrameLevel() + 40)
    page:EnableMouse(true)
    U.Card(page)
    page:Hide()

    local back = U.Button(page, "< Quests", nil, 20, function() P:Hide() end, { "Back to your quests" })
    back:SetPoint("TOPLEFT", 8, -5)
    page.back = back

    body = CreateFrame("ScrollFrame", nil, page)
    body:SetPoint("TOPLEFT", 10, -32)
    body:SetPoint("BOTTOMRIGHT", -8, 34)
    child = CreateFrame("Frame", nil, body)
    child:SetSize(1, 1)
    body:SetScrollChild(child)
    body:SetScript("OnSizeChanged", function(self, w)
        child:SetWidth(w)
        C_Timer.After(0, function() P:Render() end)   -- after this layout pass
    end)
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(self, d)
        local max = math.max(0, child:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - d * 40)))
    end)

    -- bottom buttons: the gold one is the action (the Void look: gold = your action)
    local K = ns.Kit
    if K and K.GoldButton then
        page.way = K.GoldButton(page, "Show the way", 110, 22, function() P:Way() end)
    else
        page.way = U.Button(page, "Show the way", 100, 20, function() P:Way() end)
    end
    page.way:SetPoint("BOTTOMLEFT", 8, 8)
    page.track = U.Button(page, "Track", 70, 20, function()
        if not qid then return end
        if C_SuperTrack.GetSuperTrackedQuestID() == qid then
            C_SuperTrack.SetSuperTrackedQuestID(0)
        else
            if C_QuestLog.AddQuestWatch then C_QuestLog.AddQuestWatch(qid) end
            C_SuperTrack.SetSuperTrackedQuestID(qid)
        end
        P:Render()
    end, { "Track", "The arrow points at this quest. Click again to stop." })
    page.track:SetPoint("LEFT", page.way, "RIGHT", 6, 0)
    page.share = U.Button(page, "Share", 60, 20, function()
        if not qid then return end
        if InCombatLockdown() then M:Print("You can share quests after the fight."); return end
        local idx = C_QuestLog.GetLogIndexForQuestID(qid)   -- Blizzard's own QuestUtil.ShareQuest does this
        if idx and QuestLogPushQuest then QuestLogPushQuest(idx) end
    end, { "Share", "Offer this quest to your group." })
    page.share:SetPoint("LEFT", page.track, "RIGHT", 6, 0)
    -- Blizzard's own flow (QuestMapQuestOptions_AbandonQuest): select, mark, ask (the items
    -- version when the quest carries items), then put the old selection back. Leaving the
    -- abandoned quest selected is what the old version did.
    page.abandon = U.Button(page, "|cffff6060Abandon|r", 70, 20, function()
        if not qid then return end
        local old = C_QuestLog.GetSelectedQuest()
        C_QuestLog.SetSelectedQuest(qid)
        C_QuestLog.SetAbandonQuest()
        local title = safe(C_QuestLog.GetTitleForQuestID, C_QuestLog.GetAbandonQuest()) or ""
        local names = {}
        for _, item in ipairs(safe(C_QuestLog.GetAbandonQuestItems) or {}) do
            local n = C_Item and C_Item.GetItemNameByID and safe(C_Item.GetItemNameByID, item)
            if n then names[#names + 1] = n end
        end
        if #names > 0 then
            StaticPopup_Hide("ABANDON_QUEST")
            StaticPopup_Show("ABANDON_QUEST_WITH_ITEMS", title, table.concat(names, ", "))
        else
            StaticPopup_Hide("ABANDON_QUEST_WITH_ITEMS")
            StaticPopup_Show("ABANDON_QUEST", title)
        end
        C_QuestLog.SetSelectedQuest(old or 0)
    end, { "Abandon", "Asks first (Blizzard's own confirmation)." })
    page.abandon:SetPoint("BOTTOMRIGHT", -8, 8)

    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "QUEST_LOG_UPDATE", "SUPER_TRACKING_CHANGED", "GROUP_ROSTER_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
    ev:SetScript("OnEvent", function(_, e)
        if e == "SUPER_TRACKING_CHANGED" and _G.VoidLocateBusy then return end   -- our own marker (DungeonRoute.lua, Locate)
        if not page:IsShown() then return end
        -- the quest left the log (abandoned, turned in): back to the list, like Blizzard's own
        -- details panel (QuestMapFrame_ReturnFromQuestDetails)
        local VQ = rawget(_G, "VoidQuest")
        local F = VQ and VQ.Forever
        if qid and not safe(C_QuestLog.GetLogIndexForQuestID, qid) and not (F and F.Info and safe(F.Info, F, qid)) then
            qid = nil
            P:Hide()
            if ns.QuestList and ns.QuestList.Refresh then ns.QuestList:Refresh() end
            return
        end
        P:Render()
    end)
end)
