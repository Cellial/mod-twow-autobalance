-- ============================================================================
-- Turtle_AutoBalance: Client AddOn for Turtle WoW (1.18.1 / Vanilla 1.12.1)
-- Strict Lua 5.0 Runtime Compliance:
--   NO '#', NO '%', NO ':match(', NO 'string.match', NO 'string.gmatch',
--   NO '0x' hex literals, NO Lua 5.1+ '...' varargs.
--   Uses table.getn, math.mod, string.find, string.gfind, this, arg1..arg4.
--   Sends requests through .ab commands and receives replies on TW_AB.
-- ============================================================================

local ADDON_PREFIX = "TW_AB"
local MAX_TIER_BUTTONS = 10
local MAX_CATALOG_PRESETS = 64
local MYTHIC_PRESET_ID = 11
local MYTHIC_RANK_STEP = 1.07
local MAX_MYTHIC_RANK = 10

local _table_insert = table.insert
local _table_remove = table.remove
local function SafeInsert(t, a, b)
    if b ~= nil then
        _table_insert(t, a, b)
    else
        _table_insert(t, table.getn(t) + 1, a)
    end
end

-- Level mode definitions (index -1..3)
local LEVEL_MODE_LABELS = {
    [-1] = "Preset",
    [0] = "Inherit",
    [1] = "Offset",
    [2] = "Fixed",
    [3] = "Player+"
}

local LEVEL_MODE_TIPS = {
    [-1] = "Preset: Follow the active difficulty preset's built-in creature level rule.",
    [0] = "Inherit: Keep the instance's original creature levels (or server DynamicLevel scaling).",
    [1] = "Offset: Shift each creature's base level by Value (for example +2 or -2).",
    [2] = "Fixed: Pin creature level directly to Value (1 up to server MaxCreatureLevel).",
    [3] = "Player+: Set creature level relative to the highest player level (Player Level + Value)."
}

local DEFAULT_LEVEL_WIRE_TOKENS = {
    [-1] = "preset",
    [0] = "inherit",
    [1] = "offset",
    [2] = "fixed",
    [3] = "player"
}

-- Canonical fallback presets (0..3, Default = 1 Adventurer) matching C++ AutoBalancePresets.cpp
local FALLBACK_PRESETS = {
    {
        id = 0, key = "traveler", name = "Traveler", colorHex6 = "66CCFF",
        mobHp = 0.70, mobDmg = 0.70, bossHp = 0.75, bossDmg = 0.75,
        mobLvlMode = 1, mobLvlVal = -2, bossLvlMode = 1, bossLvlVal = -1,
        dropRate = 1.00, extraRolls = 0, xp = 1.00, gold = 1.00, rep = 1.00
    },
    {
        id = 1, key = "adventurer", name = "Adventurer", colorHex6 = "4CFF00",
        mobHp = 1.00, mobDmg = 1.00, bossHp = 1.00, bossDmg = 1.00,
        mobLvlMode = 0, mobLvlVal = 0, bossLvlMode = 0, bossLvlVal = 0,
        dropRate = 1.00, extraRolls = 0, xp = 1.00, gold = 1.00, rep = 1.00
    },
    {
        id = 2, key = "veteran", name = "Veteran", colorHex6 = "3399FF",
        mobHp = 1.35, mobDmg = 1.20, bossHp = 1.50, bossDmg = 1.30,
        mobLvlMode = 1, mobLvlVal = 1, bossLvlMode = 1, bossLvlVal = 2,
        dropRate = 1.25, extraRolls = 0, xp = 1.20, gold = 1.20, rep = 1.20
    },
    {
        id = 3, key = "heroic", name = "Heroic", colorHex6 = "A335EE",
        mobHp = 1.85, mobDmg = 1.45, bossHp = 2.15, bossDmg = 1.65,
        mobLvlMode = 1, mobLvlVal = 2, bossLvlMode = 1, bossLvlVal = 3,
        dropRate = 1.55, extraRolls = 1, xp = 1.45, gold = 1.45, rep = 1.45
    }
}

-- Friendly aliases for slash commands
local PRESET_KEY_ALIASES = {
    easy = 0,
    story = 0,
    normal = 1,
    hard = 2,
    expert = 3
}

local AB = {
    ver = "",
    protoVer = 2,
    levelScalingMethod = nil,
    serverSynced = false,
    presetsSynced = false,
    presetsEnabled = true,
    allowInside = true,
    allowCustom = true,
    maxLevel = 65,
    defaultPresetId = 1,
    statsCap = false,
    scaleAtkSpd = true,
    scaleVisualSize = true,
    scaleRespawn = true,

    mythicSupported = false,
    mythicMaxRank = 0,
    mythicRank = 1,
    selectedRank = 1,
    lastSyncedRank = nil,
    presetsHaveExtendedStats = false,

    presets = {},
    incomingPresets = nil,
    selectedPresetIdx = 2,
    lastSyncedActiveId = nil,

    inInst = false,
    mapId = 0,
    instId = 0,
    mapName = "",
    activePresetId = 1,
    prefPresetId = 1,
    canChange = true,
    canTuneStats = false,
    combatLock = false,
    bossKilled = false,
    players = 0,
    maxPlayers = 5,
    adjPlayers = 0,

    mobLvlMode = -1,
    mobLvlVal = 0,
    bossLvlMode = -1,
    bossLvlVal = 0,
    dropOvr = -1,
    rollsOvr = -1,
    xpOvr = -1,
    goldOvr = -1,
    repOvr = -1,
    floorOvr = -1,
    ceilOvr = -1,
    lvlShift = 99,

    statsInstanceKey = "",
    mobStatOvr = { -1, -1, -1, -1, -1, -1, -1 },
    mobStatEff = { 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0 },
    bossStatOvr = { -1, -1, -1, -1, -1, -1, -1 },
    bossStatEff = { 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0 },
    respawnOvr = -1,
    respawnEff = 1.0,

    editMobLvlMode = -1,
    editBossLvlMode = -1,
    editLevelShift = 99,

    levelWireTokens = {
        [-1] = "preset",
        [0] = "inherit",
        [1] = "offset",
        [2] = "fixed",
        [3] = "player"
    },

    ackOk = nil,
    ackAction = "",
    ackMessage = "Waiting for server sync...",

    lastEnteredInstKey = "",
    lastSyncReqTime = 0,
    uiAbSuppressUntil = 0,
    uiAbRecentCmds = {},

    initDone = false
}

-- Forward declarations
local UpdateMainUI
local UpdateHudUI
local UpdateMinimapPosition
local PopulateTuningInputs
local PopulateStatInputs

-- -----------------------------------------------------------------------------
-- 1. Strict Lua 5.0 String, Color & Helper Utilities
-- -----------------------------------------------------------------------------
local function SplitString(str, delim)
    local result = {}
    if type(str) ~= "string" then
        return result
    end
    local startIdx = 1
    local delimLen = string.len(delim)
    while true do
        local pos = string.find(str, delim, startIdx, true)
        if not pos then
            SafeInsert(result, string.sub(str, startIdx))
            break
        end
        SafeInsert(result, string.sub(str, startIdx, pos - 1))
        startIdx = pos + delimLen
    end
    return result
end

local function TrimString(str)
    if type(str) ~= "string" then
        return ""
    end
    local s = string.gsub(str, "^%s+", "")
    s = string.gsub(s, "%s+$", "")
    return s
end

local function ParseInt(val, fallback)
    local n = tonumber(val)
    if n == nil then
        return fallback
    end
    return n
end

local function ParseFloat(val, fallback)
    local n = tonumber(val)
    if n == nil then
        return fallback
    end
    return n
end

local function NormalizeHex6(hex)
    if type(hex) ~= "string" then
        return "FFD100"
    end
    local s = TrimString(hex)
    if string.find(string.lower(s), "^|cff") then
        s = string.sub(s, 5)
    elseif string.sub(s, 1, 1) == "|" then
        s = string.sub(s, 2)
    end
    if string.len(s) > 6 then
        s = string.sub(s, 1, 6)
    end
    if string.len(s) ~= 6 then
        return "FFD100"
    end
    if not string.find(s, "^[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]$") then
        return "FFD100"
    end
    return string.upper(s)
end

local function HexToRGB(hex)
    local clean = NormalizeHex6(hex)
    local r = (tonumber(string.sub(clean, 1, 2), 16) or 255) / 255.0
    local g = (tonumber(string.sub(clean, 3, 4), 16) or 209) / 255.0
    local b = (tonumber(string.sub(clean, 5, 6), 16) or 0) / 255.0
    return r, g, b
end

local function ColorizeText(hex, text)
    return "|cff" .. NormalizeHex6(hex) .. tostring(text or "") .. "|r"
end

local function FormatFloat(val, decimals)
    local num = tonumber(val)
    if num == nil then
        return "0"
    end
    local dec = decimals or 2
    if dec == 0 then
        return tostring(math.floor(num + 0.5))
    elseif dec == 1 then
        return string.format("%.1f", num)
    else
        return string.format("%.2f", num)
    end
end

local function FormatMult(val)
    local num = ParseFloat(val, 1.0)
    local rounded2 = math.floor(num * 100 + 0.5) / 100
    local rounded1 = math.floor(num * 10 + 0.5) / 10
    if math.abs(rounded2 - rounded1) < 0.005 then
        return string.format("%.1fx", rounded2)
    end
    return string.format("%.2fx", rounded2)
end

local function FormatDropSummary(dropRate, extraRolls)
    local d = ParseFloat(dropRate, 1.0)
    local r = math.floor(ParseInt(extraRolls, 0) + 0.5)
    local dropPart
    if d > 1.005 then
        local pct = math.floor(((d - 1.0) * 100.0) + 0.5)
        dropPart = "+" .. tostring(pct) .. "% Extra Drop Chance"
    elseif d < 0.995 then
        dropPart = FormatMult(d) .. " Drop Rate"
    else
        dropPart = "Normal Vanilla (1.0x)"
    end
    if r > 0 then
        return dropPart .. ", +" .. tostring(r) .. " Bonus Roll(s)"
    end
    return dropPart
end

local function FormatSignedInt(val)
    local n = math.floor((tonumber(val) or 0) + 0.5)
    if n >= 0 then
        return "+" .. tostring(n)
    end
    return tostring(n)
end

local function ParseLevelRule(token, defaultMode)
    local defM = (defaultMode ~= nil) and defaultMode or 0
    if type(token) ~= "string" or token == "" then
        return defM, 0
    end
    local parts = SplitString(token, ":")
    local rawMode = TrimString(parts[1] or tostring(defM))
    local val = ParseInt(parts[2], 0)
    local lowerMode = string.lower(rawMode)

    local idx = defM
    if lowerMode == "-1" or lowerMode == "preset" or lowerMode == "unset" or lowerMode == "255" then
        idx = -1
    elseif lowerMode == "0" or lowerMode == "inherit" or lowerMode == "none" or lowerMode == "default" then
        idx = 0
    elseif lowerMode == "1" or lowerMode == "offset" or lowerMode == "rel" or lowerMode == "relative" then
        idx = 1
    elseif lowerMode == "2" or lowerMode == "fixed" or lowerMode == "exact" or lowerMode == "set" then
        idx = 2
    elseif lowerMode == "3" or lowerMode == "player" or lowerMode == "player+" or lowerMode == "player_plus" or lowerMode == "playeroffset" then
        idx = 3
    else
        local numMode = tonumber(rawMode)
        if numMode ~= nil and numMode >= -1 and numMode <= 3 then
            idx = numMode
        end
    end

    if rawMode ~= "" then
        if rawMode == "-1" or rawMode == "0" or rawMode == "1" or rawMode == "2" or rawMode == "3" then
            AB.levelWireTokens[-1] = "preset"
            AB.levelWireTokens[0] = "0"
            AB.levelWireTokens[1] = "1"
            AB.levelWireTokens[2] = "2"
            AB.levelWireTokens[3] = "3"
        else
            AB.levelWireTokens[idx] = rawMode
        end
    end

    return idx, val
end

local function FormatLevelRule(modeIdx, val)
    local m = ParseInt(modeIdx, 0)
    local v = ParseInt(val, 0)
    if m == -1 then
        return "Preset"
    elseif m == 0 then
        return "Inherit"
    elseif m == 1 then
        return "Offset " .. FormatSignedInt(v)
    elseif m == 2 then
        return "Fixed " .. tostring(v)
    elseif m == 3 then
        if v >= 0 then
            return "Player+" .. tostring(v)
        end
        return "Player" .. tostring(v)
    end
    return "Inherit"
end

local function GetMythicRankScale(rank)
    local r = ParseInt(rank, 1)
    if r <= 1 then
        return 1.0
    end
    local scale = 1.0
    for i = 2, r do
        scale = scale * MYTHIC_RANK_STEP
    end
    return scale
end

local function ParseStatVector5(token)
    if type(token) ~= "string" or token == "" then
        return 1.0, 1.0, 1.0, 1.0, 1.0, false
    end
    local parts = SplitString(token, ",")
    return ParseFloat(parts[1], 1.0),
           ParseFloat(parts[2], 1.0),
           ParseFloat(parts[3], 1.0),
           ParseFloat(parts[4], 1.0),
           ParseFloat(parts[5], 1.0),
           true
end

local function CloneFallbackPresets()
    local list = {}
    local n = table.getn(FALLBACK_PRESETS)
    for i = 1, n do
        local p = FALLBACK_PRESETS[i]
        SafeInsert(list, {
            id = p.id, key = p.key, name = p.name, colorHex6 = p.colorHex6,
            mobHp = p.mobHp, mobDmg = p.mobDmg, bossHp = p.bossHp, bossDmg = p.bossDmg,
            mobMana = 1.0, mobArmor = 1.0, mobCC = 1.0, mobAtk = 1.0, mobScale = 1.0,
            bossMana = 1.0, bossArmor = 1.0, bossCC = 1.0, bossAtk = 1.0, bossScale = 1.0,
            respawn = 1.0, hasExtended = false,
            mobLvlMode = p.mobLvlMode, mobLvlVal = p.mobLvlVal,
            bossLvlMode = p.bossLvlMode, bossLvlVal = p.bossLvlVal,
            dropRate = p.dropRate, extraRolls = p.extraRolls,
            xp = p.xp, gold = p.gold, rep = p.rep
        })
    end
    return list
end

local function FindPresetById(presetId)
    local targetId = tonumber(presetId)
    if targetId == nil then
        return nil, nil
    end
    local n = table.getn(AB.presets)
    for i = 1, n do
        if AB.presets[i].id == targetId then
            return AB.presets[i], i
        end
    end
    return nil, nil
end

local function NormalizePresetToken(s)
    if type(s) ~= "string" then
        return ""
    end
    local lower = string.lower(TrimString(s))
    lower = string.gsub(lower, "[%s_%-]", "")
    return lower
end

local function FindPresetByKeyOrName(query)
    if type(query) ~= "string" or query == "" then
        return nil, nil
    end
    local trimmed = TrimString(query)
    local qNum = tonumber(trimmed)
    if qNum ~= nil then
        return FindPresetById(qNum)
    end
    local lowerQ = string.lower(trimmed)
    local normQ = NormalizePresetToken(trimmed)
    local n = table.getn(AB.presets)
    for i = 1, n do
        local p = AB.presets[i]
        if string.lower(p.key or "") == lowerQ or string.lower(p.name or "") == lowerQ then
            return p, i
        end
    end
    for i = 1, n do
        local p = AB.presets[i]
        if NormalizePresetToken(p.key or "") == normQ or NormalizePresetToken(p.name or "") == normQ then
            return p, i
        end
    end
    local aliasId = PRESET_KEY_ALIASES[lowerQ]
    if aliasId ~= nil then
        return FindPresetById(aliasId)
    end
    return nil, nil
end

local function FormatAvailablePresetsHint()
    local parts = {}
    local n = table.getn(AB.presets)
    local limit = math.min(n, 8)
    for i = 1, limit do
        local p = AB.presets[i]
        SafeInsert(parts, tostring(p.key or p.name) .. " (" .. tostring(p.id) .. ")")
    end
    if n > limit then
        SafeInsert(parts, "... (" .. tostring(n) .. " total)")
    end
    return table.concat(parts, ", ")
end

local function EnsureSavedVars()
    if not TurtleAutoBalanceDB then
        TurtleAutoBalanceDB = {}
    end
    if TurtleAutoBalanceDB.autoPopup == nil then
        TurtleAutoBalanceDB.autoPopup = false
    end
    if TurtleAutoBalanceDB.autoApplyPref == nil then
        TurtleAutoBalanceDB.autoApplyPref = true
    end
    if TurtleAutoBalanceDB.showHud == nil then
        TurtleAutoBalanceDB.showHud = false
    end
    if TurtleAutoBalanceDB.showMinimap == nil then
        TurtleAutoBalanceDB.showMinimap = true
    end
    if TurtleAutoBalanceDB.minimapPos == nil then
        TurtleAutoBalanceDB.minimapPos = 200
    end
    if TurtleAutoBalanceDB.tuningOpen == nil then
        TurtleAutoBalanceDB.tuningOpen = false
    end
    if TurtleAutoBalanceDB.compareOpen == nil then
        TurtleAutoBalanceDB.compareOpen = false
    end
    -- Clean up obsolete per-preset boost table from older builds
    TurtleAutoBalanceDB.presetBoosts = nil
end

local function GetSelectedPreset()
    local total = table.getn(AB.presets)
    if total == 0 then
        return nil, 1
    end
    local idx = AB.selectedPresetIdx or 1
    if idx < 1 then idx = 1 end
    if idx > total then idx = total end
    AB.selectedPresetIdx = idx
    return AB.presets[idx], idx
end

-- -----------------------------------------------------------------------------
-- 2. Silent .ab Fallback Chat Suppressor (ONLY suppresses hidden UI echoes)
-- -----------------------------------------------------------------------------
local function ShouldSuppressHiddenAbMessage(msg)
    if type(msg) ~= "string" then
        return false
    end
    if GetTime() > (AB.uiAbSuppressUntil or 0) then
        return false
    end
    local nRecent = table.getn(AB.uiAbRecentCmds)
    for i = 1, nRecent do
        local rec = AB.uiAbRecentCmds[i]
        if rec and (GetTime() - rec.t) <= 2.5 then
            if msg == rec.full then
                return true
            end
        end
    end
    return false
end

local origChatFrame_OnEvent = ChatFrame_OnEvent
ChatFrame_OnEvent = function(event)
    if (event == "CHAT_MSG_SAY" or event == "CHAT_MSG_SYSTEM") and ShouldSuppressHiddenAbMessage(arg1) then
        return
    end
    origChatFrame_OnEvent(event)
end

