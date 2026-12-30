local _, addon = ...
local pureRequire = assert(
    addon and addon.Pure and addon.Pure.Require,
    "UI_Layout.lua: addon.Pure.Require is required"
)
local pure = pureRequire(addon, "UI_Layout.lua")

addon.uiMetrics = addon.uiMetrics or {
    ROW_HEIGHT = 22,
    ALL_ROW_HEIGHT = 20,
    TRUSTED_ROW_HEIGHT = 20,
}

local forceSingleLine = assert(
    addon.ForceSingleLine,
    "UI_Layout.lua: addon.ForceSingleLine is required"
)

local SORT_ARROW_UP = "|TInterface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up:16:16:0:0:32:32:8:24:8:24|t"
local SORT_ARROW_DOWN = "|TInterface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up:16:16:0:0:32:32:8:24:8:24|t"

local function sortArrow(isActive, isAsc)
    if not isActive then
        return ""
    end
    if isAsc then
        return " " .. SORT_ARROW_UP
    end
    return " " .. SORT_ARROW_DOWN
end

function addon:GetWatchRowWidth()
    if not self.ui or not self.ui.watchScroll then
        return 420
    end

    local w = self.ui.watchScroll:GetWidth() or 420
    return math.max(320, math.floor(w - 18))
end

local function buildWatchTabLayout(rowWidth)
    return pure.BuildWatchTabLayout(rowWidth)
end

function addon:LayoutWatchHeaders(rowWidth)
    if not self.ui or not self.ui.watchHeaders or not self.ui.watchHeaderTitle then
        return
    end

    local layout = buildWatchTabLayout(rowWidth)
    local title = self.ui.watchHeaderTitle
    local headers = self.ui.watchHeaders
    local buttons = self.ui.watchHeaderButtons
    local baseLabels = self.ui.watchHeaderBaseLabels or {}
    local activeKey = self.ui.watchSortKey or "seen"
    local asc = self.ui.watchSortAsc == true

    headers.name:ClearAllPoints()
    headers.name:SetPoint("TOPLEFT", title, "BOTTOMLEFT", layout.leftPad, -4)
    headers.name:SetWidth(layout.nameWidth)
    headers.name:SetText((baseLabels.name or "Name") .. sortArrow(activeKey == "name", asc))

    headers.type:ClearAllPoints()
    headers.type:SetPoint("LEFT", headers.name, "RIGHT", layout.gap, 0)
    headers.type:SetWidth(layout.typeWidth)
    headers.type:SetText((baseLabels.type or "Type") .. sortArrow(activeKey == "type", asc))

    headers.seen:ClearAllPoints()
    headers.seen:SetPoint("LEFT", headers.type, "RIGHT", layout.gap, 0)
    headers.seen:SetWidth(layout.seenWidth)
    headers.seen:SetText((baseLabels.seen or "Seen") .. sortArrow(activeKey == "seen", asc))

    if buttons then
        buttons.name:ClearAllPoints()
        buttons.name:SetPoint("TOPLEFT", headers.name, "TOPLEFT", 0, 0)
        buttons.name:SetPoint("BOTTOMLEFT", headers.name, "BOTTOMLEFT", 0, 0)
        buttons.name:SetWidth(layout.nameWidth)

        buttons.type:ClearAllPoints()
        buttons.type:SetPoint("TOPLEFT", headers.type, "TOPLEFT", 0, 0)
        buttons.type:SetPoint("BOTTOMLEFT", headers.type, "BOTTOMLEFT", 0, 0)
        buttons.type:SetWidth(layout.typeWidth)

        buttons.seen:ClearAllPoints()
        buttons.seen:SetPoint("TOPLEFT", headers.seen, "TOPLEFT", 0, 0)
        buttons.seen:SetPoint("BOTTOMLEFT", headers.seen, "BOTTOMLEFT", 0, 0)
        buttons.seen:SetWidth(layout.seenWidth)
    end
end

