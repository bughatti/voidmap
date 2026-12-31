if (select(2, ...) or {}).retailOff or (select(2, ...) or {}).oldSheets then return end   -- VoidMap Dungeon/Gate.lua: off on WoW Forever / Dungeon guide part off; Retail\Sheets\Move.lua: an old full VoidCheatSheet runs its own
-- VoidSpy hook: enable with /vspy enable VoidCheatSheet  (no-op if VoidSpy missing/disabled)
-- Borders are one screen pixel (tools/cmd/pixelfix, 2026-11-09). WoW snaps each border
-- piece to the pixel grid, and a thin line on a fractional position can snap to 0 px: a side
-- of a box vanishes. VoidPX() asks for one real pixel, and the hook below (installed once, by
-- the first Void addon loaded) turns snapping off on the edges of flat WHITE8X8 borders, like
-- Blizzard's NineSliceUtil.DisableSharpening, so a 1 px line always covers a pixel. It also
-- moves the border 1/8 px up-left: a side sitting exactly on a pixel's middle (a box centred
-- in an odd-width window) covered no pixel and vanished (2026-11-12).
local function VoidPX()
    local s = UIParent and UIParent:GetEffectiveScale()
    if s and s > 0 and PixelUtil and PixelUtil.GetPixelToUIUnitFactor then return PixelUtil.GetPixelToUIUnitFactor() / s end
    return 1