for i = 1, 7 do
    local cf = getglobal("ChatFrame" .. i)
    if cf and cf.AddMessage then
        local origAdd = cf.AddMessage
        cf.AddMessage = function(this, msg, r, g, b, id)
            if ShouldSuppressHiddenAbMessage(msg) then
                return
            end
            origAdd(this, msg, r, g, b, id)
        end
    end
end

-- -----------------------------------------------------------------------------
-- 3. AutoBalance Command Transport
-- -----------------------------------------------------------------------------
local replyTimer = CreateFrame("Frame")

local function WaitForReply(action)
    AB.pendingReply = action
    local deadline = GetTime() + 5
    replyTimer:SetScript("OnUpdate", function()
        if GetTime() < deadline then
            return
        end
        replyTimer:SetScript("OnUpdate", nil)
        AB.pendingReply = nil
        AB.ackOk = false
        AB.ackMessage = "No AutoBalance reply. Use /ab sync to check the connection."
        UpdateMainUI()
    end)
end

local function ReplyReceived(action)
    if AB.pendingReply == action then
        AB.pendingReply = nil
        replyTimer:SetScript("OnUpdate", nil)
    end
end

local function SendSilentAB(subCmd, action)
    if not SendChatMessage or type(subCmd) ~= "string" or subCmd == "" then
        return
    end
    local fullCmd = ".ab " .. subCmd
    local now = GetTime()
    AB.uiAbSuppressUntil = now + 2.0
    SafeInsert(AB.uiAbRecentCmds, { full = fullCmd, t = now })
    while table.getn(AB.uiAbRecentCmds) > 8 do
        _table_remove(AB.uiAbRecentCmds, 1)
    end
    if action ~= nil and action ~= "" then
        WaitForReply(action)
    end
    SendChatMessage(fullCmd, "SAY")
end

local function RequestSync(force)
    local now = GetTime()
    if not force and (AB.pendingReply or (now - AB.lastSyncReqTime) < 1.0) then
        return
    end
    AB.lastSyncReqTime = now
    SendSilentAB("sync", "SYNC")
end

local function GetLegacyV2BoostArgs(pid)
    -- On un-recompiled v2 servers: keep Traveler (0) & Adventurer (1) at 1.0x Normal Vanilla; enable Veteran/Heroic/Custom rewards.
    if pid >= 2 then
        return " 1 1 1"
    end
    return " 0 0 0"
end

local function SendSetPreset(presetId)
    local pid = tonumber(presetId)
    if pid == nil then
        return
    end
    local pidStr = tostring(pid)
    local fbCmd = "preset " .. pidStr
    if (AB.protoVer or 0) < 3 then
        fbCmd = fbCmd .. GetLegacyV2BoostArgs(pid)
    end
    SendSilentAB(fbCmd, "SET")
end

local function SendPrefPreset(presetId)
    local pid = tonumber(presetId)
    if pid == nil then
        return
    end
    local pidStr = tostring(pid)
    local fbCmd = "pref " .. pidStr
    if (AB.protoVer or 0) < 3 then
        fbCmd = fbCmd .. GetLegacyV2BoostArgs(pid)
    end
    SendSilentAB(fbCmd, "PREF")
end

local function SendLevelShift(shiftVal, floorOvr, ceilOvr)
    local s = ParseInt(shiftVal, 99)
    local fl = ParseInt(floorOvr, -1)
    local ce = ParseInt(ceilOvr, -1)
    local fbShift = (s == 99) and "preset" or tostring(s)
    SendSilentAB("levelshift " .. fbShift .. " " .. tostring(fl) .. " " .. tostring(ce), "LEVELSHIFT")
end

local function SendTune(mobMode, mobVal, bossMode, bossVal, dropOvr, rollsOvr, xpOvr, goldOvr, repOvr, lvlShift, floorOvr, ceilOvr)
    local mTok = (AB.levelWireTokens and AB.levelWireTokens[mobMode]) or DEFAULT_LEVEL_WIRE_TOKENS[mobMode] or "preset"
    local bTok = (AB.levelWireTokens and AB.levelWireTokens[bossMode]) or DEFAULT_LEVEL_WIRE_TOKENS[bossMode] or "preset"
    local mobRule = mTok .. ":" .. tostring(mobVal)
    local bossRule = bTok .. ":" .. tostring(bossVal)
    local ls = tostring(ParseInt(lvlShift, 99))
    local fcPair = tostring(ParseInt(floorOvr, -1)) .. ":" .. tostring(ParseInt(ceilOvr, -1))
    local boostTriplet = "1:1:1"

    local fbTune = "tune " .. mobRule .. " " .. bossRule .. " " ..
        tostring(dropOvr) .. " " .. tostring(rollsOvr) .. " " ..
        tostring(xpOvr) .. " " .. tostring(goldOvr) .. " " .. tostring(repOvr) .. " " ..
        boostTriplet .. " " .. ls .. " " .. fcPair

    SendSilentAB(fbTune, "TUNE")
end

local function SendResetTune()
    SendSilentAB("reset", "RESET")
end

local function SendStats(mobList, bossList, respawnVal, mapId, instId)
    local cmd = "stats set " .. table.concat(mobList, ",") .. " " ..
        table.concat(bossList, ",") .. " " .. tostring(respawnVal) .. " " ..
        tostring(mapId or 0) .. ":" .. tostring(instId or 0)
    SendSilentAB(cmd, "STATS")
end

local function SendResetStats(mapId, instId)
    SendSilentAB("stats reset " .. tostring(mapId or 0) .. ":" .. tostring(instId or 0), "STATS")
end

local function SendSetRank(rank)
    local r = ParseInt(rank, 1)
    if r < 1 then r = 1 end
    local maxR = (AB.mythicMaxRank and AB.mythicMaxRank >= 1) and AB.mythicMaxRank or MAX_MYTHIC_RANK
    if r > maxR then r = maxR end
    if not (AB.inInst and AB.activePresetId == MYTHIC_PRESET_ID) then
        return
    end
    SendSilentAB("rank " .. tostring(r) .. " " .. tostring(AB.mapId or 0) .. ":" .. tostring(AB.instId or 0), "RANK")
end

-- -----------------------------------------------------------------------------
-- 4. Incoming TW_AB Wire Protocol Handler
-- -----------------------------------------------------------------------------
local function HandleInstanceEntryAutomation()
    local instKey = tostring(AB.mapId) .. ":" .. tostring(AB.instId)
    if AB.inInst and instKey ~= AB.lastEnteredInstKey then
        AB.lastEnteredInstKey = instKey

        if TurtleAutoBalanceDB and TurtleAutoBalanceDB.autoApplyPref then
            local prefId = (AB.prefPresetId ~= nil and AB.prefPresetId >= 0) and AB.prefPresetId or AB.defaultPresetId
            if AB.canChange and prefId ~= nil and prefId >= 0 and prefId ~= AB.activePresetId then
                SendSetPreset(prefId)
            end
        end

        if TurtleAutoBalanceDB and TurtleAutoBalanceDB.autoPopup and AB.presetsEnabled then
            if TurtleAutoBalanceFrame and not TurtleAutoBalanceFrame:IsShown() then
                TurtleAutoBalanceFrame:Show()
            end
        end
    elseif not AB.inInst then
        AB.lastEnteredInstKey = ""
    end
end

local function SyncSelectionToActiveIfChanged(newActiveId)
    if newActiveId == nil then
        return
    end
    if AB.lastSyncedActiveId ~= newActiveId then
        AB.lastSyncedActiveId = newActiveId
        local _, idx = FindPresetById(newActiveId)
        if idx then
            AB.selectedPresetIdx = idx
        end
    end
end

local function SyncRankToActiveIfChanged(newRank)
    if newRank == nil then
        return
    end
    if AB.lastSyncedRank ~= newRank then
        AB.lastSyncedRank = newRank
        AB.selectedRank = newRank
    end
end

local function HandleAddonMessage(payload)
    if type(payload) ~= "string" or payload == "" then
        return
    end
    local f = SplitString(payload, "|")
    local n = table.getn(f)
    if n < 1 then
        return
    end
    local op = f[1]

    if op == "HELLO" then
        AB.ver = f[2] or "3"
        AB.protoVer = ParseInt(f[2], 2)
        AB.levelScalingMethod = f[9]
        AB.presetsEnabled = (ParseInt(f[3], 1) == 1)
        AB.allowInside = (ParseInt(f[4], 1) == 1)
        AB.allowCustom = (ParseInt(f[5], 1) == 1)
        AB.maxLevel = ParseInt(f[6], 65)
        AB.defaultPresetId = ParseInt(f[7], 1)
        AB.statsCap = (n >= 10 and ParseInt(f[10], 0) == 1)
        if n >= 11 then AB.scaleAtkSpd = (ParseInt(f[11], 1) == 1) end
        if n >= 12 then AB.scaleVisualSize = (ParseInt(f[12], 1) == 1) end
        if n >= 13 then AB.scaleRespawn = (ParseInt(f[13], 1) == 1) end
        AB.maxDropRate = tonumber(f[14]) or 5
        AB.maxExtraRolls = ParseInt(f[15], 5)
        AB.maxRewardMultiplier = tonumber(f[16]) or 10
        AB.mythicMaxRank = 0
        AB.mythicSupported = false
        if n >= 17 and f[17] ~= nil and f[17] ~= "" then
            local mr = ParseInt(f[17], 0)
            if mr >= 1 then
                AB.mythicMaxRank = math.min(MAX_MYTHIC_RANK, mr)
                AB.mythicSupported = true
            end
        end
        AB.presetsHaveExtendedStats = false
        AB.serverSynced = true
        AB.incomingPresets = {}
        if AB.ackMessage == "Waiting for server sync..." then
            AB.ackOk = true
            AB.ackMessage = "Connected to mod-twow-autobalance (v" .. tostring(AB.ver) .. ")."
        end
        UpdateMainUI()
        UpdateHudUI()

    elseif op == "PRESET" and n >= 16 then
        if not AB.incomingPresets then
            AB.incomingPresets = {}
        end
        local mobMode, mobVal = ParseLevelRule(f[10], 0)
        local bossMode, bossVal = ParseLevelRule(f[11], 0)
        local parsedId = ParseInt(f[2], table.getn(AB.incomingPresets))
        local mMana, mArmor, mCC, mAtk, mScale, hasMobVec = ParseStatVector5(n >= 17 and f[17] or nil)
        local bMana, bArmor, bCC, bAtk, bScale, hasBossVec = ParseStatVector5(n >= 18 and f[18] or nil)
        local respawnVal = (n >= 19 and f[19] ~= nil and f[19] ~= "") and ParseFloat(f[19], 1.0) or 1.0
        local hasExt = (hasMobVec or hasBossVec or (n >= 19 and f[19] ~= nil and f[19] ~= ""))
        if hasExt then
            AB.presetsHaveExtendedStats = true
        end
        local entry = {
            id = parsedId,
            key = f[3] or "custom",
            name = f[4] or ("Preset " .. tostring(parsedId)),
            colorHex6 = NormalizeHex6(f[5]),
            mobHp = ParseFloat(f[6], 1.0),
            mobDmg = ParseFloat(f[7], 1.0),
            bossHp = ParseFloat(f[8], 1.0),
            bossDmg = ParseFloat(f[9], 1.0),
            mobMana = mMana,
            mobArmor = mArmor,
            mobCC = mCC,
            mobAtk = mAtk,
            mobScale = mScale,
            bossMana = bMana,
            bossArmor = bArmor,
            bossCC = bCC,
            bossAtk = bAtk,
            bossScale = bScale,
            respawn = respawnVal,
            hasExtended = hasExt,
            mobLvlMode = mobMode,
            mobLvlVal = mobVal,
            bossLvlMode = bossMode,
            bossLvlVal = bossVal,
            dropRate = ParseFloat(f[12], 1.0),
            extraRolls = ParseInt(f[13], 0),
            xp = ParseFloat(f[14], 1.0),
            gold = ParseFloat(f[15], 1.0),
            rep = ParseFloat(f[16], 1.0)
        }
        local replaced = false
        local curCount = table.getn(AB.incomingPresets)
        for i = 1, curCount do
            if AB.incomingPresets[i] and AB.incomingPresets[i].id == parsedId then
                AB.incomingPresets[i] = entry
                replaced = true
                break
            end
        end
        if not replaced and curCount < MAX_CATALOG_PRESETS then
            SafeInsert(AB.incomingPresets, entry)
        end

    elseif op == "PRESET_END" then
        if AB.incomingPresets and table.getn(AB.incomingPresets) > 0 then
            AB.presets = AB.incomingPresets
            AB.presetsSynced = true
            local _, idx = FindPresetById(AB.activePresetId)
            if idx then
                AB.selectedPresetIdx = idx
            end
        end
        AB.incomingPresets = nil
        AB.serverSynced = true
        UpdateMainUI()
        UpdateHudUI()

    elseif op == "STATE" and n >= 20 then
        if AB.pendingReply == "SYNC" then
            ReplyReceived("SYNC")
            AB.ackOk = true
            AB.ackMessage = "Synchronized with AutoBalance."
        end
        AB.inInst = (ParseInt(f[2], 0) == 1)
        AB.mapId = ParseInt(f[3], 0)
        AB.instId = ParseInt(f[4], 0)
        AB.mapName = f[5] or ""
        AB.activePresetId = ParseInt(f[6], AB.defaultPresetId)
        AB.prefPresetId = ParseInt(f[7], AB.defaultPresetId)
        AB.canChange = (ParseInt(f[8], 0) == 1)
        AB.combatLock = (ParseInt(f[9], 0) == 1)
        AB.bossKilled = (ParseInt(f[10], 0) == 1)
        AB.players = ParseInt(f[11], 0)
        AB.maxPlayers = ParseInt(f[12], 0)
        AB.adjPlayers = ParseFloat(f[13], 0)

        local mMode, mVal = ParseLevelRule(f[14], -1)
        local bMode, bVal = ParseLevelRule(f[15], -1)
        AB.mobLvlMode = mMode
        AB.mobLvlVal = mVal
        AB.bossLvlMode = bMode
        AB.bossLvlVal = bVal

        AB.dropOvr = ParseFloat(f[16], -1)
        AB.rollsOvr = ParseInt(f[17], -1)
        AB.xpOvr = ParseFloat(f[18], -1)
        AB.goldOvr = ParseFloat(f[19], -1)
        AB.repOvr = ParseFloat(f[20], -1)

        if n >= 22 and f[22] ~= nil and f[22] ~= "" then
            AB.lvlShift = ParseInt(f[22], 99)
            AB.editLevelShift = AB.lvlShift
        end

        if n >= 23 and type(f[23]) == "string" and f[23] ~= "" then
            local fcParts = SplitString(f[23], ":")
            AB.floorOvr = ParseInt(fcParts[1], -1)
            AB.ceilOvr = ParseInt(fcParts[2], -1)
        end

        local newRank = 1
        if n >= 24 and f[24] ~= nil and f[24] ~= "" then
            newRank = ParseInt(f[24], 1)
            if newRank < 1 then newRank = 1 end
            local maxR = (AB.mythicMaxRank and AB.mythicMaxRank >= 1) and AB.mythicMaxRank or MAX_MYTHIC_RANK
            if newRank > maxR then newRank = maxR end
        end
        AB.mythicRank = newRank

        AB.serverSynced = true
        SyncSelectionToActiveIfChanged(AB.activePresetId)
        SyncRankToActiveIfChanged(AB.mythicRank)
        PopulateTuningInputs(false)
        HandleInstanceEntryAutomation()
        UpdateMainUI()
        UpdateHudUI()

    elseif op == "STATS" and n >= 12 then
        local inInstFlag = (ParseInt(f[2], 0) == 1)
        local sMapId = ParseInt(f[3], 0)
        local sInstId = ParseInt(f[4], 0)
        local newInstKey = inInstFlag and (tostring(sMapId) .. ":" .. tostring(sInstId)) or ""
        local instChanged = (newInstKey ~= AB.statsInstanceKey)
        AB.statsInstanceKey = newInstKey
        AB.canTuneStats = (ParseInt(f[5], 0) == 1)

        local mOvr = SplitString(f[7] or "", ",")
        local mEff = SplitString(f[8] or "", ",")
        local bOvr = SplitString(f[9] or "", ",")
        local bEff = SplitString(f[10] or "", ",")
        for i = 1, 7 do
            AB.mobStatOvr[i] = ParseFloat(mOvr[i], -1)
            AB.mobStatEff[i] = ParseFloat(mEff[i], 1.0)
            AB.bossStatOvr[i] = ParseFloat(bOvr[i], -1)
            AB.bossStatEff[i] = ParseFloat(bEff[i], 1.0)
        end
        AB.respawnOvr = ParseFloat(f[11], -1)
        AB.respawnEff = ParseFloat(f[12], 1.0)
        AB.statsCap = true
        AB.serverSynced = true
        PopulateStatInputs(instChanged)
        UpdateMainUI()

    elseif op == "ENTER" and n >= 6 then
        AB.inInst = true
        AB.mapId = ParseInt(f[2], 0)
        AB.instId = ParseInt(f[3], 0)
        AB.mapName = f[4] or ""
        AB.activePresetId = ParseInt(f[5], AB.activePresetId)
        AB.canChange = (ParseInt(f[6], 0) == 1)
        AB.serverSynced = true
        SyncSelectionToActiveIfChanged(AB.activePresetId)
        HandleInstanceEntryAutomation()
        UpdateMainUI()
        UpdateHudUI()
        RequestSync(false)

    elseif op == "ACK" and n >= 4 then
        AB.ackOk = (ParseInt(f[2], 0) == 1)
        AB.ackAction = f[3] or ""
        ReplyReceived(AB.ackAction)
        local msgParts = {}
        for i = 4, n do
            SafeInsert(msgParts, f[i])
        end
        AB.ackMessage = table.concat(msgParts, " - ")
        AB.serverSynced = true
        UpdateMainUI()
        UpdateHudUI()
    end
end

-- -----------------------------------------------------------------------------
-- 5. UI State Sync & Rendering
-- -----------------------------------------------------------------------------
local function GetLockReason()
    if not AB.presetsEnabled then
        return "Difficulty presets are disabled by the server."
    end
    if not AB.inInst then
        return "You are outside a dungeon. You can still set your Preferred Default preset."
    end
    if not AB.allowInside then
        return "Changing presets inside an active instance is disabled on this server."
    end
    if AB.combatLock then
        return "Locked while players are in combat."
    end
    if AB.bossKilled then
        return "Locked after a boss has been killed in this instance."
    end
    local isLeader = (IsPartyLeader and IsPartyLeader()) or (IsRaidLeader and IsRaidLeader())
    if (GetNumPartyMembers() > 0 or GetNumRaidMembers() > 0) and not isLeader then
        return "Only the party or raid leader can change the instance preset."
    end
    return "Changing preset is currently locked by server rules."
