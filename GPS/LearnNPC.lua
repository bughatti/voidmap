----------------------------------------------------------------------
-- LearnNPC.lua — NPCs you talk to, learned for the GPS search (2026-12-31; the user: "build out the void map grouping
-- to be similar to the forever stuff, but for retail"). WoW Forever ships its NPC list (Places.lua); retail has none
-- and the game tells addons no NPC locations (memory reference-retail-quest-map-apis). So whenever you open an NPC's
-- window (a vendor, a trainer, an innkeeper, a banker, a flight master, a quest giver's talk), VoidMap notes who they
-- are, their title ("Innkeeper", "Cooking Trainer") and where you stood:
--   VoidMapGPSDB.npcs[npcID] = { name, title, map, x, y (0-1), fac, t }
-- Search.lua lists them like the shipped NPCs: "innkeeper", "cooking trainer" or the name finds them, nearest first.
-- Our own data, never sent anywhere. Cost: one read when a window opens, nothing in between.
----------------------------------------------------------------------
local _, mapNS = ...
if not mapNS.gpsOn then return end   -- VoidMap Parts.lua: the GPS part is off, or the old full VoidGPS still runs it
local ns = mapNS.GPS
local G = VoidGPS

local function safe(fn, ...) if not fn then return nil end local ok, a, b = pcall(fn, ...) if ok then return a, b end end
local function secret(v) return issecretvalue and issecretvalue(v) end

-- the NPC's title: the tooltip's second line when it isn't the level line ("Level 30 Humanoid") or the faction / PvP
local function titleOf()
    local d = C_TooltipInfo and safe(C_TooltipInfo.GetUnit, "npc")
    local l2 = d and d.lines and d.lines[2]
    local t = l2 and l2.leftText
    if type(t) ~= "string" or secret(t) or t == "" then return nil end
    if t:find("^Level ") or t:find("^%?%?") or t == "PvP" or t:find(" Player$") then return nil end
    return t
end

local last = 0
local function learn()
    if not VoidMapGPSDB then return end
    local guid = UnitGUID("npc")
    if not guid or secret(guid) then return end
    local npcID = tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    local name = UnitName("npc")
    if not npcID or not name or secret(name) then return end
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return end
    local x, y = pos:GetXY()
    if secret(x) or not x or x <= 0 then return end
    VoidMapGPSDB.npcs = VoidMapGPSDB.npcs or {}
    -- fac = every faction that has used this NPC ("A", "H" or "AH"; Astra 12-31: an alt of the other side used to
    -- overwrite it and hide a neutral NPC from the first character)
    local old = VoidMapGPSDB.npcs[npcID]
    local fac = type(old) == "table" and type(old.fac) == "string" and old.fac or ""
    local mine = G and G.FactionLetter and G:FactionLetter() or ""
    if mine ~= "" and not fac:find(mine, 1, true) then fac = fac .. mine end
    VoidMapGPSDB.npcs[npcID] = { name = name, title = titleOf(), map = map, x = math.floor(x * 10000) / 10000,
        y = math.floor(y * 10000) / 10000, fac = fac ~= "" and fac or nil, t = time() }
    if ns.SearchDirty then ns.SearchDirty() end   -- the search index picks them up on its next build
end

local f = CreateFrame("Frame")
-- every NPC window on the modern client opens through the interaction manager (vendor, trainer, gossip, banker, taxi...)
local ok = pcall(f.RegisterEvent, f, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
if not ok then pcall(f.RegisterEvent, f, "GOSSIP_SHOW"); pcall(f.RegisterEvent, f, "MERCHANT_SHOW") end
f:SetScript("OnEvent", function()
    local now = GetTime()
    if now - last < 0.5 then return end   -- (one window can fire twice)
    last = now
    local okL, err = pcall(learn)
    if not okL then geterrorhandler()(err) end
end)
