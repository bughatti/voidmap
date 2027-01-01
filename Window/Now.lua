----------------------------------------------------------------------
-- VoidMap window: Now (2026-12-28, stage 4 mockup "VoidMap opens to Now"; built for a live try on the user's mage).
--
-- One answer up front: the closest useful thing you can do from where you stand, with one gold Go button. Then two more
-- stops, each the closest from the one before. A small radar shows them around you (north up, like the map).
--
-- The rule (the user, 12-28): it must never get in the way or get stuck. "Sometimes you sidestep ... on the way there's
-- other quests, so I'm doing the other quests." So:
--   * it only shows when you open the window; it never sets an arrow, tracks a quest or speaks until you press Go
--     (or click one of the steps under it: that's you asking for that one);
--   * "Next" is never a fixed order: every 2 s (only while you look at it) it is whatever is closest to you NOW, from
--     the route planner's stops (your log's "do it" and turn-in spots, quests to pick up on your way). Wander off to
--     other quests and Next simply becomes one of those;
--   * right-click any step = "not now" (this session only; "bring back" undoes it).
-- The stops come from the quest guide's route planner (Quest/RoutePlan.lua, VoidQuest.Route.lastPlan, kept current as
-- you accept, finish and turn in quests); this page only picks the nearest. Nothing runs while the page is hidden.
----------------------------------------------------------------------
local _, ns = ...
local M = ns.M
local K = ns.Kit
if not (M and K and M.AddTab) then return end

local TICK = 2              -- seconds between "where are you now" checks, only while the page shows
local GOLD = { 1, 0.82, 0 }

local function VQ() return rawget(_G, "VoidQuest") end
local function Plan() local q = VQ(); return q and q.Route end
local function running() return M.partRunning and M.partRunning.quest and Plan() ~= nil end
local function secret(v) return issecretvalue and issecretvalue(v) end
local function safe(fn, ...)
    if not fn then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end

-- the window opens on Now once, so the first look is this page (afterwards it opens where you left it)
do
    VoidMapCharDB = type(VoidMapCharDB) == "table" and VoidMapCharDB or {}
    if not VoidMapCharDB.nowIntro then VoidMapCharDB.nowIntro = true; VoidMapCharDB.winTab = "now" end
end