end

local function SetEditBoxIfUnfocused(editBox, textVal)
    if not editBox then
        return
    end
    if editBox.HasFocus and editBox:HasFocus() then
        return
    end
    editBox:SetText(tostring(textVal))
end

PopulateTuningInputs = function(forceReset)
    if forceReset then
        AB.editMobLvlMode = -1
        AB.editBossLvlMode = -1
        AB.editLevelShift = 99
        if TurtleAutoBalanceMobLvlValBox then TurtleAutoBalanceMobLvlValBox:SetText("0") end
        if TurtleAutoBalanceBossLvlValBox then TurtleAutoBalanceBossLvlValBox:SetText("0") end
        if TurtleAutoBalanceDropBox then TurtleAutoBalanceDropBox:SetText("-1") end
        if TurtleAutoBalanceRollsBox then TurtleAutoBalanceRollsBox:SetText("-1") end
        if TurtleAutoBalanceXpBox then TurtleAutoBalanceXpBox:SetText("-1") end
        if TurtleAutoBalanceGoldBox then TurtleAutoBalanceGoldBox:SetText("-1") end
        if TurtleAutoBalanceRepBox then TurtleAutoBalanceRepBox:SetText("-1") end
        if TurtleAutoBalanceFloorBox then TurtleAutoBalanceFloorBox:SetText("-1") end
        if TurtleAutoBalanceCeilBox then TurtleAutoBalanceCeilBox:SetText("-1") end
    else
        AB.editMobLvlMode = (AB.mobLvlMode ~= nil) and AB.mobLvlMode or -1
        AB.editBossLvlMode = (AB.bossLvlMode ~= nil) and AB.bossLvlMode or -1
        SetEditBoxIfUnfocused(TurtleAutoBalanceMobLvlValBox, AB.mobLvlVal or 0)
        SetEditBoxIfUnfocused(TurtleAutoBalanceBossLvlValBox, AB.bossLvlVal or 0)
        SetEditBoxIfUnfocused(TurtleAutoBalanceDropBox, AB.dropOvr or -1)
        SetEditBoxIfUnfocused(TurtleAutoBalanceRollsBox, AB.rollsOvr or -1)
        SetEditBoxIfUnfocused(TurtleAutoBalanceXpBox, AB.xpOvr or -1)
        SetEditBoxIfUnfocused(TurtleAutoBalanceGoldBox, AB.goldOvr or -1)
        SetEditBoxIfUnfocused(TurtleAutoBalanceRepBox, AB.repOvr or -1)
        SetEditBoxIfUnfocused(TurtleAutoBalanceFloorBox, (AB.floorOvr ~= nil) and AB.floorOvr or -1)
        SetEditBoxIfUnfocused(TurtleAutoBalanceCeilBox, (AB.ceilOvr ~= nil) and AB.ceilOvr or -1)
    end

    if TurtleAutoBalanceMobLvlModeBtn then
        TurtleAutoBalanceMobLvlModeBtn:SetText(LEVEL_MODE_LABELS[AB.editMobLvlMode] or "Preset")
    end
    if TurtleAutoBalanceBossLvlModeBtn then
        TurtleAutoBalanceBossLvlModeBtn:SetText(LEVEL_MODE_LABELS[AB.editBossLvlMode] or "Preset")
    end
end

local STAT_BOX_NAMES = {
    mob = {
        "TurtleAutoBalanceMobHpBox",
        "TurtleAutoBalanceMobDmgBox",
        "TurtleAutoBalanceMobManaBox",
        "TurtleAutoBalanceMobArmorBox",
        "TurtleAutoBalanceMobCCBox",
        "TurtleAutoBalanceMobAtkBox",
        "TurtleAutoBalanceMobScaleBox"
    },
    boss = {
        "TurtleAutoBalanceBossHpBox",
        "TurtleAutoBalanceBossDmgBox",
        "TurtleAutoBalanceBossManaBox",
        "TurtleAutoBalanceBossArmorBox",
        "TurtleAutoBalanceBossCCBox",
        "TurtleAutoBalanceBossAtkBox",
        "TurtleAutoBalanceBossScaleBox"
    }
}

local STAT_EFF_NAMES = {
    mob = {
        "TurtleAutoBalanceMobHpEff",
        "TurtleAutoBalanceMobDmgEff",
        "TurtleAutoBalanceMobManaEff",
        "TurtleAutoBalanceMobArmorEff",
        "TurtleAutoBalanceMobCCEff",
        "TurtleAutoBalanceMobAtkEff",
        "TurtleAutoBalanceMobScaleEff"
    },
    boss = {
        "TurtleAutoBalanceBossHpEff",
        "TurtleAutoBalanceBossDmgEff",
        "TurtleAutoBalanceBossManaEff",
        "TurtleAutoBalanceBossArmorEff",
        "TurtleAutoBalanceBossCCEff",
        "TurtleAutoBalanceBossAtkEff",
        "TurtleAutoBalanceBossScaleEff"
    }
}

local function FormatStatInputValue(val)
    if val == nil or val < 0 then
        return "-1"
    end
    return string.format("%.2f", val)
end

local function FormatStatEffLabel(effVal, ovrVal, featureEnabled)
    if featureEnabled == false then
        return "|cffff6644(Off)|r"
    end
    local txt = string.format("(%.2fx)", effVal or 1.0)
    if ovrVal ~= nil and ovrVal >= 0 then
        return "|cff44ff44" .. txt .. "|r"
    end
    return "|cff999999" .. txt .. "|r"
end

PopulateStatInputs = function(forceReset)
    for i = 1, 7 do
        local mBox = getglobal(STAT_BOX_NAMES.mob[i])
        local bBox = getglobal(STAT_BOX_NAMES.boss[i])
        local mTxt = forceReset and "-1" or FormatStatInputValue(AB.mobStatOvr[i])
        local bTxt = forceReset and "-1" or FormatStatInputValue(AB.bossStatOvr[i])
        if forceReset then
            if mBox then mBox:SetText(mTxt) end
            if bBox then bBox:SetText(bTxt) end
        else
            SetEditBoxIfUnfocused(mBox, mTxt)
            SetEditBoxIfUnfocused(bBox, bTxt)
        end

        local featOn = true
        if i == 6 then featOn = AB.scaleAtkSpd end
        if i == 7 then featOn = AB.scaleVisualSize end

        local mEff = getglobal(STAT_EFF_NAMES.mob[i])
        local bEff = getglobal(STAT_EFF_NAMES.boss[i])
        if mEff then mEff:SetText(FormatStatEffLabel(AB.mobStatEff[i], AB.mobStatOvr[i], featOn)) end
        if bEff then bEff:SetText(FormatStatEffLabel(AB.bossStatEff[i], AB.bossStatOvr[i], featOn)) end
    end

    local rTxt = forceReset and "-1" or FormatStatInputValue(AB.respawnOvr)
    if forceReset then
        if TurtleAutoBalanceRespawnBox then TurtleAutoBalanceRespawnBox:SetText(rTxt) end
    else
        SetEditBoxIfUnfocused(TurtleAutoBalanceRespawnBox, rTxt)
    end
    if TurtleAutoBalanceRespawnEff then
        TurtleAutoBalanceRespawnEff:SetText(FormatStatEffLabel(AB.respawnEff, AB.respawnOvr, AB.scaleRespawn))
    end
end

local function SetTopLeftY(frame, x, y)
    if not frame then
        return
    end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", TurtleAutoBalanceFrame, "TOPLEFT", x, y)
end

local function SetTopRightY(frame, x, y)
    if not frame then
        return
    end
    frame:ClearAllPoints()
    frame:SetPoint("TOPRIGHT", TurtleAutoBalanceFrame, "TOPRIGHT", x, y)
end

local function UpdateTuningLayout(mythicVisible)
    if not TurtleAutoBalanceFrame or not TurtleAutoBalanceTuningPanel then
        return
    end
    local tuningOpen = TurtleAutoBalanceDB and TurtleAutoBalanceDB.tuningOpen
    local compareOpen = (not tuningOpen) and TurtleAutoBalanceDB and TurtleAutoBalanceDB.compareOpen

    local y = -264
    if mythicVisible and TurtleAutoBalanceMythicPanel then
        SetTopLeftY(TurtleAutoBalanceMythicPanel, 18, y)
        TurtleAutoBalanceMythicPanel:Show()
        y = y - 56
    elseif TurtleAutoBalanceMythicPanel then
        TurtleAutoBalanceMythicPanel:Hide()
    end

    SetTopLeftY(TurtleAutoBalanceLevelPanel, 18, y)
    y = y - 78

    SetTopLeftY(TurtleAutoBalanceAutoPopupCheck, 18, y)
    SetTopLeftY(TurtleAutoBalanceAutoApplyCheck, 176, y)
    SetTopLeftY(TurtleAutoBalanceShowHudCheck, 352, y)
    y = y - 30

    SetTopLeftY(TurtleAutoBalancePrefSummaryText, 20, y - 4)
    SetTopLeftY(TurtleAutoBalanceApplyPrefBtn, 224, y)
    SetTopLeftY(TurtleAutoBalanceToggleCompareBtn, 326, y)
    SetTopRightY(TurtleAutoBalanceToggleTuningBtn, -18, y)
    y = y - 30

    SetTopLeftY(TurtleAutoBalanceAckBanner, 18, y)
    y = y - 34

    if tuningOpen then
        if TurtleAutoBalanceComparePanel then TurtleAutoBalanceComparePanel:Hide() end
        SetTopLeftY(TurtleAutoBalanceTuningPanel, 18, y)
        TurtleAutoBalanceTuningPanel:Show()
        TurtleAutoBalanceFrame:SetHeight((-y) + 220)
        if TurtleAutoBalanceToggleTuningBtn then
            TurtleAutoBalanceToggleTuningBtn:SetText("Hide Tuning")
        end
        if TurtleAutoBalanceToggleCompareBtn then
            TurtleAutoBalanceToggleCompareBtn:SetText("Compare")
        end
    elseif compareOpen and TurtleAutoBalanceComparePanel then
        TurtleAutoBalanceTuningPanel:Hide()
        SetTopLeftY(TurtleAutoBalanceComparePanel, 18, y)
        TurtleAutoBalanceComparePanel:Show()
        TurtleAutoBalanceFrame:SetHeight((-y) + 178)
        if TurtleAutoBalanceToggleTuningBtn then
            TurtleAutoBalanceToggleTuningBtn:SetText("Live Tuning")
        end
        if TurtleAutoBalanceToggleCompareBtn then
            TurtleAutoBalanceToggleCompareBtn:SetText("Hide Compare")
        end
    else
        TurtleAutoBalanceTuningPanel:Hide()
        if TurtleAutoBalanceComparePanel then TurtleAutoBalanceComparePanel:Hide() end
        TurtleAutoBalanceFrame:SetHeight((-y) + 8)
        if TurtleAutoBalanceToggleTuningBtn then
            TurtleAutoBalanceToggleTuningBtn:SetText("Live Tuning")
        end
        if TurtleAutoBalanceToggleCompareBtn then
            TurtleAutoBalanceToggleCompareBtn:SetText("Compare")
        end
    end

    if TurtleAutoBalanceTuningStatusText then
        if AB.allowCustom then
            TurtleAutoBalanceTuningStatusText:SetText("|cff44ff44Custom Overrides Enabled|r")
        else
            TurtleAutoBalanceTuningStatusText:SetText("|cffff6644Disabled by Server (allowCustom=0)|r")
        end
    end

    local canTune = AB.allowCustom and AB.inInst and AB.canChange
    local canStats = AB.statsCap and canTune and AB.canTuneStats
    local tuneBtns = {
        TurtleAutoBalanceApplyTuneBtn,
        TurtleAutoBalanceResetTuneBtn,
        TurtleAutoBalanceResetRatesBtn
    }
    for i = 1, table.getn(tuneBtns) do
        local b = tuneBtns[i]
        if b then
            if canTune then
                b:Enable()
            else
                b:Disable()
            end
        end
    end

    local statBtns = {
        TurtleAutoBalanceApplyStatsBtn,
        TurtleAutoBalanceResetStatsBtn
    }
    for i = 1, table.getn(statBtns) do
        local b = statBtns[i]
        if b then
            if canStats then
                b:Enable()
            else
                b:Disable()
            end
        end
    end

    if TurtleAutoBalanceStatsStatusText then
        if not AB.statsCap then
            TurtleAutoBalanceStatsStatusText:SetText("|cffff6644Server does not support live mob/boss stat overrides.|r")
        elseif not AB.allowCustom then
            TurtleAutoBalanceStatsStatusText:SetText("|cffff6644Custom overrides disabled by server.|r")
        elseif not AB.inInst then
            TurtleAutoBalanceStatsStatusText:SetText("|cffaaaaaaEnter a dungeon or raid to edit live mob/boss stats.|r")
        elseif not AB.canChange or not AB.canTuneStats then
            TurtleAutoBalanceStatsStatusText:SetText("|cffffaa22" .. GetLockReason() .. "|r")
        else
            TurtleAutoBalanceStatsStatusText:SetText("|cff99ccffPreset scalar overrides (0.8x atk = faster attacks)|r")
        end
    end
end

local function UpdateMythicPanel(selected, activePreset)
    if not TurtleAutoBalanceMythicPanel or not TurtleAutoBalanceMythicPanel:IsShown() then
        return
    end

    local maxRank = AB.mythicSupported and math.max(1, AB.mythicMaxRank or MAX_MYTHIC_RANK) or MAX_MYTHIC_RANK
    local selRank = ParseInt(AB.selectedRank, 1)
    if selRank < 1 then selRank = 1 end
    if selRank > maxRank then selRank = maxRank end
    AB.selectedRank = selRank

    local actRank = ParseInt(AB.mythicRank, 1)
    if actRank < 1 then actRank = 1 end
    if actRank > maxRank then actRank = maxRank end

    local isMythicActive = (AB.inInst and AB.activePresetId == MYTHIC_PRESET_ID)

    if TurtleAutoBalanceMythicStatusText then
        if not AB.mythicSupported then
            TurtleAutoBalanceMythicStatusText:SetText("|cffff6644Unsupported by server (HELLO f[17] missing)|r")
        elseif isMythicActive then
            TurtleAutoBalanceMythicStatusText:SetText(
                "Active: |cff44ff44R" .. tostring(actRank) ..
                "|r  Preview: |cffffd100R" .. tostring(selRank) ..
                " (" .. FormatMult(GetMythicRankScale(selRank)) .. " HP/Dmg)|r"
            )
        else
            TurtleAutoBalanceMythicStatusText:SetText(
                "Preview: |cffffd100R" .. tostring(selRank) ..
                " (" .. FormatMult(GetMythicRankScale(selRank)) .. " HP/Dmg)|r |cff999999(Apply Mythic+ first)|r"
            )
        end
    end

    for r = 1, MAX_MYTHIC_RANK do
        local btn = getglobal("TurtleAutoBalanceRankBtn" .. tostring(r))
        if btn then
            if not AB.mythicSupported then
                btn:Show()
                btn:Disable()
                btn:SetText("|cff666666" .. tostring(r) .. "|r")
            elseif r <= maxRank then
                btn:Show()
                btn:Enable()
                if r == selRank and isMythicActive and r == actRank then
                    btn:SetText("|cff44ff44[" .. tostring(r) .. "]|r")
                elseif r == selRank then
                    btn:SetText("|cffffd100[" .. tostring(r) .. "]|r")
                elseif isMythicActive and r == actRank then
                    btn:SetText("|cff44ff44" .. tostring(r) .. "*|r")
                else
                    btn:SetText(tostring(r))
                end
            else
                btn:Hide()
            end
        end
    end

    if TurtleAutoBalanceApplyRankBtn then
        if not AB.mythicSupported then
            TurtleAutoBalanceApplyRankBtn:SetText("Unsupported")
            TurtleAutoBalanceApplyRankBtn:Disable()
        elseif not isMythicActive then
            TurtleAutoBalanceApplyRankBtn:SetText("Apply Rank")
            TurtleAutoBalanceApplyRankBtn:Disable()
        elseif not AB.canChange then
            TurtleAutoBalanceApplyRankBtn:SetText("Locked")
            TurtleAutoBalanceApplyRankBtn:Disable()
        else
            TurtleAutoBalanceApplyRankBtn:SetText((selRank == actRank) and "Re-Apply" or "Apply Rank")
            TurtleAutoBalanceApplyRankBtn:Enable()
        end
    end
end

local function FormatCompareCell(actVal, selVal, ovrVal, featOn, samePreset)
    if featOn == false then
        return "|cffff6644Gate Off|r |cff777777(1.00x)|r"
    end
    if samePreset then
        if AB.inInst and ovrVal ~= nil and ovrVal >= 0 then
            return "|cff44ff44*OVR " .. FormatMult(ovrVal) .. "|r |cff777777(" .. FormatMult(selVal) .. ")|r"
        end
        return "|cffcccccc" .. FormatMult(selVal) .. "|r"
    end
    if AB.inInst and ovrVal ~= nil and ovrVal >= 0 then
        return "|cff44ff44*OVR " .. FormatMult(ovrVal) .. "|r |cff777777(" .. FormatMult(actVal) .. "->" .. FormatMult(selVal) .. ")|r"
    end
    if math.abs((actVal or 1.0) - (selVal or 1.0)) < 0.005 then
        return "|cffcccccc" .. FormatMult(selVal) .. "|r |cff777777(same)|r"
    end
    return "|cffcccccc" .. FormatMult(actVal) .. "|r -> |cffffd100" .. FormatMult(selVal) .. "|r"
end

