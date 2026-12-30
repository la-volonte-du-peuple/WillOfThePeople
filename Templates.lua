local _, addon = ...
local pureRequire = assert(
    addon and addon.Pure and addon.Pure.Require,
    "Templates.lua: addon.Pure.Require is required"
)
local pure = pureRequire(addon, "Templates.lua")

addon.categoryOrder = { "botter", "mafia", "ninja", "service", "potty", "foul" }

addon.categoryLabels = {
    botter = "Botter",
    mafia = "Price-fixer",
    ninja = "Ninja looter",
    service = "Service seller",
    potty = "Potty-mouth",
    foul = "Foul name",
}

local DEFAULT_TEMPLATES = {
    botter = "botting",
    mafia = "market manipulation / coercive pricing behavior",
    ninja = "ninja-looting.",
    service = "service-selling / spamming",
    potty = "inappropriate language",
    foul = "inappropriate character name",
}

local function isBlank(value)
    if type(value) ~= "string" then
        return true
    end

    return strtrim(value) == ""
end

function addon:InitTemplates()
    local settings = self:GetSettings()
    settings.templates = settings.templates or {}

    local templates = settings.templates
    for category, fallback in pairs(DEFAULT_TEMPLATES) do
        if isBlank(templates[category]) then
            templates[category] = fallback
        end
    end
end

function addon:GetTemplate(category)
    local settings = self:GetSettings()
    local templates = settings.templates

    if type(templates) ~= "table" then
        return DEFAULT_TEMPLATES[category] or DEFAULT_TEMPLATES.botter
    end

    local selected = templates[category]
    if isBlank(selected) then
        return DEFAULT_TEMPLATES[category] or DEFAULT_TEMPLATES.botter
    end

    return selected
end

function addon:SetTemplate(category, text)
    if not category or category == "" then
        return
    end

    local cleaned = strtrim(text or "")
    if cleaned == "" then
        return
    end

    self:GetSettings().templates[category] = cleaned

    if self.RefreshUI then
        self:RefreshUI()
    end
end

function addon:BuildReportMessage(category, playerName)
    local template = self:GetTemplate(category)
    return pure.BuildReportMessage(template, category, playerName)
end