end
if not _G.__VoidBorderHook2 and hooksecurefunc and NineSliceUtil and NineSliceUtil.ApplyLayout then
    _G.__VoidBorderHook2 = true
    local EDGES = { "TopEdge", "BottomEdge", "LeftEdge", "RightEdge",
                    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner" }
    hooksecurefunc(NineSliceUtil, "ApplyLayout", function(c)
        local i = type(c) == "table" and c.backdropInfo
        local e = i and i.edgeFile
        if type(e) ~= "string" or not e:lower():find("white8x8", 1, true) or (tonumber(i.edgeSize) or 0) > 3 then return end
        for _, k in ipairs(EDGES) do
            local t = c[k]
            if t and t.SetSnapToPixelGrid then
                t:SetSnapToPixelGrid(false)
                t:SetTexelSnappingBias(0)
            end
        end
        -- the corners hold the box's own points; the edges and the background hang off them
        local sc = c.GetEffectiveScale and c:GetEffectiveScale()
        if not (sc and sc > 0 and PixelUtil and PixelUtil.GetPixelToUIUnitFactor) then return end
        local d = PixelUtil.GetPixelToUIUnitFactor() / sc / 8
        for n = 5, 8 do
            local t = c[EDGES[n]]
            if t and t.GetNumPoints and t:GetNumPoints() == 1 then
                local p, rel, rp, x, y = t:GetPoint(1)
                if rel == c then
                    t:ClearAllPoints()
                    t:SetPoint(p, c, rp, (x or 0) - d, (y or 0) + d)
                end
            end
        end
    end)
end
local function dbg(fmt, ...) if VoidSpy and VoidSpy.Log then VoidSpy:Log("VoidCheatSheet", fmt, ...) end end

----------------------------------------------------------------------
-- VoidCheatSheet — In-game boss & dungeon cheat sheets
-- Shows mechanics, role tips, and TL;DR for raids, M+ dungeons, delves
-- Auto-shows on target or encounter start, manual via /cs
----------------------------------------------------------------------

local _, ns = ...   -- ns.MoveSize (VoidMove.lua)
local ADDON_NAME = "VoidCheatSheet"
local FONT = STANDARD_TEXT_FONT
local D = VoidCheatSheetData

VoidMapSheetsDB = VoidMapSheetsDB or {}

-- Settings are per character (CharSettings.lua); window positions and saved
-- boss spots stay account-wide.
select(2, ...).CharSettings.Register("VoidMapSheets", "VoidMapSheetsDB", { "autoPopup", "minimapHidden" }, nil, true)   -- loaded at login (inside VoidMap since 12-31: no addon of that name)

-- Per character: weekly boss kills (lockouts are per character) and Labyrinth progress.
-- Up to 2.4.12 these were account-wide, so one character's kills showed on all of them.
local function CharDB()
    VoidMapSheetsCharDB = VoidMapSheetsCharDB or {}
    return VoidMapSheetsCharDB
end

----------------------------------------------------------------------
-- Colors
----------------------------------------------------------------------
local C_CYAN = "|cFF00C7FF"
local C_GOLD = "|cFFFFD100"
local C_GREEN = "|cFF00FF00"
local C_RED = "|cFFFF4444"
-- WoW Forever (Classic+ on the modern client, TOC 16001).
local IS_FOREVER = (select(4, GetBuildInfo()) or 0) < 100000
local C_BLUE = "|cFF5599FF"
local C_ORANGE = "|cFFFF9900"
local C_DIM = "|cFF8C8C9E"
local C_WHITE = "|cFFFFFFFF"
local C_PURPLE = "|cFFB48EF7"
local C_YELLOW = "|cFFFFFF00"

----------------------------------------------------------------------
-- Role detection
----------------------------------------------------------------------
local ROLE_COLORS = {
    tank = C_BLUE,
    healer = C_GREEN,
    dps = C_RED,
}
local ROLE_LABELS = {
    tank = "TANK",
    healer = "HEALER",
    dps = "DPS",
}

-- "[M+]" only inside a keystone or a Mythic dungeon; "[Dungeon]" otherwise
-- (Normal/Heroic/follower runs were all labelled M+).
local function DungeonTag()
    if IS_FOREVER then return "[Dungeon]" end   -- no Mythic+ in Forever
    local inKey = C_ChallengeMode and C_ChallengeMode.GetActiveChallengeMapID
        and (C_ChallengeMode.GetActiveChallengeMapID() or 0) > 0
    local _, instType, diff = GetInstanceInfo()
    if inKey or (instType == "party" and (diff == 8 or diff == 23)) then return "[M+]" end
    if instType ~= "party" then return "[M+]" end   -- browsing from outside: the pool is the M+ pool
    return "[Dungeon]"
end

-- Chat channel for Share. LFG/LFR/follower groups are instance groups: PARTY fails there
-- with "You aren't in a party", so INSTANCE_CHAT must win. nil when solo.
local function GetShareChannel()
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
    return nil
end

-- SendChatMessage throws "Chat message limits exceeded" for lines over 255 bytes or a
-- burst of lines, which aborted the share after line 1. Strip colors, split long lines on
-- word boundaries, and pace the queue so a full share always goes out.
local CHAT_MAX, CHAT_GAP = 250, 0.35
-- Global SendChatMessage is a deprecation shim (absent without fallbacks loaded).
local SendChat = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
local chatQueue, chatBusy = {}, false
local function PumpChat()
    local item = table.remove(chatQueue, 1)
    if not item then chatBusy = false; return end
    pcall(SendChat, item[1], item[2])
    C_Timer.After(CHAT_GAP, PumpChat)
end
local function SendChunked(text, channel)
    text = ((text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    while #text > CHAT_MAX do
        local cut = text:sub(1, CHAT_MAX):match("^.*() ") or CHAT_MAX
        chatQueue[#chatQueue + 1] = { text:sub(1, cut - 1), channel }
        text = text:sub(cut + 1)
    end
    if text ~= "" then chatQueue[#chatQueue + 1] = { text, channel } end
    if not chatBusy then chatBusy = true; PumpChat() end
end

local function GetPlayerRole()
    -- Forever: the spec API lies (Rogue = spec 1 / Intellect) and the
    -- GetSpecializationRole global is missing, so the pcall below always fell
    -- through to "dps". Use the assigned group role instead; "NONE" = dps.
    -- (Forever audit, 2026-11-10)
    if IS_FOREVER then
        local r = UnitGroupRolesAssigned and UnitGroupRolesAssigned("player")
        if r == "TANK" then return "tank" end
        if r == "HEALER" then return "healer" end
        return "dps"
    end
    local role = "dps"
    pcall(function()
        -- C_SpecializationInfo.GetSpecialization is the modern (10.x+) path;
        -- fall back to the global if the namespace isn't yet populated.
        local getSpec = (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) or GetSpecialization
        local spec = getSpec and getSpec()
        if spec then
            local r = GetSpecializationRole(spec)
            if r == "TANK" then role = "tank"
            elseif r == "HEALER" then role = "healer"
            else role = "dps" end
        end
    end)
    return role
end

----------------------------------------------------------------------
-- Boss portrait + tank swap helpers
----------------------------------------------------------------------
local portraitCache = {}  -- [encounterID] = "texturePath"

local function GetBossPortraitIcon(boss)
    if not boss or not boss.encounterID then return nil end
    local eid = boss.encounterID
    if portraitCache[eid] ~= nil then
        return portraitCache[eid] or nil  -- may be cached as false
    end

    local iconImage
    local ok = pcall(function()
        -- C_EncounterJournal is the modern (10.x+) namespace; legacy EJ_* globals
        -- still exist but tend to spam taint in 12.0.5. Prefer the C_ form.
        local CEJ = C_EncounterJournal
        if CEJ and CEJ.SetSelectedInstance and boss.instanceID then
            pcall(CEJ.SetSelectedInstance, boss.instanceID)
        elseif EJ_SelectInstance and boss.instanceID then
            pcall(EJ_SelectInstance, boss.instanceID)
        end
        if CEJ and CEJ.SetSelectedEncounter then
            pcall(CEJ.SetSelectedEncounter, eid)
        elseif EJ_SelectEncounter then
            pcall(EJ_SelectEncounter, eid)
        end
        local _, _, _, _, img = EJ_GetCreatureInfo(1, eid)
        iconImage = img
    end)

    portraitCache[eid] = iconImage or false
    if ok and iconImage and iconImage ~= "" then
        return iconImage
    end
    return nil
end

local function SetBossPortrait(hostFrame, boss)
    if not hostFrame or not hostFrame.portrait then return false end
    local icon = boss and GetBossPortraitIcon(boss)
    if icon then
        hostFrame.portrait:SetTexture(icon)
        hostFrame.portrait:Show()
        if hostFrame.title and hostFrame._titleAnchorPortrait then
            local a = hostFrame._titleAnchorPortrait
            hostFrame.title:ClearAllPoints()
            hostFrame.title:SetPoint(a.point, a.x, a.y)
        end
        return true
    else
        hostFrame.portrait:Hide()
        if hostFrame.title and hostFrame._titleAnchor then
            local a = hostFrame._titleAnchor
            hostFrame.title:ClearAllPoints()
            hostFrame.title:SetPoint(a.point, a.x, a.y)
        end
        return false
    end
end

local TS_TRIGGER_LABELS = {
    stacks   = "STACKS",
    cast     = "PER CAST",
    rotation = "ROTATION",
    mechanic = "MECHANIC",
}

local function FormatTankSwapLine(ts, compact)
    if not ts then return nil end
    local tag = TS_TRIGGER_LABELS[ts.trigger] or "SWAP"
    local head
    if ts.trigger == "stacks" and ts.stacks then
        head = "TANK SWAP (" .. tag .. "): " .. ts.stacks .. " stacks of " .. (ts.debuff or "?")
    elseif ts.debuff then
        head = "TANK SWAP (" .. tag .. "): " .. ts.debuff
    else
        head = "TANK SWAP (" .. tag .. ")"
    end
    if compact then
        return "|cFFFF4444" .. head .. "|r"
    end
    if ts.note then
        return "|cFFFF4444" .. head .. "|r\n  |cFFC7C7D0" .. ts.note .. "|r"
    end
    return "|cFFFF4444" .. head .. "|r"
end

----------------------------------------------------------------------
-- Main Frame (full panel)
----------------------------------------------------------------------
local frame

local function CreateCheatFrame()
    if frame then return frame end

    local f = CreateFrame("Frame", "VoidCheatSheetFrame", UIParent, "BackdropTemplate")
    f:SetSize(420, 500)
    f:SetPoint("RIGHT", UIParent, "RIGHT", -20, 0)
    f:SetFrameStrata("HIGH")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = VoidPX() })
    f:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
    f:SetBackdropBorderColor(0, 0.78, 1, 0.4)
    f:SetMovable(true)
    f:SetResizable(true)
    f:SetResizeBounds(250, 200, 800, 900)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint(1)
        VoidMapSheetsDB.position = { point = point, relPoint = relPoint, x = x, y = y }
    end)
    -- Ctrl + Alt + mouse wheel resizes it (12-27)
    if ns.MoveSize then
        ns.MoveSize(f, { db = function() return VoidMapSheetsDB end, key = "panel", onSized = function(self)
            local point, _, relPoint, x, y = self:GetPoint(1)
            VoidMapSheetsDB.position = { point = point, relPoint = relPoint, x = x, y = y }
        end })
    end

    -- Resize handle
    local resizeBtn = CreateFrame("Button", nil, f)
    resizeBtn:SetSize(16, 16)
    resizeBtn:SetPoint("BOTTOMRIGHT", -2, 2)
    resizeBtn:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resizeBtn:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resizeBtn:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    resizeBtn:SetScript("OnMouseDown", function()
        f:StartSizing("BOTTOMRIGHT")
    end)
    resizeBtn:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        local w, h = f:GetSize()
        VoidMapSheetsDB.size = { w = w, h = h }
        if f.child then f.child:SetWidth(f.scroll:GetWidth() - 4) end
        if f.content then
            f.content:SetWidth(f.scroll:GetWidth() - 12)
            local textHeight = f.content:GetStringHeight() or 400
            f.child:SetHeight(textHeight + 20)
        end
    end)

    -- Restore position and size
    if VoidMapSheetsDB.position then
        f:ClearAllPoints()
        f:SetPoint(VoidMapSheetsDB.position.point, UIParent, VoidMapSheetsDB.position.relPoint,
            VoidMapSheetsDB.position.x, VoidMapSheetsDB.position.y)
    end
    if VoidMapSheetsDB.size then
        f:SetSize(VoidMapSheetsDB.size.w, VoidMapSheetsDB.size.h)
    end

    -- Close button
    local close = CreateFrame("Button", nil, f)
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetNormalFontObject(GameFontNormal)
    local closeTxt = close:CreateFontString(nil, "OVERLAY")
    closeTxt:SetFont(FONT, 14, "OUTLINE")
    closeTxt:SetText("|cFFFF4444x|r")
    closeTxt:SetAllPoints()
    close:SetScript("OnClick", function() f:Hide() end)

    -- Share button (post TL;DR to party/raid chat)
    local shareBtn = CreateFrame("Button", nil, f)
    shareBtn:SetSize(50, 18)
    shareBtn:SetPoint("TOPRIGHT", -28, -5)
    local shareBg = shareBtn:CreateTexture(nil, "BACKGROUND")
    shareBg:SetAllPoints()
    shareBg:SetColorTexture(0, 0.5, 0.7, 0.3)
    local shareTxt = shareBtn:CreateFontString(nil, "OVERLAY")
    shareTxt:SetFont(FONT, 10, "OUTLINE")
    shareTxt:SetText(C_CYAN .. "Share|r")
    shareTxt:SetAllPoints()
    shareBtn:SetScript("OnClick", function()
        if f.currentBoss then
            local channel = GetShareChannel()
            if channel then
                local boss = f.currentBoss
                SendChunked("[VoidMap] " .. boss.name, channel)
                SendChunked("TL;DR: " .. (boss.tldr or ""), channel)
                local role = GetPlayerRole()
                local tip = boss[role]
                if tip then
                    SendChunked(ROLE_LABELS[role] .. ": " .. tip, channel)
                end
                print(C_CYAN .. "VoidCheatSheet:|r Shared to " .. channel)
            else
                print(C_CYAN .. "VoidCheatSheet:|r Must be in a group to share.")
            end
        end
    end)
    shareBtn:SetScript("OnEnter", function(self)
        shareBg:SetColorTexture(0, 0.6, 0.8, 0.5)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Post boss TL;DR + role tip to party/raid chat")
        GameTooltip:Show()
    end)
    shareBtn:SetScript("OnLeave", function()
        shareBg:SetColorTexture(0, 0.5, 0.7, 0.3)
        GameTooltip:Hide()
    end)

    -- Boss portrait (optional, set via SetBossPortrait)
    local portrait = f:CreateTexture(nil, "ARTWORK")
    portrait:SetSize(40, 40)
    portrait:SetPoint("TOPLEFT", 8, -4)
    portrait:Hide()
    f.portrait = portrait

    -- Title
    local title = f:CreateFontString(nil, "OVERLAY")
    title:SetFont(FONT, 14, "OUTLINE")
    title:SetPoint("TOPLEFT", 12, -8)
    title:SetTextColor(0, 0.78, 1)
    f.title = title
    f._titleAnchor = { point = "TOPLEFT", x = 12, y = -8 }
    f._titleAnchorPortrait = { point = "TOPLEFT", x = 54, y = -8 }

    -- Scroll frame
    local sf = CreateFrame("ScrollFrame", nil, f)
    sf:SetPoint("TOPLEFT", 8, -28)
    sf:SetPoint("BOTTOMRIGHT", -8, 8)
    sf:EnableMouseWheel(true)

    local child = CreateFrame("Frame", nil, sf)
    child:SetWidth(sf:GetWidth() or 400)
    sf:SetScrollChild(child)

    sf:SetScript("OnMouseWheel", function(self, delta)
        local cur = self:GetVerticalScroll()
        local mx = self:GetVerticalScrollRange()
        self:SetVerticalScroll(math.max(0, math.min(mx, cur - delta * 30)))
    end)

    -- Scroll indicator
    local sInd = sf:CreateTexture(nil, "OVERLAY")
    sInd:SetWidth(3)
    sInd:SetColorTexture(1, 1, 1, 0.12)
    sInd:SetPoint("TOPRIGHT", 0, 0)
    sInd:SetHeight(20)
    sInd:Hide()
    sf:SetScript("OnScrollRangeChanged", function()
        local mx = sf:GetVerticalScrollRange()
        if mx <= 0 then sInd:Hide(); return end
        sInd:Show()
        local sh = sf:GetHeight()
        local ch = child:GetHeight()
        if ch <= 0 then ch = 1 end
        local ih = math.max(15, (sh / ch) * sh)
        sInd:SetHeight(ih)
    end)

    f.scroll = sf
    f.child = child
    f.content = child:CreateFontString(nil, "OVERLAY")
    f.content:SetFont(FONT, 11, "")
    f.content:SetPoint("TOPLEFT", 4, -4)
    f.content:SetWidth(390)
    f.content:SetJustifyH("LEFT")
    f.content:SetWordWrap(true)
    f.content:SetSpacing(3)

    -- Reflow text on show and resize
    local function ReflowText()
        local scrollW = sf:GetWidth()
        if scrollW <= 0 then scrollW = 400 end
        child:SetWidth(scrollW - 4)
        f.content:SetWidth(scrollW - 12)
        local textHeight = f.content:GetStringHeight() or 400
        child:SetHeight(textHeight + 20)
    end

    f:SetScript("OnShow", ReflowText)
    f:SetScript("OnSizeChanged", function()
        C_Timer.After(0.05, ReflowText)
    end)
    f.ReflowText = ReflowText

    tinsert(UISpecialFrames, "VoidCheatSheetFrame")
    f:Hide()
    frame = f
    return f
end

----------------------------------------------------------------------
-- Compact tooltip frame (auto-popup on target)
----------------------------------------------------------------------
local tooltipFrame

-- Forward declaration: ShowBoss is called by the tooltip click handler below and by
-- the /cs slash handler, but defined further down. It MUST be declared before its
-- first use — a second `local ShowBoss` after the definition shadows it with nil
-- (that broke every `/cs <boss>` lookup from 2.2.0 to 2.4.0).
local ShowBoss

local function CreateTooltipFrame()
    if tooltipFrame then return tooltipFrame end

    local f = CreateFrame("Frame", "VoidCheatSheetTooltip", UIParent, "BackdropTemplate")
    f:SetSize(300, 120)
    -- Default LEFT of the objective-tracker column: the old (-20, -200) spot sat directly
    -- on top of the quest tracker under the minimap. Drag to taste -- position persists.
    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -440, -180)
    f:SetFrameStrata("HIGH")
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = VoidPX() })
    f:SetBackdropColor(0.05, 0.05, 0.07, 0.92)
    f:SetBackdropBorderColor(0, 0.78, 1, 0.5)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    -- Plain drag moves it (the user, 11-12: every box movable without a hidden key); a click
    -- without a drag opens the full panel (on mouse UP, so starting a drag never opens it).
    f:SetScript("OnDragStart", function(self)
        self.dragged = true
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if self.SetUserPlaced then self:SetUserPlaced(false) end
        local point, _, relPoint, x, y = self:GetPoint(1)
        VoidMapSheetsDB.tooltipPos = { point = point, relPoint = relPoint, x = x, y = y }
    end)
    -- Ctrl + Alt + mouse wheel resizes it (12-27)
    if ns.MoveSize then
        ns.MoveSize(f, { db = function() return VoidMapSheetsDB end, key = "tooltip", onSized = function(self)
            local point, _, relPoint, x, y = self:GetPoint(1)
            VoidMapSheetsDB.tooltipPos = { point = point, relPoint = relPoint, x = x, y = y }
        end })
    end

    -- One-time migration: saved positions from before the default moved (v2) were mostly
    -- the old on-top-of-the-tracker spot -- reset once so everyone gets the new default.
    -- Any drag AFTER this re-saves and persists as usual.
    if (VoidMapSheetsDB.tooltipPosVer or 1) < 2 then
        VoidMapSheetsDB.tooltipPos = nil
        VoidMapSheetsDB.tooltipPosVer = 2
    end

    -- Restore tooltip position
    if VoidMapSheetsDB.tooltipPos then
        f:ClearAllPoints()
        f:SetPoint(VoidMapSheetsDB.tooltipPos.point, UIParent, VoidMapSheetsDB.tooltipPos.relPoint,
            VoidMapSheetsDB.tooltipPos.x, VoidMapSheetsDB.tooltipPos.y)
    end

    -- Boss portrait (optional)
    local portrait = f:CreateTexture(nil, "ARTWORK")
    portrait:SetSize(28, 28)
    portrait:SetPoint("TOPLEFT", 6, -4)
    portrait:Hide()
    f.portrait = portrait

    -- Title
    local title = f:CreateFontString(nil, "OVERLAY")
    title:SetFont(FONT, 12, "OUTLINE")
    title:SetPoint("TOPLEFT", 8, -6)
    title:SetTextColor(0, 0.78, 1)
    f.title = title
    f._titleAnchor = { point = "TOPLEFT", x = 8, y = -6 }
    f._titleAnchorPortrait = { point = "TOPLEFT", x = 40, y = -6 }

    -- "Click for full" hint
    local hint = f:CreateFontString(nil, "OVERLAY")
    hint:SetFont(FONT, 9, "")
    hint:SetPoint("TOPRIGHT", -6, -7)
    hint:SetText(C_DIM .. "click: full - drag: move|r")
    f.hint = hint

    -- Body
    local body = f:CreateFontString(nil, "OVERLAY")
    body:SetFont(FONT, 10, "")
    body:SetPoint("TOPLEFT", 8, -22)
    body:SetPoint("BOTTOMRIGHT", -8, 6)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    body:SetWordWrap(true)
    body:SetSpacing(2)
    f.body = body

    f:SetScript("OnMouseDown", function() f.dragged = false end)
    f:SetScript("OnMouseUp", function(_, button)
        -- a click (no drag) expands to the full panel; opening on press made dragging impossible
        if f.dragged or button ~= "LeftButton" then f.dragged = false; return end
        if f.currentBoss then
            ShowBoss(f.currentBoss)
            f:Hide()
        end
    end)

    f:Hide()
    tooltipFrame = f
    return f
