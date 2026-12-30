local Pure = assert(loadfile("Pure.lua"))()

local function buildAddon()
    local calls = {}
    local mergeCalls = {}
    local sent = {}

    local addon = {
        Pure = Pure,
        eventFrame = {
            RegisterEvent = function() end,
        },
        _calls = calls,
        _mergeCalls = mergeCalls,
        _sent = sent,
        _nextIndex = 1,
        _indexByName = {},
        _peerVersionByNameKey = {},
        _watchVersion = 321,
    }

    function addon:GetSettings()
        return {
            shareGuild = true,
            shareParty = true,
            shareRaid = true,
            shareTrusted = true,
        }
    end

    function addon:IsTrustedPlayer(name)
        return name == "TrustedOne"
    end

    function addon:NormalizeName(rawName)
        local pretty = tostring(rawName or "")
        pretty = pretty:gsub("^%s+", ""):gsub("%s+$", "")
        if pretty == "" then
            return nil, nil
        end
        return pretty, pretty:lower():gsub("[%s%-]+", "")
    end

    function addon:GetRememberedPeerWatchVersion(rawName)
        local _, key = self:NormalizeName(rawName)
        if not key then
            return 0
        end
        return self._peerVersionByNameKey[key] or 0
    end

    function addon:RememberPeerWatchVersion(rawName, rawVersion)
        local _, key = self:NormalizeName(rawName)
        if not key then
            return false, 0
        end

        local incoming = math.floor(tonumber(rawVersion or 0) or 0)
        if incoming < 0 then
            incoming = 0
        end

        local current = self._peerVersionByNameKey[key] or 0
        if incoming ~= current then
            self._peerVersionByNameKey[key] = incoming
            return true, incoming
        end

        return false, current
    end

    function addon:GetWatchVersion()
        return self._watchVersion
    end

    function addon:Now()
        return 123
    end

    function addon:TouchWatchVersion()
        self._touchVersionCount = (self._touchVersionCount or 0) + 1
    end

    function addon:AddOrUpdateWatch(name, category, note, source, opts)
        local index = self._indexByName[name]
        if not index then
            index = self._nextIndex
            self._nextIndex = self._nextIndex + 1
            self._indexByName[name] = index
        end

        self._calls[#self._calls + 1] = {
            index = index,
            name = name,
            category = category,
            note = note,
            source = source,
            categoryMask = opts and opts.categoryMask or nil,
            suppressVersionTouch = opts and opts.suppressVersionTouch == true or false,
        }

        return index
    end

    function addon:MergeSharedReportByIndex(index, reportedAt, reportCount, opts)
        self._mergeCalls[#self._mergeCalls + 1] = {
            index = index,
            reportedAt = reportedAt,
            reportCount = reportCount,
            suppressVersionTouch = opts and opts.suppressVersionTouch == true or false,
        }
    end

    function addon:RefreshUI()
        self._refreshCount = (self._refreshCount or 0) + 1
    end

    function addon:RefreshAlertState()
        self._refreshAlertCount = (self._refreshAlertCount or 0) + 1
    end

    function addon:Print(message)
        self._prints = self._prints or {}
        self._prints[#self._prints + 1] = tostring(message)
    end

    function addon:GetWatch()
        return {
            count = 2,
            nameByIndex = { [1] = "Alice", [2] = "Bob" },
            categoryByIndex = { [1] = "botter", [2] = "mafia" },
            categoryMaskByIndex = { [1] = 1, [2] = 2 },
            noteByIndex = { [1] = "n|o\n\031te", [2] = "hello" },
            reportedAtByIndex = { [1] = 456, [2] = 0 },
            reportCountByIndex = { [1] = 3, [2] = 0 },
        }
    end

    function addon:GetOrderedIndices()
        return { 2, 1 }
    end

    function addon:GetTrustedDisplayNames()
        return { "TrustedOne", "Self", "Untrusted" }
    end

    _G.UnitName = function(unit)
        if unit == "player" then
            return "Self"
        end
        return nil
    end

    addon._wireSent = {}

    _G.ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
    _G.ChatFrame_AddMessageEventFilter = function(event, fn)
        addon._systemFilters = addon._systemFilters or {}
        addon._systemFilters[event] = fn
    end

    _G.SendAddonMessage = function(prefix, payload, distribution, target)
        local ok, decodedPayload, wasCompressed = Pure.DecompressWirePayload(payload)
        local normalizedPayload = ok and decodedPayload or payload

        sent[#sent + 1] = {
            prefix = prefix,
            payload = normalizedPayload,
            distribution = distribution,
            target = target,
        }

        addon._wireSent[#addon._wireSent + 1] = {
            payload = payload,
            compressed = ok and wasCompressed == true or false,
        }
    end

    _G.C_ChatInfo = nil
    _G.strlower = string.lower

    assert(loadfile("Comm.lua"))("WillOfThePeople", addon)
    return addon
end

TestComm = {}

function TestComm:setUp()
    self.addon = buildAddon()
end

function TestComm:testSerializeWatchEntrySanitizesFields()
    local payload = self.addon:SerializeWatchEntry(1)
    lu.assertEquals(payload, "ADD\031Alice\031botter\031n/o  te\031456\0313\0311")
end

function TestComm:testAutoSyncTrustedPlayersSendsTrustedHandshakeOnLoginIntent()
    local sent = self.addon:AutoSyncTrustedPlayers()

    lu.assertEquals(sent, 1)
    lu.assertEquals(#self.addon._sent, 1)
    lu.assertEquals(self.addon._sent[1], {
        prefix = "WOTP1",
        payload = "SYNC_HELLO\031321",
        distribution = "WHISPER",
        target = "TrustedOne",
    })
end

function TestComm:testSyncRequestSuppressesPlayerNotFoundSystemMessageForTarget()
    local ok = self.addon:SendSyncHelloToTrusted("TrustedOne")
    lu.assertTrue(ok)

    local systemFilter = self.addon._systemFilters and self.addon._systemFilters["CHAT_MSG_SYSTEM"]
    lu.assertNotNil(systemFilter)

    local blocked = systemFilter(nil, "CHAT_MSG_SYSTEM", "No player named 'TrustedOne' is currently playing.")
    lu.assertTrue(blocked)

    local allowed = systemFilter(nil, "CHAT_MSG_SYSTEM", "No player named 'AnotherPlayer' is currently playing.")
    lu.assertFalse(allowed)
end

function TestComm:testSyncTrustedPlayerSendsHandshakeRequestOnly()
    local ok, sentCount, pretty = self.addon:SyncTrustedPlayer("TrustedOne")

    lu.assertTrue(ok)
    lu.assertEquals(sentCount, 0)
    lu.assertEquals(pretty, "TrustedOne")
    lu.assertEquals(#self.addon._sent, 1)
    lu.assertEquals(self.addon._sent[1], {
        prefix = "WOTP1",
        payload = "SYNC_HELLO\031321",
        distribution = "WHISPER",
        target = "TrustedOne",
    })
end

function TestComm:testChatMsgAddonIgnoresWrongPrefix()
    self.addon:CHAT_MSG_ADDON("OTHER", "ADD\031Alice\031botter", "GUILD", "Other")
    lu.assertEquals(#self.addon._calls, 0)
end

function TestComm:testChatMsgAddonAcceptsGuildAdd()
    self.addon:CHAT_MSG_ADDON("WOTP1", "ADD\031Alice\031mafia\031note", "GUILD", "Sender")

    lu.assertEquals(#self.addon._calls, 1)
    lu.assertEquals(self.addon._calls[1], {
        index = 1,
        name = "Alice",
        category = "mafia",
        note = "note",
        source = "shared",
        categoryMask = 0,
        suppressVersionTouch = false,
    })
    lu.assertEquals(#self.addon._mergeCalls, 0)
end

function TestComm:testChatMsgAddonAcceptsCompressedIncomingPayload()
    local wire = Pure.CompressWirePayload("ADD\031Alice\031mafia\031note")
    self.addon:CHAT_MSG_ADDON("WOTP1", wire, "GUILD", "Sender")

    lu.assertEquals(#self.addon._calls, 1)
    lu.assertEquals(self.addon._calls[1].name, "Alice")
    lu.assertEquals(self.addon._calls[1].category, "mafia")
end

function TestComm:testChatMsgAddonParsesNumericMaskFromLegacyTypeField()
    self.addon:CHAT_MSG_ADDON("WOTP1", "ADD\031Alice\0313\031note", "GUILD", "Sender")

    lu.assertEquals(#self.addon._calls, 1)
    lu.assertEquals(self.addon._calls[1].category, nil)
    lu.assertEquals(self.addon._calls[1].categoryMask, 3)
end

function TestComm:testChatMsgAddonRejectsUntrustedWhisper()
    self.addon:CHAT_MSG_ADDON("WOTP1", "ADD\031Alice\031service\031note", "WHISPER", "Untrusted")
    lu.assertEquals(#self.addon._calls, 0)
end

function TestComm:testChatMsgAddonAcceptsTrustedWhisper()
    self.addon:CHAT_MSG_ADDON("WOTP1", "ADD\031Alice\031service\031note", "WHISPER", "TrustedOne")
    lu.assertEquals(#self.addon._calls, 1)
end

function TestComm:testChatMsgAddonMergesSharedReportMetrics()
    self.addon:CHAT_MSG_ADDON("WOTP1", "ADD\031Alice\031service\031note\031170\0314\0318", "GUILD", "Sender")

    lu.assertEquals(#self.addon._calls, 1)
    lu.assertEquals(self.addon._calls[1].categoryMask, 8)
    lu.assertEquals(#self.addon._mergeCalls, 1)
    lu.assertEquals(self.addon._mergeCalls[1], {
        index = 1,
        reportedAt = 170,
        reportCount = 4,
        suppressVersionTouch = false,
    })
end

function TestComm:testChatMsgAddonSyncPullRespondsWithSnapshot()
    self.addon._peerVersionByNameKey["trustedone"] = 120
    self.addon:CHAT_MSG_ADDON("WOTP1", "SYNC_PULL\031120", "WHISPER", "TrustedOne")

    lu.assertEquals(#self.addon._sent, 4)
    lu.assertEquals(self.addon._sent[1], {
        prefix = "WOTP1",
        payload = "SYNC_META\031321-1\031321\0312",
        distribution = "WHISPER",
        target = "TrustedOne",
    })
    lu.assertEquals(self.addon._sent[2], {
        prefix = "WOTP1",
        payload = "SYNC_ROW\031321-1\031Bob\031mafia\031hello\0310\0310\0312",
        distribution = "WHISPER",
        target = "TrustedOne",
    })
    lu.assertEquals(self.addon._sent[3], {
        prefix = "WOTP1",
        payload = "SYNC_ROW\031321-1\031Alice\031botter\031n/o  te\031456\0313\0311",
        distribution = "WHISPER",
        target = "TrustedOne",
    })
    lu.assertEquals(self.addon._sent[4], {
        prefix = "WOTP1",
        payload = "SYNC_DONE\031321-1\031321\0312",
        distribution = "WHISPER",
        target = "TrustedOne",
    })

    local sawCompressed = false
    for i = 1, #self.addon._wireSent do
        if self.addon._wireSent[i].compressed then
            sawCompressed = true
            break
        end
    end
    lu.assertTrue(sawCompressed)
end

function TestComm:testSyncHelloTriggersVersionReplyAndPullWhenRequesterNewer()
    self.addon._peerVersionByNameKey["trustedone"] = 100

    self.addon:CHAT_MSG_ADDON("WOTP1", "SYNC_HELLO\031450", "WHISPER", "TrustedOne")

    lu.assertEquals(#self.addon._sent, 2)
    lu.assertEquals(self.addon._sent[1], {
        prefix = "WOTP1",
        payload = "SYNC_VER\031321",
        distribution = "WHISPER",
        target = "TrustedOne",
    })
    lu.assertEquals(self.addon._sent[2], {
        prefix = "WOTP1",
        payload = "SYNC_PULL\031321",
        distribution = "WHISPER",
        target = "TrustedOne",
    })
end

function TestComm:testSyncVersionTriggersPullWhenVersionDiffersEvenIfLower()
    self.addon._peerVersionByNameKey["trustedone"] = 900

    self.addon:CHAT_MSG_ADDON("WOTP1", "SYNC_VER\031450", "WHISPER", "TrustedOne")

    lu.assertEquals(#self.addon._sent, 1)
    lu.assertEquals(self.addon._sent[1], {
        prefix = "WOTP1",
        payload = "SYNC_PULL\031321",
        distribution = "WHISPER",
        target = "TrustedOne",
    })
end

function TestComm:testSyncVersionDoesNotPullWhenVersionEqual()
    self.addon._peerVersionByNameKey["trustedone"] = 450

    self.addon:CHAT_MSG_ADDON("WOTP1", "SYNC_VER\031450", "WHISPER", "TrustedOne")

    lu.assertEquals(#self.addon._sent, 0)
end

function TestComm:testSyncDoneMismatchPrintsWarningAndStillMerges()
    self.addon:CHAT_MSG_ADDON("WOTP1", "SYNC_META\031snap-2\031700\0312", "WHISPER", "TrustedOne")
    self.addon:CHAT_MSG_ADDON("WOTP1", "SYNC_ROW\031snap-2\031Alice\031service\031from sync\031200\0312\0318", "WHISPER", "TrustedOne")
    self.addon:CHAT_MSG_ADDON("WOTP1", "SYNC_DONE\031snap-2\031700\0312", "WHISPER", "TrustedOne")

    lu.assertEquals(#self.addon._calls, 1)
    lu.assertNotNil(self.addon._prints)
    lu.assertTrue(#self.addon._prints >= 1)
    lu.assertStrContains(self.addon._prints[#self.addon._prints], "Sync row-count mismatch")
end

function TestComm:testSyncMetaRowDoneMergesAtCompletion()
    self.addon:CHAT_MSG_ADDON("WOTP1", "SYNC_META\031snap-1\031700\0311", "WHISPER", "TrustedOne")
    self.addon:CHAT_MSG_ADDON("WOTP1", "SYNC_ROW\031snap-1\031Alice\031service\031from sync\031200\0312\0318", "WHISPER", "TrustedOne")

    lu.assertEquals(#self.addon._calls, 0)
    lu.assertEquals(#self.addon._mergeCalls, 0)

    self.addon:CHAT_MSG_ADDON("WOTP1", "SYNC_DONE\031snap-1\031700\0311", "WHISPER", "TrustedOne")

    lu.assertEquals(#self.addon._calls, 1)
    lu.assertEquals(self.addon._calls[1].name, "Alice")
    lu.assertEquals(self.addon._calls[1].category, "service")
    lu.assertEquals(self.addon._calls[1].categoryMask, 8)
    lu.assertTrue(self.addon._calls[1].suppressVersionTouch)

    lu.assertEquals(#self.addon._mergeCalls, 1)
    lu.assertEquals(self.addon._mergeCalls[1].reportedAt, 200)
    lu.assertEquals(self.addon._mergeCalls[1].reportCount, 2)
    lu.assertTrue(self.addon._mergeCalls[1].suppressVersionTouch)

    lu.assertEquals(self.addon._touchVersionCount, 1)
    lu.assertEquals(self.addon._refreshAlertCount, 1)
    lu.assertEquals(self.addon:GetRememberedPeerWatchVersion("TrustedOne"), 700)
end

function TestComm:testChatMsgAddonSyncRequestRejectedFromUntrusted()
    self.addon:CHAT_MSG_ADDON("WOTP1", "SYNC_HELLO\031100", "WHISPER", "Untrusted")

    lu.assertEquals(#self.addon._sent, 0)
end