local function UpdateComparePanel(activePreset, selected)
    if not TurtleAutoBalanceComparePanel or not TurtleAutoBalanceComparePanel:IsShown() then
        return
    end
    local actP = activePreset or AB.presets[1]
    local selP = selected or actP
    if not actP or not selP then
        return
    end

    local actMythicScale = (AB.inInst and actP.id == MYTHIC_PRESET_ID and AB.mythicSupported) and GetMythicRankScale(AB.mythicRank) or 1.0
    local selMythicScale = (selP.id == MYTHIC_PRESET_ID and AB.mythicSupported) and GetMythicRankScale(AB.selectedRank) or 1.0

    local actSuffix = (AB.inInst and actP.id == MYTHIC_PRESET_ID and AB.mythicSupported) and (" R" .. tostring(AB.mythicRank)) or ""
    local selSuffix = (selP.id == MYTHIC_PRESET_ID and AB.mythicSupported) and (" R" .. tostring(AB.selectedRank)) or ""
    local samePreset = (actP.id == selP.id and actSuffix == selSuffix)

    if TurtleAutoBalanceCompareTitle then
        if samePreset then
            TurtleAutoBalanceCompareTitle:SetText(
                "Stats: " .. ColorizeText(selP.colorHex6, selP.name .. selSuffix)
            )
        else
            TurtleAutoBalanceCompareTitle:SetText(
                "Compare: " .. ColorizeText(actP.colorHex6, actP.name .. actSuffix) ..
                " |cff888888vs|r " .. ColorizeText(selP.colorHex6, selP.name .. selSuffix)
            )
        end
    end

    if TurtleAutoBalanceCompareGateText then
        if AB.serverSynced and not AB.presetsHaveExtendedStats then
            TurtleAutoBalanceCompareGateText:SetText("|cffffaa22Older server: extra stats are estimates|r")
        elseif not AB.scaleAtkSpd or not AB.scaleVisualSize or not AB.scaleRespawn then
            TurtleAutoBalanceCompareGateText:SetText("|cffffaa22Some feature gates OFF|r")
        else
            TurtleAutoBalanceCompareGateText:SetText("|cff88ccffPreset Scalars Only|r")
        end
    end

    local actTag = AB.inInst and "Active" or "Current"
    if TurtleAutoBalanceCmpColMob then
        TurtleAutoBalanceCmpColMob:SetText(samePreset and "Mobs" or ("Mobs (" .. actTag .. " -> Selected)"))
    end
    if TurtleAutoBalanceCmpColBoss then
        TurtleAutoBalanceCmpColBoss:SetText(samePreset and "Bosses" or ("Bosses (" .. actTag .. " -> Selected)"))
    end

    local actMob = {
        (actP.mobHp or 1.0) * actMythicScale,
        (actP.mobDmg or 1.0) * actMythicScale,
        actP.mobMana or 1.0,
        actP.mobArmor or 1.0,
        actP.mobCC or 1.0,
        actP.mobAtk or 1.0,
        actP.mobScale or 1.0
    }
    local selMob = {
        (selP.mobHp or 1.0) * selMythicScale,
        (selP.mobDmg or 1.0) * selMythicScale,
        selP.mobMana or 1.0,
        selP.mobArmor or 1.0,
        selP.mobCC or 1.0,
        selP.mobAtk or 1.0,
        selP.mobScale or 1.0
    }
    local actBoss = {
        (actP.bossHp or 1.0) * actMythicScale,
        (actP.bossDmg or 1.0) * actMythicScale,
        actP.bossMana or 1.0,
        actP.bossArmor or 1.0,
        actP.bossCC or 1.0,
        actP.bossAtk or 1.0,
        actP.bossScale or 1.0
    }
    local selBoss = {
        (selP.bossHp or 1.0) * selMythicScale,
        (selP.bossDmg or 1.0) * selMythicScale,
        selP.bossMana or 1.0,
        selP.bossArmor or 1.0,
        selP.bossCC or 1.0,
        selP.bossAtk or 1.0,
        selP.bossScale or 1.0
    }

    for i = 1, 7 do
        local featOn = true
        if i == 6 then featOn = AB.scaleAtkSpd end
        if i == 7 then featOn = AB.scaleVisualSize end

        local mobFs = getglobal("TurtleAutoBalanceCmpMob" .. tostring(i))
        local bossFs = getglobal("TurtleAutoBalanceCmpBoss" .. tostring(i))
        if mobFs then
            mobFs:SetText(FormatCompareCell(actMob[i], selMob[i], AB.mobStatOvr[i], featOn, samePreset))
        end
        if bossFs then
            bossFs:SetText(FormatCompareCell(actBoss[i], selBoss[i], AB.bossStatOvr[i], featOn, samePreset))
        end
    end

    if TurtleAutoBalanceCmpRespawn then
        TurtleAutoBalanceCmpRespawn:SetText(
            FormatCompareCell(actP.respawn or 1.0, selP.respawn or 1.0, AB.respawnOvr, AB.scaleRespawn, samePreset) ..
            "  |cff888888(Shared instance respawn scalar)|r"
        )
    end
end

local function UpdatePresetSliderAndCard(activePreset, prefPreset)
    local total = table.getn(AB.presets)
    if total == 0 then
        return
    end

    local selected, selIdx = GetSelectedPreset()

    -- Update stepped preset slider safely using .updating guard
    local slider = TurtleAutoBalancePresetSlider
    if slider then
        slider.updating = true
        slider:SetMinMaxValues(1, math.max(1, total))
        slider:SetValueStep(1)
        slider:SetValue(selIdx)
        slider.updating = false
    end

    if TurtleAutoBalanceSliderPrevBtn then
        if selIdx > 1 then TurtleAutoBalanceSliderPrevBtn:Enable() else TurtleAutoBalanceSliderPrevBtn:Disable() end
    end
    if TurtleAutoBalanceSliderNextBtn then
        if selIdx < total then TurtleAutoBalanceSliderNextBtn:Enable() else TurtleAutoBalanceSliderNextBtn:Disable() end
    end

    -- Position and color clickable tier label buttons across the 472px slider track
    local trackLeft = 44
    local trackWidth = 472
    local inset = 12
    local visibleSlots = math.min(total, MAX_TIER_BUTTONS)
    local btnWidth = math.min(112, math.floor((trackWidth - 8) / math.max(1, visibleSlots)))
    local slotIndices = {}
    if total <= MAX_TIER_BUTTONS then
        for i = 1, total do
            slotIndices[i] = i
        end
    else
        for b = 1, MAX_TIER_BUTTONS do
            slotIndices[b] = 1 + math.floor(((b - 1) * (total - 1) / (MAX_TIER_BUTTONS - 1)) + 0.5)
        end
        local hasSel = false
        for b = 1, MAX_TIER_BUTTONS do
            if slotIndices[b] == selIdx then
                hasSel = true
                break
            end
        end
        if not hasSel then
            local bestSlot = 2
            local bestDist = total + 1
            for b = 2, MAX_TIER_BUTTONS - 1 do
                local d = math.abs(slotIndices[b] - selIdx)
                if d < bestDist then
                    bestDist = d
                    bestSlot = b
                end
            end
            slotIndices[bestSlot] = selIdx
        end
    end

    for b = 1, MAX_TIER_BUTTONS do
        local tierBtn = getglobal("TurtleAutoBalanceTierBtn" .. tostring(b))
        if tierBtn then
            local presetIdx = slotIndices[b]
            if presetIdx ~= nil and AB.presets[presetIdx] then
                local p = AB.presets[presetIdx]
                local centerX = trackLeft + math.floor(trackWidth / 2)
                if total > 1 then
                    local frac = (presetIdx - 1) / (total - 1)
                    centerX = trackLeft + inset + math.floor(frac * (trackWidth - (inset * 2)) + 0.5)
                end
                tierBtn.presetIdx = presetIdx
                tierBtn:ClearAllPoints()
                tierBtn:SetWidth(btnWidth)
                tierBtn:SetPoint("TOP", TurtleAutoBalanceFrame, "TOPLEFT", centerX, -157)

                local label = p.name
                if presetIdx == selIdx then
                    label = "[" .. p.name .. "]"
                end
                tierBtn:SetText(ColorizeText(p.colorHex6, label))
                tierBtn:Show()
            else
                tierBtn.presetIdx = nil
                tierBtn:Hide()
            end
        end
    end

    -- Render Selected Preset Card
    local card = TurtleAutoBalancePresetCard
    if not card or not selected then
        return
    end

    local cr, cg, cb = HexToRGB(selected.colorHex6)
    local isActive = (selected.id == AB.activePresetId)
    local isPref = (selected.id == AB.prefPresetId)

    if TurtleAutoBalanceCardAccent then
        TurtleAutoBalanceCardAccent:SetTexture(cr, cg, cb, 1.0)
    end

    if isActive and AB.inInst then
        card:SetBackdropColor(cr * 0.22, cg * 0.22, cb * 0.22, 0.92)
        card:SetBackdropBorderColor(cr, cg, cb, 1.0)
    else
        card:SetBackdropColor(0.08, 0.09, 0.13, 0.88)
        card:SetBackdropBorderColor(cr * 0.75, cg * 0.75, cb * 0.75, 0.90)
    end

    local dispMobHp = selected.mobHp
    local dispMobDmg = selected.mobDmg
    local dispBossHp = selected.bossHp
    local dispBossDmg = selected.bossDmg
    local rankTag = ""
    if selected.id == MYTHIC_PRESET_ID and AB.mythicSupported then
        local rScale = GetMythicRankScale(AB.selectedRank)
        dispMobHp = dispMobHp * rScale
        dispMobDmg = dispMobDmg * rScale
        dispBossHp = dispBossHp * rScale
        dispBossDmg = dispBossDmg * rScale
        rankTag = " |cffffd100[R" .. tostring(AB.selectedRank or 1) .. "]|r"
    end

    if TurtleAutoBalanceCardTitle then
        TurtleAutoBalanceCardTitle:SetText(ColorizeText(selected.colorHex6, selected.name) .. rankTag .. " |cff888888(#" .. tostring(selected.id) .. ")|r")
    end

    if TurtleAutoBalanceCardTags then
        local tags = ""
        if isActive and AB.inInst then
            tags = "|cff44ff44[ACTIVE]|r"
        elseif isActive then
            tags = "|cff88ccff[CURRENT]|r"
        else
            tags = "|cffaaaaaa[PREVIEW]|r"
        end
        if isPref then
            tags = tags .. " |cffffd100[DEFAULT]|r"
        end
        TurtleAutoBalanceCardTags:SetText(tags)
    end

    if TurtleAutoBalanceCardMobLine then
        TurtleAutoBalanceCardMobLine:SetText(
            "Mobs: |cffffffff" .. FormatMult(dispMobHp) .. " HP / " .. FormatMult(dispMobDmg) ..
            " Dmg|r  |cff88ccff(" .. FormatLevelRule(selected.mobLvlMode, selected.mobLvlVal) .. ")|r"
        )
    end

    if TurtleAutoBalanceCardBossLine then
        TurtleAutoBalanceCardBossLine:SetText(
            "Bosses: |cffffffff" .. FormatMult(dispBossHp) .. " HP / " .. FormatMult(dispBossDmg) ..
            " Dmg|r  |cff88ccff(" .. FormatLevelRule(selected.bossLvlMode, selected.bossLvlVal) .. ")|r"
        )
    end

    if TurtleAutoBalanceCardExtraLine then
        local dispXp = (selected.id <= 1) and 1.0 or selected.xp
        local dispGold = (selected.id <= 1) and 1.0 or selected.gold
        local dispDrop = (selected.id <= 1) and 1.0 or selected.dropRate
        local dispRolls = (selected.id <= 1) and 0 or selected.extraRolls
        if (AB.protoVer or 0) >= 3 then
            dispXp = selected.xp
            dispGold = selected.gold
            dispDrop = selected.dropRate
            dispRolls = selected.extraRolls
        end
        TurtleAutoBalanceCardExtraLine:SetText(
            "Rewards: XP |cffffffff" .. FormatMult(dispXp) ..
            "|r  Gold |cffffffff" .. FormatMult(dispGold) ..
            "|r  Rep |cffffffff" .. FormatMult(selected.rep) ..
            "|r  -  |cffffd100" .. FormatDropSummary(dispDrop, dispRolls) .. "|r"
        )
    end

    if TurtleAutoBalanceApplyPresetBtn then
        if not AB.presetsEnabled then
            TurtleAutoBalanceApplyPresetBtn:SetText("Disabled")
            TurtleAutoBalanceApplyPresetBtn:Disable()
        elseif AB.inInst and not AB.canChange then
            TurtleAutoBalanceApplyPresetBtn:SetText("Locked")
            TurtleAutoBalanceApplyPresetBtn:Disable()
        elseif AB.inInst then
            TurtleAutoBalanceApplyPresetBtn:SetText(isActive and "Re-Apply" or "Apply Preset")
            TurtleAutoBalanceApplyPresetBtn:Enable()
        else
            TurtleAutoBalanceApplyPresetBtn:SetText("Apply Preset")
            TurtleAutoBalanceApplyPresetBtn:Disable()
        end
    end

    if TurtleAutoBalanceSetDefaultBtn then
        if isPref then
            TurtleAutoBalanceSetDefaultBtn:SetText("*Default")
            TurtleAutoBalanceSetDefaultBtn:Disable()
        else
            TurtleAutoBalanceSetDefaultBtn:SetText("Set Default")
            TurtleAutoBalanceSetDefaultBtn:Enable()
        end
    end
end

local function UpdateLevelShiftSection()
    local shiftSlider = TurtleAutoBalanceLevelShiftSlider
    local usePresetChk = TurtleAutoBalanceUsePresetLevelCheck
    local valTxt = TurtleAutoBalanceLevelShiftValueText

    local isPresetMode = (AB.editLevelShift == nil or AB.editLevelShift == 99)
    local sliderPos = isPresetMode and 0 or math.max(-3, math.min(3, AB.editLevelShift))

    if shiftSlider then
        shiftSlider.updating = true
        shiftSlider:SetMinMaxValues(-3, 3)
        shiftSlider:SetValueStep(1)
        shiftSlider:SetValue(sliderPos)
        shiftSlider.updating = false
    end

    if usePresetChk then
        usePresetChk:SetChecked(isPresetMode and 1 or nil)
    end

    if valTxt then
        if isPresetMode then
            valTxt:SetText("|cff88ccffPreset Rule|r")
        elseif not AB.levelScalingMethod then
            valTxt:SetText("|cffffffff" .. FormatSignedInt(sliderPos) .. " (Level Shift)|r")
        elseif sliderPos == 0 then
            valTxt:SetText("|cffffffff0 (Server Defaults)|r")
        elseif sliderPos > 0 then
            valTxt:SetText("|cffffaa22+" .. tostring(sliderPos) .. " Window|r")
        else
            valTxt:SetText("|cff66ccff" .. tostring(sliderPos) .. " Window|r")
        end
    end

    if TurtleAutoBalanceApplyLevelBtn then
        if AB.inInst and AB.canChange and AB.allowCustom then
            TurtleAutoBalanceApplyLevelBtn:Enable()
        else
            TurtleAutoBalanceApplyLevelBtn:Disable()
        end
    end
end