end

local function ShowTooltip(boss)
    -- Hide full panel when showing tooltip
    if frame and frame:IsShown() then frame:Hide() end

    local f = CreateTooltipFrame()
    f.currentBoss = boss

    local playerRole = GetPlayerRole()
    local typeTag = ""
    if boss.contentType == "dungeon" then
        typeTag = C_ORANGE .. DungeonTag() .. " |r"
    elseif boss.contentType == "delve" then
        typeTag = C_PURPLE .. "[Delve] " .. "|r"
    else
        typeTag = C_RED .. "[Raid] " .. "|r"
    end

    SetBossPortrait(f, boss)
    f.title:SetText(typeTag .. C_CYAN .. boss.name .. "|r")

    -- Build compact body: TL;DR + tank swap (if tank) + role tip
    local lines = {}
    lines[#lines + 1] = C_GOLD .. "TL;DR:|r " .. C_WHITE .. boss.tldr .. "|r"
    if boss.tankSwap then
        local ts = FormatTankSwapLine(boss.tankSwap, (playerRole ~= "tank"))
        if ts then
            lines[#lines + 1] = ts
        end
    end
    lines[#lines + 1] = ""
    local tip = boss[playerRole]
    if tip then
        local color = ROLE_COLORS[playerRole]
        local label = ROLE_LABELS[playerRole]
        lines[#lines + 1] = C_GREEN .. ">>> " .. "|r" .. color .. label .. ":|r " .. C_WHITE .. tip .. "|r"
    end

    f.body:SetText(table.concat(lines, "\n"))

    -- Auto-size height to content
    local textHeight = f.body:GetStringHeight() or 60
    f:SetHeight(textHeight + 32)

    f:Show()
    return f
end

----------------------------------------------------------------------
-- Build cheat sheet text (full panel)
----------------------------------------------------------------------
local function BuildCheatText(boss, playerRole)
    local lines = {}
    local function L(s) lines[#lines + 1] = s end

    -- Content type badge
    if boss.contentType == "dungeon" then
        L(C_ORANGE .. (DungeonTag() == "[M+]" and "[MYTHIC+ DUNGEON]" or "[DUNGEON]") .. "|r")
    elseif boss.contentType == "delve" then
        L(C_PURPLE .. "[DELVE]|r")
    end

    -- Type + TL;DR
    if boss.bossType then
        L(C_DIM .. "Type: " .. boss.bossType .. "|r")
    end
    L(C_GOLD .. "TL;DR:|r " .. C_WHITE .. boss.tldr .. "|r")
    L("")

    -- Tank swap callout (prominent)
    if boss.tankSwap then
        local ts = FormatTankSwapLine(boss.tankSwap, false)
        if ts then
            L(ts)
            L("")
        end
    end

    -- Bloodlust timing
    if boss.bloodlust then
        L(C_RED .. "BLOODLUST:|r " .. C_WHITE .. boss.bloodlust .. "|r")
        L("")
    end

    -- Phases
    if boss.phases and #boss.phases > 0 then
        L(C_CYAN .. "== PHASES ==|r")
        for _, phase in ipairs(boss.phases) do
            L(C_GOLD .. phase.name .. ":|r " .. C_WHITE .. phase.desc .. "|r")
        end
        L("")
    end

    -- Abilities
    if boss.abilities and #boss.abilities > 0 then
        L(C_CYAN .. "== MECHANICS ==|r")
        for _, ability in ipairs(boss.abilities) do
            L(C_ORANGE .. ability.name .. "|r")
            L("  " .. C_DIM .. ability.desc .. "|r")
        end
        L("")
    end

    -- Trash (dungeon-specific)
    if boss.trash then
        L(C_RED .. "== DANGEROUS TRASH ==|r")
        L(C_WHITE .. boss.trash .. "|r")
        L("")
    end

    -- Add Priority
    if boss.addPriority then
        L(C_CYAN .. "== ADD PRIORITY ==|r")
        L(C_WHITE .. boss.addPriority .. "|r")
        L("")
    end

    -- Companion tip (delve-specific)
    if boss.companion then
        L(C_PURPLE .. "== COMPANION ==|r")
        L(C_WHITE .. boss.companion .. "|r")
        L("")
    end

    -- Role-specific tips (highlight player's role)
    L(C_CYAN .. "== ROLE TIPS ==|r")
    local roles = { "tank", "healer", "dps" }
    for _, role in ipairs(roles) do
        local color = ROLE_COLORS[role]
        local label = ROLE_LABELS[role]
        local tip = boss[role]
        if tip then
            local prefix = ""
            if role == playerRole then
                prefix = C_GREEN .. ">>> " .. "|r"
            end
            L(prefix .. color .. label .. ":|r " .. C_WHITE .. tip .. "|r")
            L("")
        end
    end

    -- Positioning
    if boss.positioning then
        L(C_CYAN .. "== POSITIONING ==|r")
        L(C_WHITE .. boss.positioning .. "|r")
        L("")
    end

    -- Common Wipe Causes
    if boss.wipes then
        L(C_RED .. "== COMMON WIPES ==|r")
        L(C_WHITE .. boss.wipes .. "|r")
        L("")
    end

    -- Heroic differences
    if boss.heroic then
        L(C_ORANGE .. "== HEROIC ==|r")
        L(C_WHITE .. boss.heroic .. "|r")
        L("")
    end

    -- Mythic differences
    if boss.mythic then
        L(C_RED .. "== MYTHIC ==|r")
        L(C_WHITE .. boss.mythic .. "|r")
        L("")
    end

    -- Tyrannical note (dungeon-specific)
    if boss.tyrannical then
        L(C_YELLOW .. "== TYRANNICAL ==|r")
        L(C_WHITE .. boss.tyrannical .. "|r")
        L("")
    end

    return table.concat(lines, "\n")
end

----------------------------------------------------------------------
-- Show cheat sheet for a boss (full panel) — assignment form binds to
-- the forward-declared local at the top of the file (avoids global taint).
----------------------------------------------------------------------
ShowBoss = function(boss)
    -- Hide tooltip when showing full panel
    if tooltipFrame and tooltipFrame:IsShown() then tooltipFrame:Hide() end

    local f = CreateCheatFrame()
    local playerRole = GetPlayerRole()

    f.currentBoss = boss
    f.currentInst = nil  -- not an instance view: scenario updates must not re-render over it
    SetBossPortrait(f, boss)
    f.title:SetText(C_CYAN .. boss.name .. "|r")
    f.content:SetText(BuildCheatText(boss, playerRole))

    local textHeight = f.content:GetStringHeight() or 400
    f.child:SetHeight(textHeight + 20)
    f.scroll:SetVerticalScroll(0)

    f:Show()
end

----------------------------------------------------------------------
-- Find boss by name (fuzzy) — searches all content types
----------------------------------------------------------------------
-- Case-sensitive exact match (for tainted strings from UnitName/tooltip)
-- Tainted strings can be used as table keys if the key already exists (tested)
-- But :lower() and :gsub() crash on tainted strings
local function FindBossExact(search)
    if not search or not D.byExactName then return nil end
    -- Direct table lookup — works even with tainted strings if the key exists
    return D.byExactName[search]
end

-- Case-insensitive fuzzy match (for clean strings from slash commands)
local function FindBoss(search)
    if not search or search == "" then return nil end
    search = search:lower():gsub("%s+", "")

    if not D.byName then return nil end

    -- Exact match first
    if D.byName[search] then return D.byName[search] end

    -- Partial match
    for key, boss in pairs(D.byName) do
        if key:find(search, 1, true) then
            return boss
        end
    end
    return nil
end

-- Exact match only, for names read off a TARGET / MOUSEOVER unit. The partial match
-- above popped sheets for any NPC whose name sits inside a boss name (a critter named
-- "Cat" would match "Repli-cat-ing Venomborne"; it popped in The Waking Shores, 2026-10-24).
local function FindBossForUnit(name)
    if not name or name == "" or not D.byName then return nil end
    local low = name:lower()
    return D.byName[(low:gsub("%s+", ""))] or D.byName[(low:gsub("[%s%-']", ""))]
end

----------------------------------------------------------------------
-- Find instance by name (fuzzy) — raids, dungeons, delves
----------------------------------------------------------------------
-- "Altar of Fangs" / "altaroffangs" / "Kings' Rest" / "kingsrest" all compare equal.
local function NormKey(s)
    return ((s or ""):lower():gsub("[%s%-']", ""))
end

local function FindInstance(search)
    if not search or search == "" then return nil end
    search = NormKey(search)
    if search == "" then return nil end

    -- Forever instance-name aliases (wing names like "Scarlet Monastery: Library"
    -- that are not a substring of the entry name). Filled by ForeverDungeonData.lua.
    local aliased = D.instanceAliases and D.instanceAliases[search]
    if aliased then return aliased, "dungeon" end

    local groups = { { D.raids, "raid" }, { D.dungeons, "dungeon" }, { D.delves, "delve" } }
    for _, g in ipairs(groups) do
        for _, inst in ipairs(g[1] or {}) do
            if NormKey(inst.name):find(search, 1, true) then
                return inst, g[2]
            end
        end
    end

    return nil, nil
end

----------------------------------------------------------------------
-- Killed boss tracking (raid lockout awareness)
-- Keyed by encounterID; value = unix timestamp when entry expires.
----------------------------------------------------------------------
local function SecondsUntilWeeklyReset()
    if C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset then
        local s = C_DateAndTime.GetSecondsUntilWeeklyReset()
        if s and s > 0 then return s end
    end
    return 604800
end

local function PurgeExpiredKills()
    CharDB().killed = CharDB().killed or {}
    local now = time()
    for eid, expiry in pairs(CharDB().killed) do
        if type(expiry) ~= "number" or expiry <= now then
            CharDB().killed[eid] = nil
        end
    end
end

local function IsBossKilled(boss)
    if not boss or not boss.encounterID then return false end
    -- Prefer live Blizzard lockout data over SavedVariables when available
    -- (C_RaidLocks added in 12.0 — instant per-boss query, no SV dependency).
    if C_RaidLocks and C_RaidLocks.IsEncounterComplete and boss.mapID then
        local ok, complete = pcall(C_RaidLocks.IsEncounterComplete, boss.mapID, boss.encounterID)
        if ok and complete then return true end
    end
    CharDB().killed = CharDB().killed or {}
    local expiry = CharDB().killed[boss.encounterID]
    if not expiry then return false end
    if expiry <= time() then
        CharDB().killed[boss.encounterID] = nil
        return false
    end
    return true
end

local function MarkBossKilled(encounterID)
    if not encounterID then return end
    CharDB().killed = CharDB().killed or {}
    CharDB().killed[encounterID] = time() + SecondsUntilWeeklyReset()
end

local function SyncKillsFromLockouts()
    PurgeExpiredKills()
    local n = GetNumSavedInstances and GetNumSavedInstances() or 0
    if n <= 0 then return end
    for i = 1, n do
        -- Returns: name, lockoutID, reset, difficultyID, locked, extended,
        -- instanceIDMostSig, isRaid, maxPlayers, difficultyName, numEncounters, encounterProgress
        -- numEncounters is slot 11 (the prior implementation read slot 12 = encounterProgress
        -- bitmask, which produced bogus iteration counts on partially-killed raids).
        -- pcall's ok flag comes first, so slot 11 is the 12th value here.
        local ok, _, _, _, _, locked, _, _, _, _, _, numEnc = pcall(GetSavedInstanceInfo, i)
        -- Defensive: API can return numEnc as string (or empty) in some
        -- 12.0.5 cases. Coerce to number before comparison.
        numEnc = tonumber(numEnc) or 0
        if ok and locked and numEnc > 0 then
            for j = 1, numEnc do
                local infoOk, bossName, _, isKilled = pcall(GetSavedInstanceEncounterInfo, i, j)
                if infoOk and isKilled and bossName then
                    local boss = D.byExactName and D.byExactName[bossName]
                    if boss and boss.encounterID then
                        MarkBossKilled(boss.encounterID)
                    end
                end
            end
        end
    end
end

----------------------------------------------------------------------
-- Show all bosses for an instance (raid, dungeon, or delve)
----------------------------------------------------------------------
----------------------------------------------------------------------
-- Labyrinth of Kindo'jan room tracker. Rooms aren't boss encounters (no
-- ENCOUNTER_END), they're SCENARIO STAGES -- the same data behind the
-- objective tracker. A stage only advances when its objective is done, so
-- "the stage name changed away from a room" = that room is cleared. Per run:
-- reset when you zone in fresh (not on /reload). Hub stage = "Empty Halls".
----------------------------------------------------------------------
local LAB_NAME, LAB_HUB, LAB_ROOMS = "The Labyrinth of Kindo'jan", "Empty Halls", 9
-- Between-room stages: never counted as a cleared room (verified in game 2026-10-18 --
-- "Choose Your Path" shows after each room while you pick the next door).
local LAB_HUBS = { ["Empty Halls"] = true, ["Choose Your Path"] = true,
    -- the boss chamber is a stage too, not one of the 9 rooms (counted 12/9 on the kill run)
    ["Soul of the Labyrinth"] = true,
    -- end-of-run stages (were counted as rooms, saved data 2026-10-21)
    ["Treasure Room"] = true, ["Collect Your Reward!"] = true }

local function InLabyrinth()
    local name = GetInstanceInfo()
    return name == LAB_NAME
end

local function LabState()
    CharDB().lab = CharDB().lab or { cleared = {}, count = 0 }
    local s = CharDB().lab
    -- drop any hub stage an older build counted as a room
    for hub in pairs(LAB_HUBS) do
        if s.cleared[hub] then s.cleared[hub] = nil; s.count = math.max(0, (s.count or 1) - 1) end
    end
    -- More than 9 rooms can't happen in one run: it's leftover from older runs
    -- (an earlier build never reset between runs -- saved count hit 17). Start over.
    if (s.count or 0) > LAB_ROOMS then
        CharDB().lab = { cleared = {}, count = 0, current = s.current }
        s = CharDB().lab
    end
    return s
end

-- current stage name + objective lines, straight from the scenario API
local function LabStage()
    if not (C_ScenarioInfo and C_ScenarioInfo.GetScenarioStepInfo) then return nil end
    local ok, st = pcall(C_ScenarioInfo.GetScenarioStepInfo)
    if not ok or not st or not st.title or st.title == "" then return nil end
    local crit = {}
    for i = 1, (st.numCriteria or 0) do
        local ok2, c = pcall(C_ScenarioInfo.GetCriteriaInfo, i)
        if ok2 and c and c.description and c.description ~= "" then
            local prog = ""
            if c.totalQuantity and c.totalQuantity > 1 then
                prog = (" %d/%d"):format(c.quantity or 0, c.totalQuantity)
            elseif c.isWeightedProgress and c.quantity then
                prog = (" %d%%"):format(c.quantity)
            end
            crit[#crit + 1] = (c.completed and "|cff55ff55" or "|cffffffff") .. c.description .. prog .. "|r"
        end
    end
    return st.title, crit, st.description
end

local function LabTier()
    local _, _, _, diffName = GetInstanceInfo()
    return diffName and tonumber(tostring(diffName):match("(%d+)"))
end

-- Called on every scenario update while inside: count a room when we LEAVE it.
local function LabTrack()
    if not InLabyrinth() then return end
    local s = LabState()
    local stage = LabStage()
    -- New run? Each room appears once per run, so walking into a room we already
    -- counted means a fresh run. (The zone-in reset alone missed it: the count
    -- reached 17 across runs and showed 9/9 at the start of a new one, 2026-10-21.)
    if stage and stage ~= s.current and not LAB_HUBS[stage] and s.cleared[stage] then
        CharDB().lab = { cleared = {}, count = 0 }
        s = CharDB().lab
    end
    if stage and stage ~= s.current then
        if s.current and not LAB_HUBS[s.current] and not s.cleared[s.current] then
            s.cleared[s.current] = true
            s.count = (s.count or 0) + 1
        end
        s.current = stage
    end
    -- the hub's own text says when every chamber is done -- trust it over our count
    if stage == LAB_HUB then
        local _, _, desc = LabStage()
        if desc and desc:lower():find("cleared all chambers", 1, true) then s.count = math.max(s.count or 0, LAB_ROOMS) end
    end
end

-- Restored Coffer Keys (a currency in Midnight). The end-of-run Bountiful Coffers each
-- need one, and a full Tier 8+ run gives 3 -- with 0 keys you leave the gear behind.
-- ID found by NAME once (no hardcoded id to go stale), cached for the session.
local keyCurrencyID
local function CofferKeys()
    if keyCurrencyID == nil then
        keyCurrencyID = false
        if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
            for id = 2800, 3800 do
                local ok, c = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
                if ok and c and c.name == "Restored Coffer Key" then keyCurrencyID = id; break end
            end
        end
    end
    if not keyCurrencyID then return nil end
    local ok, c = pcall(C_CurrencyInfo.GetCurrencyInfo, keyCurrencyID)
    return ok and c and c.quantity or nil
end

local function LabProgressLines(inst, L)
    local s = LabState()
    local keys = CofferKeys()
    -- Outside the Labyrinth: no run in progress, just what to bring next time.
    if not InLabyrinth() then
        L(C_PURPLE .. "== BEFORE YOUR NEXT RUN ==|r")
        if keys then
            L((keys < 3 and C_RED or C_GREEN) .. ("Coffer Keys: %d -- a full Tier 8+ run ends with 3 chests that need 3 keys."):format(keys) .. "|r")
        end
        L(C_DIM .. "Room tracking starts when you enter.|r")
        L("")
        return true
    end
    local stage, crit = LabStage()
    local tier = LabTier()
    local n = math.min(s.count or 0, LAB_ROOMS)
    L(C_PURPLE .. "== LABYRINTH PROGRESS ==|r")
    L(C_WHITE .. (tier and ("Tier " .. tier .. "  -  ") or "") .. "Rooms cleared: " .. C_GOLD .. n .. "/" .. LAB_ROOMS .. "|r")
    if keys then
        if keys < 3 then
            L(C_RED .. ("Coffer Keys: %d -- the 3 end-of-run chests need 3. Without keys they stay locked."):format(keys) .. "|r")
        else
            L(C_GREEN .. ("Coffer Keys: %d -- enough for the 3 end-of-run chests."):format(keys) .. "|r")
        end
    end
    if stage then
        L(C_WHITE .. "Now: " .. C_CYAN .. stage .. "|r")
        for _, c in ipairs(crit or {}) do L("   " .. c) end
        local tip = inst.rooms and inst.rooms[stage]
        if tip then L(C_GOLD .. "Tip: |r" .. C_WHITE .. tip .. "|r") end
    end
    local open = n >= LAB_ROOMS and (not tier or tier >= 8)
    if open then
        L(C_GREEN .. "Boss door OPEN -- north chamber: Den'zara, then Kindo'jan.|r")
    elseif tier and tier < 8 then
        -- tiers above 3 open only at max level (seen live at 88, 2026-10-26)
        local maxLvl = (GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion()) or 90
        if (UnitLevel("player") or 0) < maxLvl then
            L(C_DIM .. ("Boss door stays shut below Tier 8, and tiers above 3 open at level %d -- Kindo'jan waits until then.|r"):format(maxLvl))
        else
            L(C_DIM .. "Boss door stays shut below Tier 8 -- finish here and run Tier 8+ for Kindo'jan.|r")
        end
    else
        L(C_DIM .. ("Boss door: clear %d more room%s on Tier 8+."):format(LAB_ROOMS - n, (LAB_ROOMS - n) == 1 and "" or "s") .. "|r")
    end
    L("")
    return open
end

local function ShowInstance(inst, instType)
    -- Hide tooltip when showing full panel
    if tooltipFrame and tooltipFrame:IsShown() then tooltipFrame:Hide() end

    local f = CreateCheatFrame()
    f.currentInst, f.currentInstType = inst, instType
    local playerRole = GetPlayerRole()

    local typeTag = ""
    if instType == "dungeon" then
        typeTag = C_ORANGE .. DungeonTag() .. " |r"
    elseif instType == "delve" then
        typeTag = C_PURPLE .. "[Delve] " .. "|r"
    end

    SetBossPortrait(f, nil)
    f.title:SetText(typeTag .. C_CYAN .. inst.name .. "|r")
    f.currentBoss = nil

    local lines = {}
    local function L(s) lines[#lines + 1] = s end

    local labLocked = false
    if inst.name == LAB_NAME then
        labLocked = not LabProgressLines(inst, L)
    end

    -- Instance-level trash notes
    if inst.trashNotes then
        L(C_RED .. "== KEY TRASH ==|r")
        L(C_WHITE .. inst.trashNotes .. "|r")
        L("")
    end

    local bossList = inst.bosses or inst.encounters
    if bossList then
        if instType == "raid" then PurgeExpiredKills() end
        local killedBosses = {}
        for _, boss in ipairs(bossList) do
            if instType == "raid" and IsBossKilled(boss) then
                killedBosses[#killedBosses + 1] = boss
            else
                local bc = labLocked and C_DIM or C_CYAN
                L(bc .. "==============================|r")
                L(bc .. "Boss " .. (boss.order or "") .. ": " .. boss.name .. (labLocked and "  (locked)" or "") .. "|r")
                L(bc .. "==============================|r")
                L("")
                L(BuildCheatText(boss, playerRole))
                L("")
                L("")
            end
        end
        if #killedBosses > 0 then
            L(C_DIM .. "--- Already killed this week ---|r")
            for _, boss in ipairs(killedBosses) do
                L(C_DIM .. "  ✓ " .. (boss.order or "") .. ". " .. boss.name .. "|r")
            end
            L("")
        end
    end

    f.content:SetText(table.concat(lines, "\n"))
    local textHeight = f.content:GetStringHeight() or 400
    f.child:SetHeight(textHeight + 20)
    f.scroll:SetVerticalScroll(0)
    f:Show()
end

----------------------------------------------------------------------
-- Show boss/dungeon/delve list
----------------------------------------------------------------------
local function ShowBossList()
    local f = CreateCheatFrame()
    SetBossPortrait(f, nil)
    f.title:SetText(C_CYAN .. "VoidMap — Cheat sheets|r")
    f.currentBoss = nil
    f.currentInst = nil

    local lines = {}
    local function L(s) lines[#lines + 1] = s end

    L(C_GOLD .. "Use /cs <name> to view details|r")
    L("")

    -- Raids
    if D.raids and #D.raids > 0 then
        PurgeExpiredKills()
        L(C_RED .. "== RAIDS ==|r")
        for _, raid in ipairs(D.raids) do
            local killedCount, totalCount = 0, #raid.bosses
            for _, b in ipairs(raid.bosses) do
                if IsBossKilled(b) then killedCount = killedCount + 1 end
            end
            local lockTag = ""
            if killedCount > 0 then
                lockTag = "  " .. C_DIM .. "(" .. killedCount .. "/" .. totalCount .. " this week)|r"
            end
            L(C_CYAN .. "  " .. raid.name .. "|r" .. lockTag)
            for _, boss in ipairs(raid.bosses) do
                if IsBossKilled(boss) then
                    L("    " .. C_DIM .. "✓ " .. boss.order .. ". " .. boss.name .. "  (killed this week)|r")
                else
                    L("    " .. C_ORANGE .. boss.order .. ". " .. boss.name .. "|r")
                    L("      " .. C_DIM .. boss.tldr .. "|r")
                end
            end
            L("")
        end
    end

    -- Dungeons
    if D.dungeons and #D.dungeons > 0 then
        L(C_ORANGE .. (IS_FOREVER and "== DUNGEONS ==|r" or "== MYTHIC+ DUNGEONS ==|r"))
        for _, dng in ipairs(D.dungeons) do
            L(C_CYAN .. "  " .. dng.name .. "|r")
            local bossList = dng.bosses or dng.encounters
            if bossList then
                for _, boss in ipairs(bossList) do
                    L("    " .. C_ORANGE .. boss.order .. ". " .. boss.name .. "|r")
                    L("      " .. C_DIM .. boss.tldr .. "|r")
                end
            end
            L("")
        end
    end

    -- Delves
    if D.delves and #D.delves > 0 then
        L(C_PURPLE .. "== DELVES ==|r")
        for _, delve in ipairs(D.delves) do
            L(C_CYAN .. "  " .. delve.name .. "|r")
            local bossList = delve.bosses or delve.encounters
            if bossList then
                for _, boss in ipairs(bossList) do
                    L("    " .. C_PURPLE .. boss.order .. ". " .. boss.name .. "|r")
                    L("      " .. C_DIM .. boss.tldr .. "|r")
                end
            end
            L("")
        end
    end

    L("")
    L(C_DIM .. "Usage: /cs <boss> — show specific boss|r")
    L(C_DIM .. "Usage: /cs <dungeon> — show dungeon guide|r")
    L(C_DIM .. "Usage: /cs share — post current boss to chat|r")
    L(C_DIM .. "Usage: /cs popup on|off — toggle auto-popup|r")
    L(C_DIM .. "Auto-shows when targeting a boss.|r")

    f.content:SetText(table.concat(lines, "\n"))
    local textHeight = f.content:GetStringHeight() or 400
    f.child:SetHeight(textHeight + 20)
    f.scroll:SetVerticalScroll(0)
    f:Show()
end

----------------------------------------------------------------------
-- Auto-popup on target / encounter start
----------------------------------------------------------------------
local inEncounter = false
local autoPopupEnabled = true
local tooltipHideTimer = nil
local syncTimer = nil
local currentEncounterDifficulty = nil
local currentEncounterInstanceID = nil

local function OnTargetChanged(unit)
    if not autoPopupEnabled then return end

    -- Don't auto-popup during active encounters (DBM/BigWigs handle combat)
    if inEncounter then return end

    -- 12.0.5: In raid/M+/arena/PvP, enemy unit data is tainted at the deepest
    -- level — UnitName, UnitGUID return paths, even GetInstanceInfo() for the
    -- name field can carry secret strings into our table lookups and explode
    -- somewhere downstream. We skip target-based detection ENTIRELY in those
    -- contexts and rely on ENCOUNTER_START (clean encounterID arg) to show
    -- the cheat sheet when the pull actually happens. Open world / friendly
    -- target hover still works.
    local inInstance, instType = IsInInstance()
    if instType == "raid" or instType == "party"
       or instType == "arena" or instType == "pvp" then
        return
    end
    -- Sheets are for dungeons, M+, raids (and delves): never pop one out in the open
    -- world. Name matching kept firing on quest givers who share a boss's name, even
    -- after the exact-match fix in 2.4.8 (2026-10-25). Instanced content still opens
    -- sheets on entry and on ENCOUNTER_START; delves (scenario) via the NPC ID below.
    if not inInstance then return end
    -- WoW Forever: no open-world bosses in our data, and fuzzy name matching against
    -- ~120 classic dungeon bosses kept popping sheets while questing (stress test,
    -- 2026-10-21). Forever sheets open on dungeon entry instead (see PLAYER_ENTERING_WORLD).
    if IS_FOREVER then return end

    unit = unit or "target"
    if not UnitExists(unit) then
        -- Target cleared — hide tooltip after short delay
        if tooltipFrame and tooltipFrame:IsShown() then
            if tooltipHideTimer then tooltipHideTimer:Cancel(); tooltipHideTimer = nil end
            tooltipHideTimer = C_Timer.NewTimer(2, function()
                tooltipHideTimer = nil
                if tooltipFrame and not UnitExists("target") then
                    tooltipFrame:Hide()
                end
            end)
        end
        return
    end

    -- Only show for NPCs (not players)
    if UnitIsPlayer(unit) then return end

    -- WoW 12.0: ALL enemy unit data is tainted (name, GUID, tooltip text).
    -- Can't read, compare, or use any string from enemy units.
    -- Solution: detect boss by INSTANCE/ZONE (clean) + unit classification.
    -- When player is in a known instance and targets an elite/boss, show that instance's boss data.
    local boss = nil

    -- Method 1: Try UnitName (works for friendly/neutral NPCs, outdoor bosses).
    -- 12.0.5: UnitName returns a "secret string" in raids/M+/arenas. We skip
    -- this method entirely in those contexts — even reading the value into a
    -- local can taint downstream code paths, and string ops trigger errors
    -- caught by pcall but loud as "Target error:" prints. Method 2 (GUID)
    -- works fine on tainted units, so loss of Method 1 is harmless in
    -- instances. Open world / friendly targets still go through here.
    -- "scenario" = delves + the Labyrinth of Kindo'jan: enemy names/GUIDs are secret
    -- there too (12.1.5 -- spammed "Target error" on every target swap in the Labyrinth).
    local isSecret = (VoidLib and VoidLib.Secrets and VoidLib.Secrets.IsSecret)
        or (issecretvalue and function(v) return issecretvalue(v) end)
        or function() return false end
    local _, instType = IsInInstance()
    local stringsTainted = (instType == "raid" or instType == "party"
        or instType == "arena" or instType == "pvp" or instType == "scenario")
    if not stringsTainted then
        local rawName = UnitName(unit)
        if rawName and not isSecret(rawName) then
            local scrubbed = VoidLib and VoidLib.Secrets
                and VoidLib.Secrets.SafeKey(rawName) or rawName
            local ok, result = pcall(FindBossForUnit, scrubbed)
            if ok and result then
                boss = result
            end
        end
    end

    -- Method 2: NPC ID from GUID (works if GUID isn't tainted)
    if not boss then
        local guidOk, guid = pcall(UnitGUID, unit)
        -- a SECRET guid can't be split/compared -- strsplit on it was the uncaught error
        if guidOk and guid and not isSecret(guid) then
            -- Only Creature/Vehicle/Pet GUIDs have an NPC ID in slot 6.
            -- Player GUIDs put a realm-relative ID there which can collide.
            local guidType = strsplit("-", guid)
            if guidType == "Creature" or guidType == "Vehicle" or guidType == "Pet" then
                local npcID = tonumber((select(6, strsplit("-", guid))))
                if npcID and D.byNpcID then
                    boss = D.byNpcID[npcID]
                end
            end
        end
    end

    -- Method 3: Proximity-based detection
    -- Check hardcoded D.bossPositions + user-saved VoidMapSheetsDB.bossPositions
    if not boss then
        local mapID = C_Map.GetBestMapForUnit("player")
        if mapID then
            local pos = C_Map.GetPlayerMapPosition(mapID, "player")
            if pos then
                local px, py = pos:GetXY()
                local closest, closestDist = nil, 0.05  -- ~5% map distance threshold

                -- Check hardcoded positions
                if D.bossPositions then
                    for bossName, bpos in pairs(D.bossPositions) do
                        if bpos.mapID == mapID then
                            local dx = px - bpos.x
                            local dy = py - bpos.y
                            local dist = math.sqrt(dx * dx + dy * dy)
                            if dist < closestDist then
                                closestDist = dist
                                closest = D.byExactName[bossName]
                            end
                        end
                    end
                end

                -- Check user-saved positions (from /cs mark)
                if VoidMapSheetsDB.bossPositions then
                    for bossName, bpos in pairs(VoidMapSheetsDB.bossPositions) do
                        if bpos.mapID == mapID then
                            local dx = px - bpos.x
                            local dy = py - bpos.y
                            local dist = math.sqrt(dx * dx + dy * dy)
                            if dist < closestDist then
                                closestDist = dist
                                closest = D.byExactName[bossName]
                            end
                        end
                    end
                end

                if closest then boss = closest end
            end
        end
    end

    -- Method 4: Zone-based detection
    if not boss then
        local instanceName = GetInstanceInfo()
        if instanceName and D.byInstanceBoss then
            local instBosses = D.byInstanceBoss[instanceName]
            if instBosses and #instBosses == 1 then
                -- Single boss (delve) — show that boss tooltip
                boss = instBosses[1]
            elseif instBosses and #instBosses > 1 then
                -- Multi-boss instance — show full instance panel
                local inst, instType = FindInstance(instanceName)
                if inst then
                    ShowInstance(inst, instType)
                end
                return
            end
        end
    end

    if not boss then return end

    -- Cancel any pending hide
    if tooltipHideTimer then tooltipHideTimer:Cancel() end

    -- Show compact tooltip
    local ok2, err2 = pcall(ShowTooltip, boss)
    if not ok2 then
        pcall(function()
            local errStr = VoidLib and VoidLib.Secrets
                and VoidLib.Secrets.SafeKey(err2) or "(secret-string error)"
            print(C_RED .. "[VoidMap] ShowTooltip error: " .. errStr .. "|r")
        end)
    end
end

local function OnEncounterStart(encounterID, encounterName, difficultyID, groupSize, instanceID)
    inEncounter = true
    currentEncounterDifficulty = difficultyID
    currentEncounterInstanceID = instanceID

    -- Hide both tooltip and full panel
    if tooltipFrame then tooltipFrame:Hide() end
    if frame then frame:Hide() end

    if not autoPopupEnabled then return end

    local boss = nil

    -- Try encounterID lookup first (always clean)
    if encounterID and D.byEncounterID then
        boss = D.byEncounterID[encounterID]
    end

    -- Try encounterName (may be tainted in 12.0)
    if not boss and encounterName then
        local ok, result = pcall(FindBoss, encounterName)
        if ok and result then
            boss = result
        end
    end

    if boss then
        ShowTooltip(boss)
    end
end

local function OnEncounterEnd(encounterID, encounterName, difficultyID, groupSize, success)
    inEncounter = false

    -- success is documented as a number (0/1); accept both for safety.
    local killed = success == 1 or success == true
    local b = encounterID and D.byEncounterID and D.byEncounterID[encounterID]
    -- weekly kills are for raids: a dungeon boss (WoW Forever entries now carry encounter ids,
    -- 2026-11-14) resets every run and must not show as "killed this week"
    if killed and b and b.contentType ~= "dungeon" then
        MarkBossKilled(encounterID)
    end

    -- Hide tooltip after encounter ends
    if tooltipFrame and tooltipFrame:IsShown() then
        C_Timer.After(3, function()
            if not inEncounter and tooltipFrame then
                tooltipFrame:Hide()
            end
        end)
    end
end

----------------------------------------------------------------------
-- Event handler
----------------------------------------------------------------------
local ef = CreateFrame("Frame")
ef:RegisterEvent("ADDON_LOADED")
ef:RegisterEvent("PLAYER_ENTERING_WORLD")
ef:RegisterEvent("PLAYER_TARGET_CHANGED")
ef:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
ef:RegisterEvent("ENCOUNTER_START")
ef:RegisterEvent("ENCOUNTER_END")
ef:RegisterEvent("UPDATE_INSTANCE_INFO")
ef:RegisterEvent("BOSS_KILL")
ef:RegisterEvent("SCENARIO_UPDATE")
ef:RegisterEvent("SCENARIO_CRITERIA_UPDATE")
ef:RegisterEvent("SCENARIO_COMPLETED")
ef:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4, arg5)
    if event == "ADDON_LOADED" and arg1 == "VoidMap" then   -- (inside VoidMap since 12-31)
        VoidMapSheetsDB = VoidMapSheetsDB or {}
        CharDB().killed = CharDB().killed or {}
        PurgeExpiredKills()
        if VoidMapSheetsDB.autoPopup == false then
            autoPopupEnabled = false
        end
        local count = 0
        if D.raids then for _, r in ipairs(D.raids) do count = count + #r.bosses end end
        if D.dungeons then for _, d in ipairs(D.dungeons) do count = count + #(d.bosses or d.encounters or {}) end end
        if D.delves then for _, d in ipairs(D.delves) do count = count + #(d.bosses or d.encounters or {}) end end
        local nameCount = 0
        if D.byName then for _ in pairs(D.byName) do nameCount = nameCount + 1 end end
        return
    end

    if event == "PLAYER_TARGET_CHANGED" then
        local ok, err = pcall(OnTargetChanged, "target")
        if not ok then
            -- 12.0.5: err itself can be a secret string. Wrap the print so
            -- a tainted err doesn't re-explode and spam every target swap.
            local printOk = pcall(function()
                local errStr = VoidLib and VoidLib.Secrets
                    and VoidLib.Secrets.SafeKey(err) or "(secret-string error)"
                print(C_RED .. "[VoidMap] Target error: " .. errStr .. "|r")
            end)
            if not printOk then
                -- Silent if even the safe-print failed
            end
        end
        return
    end

    if event == "UPDATE_MOUSEOVER_UNIT" then
        -- Hover-to-preview: cheap, fires often; OnTargetChanged short-circuits on no boss.
        if UnitExists("mouseover") and not UnitIsPlayer("mouseover") then
            local ok = pcall(OnTargetChanged, "mouseover")
            -- Silent on failure; mouseover is high-frequency, don't spam chat.
            if not ok then end
        end
        return
    end

    if event == "ENCOUNTER_START" then
        -- args: encounterID, encounterName, difficultyID, groupSize, instanceID
        local ok, err = pcall(OnEncounterStart, arg1, arg2, arg3, arg4, arg5)
        if not ok then
            print(C_RED .. "[VoidMap] Encounter error: " .. tostring(err) .. "|r")
        end
        return
    end

    if event == "ENCOUNTER_END" then
        -- args: encounterID, encounterName, difficultyID, groupSize, success
        OnEncounterEnd(arg1, arg2, arg3, arg4, arg5)
        return
    end

    if event == "BOSS_KILL" then
        -- Backup signal — de-dupe with ENCOUNTER_END. If we just saw the end,
        -- skip BOSS_KILL to avoid double-marking on Mythic split kills.
        if inEncounter then return end
        if arg1 and D.byEncounterID and D.byEncounterID[arg1]
           and not (CharDB().killed and CharDB().killed[arg1]) then
            MarkBossKilled(arg1)
        end
        return
    end

    -- Labyrinth room tracking (scenario stages). Re-render the panel in place if it's
    -- showing the Labyrinth, keeping the scroll position.
    if event == "SCENARIO_UPDATE" or event == "SCENARIO_CRITERIA_UPDATE" or event == "SCENARIO_COMPLETED" then
        pcall(LabTrack)
        if frame and frame:IsShown() and frame.currentInst and frame.currentInst.name == LAB_NAME then
            local sv = frame.scroll and frame.scroll:GetVerticalScroll() or 0
            pcall(ShowInstance, frame.currentInst, frame.currentInstType)
            if frame.scroll then frame.scroll:SetVerticalScroll(sv) end
        end
        return
    end

    if event == "PLAYER_ENTERING_WORLD" then
        -- the pop-up setting is per character and loads at PLAYER_LOGIN, after ADDON_LOADED read it (Astra 12-31)
        autoPopupEnabled = not (VoidMapSheetsDB and VoidMapSheetsDB.autoPopup == false)
        -- zoning INTO the Labyrinth (not a /reload) = a new run: reset the room count
        local isReload = arg2
        -- Reset when you come INTO the Labyrinth from outside. Tracked with a saved
        -- flag (set whenever we load in anywhere else) instead of trusting the
        -- zone-in event alone, which didn't reset between runs.
        CharDB().lab = CharDB().lab or { cleared = {}, count = 0 }
        if not InLabyrinth() then
            CharDB().lab.wasOutside = true
        elseif CharDB().lab.wasOutside or not isReload then
            CharDB().lab = { cleared = {}, count = 0 }
        end
        if InLabyrinth() then
            C_Timer.After(2, function() pcall(LabTrack) end)
        end
        -- WoW Forever: open the dungeon's sheet once when you zone in (not on /reload).
        if IS_FOREVER and not isReload and autoPopupEnabled then
            C_Timer.After(2, function()
                local _, it = IsInInstance()
                if it ~= "party" then return end
                local ok, inst, kind = pcall(FindInstance, (GetInstanceInfo()))
                if ok and inst then pcall(ShowInstance, inst, kind) end
            end)
        end
    end

    if event == "PLAYER_ENTERING_WORLD" or event == "UPDATE_INSTANCE_INFO" then
        -- Request only on zone-in: UPDATE_INSTANCE_INFO is RequestRaidInfo's reply,
        -- so re-requesting from it loops (and keeps resetting the sync timer).
        if event == "PLAYER_ENTERING_WORLD" and RequestRaidInfo then RequestRaidInfo() end
        -- Debounce: UPDATE_INSTANCE_INFO can fire repeatedly in quick succession.
        if syncTimer then syncTimer:Cancel() end
        syncTimer = C_Timer.NewTimer(2, function()
            syncTimer = nil
            local ok, err = pcall(SyncKillsFromLockouts)
            if not ok then
                print(C_RED .. "[VoidMap] Lockout sync error: " .. tostring(err) .. "|r")
            end
        end)
        return
    end
end)

----------------------------------------------------------------------
-- Share to chat
----------------------------------------------------------------------
local function ShareBossToChat(boss)
    local channel = GetShareChannel()
    if not channel then
        print(C_CYAN .. "VoidCheatSheet:|r Must be in a group to share.")
        return
    end

    SendChunked("[VoidMap] " .. boss.name, channel)
    SendChunked("TL;DR: " .. (boss.tldr or ""), channel)

    if boss.bloodlust then
        SendChunked("Bloodlust: " .. boss.bloodlust, channel)
    end

    -- Share all role tips
    for _, r in ipairs({"tank", "healer", "dps"}) do
        local tip = boss[r]
        if tip then
            SendChunked(ROLE_LABELS[r] .. ": " .. tip, channel)
        end
    end

    print(C_CYAN .. "VoidCheatSheet:|r Shared " .. boss.name .. " to " .. channel)
end

----------------------------------------------------------------------
-- Slash commands
----------------------------------------------------------------------
-- Public Toggle — used by Minimap.lua (and any external caller). Opens the
-- boss list when no panel is showing; closes both panels otherwise.
function VoidCheatSheet_Toggle()
    local anyShown = (frame and frame:IsShown()) or (tooltipFrame and tooltipFrame:IsShown())
    if anyShown then
        if frame then frame:Hide() end
        if tooltipFrame then tooltipFrame:Hide() end
    else
        ShowBossList()
    end
end

-- Void hub quick box switch (VoidHubBundle.lua; the user, 2026-11-08: "add on switch for
-- cheat sheet"): the sheet opening on its own at a boss / delve. Same as /cs popup on|off.
VoidHubToggles = VoidHubToggles or {}
table.insert(VoidHubToggles, {
    id = "VoidCheatSheet.popup", group = "Cheat sheet", label = "Auto-popup",
    tip = "The cheat sheet opens on its own when a boss fight starts or you enter a delve (/cs popup on|off).",
    get = function() return autoPopupEnabled end,
    set = function(on)
        autoPopupEnabled = on and true or false
        VoidMapSheetsDB = VoidMapSheetsDB or {}
        VoidMapSheetsDB.autoPopup = autoPopupEnabled
    end,
})

SLASH_VOIDCHEATSHEET1 = "/cs"
SLASH_VOIDCHEATSHEET2 = "/cheatsheet"
SlashCmdList["VOIDCHEATSHEET"] = function(msg)
    dbg("slash: %s", tostring(msg))
    msg = strtrim(msg):lower()

    if msg == "" then
        -- Inside a covered raid/dungeon/delve, open that instance's sheet instead of the
        -- full content list (the list starts at Voidspire, which is never what you want there).
        if IsInInstance() then
            local ok, inst, instType = pcall(function() return FindInstance((GetInstanceInfo())) end)
            if ok and inst then
                ShowInstance(inst, instType)
                return
            end
        end
        ShowBossList()
        return
    end

    if msg == "hide" or msg == "close" then
        if frame then frame:Hide() end
        if tooltipFrame then tooltipFrame:Hide() end
        return
    end

    if msg == "reset" then
        VoidMapSheetsDB.position = nil
        VoidMapSheetsDB.tooltipPos = nil
        VoidMapSheetsDB.size = nil
        if frame then
            frame:ClearAllPoints()
            frame:SetPoint("RIGHT", UIParent, "RIGHT", -20, 0)
            frame:SetSize(420, 500)
        end
        if tooltipFrame then
            tooltipFrame:ClearAllPoints()
            tooltipFrame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -20, -200)
        end
        print(C_CYAN .. "VoidCheatSheet|r position/size reset.")
        return
    end

    if msg == "popup on" then
        autoPopupEnabled = true
        VoidMapSheetsDB.autoPopup = true
        print(C_CYAN .. "VoidCheatSheet:|r Auto-popup " .. C_GREEN .. "enabled|r")
        return
    end

    if msg == "popup off" then
        autoPopupEnabled = false
        VoidMapSheetsDB.autoPopup = false
        print(C_CYAN .. "VoidCheatSheet:|r Auto-popup " .. C_RED .. "disabled|r")
        return
    end

    -- /cs scan — dump current target/zone/instance state for data-table verification.
    -- Use this in Voidspire (or any unverified zone) to capture mapID + NPC IDs
    -- so hardcoded entries in Data.lua / DungeonData.lua / DelveData.lua can be confirmed.
    if msg == "scan" then
        local mapID = C_Map.GetBestMapForUnit("player")
        local zoneName, instanceType, difficultyID, _, _, _, _, instanceID = GetInstanceInfo()
        print(C_CYAN .. "VoidCheatSheet scan:|r")
        print(("  Zone: %s  (mapID=%s, instanceType=%s, difficultyID=%s, instanceID=%s)"):format(
            tostring(zoneName), tostring(mapID), tostring(instanceType), tostring(difficultyID), tostring(instanceID)))
        local function sec(v) return issecretvalue and issecretvalue(v) end
        local function show(v) return sec(v) and "(secret)" or tostring(v) end
        if UnitExists("target") then
            local guid = UnitGUID("target")
            local guidType, npcID
            if not sec(guid) then guidType, _, _, _, _, npcID = strsplit("-", guid or "") end
            print(("  Target: %s  (npcID=%s, guidType=%s, classification=%s, level=%s)"):format(
                show(UnitName("target")), tostring(npcID or "(secret)"), tostring(guidType),
                tostring(UnitClassification("target")), tostring(UnitLevel("target"))))
        else
            print("  Target: none")
        end
        if UnitExists("mouseover") then
            local guid = UnitGUID("mouseover")
            local guidType, npcID
            if not sec(guid) then guidType, _, _, _, _, npcID = strsplit("-", guid or "") end
            print(("  Mouseover: %s  (npcID=%s, guidType=%s)"):format(
                show(UnitName("mouseover")), tostring(npcID or "(secret)"), tostring(guidType)))
        end
        if C_ChallengeMode and C_ChallengeMode.GetActiveKeystoneInfo then
            local level, affixes = C_ChallengeMode.GetActiveKeystoneInfo()
            if level and level > 0 then
                print(("  Active M+: level %d, %d affixes"):format(level, affixes and #affixes or 0))
            end
        end
        return
    end

    -- /cs mark <bossname> — record current position as a boss location
    if msg:find("^mark ") then
        local bossSearch = msg:sub(6)
        local boss = FindBoss(bossSearch)
        if not boss then
            print(C_CYAN .. "VoidCheatSheet:|r Boss not found: " .. bossSearch)
            return
        end
        local mapID = C_Map.GetBestMapForUnit("player")
        if not mapID then
            print(C_RED .. "VoidCheatSheet:|r Can't get map ID.")
            return
        end
        local pos = C_Map.GetPlayerMapPosition(mapID, "player")
        if not pos then
            print(C_RED .. "VoidCheatSheet:|r Can't get position (not on a map).")
            return
        end
        local x, y = pos:GetXY()
        local instanceName = GetInstanceInfo()

        VoidMapSheetsDB.bossPositions = VoidMapSheetsDB.bossPositions or {}
        VoidMapSheetsDB.bossPositions[boss.name] = {
            mapID = mapID,
            x = x,
            y = y,
            instance = instanceName,
        }
        print(C_GREEN .. "VoidCheatSheet:|r Marked " .. C_CYAN .. boss.name .. "|r at " .. format("%.1f, %.1f", x * 100, y * 100) .. " (map " .. mapID .. ", " .. (instanceName or "?") .. ")")
        return
    end

    -- /cs marks — list all saved boss positions
    if msg == "marks" then
        VoidMapSheetsDB.bossPositions = VoidMapSheetsDB.bossPositions or {}
        local count = 0
        for name, pos in pairs(VoidMapSheetsDB.bossPositions) do
            print(C_CYAN .. name .. "|r — " .. format("%.1f, %.1f", pos.x * 100, pos.y * 100) .. " (map " .. pos.mapID .. ")")
            count = count + 1
        end
        if count == 0 then
            print(C_DIM .. "No boss positions marked. Use /cs mark <bossname> while near a boss.|r")
        end
        return
    end

    -- /cs scan — detect nearest boss by proximity and show tooltip
    if msg == "scan" then
        local mapID = C_Map.GetBestMapForUnit("player")
        if not mapID then
            print(C_CYAN .. "VoidCheatSheet:|r Can't get map position.")
            return
        end
        local pos = C_Map.GetPlayerMapPosition(mapID, "player")
        if not pos then
            print(C_CYAN .. "VoidCheatSheet:|r Can't get position on this map.")
            return
        end
        local px, py = pos:GetXY()
        local closest, closestDist, closestName = nil, 999, nil

        -- Check hardcoded + user-saved positions
        local allPositions = {}
        if D.bossPositions then
            for k, v in pairs(D.bossPositions) do allPositions[k] = v end
        end
        if VoidMapSheetsDB.bossPositions then
            for k, v in pairs(VoidMapSheetsDB.bossPositions) do allPositions[k] = v end
        end

        for bossName, bpos in pairs(allPositions) do
            if bpos.mapID == mapID then
                local dx = px - bpos.x
                local dy = py - bpos.y
                local dist = math.sqrt(dx * dx + dy * dy)
                if dist < closestDist then
                    closestDist = dist
                    closest = D.byExactName[bossName]
                    closestName = bossName
                end
            end
        end

        if closest and closestDist < 0.15 then
            print(C_CYAN .. "VoidCheatSheet:|r Nearest boss: " .. C_GREEN .. closestName .. "|r (" .. format("%.0f%%", closestDist * 100) .. " away)")
            ShowTooltip(closest)
        else
            -- No proximity match — show instance guide instead
            local instanceName = GetInstanceInfo()
            if instanceName then
                local inst, instType = FindInstance(instanceName)
                if inst then
                    print(C_CYAN .. "VoidCheatSheet:|r No boss nearby (map " .. mapID .. "). Showing instance guide.")
                    ShowInstance(inst, instType)
                    return
                end
            end
            print(C_CYAN .. "VoidCheatSheet:|r No boss positions for this map (ID: " .. mapID .. "). Use /cs mark <boss> to save positions.")
        end
        return
    end

    -- /cs killed — list bosses marked killed this week
    if msg == "killed" or msg == "locks" or msg == "lockouts" then
        PurgeExpiredKills()
        CharDB().killed = CharDB().killed or {}
        local count = 0
        local now = time()
        for eid, expiry in pairs(CharDB().killed) do
            local boss = D.byEncounterID and D.byEncounterID[eid]
            local name = (boss and boss.name) or ("encounterID " .. tostring(eid))
            local hoursLeft = math.max(0, math.floor((expiry - now) / 3600))
            print(C_DIM .. "  ✓ |r" .. C_CYAN .. name .. "|r " .. C_DIM .. "(resets in " .. hoursLeft .. "h)|r")
            count = count + 1
        end
        if count == 0 then
            print(C_CYAN .. "VoidCheatSheet:|r No bosses marked killed this week.")
        else
            print(C_CYAN .. "VoidCheatSheet:|r " .. count .. " boss(es) killed this week. " .. C_DIM .. "/cs unkill to clear.|r")
        end
        return
    end

    -- /cs unkill — clear all killed markers
    if msg == "unkill" or msg == "clearkilled" then
        CharDB().killed = {}
        print(C_CYAN .. "VoidCheatSheet:|r Cleared all killed-boss markers.")
        return
    end

    -- /cs sync — re-sync killed list from server lockout data
    if msg == "sync" then
        if RequestRaidInfo then RequestRaidInfo() end
        C_Timer.After(1, function()
            local ok, err = pcall(SyncKillsFromLockouts)
            if ok then
                print(C_CYAN .. "VoidCheatSheet:|r Synced killed bosses from lockouts.")
            else
                print(C_RED .. "VoidCheatSheet sync error: " .. tostring(err) .. "|r")
            end
        end)
        return
    end

    if msg == "share" then
        -- Prefer whichever view is visible (a tooltip hides the panel but leaves
        -- its stale currentBoss behind), then fall back to the last one shown.
        local boss = (frame and frame:IsShown() and frame.currentBoss)
            or (tooltipFrame and tooltipFrame:IsShown() and tooltipFrame.currentBoss)
            or (frame and frame.currentBoss)
        if not boss and tooltipFrame then boss = tooltipFrame.currentBoss end
        if boss then
            ShareBossToChat(boss)
        else
            print(C_CYAN .. "VoidCheatSheet:|r Share sends one boss. Open a boss first (e.g. /cs ulatek), then /cs share.")
        end
        return
    end

    -- Check for instance name first (raids, dungeons, delves)
    local inst, instType = FindInstance(msg)
    if inst then
        ShowInstance(inst, instType)
        return
    end

    -- Then check for boss name
    local boss = FindBoss(msg)
    if boss then
        ShowBoss(boss)
    else
        print(C_CYAN .. "VoidCheatSheet:|r Not found: " .. msg)
        print(C_DIM .. "Raids: /cs venomous, /cs voidspire, /cs dreamrift, /cs queldanas|r")
        if D.dungeons and #D.dungeons > 0 then
            local names = {}
            for _, d in ipairs(D.dungeons) do names[#names + 1] = NormKey(d.name) end
            print(C_DIM .. "Dungeons: /cs " .. table.concat(names, ", /cs ") .. "|r")
        end
        if D.delves and #D.delves > 0 then
            print(C_DIM .. "Delves: /cs delves|r")
        end
    end
end
