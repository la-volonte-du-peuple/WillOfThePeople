-- Render a mockup from the real addon UI code by executing UI.lua with a mocked WoW API.
-- Usage: lua tools/render_ui_mock.lua [output.svg]

local CANVAS_W = 1365
local CANVAS_H = 768

local nodes = {}

local function push(t, v)
    t[#t + 1] = v
end

local function xmlEscape(text)
    local s = tostring(text or "")
    s = s:gsub("&", "&amp;")
    s = s:gsub("<", "&lt;")
    s = s:gsub(">", "&gt;")
    s = s:gsub('"', "&quot;")
    return s
end

local function rgb01ToHex(r, g, b)
    local function to255(x)
        local n = math.floor((x or 0) * 255 + 0.5)
        if n < 0 then
            n = 0
        elseif n > 255 then
            n = 255
        end
        return n
    end
    return string.format("#%02x%02x%02x", to255(r), to255(g), to255(b))
end

local function fontHeightForObject(fontObject)
    local map = {
        GameFontNormalLarge = 16,
        GameFontNormal = 14,
        GameFontHighlight = 14,
        GameFontHighlightSmall = 11,
        GameFontNormalSmall = 11,
        GameFontDisableSmall = 11,
    }
    return map[fontObject] or 12
end

local function makeObject(kind, name, parent, template, fontObject)
    local obj = {
        kind = kind,
        name = name,
        template = template,
        parent = parent,
        children = {},
        points = {},
        width = 0,
        height = (kind == "FontString") and fontHeightForObject(fontObject) or 0,
        shown = true,
        text = nil,
        scripts = {},
        checked = false,
        hasFocus = false,
        fill = nil,
        alpha = 1,
        fontObject = fontObject,
    }

    push(nodes, obj)
    if parent then
        push(parent.children, obj)
    end

    function obj:GetName()
        return self.name
    end

    function obj:SetSize(w, h)
        self.width = w or self.width
        self.height = h or self.height
    end

    function obj:SetWidth(w)
        self.width = w or self.width
    end

    function obj:SetHeight(h)
        self.height = h or self.height
    end

    function obj:GetWidth()
        return self.width or 0
    end

    function obj:GetHeight()
        return self.height or 0
    end

    function obj:SetScale(v)
        self.scale = v or 1
    end

    function obj:SetPoint(point, a, b, c, d)
        local relFrame
        local relPoint
        local x
        local y

        if type(a) == "table" then
            relFrame = a
            relPoint = b
            x = c
            y = d
        elseif type(a) == "number" then
            relFrame = self.parent or _G.UIParent
            relPoint = point
            x = a
            y = b
        else
            relFrame = self.parent or _G.UIParent
            relPoint = point
            x = 0
            y = 0
        end

        push(self.points, {
            point = point or "TOPLEFT",
            relFrame = relFrame,
            relPoint = relPoint or point or "TOPLEFT",
            x = x or 0,
            y = y or 0,
        })
    end

    function obj:ClearAllPoints()
        self.points = {}
    end

    function obj.EnableMouse() end
    function obj.SetMovable() end
    function obj.RegisterForDrag() end
    function obj.RegisterForClicks() end
    function obj.SetFrameStrata() end
    function obj.StartMoving() end
    function obj.StopMovingOrSizing() end
    function obj.StartSizing() end
    function obj.SetResizable() end
    function obj.SetMinResize() end
    function obj.SetMaxResize() end

    function obj:SetScript(eventName, fn)
        self.scripts[eventName] = fn
    end

    function obj:Hide()
        self.shown = false
    end

    function obj:Show()
        self.shown = true
    end

    function obj:IsShown()
        return self.shown == true
    end

    function obj.SetAutoFocus() end

    function obj:SetChecked(v)
        self.checked = v and true or false
    end

    function obj:GetChecked()
        return self.checked
    end

    function obj:SetText(v)
        self.text = tostring(v or "")

        if self.kind == "FontString" and (self.height or 0) <= 0 then
            self.height = 12
        end
    end

    function obj:GetText()
        return self.text or ""
    end

    function obj:SetJustifyH(v)
        self.justifyH = v
    end

    function obj:SetTexture(v)
        self.texture = v
    end

    function obj:SetColorTexture(r, g, b, a)
        self.fill = rgb01ToHex(r, g, b)
        self.alpha = a or 1
    end

    function obj.SetVertexColor() end

    function obj:SetAllPoints(target)
        if target == true or target == nil then
            self.allPointsTarget = self.parent
        else
            self.allPointsTarget = target
        end
    end

    function obj:SetScrollChild(child)
        self.scrollChild = child
    end

    function obj:SetFocus()
        self.hasFocus = true
    end

    function obj:SetTextColor(r, g, b)
        self.textColor = rgb01ToHex(r, g, b)
    end

    function obj:ClearFocus()
        self.hasFocus = false
    end

    function obj:HasFocus()
        return self.hasFocus == true
    end

    function obj:SetFontObject(fontObj)
        self.fontObject = fontObj
        if self.kind == "FontString" then
            self.height = fontHeightForObject(fontObj)
        end
    end

    function obj:CreateFontString(childName, _, fontObj)
        return makeObject("FontString", childName, self, "FontString", fontObj)
    end

    function obj:CreateTexture(childName, _)
        return makeObject("Texture", childName, self, "Texture")
    end

    return obj
end

local function makeTitleBg(frame)
    local titleBg = makeObject("TitleBg", nil, frame, "TitleBg")
    titleBg.width = frame.width
    titleBg.height = 24
    titleBg.points = {
        {
            point = "TOPLEFT",
            relFrame = frame,
            relPoint = "TOPLEFT",
            x = 0,
            y = 0,
        },
    }
    frame.TitleBg = titleBg
end

_G.CreateFrame = function(frameType, name, parent, template)
    local p = parent or _G.UIParent
    local obj = makeObject(frameType or "Frame", name, p, template)

    if template == "BasicFrameTemplateWithInset" then
        makeTitleBg(obj)
    end

    return obj
end

_G._G = _G
_G.UIParent = makeObject("Frame", "UIParent", nil, "UIParent")
_G.UIParent.width = CANVAS_W
_G.UIParent.height = CANVAS_H
_G.UIParent.points = {
    {
        point = "TOPLEFT",
        relFrame = nil,
        relPoint = "TOPLEFT",
        x = 0,
        y = 0,
    },
}

_G.date = os.date

local function pointCoord(left, top, width, height, point)
    local p = point or "TOPLEFT"

    if p == "TOPLEFT" then
        return left, top
    elseif p == "TOP" then
        return left + width * 0.5, top
    elseif p == "TOPRIGHT" then
        return left + width, top
    elseif p == "LEFT" then
        return left, top + height * 0.5
    elseif p == "CENTER" then
        return left + width * 0.5, top + height * 0.5
    elseif p == "RIGHT" then
        return left + width, top + height * 0.5
    elseif p == "BOTTOMLEFT" then
        return left, top + height
    elseif p == "BOTTOM" then
        return left + width * 0.5, top + height
    elseif p == "BOTTOMRIGHT" then
        return left + width, top + height
    end

    return left, top
end

local function selfPointOffset(width, height, point)
    local x, y = pointCoord(0, 0, width or 0, height or 0, point)
    return x, y
end

local function resolveBounds(obj, visited)
    if obj._bounds then
        return obj._bounds[1], obj._bounds[2], obj._bounds[3], obj._bounds[4]
    end

    visited = visited or {}
    if visited[obj] then
        return 0, 0, obj.width or 0, obj.height or 0
    end
    visited[obj] = true

    if obj == _G.UIParent then
        obj._bounds = { 0, 0, obj.width, obj.height }
        return 0, 0, obj.width, obj.height
    end

    if obj.kind == "TitleBg" then
        local pl, pt, pw = resolveBounds(obj.parent, visited)
        local h = obj.height or 24
        obj._bounds = { pl, pt, pw, h }
        return pl, pt, pw, h
    end

    if obj.allPointsTarget then
        local tl, tt, tw, th = resolveBounds(obj.allPointsTarget, visited)
        obj._bounds = { tl, tt, tw, th }
        return tl, tt, tw, th
    end

    local w = obj.width or 0
    local h = obj.height or 0

    if #obj.points == 0 then
        local parent = obj.parent or _G.UIParent
        local pl, pt = resolveBounds(parent, visited)
        obj._bounds = { pl, pt, w, h }
        return pl, pt, w, h
    end

    local topLeftPoint
    local bottomRightPoint
    for i = 1, #obj.points do
        local p = obj.points[i]
        if p.point == "TOPLEFT" then
            topLeftPoint = p
        elseif p.point == "BOTTOMRIGHT" then
            bottomRightPoint = p
        end
    end

    if topLeftPoint and bottomRightPoint then
        local rl, rt, rw, rh = resolveBounds(topLeftPoint.relFrame or _G.UIParent, visited)
        local ax1, ay1 = pointCoord(rl, rt, rw, rh, topLeftPoint.relPoint)
        ax1 = ax1 + (topLeftPoint.x or 0)
        ay1 = ay1 - (topLeftPoint.y or 0)

        local r2l, r2t, r2w, r2h = resolveBounds(bottomRightPoint.relFrame or _G.UIParent, visited)
        local ax2, ay2 = pointCoord(r2l, r2t, r2w, r2h, bottomRightPoint.relPoint)
        ax2 = ax2 + (bottomRightPoint.x or 0)
        ay2 = ay2 - (bottomRightPoint.y or 0)

        local left = ax1
        local top = ay1
        local right = ax2
        local bottom = ay2

        w = right - left
        h = bottom - top
        obj._bounds = { left, top, w, h }
        return left, top, w, h
    end

    local p = obj.points[1]
    local rl, rt, rw, rh = resolveBounds(p.relFrame or _G.UIParent, visited)
    local ax, ay = pointCoord(rl, rt, rw, rh, p.relPoint)
    ax = ax + (p.x or 0)
    ay = ay - (p.y or 0)

    local ox, oy = selfPointOffset(w, h, p.point)
    local left = ax - ox
    local top = ay - oy

    obj._bounds = { left, top, w, h }
    return left, top, w, h
end

local function resetResolvedBounds()
    for i = 1, #nodes do
        nodes[i]._bounds = nil
    end
end

local function deepCopy(src)
    if type(src) ~= "table" then
        return src
    end

    local out = {}
    for k, v in pairs(src) do
        out[k] = deepCopy(v)
    end
    return out
end

local baseSettings = {
    shareGuild = true,
    shareParty = true,
    shareRaid = true,
    shareTrusted = true,
    visibleWarnings = true,
    loudWarnings = false,
    minimap = {
        hide = false,
        angle = 220,
    },
}

local baseTemplates = {
    botter = "botting",
    mafia = "market manipulation / coercive pricing behavior",
    ninja = "ninja-looting.",
    service = "service-selling / spamming",
    potty = "inappropriate language",
    foul = "inappropriate character name",
}

local baseWatch = {
    count = 3,
    nameByIndex = { [1] = "Arthas", [2] = "Lichbank", [3] = "Summonbot" },
    keyByIndex = { [1] = "arthas", [2] = "lichbank", [3] = "summonbot" },
    categoryByIndex = { [1] = "botter", [2] = "mafia", [3] = "service" },
    noteByIndex = { [1] = "camps hotspots", [2] = "AH cartel alt", [3] = "summon spam" },
    sourceByIndex = { [1] = "local", [2] = "shared", [3] = "local" },
    createdAtByIndex = { [1] = os.time() - 7200, [2] = os.time() - 4600, [3] = os.time() - 1500 },
    updatedAtByIndex = { [1] = os.time() - 300, [2] = os.time() - 1800, [3] = os.time() - 120 },
    lastSeenAtByIndex = { [1] = os.time() - 300, [2] = os.time() - 900, [3] = os.time() - 120 },
    seenCountByIndex = { [1] = 4, [2] = 2, [3] = 6 },
    reportedByLocalIndex = { [1] = false, [2] = true, [3] = false },
    reportedAtByIndex = { [1] = 0, [2] = os.time() - 1800, [3] = 0 },
    reportCountByIndex = { [1] = 0, [2] = 2, [3] = 0 },
}

local function buildAddonMock()
    local settings = deepCopy(baseSettings)
    local templates = deepCopy(baseTemplates)
    local watch = deepCopy(baseWatch)

    local addon = {
        ui = {},
        runtime = {
            pendingAlertsByKey = {
                arthas = true,
                summonbot = true,
            },
        },
        categoryLabels = {
            botter = "Botter",
            mafia = "Price-fixer",
            ninja = "Ninja looter",
            service = "Service seller",
            potty = "Potty-mouth",
            foul = "Foul name",
        },
    }

    function addon.GetSettings()
        return settings
    end

    function addon.GetTemplate(_, category)
        return templates[category] or templates.botter
    end

    function addon.GetTrustedDisplayNames()
        return { "Alice", "Bob", "FarmWatcher", "OreScout" }
    end

    function addon.GetWatch()
        return watch
    end

    function addon.GetOrderedIndices()
        return { 1, 2, 3 }
    end

    function addon.Now()
        return os.time()
    end

    function addon.SetTrustedPlayer() return true end
    function addon.SetTemplate() end
    function addon.SyncTrustedPlayer(_, rawName) return true, 3, rawName end

    return addon
end

local function loadUiChunk(path)
    local chunk, loadErr = loadfile(path)
    if not chunk then
        error("Failed to load " .. tostring(path) .. ": " .. tostring(loadErr))
    end
    return chunk
end

local uiChunks = {
    loadUiChunk("UI.lua"),
    loadUiChunk("UI_Layout.lua"),
    loadUiChunk("UI_Data.lua"),
}

local function initAddonInstance()
    local addon = buildAddonMock()
    for i = 1, #uiChunks do
        uiChunks[i]("WillOfThePeople", addon)
    end
    addon:InitUI()

    if addon.ui and addon.ui.mainFrame then
        addon.ui.mainFrame:Hide()
    end
    if addon.ui and addon.ui.optionsPanel then
        addon.ui.optionsPanel:Hide()
    end
    if addon.ui and addon.ui.trustedOptionsPanel then
        addon.ui.trustedOptionsPanel:Hide()
    end

    return addon
end

local function ensurePanelMockBackground(panel)
    if not panel or panel.wotpMockBg then
        return
    end

    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetColorTexture(0.08, 0.06, 0.04, 0.94)
    bg:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -8)
    bg:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 8)
    panel.wotpMockBg = bg
