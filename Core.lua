local addonName, addon = ...

addon.name = addonName
addon.eventFrame = CreateFrame("Frame")
addon.runtime = {
    pendingAlertsByKey = {},
    lastAlertAtByKey = {},
    nearbyPresenceExpiresAtByKey = {},
    debug = false,
    nameplateUnitNameByToken = {},
}

addon.nearbyScanIntervalSec = 1.5
addon.nearbyWatchWindowSec = 20
addon.nearbyWarnCooldownSec = 60

local strtrim = strtrim or function(value)
    local text = tostring(value or "")
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end
local strlower = strlower or string.lower
local time = time
local pureRequire = assert(
    addon and addon.Pure and addon.Pure.Require,
    "Core.lua: addon.Pure.Require is required"
)
local pure = pureRequire(addon, "Core.lua")

local reportCategoryAlias = {
    bot = "botter",
    botter = "botter",
    mafia = "mafia",
    ninja = "ninja",
    ninjalooter = "ninja",
    ["ninja-looter"] = "ninja",
    ["ninja-looting"] = "ninja",
    disruption = "ninja",
    service = "service",
    services = "service",
    potty = "potty",
    ["potty-mouth"] = "potty",
    language = "potty",
    foul = "foul",
    ["foul-name"] = "foul",
    name = "foul",
}

local categorySourcePolicy = {
    potty = "chat_only",
    service = "chat_only",
    botter = "unit_only",
    mafia = "unit_only",
    ninja = "unit_only",
}

local function safeRegisterEvent(self, frame, eventName)
    self:DebugPrint("register event: " .. tostring(eventName))

    local ok, err = pcall(frame.RegisterEvent, frame, eventName)
    if not ok then
        self:DebugPrint("register failed: " .. tostring(eventName) .. " err=" .. tostring(err))
    end

    return ok
end

function addon.NormalizeName(_, rawName)
    return pure.NormalizeName(rawName)
end

function addon.Now(_)
    return time()
end

function addon.CanAccessValue(_, value)
    return pure.CanAccessValue(value)
end

function addon.Print(_, message)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99WotP|r " .. tostring(message))
end

function addon:IsDebugEnabled()
    return self.runtime and self.runtime.debug == true
end

function addon:DebugPrint(message)
    if not self:IsDebugEnabled() then
        return
    end
    self:Print("[debug] " .. tostring(message))
end

function addon:HasNearbyPendingReports()
    local watch = self:GetWatch()
    local pending = self.runtime.pendingAlertsByKey
    local now = self:Now()
    local nearbyWindow = self.nearbyWatchWindowSec or 20

    for index = 1, watch.count do
        local key = watch.keyByIndex[index]
        if key and pending[key] and watch.reportedByLocalIndex[index] ~= true then
            local lastSeenAt = watch.lastSeenAtByIndex[index] or 0
            if lastSeenAt > 0 and (now - lastSeenAt) <= nearbyWindow then
                return true
            end
        end
    end

    return false
end

function addon:RefreshAlertState()
    local hasNearbyPending = self:HasNearbyPendingReports()

    if self.SetMinimapAlert then
        self:SetMinimapAlert(hasNearbyPending)
    end

    if self.RefreshUI then
        self:RefreshUI()
    end
end

function addon:TriggerAlert(key, displayName, isNearbyEntry)
    if not key then
        return
    end

    self.runtime.pendingAlertsByKey = self.runtime.pendingAlertsByKey or {}
    self.runtime.lastAlertAtByKey = self.runtime.lastAlertAtByKey or {}

    self.runtime.pendingAlertsByKey[key] = true
    self:RefreshAlertState()

    if isNearbyEntry ~= true then
        return
    end

    local settings = self:GetSettings()
    if not settings.visibleWarnings then
        return
    end

    local now = self:Now()
    local cooldown = self.nearbyWarnCooldownSec or 60
    local last = self.runtime.lastAlertAtByKey[key] or 0
    if (now - last) < cooldown then
        return
    end
    self.runtime.lastAlertAtByKey[key] = now

    local text = string.format("Watchlist match detected: %s", displayName or key)
    UIErrorsFrame:AddMessage(text, 1.0, 0.15, 0.15, 2.5)

    if settings.loudWarnings and RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, text, ChatTypeInfo["RAID_WARNING"])
    end