UpdateMainUI = function()
    if not TurtleAutoBalanceFrame then
        return
    end

    EnsureSavedVars()

    if TurtleAutoBalanceAutoPopupCheck then
        TurtleAutoBalanceAutoPopupCheck:SetChecked(TurtleAutoBalanceDB.autoPopup and 1 or nil)
    end
    if TurtleAutoBalanceAutoApplyCheck then
        TurtleAutoBalanceAutoApplyCheck:SetChecked(TurtleAutoBalanceDB.autoApplyPref and 1 or nil)
    end
    if TurtleAutoBalanceShowHudCheck then
        TurtleAutoBalanceShowHudCheck:SetChecked(TurtleAutoBalanceDB.showHud and 1 or nil)
    end

    local selected = GetSelectedPreset()
    local mythicVisible = ((selected and selected.id == MYTHIC_PRESET_ID) or (AB.inInst and AB.activePresetId == MYTHIC_PRESET_ID)) and true or false
    UpdateTuningLayout(mythicVisible)

    if not TurtleAutoBalanceFrame:IsVisible() then
        return
    end

    if TurtleAutoBalanceSyncStatusText then
        if AB.serverSynced then
            TurtleAutoBalanceSyncStatusText:SetText("|cff44ff44Synced (v" .. tostring(AB.ver ~= "" and AB.ver or "3") .. ")|r")
        else
            TurtleAutoBalanceSyncStatusText:SetText("|cffffaa22Waiting for server sync...|r")
        end
    end

    local activePreset = FindPresetById(AB.activePresetId) or AB.presets[1]
    local prefPreset = FindPresetById(AB.prefPresetId) or FindPresetById(AB.defaultPresetId) or AB.presets[1]

    if TurtleAutoBalanceZoneText then
        if AB.inInst then
            local zName = (AB.mapName and AB.mapName ~= "") and AB.mapName or (GetRealZoneText and GetRealZoneText()) or "Dungeon Instance"
            TurtleAutoBalanceZoneText:SetText("|cffffd100" .. zName .. "|r  |cff999999(Map " .. tostring(AB.mapId) .. " / Inst " .. tostring(AB.instId) .. ")|r")
        else
            local zName = (GetRealZoneText and GetRealZoneText()) or "World"
            TurtleAutoBalanceZoneText:SetText("|cffaaaaaaOutside Dungeon|r  |cff777777(" .. tostring(zName) .. ")|r")
        end
    end

    if TurtleAutoBalanceActiveBadgeText then
        if activePreset then
            local prefix = AB.inInst and "Active: " or "Preview: "
            local rankSuffix = (AB.inInst and activePreset.id == MYTHIC_PRESET_ID and AB.mythicSupported) and (" R" .. tostring(AB.mythicRank or 1)) or ""
            TurtleAutoBalanceActiveBadgeText:SetText(prefix .. ColorizeText(activePreset.colorHex6, "[" .. activePreset.name .. rankSuffix .. "]"))
        else
            TurtleAutoBalanceActiveBadgeText:SetText("Active: |cffccccccUnknown|r")
        end
    end

    if TurtleAutoBalancePlayersText then
        local prefStr = prefPreset and ColorizeText(prefPreset.colorHex6, prefPreset.name) or "None"
        if AB.inInst then
            TurtleAutoBalancePlayersText:SetText("Players: |cffffffff" .. tostring(AB.players) .. "/" .. tostring(AB.maxPlayers) .. "|r (Eff: |cff66ccff" .. FormatFloat(AB.adjPlayers, 1) .. "|r)  -  Default: " .. prefStr)
        else
            TurtleAutoBalancePlayersText:SetText("Enter a dungeon/raid to scale  -  Preferred Default: " .. prefStr)
        end
    end

    if TurtleAutoBalanceLockText then
        if not AB.presetsEnabled then
            TurtleAutoBalanceLockText:SetText("|cffff4444Presets Disabled|r")
        elseif not AB.inInst then
            TurtleAutoBalanceLockText:SetText("|cff88ccffStandby|r")
        elseif AB.combatLock then
            TurtleAutoBalanceLockText:SetText("|cffff4444COMBAT LOCKED|r")
        elseif AB.bossKilled then
            TurtleAutoBalanceLockText:SetText("|cffff8800BOSS KILLED LOCK|r")
        elseif AB.canChange then
            TurtleAutoBalanceLockText:SetText("|cff44ff44Editable|r")
        else
            TurtleAutoBalanceLockText:SetText("|cffff4444Locked|r")
        end
    end

    if TurtleAutoBalanceModifiersText then
        local defDrop = (activePreset and ((AB.protoVer or 0) >= 3 or activePreset.id >= 2)) and activePreset.dropRate or 1.0
        local defRolls = (activePreset and ((AB.protoVer or 0) >= 3 or activePreset.id >= 2)) and activePreset.extraRolls or 0
        local defXp = (activePreset and ((AB.protoVer or 0) >= 3 or activePreset.id >= 2)) and activePreset.xp or 1.0
        local defGold = (activePreset and ((AB.protoVer or 0) >= 3 or activePreset.id >= 2)) and activePreset.gold or 1.0

        local effDrop = (AB.dropOvr ~= nil and AB.dropOvr >= 0) and AB.dropOvr or defDrop
        local effRolls = (AB.rollsOvr ~= nil and AB.rollsOvr >= 0) and AB.rollsOvr or defRolls
        local effXp = (AB.xpOvr ~= nil and AB.xpOvr >= 0) and AB.xpOvr or defXp
        local effGold = (AB.goldOvr ~= nil and AB.goldOvr >= 0) and AB.goldOvr or defGold
        local effRep = (AB.repOvr ~= nil and AB.repOvr >= 0) and AB.repOvr or (activePreset and activePreset.rep or 1.0)

        local mMode = (AB.mobLvlMode ~= nil and AB.mobLvlMode >= 0) and AB.mobLvlMode or (activePreset and activePreset.mobLvlMode or 0)
        local mVal = (AB.mobLvlMode ~= nil and AB.mobLvlMode >= 0) and AB.mobLvlVal or (activePreset and activePreset.mobLvlVal or 0)
        local bMode = (AB.bossLvlMode ~= nil and AB.bossLvlMode >= 0) and AB.bossLvlMode or (activePreset and activePreset.bossLvlMode or 0)
        local bVal = (AB.bossLvlMode ~= nil and AB.bossLvlMode >= 0) and AB.bossLvlVal or (activePreset and activePreset.bossLvlVal or 0)
        local shiftStr = (AB.lvlShift ~= nil and AB.lvlShift ~= 99) and (" - Shift: |cffffd100" .. FormatSignedInt(AB.lvlShift) .. "|r") or ""

        TurtleAutoBalanceModifiersText:SetText(
            "Mob: |cffffffff" .. FormatLevelRule(mMode, mVal) ..
            "|r - Boss: |cffffffff" .. FormatLevelRule(bMode, bVal) .. "|r" .. shiftStr ..
            " - Loot: |cffffffff" .. FormatDropSummary(effDrop, effRolls) ..
            "|r - XP: |cffffffff" .. FormatMult(effXp) ..
            "|r - Gold: |cffffffff" .. FormatMult(effGold) ..
            "|r - Rep: |cffffffff" .. FormatMult(effRep) .. "|r"
        )
    end

    if TurtleAutoBalancePrefSummaryText then
        if prefPreset then
            TurtleAutoBalancePrefSummaryText:SetText("Preferred Default: " .. ColorizeText(prefPreset.colorHex6, prefPreset.name))
        else
            TurtleAutoBalancePrefSummaryText:SetText("Preferred Default: None")
        end
    end
    if TurtleAutoBalanceApplyPrefBtn then
        if AB.inInst and AB.canChange and prefPreset and prefPreset.id ~= AB.activePresetId then
            TurtleAutoBalanceApplyPrefBtn:Enable()
        else
            TurtleAutoBalanceApplyPrefBtn:Disable()
        end
    end

    UpdatePresetSliderAndCard(activePreset, prefPreset)
    UpdateMythicPanel(selected, activePreset)
    UpdateComparePanel(activePreset, selected)
    UpdateLevelShiftSection()

    if TurtleAutoBalanceAckBanner and TurtleAutoBalanceAckText then
        if AB.ackOk == true then
            TurtleAutoBalanceAckBanner:SetBackdropColor(0.06, 0.22, 0.08, 0.90)
            TurtleAutoBalanceAckBanner:SetBackdropBorderColor(0.25, 0.80, 0.30, 0.90)
            TurtleAutoBalanceAckText:SetText("|cff66ff66[OK]|r " .. tostring(AB.ackMessage or ""))
        elseif AB.ackOk == false then
            TurtleAutoBalanceAckBanner:SetBackdropColor(0.28, 0.07, 0.07, 0.90)
            TurtleAutoBalanceAckBanner:SetBackdropBorderColor(0.90, 0.30, 0.25, 0.90)
            TurtleAutoBalanceAckText:SetText("|cffff6655[Notice]|r " .. tostring(AB.ackMessage or ""))
        else
            TurtleAutoBalanceAckBanner:SetBackdropColor(0.10, 0.11, 0.15, 0.85)
            TurtleAutoBalanceAckBanner:SetBackdropBorderColor(0.45, 0.45, 0.50, 0.85)
            TurtleAutoBalanceAckText:SetText("|cffffcc44" .. tostring(AB.ackMessage or "Waiting for server sync...") .. "|r")
        end
    end
end

UpdateHudUI = function()
    if not TurtleAutoBalanceHudFrame then
        return
    end
    EnsureSavedVars()
    if not TurtleAutoBalanceDB.showHud then
        TurtleAutoBalanceHudFrame:Hide()
        return
    end
    TurtleAutoBalanceHudFrame:Show()

    local activePreset = FindPresetById(AB.activePresetId) or AB.presets[1]
    local prefPreset = FindPresetById(AB.prefPresetId) or FindPresetById(AB.defaultPresetId) or AB.presets[1]
    local shownPreset = AB.inInst and activePreset or prefPreset

    local cr, cg, cb = 1.0, 0.82, 0.0
    if shownPreset then
        cr, cg, cb = HexToRGB(shownPreset.colorHex6)
    end

    if TurtleAutoBalanceHudSwatch then
        TurtleAutoBalanceHudSwatch:SetTexture(cr, cg, cb, 1.0)
    end
    TurtleAutoBalanceHudFrame:SetBackdropBorderColor(cr, cg, cb, 0.90)

    if TurtleAutoBalanceHudText then
        if AB.inInst and activePreset then
            local shiftTag = (AB.lvlShift ~= nil and AB.lvlShift ~= 99) and (" |cffffd100" .. FormatSignedInt(AB.lvlShift) .. "|r") or ""
            local rankSuffix = (activePreset.id == MYTHIC_PRESET_ID and AB.mythicSupported) and (" R" .. tostring(AB.mythicRank or 1)) or ""
            TurtleAutoBalanceHudText:SetText(
                ColorizeText(activePreset.colorHex6, activePreset.name .. rankSuffix) ..
                " |cffffffff" .. tostring(AB.players) .. "/" .. tostring(AB.maxPlayers) .. "|r" ..
                " |cff88ccff(" .. FormatFloat(AB.adjPlayers, 1) .. ")|r" .. shiftTag
            )
        elseif prefPreset then
            TurtleAutoBalanceHudText:SetText(
                "|cffaaaaaaDef:|r " .. ColorizeText(prefPreset.colorHex6, prefPreset.name)
            )
        else
            TurtleAutoBalanceHudText:SetText("|cffffd100AutoBalance|r")
        end
    end
end

-- -----------------------------------------------------------------------------
-- 6. Minimap Button (31x31 Vanilla Standard Circular Button)
-- -----------------------------------------------------------------------------
local minimapBtn = CreateFrame("Button", "TurtleAutoBalanceMinimapButton", Minimap)
minimapBtn:SetFrameStrata("MEDIUM")
minimapBtn:SetFrameLevel(8)
minimapBtn:SetWidth(31)
minimapBtn:SetHeight(31)
minimapBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
minimapBtn:RegisterForDrag("LeftButton")
minimapBtn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

local mmOverlay = minimapBtn:CreateTexture(nil, "OVERLAY")
mmOverlay:SetWidth(53)
mmOverlay:SetHeight(53)
mmOverlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
mmOverlay:SetPoint("TOPLEFT", minimapBtn, "TOPLEFT", 0, 0)

local mmIcon = minimapBtn:CreateTexture(nil, "BACKGROUND")
mmIcon:SetWidth(20)
mmIcon:SetHeight(20)
mmIcon:SetTexture("Interface\\Icons\\Trade_Engineering")
mmIcon:SetPoint("CENTER", minimapBtn, "CENTER", 0, 1)
mmIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

UpdateMinimapPosition = function()
    EnsureSavedVars()
    local pos = TurtleAutoBalanceDB.minimapPos or 200
    local angle = math.rad(pos)
    minimapBtn:ClearAllPoints()
    minimapBtn:SetPoint("CENTER", Minimap, "CENTER", 80 * math.cos(angle), 80 * math.sin(angle))
    if TurtleAutoBalanceDB.showMinimap then
        minimapBtn:Show()
    else
        minimapBtn:Hide()
    end
end

minimapBtn:SetScript("OnDragStart", function()
    this:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local scale = Minimap:GetEffectiveScale()
        local px, py = GetCursorPosition()
        px, py = px / scale, py / scale
        EnsureSavedVars()
        TurtleAutoBalanceDB.minimapPos = math.deg(math.atan2(py - my, px - mx))
        UpdateMinimapPosition()
    end)
end)

minimapBtn:SetScript("OnDragStop", function()
    this:SetScript("OnUpdate", nil)
end)

minimapBtn:SetScript("OnClick", function()
    local isShift = IsShiftKeyDown and IsShiftKeyDown()
    if arg1 == "RightButton" then
        TurtleAutoBalance_ToggleHud()
        return
    end
    if isShift and arg1 == "LeftButton" then
        EnsureSavedVars()
        if TurtleAutoBalanceFrame and TurtleAutoBalanceFrame:IsShown() then
            TurtleAutoBalance_ToggleTuning()
        else
            TurtleAutoBalanceDB.tuningOpen = true
            TurtleAutoBalance_Show()
        end
        return
    end
    TurtleAutoBalance_Toggle()
end)

