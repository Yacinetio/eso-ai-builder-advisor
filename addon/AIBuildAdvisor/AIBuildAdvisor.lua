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

local DEFAULTS = {
    preferences = {
        goal = "dps",
        content = "trial",
        changeLevel = "moderate",
    },
    request = nil,
    lastSeenResponseId = nil,
    done = { requestId = nil, items = {} },
    window = nil,
    launcher = { shown = true, x = nil, y = nil },
    lastPage = "advisor",
}

function ADDON.Print(message)
    d("|cDDBB6B[" .. ADDON.displayName .. "]|r " .. tostring(message))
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
        ADDON.Print("Confirm the dialog to open the sign-in page. The companion app must be running.")
    else
        ADDON.Print("Open this URL in your browser to connect: " .. url)
    end
end

function ADDON.SubmitAnalysis()
    local request = ADDON.Collector.Collect(ADDON.sv.preferences)
    ADDON.sv.request = request
    ADDON.sv.lastPage = "advice"
    ADDON.Print("Build captured. Reloading UI to send it to the companion...")
    -- SavedVariables are only flushed to disk on reload/logout.
    zo_callLater(function() ReloadUI("ingame") end, 600)
end

function ADDON.ReloadForResults()
    ADDON.sv.lastPage = "advice"
    ReloadUI("ingame")
end

function ADDON.MarkResponseSeen(response)
    if response and response.requestId then
        ADDON.sv.lastSeenResponseId = response.requestId
    end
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
        ADDON.Print("Your AI recommendations are ready!")
        ADDON.UI.Open("advice")
    elseif state == "waiting" or state == "analyzing" then
        ADDON.Print("Your build was sent. Press |cDDBB6BCheck for results|r in the Advice tab once the companion is done.")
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
    elseif command == "connect" then
        ADDON.ConnectAI()
    elseif command == "analyze" then
        ADDON.SubmitAnalysis()
    elseif command == "launcher" then
        ADDON.sv.launcher.shown = not ADDON.sv.launcher.shown
        ADDON.UI.RefreshLauncher()
        ADDON.Print("Launcher button " .. (ADDON.sv.launcher.shown and "shown." or "hidden."))
    else
        ADDON.Print("Commands: /aiba [show | character | gear | skills | champion | advice | connect | analyze | launcher]")
    end
end

local function OnAddOnLoaded(_, addonName)
    if addonName ~= ADDON.name then return end
    EVENT_MANAGER:UnregisterForEvent(ADDON.name, EVENT_ADD_ON_LOADED)

    ADDON.sv = ZO_SavedVars:NewAccountWide("AIBuildAdvisor_SV", 1, nil, DEFAULTS)
    SLASH_COMMANDS["/aiba"] = HandleSlashCommand

    ADDON.UI.Init()
    EVENT_MANAGER:RegisterForEvent(ADDON.name .. "_Activated", EVENT_PLAYER_ACTIVATED, OnPlayerActivated)
end

EVENT_MANAGER:RegisterForEvent(ADDON.name, EVENT_ADD_ON_LOADED, OnAddOnLoaded)