end

local function normalizeSeenSourceType(sourceType)
    return pure.NormalizeSeenSourceType(sourceType)
end

local function sourceAllowedForCategory(category, sourceType)
    return pure.SourceAllowedForCategory(categorySourcePolicy, category, sourceType)
end

local function sourceAllowedForEntry(owner, watch, index, sourceType)
    local categories = owner:GetEntryCategories(index, watch)
    local hasRestrictedPolicy = false

    for i = 1, #categories do
        local category = categories[i]
        if categorySourcePolicy[category] then
            hasRestrictedPolicy = true
        end

        if sourceAllowedForCategory(category, sourceType) then
            return true
        end
    end

    if hasRestrictedPolicy then
        return false
    end

    return true
end

function addon:EvaluateSeenName(rawName, sourceType)
    local pretty, key = self:NormalizeName(rawName)
    if not key then
        return
    end

    local index = self:GetIndexByKey(key)
    if not index then
        return
    end

    local watch = self:GetWatch()
    local normalizedSourceType = normalizeSeenSourceType(sourceType)

    if not sourceAllowedForEntry(self, watch, index, normalizedSourceType) then
        return
    end

    self.runtime = self.runtime or {}
    self.runtime.nearbyPresenceExpiresAtByKey = self.runtime.nearbyPresenceExpiresAtByKey or {}

    local now = self:Now()
    local nearbyWindow = self.nearbyWatchWindowSec or 20
    local expiresAt = self.runtime.nearbyPresenceExpiresAtByKey[key] or 0
    local wasNearby = expiresAt > now
    self.runtime.nearbyPresenceExpiresAtByKey[key] = now + nearbyWindow

    self:MarkSeenByIndex(index)
    if not self:IsReportedByIndex(index) then
        self:TriggerAlert(key, pretty, not wasNearby)
    end
end

function addon.GetSecondaryNameSeparator(_)
    local getBuildInfo = _G and _G.GetBuildInfo
    if type(getBuildInfo) == "function" then
        local ok, _, _, _, interfaceNumber = pcall(getBuildInfo)
        if ok then
            local n = tonumber(interfaceNumber)
            if n and n <= 20000 then
                return " "
            end
        end
    end
    return "-"
end

function addon.GetLocalPlayerName(self)
    if not UnitName then
        return nil
    end

    local name, secondPart = UnitName("player")
    if not name or name == "" then
        return nil
    end

    if secondPart and secondPart ~= "" then
        return name .. self:GetSecondaryNameSeparator() .. secondPart
    end

    return name
end

function addon.GetUnitPlayerName(self, unitToken)
    if not unitToken or not UnitExists(unitToken) then
        return nil
    end

    if not UnitIsPlayer(unitToken) then
        return nil
    end

    if UnitIsUnit(unitToken, "player") then
        return nil
    end

    local name, realm = UnitName(unitToken)
    if not name or name == "" then
        return nil
    end

    if realm and realm ~= "" then
        return name .. self:GetSecondaryNameSeparator() .. realm
    end

    return name
end

function addon:HandleUnit(unitToken)
    local fullName = self:GetUnitPlayerName(unitToken)
    if not fullName then
        return
    end

    if type(unitToken) == "string" and unitToken:find("^nameplate", 1) then
        self.runtime.nameplateUnitNameByToken[unitToken] = fullName
    end

    self:EvaluateSeenName(fullName, "unit")
end

function addon:PLAYER_TARGET_CHANGED()
    self:HandleUnit("target")
    if self.RefreshUI then
        self:RefreshUI()
    end
end

function addon:UPDATE_MOUSEOVER_UNIT()
    self:HandleUnit("mouseover")
end

function addon:NAME_PLATE_UNIT_ADDED(unitToken)
    self:HandleUnit(unitToken)
end

function addon:NAME_PLATE_UNIT_REMOVED(unitToken)
    local cached = self.runtime.nameplateUnitNameByToken[unitToken]
    if cached then
        self:EvaluateSeenName(cached, "unit")
        self.runtime.nameplateUnitNameByToken[unitToken] = nil
    end
end

function addon:UNIT_NAME_UPDATE(unitToken)
    self:HandleUnit(unitToken)