----------------------------------------------------------------------
-- where things are
----------------------------------------------------------------------
local wpos = setmetatable({}, { __mode = "k" })   -- stop -> { continent, x, y } (world yards), worked out once
local function worldOf(map, x, y)
    if not (map and x and y and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local c, v = safe(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if not (c and v) then return nil end
    local wx, wy = v:GetXY()
    if not wx or secret(wx) then return nil end
    return { c, wx, wy }
end
local function stopPos(st)
    local p = wpos[st]
    if p == nil then p = worldOf(st.map, st.x, st.y) or false; wpos[st] = p end
    return p or nil
end
local function playerPos()
    local map = safe(C_Map.GetBestMapForUnit, "player")
    local p = map and safe(C_Map.GetPlayerMapPosition, map, "player")
    if not (p and p.GetXY) then return nil end
    local x, y = p:GetXY()
    if not x or secret(x) or (x == 0 and y == 0) then return nil end
    local w = worldOf(map, x, y)
    if w then w.map = map end
    return w
end
local FAR = 1e9
local function dist(a, b)
    if not (a and b) then return FAR end
    if a[1] ~= b[1] then return FAR / 2 end   -- another continent: last, never hidden
    local dx, dy = a[2] - b[2], a[3] - b[3]
    return math.sqrt(dx * dx + dy * dy)
end

local zoneNames = {}
local function zoneName(map)
    if not map then return "" end
    local n = zoneNames[map]
    if n == nil then local i = safe(C_Map.GetMapInfo, map); n = i and i.name or ""; zoneNames[map] = n end
    return n
end

----------------------------------------------------------------------
-- which stops count now
----------------------------------------------------------------------
local skipped = {}   -- "kind:qid" -> true, this session only
local function skipKey(st) return (st.kind or "?") .. ":" .. tostring(st.q and (st.q.qid or st.q.title) or "?") end

local function inLog(qid) return qid and safe(C_QuestLog.GetLogIndexForQuestID, qid) ~= nil end
local function complete(qid) return qid and safe(C_QuestLog.IsComplete, qid) and true or false end
local function done(qid) return qid and safe(C_QuestLog.IsQuestFlaggedCompleted, qid) and true or false end

-- a quest planned as a follow-up can't be picked up before the quests it needs are done
local function needsMet(q)
    if not q.follow then return true end
    for need in pairs(q.needs or { [q.from or 0] = true }) do
        if need ~= 0 and not done(need) then return false end
    end
    return true
end

-- can do it now: "do it" for a quest in the log not finished, "turn in" ONLY for one the game calls finished (never as
-- a later step of one still 0/1: the user 12-28, "it has to be completed"), "pick up" for one you can take; explore
-- stops stay on the Route page (a side trip, not a quest step)
local function usable(st)
    if not (st and st.q and st.map and st.x and st.y) or skipped[skipKey(st)] then return false end
    local qid = st.q.qid
    if st.kind == "do" then return inLog(qid) and not complete(qid) end
    if st.kind == "turnin" then return inLog(qid) and complete(qid) end
    if st.kind == "pickup" then return qid and not inLog(qid) and not done(qid) and needsMet(st.q) end
    return false
end

local function firstObjective(qid)
    local objs = qid and safe(C_QuestLog.GetQuestObjectives, qid)
    for _, o in ipairs(type(objs) == "table" and objs or {}) do
        if o.text and not secret(o.text) and not o.finished and o.text ~= "" then return o.text end
    end
end

local function yards(d)
    if d >= FAR / 2 then return "another continent" end
    if d >= 1000 then return ("%.1f k yd"):format(d / 1000) end
    return ("%d yd"):format(math.floor(d / 10 + 0.5) * 10)
end

-- title + the line under it
local function describe(st, d)
    local q, who = st.q, st.who
    local where = zoneName(st.map) .. (d and (" · " .. yards(d)) or "")
    if st.kind == "turnin" then
        return "Turn in " .. (q.title or "?"), (who and ("To " .. who .. " · ") or "") .. where
    elseif st.kind == "pickup" then
        return "Pick up " .. (q.title or "?"), (who and ("From " .. who .. " · ") or "") .. where
    end
    local obj = firstObjective(q.qid)
    return q.title or "?", (obj and (obj .. " · ") or "") .. where
end

-- the data's own "how" line for a quest you're doing (Quest/ForeverHow.lua t; the user, 2026-12-28, on Investigate the
-- Alchemist Shop: "nothing is telling me what to do"). Not for a pick-up or a turn-in: there's nothing to work out.
local function howOf(st)
    if not st or st.kind == "turnin" or st.kind == "pickup" then return nil end
    local q = VQ()
    local hw = q and q.ForeverHow and st.q and q.ForeverHow[st.q.qid]
    return type(hw) == "table" and type(hw.t) == "string" and hw.t ~= "" and hw.t or nil
end

-- Next = the closest usable stop to you; then two more, each the closest from the one before
local function pick(me)
    local P = Plan()
    local plan = P and P.lastPlan
    if not (plan and plan.steps) then return {} end
    local out, used = {}, {}
    local from = me
    for _ = 1, 3 do
        local best, bd
        for _, st in ipairs(plan.steps) do
            if not used[st] and usable(st) then
                local d = dist(from, stopPos(st))
                if st.kind == "turnin" then d = d * 0.9 end   -- a turn-in is quick: a little ahead at the same distance
                if not bd or d < bd then best, bd = st, d end
            end
        end
        if not best then break end
        used[best] = true
        out[#out + 1] = { st = best, d = dist(me, stopPos(best)) }
        from = stopPos(best) or from
    end
    return out
end

----------------------------------------------------------------------
-- doing it: Go = track the quest (when it's in your log) and the one VoidMap arrow
----------------------------------------------------------------------
local function go(st)
    if not st then return end
    local qid = st.q and st.q.qid
    if qid and inLog(qid) then
        if C_QuestLog.AddQuestWatch then pcall(C_QuestLog.AddQuestWatch, qid) end
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then pcall(C_SuperTrack.SetSuperTrackedQuestID, qid) end
    end
    local title = describe(st)
    ns.Way:Go({ name = (st.kind == "turnin" and st.who) or (st.kind == "pickup" and st.who) or st.q.title or title,
        sub = title, map = st.map, x = st.x, y = st.y }, { owner = "now", gps = "prefer" })
end

----------------------------------------------------------------------
-- the page
----------------------------------------------------------------------
-- Drawn with the kit only (VoidKit: K.Box = the rounded Void panel, K.Button / K.GoldButton / K.Check / K.Search, the
-- K.* colours), like every other page: one look, nothing private (the user 12-28: "I don't want things hodgepodged").
local function ice(a) return { K.A[1], K.A[2], K.A[3], a } end

-- a state chip: a pill with a coloured dot and its words
local function chip(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(120, 24)
    K.Box(b, K.ROW, ice(0.35), 11)
    b.dot = CreateFrame("Frame", nil, b); b.dot:SetSize(8, 8); b.dot:SetPoint("LEFT", 11, 0)
    K.Box(b.dot, K.A, K.A, 4)
    b.text = K.Text(b, "GameFontHighlightSmall"); b.text:SetPoint("LEFT", b.dot, "RIGHT", 7, 0)
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3); hl:SetColorTexture(1, 1, 1, 0.08)
    b:SetScript("OnClick", onClick)
    function b:Set(text, c)
        self.text:SetText(text)
        K.Recolor(self.dot, c, c)
        self:SetWidth(self.text:GetStringWidth() + 36)
    end
    return b
end

local function openQuests(sub)
    VoidMapCharDB = type(VoidMapCharDB) == "table" and VoidMapCharDB or {}
    VoidMapCharDB.winSub = type(VoidMapCharDB.winSub) == "table" and VoidMapCharDB.winSub or {}
    if sub then VoidMapCharDB.winSub.quest = sub end
    M:OpenWindow("quest")
end

local function build(host)
    local P = CreateFrame("Frame", nil, host)
    P:SetAllPoints()
    local q = VQ()
    local G = ns.gpsOn and rawget(_G, "VoidGPS")
    local GS = G and G.SearchModule

    -- search: one box; Enter hands it to the GPS search (places, NPCs, quests, items: "18 slot bag")
    local search
    if GS and GS.Open then
        search = K.Search(P, 540, "Where to, or what do you need?  (a place, a quest, \"18 slot bag\")")
        search:SetHeight(26)
        search:SetPoint("TOPLEFT", 16, -12)
        search:SetScript("OnEnterPressed", function(s)
            local t = strtrim(s:GetText() or "")
            s:SetText(""); s:ClearFocus()
            if t ~= "" then M:HideWindow(); GS:Open(t) end
        end)
    end

    -- quick switches behind the gear
    local gear = K.Button(P, "", 30, nil)
    gear:SetHeight(26)
    gear:SetPoint("TOPRIGHT", -14, -12)
    local gi = gear:CreateTexture(nil, "OVERLAY"); gi:SetSize(16, 16); gi:SetPoint("CENTER")
    gi:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    local pop = CreateFrame("Frame", nil, P)
    pop:SetSize(260, 100); pop:SetPoint("TOPRIGHT", gear, "BOTTOMRIGHT", 0, -6)
    pop:SetFrameLevel(P:GetFrameLevel() + 40)
    pop:EnableMouse(true)
    K.Box(pop, K.PANEL, ice(0.9), 12, true)
    pop:Hide()
    local ph = K.Text(pop, "GameFontNormalSmall", K.ICE .. "Quick switches|r"); ph:SetPoint("TOPLEFT", 14, -12)
    local switches = {}
    local function addSwitch(label, get, set)
        local c = K.Check(pop, label, function(_, on) set(on) end)
        c.get = get
        c:SetPoint("TOPLEFT", 14, -34 - #switches * 24)
        switches[#switches + 1] = c
    end
    if q and q.Get then
        addSwitch("Hands-free quests", function() return q:Get("auto") ~= false end, function(on) q:Set("auto", on) end)
        addSwitch("Guide box on screen", function() return not (VoidMapQuestDB and VoidMapQuestDB.guideHidden) end,
            function(on)
                local hidden = VoidMapQuestDB and VoidMapQuestDB.guideHidden
                if (on and hidden) or (not on and not hidden) then
                    if InCombatLockdown() then return end   -- the box holds secure quest-item buttons
                    if q.Guide and q.Guide.ToggleShown then q.Guide:ToggleShown() end
                end
            end)
        addSwitch("The guide sets a map waypoint", function() return q:Get("setWaypoint") ~= false end, function(on) q:Set("setWaypoint", on) end)
        if q.Share then addSwitch("Share quest givers with players", function() return q:Get("share") ~= false end, function(on) q:Set("share", on) end) end
    end
    if G and G.SetRareAlerts then
        addSwitch("Rare alerts", function() local d = rawget(_G, "VoidMapGPSDB"); return not d or d.rareAlerts ~= false end,
            function(on) G:SetRareAlerts(on) end)
    end
    local all = K.Button(pop, "All settings  >", 130, function() pop:Hide(); M:OpenSettings("quest") end)
    all:SetPoint("TOPLEFT", 14, -42 - #switches * 24)
    pop:SetHeight(42 + #switches * 24 + 36)
    gear:SetScript("OnClick", function()
        if pop:IsShown() then pop:Hide() return end
        for _, c in ipairs(switches) do c:SetChecked(c.get()) end
        pop:Show()
    end)
    gear:HookScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_LEFT"); GameTooltip:AddLine("Quick switches"); GameTooltip:Show() end)
    gear:HookScript("OnLeave", function() GameTooltip:Hide() end)
    P:HookScript("OnHide", function() pop:Hide() end)

    -- state at a glance
    local chips = {
        ready = chip(P, function() openQuests("book") end),
        log = chip(P, function() openQuests("book") end),
        way = chip(P, function() openQuests("route") end),
    }
    chips.ready:SetPoint("TOPLEFT", 16, -52)
    chips.log:SetPoint("LEFT", chips.ready, "RIGHT", 8, 0)
    chips.way:SetPoint("LEFT", chips.log, "RIGHT", 8, 0)

    -- Next
    local card = CreateFrame("Button", nil, P)
    card:SetPoint("TOPLEFT", 16, -90); card:SetSize(560, 176)
    card:RegisterForClicks("RightButtonUp")
    K.Box(card, K.CARD, ice(0.85), 14, true)
    local lbl = K.Text(card, "GameFontNormalSmall", K.ICE .. "NEXT|r"); lbl:SetPoint("TOPLEFT", 20, -16)
    card.title = K.Text(card, "GameFontNormalHuge"); card.title:SetPoint("TOPLEFT", 20, -34); card.title:SetPoint("RIGHT", -20, 0)
    card.title:SetTextColor(GOLD[1], GOLD[2], GOLD[3]); card.title:SetWordWrap(false)
    card.sub = K.Text(card, "GameFontHighlight"); card.sub:SetPoint("TOPLEFT", 20, -62); card.sub:SetPoint("RIGHT", -20, 0)
    card.sub:SetWordWrap(false)
    card.how = K.Text(card, "GameFontHighlightSmall"); card.how:SetPoint("TOPLEFT", 20, -84); card.how:SetPoint("RIGHT", -20, 0)
    card.how:SetJustifyH("LEFT"); card.how:SetWordWrap(true)
    if card.how.SetMaxLines then card.how:SetMaxLines(2) end
    -- Go: the gold main action, a slow gold glow around it while there's somewhere to go (the engine runs the fade:
    -- nothing per frame in Lua)
    local glowF = CreateFrame("Frame", nil, card)
    glowF:SetPoint("BOTTOMLEFT", 12, 10); glowF:SetSize(146, 52)
    K.Box(glowF, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, 20, true)
    if glowF._box and glowF._box.SetGlow then glowF._box:SetGlow(K.GOLD, 0.55) end
    local pulse = glowF.CreateAnimationGroup and glowF:CreateAnimationGroup()
    if pulse then
        pulse:SetLooping("BOUNCE")
        local fade = pulse:CreateAnimation("Alpha"); fade:SetFromAlpha(1); fade:SetToAlpha(0.2); fade:SetDuration(1.3)
    end
    local goB = K.GoldButton(card, "Go", 130, 36)
    goB:SetPoint("BOTTOMLEFT", 20, 18)
    goB:SetFrameLevel(glowF:GetFrameLevel() + 2)
    goB.text:SetFontObject("GameFontNormalLarge"); goB.text:SetTextColor(0.1, 0.07, 0.02)
    local hint = K.Text(card, "GameFontDisableSmall", "Right-click: not now")
    hint:SetPoint("LEFT", goB, "RIGHT", 16, 0)

    -- Then
    local thenL = K.Text(P, "GameFontNormalSmall", K.ICE .. "THEN|r"); thenL:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 4, -14)
    local rows = {}
    for i = 1, 2 do
        local r = CreateFrame("Button", nil, P)
        r:SetSize(560, 44)
        r:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -32 - (i - 1) * 50)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        K.Box(r, K.CARD, K.EDGE, 12)
        r.num = CreateFrame("Frame", nil, r); r.num:SetSize(22, 22); r.num:SetPoint("LEFT", 12, 0)
        K.Box(r.num, K.FIELD, ice(0.7), 11)
        r.num.t = K.Text(r.num, "GameFontHighlightSmall", tostring(i + 1)); r.num.t:SetPoint("CENTER"); r.num.t:SetTextColor(K.A[1], K.A[2], K.A[3])
        r.title = K.Text(r, "GameFontNormal"); r.title:SetPoint("TOPLEFT", 44, -8); r.title:SetPoint("RIGHT", -14, 0); r.title:SetWordWrap(false)
        r.sub = K.Text(r, "GameFontHighlightSmall"); r.sub:SetPoint("TOPLEFT", 44, -25); r.sub:SetPoint("RIGHT", -14, 0); r.sub:SetWordWrap(false)
        r.sub:SetTextColor(K.DIM[1], K.DIM[2], K.DIM[3])
        local h = r:CreateTexture(nil, "HIGHLIGHT"); h:SetPoint("TOPLEFT", 3, -3); h:SetPoint("BOTTOMRIGHT", -3, 3); h:SetColorTexture(1, 1, 1, 0.06)
        rows[i] = r
    end

    -- radar: you in the middle, the stops around you, north up
    local RAD = 330
    local radar = CreateFrame("Frame", nil, P)
    radar:SetSize(RAD, RAD); radar:SetPoint("TOPRIGHT", -16, -52)
    K.Box(radar, K.CARD, K.EDGE, 14)
    radar.zone = K.Text(radar, "GameFontNormal"); radar.zone:SetPoint("TOPLEFT", 14, -12)
    radar.zone:SetTextColor(K.A[1], K.A[2], K.A[3])
    radar.scale = K.Text(radar, "GameFontDisableSmall"); radar.scale:SetPoint("BOTTOMLEFT", 14, 12)
    local n = K.Text(radar, "GameFontDisableSmall", "N"); n:SetPoint("TOP", 0, -10)
    for _, f in ipairs({ 0.33, 0.66 }) do   -- a faint cross through you, two lengths (rings would need art)
        local t = radar:CreateTexture(nil, "ARTWORK"); t:SetTexture("Interface\\Buttons\\WHITE8X8")
        t:SetVertexColor(K.A[1], K.A[2], K.A[3], 0.12); t:SetSize(1, RAD * f); t:SetPoint("CENTER")
        local u = radar:CreateTexture(nil, "ARTWORK"); u:SetTexture("Interface\\Buttons\\WHITE8X8")
        u:SetVertexColor(K.A[1], K.A[2], K.A[3], 0.12); u:SetSize(RAD * f, 1); u:SetPoint("CENTER")
    end
    local me = CreateFrame("Frame", nil, radar); me:SetSize(12, 12); me:SetPoint("CENTER"); me:SetFrameLevel(radar:GetFrameLevel() + 4)
    K.Box(me, K.A, K.A, 6)
    local dots, lines = {}, {}
    for i = 1, 3 do
        local d = CreateFrame("Frame", nil, radar); d:SetSize(22, 22); d:SetFrameLevel(radar:GetFrameLevel() + 3)
        if i == 1 then K.Box(d, K.GOLD, K.GOLD, 11) else K.Box(d, K.FIELD, ice(0.8), 11) end
        d.t = K.Text(d, "GameFontHighlightSmall", tostring(i)); d.t:SetPoint("CENTER")
        if i == 1 then d.t:SetTextColor(0.1, 0.07, 0.02) else d.t:SetTextColor(K.A[1], K.A[2], K.A[3]) end
        dots[i] = d
        local l = radar.CreateLine and radar:CreateLine(nil, "ARTWORK")
        if l then
            l:SetThickness(2); l:SetColorTexture(K.GOLD[1], K.GOLD[2], K.GOLD[3], i == 1 and 0.8 or 0.35)
            lines[i] = l
        end
    end

    local foot = K.Text(P, "GameFontDisableSmall", "Next follows you: always the closest thing you can do from where you stand. Nothing happens until you press Go.")
    foot:SetPoint("BOTTOMLEFT", 18, 14); foot:SetPoint("RIGHT", -230, 0)
    local again = K.Button(P, "Plan again", 100, nil); again:SetPoint("BOTTOMRIGHT", -16, 10)
    local back = K.Button(P, "Bring back", 110, function() wipe(skipped); P.Draw() end)
    back:SetPoint("RIGHT", again, "LEFT", -8, 0)

    local empty = K.Text(card, "GameFontHighlight"); empty:SetPoint("TOPLEFT", 18, -40); empty:SetPoint("RIGHT", -18, 0)
    empty:SetJustifyH("LEFT")

    local shown = {}
    local function setSkip(st) if st then skipped[skipKey(st)] = true; P.Draw() end end
    goB:SetScript("OnClick", function() go(shown[1] and shown[1].st) end)
    card:SetScript("OnClick", function() setSkip(shown[1] and shown[1].st) end)
    for i, r in ipairs(rows) do
        r:SetScript("OnClick", function(_, btn)
            local s = shown[i + 1] and shown[i + 1].st
            if btn == "RightButton" then setSkip(s) else go(s) end
        end)
        r:SetScript("OnEnter", function(s)
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Click: go there now", 1, 1, 1); GameTooltip:AddLine("Right-click: not now", .7, .7, .7)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end

    local planning = false
    local function replan()
        local RP = Plan()
        if not RP or planning then return end
        planning = true
        RP:BuildAsync(function() planning = false; if P:IsVisible() then P.Draw() end end)
    end
    again:SetScript("OnClick", function() replan(); P.Draw() end)

    -- chips: what the log says right now. A collapsed header hides its quests from the list (Codex Sol 12-28): the
    -- count is the game's own total, and finished quests are also looked up from the plan's turn-in stops
    local function countLog()
        local seen, n, ready = {}, 0, 0
        local entries, total = safe(C_QuestLog.GetNumQuestLogEntries)
        for i = 1, entries or 0 do
            local info = safe(C_QuestLog.GetInfo, i)
            if info and not info.isHeader and info.questID and not info.isHidden then
                seen[info.questID] = true
                n = n + 1
                if complete(info.questID) then ready = ready + 1 end
            end
        end
        local RP = Plan()
        for _, st in ipairs(RP and RP.lastPlan and RP.lastPlan.steps or {}) do
            local qid = st.q and st.q.qid
            if st.kind == "turnin" and qid and not seen[qid] and inLog(qid) and complete(qid) then
                seen[qid] = true
                ready = ready + 1
            end
        end
        if type(total) == "number" and total > n then n = total end
        return n, ready
    end

    function P.Draw()
        local n, ready = countLog()
        chips.ready:Set(ready == 1 and "1 ready to turn in" or (ready .. " ready to turn in"), K.GREEN)
        chips.log:Set(n == 1 and "1 quest in your log" or (n .. " quests in your log"), GOLD)
        local RP = Plan()
        local plan = RP and RP.lastPlan
        local picks = 0
        if plan and plan.steps then
            for _, st in ipairs(plan.steps) do if st.kind == "pickup" and usable(st) then picks = picks + 1 end end
        end
        chips.way:Set(picks == 1 and "1 quest to pick up on your way" or (picks .. " quests to pick up on your way"), K.A)

        local skippedN = 0
        for _ in pairs(skipped) do skippedN = skippedN + 1 end
        back:SetShown(skippedN > 0); back:SetLabel(("Bring back (%d)"):format(skippedN))

        local mePos = playerPos()
        wipe(shown)
        if mePos then for i, x in ipairs(pick(mePos)) do shown[i] = x end end
        local first = shown[1]
        card.title:SetShown(first ~= nil); card.sub:SetShown(first ~= nil); card.how:SetShown(first ~= nil); goB:SetShown(first ~= nil); hint:SetShown(first ~= nil)
        glowF:SetShown(first ~= nil)   -- (Codex Sol 12-28: the glow stayed on with nowhere to go)
        if pulse then if first then pulse:Play() else pulse:Stop() end end
        if first then
            empty:Hide()
            local t, s = describe(first.st, first.d)
            card.title:SetText(t); card.sub:SetText(s)
            local how = howOf(first.st)
            card.how:SetText(how and (K.ICE .. "How:|r " .. how) or "")
        else
            empty:Show()
            if not mePos then
                empty:SetText("Can't see where you are right now (inside a dungeon, or a loading screen).\nYour quests are in the Quests tab; a dungeon's are in its guide.")
            elseif not plan then
                empty:SetText(planning and "Looking at your quests..." or "No plan yet.")
                if not planning then replan() end
            elseif n == 0 and picks == 0 then
                empty:SetText("All clear: nothing in your log, and nothing to pick up on the way here.\nThe Quest Book shows what you can take.")
            else
                empty:SetText("Nothing near you from your quests' known spots.\n\"Plan again\" looks at your log afresh, or open the Quest Book.")
            end
        end
        for i, r in ipairs(rows) do
            local x = shown[i + 1]
            r:SetShown(x ~= nil)
            if x then local t, s = describe(x.st, x.d); r.title:SetText(t); r.sub:SetText(s) end
        end
        thenL:SetShown(shown[2] ~= nil)

        -- radar
        radar.zone:SetText(mePos and zoneName(mePos.map) or "")
        local far = 0
        for _, x in ipairs(shown) do
            local p = stopPos(x.st)
            if p and mePos and p[1] == mePos[1] then far = math.max(far, math.abs(p[2] - mePos[2]), math.abs(p[3] - mePos[3])) end
        end
        far = math.max(far * 1.15, 100)
        radar.scale:SetText(mePos and ("edge = %s"):format(yards(far)) or "")
        local half = RAD / 2 - 14
        local prevX, prevY = 0, 0
        for i = 1, 3 do
            local x = shown[i]
            local p = x and stopPos(x.st)
            local on = p and mePos and p[1] == mePos[1]
            dots[i]:SetShown(on and true or false)
            if lines[i] then lines[i]:SetShown(on and true or false) end
            if on then
                -- world x grows north, world y grows west: screen right = -dy, screen up = +dx
                local sx = -(p[3] - mePos[3]) / far * half
                local sy = (p[2] - mePos[2]) / far * half
                dots[i]:ClearAllPoints(); dots[i]:SetPoint("CENTER", radar, "CENTER", sx, sy)
                if lines[i] then
                    lines[i]:SetStartPoint("CENTER", radar, prevX, prevY)
                    lines[i]:SetEndPoint("CENTER", radar, sx, sy)
                end
                prevX, prevY = sx, sy
            end
        end
    end

    -- live only while shown: a position check every TICK s, quest changes a moment after they happen
    local ticker
    P:SetScript("OnShow", function()
        local RP = Plan()
        if RP and not RP.lastPlan then replan() end
        P.Draw()
        if ticker then ticker:Cancel() end
        ticker = C_Timer.NewTicker(TICK, function() if P:IsVisible() then P.Draw() end end)
    end)
    P:HookScript("OnHide", function()
        if ticker then ticker:Cancel(); ticker = nil end
        if pulse then pulse:Stop() end
    end)
    P.card, P.rows, P.goB, P.search, P.chips, P.back, P.glow = card, rows, goB, search, chips, back, glowF   -- (for vmap-now-test)
    M.NowPage = P
    K.LiveEvents(P, { "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "ZONE_CHANGED_NEW_AREA" }, function() P.Draw() end, 0.6)
    return P
end

M:AddTab({ key = "now", label = "Now", icon = "Interface\\Icons\\INV_Misc_Spyglass_02", available = running, build = build })
