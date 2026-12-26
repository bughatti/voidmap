if (select(2, ...) or {}).dungeonOff then return end   -- VoidMap Dungeon/Gate.lua: retail, or the old VoidDungeon addon is still running
----------------------------------------------------------------------
-- ResetCheck: did the instance reset or not, said plainly every time.
--
-- The user, 2026-12-25: "everybody was waiting on me and I kept clicking reset the instance, but nothing popped up in
-- chat ... finally after like 4 or 5 times we went back in and it was reset." The game answers a reset with one
-- system line (reset / players inside / players offline / someone zoning) or, sometimes, with nothing at all. So:
--   * every click on Reset all instances (the game's own menu calls the global ResetInstances) gets an answer in the
--     middle of the screen + chat: the server's line, or after 5 s "Not confirmed: the server didn't answer";
--   * a confirmed reset is told to the group (one addon message), so everyone with VoidMap sees "X reset Zul'Farrak"
--     instead of waiting on the leader.
-- Nothing is guessed: only what the server said, or that it said nothing.
----------------------------------------------------------------------
local _, ns = ...
local R = {}
ns.ResetCheck = R

R.PREFIX = "VMRESET"
R.WAIT = 5   -- seconds to wait for the server's answer

local function secret(v) return issecretvalue and issecretvalue(v) or false end

-- "%s has been reset." -> "^(.+) has been reset%.$"
local function pattern(fmt)
    if type(fmt) ~= "string" or not fmt:find("%s", 1, true) then return nil end
    local p = fmt:gsub("([%%%^%$%(%)%.%[%]%*%+%-%?])", "%%%1"):gsub("%%%%s", "(.+)", 1)
    return "^" .. p .. "$"
end
-- the game's lines (global strings), each with its English text as the fallback
local KINDS = {
    { key = "INSTANCE_RESET_SUCCESS",        en = "%s has been reset.",                                                                ok = true },
    { key = "INSTANCE_RESET_FAILED",         en = "Cannot reset %s.  There are players still inside the instance." },
    { key = "INSTANCE_RESET_FAILED_OFFLINE", en = "Cannot reset %s.  There are players offline in your party." },
    { key = "INSTANCE_RESET_FAILED_ZONING",  en = "Cannot reset %s.  There are players in your party attempting to zone into an instance." },
}
-- msg -> ok (true/false), dungeon name, or nil when it isn't a reset line
function R.Classify(msg)
    if type(msg) ~= "string" or secret(msg) then return nil end
    local plain = msg:gsub("%s+", " ")
    for _, k in ipairs(KINDS) do
        -- (both, one by one: a missing global would end an ipairs over { nil, en } before the English text)
        for i = 1, 2 do
            local fmt = i == 1 and _G[k.key] or k.en
            local p = type(fmt) == "string" and pattern((fmt:gsub("%s+", " "))) or nil
            local name = p and plain:match(p)
            if name then return k.ok == true, name end
        end
    end
    return nil
end

local function say(text, r, g, b)
    if RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, text, { r = r, g = g, b = b })
    end
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(("|cff88ccffVoidMap:|r %s"):format(text), r, g, b)
    end
end
R.say = say

local pending   -- { at, answered, leader }: a reset click waiting for the server
local timer

function R:Clicked()
    local leader = not (IsInGroup and IsInGroup()) or (UnitIsGroupLeader and UnitIsGroupLeader("player"))
    pending = { at = GetTime(), answered = false, leader = leader }
    if timer and timer.Cancel then timer:Cancel() end
    local mine = pending
    timer = C_Timer.NewTimer(R.WAIT, function()
        if pending ~= mine or mine.answered then return end
        pending = nil
        if not mine.leader then
            say("Not confirmed: the server didn't answer. Only the group leader can reset instances.", 1, 0.6, 0.2)
        else
            say("Not confirmed: the server didn't answer the reset. Nothing says it was reset.", 1, 0.6, 0.2)
        end
    end)
end

-- a system line: a reset answer (ours, or one we see anyway)
function R:System(msg)
    local ok, name = R.Classify(msg)
    if ok == nil then return false end
    local mine = pending and GetTime() - pending.at <= R.WAIT + 2
    if pending then pending.answered = true end
    if ok then
        say(("RESET: %s"):format(name), 0.3, 1, 0.3)
        if mine and IsInGroup and IsInGroup() then
            local ch = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
            pcall(C_ChatInfo.SendAddonMessage, R.PREFIX, "R|" .. name:sub(1, 200), ch)
        end
    else
        say(("NOT RESET: %s"):format(msg), 1, 0.3, 0.3)
    end
    return true
end

-- a groupmate's VoidMap told us its reset went through
function R:Told(msg, sender, channel)
    if channel ~= "PARTY" and channel ~= "RAID" then return end
    if type(msg) ~= "string" or secret(msg) or type(sender) ~= "string" or secret(sender) then return end
    local name = msg:match("^R|(.+)$")
    if not name then return end
    local who = Ambiguate and Ambiguate(sender, "none") or sender
    local me = UnitName and UnitName("player")
    if who == me or (me and who:match("^(%S+)") == me) then return end
    say(("RESET by %s: %s"):format(who:match("^(%S+)") or who, name), 0.3, 1, 0.3)
end

if hooksecurefunc and type(ResetInstances) == "function" then
    hooksecurefunc("ResetInstances", function() R:Clicked() end)
end
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(R.PREFIX) end
local f = CreateFrame("Frame")
f:RegisterEvent("CHAT_MSG_SYSTEM")
f:RegisterEvent("CHAT_MSG_ADDON")
f:SetScript("OnEvent", function(_, e, a1, a2, a3, a4)
    if e == "CHAT_MSG_SYSTEM" then
        R:System(a1)
    elseif a1 == R.PREFIX then
        R:Told(a2, a4, a3)
    end
end)