minimapBtn:SetScript("OnEnter", function()
    GameTooltip:SetOwner(this, "ANCHOR_LEFT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("Turtle AutoBalance", 1.0, 0.82, 0.0)

    local activePreset = FindPresetById(AB.activePresetId) or AB.presets[1]
    local prefPreset = FindPresetById(AB.prefPresetId) or FindPresetById(AB.defaultPresetId) or AB.presets[1]

    if AB.inInst then
        local zName = (AB.mapName and AB.mapName ~= "") and AB.mapName or "Dungeon Instance"
        GameTooltip:AddDoubleLine("Instance:", zName, 0.7, 0.7, 0.7, 1.0, 1.0, 1.0)
        if activePreset then
            GameTooltip:AddDoubleLine("Active Preset:", ColorizeText(activePreset.colorHex6, activePreset.name), 0.7, 0.7, 0.7, 1, 1, 1)
        end
        GameTooltip:AddDoubleLine("Players:", tostring(AB.players) .. "/" .. tostring(AB.maxPlayers) .. " (Eff: " .. FormatFloat(AB.adjPlayers, 1) .. ")", 0.7, 0.7, 0.7, 0.4, 0.8, 1.0)
        local statusTxt = AB.canChange and "|cff44ff44Editable|r" or (AB.combatLock and "|cffff4444Combat Locked|r" or (AB.bossKilled and "|cffff8800Boss Killed|r" or "|cffff4444Locked|r"))
        GameTooltip:AddDoubleLine("Status:", statusTxt, 0.7, 0.7, 0.7, 1, 1, 1)
    else
        GameTooltip:AddDoubleLine("Location:", "Outside Dungeon", 0.7, 0.7, 0.7, 0.8, 0.8, 0.8)
        if prefPreset then
            GameTooltip:AddDoubleLine("Preferred Default:", ColorizeText(prefPreset.colorHex6, prefPreset.name), 0.7, 0.7, 0.7, 1, 1, 1)
        end
    end

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("|cffffffffLeft-Click:|r Open / Close AutoBalance Window", 0.9, 0.9, 0.9)
    GameTooltip:AddLine("|cffffffffRight-Click:|r Toggle Compact HUD Pill", 0.85, 0.85, 0.85)
    GameTooltip:AddLine("|cffffd100Shift + Left-Click:|r Toggle Live Tuning Drawer", 1.0, 0.82, 0.2)
    GameTooltip:AddLine("|cff999999Drag:|r Reposition Minimap Button", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)

minimapBtn:SetScript("OnLeave", function()
    GameTooltip:Hide()
end)

-- -----------------------------------------------------------------------------
-- 7. Comprehensive Hover Tooltips & Global UI Callbacks
-- -----------------------------------------------------------------------------
local CONTROL_TOOLTIPS = {
    close = {
        "Close AutoBalance Window",
        "Closes this window without discarding your saved preferences or active instance difficulty.",
        "Tip: Type /ab or click the minimap button anytime to reopen."
    },
    sync = {
        "Sync With Server",
        "Requests a fresh preset catalog and live instance status snapshot (players, locks, overrides) from the server.",
        "Also available via /ab sync."
    },
    status_card = {
        "Instance & Active Difficulty Status",
        "Displays your current dungeon/raid, the active preset, raw vs effective player count (including bot weights), and whether edits are currently allowed.",
        "Note: Changes inside combat are refused or deferred until combat ends, and bosses defeated can lock preset switches depending on server settings."
    },
    preset_prev = {
        "Previous Difficulty Preset",
        "Selects the easier preset tier to inspect its multipliers on the Preview Card below.",
        "Click Apply Preset or Set Default after selecting."
    },
    preset_slider = {
        "Difficulty Preset Slider",
        "Drag the handle or click a preset name below to preview Traveler (easy), Adventurer (normal Vanilla difficulty), Veteran (challenging +35% extra drop chance), Heroic (+75% extra drop chance), or any custom server slots.",
        "Previewing does not change the active instance until you click Apply Preset or Set Default."
    },
    preset_next = {
        "Next Difficulty Preset",
        "Selects the harder preset tier to inspect its multipliers on the Preview Card below.",
        "Click Apply Preset or Set Default after selecting."
    },
    apply_preset = {
        "Apply Preset Now",
        "Immediately switches the current dungeon or raid instance to the selected preset and rescales creatures live without relogging.",
        "Requires being inside a scaled instance (and party/raid leader before a boss kill when enforced by server policy)."
    },
    set_default = {
        "Set Preferred Default",
        "Saves the selected preset to your character on the server as your Preferred Default.",
        "Whenever you enter a fresh unlocked dungeon (or when 'Auto-apply preferred' is enabled), this preset will be used automatically."
    },
    use_preset_level = {
        "Use Preset Level Rule",
        "When checked, creatures follow the active difficulty preset's built-in level rule (e.g. Adventurer = Inherit, Veteran = +1/+2, Heroic = +2/+3).",
        "When unchecked, 0 uses the server level settings. Other values move the skip and scaling windows."
    },
    level_minus = {
        "Decrease Level Shift (-1)",
        "Moves both level windows down by one level (minimum -3).",
        "Click Apply Level to push the new level shift to the instance."
    },
    level_plus = {
        "Increase Level Shift (+1)",
        "Moves both level windows up by one level (maximum +3).",
        "Click Apply Level to push the new level shift to the instance."
    },
    auto_open = {
        "Auto-open on entry",
        "When checked, this AutoBalance window opens automatically the first time you step inside a scaled dungeon or raid.",
        "Uncheck if you prefer using the compact HUD pill, minimap button, or /ab quietly without popups."
    },
    auto_apply = {
        "Auto-apply preferred",
        "When checked, entering a scaled instance automatically sends a preset change request to your Preferred Default if the active preset differs and you are allowed to change it.",
        "Ideal when joining an existing instance ID that opened on Adventurer while you prefer Traveler, Veteran, or Heroic."
    },
    show_hud = {
        "Show compact HUD",
        "Toggles the small movable HUD pill showing your active/default preset, player counts, level shift, and quick - / + preset switcher.",
        "Drag the pill to move it; left-click the pill to open/close this full window."
    },
    apply_default = {
        "Apply Default Now",
        "Immediately applies your saved Preferred Default preset to the current dungeon or raid instance without needing to locate it on the slider.",
        "Enabled whenever you are inside an editable instance running a different preset than your Preferred Default."
    },
    toggle_tuning = {
        "Live Tuning & Floor/Ceiling Drawer",
        "Expands or collapses advanced per-instance overrides: separate Mob/Boss level modes, Drop/Extra Roll/XP/Gold/Rep multipliers, and Dynamic Level Floor & Ceiling.",
        "Also accessible anytime by Shift + Left-Clicking the minimap button or typing /ab tune."
    },
    toggle_compare = {
        "Preset Comparison Panel",
        "Expands or collapses a side-by-side comparison of Active vs Selected Mob/Boss multipliers, live override replacements (*OVR), and server feature gates.",
        "Values shown are preset scalars; final creature stats also include player-count and level scaling."
    },
    compare_panel = {
        "Active vs Selected Preset Comparison",
        "Compares all 7 Mob/Boss stat multipliers plus shared Respawn between your Active instance preset and the Selected preview preset.",
        "Green *OVR tags highlight fields replaced by live overrides; Gate Off indicates a server config feature gate is disabled."
    },
    mythic_panel = {
        "Mythic+ Key Rank (ID 11 Only)",
        "Rank 1 uses the base Mythic+ preset. Ranks 2-10 scale Mob and Boss Health and Damage by 1.07^(rank-1).",
        "Click a rank to preview it immediately; Apply Rank sends .ab rank only once Mythic+ is active in an instance."
    },
    apply_rank = {
        "Apply Mythic+ Rank",
        "Sends .ab rank <1..10> <mapId>:<instanceId> to scale the active Mythic+ instance.",
        "Disabled until Mythic+ (#11) is active inside an editable instance and supported by the server."
    },
    ack_banner = {
        "Server Status & Feedback Banner",
        "Shows the latest server confirmation ([OK]), rule notice ([Notice]), or lock reason (e.g. Combat Locked, Boss Killed, Leader Only).",
        "Click Sync above to refresh status manually."
    },
    tuning_panel = {
        "Live Tuning & Floor/Ceiling Overrides",
        "Fine-tune the active dungeon live without restarting the server. Use -1 (or Preset mode) on any field to keep inheriting the active preset/server default.",
        "Press Enter in any box or click Apply Overrides to apply; click Reset to Preset to clear all live overrides."
    },
    tune_mob_val = {
        "Non-Boss Level Value",
        "Numeric parameter used by the Mob Level mode button on the left. Ignored when mode is Preset or Inherit.",
        "Examples: Offset '2' adds +2 levels; Fixed '60' pins trash mobs to level 60; Player+ '1' scales trash to Player Level + 1."
    },
    tune_boss_val = {
        "Boss Level Value",
        "Numeric parameter used by the Boss Level mode button on the left (applies to bosses and rare-elites). Ignored when mode is Preset or Inherit.",
        "Examples: Offset '3' adds +3 levels; Fixed '63' pins bosses to level 63; Player+ '2' scales bosses to Player Level + 2."
    },
    tune_drop = {
        "Drop Rate & Extra Drop Chance",
        "Multiplier controlling drop probability (-1 = use preset, 0.2..5.0 server cap). 1.0 = Normal Vanilla.",
        "Values above 1.0 roll a fractional chance to add 1 extra item per kill (for example: 1.35 = +35% extra drop chance, 1.75 = +75% chance). Values below 1.0 scale down non-quest drops."
    },
    tune_rolls = {
        "Extra Guaranteed Boss Rolls",
        "Integer number of additional full boss loot table rolls (-1 = use preset, 0..5). Adventurer, Veteran, and Heroic all default to 0 here (relying on Extra Drop Chance instead).",
        "Set to 1 or higher only if you intentionally want bosses to guarantee additional full loot rolls."
    },
    tune_xp = {
        "Experience Multiplier Override",
        "Multiplies XP gained from creature kills inside the instance (-1 = use preset, e.g. 1.0 = Vanilla, 1.25 = +25% XP, 1.50 = +50% XP).",
        "Veteran defaults to 1.25x and Heroic defaults to 1.50x; Traveler and Adventurer are 1.00x."
    },
    tune_gold = {
        "Gold Multiplier Override",
        "Multiplies coin looted inside the scaled dungeon or raid (-1 = use preset, e.g. 1.0 = Vanilla, 1.25 = +25% gold, 1.50 = +50% gold).",
        "Works alongside AutoBalance reward scaling if enabled in server config."
    },
    tune_rep = {
        "Reputation Multiplier Override",
        "Multiplies positive faction reputation gains earned inside the instance (-1 = use preset, e.g. 1.25 = +25% rep, 1.50 = +50% rep).",
        "Only affects positive reputation increases; reputation losses are never amplified."
    },
    tune_floor = {
        "Dynamic Level Floor (0 to 5)",
        "Sets how many levels BELOW the highest player level dungeon creatures may scale down (-1 = server config default).",
        "Matches mod-twow-item-level-scaling's ItemScaling.Dynamic.Floor setting (0..5) so scaled drops and creature levels stay aligned."
    },
    tune_ceil = {
        "Dynamic Level Ceiling (0 to 3)",
        "Sets how many levels ABOVE the highest player level dungeon creatures may scale up (-1 = server config default).",
        "Matches mod-twow-item-level-scaling's ItemScaling.Dynamic.Ceiling setting (0..3) and the -3..+3 drop level window."
    },
    tune_apply = {
        "Apply Custom Overrides",
        "Validates all Live Tuning boxes (Mob/Boss level rules, Drop/Rolls/XP/Gold/Rep, Floor/Ceiling) plus your current Level Shift slider and applies them to the instance immediately.",
        "Creatures currently in combat finish shifting cleanly once they leave combat."
    },
    tune_reset = {
        "Reset Instance to Preset Defaults",
        "Clears ALL custom overrides (level rules, rate multipliers, Floor/Ceiling, and -3..+3 Level Shift) and restores the server default difficulty.",
        "Sends RESET immediately to the server."
    },
    tune_clear = {
        "Reset Input Fields Locally",
        "Resets the Live Tuning text boxes back to -1 / Preset inside this window only, without sending anything to the server yet.",
        "Follow with Apply Overrides or Reset to Preset to apply on the server."
    },
    hud_prev = {
        "Previous Preset",
        "Quick-cycles one tier easier (applies immediately if inside an editable instance, or updates your Preferred Default outside).",
        "Tip: Click the main HUD pill body to open the full window."
    },
    hud_next = {
        "Next Preset",
        "Quick-cycles one tier harder (applies immediately if inside an editable instance, or updates your Preferred Default outside).",
        "Tip: Click the main HUD pill body to open the full window."
    },
    stat_mob_hp = { "Mob Health Multiplier", "Preset scalar for normal creature Health (0.05..20.0, or -1 to inherit). Final HP also reflects population scaling, server floors, and level scaling." },
    stat_mob_dmg = { "Mob Damage Multiplier", "Preset scalar for normal creature Damage (0.05..20.0, or -1 to inherit). Feeds weapon stats and qualifying spell hooks." },
    stat_mob_mana = { "Mob Mana Multiplier", "Preset scalar for normal creature Mana (0.05..20.0, or -1 to inherit). Applies to creatures with base mana." },
    stat_mob_armor = { "Mob Armor Multiplier", "Preset scalar for normal creature Armor (0.05..20.0, or -1 to inherit)." },
    stat_mob_cc = { "Mob CC Duration Multiplier", "Preset scalar for crowd-control duration applied by normal creatures onto players (0.10..5.0, or -1 to inherit). Applies to newly applied non-permanent CC auras." },
    stat_mob_atk = { "Mob Attack Interval Multiplier", "Preset scalar for normal creature attack interval (0.25..3.0, or -1 to inherit). Lower values mean shorter waits (0.8x = faster attacks). Gated by server config." },
    stat_mob_scale = { "Mob Visual Scale Multiplier", "Preset scalar for normal creature model size (0.25..3.0, or -1 to inherit). Gated by server config." },
    stat_boss_hp = { "Boss Health Multiplier", "Preset scalar for boss Health (0.05..20.0, or -1 to inherit). Final HP also reflects population scaling, server floors, and level scaling." },
    stat_boss_dmg = { "Boss Damage Multiplier", "Preset scalar for boss Damage (0.05..20.0, or -1 to inherit). Feeds weapon stats and qualifying spell hooks." },
    stat_boss_mana = { "Boss Mana Multiplier", "Preset scalar for boss Mana (0.05..20.0, or -1 to inherit). Applies to bosses with base mana." },
    stat_boss_armor = { "Boss Armor Multiplier", "Preset scalar for boss Armor (0.05..20.0, or -1 to inherit)." },
    stat_boss_cc = { "Boss CC Duration Multiplier", "Preset scalar for crowd-control duration applied by bosses onto players (0.10..5.0, or -1 to inherit). Applies to newly applied non-permanent CC auras." },
    stat_boss_atk = { "Boss Attack Interval Multiplier", "Preset scalar for boss attack interval (0.25..3.0, or -1 to inherit). Lower values mean shorter waits (0.8x = faster attacks). Gated by server config." },
    stat_boss_scale = { "Boss Visual Scale Multiplier", "Preset scalar for boss model size (0.25..3.0, or -1 to inherit). Gated by server config." },
    stat_respawn = { "Instance Respawn Delay Multiplier", "Shared instance-wide respawn delay multiplier (0.10..10.0, or -1 to inherit). Updates future death timers; does not alter already-scheduled respawns. Gated by server config." },
    stats_apply = { "Apply Live Stat Overrides", "Validates all Mob, Boss, and Respawn fields and applies them atomically to the current instance while keeping XP/gold rewards independent." },
    stats_reset = { "Reset Live Stat Overrides", "Resets all Mob, Boss, and Respawn stat overrides back to -1 (inherit from active preset) without changing your preset, level rules, or reward rates." },
    diag_mapstat = { "Inspect Instance Map Stats", "Runs .ab mapstat and prints full instance scaling details (player/creature level ranges, tracked creatures, effective rates, and overrides) to chat." },
    diag_creaturestat = { "Inspect Targeted Creature", "Runs .ab creaturestat on your current target and prints its base vs scaled HP, mana, damage, armor, CC, attack speed, scale, respawn, XP, and money multipliers to chat." },
    diag_info = { "Server AutoBalance Info", "Runs .ab info and prints global AutoBalance config status (enabled state, level/reward scaling, presets, and your preferred preset) to chat." },
    diag_reset_rates = { "Reset Rate Overrides Only", "Runs .ab rates reset to clear Drop, Extra Rolls, XP, Gold, and Rep overrides back to the active preset without resetting level or stat overrides." },
    gm_getoffset = { "Get Difficulty Offset", "Runs .ab getoffset and prints the current global PlayerCountDifficultyOffset to chat." },
    gm_offset_box = { "Global Player Count Offset (-128..127)", "Enter a whole number to shift effective player count globally across all scaled instances. Requires Developer/GM rank (SEC_DEVELOPER) on the server." },
    gm_setoffset = { "Set Global Difficulty Offset (GM)", "Runs .ab setoffset <N> and schedules a refresh of all scaled instances. Server enforces SEC_DEVELOPER permission." },
    gm_reload = { "Reload Server Config (Admin)", "Runs .ab reload to reload mod-twow-autobalance.conf settings on the server. Server enforces SEC_ADMINISTRATOR permission." }
}

function TurtleAutoBalance_ShowControlTip(owner, key)
    if not owner or not GameTooltip then
        return
    end
    local tip = CONTROL_TOOLTIPS[key]
    if not tip then
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(tip[1], 1.0, 0.82, 0.0)
    if tip[2] then
        GameTooltip:AddLine(tip[2], 1.0, 1.0, 1.0, 1)
    end
    if tip[3] then
        GameTooltip:AddLine(tip[3], 0.70, 0.88, 1.0, 1)
    end
    if (key == "apply_preset" or key == "apply_default" or key == "tune_apply" or key == "apply_rank") and AB.inInst and not AB.canChange then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(GetLockReason(), 1.0, 0.35, 0.35, 1)
    elseif key == "apply_rank" and not AB.mythicSupported then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("This server did not advertise Mythic+ rank support (HELLO f[17] missing).", 1.0, 0.35, 0.35, 1)
    elseif key == "apply_rank" and not (AB.inInst and AB.activePresetId == MYTHIC_PRESET_ID) then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Apply Mythic+ (#11) to the active instance first before applying a rank.", 1.0, 0.75, 0.25, 1)
    elseif key == "tune_mob_val" then
        GameTooltip:AddLine("Current Mode: " .. (LEVEL_MODE_LABELS[AB.editMobLvlMode] or "Preset"), 1.0, 0.85, 0.2)
    elseif key == "tune_boss_val" then
        GameTooltip:AddLine("Current Mode: " .. (LEVEL_MODE_LABELS[AB.editBossLvlMode] or "Preset"), 1.0, 0.85, 0.2)
    end
    GameTooltip:Show()
end

function TurtleAutoBalance_OnTierEnter(btn)
    if not btn or not GameTooltip then
        return
    end
    local idx = btn.presetIdx or (btn.GetID and btn:GetID()) or nil
    local p = idx and AB.presets[idx] or nil
    if not p then
        return
    end
    GameTooltip:SetOwner(btn, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(ColorizeText(p.colorHex6, p.name) .. " |cff888888(#" .. tostring(p.id) .. ")|r", 1, 1, 1)
    GameTooltip:AddDoubleLine("Mobs (HP / Dmg):", FormatMult(p.mobHp) .. " / " .. FormatMult(p.mobDmg), 0.7, 0.7, 0.7, 1, 1, 1)
    GameTooltip:AddDoubleLine("Bosses (HP / Dmg):", FormatMult(p.bossHp) .. " / " .. FormatMult(p.bossDmg), 0.7, 0.7, 0.7, 1, 1, 1)
    GameTooltip:AddDoubleLine("Levels (Mob / Boss):", FormatLevelRule(p.mobLvlMode, p.mobLvlVal) .. " / " .. FormatLevelRule(p.bossLvlMode, p.bossLvlVal), 0.7, 0.7, 0.7, 0.4, 0.8, 1.0)
    GameTooltip:AddDoubleLine("XP / Gold / Rep:", FormatMult(p.xp) .. " / " .. FormatMult(p.gold) .. " / " .. FormatMult(p.rep), 0.7, 0.7, 0.7, 0.4, 1.0, 0.4)
    GameTooltip:AddDoubleLine("Loot Bonus:", FormatDropSummary(p.dropRate, p.extraRolls), 0.7, 0.7, 0.7, 1.0, 0.85, 0.2)
    GameTooltip:AddLine("Click to select this preset on the slider.", 0.7, 0.88, 1.0, 1)
    GameTooltip:Show()
end

function TurtleAutoBalance_OnLoad()
    EnsureSavedVars()
    if table.getn(AB.presets) == 0 then
        AB.presets = CloneFallbackPresets()
    end
    local _, idx = FindPresetById(AB.activePresetId)
    AB.selectedPresetIdx = idx or 1
    SafeInsert(UISpecialFrames, "TurtleAutoBalanceFrame")
    if TurtleAutoBalanceFrame then
        TurtleAutoBalanceFrame:SetBackdropColor(0.06, 0.07, 0.10, 0.95)
        TurtleAutoBalanceFrame:Hide()
    end
    PopulateTuningInputs(true)
    PopulateStatInputs(true)
end

function TurtleAutoBalance_OnHudLoad()
    EnsureSavedVars()
    if table.getn(AB.presets) == 0 then
        AB.presets = CloneFallbackPresets()
    end
    if TurtleAutoBalanceHudFrame then
        TurtleAutoBalanceHudFrame:SetBackdropColor(0.06, 0.07, 0.10, 0.90)
        if TurtleAutoBalanceDB.hudPos then
            local pos = TurtleAutoBalanceDB.hudPos
            TurtleAutoBalanceHudFrame:ClearAllPoints()
            TurtleAutoBalanceHudFrame:SetPoint(pos.point or "TOP", UIParent, pos.relPoint or "TOP", pos.x or 0, pos.y or -80)
        end
        UpdateHudUI()
    end
end

function TurtleAutoBalance_SaveHudPosition()
    if not TurtleAutoBalanceHudFrame then
        return
    end
    EnsureSavedVars()
    local point, _, relPoint, x, y = TurtleAutoBalanceHudFrame:GetPoint(1)
    if point then
        TurtleAutoBalanceDB.hudPos = {
            point = point,
            relPoint = relPoint or point,
            x = math.floor((x or 0) + 0.5),
            y = math.floor((y or 0) + 0.5)
        }
    end
end

function TurtleAutoBalance_OnShow()
    if not AB.serverSynced then
        RequestSync(false)
    end
    UpdateMainUI()
end

function TurtleAutoBalance_Show()
    if TurtleAutoBalanceFrame then
        TurtleAutoBalanceFrame:Show()
        UpdateMainUI()
    end
end

function TurtleAutoBalance_Hide()
    if TurtleAutoBalanceFrame then
        TurtleAutoBalanceFrame:Hide()
    end
end

function TurtleAutoBalance_Toggle()
    if not TurtleAutoBalanceFrame then
        return
    end
    if TurtleAutoBalanceFrame:IsShown() then
        TurtleAutoBalanceFrame:Hide()
    else
        TurtleAutoBalanceFrame:Show()
        UpdateMainUI()
    end
end

function TurtleAutoBalance_ToggleHud()
    EnsureSavedVars()
    TurtleAutoBalanceDB.showHud = not TurtleAutoBalanceDB.showHud
    UpdateHudUI()
    UpdateMainUI()
end

function TurtleAutoBalance_OnSyncClick()
    AB.ackOk = nil
    AB.ackMessage = "Syncing with server..."
    UpdateMainUI()
    RequestSync(true)
end

function TurtleAutoBalance_OnPresetSliderChanged(slider)
    if not slider or slider.updating then
        return
    end
    local idx = math.floor((slider:GetValue() or 1) + 0.5)
    local total = table.getn(AB.presets)
    if idx < 1 then idx = 1 end
    if idx > total then idx = total end
    if idx ~= AB.selectedPresetIdx then
        AB.selectedPresetIdx = idx
        UpdateMainUI()
    end
end

function TurtleAutoBalance_StepPresetSlider(delta)
    local total = table.getn(AB.presets)
    if total == 0 then
        return
    end
    local nextIdx = (AB.selectedPresetIdx or 1) + (delta or 0)
    if nextIdx < 1 then nextIdx = 1 end
    if nextIdx > total then nextIdx = total end
    AB.selectedPresetIdx = nextIdx
    UpdateMainUI()
end

function TurtleAutoBalance_SelectTier(idx)
    local total = table.getn(AB.presets)
    if idx >= 1 and idx <= total then
        AB.selectedPresetIdx = idx
        UpdateMainUI()
    end
end

function TurtleAutoBalance_OnApplySelectedPreset()
    local selected = GetSelectedPreset()
    if not selected then
        return
    end
    if not AB.inInst then
        AB.ackOk = false
        AB.ackMessage = "You must be inside a dungeon/raid to apply a preset now. Use Set Default for next entry."
        UpdateMainUI()
        return
    end
    if not AB.canChange then
        AB.ackOk = false
        AB.ackMessage = GetLockReason()
        UpdateMainUI()
        return
    end
    SendSetPreset(selected.id)
    AB.ackOk = nil
    AB.ackMessage = "Applying " .. selected.name .. " preset..."
    UpdateMainUI()
end

function TurtleAutoBalance_OnSetSelectedDefault()
    local selected = GetSelectedPreset()
    if not selected then
        return
    end
    SendPrefPreset(selected.id)
    AB.ackOk = nil
    AB.ackMessage = "Setting preferred default to " .. selected.name .. "..."
    UpdateMainUI()
    UpdateHudUI()
end

function TurtleAutoBalance_OnApplyPrefClick()
    local pref = FindPresetById(AB.prefPresetId) or FindPresetById(AB.defaultPresetId)
    if not pref then
        return
    end
    if not AB.inInst or not AB.canChange then
        AB.ackOk = false
        AB.ackMessage = GetLockReason()
        UpdateMainUI()
        return
    end
    SendSetPreset(pref.id)
    AB.ackOk = nil
    AB.ackMessage = "Applying preferred default (" .. pref.name .. ")..."
    UpdateMainUI()
end

function TurtleAutoBalance_OnCardEnter(cardFrame)
    local p = GetSelectedPreset()
    if not p or not cardFrame or not GameTooltip then
        return
    end
    local dispXp = ((AB.protoVer or 0) >= 3 or p.id >= 2) and p.xp or 1.0
    local dispGold = ((AB.protoVer or 0) >= 3 or p.id >= 2) and p.gold or 1.0
    local dispDrop = ((AB.protoVer or 0) >= 3 or p.id >= 2) and p.dropRate or 1.0
    local dispRolls = ((AB.protoVer or 0) >= 3 or p.id >= 2) and p.extraRolls or 0

    GameTooltip:SetOwner(cardFrame, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(ColorizeText(p.colorHex6, p.name) .. " |cff888888(" .. tostring(p.key) .. " #" .. tostring(p.id) .. ")|r", 1, 1, 1)
    GameTooltip:AddDoubleLine("Mob Health / Damage:", FormatMult(p.mobHp) .. " / " .. FormatMult(p.mobDmg), 0.7, 0.7, 0.7, 1, 1, 1)
    GameTooltip:AddDoubleLine("Boss Health / Damage:", FormatMult(p.bossHp) .. " / " .. FormatMult(p.bossDmg), 0.7, 0.7, 0.7, 1, 1, 1)
    GameTooltip:AddDoubleLine("Mob Level Rule:", FormatLevelRule(p.mobLvlMode, p.mobLvlVal), 0.7, 0.7, 0.7, 0.4, 0.8, 1.0)
    GameTooltip:AddDoubleLine("Boss Level Rule:", FormatLevelRule(p.bossLvlMode, p.bossLvlVal), 0.7, 0.7, 0.7, 0.4, 0.8, 1.0)
    GameTooltip:AddDoubleLine("Loot Drop Bonus:", FormatDropSummary(dispDrop, dispRolls), 0.7, 0.7, 0.7, 1.0, 0.85, 0.2)
    GameTooltip:AddDoubleLine("EXP / Gold / Rep:", FormatMult(dispXp) .. " / " .. FormatMult(dispGold) .. " / " .. FormatMult(p.rep), 0.7, 0.7, 0.7, 0.4, 1.0, 0.4)
    if AB.inInst and not AB.canChange then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(GetLockReason(), 1.0, 0.35, 0.35, 1)
    elseif not AB.inInst then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Outside dungeon: click Set Default to save your preference for next entry.", 0.7, 0.85, 1.0, 1)
    end
    GameTooltip:Show()
end

function TurtleAutoBalance_OnLevelShiftSliderChanged(slider)
    if not slider or slider.updating then
        return
    end
    local val = math.floor((slider:GetValue() or 0) + 0.5)
    if val < -3 then val = -3 end
    if val > 3 then val = 3 end
    AB.editLevelShift = val
    UpdateMainUI()
end

function TurtleAutoBalance_StepLevelShift(delta)
    local cur = (AB.editLevelShift == nil or AB.editLevelShift == 99) and 0 or AB.editLevelShift
    local nextVal = cur + (delta or 0)
    if nextVal < -3 then nextVal = -3 end
    if nextVal > 3 then nextVal = 3 end
    AB.editLevelShift = nextVal
    UpdateMainUI()
end

function TurtleAutoBalance_OnUsePresetLevelCheck(checked)
    if checked == 1 or checked == true then
        AB.editLevelShift = 99
    else
        AB.editLevelShift = 0
    end
    UpdateMainUI()
end

local function ClampNumber(val, minV, maxV, fallback)
    local n = tonumber(val)
    if n == nil then
        return fallback
    end
    if n < minV then return minV end
    if n > maxV then return maxV end
    return n
end

local function ReadFloorCeilInputs()
    local fl = -1
    if TurtleAutoBalanceFloorBox then
        local rawF = tonumber(TrimString(TurtleAutoBalanceFloorBox:GetText() or ""))
        if rawF ~= nil and rawF >= 0 then
            fl = math.floor(ClampNumber(rawF, 0, 5, 0) + 0.5)
        end
    end
    local ce = -1
    if TurtleAutoBalanceCeilBox then
        local rawC = tonumber(TrimString(TurtleAutoBalanceCeilBox:GetText() or ""))
        if rawC ~= nil and rawC >= 0 then
            ce = math.floor(ClampNumber(rawC, 0, 3, 0) + 0.5)
        end
    end
    return fl, ce
end

function TurtleAutoBalance_ApplyLevelShift()
    if not AB.allowCustom then
        AB.ackOk = false
        AB.ackMessage = "Custom level tuning is disabled for this character."
        UpdateMainUI()
        return
    end
    if not AB.inInst or not AB.canChange then
        AB.ackOk = false
        AB.ackMessage = GetLockReason()
        UpdateMainUI()
        return
    end
    local shiftVal = (AB.editLevelShift ~= nil) and AB.editLevelShift or 99
    local fl, ce = ReadFloorCeilInputs()
    SendLevelShift(shiftVal, fl, ce)
    AB.ackOk = nil
    if shiftVal == 99 then
        AB.ackMessage = "Applying preset creature level rule..."
    else
        AB.ackMessage = "Applying level window shift (" .. FormatSignedInt(shiftVal) .. ")..."
    end
    UpdateMainUI()
end

function TurtleAutoBalance_ShowLevelShiftTip(owner)
    if not owner or not GameTooltip then
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("Creature Level Shift (-3 to +3)", 1, 0.82, 0)
    if AB.levelScalingMethod == "hybrid" then
        GameTooltip:AddLine("Hybrid uses the average eligible player level. The server can include bots by weight.", 0.7, 0.88, 1.0, 1)
    elseif AB.levelScalingMethod == "dynamic" then
        GameTooltip:AddLine("Dynamic uses the highest player level and preserves creature level differences.", 0.7, 0.88, 1.0, 1)
    end
    if AB.levelScalingMethod then
        GameTooltip:AddLine("0 uses the configured level windows. Each step moves both windows by one level. Live Floor and Ceiling overrides still apply.", 1, 1, 1, 1)
    else
        GameTooltip:AddLine("This server has not advertised level windows. The slider uses the server's existing level-shift behavior.", 1, 1, 1, 1)
    end
    GameTooltip:AddLine("Set mob and boss level modes to Preset in Live Tuning to let this shift control both.", 0.7, 0.88, 1.0, 1)
    GameTooltip:Show()
end

function TurtleAutoBalance_OnPresetLeave()
    if GameTooltip then
        GameTooltip:Hide()
    end
end

function TurtleAutoBalance_OnCheckAutoPopup(checked)
    EnsureSavedVars()
    TurtleAutoBalanceDB.autoPopup = (checked == 1 or checked == true)
end

function TurtleAutoBalance_OnCheckAutoApply(checked)
    EnsureSavedVars()
    TurtleAutoBalanceDB.autoApplyPref = (checked == 1 or checked == true)
end

function TurtleAutoBalance_OnCheckShowHud(checked)
    EnsureSavedVars()
    TurtleAutoBalanceDB.showHud = (checked == 1 or checked == true)
    UpdateHudUI()
end

function TurtleAutoBalance_ToggleTuning()
    EnsureSavedVars()
    TurtleAutoBalanceDB.tuningOpen = not TurtleAutoBalanceDB.tuningOpen
    if TurtleAutoBalanceDB.tuningOpen then
        TurtleAutoBalanceDB.compareOpen = false
    end
    UpdateMainUI()
end

function TurtleAutoBalance_ToggleCompare()
    EnsureSavedVars()
    TurtleAutoBalanceDB.compareOpen = not TurtleAutoBalanceDB.compareOpen
    if TurtleAutoBalanceDB.compareOpen then
        TurtleAutoBalanceDB.tuningOpen = false
    end
    UpdateMainUI()
end

function TurtleAutoBalance_SelectMythicRank(rank)
    if not AB.mythicSupported then
        return
    end
    local r = ParseInt(rank, 1)
    local maxR = math.max(1, AB.mythicMaxRank or MAX_MYTHIC_RANK)
    if r < 1 then r = 1 end
    if r > maxR then r = maxR end
    AB.selectedRank = r
    UpdateMainUI()
end

function TurtleAutoBalance_ApplyMythicRank()
    if not AB.mythicSupported then
        AB.ackOk = false
        AB.ackMessage = "Server does not support Mythic+ rank scaling."
        UpdateMainUI()
        return
    end
    if not AB.inInst or AB.activePresetId ~= MYTHIC_PRESET_ID then
        AB.ackOk = false
        AB.ackMessage = "Apply Mythic+ (#11) to an active instance before applying a rank."
        UpdateMainUI()
        return
    end
    if not AB.canChange then
        AB.ackOk = false
        AB.ackMessage = GetLockReason()
        UpdateMainUI()
        return
    end
    local r = ParseInt(AB.selectedRank, 1)
    SendSetRank(r)
    AB.ackOk = nil
    AB.ackMessage = "Applying Mythic+ Rank " .. tostring(r) .. " (" .. FormatMult(GetMythicRankScale(r)) .. " HP/Dmg)..."
    UpdateMainUI()
end

function TurtleAutoBalance_OnRankBtnEnter(btn)
    if not btn or not GameTooltip then
        return
    end
    local r = btn.GetID and btn:GetID() or 1
    local scale = GetMythicRankScale(r)
    GameTooltip:SetOwner(btn, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("Mythic+ Rank " .. tostring(r), 0.78, 0.45, 1.0)
    if not AB.mythicSupported then
        GameTooltip:AddLine("Unsupported on this server (HELLO f[17] missing).", 1.0, 0.35, 0.35, 1)
    else
        GameTooltip:AddDoubleLine("HP & Damage Scale:", FormatMult(scale), 0.7, 0.7, 0.7, 1.0, 0.85, 0.2)
        if r == 1 then
            GameTooltip:AddLine("Rank 1 uses the base Mythic+ preset with no extra rank multiplier.", 1, 1, 1, 1)
        else
            GameTooltip:AddLine("Scales Mythic+ mob & boss HP/Damage by 1.07^(" .. tostring(r - 1) .. ").", 1, 1, 1, 1)
        end
        if AB.inInst and AB.activePresetId == MYTHIC_PRESET_ID then
            GameTooltip:AddLine("Click to preview, then click Apply Rank to send .ab rank.", 0.7, 0.88, 1.0, 1)
        else
            GameTooltip:AddLine("Click to preview now; Apply Mythic+ (#11) first to send .ab rank.", 0.7, 0.88, 1.0, 1)
        end
    end
    GameTooltip:Show()
end

function TurtleAutoBalance_CycleMobLevelMode()
    local cur = (AB.editMobLvlMode ~= nil) and AB.editMobLvlMode or -1
    local nextMode = cur + 1
    if nextMode > 3 then
        nextMode = -1
    end
    AB.editMobLvlMode = nextMode
    if TurtleAutoBalanceMobLvlModeBtn then
        TurtleAutoBalanceMobLvlModeBtn:SetText(LEVEL_MODE_LABELS[nextMode] or "Preset")
    end
    if GameTooltip and GameTooltip:IsOwned(TurtleAutoBalanceMobLvlModeBtn) then
        TurtleAutoBalance_ShowLevelModeTip(TurtleAutoBalanceMobLvlModeBtn, false)
    end
end

function TurtleAutoBalance_CycleBossLevelMode()
    local cur = (AB.editBossLvlMode ~= nil) and AB.editBossLvlMode or -1
    local nextMode = cur + 1
    if nextMode > 3 then
        nextMode = -1
    end
    AB.editBossLvlMode = nextMode
    if TurtleAutoBalanceBossLvlModeBtn then
        TurtleAutoBalanceBossLvlModeBtn:SetText(LEVEL_MODE_LABELS[nextMode] or "Preset")
    end
    if GameTooltip and GameTooltip:IsOwned(TurtleAutoBalanceBossLvlModeBtn) then
        TurtleAutoBalance_ShowLevelModeTip(TurtleAutoBalanceBossLvlModeBtn, true)
    end
end

function TurtleAutoBalance_ShowLevelModeTip(btn, isBoss)
    if not btn or not GameTooltip then
        return
    end
    local m = isBoss and ((AB.editBossLvlMode ~= nil) and AB.editBossLvlMode or -1) or ((AB.editMobLvlMode ~= nil) and AB.editMobLvlMode or -1)
    GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine((isBoss and "Boss" or "Mob") .. " Level Mode: " .. (LEVEL_MODE_LABELS[m] or "Preset"), 1, 0.82, 0)
    GameTooltip:AddLine(LEVEL_MODE_TIPS[m] or "", 1, 1, 1, 1)
    GameTooltip:AddLine("Click to cycle: Preset -> Inherit -> Offset -> Fixed -> Player+", 0.7, 0.85, 1.0, 1)
    GameTooltip:Show()
end

local function ReadRateInput(editBox, minV, maxV)
    if not editBox then
        return -1
    end
    local raw = TrimString(editBox:GetText() or "")
    local n = tonumber(raw)
    if n == nil then
        return -1
    end
    if n < 0 then
        return -1
    end
    if n < minV then n = minV end
    if n > maxV then n = maxV end
    return n
end

function TurtleAutoBalance_ApplyTune()
    if not AB.allowCustom then
        AB.ackOk = false
        AB.ackMessage = "Custom tuning is disabled by server configuration (allowCustom=0)."
        UpdateMainUI()
        return
    end
    if not AB.inInst or not AB.canChange then
        AB.ackOk = false
        AB.ackMessage = GetLockReason()
        UpdateMainUI()
        return
    end

    local mobMode = (AB.editMobLvlMode ~= nil) and AB.editMobLvlMode or -1
    local bossMode = (AB.editBossLvlMode ~= nil) and AB.editBossLvlMode or -1
    local maxLvl = math.max(65, AB.maxLevel or 65)
    local mobVal = (mobMode == -1) and 0 or math.floor(ClampNumber(TurtleAutoBalanceMobLvlValBox and TurtleAutoBalanceMobLvlValBox:GetText(), -10, maxLvl, 0) + 0.5)
    local bossVal = (bossMode == -1) and 0 or math.floor(ClampNumber(TurtleAutoBalanceBossLvlValBox and TurtleAutoBalanceBossLvlValBox:GetText(), -10, maxLvl, 0) + 0.5)

    local dropOvr = ReadRateInput(TurtleAutoBalanceDropBox, 0.1, AB.maxDropRate or 5)
    local rollsOvr = ReadRateInput(TurtleAutoBalanceRollsBox, 0, AB.maxExtraRolls or 5)
    if rollsOvr >= 0 then
        rollsOvr = math.floor(rollsOvr + 0.5)
    end
    local maxReward = AB.maxRewardMultiplier or 10
    local xpOvr = ReadRateInput(TurtleAutoBalanceXpBox, 0.1, maxReward)
    local goldOvr = ReadRateInput(TurtleAutoBalanceGoldBox, 0.1, maxReward)
    local repOvr = ReadRateInput(TurtleAutoBalanceRepBox, 0.1, maxReward)
    local fl, ce = ReadFloorCeilInputs()
    local ls = (AB.editLevelShift ~= nil) and AB.editLevelShift or 99

    local boxes = {
        TurtleAutoBalanceMobLvlValBox,
        TurtleAutoBalanceBossLvlValBox,
        TurtleAutoBalanceDropBox,
        TurtleAutoBalanceRollsBox,
        TurtleAutoBalanceXpBox,
        TurtleAutoBalanceGoldBox,
        TurtleAutoBalanceRepBox,
        TurtleAutoBalanceFloorBox,
        TurtleAutoBalanceCeilBox
    }
    for i = 1, table.getn(boxes) do
        if boxes[i] then boxes[i]:ClearFocus() end
    end

    SendTune(mobMode, mobVal, bossMode, bossVal, dropOvr, rollsOvr, xpOvr, goldOvr, repOvr, ls, fl, ce)
    AB.ackOk = nil
    AB.ackMessage = "Applying custom live tuning & floor/ceiling overrides..."
    UpdateMainUI()
end

function TurtleAutoBalance_ResetTune()
    if not AB.inInst or not AB.canChange then
        AB.ackOk = false
        AB.ackMessage = GetLockReason()
        UpdateMainUI()
        return
    end
    PopulateTuningInputs(true)
    PopulateStatInputs(true)
    SendResetTune()
    AB.ackOk = nil
    AB.ackMessage = "Resetting overrides back to preset defaults..."
    UpdateMainUI()
end

function TurtleAutoBalance_ClearTuneInputs()
    PopulateTuningInputs(true)
    PopulateStatInputs(true)
    UpdateMainUI()
end

local function ReadStatInputStrict(box, label)
    if not box then
        return "-1", true
    end
    local raw = TrimString(box:GetText() or "")
    local lower = string.lower(raw)
    if raw == "" or lower == "-1" or lower == "inherit" or lower == "preset" then
        return "-1", true
    end
    local num = tonumber(raw)
    if num == nil then
        return nil, false, label .. " must be a number or -1 to inherit."
    end
    if num < 0 then
        return "-1", true
    end
    return string.format("%.2f", num), true
end

local function ClearAllStatBoxFocus()
    for i = 1, 7 do
        local mBox = getglobal(STAT_BOX_NAMES.mob[i])
        local bBox = getglobal(STAT_BOX_NAMES.boss[i])
        if mBox then mBox:ClearFocus() end
        if bBox then bBox:ClearFocus() end
    end
    if TurtleAutoBalanceRespawnBox then
        TurtleAutoBalanceRespawnBox:ClearFocus()
    end
end

function TurtleAutoBalance_ApplyStats()
    if not AB.statsCap then
        AB.ackOk = false
        AB.ackMessage = "Server does not support live mob/boss stat overrides."
        UpdateMainUI()
        return
    end
    if not AB.allowCustom then
        AB.ackOk = false
        AB.ackMessage = "Custom tuning is disabled by server configuration (allowCustom=0)."
        UpdateMainUI()
        return
    end
    if not AB.inInst or not AB.canChange or not AB.canTuneStats then
        AB.ackOk = false
        AB.ackMessage = GetLockReason()
        UpdateMainUI()
        return
    end

    local mobLabels = { "Mob Health", "Mob Damage", "Mob Mana", "Mob Armor", "Mob CC", "Mob Atk Interval", "Mob Scale" }
    local bossLabels = { "Boss Health", "Boss Damage", "Boss Mana", "Boss Armor", "Boss CC", "Boss Atk Interval", "Boss Scale" }
    local mobOut = {}
    local bossOut = {}

    for i = 1, 7 do
        local mVal, mOk, mErr = ReadStatInputStrict(getglobal(STAT_BOX_NAMES.mob[i]), mobLabels[i])
        if not mOk then
            AB.ackOk = false
            AB.ackMessage = mErr
            UpdateMainUI()
            return
        end
        local bVal, bOk, bErr = ReadStatInputStrict(getglobal(STAT_BOX_NAMES.boss[i]), bossLabels[i])
        if not bOk then
            AB.ackOk = false
            AB.ackMessage = bErr
            UpdateMainUI()
            return
        end
        mobOut[i] = mVal
        bossOut[i] = bVal
    end

    local rVal, rOk, rErr = ReadStatInputStrict(TurtleAutoBalanceRespawnBox, "Respawn Delay")
    if not rOk then
        AB.ackOk = false
        AB.ackMessage = rErr
        UpdateMainUI()
        return
    end

    ClearAllStatBoxFocus()
    SendStats(mobOut, bossOut, rVal, AB.mapId, AB.instId)
    AB.ackOk = nil
    AB.ackMessage = "Applying live mob & boss stat overrides..."
    UpdateMainUI()
end

function TurtleAutoBalance_ResetStats()
    if not AB.statsCap then
        AB.ackOk = false
        AB.ackMessage = "Server does not support live mob/boss stat overrides."
        UpdateMainUI()
        return
    end
    if not AB.allowCustom then
        AB.ackOk = false
        AB.ackMessage = "Custom tuning is disabled by server configuration (allowCustom=0)."
        UpdateMainUI()
        return
    end
    if not AB.inInst or not AB.canChange or not AB.canTuneStats then
        AB.ackOk = false
        AB.ackMessage = GetLockReason()
        UpdateMainUI()
        return
    end

    ClearAllStatBoxFocus()
    SendResetStats(AB.mapId, AB.instId)
    AB.ackOk = nil
    AB.ackMessage = "Resetting mob & boss stat overrides to preset defaults..."
    UpdateMainUI()
end

function TurtleAutoBalance_RunMapStat()
    SendSilentAB("mapstat", nil)
    AB.ackOk = true
    AB.ackMessage = "Requested instance map stats (.ab mapstat) - see chat."
    UpdateMainUI()
end

function TurtleAutoBalance_RunCreatureStat()
    if UnitExists and not UnitExists("target") then
        AB.ackOk = false
        AB.ackMessage = "Select a creature target first to inspect its AutoBalance stats."
        UpdateMainUI()
        return
    end
    SendSilentAB("creaturestat", nil)
    AB.ackOk = true
    AB.ackMessage = "Requested target creature stats (.ab creaturestat) - see chat."
    UpdateMainUI()
end

function TurtleAutoBalance_RunServerInfo()
    SendSilentAB("info", nil)
    AB.ackOk = true
    AB.ackMessage = "Requested server AutoBalance info (.ab info) - see chat."
    UpdateMainUI()
end

function TurtleAutoBalance_ResetRates()
    if not AB.allowCustom then
        AB.ackOk = false
        AB.ackMessage = "Custom tuning is disabled by server configuration (allowCustom=0)."
        UpdateMainUI()
        return
    end
    if not AB.inInst or not AB.canChange then
        AB.ackOk = false
        AB.ackMessage = GetLockReason()
        UpdateMainUI()
        return
    end
    SendSilentAB("rates reset", "TUNE")
    AB.ackOk = nil
    AB.ackMessage = "Resetting rate overrides back to preset defaults..."
    UpdateMainUI()
end

function TurtleAutoBalance_RunGetOffset()
    SendSilentAB("getoffset", nil)
    AB.ackOk = true
    AB.ackMessage = "Requested PlayerCountDifficultyOffset (.ab getoffset) - see chat."
    UpdateMainUI()
end

function TurtleAutoBalance_RunSetOffset()
    local raw = TurtleAutoBalanceOffsetBox and TrimString(TurtleAutoBalanceOffsetBox:GetText() or "") or ""
    local num = tonumber(raw)
    if num == nil or math.floor(num) ~= num or num < -128 or num > 127 then
        AB.ackOk = false
        AB.ackMessage = "Offset must be a whole number from -128 to 127."
        UpdateMainUI()
        return
    end
    if TurtleAutoBalanceOffsetBox then
        TurtleAutoBalanceOffsetBox:ClearFocus()
    end
    SendSilentAB("setoffset " .. tostring(num), nil)
    AB.ackOk = true
    AB.ackMessage = "Sent .ab setoffset " .. tostring(num) .. " (see chat for server response)."
    UpdateMainUI()
end

function TurtleAutoBalance_RunReloadConfig()
    SendSilentAB("reload", nil)
    AB.ackOk = true
    AB.ackMessage = "Sent .ab reload (see chat for server response)."
    UpdateMainUI()
end

function TurtleAutoBalance_HudCycle(delta)
    local total = table.getn(AB.presets)
    if total == 0 then
        return
    end
    local currentId = AB.inInst and AB.activePresetId or AB.prefPresetId
    local _, idx = FindPresetById(currentId)
    if not idx then
        idx = 1
    end
    local nextIdx = idx + (delta or 1)
    if nextIdx < 1 then nextIdx = total end
    if nextIdx > total then nextIdx = 1 end
    local targetPreset = AB.presets[nextIdx]
    if not targetPreset then
        return
    end

    if AB.inInst then
        if not AB.canChange then
            AB.ackOk = false
            AB.ackMessage = GetLockReason()
            DEFAULT_CHAT_FRAME:AddMessage("|cffffaa22[AutoBalance]|r " .. AB.ackMessage)
            UpdateMainUI()
            return
        end
        SendSetPreset(targetPreset.id)
    else
        AB.prefPresetId = targetPreset.id
        SendPrefPreset(targetPreset.id)
        UpdateHudUI()
        UpdateMainUI()
    end
end

function TurtleAutoBalance_HudOnEnter(frameObj)
    if not GameTooltip or not frameObj then
        return
    end
    GameTooltip:SetOwner(frameObj, "ANCHOR_BOTTOM")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("Turtle AutoBalance HUD", 1.0, 0.82, 0.0)
    local activePreset = FindPresetById(AB.activePresetId) or AB.presets[1]
    local prefPreset = FindPresetById(AB.prefPresetId) or AB.presets[1]
    if AB.inInst and activePreset then
        local dispDrop = ((AB.protoVer or 0) >= 3 or activePreset.id >= 2) and activePreset.dropRate or 1.0
        local dispRolls = ((AB.protoVer or 0) >= 3 or activePreset.id >= 2) and activePreset.extraRolls or 0
        local effDrop = (AB.dropOvr ~= nil and AB.dropOvr >= 0) and AB.dropOvr or dispDrop
        local effRolls = (AB.rollsOvr ~= nil and AB.rollsOvr >= 0) and AB.rollsOvr or dispRolls
        GameTooltip:AddDoubleLine("Zone:", (AB.mapName ~= "" and AB.mapName or "Instance"), 0.7, 0.7, 0.7, 1, 1, 1)
        GameTooltip:AddDoubleLine("Active Preset:", ColorizeText(activePreset.colorHex6, activePreset.name), 0.7, 0.7, 0.7, 1, 1, 1)
        GameTooltip:AddDoubleLine("Players / Eff:", tostring(AB.players) .. "/" .. tostring(AB.maxPlayers) .. " (" .. FormatFloat(AB.adjPlayers, 1) .. ")", 0.7, 0.7, 0.7, 0.4, 0.8, 1.0)
        local shiftDisp = (AB.lvlShift ~= nil and AB.lvlShift ~= 99) and FormatSignedInt(AB.lvlShift) or "Preset"
        GameTooltip:AddDoubleLine("Level Shift:", shiftDisp, 0.7, 0.7, 0.7, 1, 0.85, 0.2)
        GameTooltip:AddDoubleLine("Loot Bonus:", FormatDropSummary(effDrop, effRolls), 0.7, 0.7, 0.7, 0.4, 1.0, 0.4)
    else
        GameTooltip:AddLine("Outside Dungeon", 0.8, 0.8, 0.8)
        if prefPreset then
            GameTooltip:AddDoubleLine("Preferred Default:", ColorizeText(prefPreset.colorHex6, prefPreset.name), 0.7, 0.7, 0.7, 1, 1, 1)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("|cffffffffClick:|r Open / Close AutoBalance Window", 0.9, 0.9, 0.9)
    GameTooltip:AddLine("|cffffffff- / + Buttons:|r Cycle Preset", 0.85, 0.85, 0.85)
    GameTooltip:AddLine("|cff999999Drag:|r Move HUD Pill", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

-- -----------------------------------------------------------------------------
-- 8. Event Listener & Delayed Initialization Sync
-- -----------------------------------------------------------------------------
local initSyncFrame = CreateFrame("Frame")
local initElapsed = 0

initSyncFrame:SetScript("OnUpdate", function()
    if AB.initDone then
        this:SetScript("OnUpdate", nil)
        return
    end
    initElapsed = initElapsed + (arg1 or 0.05)
    if initElapsed >= 1.5 then
        local pName = UnitName and UnitName("player")
        if pName and pName ~= "" and pName ~= "Unknown" then
            AB.initDone = true
            this:SetScript("OnUpdate", nil)
            if not AB.serverSynced then
                RequestSync(false)
            end
        end
    end
end)

local eventFrame = CreateFrame("Frame", "TurtleAutoBalanceEventFrame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("VARIABLES_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("CHAT_MSG_ADDON")

eventFrame:SetScript("OnEvent", function()
    if event == "ADDON_LOADED" then
        if arg1 == "Turtle_AutoBalance" then
            EnsureSavedVars()
            if table.getn(AB.presets) == 0 then
                AB.presets = CloneFallbackPresets()
            end
            UpdateMinimapPosition()
            UpdateHudUI()
        end
    elseif event == "VARIABLES_LOADED" then
        EnsureSavedVars()
        UpdateMinimapPosition()
        TurtleAutoBalance_OnHudLoad()
        UpdateMainUI()
    elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        EnsureSavedVars()
        UpdateMinimapPosition()
        UpdateHudUI()
        if AB.initDone then
            RequestSync(false)
        end
    elseif event == "CHAT_MSG_ADDON" then
        if arg1 == ADDON_PREFIX and type(arg2) == "string" then
            HandleAddonMessage(arg2)
        end
    end
end)

-- -----------------------------------------------------------------------------
-- 9. Slash Commands (/abui, /autobalance, /ab)
-- -----------------------------------------------------------------------------
SLASH_TURTLEAUTOBALANCE1 = "/abui"
SLASH_TURTLEAUTOBALANCE2 = "/autobalance"
SLASH_TURTLEAUTOBALANCE3 = "/ab"

SlashCmdList["TURTLEAUTOBALANCE"] = function(msg)
    local raw = TrimString(msg or "")
    if raw == "" then
        TurtleAutoBalance_Toggle()
        return
    end

    local tokens = SplitString(raw, " ")
    local cmd = string.lower(tokens[1] or "")

    if cmd == "show" or cmd == "open" then
        TurtleAutoBalance_Show()
    elseif cmd == "hide" or cmd == "close" then
        TurtleAutoBalance_Hide()
    elseif cmd == "sync" or cmd == "refresh" then
        RequestSync(true)
        DEFAULT_CHAT_FRAME:AddMessage("|cff44ccff[AutoBalance]|r Sync requested from server.")
    elseif cmd == "reset" then
        TurtleAutoBalance_ResetTune()
        DEFAULT_CHAT_FRAME:AddMessage("|cff44ccff[AutoBalance]|r Reset overrides requested.")
    elseif cmd == "hud" then
        TurtleAutoBalance_ToggleHud()
        DEFAULT_CHAT_FRAME:AddMessage("|cff44ccff[AutoBalance]|r HUD pill " .. (TurtleAutoBalanceDB.showHud and "shown" or "hidden") .. ".")
    elseif cmd == "tune" then
        EnsureSavedVars()
        TurtleAutoBalanceDB.tuningOpen = true
        TurtleAutoBalanceDB.compareOpen = false
        TurtleAutoBalance_Show()
    elseif cmd == "compare" then
        EnsureSavedVars()
        TurtleAutoBalanceDB.compareOpen = true
        TurtleAutoBalanceDB.tuningOpen = false
        TurtleAutoBalance_Show()
    elseif cmd == "rank" then
        local rankArg = TrimString(string.sub(raw, string.len(tokens[1]) + 1))
        local r = tonumber(rankArg)
        local maxR = (AB.mythicSupported and AB.mythicMaxRank >= 1) and AB.mythicMaxRank or MAX_MYTHIC_RANK
        if not AB.mythicSupported then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff6655[AutoBalance]|r Mythic+ rank scaling is not supported by this server.")
            return
        end
        if r == nil or math.floor(r) ~= r or r < 1 or r > maxR then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff6655[AutoBalance]|r Usage: /ab rank <1.." .. tostring(maxR) .. ">")
            return
        end
        AB.selectedRank = r
        if not AB.inInst or AB.activePresetId ~= MYTHIC_PRESET_ID then
            UpdateMainUI()
            DEFAULT_CHAT_FRAME:AddMessage("|cff44ccff[AutoBalance]|r Previewing Mythic+ Rank " .. tostring(r) .. ". Apply Mythic+ (#11) inside an instance first to send .ab rank.")
            return
        end
        if not AB.canChange then
            DEFAULT_CHAT_FRAME:AddMessage("|cffffaa22[AutoBalance]|r " .. GetLockReason())
            return
        end
        SendSetRank(r)
        UpdateMainUI()
        DEFAULT_CHAT_FRAME:AddMessage("|cff44ccff[AutoBalance]|r Applying Mythic+ Rank " .. tostring(r) .. ".")
    elseif cmd == "minimap" then
        EnsureSavedVars()
        TurtleAutoBalanceDB.showMinimap = not TurtleAutoBalanceDB.showMinimap
        UpdateMinimapPosition()
        DEFAULT_CHAT_FRAME:AddMessage("|cff44ccff[AutoBalance]|r Minimap button " .. (TurtleAutoBalanceDB.showMinimap and "shown" or "hidden") .. ".")
    elseif cmd == "preset" then
        local targetArg = TrimString(string.sub(raw, string.len(tokens[1]) + 1))
        if targetArg == "" or string.lower(targetArg) == "list" then
            DEFAULT_CHAT_FRAME:AddMessage("|cff44ccff[AutoBalance]|r Synced presets: " .. FormatAvailablePresetsHint())
            SendSilentAB("preset list", nil)
            return
        end
        local preset, pIdx = FindPresetByKeyOrName(targetArg)
        if not preset then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff6655[AutoBalance]|r Unknown preset '" .. tostring(targetArg) .. "'. Available: " .. FormatAvailablePresetsHint())
            return
        end
        AB.selectedPresetIdx = pIdx
        if AB.inInst then
            if not AB.canChange then
                DEFAULT_CHAT_FRAME:AddMessage("|cffffaa22[AutoBalance]|r " .. GetLockReason())
                return
            end
            SendSetPreset(preset.id)
            DEFAULT_CHAT_FRAME:AddMessage("|cff44ccff[AutoBalance]|r Applying preset " .. ColorizeText(preset.colorHex6, preset.name) .. ".")
        else
            SendPrefPreset(preset.id)
            UpdateHudUI()
            UpdateMainUI()
            DEFAULT_CHAT_FRAME:AddMessage("|cff44ccff[AutoBalance]|r Setting preferred default to " .. ColorizeText(preset.colorHex6, preset.name) .. ".")
        end
    elseif cmd == "pref" then
        local targetArg = TrimString(string.sub(raw, string.len(tokens[1]) + 1))
        if targetArg == "" or string.lower(targetArg) == "list" then
            SendSilentAB("pref", nil)
            return
        end
        local preset, pIdx = FindPresetByKeyOrName(targetArg)
        if not preset then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff6655[AutoBalance]|r Unknown preset '" .. tostring(targetArg) .. "'. Available: " .. FormatAvailablePresetsHint())
            return
        end
        AB.selectedPresetIdx = pIdx
        SendPrefPreset(preset.id)
        UpdateHudUI()
        UpdateMainUI()
        DEFAULT_CHAT_FRAME:AddMessage("|cff44ccff[AutoBalance]|r Setting preferred default to " .. ColorizeText(preset.colorHex6, preset.name) .. ".")
    elseif cmd == "mapstat" or cmd == "map" then
        TurtleAutoBalance_RunMapStat()
    elseif cmd == "creaturestat" or cmd == "creature" or cmd == "target" then
        TurtleAutoBalance_RunCreatureStat()
    elseif cmd == "info" or cmd == "status" then
        TurtleAutoBalance_RunServerInfo()
    elseif cmd == "getoffset" then
        TurtleAutoBalance_RunGetOffset()
    elseif cmd == "setoffset" then
        local offsetArg = TrimString(string.sub(raw, string.len(tokens[1]) + 1))
        local num = tonumber(offsetArg)
        if num == nil or math.floor(num) ~= num or num < -128 or num > 127 then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff6655[AutoBalance]|r Usage: /ab setoffset <-128..127>")
            return
        end
        SendSilentAB("setoffset " .. tostring(num), nil)
    elseif cmd == "reload" then
        TurtleAutoBalance_RunReloadConfig()
    elseif cmd == "levelshift" then
        local shiftArg = TrimString(string.sub(raw, string.len(tokens[1]) + 1))
        if shiftArg == "" then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff6655[AutoBalance]|r Usage: /ab levelshift <-3..+3|preset>")
            return
        end
        local lowerShift = string.lower(shiftArg)
        local shiftVal = 99
        if lowerShift ~= "preset" and lowerShift ~= "unset" and lowerShift ~= "reset" then
            local n = tonumber(shiftArg)
            if n == nil or math.floor(n) ~= n or (n ~= 99 and (n < -3 or n > 3)) then
                DEFAULT_CHAT_FRAME:AddMessage("|cffff6655[AutoBalance]|r Invalid level shift. Use -3..+3 or 'preset'.")
                return
            end
            shiftVal = n
        end
        if not AB.inInst or not AB.canChange then
            DEFAULT_CHAT_FRAME:AddMessage("|cffffaa22[AutoBalance]|r " .. GetLockReason())
            return
        end
        local fl, ce = ReadFloorCeilInputs()
        SendLevelShift(shiftVal, fl, ce)
    elseif cmd == "rates" then
        local restArgs = TrimString(string.sub(raw, string.len(tokens[1]) + 1))
        if restArgs == "" then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff6655[AutoBalance]|r Usage: /ab rates <drop|rolls|xp|gold|rep|reset> [value]")
            return
        end
        SendSilentAB("rates " .. restArgs, "TUNE")
    elseif cmd == "level" then
        local restArgs = TrimString(string.sub(raw, string.len(tokens[1]) + 1))
        if restArgs == "" then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff6655[AutoBalance]|r Usage: /ab level <mob|boss> <inherit|offset|fixed|player|preset> [value]")
            return
        end
        SendSilentAB("level " .. restArgs, "TUNE")
    elseif cmd == "stats" then
        local restArgs = string.lower(TrimString(string.sub(raw, string.len(tokens[1]) + 1)))
        if restArgs == "" or restArgs == "show" then
            SendSilentAB("stats show", nil)
        else
            DEFAULT_CHAT_FRAME:AddMessage("|cffff6655[AutoBalance]|r Use /ab tune for live stat boxes, or /ab stats show for chat readout.")
        end
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cff44ccff[Turtle AutoBalance]|r /ab [show | hide | sync | reset | preset <id|key|list> | pref <id|key> | levelshift <-3..3|preset> | rates <...> | level <...> | stats [show] | mapstat | target | info | hud | tune | minimap | getoffset | setoffset <N> | reload]")
    end
end