end

local topLeftAddon = initAddonInstance()
if topLeftAddon.CreateMainWindow then
    topLeftAddon:CreateMainWindow()
end
if topLeftAddon.ui and topLeftAddon.ui.mainFrame then
    topLeftAddon.ui.mainFrame:ClearAllPoints()
    topLeftAddon.ui.mainFrame:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 20, -20)
    topLeftAddon.ui.mainFrame:Show()
    topLeftAddon:SetMainTab("main")
    topLeftAddon:RefreshUI()
end

local topRightAddon = initAddonInstance()
if topRightAddon.CreateMainWindow then
    topRightAddon:CreateMainWindow()
end
if topRightAddon.ui and topRightAddon.ui.mainFrame then
    topRightAddon.ui.mainFrame:ClearAllPoints()
    topRightAddon.ui.mainFrame:SetPoint("TOPRIGHT", _G.UIParent, "TOPRIGHT", -20, -20)
    topRightAddon.ui.mainFrame:Show()
    topRightAddon:SetMainTab("all")
    topRightAddon:RefreshUI()
end

local bottomLeftAddon = initAddonInstance()
if bottomLeftAddon.ui and bottomLeftAddon.ui.optionsPanel then
    local optionsPanel = bottomLeftAddon.ui.optionsPanel
    optionsPanel:ClearAllPoints()
    optionsPanel:SetSize(620, 300)
    optionsPanel:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 20, -460)
    ensurePanelMockBackground(optionsPanel)
    if bottomLeftAddon.EnsureOptionsPanelBuilt then
        bottomLeftAddon:EnsureOptionsPanelBuilt()
    end
    optionsPanel:Show()
    bottomLeftAddon:RefreshUI()
