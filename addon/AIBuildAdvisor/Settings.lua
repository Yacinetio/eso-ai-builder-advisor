AIBuildAdvisor = AIBuildAdvisor or {}
local ADDON = AIBuildAdvisor

-- User settings. The panel is built with LibAddonMenu-2.0 when it is installed (optional dependency);
-- without it the defaults apply and /aiba settings explains how to get the panel.
local Settings = {}
ADDON.Settings = Settings

Settings.PANEL_NAME = "AIBuildAdvisorSettings"
Settings.FONT_SIZES = { 100, 115, 130 }
Settings.LIMITS = {
    launcherScale = { 50, 200 },
    windowScale = { 60, 130 },
    windowOpacity = { 50, 100 },
}

local function Clamp(value, min, max)
    value = tonumber(value) or 100
    return math.max(min, math.min(max, value))
end

function Settings.Get()
    return ADDON.sv.settings
end

function Settings.Set(key, value)
    local limits = Settings.LIMITS[key]
    if limits then value = Clamp(value, limits[1], limits[2]) end
    ADDON.sv.settings[key] = value
    Settings.ApplyWindow()
end

-- Fonts and colors. Takes effect for controls created afterwards, so a change needs a UI reload.
function Settings.ApplyAppearance()
    local settings = Settings.Get()
    ADDON.Theme.ApplyAppearance(settings.fontSize, settings.highContrast)
end

function Settings.ApplyWindow()
    local ui, settings = ADDON.UI, Settings.Get()
    if not ui.window then return end
    ui.window:SetScale(settings.windowScale / 100)
    ui.window:SetAlpha(settings.windowOpacity / 100)
    ui.launcher:SetScale(settings.launcherScale / 100)
end

function Settings.SetDefaultGoal(goalId)
    ADDON.sv.settings.defaultGoal = goalId
    ADDON.sv.preferences.goal = goalId
    if ADDON.UI.window and ADDON.UI.IsOpen() then ADDON.UI.Refresh() end
end

function Settings.Open()
    local lam = LibAddonMenu2
    if lam and Settings.panel then
        lam:OpenToPanel(Settings.panel)
    else
        ADDON.Print(ADDON.L("SETTINGS_NEED_LAM"))
    end
end

local function BuildOptions()
    local L = ADDON.L
    local settings = Settings.Get()
    local goalNames, goalIds = {}, {}
    for _, goal in ipairs(ADDON.GOALS) do
        goalNames[#goalNames + 1] = L(goal.label)
        goalIds[#goalIds + 1] = goal.id
    end
    local fontNames, fontValues = {}, {}
    for _, percent in ipairs(Settings.FONT_SIZES) do
        fontNames[#fontNames + 1] = percent .. "%"
        fontValues[#fontValues + 1] = percent
    end

    local function Slider(key, name, tooltip)
        local limits = Settings.LIMITS[key]
        return {
            type = "slider", name = name, tooltip = tooltip,
            min = limits[1], max = limits[2], step = 5, decimals = 0,
            getFunc = function() return settings[key] end,
            setFunc = function(value) Settings.Set(key, value) end,
            default = 100,
        }
    end

    return {
        { type = "header", name = L("Window") },
        Slider("windowScale", L("Window scale (%)")),
        Slider("windowOpacity", L("Window opacity (%)")),
        Slider("launcherScale", L("Launcher button scale (%)")),
        {
            type = "checkbox", name = L("Show launcher button"),
            tooltip = L("The draggable button on the HUD. Same as /aiba launcher."),
            getFunc = function() return ADDON.sv.launcher.shown end,
            setFunc = function(value)
                ADDON.sv.launcher.shown = value
                ADDON.UI.RefreshLauncher()
            end,
            default = true,
        },
        { type = "header", name = L("Advisor") },
        {
            type = "dropdown", name = L("Default goal"),
            choices = goalNames, choicesValues = goalIds,
            getFunc = function() return settings.defaultGoal end,
            setFunc = Settings.SetDefaultGoal,
            default = "dps",
        },
        {
            type = "checkbox", name = L("Open results automatically"),
            tooltip = L("Open the AI Advice page when you log in and new results are ready."),
            getFunc = function() return settings.autoOpenResults end,
            setFunc = function(value) settings.autoOpenResults = value end,
            default = true,
        },
        {
            type = "editbox", name = L("AI model"),
            tooltip = L("Model name for the companion's AI provider, e.g. gpt-4o-mini. Leave empty to use the companion default."),
            getFunc = function() return settings.model or "" end,
            setFunc = function(value) settings.model = zo_strtrim(value or "") end,
            isExtraWide = true,
            default = "",
        },
        { type = "header", name = L("Accessibility") },
        {
            type = "dropdown", name = L("Font size"),
            tooltip = L("Large sizes may need a bigger window scale. Requires a UI reload."),
            choices = fontNames, choicesValues = fontValues,
            getFunc = function() return settings.fontSize end,
            setFunc = function(value) settings.fontSize = value end,
            requiresReload = true,
            default = 100,
        },
        {
            type = "checkbox", name = L("High contrast theme"),
            tooltip = L("Black background, white text and bright borders. Requires a UI reload."),
            getFunc = function() return settings.highContrast end,
            setFunc = function(value) settings.highContrast = value end,
            requiresReload = true,
            default = false,
        },
    }
end

function Settings.RegisterPanel()
    local lam = LibAddonMenu2
    if not lam then return end
    Settings.panel = lam:RegisterAddonPanel(Settings.PANEL_NAME, {
        type = "panel",
        name = ADDON.displayName,
        displayName = ADDON.displayName,
        author = "eso-ai-build-advisor",
        version = ADDON.version,
    })
    lam:RegisterOptionControls(Settings.PANEL_NAME, BuildOptions())
end