end

function addon:UNIT_SPELLCAST_START(unitToken)
    self:HandleUnit(unitToken)
end

function addon:UNIT_SPELLCAST_SUCCEEDED(unitToken)
    self:HandleUnit(unitToken)
end

function addon:UNIT_SPELLCAST_CHANNEL_START(unitToken)
    self:HandleUnit(unitToken)
end

function addon:GROUP_ROSTER_UPDATE()
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            self:HandleUnit("raid" .. i)
        end
    elseif IsInGroup() then
        for i = 1, GetNumSubgroupMembers() do
            self:HandleUnit("party" .. i)
        end
    end
end

function addon:ScanNearbyPlayers()
    self:HandleUnit("target")
    self:HandleUnit("focus")
    self:HandleUnit("mouseover")

    for i = 1, 40 do
        self:HandleUnit("nameplate" .. i)
    end
end

function addon:StartNearbyScanner()
    if C_Timer and C_Timer.NewTicker then
        self.nearbyTicker = C_Timer.NewTicker(self.nearbyScanIntervalSec, function()
            addon:ScanNearbyPlayers()
        end)
        return
    end

    local elapsed = 0
    self.eventFrame:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + (dt or 0)
        if elapsed < addon.nearbyScanIntervalSec then
            return
        end
        elapsed = 0
        addon:ScanNearbyPlayers()
    end)
end

local function handleChatAuthor(self, author)
    if not author or author == "" then
        return
    end
    self:EvaluateSeenName(author, "chat")
end

function addon:CHAT_MSG_SAY(_, author)
    handleChatAuthor(self, author)
end

function addon:CHAT_MSG_YELL(_, author)
    handleChatAuthor(self, author)
end

function addon:CHAT_MSG_WHISPER(_, author)
    handleChatAuthor(self, author)
end

function addon:CHAT_MSG_WHISPER_INFORM(_, author)
    handleChatAuthor(self, author)
end

function addon:CHAT_MSG_PARTY(_, author)
    handleChatAuthor(self, author)
end

function addon:CHAT_MSG_PARTY_LEADER(_, author)
    handleChatAuthor(self, author)
end

function addon:CHAT_MSG_RAID(_, author)
    handleChatAuthor(self, author)
end

function addon:CHAT_MSG_RAID_LEADER(_, author)
    handleChatAuthor(self, author)
end

function addon:CHAT_MSG_GUILD(_, author)
    handleChatAuthor(self, author)
end


function addon:RegisterRuntimeEvents()
    local events = {
        "PLAYER_TARGET_CHANGED",
        "UPDATE_MOUSEOVER_UNIT",
        "NAME_PLATE_UNIT_ADDED",
        "NAME_PLATE_UNIT_REMOVED",
        "UNIT_NAME_UPDATE",
        "UNIT_SPELLCAST_START",
        "UNIT_SPELLCAST_SUCCEEDED",
        "UNIT_SPELLCAST_CHANNEL_START",
        "GROUP_ROSTER_UPDATE",
        "CHAT_MSG_SAY",
        "CHAT_MSG_YELL",
        "CHAT_MSG_WHISPER",
        "CHAT_MSG_WHISPER_INFORM",
        "CHAT_MSG_PARTY",
        "CHAT_MSG_PARTY_LEADER",
        "CHAT_MSG_RAID",
        "CHAT_MSG_RAID_LEADER",
        "CHAT_MSG_GUILD",
        "REPORT_PLAYER_RESULT",
    }

    for i = 1, #events do
        safeRegisterEvent(self, self.eventFrame, events[i])
    end
end

function addon.NormalizeReportCategory(_, rawCategory)
    if not rawCategory or rawCategory == "" then
        return nil
    end

    local key = strlower(strtrim(rawCategory))
    return reportCategoryAlias[key]
end