end

local bottomRightAddon = initAddonInstance()
if bottomRightAddon.ui and bottomRightAddon.ui.trustedOptionsPanel then
    local trustedPanel = bottomRightAddon.ui.trustedOptionsPanel
    trustedPanel:ClearAllPoints()
    trustedPanel:SetSize(620, 300)
    trustedPanel:SetPoint("TOPRIGHT", _G.UIParent, "TOPRIGHT", -20, -460)
    ensurePanelMockBackground(trustedPanel)
    if bottomRightAddon.EnsureTrustedOptionsPanelBuilt then
        bottomRightAddon:EnsureTrustedOptionsPanelBuilt()
    end
    trustedPanel:Show()
    bottomRightAddon:RefreshUI()
end

resetResolvedBounds()

local drawList = {}
local function collect(obj, parentVisible)
    local visible = parentVisible and (obj.shown ~= false)
    if not visible then
        return
    end

    if obj ~= _G.UIParent and obj.kind ~= "TitleBg" then
        push(drawList, obj)
    end

    for i = 1, #obj.children do
        collect(obj.children[i], visible)
    end
end
collect(_G.UIParent, true)

local function styleFor(obj)
    if obj.kind == "Frame" and obj.template == "BasicFrameTemplateWithInset" then
        return "#4d4031", "#7d6343", 2
    end
    if obj.kind == "ScrollFrame" then
        return "#1b1b1b", "#5c4d39", 1
    end
    if obj.kind == "Button" then
        return "#554534", "#8a6f4f", 1
    end
    if obj.kind == "EditBox" then
        return "#181818", "#6e5d47", 1
    end
    if obj.kind == "CheckButton" then
        return "#101010", "#7a674c", 1
    end
    if obj.kind == "Texture" and obj.fill then
        return obj.fill, "none", 0
    end
    if obj.kind == "Frame" then
        return "none", "#6b5b44", 1
    end
    return "none", "none", 0
