AIBuildAdvisor = AIBuildAdvisor or {}
local ADDON = AIBuildAdvisor

ADDON.name = "AIBuildAdvisor"
ADDON.displayName = "AI Build Advisor"
ADDON.version = "0.1.0"
ADDON.defaultConnectUrl = "http://localhost:47823/connect"

-- Keybinding label must exist before Bindings.xml is processed.
ZO_CreateStringId("SI_BINDING_NAME_AIBA_TOGGLE_WINDOW", "Toggle AI Build Advisor")

ADDON.GOALS = {
    { id = "dps",    label = "Damage",  icon = "dps",    desc = "Maximize damage output" },
    { id = "tank",   label = "Tank",    icon = "tank",   desc = "Survive and protect the group" },
    { id = "healer", label = "Healer",  icon = "healer", desc = "Heal and buff allies" },
    { id = "hybrid", label = "Solo",    icon = "hybrid", desc = "Self-sufficient for solo play" },
}

ADDON.CONTENT = {
    { id = "trial",    label = "Trials" },
    { id = "dungeon",  label = "Vet Dungeons" },
    { id = "arena",    label = "Arenas" },
    { id = "archive",  label = "Infinite Archive" },
    { id = "overland", label = "Overland" },
    { id = "pvp",      label = "PvP" },
}

ADDON.CHANGE_LEVELS = {
    { id = "minor",    label = "Fine-tune",     level = 1, desc = "Keep my sets and skills. Only traits, enchants, CP, mundus, food and small swaps." },
    { id = "moderate", label = "Rework",        level = 2, desc = "Swap a set or two and several skills, but keep my class identity and weapons." },
    { id = "full",     label = "Full rebuild",  level = 3, desc = "Anything goes. Give me the best build for my goal." },
}

-- Which part of the build the AI reviews.
ADDON.FOCUS = {
    { id = "all",      label = "Whole build" },
    { id = "gear",     label = "Gear & sets" },
    { id = "skills",   label = "Skills & passives" },
    { id = "champion", label = "Champion points" },
    { id = "stats",    label = "Attributes, mundus & food" },
}

local DEFAULTS = {
    preferences = {
        goal = "dps",
        content = "trial",
        changeLevel = "moderate",
        focus = "all",
    },
    settings = {
        launcherScale = 100, -- percent
        windowScale = 100,   -- percent
        windowOpacity = 100, -- percent
        fontSize = 100,      -- percent, applied on UI reload
        highContrast = false, -- applied on UI reload
        defaultGoal = "dps",
        autoOpenResults = true,
        model = "",           -- AI model override, empty = companion default
    },
    request = nil,
    lastSeenResponseId = nil,
    done = { requestId = nil, items = {} },
    window = nil,
    launcher = { shown = true, x = nil, y = nil },
    lastPage = "advisor",
    support = { hidden = false, results = 0 },
    harvest = { pins = true, zones = {}, names = {} },
}

function ADDON.Print(message)
    d("|cDDBB6B[" .. ADDON.displayName .. "]|r " .. tostring(message))
end

-- Localized text. The key is either a message id (lang/en.lua) or the English text itself;
-- lookup order is the client language, then English, then the key.
function ADDON.L(key, ...)
    local strings = ADDON.Strings or {}
    ADDON.language = ADDON.language or ADDON.Collector.GetLanguage()
    local language = strings[ADDON.language]
    local text = (language and language[key]) or (strings.en and strings.en[key]) or key
    if select("#", ...) > 0 then return string.format(text, ...) end
    return text
end

function ADDON.IsGamepadMode()
    return type(IsInGamepadPreferredMode) == "function" and IsInGamepadPreferredMode() == true
end

function ADDON.FindById(list, id)
    for _, entry in ipairs(list) do
        if entry.id == id then return entry end
    end
    return list[1]
end

