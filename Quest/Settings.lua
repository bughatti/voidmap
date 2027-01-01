if (select(2, ...) or {}).questOff then return end   -- VoidMap Parts.lua: the Quest guide part is off, or the old full VoidQuest still runs it
----------------------------------------------------------------------
-- VoidQuest Settings  -- in-depth options (branded frame).
-- Opened via: minimap RIGHT-click, the guide panel's gear button, or /vq config.
--
-- All settings live as flat keys on the account-wide VoidMapQuestDB (preferences,
-- shared across chars). VQ:Get/Set apply defaults + push changes live so the
-- guide/minimap react immediately -- no /reload needed.
----------------------------------------------------------------------
local _, ns = ...   -- ns.Move (VoidMove.lua)
local VQ = VoidQuest
local mod = VQ:NewModule("Settings")
VQ.Settings = mod

VQ.SettingsDefaults = {
    -- hands-free
    auto = true, autoAccept = true, autoTurnIn = true, autoReward = true, pauseOnChoice = true,
    autoAllQuests = false,   -- extend auto accept/turn-in beyond the campaign to EVERY quest
    -- guidance
    density = "min", foreverDensity = "max", zoneOrder = "nearest", setWaypoint = true, superTrack = true, showRing = true, giverPins = true,
    -- panel
    lockPanel = false, panelScale = 1.0, panelOpacity = 0.9, showObjective = true, showZoneSummary = true,
    panelHeight = 230,   -- fixed guide-panel height; quest lines fill the space the guide leaves
    panelWidth = 300,    -- guide-panel width (drag the corner grip)
    -- general
    minimapShow = true, announceActions = false, blizzTracker = true,
    share = true,   -- WoW Forever: share quest-giver spots with other VoidMap players (ForeverShare.lua)
    mobLoot = true, -- "Loot: yours / someone else's" on mob tooltips (MobLoot.lua)
    mobAtlas = true, -- WoW Forever: record every mob seen and killed (MobAtlas.lua, /vq atlas)
    -- WoW Forever group-up (GroupUp.lua) and LFG for elite quests (QuestLFG.lua): on unless turned
    -- off. Without these the boxes showed unticked while the features ran (found 2026-11-19).
    groupAsks = true, groupArrival = true, questLfgAlert = true,
    yieldToQuestie = true,   -- Questie running: it draws the "!", objective icons, plate marks, tooltip lines
}

function VQ:Get(key)
    local v = VoidMapQuestDB and VoidMapQuestDB[key]
    if v == nil then return VQ.SettingsDefaults[key] end
    return v
end

-- Questie next to us (the user, 2026-11-21: "make sure our quest addons dont collide"). What Questie already
-- draws (map "!", minimap objective icons, nameplate marks, NPC tooltip quest lines), VoidQuest leaves to it,
-- so nothing shows twice. Only while Questie really runs (it sets Questie.started once its start-up worked)
-- and has every named option on. VoidMapQuestDB.yieldToQuestie = false draws ours anyway.
function VQ:QuestieProfile()
    local q = _G.Questie
    local p = type(q) == "table" and q.started and q.db and q.db.profile
    return type(p) == "table" and p or nil
end
function VQ:QuestieDoes(...)
    if VQ:Get("yieldToQuestie") == false then return false end
    local p = VQ:QuestieProfile()
    -- "Hide Questie" (its minimap button) clears profile.enabled and takes its icons away: ours come back
    if not p or p.enabled == false then return false end
    for i = 1, select("#", ...) do
        if not p[(select(i, ...))] then return false end
    end
    return true
end

-- Questie's tracker hides Blizzard's for good (even when the rest of its start-up failed): then VoidQuest
-- never shows or hides Blizzard's tracker, or the two flip it back and forth.
function VQ:QuestieOwnsTracker()
    local q = _G.Questie
    local p = type(q) == "table" and q.db and q.db.profile
    return type(p) == "table" and p.trackerEnabled and true or false
end

function VQ:Set(key, val)
    VoidMapQuestDB = VoidMapQuestDB or {}
    VoidMapQuestDB[key] = val
    if VQ.Settings then VQ.Settings:Apply(key) end
end