end

local function rectSvg(x, y, w, h, fill, stroke, strokeWidth, rx)
    if w <= 0 or h <= 0 then
        return ""
    end

    local radius = rx or 0
    return string.format(
        '<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="%.1f" fill="%s" stroke="%s" stroke-width="%.1f" />',
        x,
        y,
        w,
        h,
        radius,
        fill,
        stroke,
        strokeWidth
    )
end

local function cleanDisplayText(text)
    local out = tostring(text or "")
    out = out:gsub("|T.-|t", "")
    out = out:gsub("|c%x%x%x%x%x%x%x%x", "")
    out = out:gsub("|r", "")
    out = out:gsub("%s+", " ")
    out = out:gsub("^%s+", ""):gsub("%s+$", "")
    return out
end

local function truncateTextForWidth(text, width)
    if not width or width <= 12 then
        return text
    end

    local maxChars = math.floor((width - 6) / 6)
    if maxChars < 4 then
        return text
    end

    if #text > maxChars then
        return text:sub(1, maxChars - 1) .. "…"
    end

    return text
end

local function textPlacement(obj, x, y, w, h)
    local tx = x + 4
    local ty = y + math.max(11, h * 0.65)
    local anchor = "start"

    if obj.kind == "Button" and w > 0 then
        tx = x + (w * 0.5)
        ty = y + math.max(11, h * 0.66)
        anchor = "middle"
    elseif obj.kind == "FontString" then
        if w > 0 then
            if obj.justifyH == "RIGHT" then
                tx = x + w - 2
                anchor = "end"
            elseif obj.justifyH == "CENTER" then
                tx = x + (w * 0.5)
                anchor = "middle"
            else
                tx = x + 2
                anchor = "start"
            end
        else
            tx = x + 2
            anchor = "start"
        end

        if h > 0 then
            ty = y + math.max(9, h * 0.8)
        else
            ty = y + 9
        end
    elseif obj.kind == "EditBox" then
        tx = x + 4
        ty = y + math.max(11, h * 0.68)
        anchor = "start"
    end

    return tx, ty, anchor