-- ---------------------------------------------------------------------------
-- Companion data (written by the companion into Data/*.lua, read at UI load)
-- ---------------------------------------------------------------------------
function ADDON.GetStatus()
    return type(AIBuildAdvisor_Status) == "table" and AIBuildAdvisor_Status or nil
end

function ADDON.IsConnected()
    local status = ADDON.GetStatus()
    return status ~= nil and status.connected == true
end

-- "missing" (never reported), "stopped" (reported that it shut down) or "ok".
function ADDON.GetCompanionHealth()
    local status = ADDON.GetStatus()
    if not status then return "missing" end
    if status.companionRunning == false then return "stopped" end
    return "ok"
end

function ADDON.FormatAge(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    if seconds < 60 then return ADDON.L("just now") end
    if seconds < 3600 then return ADDON.L("%d min ago", math.floor(seconds / 60)) end
    if seconds < 86400 then return ADDON.L("%d h ago", math.floor(seconds / 3600)) end
    return ADDON.L("%d d ago", math.floor(seconds / 86400))
end

-- Text like "Last companion update: 5 min ago", or nil when the companion never wrote a status.
function ADDON.GetLastSeenText()
    local status = ADDON.GetStatus()
    if not status or type(status.updatedAt) ~= "number" then return nil end
    return ADDON.L("Last companion update: %s", ADDON.FormatAge(GetTimeStamp() - status.updatedAt))
end

-- "Tokens: 1234 in / 456 out - cost about $0.0123", or nil when the provider reported no usage.
function ADDON.FormatUsage(usage)
    if type(usage) ~= "table" or type(usage.promptTokens) ~= "number" or type(usage.completionTokens) ~= "number" then return nil end
    local text = ADDON.L("Tokens: %d in / %d out", usage.promptTokens, usage.completionTokens)
    if type(usage.costUsd) == "number" then
        text = text .. "  -  " .. ADDON.L("cost about $%s", string.format("%.4f", usage.costUsd))
    end
    return text
end

function ADDON.GetPendingRequest()
    return ADDON.sv and ADDON.sv.request or nil
end

-- Returns the response only when it answers the most recent request.
function ADDON.GetMatchingResponse()
    local request = ADDON.GetPendingRequest()
    local response = AIBuildAdvisor_Response
    if request and type(response) == "table" and response.requestId == request.id then
        return response
    end
    return nil
end

-- "none" | "waiting" | "analyzing" | "error" | "done"
function ADDON.GetRequestState()
    if not ADDON.GetPendingRequest() then return "none" end
    local response = ADDON.GetMatchingResponse()
    if not response then return "waiting" end
    return response.state or "waiting"
end

-- ---------------------------------------------------------------------------
-- "Done" checklist for suggestions of the current response
-- ---------------------------------------------------------------------------
function ADDON.IsSuggestionDone(requestId, index)
    local done = ADDON.sv.done
    return done.requestId == requestId and done.items[index] == true
end

function ADDON.SetSuggestionDone(requestId, index, value)
    local done = ADDON.sv.done
    if done.requestId ~= requestId then
        done.requestId = requestId
        done.items = {}
    end
    done.items[index] = value or nil
end

-- ---------------------------------------------------------------------------
-- Actions
-- ---------------------------------------------------------------------------
function ADDON.ConnectAI()
    local status = ADDON.GetStatus()
    local url = (status and status.connectUrl) or ADDON.defaultConnectUrl
    if type(RequestOpenUnsafeURL) == "function" then
        RequestOpenUnsafeURL(url)
        ADDON.Print(ADDON.L("CONNECT_CONFIRM"))
    else
        ADDON.Print(ADDON.L("CONNECT_URL", url))
    end
end

function ADDON.NewRequest(focus)
    local prefs = ADDON.sv.preferences
    if focus then
        local copy = {}
        for key, value in pairs(prefs) do copy[key] = value end
        copy.focus = focus
        prefs = copy
    end
    local request = ADDON.Collector.Collect(prefs)
    local model = ADDON.sv.settings.model
    if type(model) == "string" and model ~= "" then request.model = model end
    return request
end

-- focus (optional) reviews only one part of the build, e.g. "skills" from the Skills tab;
-- the result page then stays on that tab.
function ADDON.SubmitAnalysis(focus, page)
    ADDON.sv.request = ADDON.NewRequest(focus)
    ADDON.sv.resultPage = page or "advice"
    ADDON.sv.lastPage = ADDON.sv.resultPage
    ADDON.Print(ADDON.L("BUILD_CAPTURED"))
    -- SavedVariables are only flushed to disk on reload/logout.
    zo_callLater(function() ReloadUI("ingame") end, 600)
end

-- Asks the AI about one suggestion of the current results. kind is "why" or "alternative".
function ADDON.SubmitFollowUp(kind, index)
    local response = ADDON.GetMatchingResponse()
    if not response or response.state ~= "done" then return end
    local request = ADDON.NewRequest()
    local previous = ADDON.GetPendingRequest()
    if previous and previous.preferences and previous.preferences.focus then
        request = ADDON.NewRequest(previous.preferences.focus)
    end
    request.followUp = { kind = kind, index = index }
    ADDON.sv.request = request
    ADDON.sv.lastPage = ADDON.sv.resultPage or "advice"
    ADDON.Print(ADDON.L("FOLLOWUP_SENT"))
    zo_callLater(function() ReloadUI("ingame") end, 600)
end

-- Answers received for a suggestion, oldest first.
function ADDON.GetFollowUps(response, index)
    local answers = {}
    if type(response) ~= "table" or type(response.followUps) ~= "table" then return answers end
    for _, answer in ipairs(response.followUps) do
        if answer.index == index then answers[#answers + 1] = answer end
    end
    return answers
end

function ADDON.ReloadForResults()
    ADDON.sv.lastPage = ADDON.sv.resultPage or "advice"
    ReloadUI("ingame")
end

-- Thank-you popup: after the first finished analysis, then every SUPPORT_EVERY analyses, unless turned off.
ADDON.SUPPORT_ACCOUNT = "@Garokt"
ADDON.SUPPORT_EVERY = 5

function ADDON.MarkResponseSeen(response)
    if not (response and response.requestId) or ADDON.sv.lastSeenResponseId == response.requestId then return end
    ADDON.sv.lastSeenResponseId = response.requestId
    local request = ADDON.GetPendingRequest()
    local support = ADDON.sv.support
    if response.state ~= "done" or (request and request.followUp) or support.hidden then return end
    support.results = (support.results or 0) + 1
    if support.results == 1 or support.results % ADDON.SUPPORT_EVERY == 0 then
        -- Let the results render first.
        zo_callLater(function() ADDON.UI.ShowSupport() end, 2500)
    end
end

function ADDON.SupportByMail(subject)
    ADDON.UI.Close()
    if MAIL_SEND and type(MAIL_SEND.ComposeMailTo) == "function" then
        MAIL_SEND:ComposeMailTo(ADDON.SUPPORT_ACCOUNT, subject or "AI Build Advisor - thank you")
    else
        ADDON.Print(ADDON.L("SUPPORT_MAIL_MANUAL", ADDON.SUPPORT_ACCOUNT))
    end
end

function ADDON.SupportByGift()
    ADDON.UI.Close()
    ADDON.Print(ADDON.L("SUPPORT_GIFT_HELP", ADDON.SUPPORT_ACCOUNT))
    local opened = SCENE_MANAGER and pcall(function() SCENE_MANAGER:Show("market") end)
    if not opened then ADDON.Print(ADDON.L("SUPPORT_GIFT_MANUAL")) end
end

function ADDON.HasUnseenResults()
    local response = ADDON.GetMatchingResponse()
    return response ~= nil and response.state == "done" and ADDON.sv.lastSeenResponseId ~= response.requestId
end

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------
local function OnPlayerActivated()
    EVENT_MANAGER:UnregisterForEvent(ADDON.name .. "_Activated", EVENT_PLAYER_ACTIVATED)
    local state = ADDON.GetRequestState()
    if ADDON.HasUnseenResults() then
        ADDON.Print(ADDON.L("RESULTS_READY"))
        if ADDON.sv.settings.autoOpenResults then ADDON.UI.Open(ADDON.sv.resultPage or "advice") end
    elseif state == "waiting" or state == "analyzing" then
        ADDON.Print(ADDON.L("BUILD_SENT"))
    end
    ADDON.UI.RefreshLauncher()
end

local function HandleSlashCommand(args)
    local command = zo_strlower(zo_strtrim(args or ""))
    if command == "" or command == "show" then
        ADDON.UI.Toggle()
    elseif command == "build" or command == "gear" or command == "skills" or command == "champion" or command == "character" then
        ADDON.UI.Open(command == "build" and "gear" or command)
    elseif command == "results" or command == "advice" then
        ADDON.UI.Open("advice")
    elseif command == "compare" then
        ADDON.UI.Open("compare")
    elseif command == "builds" then
        ADDON.UI.Open("builds")
    elseif command == "versus" then
        ADDON.UI.Open("versus")
    elseif command == "library" then
        ADDON.UI.Open("library")
    elseif command == "reagents" then
        ADDON.UI.Open("reagents")
    elseif command == "connect" then
        ADDON.ConnectAI()
    elseif command == "analyze" then
        ADDON.SubmitAnalysis()
    elseif command == "launcher" then
        ADDON.sv.launcher.shown = not ADDON.sv.launcher.shown
        ADDON.UI.RefreshLauncher()
        ADDON.Print(ADDON.sv.launcher.shown and ADDON.L("LAUNCHER_SHOWN") or ADDON.L("LAUNCHER_HIDDEN"))
    elseif command == "settings" then
        ADDON.Settings.Open()
    elseif command == "support" then
        ADDON.UI.Open("support")
    elseif command == "mouse" then
        ADDON.UI.ToggleMouseDebug()
    else
        ADDON.Print(ADDON.L("COMMANDS"))
    end
end

local function OnAddOnLoaded(_, addonName)
    if addonName ~= ADDON.name then return end
    EVENT_MANAGER:UnregisterForEvent(ADDON.name, EVENT_ADD_ON_LOADED)

    ADDON.sv = ZO_SavedVars:NewAccountWide("AIBuildAdvisor_SV", 1, nil, DEFAULTS)
    SLASH_COMMANDS["/aiba"] = HandleSlashCommand

    -- Fonts and colors must be set before any control is created.
    ADDON.Settings.ApplyAppearance()
    ADDON.Harvest.Init()
    ADDON.UI.Init()
    ADDON.Settings.ApplyWindow()
    ADDON.Settings.RegisterPanel()
    EVENT_MANAGER:RegisterForEvent(ADDON.name .. "_Activated", EVENT_PLAYER_ACTIVATED, OnPlayerActivated)
end

EVENT_MANAGER:RegisterForEvent(ADDON.name, EVENT_ADD_ON_LOADED, OnAddOnLoaded)