-- Push a changed setting into the live UI/behaviour.
function mod:Apply(key)
    if key == "minimapShow" and VQ.Minimap and VQ.Minimap.SetShown then
        VQ.Minimap:SetShown(VQ:Get("minimapShow"))
    end
    if key == "share" and VQ.Share then VQ.Share:Apply() end
    if VQ.Forever then VQ.Forever.pinCache = {} end   -- any setting: the map's "!" pins are worked out again
    -- WoW Forever's Min / Mid / Max: the map's "!" and the zone list follow it
    if key == "foreverDensity" and VQ.Forever and VQ.Forever.Refresh then VQ.Forever:Refresh() end
    if VQ.Givers then VQ.Givers:Refresh() end   -- density / giverPins change what's highlighted
    if key == "showRing" and VQ.Ring and VQ.Ring.provider and WorldMapFrame:IsShown() then
        VQ.Ring.provider:RefreshAllData()
    end
    if VQ.Guide then
        if VQ.Guide.ApplyPanelStyle then VQ.Guide:ApplyPanelStyle() end
        if VQ.Guide.Refresh then VQ.Guide:Refresh() end
    end
end

----------------------------------------------------------------------
-- widget builders (each registers a sync closure on f._sync so the panel
-- re-reads live values when it's opened -- settings can also change from
-- the guide panel's own Density button).
----------------------------------------------------------------------
local function tip(frame, title, body)
    if not body then return end
    frame:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title)
        GameTooltip:AddLine(body, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- the kit's tick box (K.Check, 16 px) centred where the old 24 px one sat
local function kitCheck(f, x, y, label, get, set, body)
    local cb = ns.Kit.Check(f, label, function(_, v) set(v) end)
    cb:SetPoint("TOPLEFT", x + 4, y - 4)
    cb:SetChecked(get() and true or false)
    tip(cb, label, body)
    f._sync[#f._sync + 1] = function() cb:SetChecked(get() and true or false) end
    return cb
end

local function makeCheck(f, x, y, label, key, body)
    return kitCheck(f, x, y, label, function() return VQ:Get(key) end, function(v) VQ:Set(key, v and true or false) end, body)
end

local function makeSlider(f, x, y, w, label, key, minv, maxv, step, plain)
    local fmt = plain and function(v) return ("%.0f"):format(v) end   -- a size, not a percent
        or function(v) return ("%.0f%%"):format(v * 100) end
    local s = ns.Kit.Slider(f, w, label, minv, maxv, step, fmt,
        function() return VQ:Get(key) end, function(v) VQ:Set(key, v) end)
    s:SetPoint("TOPLEFT", x, y + 18)   -- the kit's slider carries its label on top (the old one hung it above the bar)
    s:Sync()
    f._sync[#f._sync + 1] = function() s:Sync() end
    return s
end

-- A button's text must fit inside it: widen it to the text (+ padding), never below minW.
-- (Fixed widths let "My quests (all, not just campaign)..." spill out both sides, 2026-11-05.)
local function fitButton(b, minW)
    local fs = b.text or b:GetFontString()   -- the kit's button keeps its words in b.text
    local tw = fs and fs:GetStringWidth() or 0
    b:SetWidth(math.max(minW or 0, math.ceil(tw) + 20))
    return b:GetWidth()
end
VQ.FitButton = fitButton

local function makeSegment(f, x, y, label, key, opts)
    local fs = f:CreateFontString(nil, "OVERLAY"); VQ:SetFont(fs, 11)
    fs:SetPoint("TOPLEFT", x, y - 2); fs:SetText(label)
    local defs = {}
    for _, o in ipairs(opts) do defs[#defs + 1] = { o.val, o.text } end
    local seg
    seg = ns.Kit.Segments(f, defs, 60, function(v) VQ:Set(key, v); seg:Select(VQ:Get(key)) end)
    seg[1]:SetPoint("TOPLEFT", x + 96, y + 1)
    local function hl() seg:Select(VQ:Get(key)) end
    hl()
    f._sync[#f._sync + 1] = hl
    return seg
end

local function header(f, x, y, text)
    local K = ns.Kit
    local fs = f:CreateFontString(nil, "OVERLAY"); VQ:SetFont(fs, 12, "OUTLINE")
    fs:SetPoint("TOPLEFT", x, y); fs:SetText(K.ICE .. text .. "|r")
    local ln = f:CreateTexture(nil, "ARTWORK"); ln:SetTexture("Interface\\Buttons\\WHITE8X8")
    ln:SetVertexColor(K.A[1], K.A[2], K.A[3], 0.4)
    ln:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -2); ln:SetWidth(330); K.Hairline(ln, "h")
end

----------------------------------------------------------------------
function mod:EnsurePanel()
    if self.frame then return self.frame end
    local K = ns.Kit   -- VoidKit.lua loads after the quest files: read it when the window is first made
    local f = CreateFrame("Frame", "VoidQuestSettings", UIParent)
    f._sync = {}
    f:SetSize(372, 844); f:SetPoint("CENTER"); f:SetFrameStrata("DIALOG"); f:SetToplevel(true)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    ns.Move(f, { db = function() return VoidMapQuestDB end, key = "settings" })   -- drag + kept after a restart (VoidMove.lua)
    f:SetClampedToScreen(true)
    K.Window(f, { title = K.ICE .. "VoidMap|r quest guide settings" })

    local x, y = 16, -42
    header(f, x, y, "Hands-free (auto)"); y = y - 24
    makeCheck(f, x, y, "Master hands-free", "auto", "Turn all auto actions on/off. When off, the quest guide only guides -- you accept/turn in yourself."); y = y - 24
    makeCheck(f, x + 16, y, "Auto-accept quests", "autoAccept"); y = y - 24
    makeCheck(f, x + 16, y, "Auto turn-in quests", "autoTurnIn"); y = y - 24
    makeCheck(f, x + 16, y, "Auto-claim single rewards", "autoReward", "Automatically take the reward when there's only one. Choice rewards always pause below."); y = y - 24
    makeCheck(f, x + 16, y, "Pause on reward choice", "pauseOnChoice", "Stop so you pick which reward when a quest offers a choice of items."); y = y - 24
    makeCheck(f, x + 16, y, "Also handle non-campaign quests", "autoAllQuests", "Auto-accept and turn in EVERY quest you talk to an NPC about, not just your campaign. Reward choices still pause. Off by default -- it will also grab dailies and side quests."); y = y - 30

    header(f, x, y, "Guidance"); y = y - 24
    makeCheck(f, x, y, "Set map waypoint", "setWaypoint"); y = y - 24
    makeCheck(f, x, y, "Native objective ring (super-track)", "superTrack", "Use Blizzard's objective-area blob + tracking arrow for in-progress quests."); y = y - 24
    makeCheck(f, x, y, "Objective ring on the world map", "showRing", "Draw a green circle on the world map where the current step happens -- the quest giver, the objective area, or the turn-in."); y = y - 26
    makeCheck(f, x, y, "Highlight needed quest givers", "giverPins", "Light-blue halo on the world map (under Blizzard's !) and minimap for the quest givers in your scope: the Density tier plus the chain the guide follows. Turn Blizzard's Outline Mode off so only these stand out."); y = y - 24
    if VQ.MobLoot then   -- (WoW Forever only for now: MobLoot.lua returns early on retail)
        makeCheck(f, x, y, "Whose loot on mob tooltips", "mobLoot", "A line on a mob's tooltip: yours, your group's (and the loot rule), someone else's, or free. On a corpse: whether you can loot it."); y = y - 24
    end
    if VQ.MobAtlas then   -- (WoW Forever only)
        makeCheck(f, x, y, "Record the mobs you see", "mobAtlas", "Keeps every mob you see or kill: name, level, where (where you stood closest to it), and your kills. Stays on your computer; /vq atlas shows it. Used to check quest data."); y = y - 24
    end
    -- WoW Forever has its own tier (foreverDensity, Chains.lua C:InScope)
    makeSegment(f, x, y, "Density", ns.Quests and "foreverDensity" or "density", { { val = "min", text = "Min" }, { val = "mid", text = "Mid" }, { val = "max", text = "Max" } }); y = y - 26
    makeSegment(f, x, y, "Zone order", "zoneOrder", { { val = "nearest", text = "Nearest" }, { val = "grouped", text = "Grouped" } }); y = y - 28
    local csb = K.Button(f, "Select campaign to follow...", 220, function() if VQ.Guide and VQ.Guide.ToggleCampaignSelect then VQ.Guide:ToggleCampaignSelect() end end)
    csb:SetPoint("TOPLEFT", x, y); fitButton(csb, 220)
    y = y - 26
    local qlb = K.Button(f, "My quests (all, not just campaign)...", 220, function() if VQ.Guide and VQ.Guide.ToggleQuestLog then VQ.Guide:ToggleQuestLog() end end)
    qlb:SetPoint("TOPLEFT", x, y); fitButton(qlb, 220)
    y = y - 26
    local zgb = K.Button(f, "Zone guides (leveling)...", 220, function() if VQ.Zones then VQ.Zones:ToggleWindow() end end)
    zgb:SetPoint("TOPLEFT", x, y); fitButton(zgb, 220)
    y = y - 34

    header(f, x, y, "Guide panel"); y = y - 24
    makeCheck(f, x, y, "Show objective text", "showObjective"); y = y - 24
    makeCheck(f, x, y, "Show zone summary line", "showZoneSummary"); y = y - 24
    makeCheck(f, x, y, "Lock panel position", "lockPanel"); y = y - 42   -- room for the slider label above its bar
    makeSlider(f, x, y, 210, "Scale", "panelScale", 0.7, 1.6, 0.05); y = y - 42
    makeSlider(f, x, y, 210, "Opacity", "panelOpacity", 0.1, 1.0, 0.05); y = y - 42
    makeSlider(f, x, y, 210, "Height", "panelHeight", 120, 800, 10, true); y = y - 44

    header(f, x, y, "General"); y = y - 24
    makeCheck(f, x, y, "Show quest levels", "questLevels", "Puts the quest's level in front of its name on the panel's quest lines: [30], [30D] for a dungeon quest, [30R] raid, [30+] elite."); y = y - 24
    makeCheck(f, x, y, "Announce auto-actions in chat", "announceActions", "Print a line each time the quest guide auto-accepts or turns in a quest."); y = y - 24
    if VQ.Share then
        makeCheck(f, x, y, "Share quest givers with other players", "share", "WoW Forever has no quest markers on the map. When you find a quest giver, VoidMap tells a few other VoidMap players online where it is (by hidden addon whisper), and learns the ones they find. Sent: the quest, the NPC and its spot. Like any whisper, the players who get it can see which character sent it, so your finds go out only after you've left that map (or 10-20 minutes later), never live. A spot is used once two players agree on it."); y = y - 24
        makeCheck(f, x, y, "Let VoidMap players on your quest ask you to group", "groupAsks", "Another VoidMap player in your zone on the same quest can Ctrl-click it to ask you to group, and you count toward the grey players-here number on their quest lines (only VoidMap players in your zone see which quests you have, never your name): you get a pop-up with their name, level and class, and Accept or No thanks. Accept takes their invite. No thanks (or no answer in 5 minutes) means you are never asked about that quest again. You are only asked when you are solo, out of combat and outside instances, at most once every 3 minutes."); y = y - 24
        makeCheck(f, x, y, "Say when VoidMap players here share your quests", "groupArrival", "Arriving in a zone, one chat line when other VoidMap players there are on your quests (\"3 VoidMap players in The Barrens are on 2 of your quests\"), at most once per zone every 30 minutes. The numbers stay on the quest lines either way."); y = y - 24
        makeCheck(f, x, y, "Say when someone in chat is on your elite quests", "questLfgAlert", "When a chat line names one of your elite quests (or the elite it asks you to kill), one chat line with their name to click and whisper. At most once per player and quest every 10 minutes. The LFG badge on the quest line lists them either way."); y = y - 24
        f:SetHeight(946)
        -- "Help others change layer": ONE switch for every Void addon (LayerHelp.lua); the hub has the same one
        local LH = rawget(_G, "VoidLayerHelp")
        if LH and rawget(_G, "VoidLayerCore") then
            kitCheck(f, x, y, LH.LABEL, LH.On, function(v) LH.Set(v and true or false) end, LH.TIP)
            y = y - 24
            if LH.AfkOn then   -- only while away (AFK), 12-30
                kitCheck(f, x, y, "Help only while I'm away (AFK)", LH.AfkOn, function(v) LH.SetAfk(v and true or false) end,
                    "Help others change layer only while you're away (AFK). Off: whenever you're solo and out of combat.")
                y = y - 24
            end
            f:SetHeight(970)
        end
    end

    f:Hide()   -- created hidden so the FIRST click opens it (CreateFrame shows by default)
    self.frame = f
    return f
end

function mod:Sync()
    if self.frame then for _, fn in ipairs(self.frame._sync) do fn() end end
end

function mod:Toggle()
    local f = self:EnsurePanel()
    if f:IsShown() then f:Hide() else self:Sync(); f:Show() end
end
