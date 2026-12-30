local _, addon = ...

local ORBIT_OUTSET_FACTOR = 0.8
local ORBIT_EDGE_INSET = 2
local ICON_WHITE = "Interface\\AddOns\\" .. addon.name .. "\\Media\\flag_white.tga"
local ICON_RED = "Interface\\AddOns\\" .. addon.name .. "\\Media\\flag_red.tga"

local function getOrbitRadius(button)
    local minimapWidth = Minimap:GetWidth() or 140
    local minimapHeight = Minimap:GetHeight() or 140
    local minimapRadius = math.min(minimapWidth, minimapHeight) / 2

    local buttonRadius = ((button and button:GetWidth()) or 31) / 2
    return minimapRadius + (buttonRadius * ORBIT_OUTSET_FACTOR) - ORBIT_EDGE_INSET
end

local function updatePosition(button, angle)
    local rad = math.rad(angle or 220)
    local radius = getOrbitRadius(button)
    local x = math.cos(rad) * radius
    local y = math.sin(rad) * radius
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function updateAngleFromCursor(button, settings)
    local mx, my = Minimap:GetCenter()
    if not mx or not my then
        return
    end

    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale() or 1
    cx, cy = cx / scale, cy / scale

    local angle = math.deg(math.atan2(cy - my, cx - mx))
    settings.minimap.angle = angle
    updatePosition(button, angle)
end

function addon:SetMinimapAlert(isActive)
    if not self.minimapButton then
        return
    end

    self.minimapButton.alertActive = isActive
    self.minimapButton.pulseTime = 0
    self.minimapButton:SetScale(1.0)

    if isActive then
        self.minimapButton.icon:SetTexture(ICON_RED)
        self.minimapButton.icon:SetVertexColor(1.0, 1.0, 1.0)

        if self.minimapButton.alertGlow then
            self.minimapButton.alertGlow:Show()
            self.minimapButton.alertGlow:SetAlpha(0.20)
        end
    else
        self.minimapButton.icon:SetTexture(ICON_WHITE)
        self.minimapButton.icon:SetVertexColor(1.0, 1.0, 1.0)

        if self.minimapButton.border then
            self.minimapButton.border:SetVertexColor(1.0, 1.0, 1.0)
            self.minimapButton.border:SetAlpha(1.0)
        end

        if self.minimapButton.alertGlow then
            self.minimapButton.alertGlow:SetAlpha(0)
            self.minimapButton.alertGlow:Hide()
        end
    end
end

function addon.InitMinimap(addonSelf)
    local settings = addonSelf:GetSettings()

    local button = CreateFrame("Button", "WOTP_MinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:RegisterForDrag("LeftButton")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture(ICON_WHITE)
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 0)
    button.icon = icon

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT")
    button.border = border

    local alertGlow = button:CreateTexture(nil, "OVERLAY")
    alertGlow:SetTexture(ICON_WHITE)
    alertGlow:SetBlendMode("ADD")
    alertGlow:SetSize(icon:GetWidth(), icon:GetHeight())
    alertGlow:SetPoint("CENTER", icon, "CENTER", 0, 0)
    alertGlow:SetVertexColor(0.25, 0.58, 1.0)
    alertGlow:SetAlpha(0)
    alertGlow:Hide()
    button.alertGlow = alertGlow

    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "LeftButton" then
            addon:ToggleMainWindow()
        else
            local s = addon:GetSettings()
            s.visibleWarnings = not s.visibleWarnings
            addon:Print("Visible warnings: " .. (s.visibleWarnings and "ON" or "OFF"))
            addon:RefreshUI()
        end
    end)

    button:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText("Will of the People")
            GameTooltip:AddLine("Left-click: show/hide window", 0.8, 0.8, 0.8)
            GameTooltip:AddLine("Right-click: toggle visible warnings", 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end
    end)

    button:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    button:SetScript("OnDragStart", function(self)
        self.isDragging = true
    end)

    button:SetScript("OnDragStop", function(self)
        self.isDragging = false
        updateAngleFromCursor(self, settings)
    end)

    button:SetScript("OnUpdate", function(self, elapsed)
        local minimapWidth = Minimap:GetWidth()
        local minimapHeight = Minimap:GetHeight()
        if minimapWidth ~= self.lastMinimapWidth or minimapHeight ~= self.lastMinimapHeight then
            self.lastMinimapWidth = minimapWidth
            self.lastMinimapHeight = minimapHeight
            updatePosition(self, settings.minimap.angle)
        end

        if self.isDragging then
            updateAngleFromCursor(self, settings)
        end

        if not self.alertActive then
            return
        end

        self.pulseTime = (self.pulseTime or 0) + elapsed
        local wave = 0.5 + 0.5 * math.sin(self.pulseTime * 5.5)

        if self.alertGlow then
            self.alertGlow:SetAlpha(0.20 + (0.55 * wave))
        end
    end)

    updatePosition(button, settings.minimap.angle)

    if settings.minimap.hide then
        button:Hide()
    end

    addonSelf.minimapButton = button
end
