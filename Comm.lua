local _, addon = ...

local PREFIX = "WOTP1"
local SEP = "\031"

local CMD_ADD = "ADD"
local CMD_SYNC_HELLO = "SYNC_HELLO"
local CMD_SYNC_VERSION = "SYNC_VER"
local CMD_SYNC_PULL = "SYNC_PULL"
local CMD_SYNC_META = "SYNC_META"
local CMD_SYNC_ROW = "SYNC_ROW"
local CMD_SYNC_DONE = "SYNC_DONE"

local pureRequire = assert(
    addon and addon.Pure and addon.Pure.Require,
    "Comm.lua: addon.Pure.Require is required"
)
local pure = pureRequire(addon, "Comm.lua")

local function getLocalPlayerName(self)
    if self.GetLocalPlayerName then
        local full = self:GetLocalPlayerName()
        if full and full ~= "" then
            return full
        end
    end

    local name = UnitName and UnitName("player") or nil
    return name
end

local function getNameKey(self, rawName)
    if self and self.NormalizeName then
        local _, key = self:NormalizeName(rawName)
        if key then
            return key
        end
    end

    local name = tostring(rawName or "")
    name = name:lower():gsub("[%s%-]+", "")
    if name == "" then
        return nil
    end
    return name
end

local function normalizeTargetName(self, rawName)
    local text = tostring(rawName or "")
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then
        return nil, nil
    end

    if self and self.NormalizeName then
        local pretty, key = self:NormalizeName(text)
        if key then
            return pretty, key
        end
    end

    return text, getNameKey(self, text)
end

local function cleanField(value, maxLen)
    return pure.CleanPayloadField(value, maxLen, SEP)
end

local function normalizePayloadInt(value)
    return pure.NormalizeNonNegativeInt(value)
end

local function splitPayload(payload)
    return pure.SplitPayload(payload or "", SEP)
end

local function encodePayloadForWire(message)
    local raw = tostring(message or "")
    return pure.CompressWirePayload(raw)
end

local function decodePayloadFromWire(payload)
    local raw = tostring(payload or "")
    local ok, decoded = pure.DecompressWirePayload(raw)
    if ok then
        return true, decoded
    end

    return false, nil
end

local function sendAddon(prefix, message, channel, target)
    local wirePayload = encodePayloadForWire(message)

    if C_ChatInfo and C_ChatInfo.SendAddonMessage then
        C_ChatInfo.SendAddonMessage(prefix, wirePayload, channel, target)
    elseif SendAddonMessage then
        SendAddonMessage(prefix, wirePayload, channel, target)
    end
end

local function registerPrefix(prefix)
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(prefix)
    elseif RegisterAddonMessagePrefix then
        RegisterAddonMessagePrefix(prefix)
    end
end

local function getWatchVersion(self)
    if self.GetWatchVersion then
        return normalizePayloadInt(self:GetWatchVersion())
    end

    if self.Now then
        return normalizePayloadInt(self:Now())
    end

    return 0
end

local function rememberPeerWatchVersion(self, rawName, rawVersion)
    if self.RememberPeerWatchVersion then
        self:RememberPeerWatchVersion(rawName, rawVersion)
    end
end

local function getRememberedPeerWatchVersion(self, rawName)
    if self.GetRememberedPeerWatchVersion then
        return normalizePayloadInt(self:GetRememberedPeerWatchVersion(rawName))
    end

    return 0
end

local function getNowTs(self)
    if self and self.Now then
        return normalizePayloadInt(self:Now())
    end

    if time then
        return normalizePayloadInt(time())
    end

    return 0
end