function addon:RunAddSlash(rest)
    local categoryToken, remainder = (rest or ""):match("^(%S+)%s*(.*)$")
    local category = self:NormalizeReportCategory(categoryToken)

    if not category then
        self:Print("Usage: /wotp add bot|mafia|ninja|service|potty|foul [@mouseover|@target|@focus|Full Name] [-- optional note]")
        return
    end

    local rawTail = strtrim(remainder or "")
    local subjectSpecifier = nil
    local note = nil

    if rawTail ~= "" then
        local delimStart, delimEnd = rawTail:find(" %-%- ", 1, true)
        if delimStart then
            subjectSpecifier = strtrim(rawTail:sub(1, delimStart - 1))
            note = strtrim(rawTail:sub(delimEnd + 1))
            if note == "" then
                note = nil
            end
        else
            subjectSpecifier = rawTail
        end

        if subjectSpecifier == "" then
            subjectSpecifier = nil
        end
    end

    self:AddWatchOnly(subjectSpecifier, category, note)
end

function addon:RegisterSlashCommands()
    SLASH_WILLOFTHEPEOPLE1 = "/wotp"
    SLASH_WILLOFTHEPEOPLE2 = "/will"

    SlashCmdList["WILLOFTHEPEOPLE"] = function(msg)
        local input = strtrim(msg or "")
        if input == "" or input == "show" then
            self:ToggleMainWindow()
            return
        end

        local root, rest = input:match("^(%S+)%s*(.*)$")
        root = strlower(root or "")

        if root == "hide" then
            if self.ui and self.ui.mainFrame then
                self.ui.mainFrame:Hide()
            end
            return
        end

        if root == "add" then
            self:RunAddSlash(rest)
            return
        end

        if root == "options" or root == "config" then
            self:OpenOptionsPanel()
            return
        end

        if root == "debug" then
            local mode = strlower(strtrim(rest or ""))
            if mode == "on" then
                self.runtime.debug = true
                self:Print("Debug logging: ON")
            elseif mode == "off" then
                self.runtime.debug = false
                self:Print("Debug logging: OFF")
            else
                self:Print("Debug logging is " .. (self.runtime.debug and "ON" or "OFF") .. ". Use /wotp debug on|off")
            end
            return
        end

        if root == "help" then
            self:Print("Commands: /wotp, /wotp show, /wotp hide, /wotp options, /wotp debug on|off, /wotp add bot|mafia|ninja|service|potty|foul [@mouseover|@target|@focus|Full Name] [-- optional note], /wotp help")
            return
        end

        self:Print("Unknown command. Use /wotp help")
    end
end

function addon:ADDON_LOADED(loadedAddonName)
    if loadedAddonName == addonName then
        self:InitDB()
        return
    end

    if loadedAddonName == "Blizzard_ReportFrame" or loadedAddonName == "Blizzard_ReportFrameShared" then
        if self.TryHookReportFrame then
            self:TryHookReportFrame()
        end
    end
end

local function runInitStep(self, name, fn)
    self:DebugPrint("startup: begin " .. name)
    local ok, err = pcall(fn, self)
    if ok then
        self:DebugPrint("startup: done  " .. name)
    else
        self:Print("[startup] " .. name .. " failed: " .. tostring(err))
    end
end

function addon:PLAYER_LOGIN()
    if InCombatLockdown then
        local ok, inCombat = pcall(InCombatLockdown)
        if ok then
            self:DebugPrint("startup: InCombatLockdown=" .. tostring(inCombat))
        end
    end

    runInitStep(self, "InitTemplates", self.InitTemplates)
    runInitStep(self, "InitComm", self.InitComm)
    runInitStep(self, "InitReport", self.InitReport)
    runInitStep(self, "InitMinimap", self.InitMinimap)
    runInitStep(self, "InitUI", self.InitUI)

    runInitStep(self, "RegisterRuntimeEvents", self.RegisterRuntimeEvents)
    runInitStep(self, "RegisterSlashCommands", self.RegisterSlashCommands)
    runInitStep(self, "AutoSyncTrustedPlayers", self.AutoSyncTrustedPlayers)
    runInitStep(self, "StartNearbyScanner", self.StartNearbyScanner)
    runInitStep(self, "ScanNearbyPlayers", self.ScanNearbyPlayers)
    runInitStep(self, "RefreshAlertState", self.RefreshAlertState)
end

addon.eventFrame:SetScript("OnEvent", function(_, event, ...)
    local handler = addon[event]
    if handler then
        handler(addon, ...)
    end
end)

addon.eventFrame:RegisterEvent("ADDON_LOADED")
addon.eventFrame:RegisterEvent("PLAYER_LOGIN")