end

local svg = {}
push(svg, string.format('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">', CANVAS_W, CANVAS_H, CANVAS_W, CANVAS_H))
push(svg, '<rect x="0" y="0" width="100%" height="100%" fill="#1d2328" />')

local textDrawOps = {}

for i = 1, #drawList do
    local obj = drawList[i]
    local x, y, w, h = resolveBounds(obj)

    if obj.kind == "CheckButton" and (w <= 0 or h <= 0) then
        w, h = 16, 16
    end

    local fill, stroke, strokeWidth = styleFor(obj)
    local radius = 0
    if obj.kind == "Button" then
        radius = 3
    elseif obj.kind == "Frame" and obj.template == "BasicFrameTemplateWithInset" then
        radius = 8
    end

    local r = rectSvg(x, y, w, h, fill, stroke, strokeWidth, radius)
    if r ~= "" then
        push(svg, r)
    end

    if obj.kind == "CheckButton" and obj.checked then
        local c1x = x + 3
        local c1y = y + h * 0.6
        local c2x = x + 6
        local c2y = y + h - 3
        local c3x = x + w - 3
        local c3y = y + 3
        push(svg, string.format('<polyline points="%.1f,%.1f %.1f,%.1f %.1f,%.1f" fill="none" stroke="#6fc36f" stroke-width="2" />', c1x, c1y, c2x, c2y, c3x, c3y))
    end

    if type(obj.text) == "string" and obj.text ~= "" then
        local display = cleanDisplayText(obj.text)
        if display ~= "" then
            if obj.kind ~= "FontString" then
                display = truncateTextForWidth(display, w)
            end
            local tx, ty, anchor = textPlacement(obj, x, y, w, h)

            local fillText = obj.textColor or "#e8dcc5"
            if obj.kind == "EditBox" and not obj.textColor then
                fillText = "#9aa0a8"
            elseif obj.kind == "FontString" and not obj.textColor then
                fillText = "#d8c8a9"
            end

            textDrawOps[#textDrawOps + 1] = string.format(
                '<text x="%.1f" y="%.1f" text-anchor="%s" fill="%s" font-size="11" font-family="Arial, sans-serif">%s</text>',
                tx,
                ty,
                anchor,
                fillText,
                xmlEscape(display)
            )
        end
    end
end

for i = 1, #textDrawOps do
    push(svg, textDrawOps[i])
end

push(svg, '</svg>')

local argv = _G.arg or {}
local outPath = argv[1] or "mockups/wotp_window_from_code.svg"

local outDir = outPath:match("^(.*)/[^/]+$")
if outDir and outDir ~= "" then
    os.execute('mkdir -p "' .. outDir .. '"')
end

local f, openErr = io.open(outPath, "w")
if not f then
    error("Could not write output file: " .. tostring(openErr))
end
f:write(table.concat(svg, "\n"))
f:close()

print(outPath)