function addon.LayoutWatchRow(_, row, rowWidth)
    row:SetWidth(rowWidth)

    local layout = buildWatchTabLayout(rowWidth)

    row.nameText:ClearAllPoints()
    row.nameText:SetPoint("LEFT", row, "LEFT", layout.leftPad, 0)
    row.nameText:SetWidth(layout.nameWidth)
    forceSingleLine(row.nameText)

    row.categoryText:ClearAllPoints()
    row.categoryText:SetPoint("LEFT", row.nameText, "RIGHT", layout.gap, 0)
    row.categoryText:SetWidth(layout.typeWidth)
    forceSingleLine(row.categoryText)

    row.seenText:ClearAllPoints()
    row.seenText:SetPoint("LEFT", row.categoryText, "RIGHT", layout.gap, 0)
    row.seenText:SetWidth(layout.seenWidth)
    forceSingleLine(row.seenText)

    row.reportButton:ClearAllPoints()
    row.reportButton:SetPoint("RIGHT", -layout.rightPad, 0)
end

function addon:GetAllRowWidth()
    if not self.ui or not self.ui.allScroll then
        return 700
    end

    local w = self.ui.allScroll:GetWidth() or 700
    return math.max(520, math.floor(w - 18))
end

local function buildAllTabLayout(rowWidth)
    return pure.BuildAllTabLayout(rowWidth)
end

function addon:LayoutAllHeaders(rowWidth)
    if not self.ui or not self.ui.allHeaders or not self.ui.allHeaderTitle then
        return
    end

    local layout = buildAllTabLayout(rowWidth)
    local title = self.ui.allHeaderTitle
    local headers = self.ui.allHeaders
    local buttons = self.ui.allHeaderButtons
    local baseLabels = self.ui.allHeaderBaseLabels or {}
    local activeKey = self.ui.allSortKey or "reportAt"
    local asc = self.ui.allSortAsc == true

    local map = {
        name = headers.name,
        type = headers.type,
        src = headers.src,
        reportAt = headers.reportAt,
        reportCount = headers.reportCount,
    }

    local shown = {}
    local x = layout.leftPad

    for i = 1, #layout.columns do
        local key = layout.columns[i].key
        local fs = map[key]
        if fs then
            shown[key] = true
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", title, "BOTTOMLEFT", x, -7)
            fs:SetWidth(layout.widths[i])
            fs:SetText((baseLabels[key] or key) .. sortArrow(activeKey == key, asc))
            fs:Show()
            forceSingleLine(fs)

            if buttons and buttons[key] then
                local btn = buttons[key]
                btn:ClearAllPoints()
                btn:SetPoint("TOPLEFT", fs, "TOPLEFT", 0, 0)
                btn:SetPoint("BOTTOMLEFT", fs, "BOTTOMLEFT", 0, 0)
                btn:SetWidth(layout.widths[i])
                btn:Show()
            end

            x = x + layout.widths[i] + layout.gap
        end
    end

    for key, fs in pairs(map) do
        if fs and not shown[key] then
            fs:Hide()
            if buttons and buttons[key] then
                buttons[key]:Hide()
            end
        end
    end
end

function addon.LayoutAllRow(_, row, rowWidth)
    row:SetWidth(rowWidth)

    local layout = buildAllTabLayout(rowWidth)
    local fields = {
        name = row.nameText,
        type = row.categoryText,
        src = row.sourceText,
        reportAt = row.reportAtText,
        reportCount = row.reportCountText,
    }

    local shown = {}
    local x = layout.leftPad

    for i = 1, #layout.columns do
        local key = layout.columns[i].key
        local fs = fields[key]
        if fs then
            shown[key] = true
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", row, "LEFT", x, 0)
            fs:SetWidth(layout.widths[i])
            fs:Show()
            forceSingleLine(fs)
            x = x + layout.widths[i] + layout.gap
        end
    end

    for key, fs in pairs(fields) do
        if fs and not shown[key] then
            fs:Hide()
        end
    end

    row.removeButton:ClearAllPoints()
    row.removeButton:SetPoint("RIGHT", -layout.rightPad, 0)
end