local function extractSystemNotFoundTargetName(message)
    local text = tostring(message or "")
    if text == "" then
        return nil
    end

    local pattern = _G and _G.ERR_CHAT_PLAYER_NOT_FOUND_S
    if type(pattern) ~= "string" or pattern == "" then
        return nil
    end

    local markerPos = string.find(pattern, "%s", 1, true)
    if not markerPos then
        return nil
    end

    local prefix = string.sub(pattern, 1, markerPos - 1)
    local suffix = string.sub(pattern, markerPos + 2)

    if string.sub(text, 1, #prefix) ~= prefix then
        return nil
    end

    if #suffix > 0 and string.sub(text, #text - #suffix + 1) ~= suffix then
        return nil
    end

    if #text < (#prefix + #suffix) then
        return nil
    end

    local endPos = #text - #suffix
    local captured = string.sub(text, #prefix + 1, endPos)
    if captured == "" then
        return nil
    end

    return captured
end

local function installSyncSystemErrorFilter(self)
    self.runtime = self.runtime or {}
    if self.runtime.syncSystemFilterInstalled then
        return
    end

    local addFilter = _G and _G.ChatFrame_AddMessageEventFilter
    if type(addFilter) ~= "function" then
        return
    end

    addFilter("CHAT_MSG_SYSTEM", function(_, _, message)
        local runtime = addon and addon.runtime
        if not runtime then
            return false
        end

        local untilTs = normalizePayloadInt(runtime.suppressSyncSystemErrorsUntil)
        local nowTs = getNowTs(addon)
        if untilTs <= 0 or nowTs > untilTs then
            runtime.suppressSyncSystemErrorsUntil = 0
            runtime.suppressSyncSystemErrorByTargetKey = {}
            return false
        end

        local targetName = extractSystemNotFoundTargetName(message)
        if not targetName then
            return false
        end

        local targetKey = getNameKey(addon, targetName)
        if not targetKey then
            return false
        end

        runtime.suppressSyncSystemErrorByTargetKey = runtime.suppressSyncSystemErrorByTargetKey or {}
        return runtime.suppressSyncSystemErrorByTargetKey[targetKey] == true
    end)

    self.runtime.syncSystemFilterInstalled = true
end

local function armSyncSystemErrorSuppression(self, rawTargetName)
    local _, targetKey = normalizeTargetName(self, rawTargetName)
    if not targetKey then
        return
    end

    self.runtime = self.runtime or {}
    self.runtime.suppressSyncSystemErrorByTargetKey = self.runtime.suppressSyncSystemErrorByTargetKey or {}

    local nowTs = getNowTs(self)
    local untilTs = normalizePayloadInt(self.runtime.suppressSyncSystemErrorsUntil)
    if untilTs > 0 and nowTs > untilTs then
        self.runtime.suppressSyncSystemErrorByTargetKey = {}
    end

    self.runtime.suppressSyncSystemErrorByTargetKey[targetKey] = true

    local holdForSec = 6
    local nextUntil = nowTs + holdForSec
    if nextUntil > untilTs then
        self.runtime.suppressSyncSystemErrorsUntil = nextUntil
    end

    installSyncSystemErrorFilter(self)
end

local function shouldThrottleBackSyncRequest(self, peerKey)
    self.runtime = self.runtime or {}
    self.runtime.syncBackRequestAtByPeerKey = self.runtime.syncBackRequestAtByPeerKey or {}

    local nowTs = getNowTs(self)
    local last = normalizePayloadInt(self.runtime.syncBackRequestAtByPeerKey[peerKey])
    local cooldown = 10

    if last > 0 and nowTs > 0 and (nowTs - last) < cooldown then
        return true
    end

    self.runtime.syncBackRequestAtByPeerKey[peerKey] = nowTs
    return false
end

local function nextSyncSnapshotId(self)
    self.runtime = self.runtime or {}
    self.runtime.syncSnapshotSequence = normalizePayloadInt(self.runtime.syncSnapshotSequence) + 1

    return tostring(getWatchVersion(self)) .. "-" .. tostring(self.runtime.syncSnapshotSequence)
end

function addon:InitComm()
    registerPrefix(PREFIX)
    self.eventFrame:RegisterEvent("CHAT_MSG_ADDON")
    installSyncSystemErrorFilter(self)
end

function addon:SerializeWatchFields(index)
    local watch = self:GetWatch()

    local reportedAt = normalizePayloadInt(watch.reportedAtByIndex and watch.reportedAtByIndex[index])
    local reportCount = normalizePayloadInt(watch.reportCountByIndex and watch.reportCountByIndex[index])

    local categoryMask
    if self.GetCategoryMaskFromInput then
        categoryMask = self:GetCategoryMaskFromInput(watch.categoryMaskByIndex and watch.categoryMaskByIndex[index])
        if categoryMask <= 0 then
            categoryMask = self:GetCategoryMaskFromInput(watch.categoryByIndex and watch.categoryByIndex[index])
        end
    else
        categoryMask = normalizePayloadInt(watch.categoryMaskByIndex and watch.categoryMaskByIndex[index])
    end

    local primaryCategory = watch.categoryByIndex and watch.categoryByIndex[index] or nil
    if (not primaryCategory or primaryCategory == "") and self.GetPrimaryCategoryFromMask then
        primaryCategory = self:GetPrimaryCategoryFromMask(categoryMask, "botter")
    end

    return {
        cleanField(watch.nameByIndex[index], 25),
        cleanField(primaryCategory or "botter", 16),
        cleanField(watch.noteByIndex[index], 120),
        cleanField(reportedAt, 16),
        cleanField(reportCount, 8),
        cleanField(categoryMask, 16),
    }
end

function addon:SerializeWatchEntry(index)
    local fields = self:SerializeWatchFields(index)
    local payload = {
        CMD_ADD,
        fields[1],
        fields[2],
        fields[3],
        fields[4],
        fields[5],
        fields[6],
    }

    return table.concat(payload, SEP)
end

function addon:BroadcastWatchByIndex(index)
    local settings = self:GetSettings()
    local payload = self:SerializeWatchEntry(index)

    if settings.shareGuild and IsInGuild() then
        sendAddon(PREFIX, payload, "GUILD")
    end

    if settings.shareRaid and IsInRaid() then
        sendAddon(PREFIX, payload, "RAID")
    elseif settings.shareParty and IsInGroup() then
        sendAddon(PREFIX, payload, "PARTY")
    end

    if settings.shareTrusted then
        local trusted = self:GetTrustedDisplayNames()
        for i = 1, #trusted do
            local name = trusted[i]
            local player = getLocalPlayerName(self)
            local nameKey = getNameKey(self, name)
            local playerKey = getNameKey(self, player)
            if name and nameKey and playerKey and nameKey ~= playerKey then
                sendAddon(PREFIX, payload, "WHISPER", name)
            end
        end
    end
end

local function parseWatchFields(fields, offset)
    return pure.ParseWatchFields(fields, offset)
end

function addon:SendWatchListToTrusted(rawName)
    local pretty, key = normalizeTargetName(self, rawName)
    if not key then
        return false, 0, nil, "invalid"
    end

    if not self:IsTrustedPlayer(pretty) then
        return false, 0, pretty, "not_trusted"
    end

    local playerKey = getNameKey(self, getLocalPlayerName(self))
    if playerKey and playerKey == key then
        return false, 0, pretty, "self"
    end

    local watch = self:GetWatch()
    local ordered = self.GetOrderedIndices and self:GetOrderedIndices() or nil
    local rowIndices = {}

    if type(ordered) == "table" and #ordered > 0 then
        for i = 1, #ordered do
            local index = ordered[i]
            if type(index) == "number" and index >= 1 and index <= (watch.count or 0) then
                rowIndices[#rowIndices + 1] = index
            end
        end
    else
        for index = 1, (watch.count or 0) do
            rowIndices[#rowIndices + 1] = index
        end
    end

    local version = getWatchVersion(self)
    local snapshotId = nextSyncSnapshotId(self)

    armSyncSystemErrorSuppression(self, pretty)

    local snapshotRows = {}
    for i = 1, #rowIndices do
        local fields = self:SerializeWatchFields(rowIndices[i])
        snapshotRows[#snapshotRows + 1] = {
            fields[1],
            fields[2],
            fields[3],
            fields[4],
            fields[5],
            fields[6],
        }
    end

    local rowCount = #snapshotRows

    sendAddon(PREFIX, table.concat({
        CMD_SYNC_META,
        cleanField(snapshotId, 48),
        cleanField(version, 16),
        cleanField(rowCount, 8),
    }, SEP), "WHISPER", pretty)

    for i = 1, rowCount do
        local fields = snapshotRows[i]
        sendAddon(PREFIX, table.concat({
            CMD_SYNC_ROW,
            cleanField(snapshotId, 48),
            fields[1],
            fields[2],
            fields[3],
            fields[4],
            fields[5],
            fields[6],
        }, SEP), "WHISPER", pretty)
    end

    sendAddon(PREFIX, table.concat({
        CMD_SYNC_DONE,
        cleanField(snapshotId, 48),
        cleanField(version, 16),
        cleanField(rowCount, 8),
    }, SEP), "WHISPER", pretty)

    return true, rowCount, pretty
end

function addon:SendSyncHelloToTrusted(rawName)
    local pretty, key = normalizeTargetName(self, rawName)
    if not key then
        return false, nil, "invalid"
    end

    if not self:IsTrustedPlayer(pretty) then
        return false, pretty, "not_trusted"
    end

    local playerKey = getNameKey(self, getLocalPlayerName(self))
    if playerKey and playerKey == key then
        return false, pretty, "self"
    end

    local version = getWatchVersion(self)
    armSyncSystemErrorSuppression(self, pretty)
    sendAddon(PREFIX, table.concat({
        CMD_SYNC_HELLO,
        cleanField(version, 16),
    }, SEP), "WHISPER", pretty)

    return true, pretty
end

function addon:RequestWatchListFromTrusted(rawName, opts)
    local pretty, key = normalizeTargetName(self, rawName)
    if not key then
        return false, nil, "invalid"
    end

    if not self:IsTrustedPlayer(pretty) then
        return false, pretty, "not_trusted"
    end

    local playerKey = getNameKey(self, getLocalPlayerName(self))
    if playerKey and playerKey == key then
        return false, pretty, "self"
    end

    local version = getWatchVersion(self)
    armSyncSystemErrorSuppression(self, pretty)
    sendAddon(PREFIX, table.concat({
        CMD_SYNC_PULL,
        cleanField(version, 16),
    }, SEP), "WHISPER", pretty)

    if type(opts) == "table" and opts.rememberPeerVersion == true then
        rememberPeerWatchVersion(self, pretty, opts.peerVersion or 0)
    end

    return true, pretty
end

function addon:SyncTrustedPlayer(rawName)
    local ok, pretty, errCode = self:SendSyncHelloToTrusted(rawName)
    if not ok then
        return false, 0, pretty, errCode
    end

    return true, 0, pretty
end

function addon:AutoSyncTrustedPlayers()
    local settings = self:GetSettings()
    if not settings or settings.shareTrusted ~= true then
        return 0
    end

    local trusted = self.GetTrustedDisplayNames and self:GetTrustedDisplayNames() or {}
    local sent = 0

    for i = 1, #trusted do
        local ok = self:SendSyncHelloToTrusted(trusted[i])
        if ok then
            sent = sent + 1
        end
    end

    if sent > 0 and self.DebugPrint then
        self:DebugPrint("auto-sync: requested trusted handshakes=" .. tostring(sent))
    end

    return sent
end

local function shouldAcceptDistribution(settings, distribution)
    if distribution == "GUILD" then
        return settings.shareGuild
    end

    if distribution == "PARTY" then
        return settings.shareParty
    end

    if distribution == "RAID" then
        return settings.shareRaid
    end

    if distribution == "WHISPER" then
        return settings.shareTrusted
    end

    return false
end

local function startIncomingSync(self, sender, senderKey, snapshotId, remoteVersion, expectedRows)
    self.runtime = self.runtime or {}
    self.runtime.incomingSyncBySenderKey = self.runtime.incomingSyncBySenderKey or {}

    local state = {
        sender = sender,
        senderKey = senderKey,
        snapshotId = snapshotId,
        remoteVersion = normalizePayloadInt(remoteVersion),
        expectedRows = normalizePayloadInt(expectedRows),
        rows = {},
        receivedRows = 0,
    }

    self.runtime.incomingSyncBySenderKey[senderKey] = state
    return state
end

local function getIncomingSync(self, senderKey)
    if not self.runtime or not self.runtime.incomingSyncBySenderKey then
        return nil
    end

    return self.runtime.incomingSyncBySenderKey[senderKey]
end

local function clearIncomingSync(self, senderKey)
    if not self.runtime or not self.runtime.incomingSyncBySenderKey then
        return nil
    end

    local state = self.runtime.incomingSyncBySenderKey[senderKey]
    self.runtime.incomingSyncBySenderKey[senderKey] = nil
    return state
end

local function mergeIncomingSyncRows(self, sender, state, doneRows, doneVersion)
    if not state or type(state.rows) ~= "table" then
        return 0
    end

    local mergedCount = 0

    for i = 1, #state.rows do
        local row = state.rows[i]
        if row and row.targetName then
            local index = self:AddOrUpdateWatch(row.targetName, row.category, row.note, "shared", {
                skipRefresh = true,
                suppressVersionTouch = true,
                categoryMask = row.categoryMask,
            })

            if index then
                mergedCount = mergedCount + 1
                if row.reportedAt > 0 and self.MergeSharedReportByIndex then
                    self:MergeSharedReportByIndex(index, row.reportedAt, row.reportCount, {
                        skipRefresh = true,
                        suppressVersionTouch = true,
                    })
                end
            end
        end
    end

    if mergedCount > 0 then
        if self.TouchWatchVersion then
            self:TouchWatchVersion()
        end

        if self.RefreshAlertState then
            self:RefreshAlertState()
        elseif self.RefreshUI then
            self:RefreshUI()
        end
    end

    if doneVersion and doneVersion > 0 then
        rememberPeerWatchVersion(self, sender, doneVersion)
    elseif state.remoteVersion and state.remoteVersion > 0 then
        rememberPeerWatchVersion(self, sender, state.remoteVersion)
    end

    if self.DebugPrint then
        self:DebugPrint("sync merge sender=" .. tostring(sender) .. " snapshot=" .. tostring(state.snapshotId) .. " rows=" .. tostring(#state.rows) .. " expected=" .. tostring(state.expectedRows) .. " done=" .. tostring(doneRows))
    end

    return mergedCount
end

function addon:CHAT_MSG_ADDON(prefix, payload, distribution, sender)
    if prefix ~= PREFIX then
        return
    end

    local playerName = getLocalPlayerName(self)
    local senderKey = getNameKey(self, sender)
    local playerKey = getNameKey(self, playerName)
    if senderKey and playerKey and senderKey == playerKey then
        return
    end

    local settings = self:GetSettings()
    if not shouldAcceptDistribution(settings, distribution) then
        return
    end

    if distribution == "WHISPER" and not self:IsTrustedPlayer(sender) then
        return
    end

    local okDecode, decodedPayload = decodePayloadFromWire(payload)
    if not okDecode then
        if self.DebugPrint then
            self:DebugPrint("Ignoring addon payload from " .. tostring(sender) .. ": decode failed")
        end
        return
    end

    local fields = splitPayload(decodedPayload or "")
    local cmd = fields[1]

    if cmd == CMD_SYNC_HELLO then
        local requesterVersion = normalizePayloadInt(fields[2])
        local rememberedBefore = getRememberedPeerWatchVersion(self, sender)

        rememberPeerWatchVersion(self, sender, requesterVersion)

        sendAddon(PREFIX, table.concat({
            CMD_SYNC_VERSION,
            cleanField(getWatchVersion(self), 16),
        }, SEP), "WHISPER", sender)

        if requesterVersion ~= rememberedBefore and senderKey and not shouldThrottleBackSyncRequest(self, senderKey) then
            self:RequestWatchListFromTrusted(sender, {
                rememberPeerVersion = true,
                peerVersion = requesterVersion,
            })
        end

        return
    end

    if cmd == CMD_SYNC_VERSION then
        local remoteVersion = normalizePayloadInt(fields[2])
        local rememberedBefore = getRememberedPeerWatchVersion(self, sender)

        rememberPeerWatchVersion(self, sender, remoteVersion)

        if remoteVersion ~= rememberedBefore and senderKey and not shouldThrottleBackSyncRequest(self, senderKey) then
            self:RequestWatchListFromTrusted(sender, {
                rememberPeerVersion = true,
                peerVersion = remoteVersion,
            })
        end

        return
    end

    if cmd == CMD_SYNC_PULL then
        local requesterVersion = normalizePayloadInt(fields[2])
        if requesterVersion > 0 then
            rememberPeerWatchVersion(self, sender, requesterVersion)
        end

        if distribution == "WHISPER" and sender and sender ~= "" then
            self:SendWatchListToTrusted(sender)
        end
        return
    end

    if cmd == CMD_SYNC_META then
        local snapshotId = fields[2]
        local remoteVersion = normalizePayloadInt(fields[3])
        local expectedRows = normalizePayloadInt(fields[4])

        if senderKey and snapshotId and snapshotId ~= "" then
            rememberPeerWatchVersion(self, sender, remoteVersion)
            startIncomingSync(self, sender, senderKey, snapshotId, remoteVersion, expectedRows)
        end
        return
    end

    if cmd == CMD_SYNC_ROW then
        local snapshotId = fields[2]
        local row = parseWatchFields(fields, 3)
        if not row or not senderKey then
            return
        end

        local state = getIncomingSync(self, senderKey)
        if not state or state.snapshotId ~= snapshotId then
            state = startIncomingSync(self, sender, senderKey, snapshotId, 0, 0)
        end

        state.rows[#state.rows + 1] = row
        state.receivedRows = state.receivedRows + 1
        return
    end

    if cmd == CMD_SYNC_DONE then
        local snapshotId = fields[2]
        local remoteVersion = normalizePayloadInt(fields[3])
        local doneRows = normalizePayloadInt(fields[4])

        if not senderKey then
            return
        end

        local state = getIncomingSync(self, senderKey)
        if not state or state.snapshotId ~= snapshotId then
            state = {
                sender = sender,
                senderKey = senderKey,
                snapshotId = snapshotId,
                remoteVersion = remoteVersion,
                expectedRows = doneRows,
                rows = {},
                receivedRows = 0,
            }
        end

        local receivedRows = state and state.receivedRows or 0
        local expectedRows = state and normalizePayloadInt(state.expectedRows) or 0

        if (expectedRows > 0 and receivedRows ~= expectedRows) or (doneRows > 0 and receivedRows ~= doneRows) then
            if self.Print then
                self:Print("Sync row-count mismatch from " .. tostring(sender) .. ": expected=" .. tostring(expectedRows) .. " done=" .. tostring(doneRows) .. " received=" .. tostring(receivedRows) .. ". Merging anyway.")
            end
        end

        clearIncomingSync(self, senderKey)
        mergeIncomingSyncRows(self, sender, state, doneRows, remoteVersion)
        return
    end

    if cmd ~= CMD_ADD then
        return
    end

    local row = parseWatchFields(fields, 2)
    if not row then
        return
    end

    local index = self:AddOrUpdateWatch(row.targetName, row.category, row.note, "shared", {
        skipRefresh = true,
        categoryMask = row.categoryMask,
    })

    if index and row.reportedAt > 0 and self.MergeSharedReportByIndex then
        self:MergeSharedReportByIndex(index, row.reportedAt, row.reportCount, { skipRefresh = true })
    end

    if index and self.RefreshUI then
        self:RefreshUI()
    end
end
