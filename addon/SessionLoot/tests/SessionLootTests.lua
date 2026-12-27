dofile("SessionLoot\\Model.lua")

local controls = {}
local methods = {}
function methods:SetText(text) self.text = text end
function methods:GetText() return self.text or "" end
function methods:SetHidden(hidden) self.hidden = hidden end
function methods:IsHidden() return self.hidden end
function methods:SetHandler(name, handler) self.handlers[name] = handler end
function methods:SetScale(value) self.scale = value end
function methods:SetAlpha(value) self.alpha = value end
function methods:SetColor(...) self.color = { ... } end
function methods:ClearAnchors() self.anchors = {} end
function methods:SetAnchor(...)
    local anchors = rawget(self, "anchors") or {}
    self.anchors = anchors
    anchors[#anchors + 1] = { ... }
end
function methods:GetLeft() return 10 end
function methods:GetTop() return 20 end
local meta = { __index = function(_, key) return methods[key] or function() end end }
local function makeControl(name)
    local c = setmetatable({ handlers = {}, hidden = false }, meta)
    controls[name] = c
    return c
end
WINDOW_MANAGER = {}
function WINDOW_MANAGER:CreateTopLevelWindow(name) return makeControl(name) end
function WINDOW_MANAGER:CreateControl(name) return makeControl(name) end
function CreateControlFromVirtual(name) return makeControl(name) end
SCENE_MANAGER = {}
function SCENE_MANAGER:RegisterTopLevel() end
function SCENE_MANAGER:ShowTopLevel(c) c:SetHidden(false) end
function SCENE_MANAGER:HideTopLevel(c) c:SetHidden(true) end
GuiRoot = {}
TOPLEFT, TOPRIGHT, CENTER, RIGHT, LEFT = 1, 2, 3, 9, 10
CT_BACKDROP, CT_LABEL, CT_CONTROL, CT_TEXTURE, DT_HIGH, DL_OVERLAY = 4, 5, 6, 11, 7, 8
TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, TEXT_ALIGN_RIGHT = 0, 1, 2
MOUSE_BUTTON_INDEX_LEFT = 1
EVENT_ADD_ON_LOADED, EVENT_LOOT_RECEIVED, LOOT_TYPE_ITEM, CHAT_CHANNEL_WHISPER = 1, 2, 3, 4
EVENT_MANAGER = { events = {} }
function EVENT_MANAGER:RegisterForEvent(_, event, callback) self.events[event] = callback end
function EVENT_MANAGER:UnregisterForEvent() end
function EVENT_MANAGER:RegisterForUpdate(_, _, callback) self.update = callback end
ZO_SavedVars = {}
function ZO_SavedVars:NewAccountWide(_, _, _, defaults) return defaults end
SLASH_COMMANDS = {}
local messages = {}
function d(text) messages[#messages + 1] = text end
function GetDisplayName() return "@me" end
function GetGroupSize() return 2 end
function GetGroupUnitTagByIndex(i) return "group" .. i end
function GetRawUnitName(tag) return tag == "group1" and "Me" or "Friend" end
function GetUnitDisplayName(tag) return tag == "group1" and "@me" or "@friend" end
function zo_strformat(_, value) return value end
function GetItemLinkName(link) return link:find("item:1:") and "Wax" or "Unpriced" end
function GetItemLinkDisplayQuality(link) return link:find("item:1:") and 4 or 1 end
function GetItemLinkIcon() return "/icon.dds" end
function GetItemQualityColor() return { UnpackRGBA = function() return 1, 1, 1, 1 end } end
ItemTooltip, InformationTooltip = { SetLink = function() end }, {}
local tooltips = {}
function InitializeTooltip(tooltip) tooltips[#tooltips + 1] = tooltip end
function ClearTooltip() end
function SetTooltipText() end
local now = 1000
function GetTimeStamp() return now end
local whispers = {}
CHAT_SYSTEM = {}
function CHAT_SYSTEM:StartTextEntry(text, channel, target)
    whispers[#whispers + 1] = { text = text, channel = channel, target = target }
end
local queries = 0
TamrielTradeCentrePrice = {}
function TamrielTradeCentrePrice:GetPriceInfo(link)
    queries = queries + 1
    if link:find("item:1:") then return { Avg = 100.5 } end
end

local function load()
    dofile("SessionLoot\\SessionLoot.lua")
    EVENT_MANAGER.events[EVENT_ADD_ON_LOADED](nil, "SessionLoot")
end
local function click(name)
    local hit = controls["SessionLoot" .. name .. "Hit"]
    assert(hit, "missing button " .. name)
    hit.handlers.OnMouseUp(nil, MOUSE_BUTTON_INDEX_LEFT, true)
end
local function text(name) return controls["SessionLoot" .. name].text end
local function caption(name) return controls["SessionLoot" .. name .. "Label"].text end

load()
local app = SessionLoot
local item = "|H1:item:1:1:1:0|h|h"
local unknown = "|H1:item:2:1:1:0|h|h"
local function loot(owner, link, qty, kind, isSelf)
    EVENT_MANAGER.events[EVENT_LOOT_RECEIVED](nil, owner, link, qty, nil, kind, isSelf)
end
loot("Me", item, 2, LOOT_TYPE_ITEM, true)
assert(#app.sv.entries == 0, "paused by default")
assert(app.sv.settings.showIcon and not app.sv.settings.autoStart, "default settings")
assert(not controls.SessionLootLauncher.hidden, "launcher visible by default")
assert(app.window.hidden == true, "window starts closed")

-- Opening, empty states and timer
SLASH_COMMANDS["/sloot"]()
assert(not app.window.hidden, "slash command opens the window")
assert(caption("Record") == "Start")
assert(text("PillLabel") == "PAUSED")
assert(text("EmptyTitle") == "Recording is paused")
click("Record")
assert(text("PillLabel") == "RECORDING" and caption("Record") == "Pause")
assert(text("EmptyTitle") == "Waiting for loot")
assert(text("Timer") == "00:00:00")
now = 1062
EVENT_MANAGER.update()
assert(text("Timer") == "00:01:02", "timer updates while recording")
click("Record")
now = 1100
EVENT_MANAGER.update()
assert(text("Timer") == "00:01:02", "paused time excluded")
assert(caption("Record") == "Resume")
click("Record")
now = 4700
EVENT_MANAGER.update()
assert(text("Timer") == "01:01:02", "timer resumes without losing elapsed time")

-- Recording and totals
loot("Me", item, 2, LOOT_TYPE_ITEM, true)
loot("Friend", item, 3, LOOT_TYPE_ITEM, false)
loot("Friend", unknown, 4, LOOT_TYPE_ITEM, false)
loot("Friend", "not a link", 1, LOOT_TYPE_ITEM, false)
loot("Friend", item, 1, 99, false)
loot("Friend", item, 0, LOOT_TYPE_ITEM, false)
assert(#app.sv.entries == 3, "record item events and reject invalid entries")
assert(app.sv.entries[2].owner == "@friend", "resolve group account")
assert(text("CardValueMine") == "201g", text("CardValueMine"))
assert(text("CardValueAll") == "503g", text("CardValueAll"))
assert(text("CardSubAll"):find("4 unpriced", 1, true), text("CardSubAll"))
assert(controls.SessionLootRow1.hidden == false and text("Looter1") == "@friend")
assert(controls.SessionLootEmptyTitle.hidden, "empty state hidden with loot")
assert(controls.SessionLootLauncherDot.color[2] > 0.8, "launcher dot is green while recording")

-- Whisper, hide, filters
click("Whisper2")
assert(whispers[1].target == "@friend" and whispers[1].channel == CHAT_CHANNEL_WHISPER)
assert(whispers[1].text:find(item, 1, true))
app:SetSetting("linkInWhisper", false)
click("Whisper2")
assert(whispers[2].text == "", "optional item link")
click("Hide1")
assert(text("Looter1") == "@me", "hide team member")
assert(text("CardValueAll") == "503g", "hide does not change overall totals")
assert(not controls.SessionLootUnhide.hidden, "unhide chip appears")
click("Unhide")
assert(text("Looter1") == "@friend" and controls.SessionLootUnhide.hidden, "unhide")
click("Owner")
assert(caption("Owner") == "Looter: Only me" and text("Looter1") == "@me", "only me filter")
click("Owner")
assert(text("Looter1") == "@friend" and controls.SessionLootRow3.hidden, "team filter")
controls.SessionLootSearch.text = "wax"
controls.SessionLootSearch.handlers.OnTextChanged(controls.SessionLootSearch)
assert(text("Name1") == "Wax" and controls.SessionLootRow2.hidden, "search filter")
controls.SessionLootSearch.text = "nothing like this"
controls.SessionLootSearch.handlers.OnTextChanged(controls.SessionLootSearch)
assert(text("EmptyTitle") == "No loot matches your filters", "filtered empty state")
controls.SessionLootSearch.text = ""
controls.SessionLootSearch.handlers.OnTextChanged(controls.SessionLootSearch)
app.owner = "all"
click("Price")
assert(caption("Price") == "Min price: 100g")
assert(text("Name1") == "Wax" and controls.SessionLootRow3.hidden, "price excludes unknown")
click("Quality")
assert(caption("Quality") == "Quality: White+")

-- Tooltip on hover
controls.SessionLootTip1.handlers.OnMouseEnter(controls.SessionLootTip1)
assert(#tooltips == 1 and tooltips[1] == ItemTooltip, "item tooltip")

-- Reset
click("Reset")
assert(#app.sv.entries == 3, "reset asks for confirmation")
assert(caption("Reset") == "Click again to reset")
click("Reset")
assert(#app.sv.entries == 0 and not app.sv.recording, "reset clears and pauses")
assert(text("Timer") == "00:00:00", "reset clears timer")
assert(controls.SessionLootLauncherDot.color[1] > 0.8, "launcher dot is amber while paused")

-- TTC problems
click("Record")
TamrielTradeCentrePrice = nil
loot("Me", item, 1, LOOT_TYPE_ITEM, true)
assert(text("CardValueAll") == "--", "missing TTC is not zero price")
assert(text("TTCStatus"):find("not found", 1, true))
TamrielTradeCentrePrice = { GetPriceInfo = function() error("price database failed") end }
app:Refresh()
assert(messages[#messages]:find("TTC price lookup failed", 1, true), "TTC errors are surfaced")

-- Paging
app.minPrice, app.quality = 0, 0
for _ = 1, 10 do loot("Friend", item, 1, LOOT_TYPE_ITEM, false) end
app:Refresh()
assert(text("FilterSummary"):find("Page 1 / 2", 1, true), text("FilterSummary"))
assert(controls.SessionLootPrev.enabled == false and controls.SessionLootNext.enabled, "paging buttons follow the page")
click("Next")
assert(text("FilterSummary"):find("Page 2 / 2", 1, true))
click("Prev")
assert(text("FilterSummary"):find("Page 1 / 2", 1, true))

-- Settings page
click("SettingsToggle")
assert(app.view == "settings" and not controls.SessionLootSettingsView.hidden and controls.SessionLootMain.hidden)
assert(caption("SettingsToggle") == "Back")
assert(caption("SettingToggle1") == "ON" and caption("SettingToggle2") == "OFF")
click("SettingToggle1")
assert(app.sv.settings.showIcon == false and controls.SessionLootLauncher.hidden, "icon can be hidden")
assert(caption("SettingToggle1") == "OFF")
click("SettingToggle1")
assert(app.sv.settings.showIcon and not controls.SessionLootLauncher.hidden, "icon can be shown")
click("SettingToggle2")
assert(app.sv.settings.autoStart == true)
click("SettingToggle3")
assert(app.sv.linkInWhisper == true, "whisper link toggled back on")
click("SettingPlus4")
assert(app.sv.settings.scale == 110 and app.window.scale == 1.1 and text("SettingValue4") == "110%")
for _ = 1, 10 do click("SettingPlus4") end
assert(app.sv.settings.scale == 130, "scale is capped")
for _ = 1, 10 do click("SettingMinus4") end
assert(app.sv.settings.scale == 70, "scale has a floor")
click("SettingMinus5")
assert(app.sv.settings.opacity == 90 and app.window.alpha == 0.9)
click("SettingPos")
assert(app.sv.launcherPos == nil and #controls.SessionLootLauncher.anchors == 1, "launcher position reset")
controls.SessionLootLauncher.handlers.OnMoveStop(controls.SessionLootLauncher)
assert(app.sv.launcherPos.x == 10 and app.sv.launcherPos.y == 20, "launcher position saved")
click("SettingsToggle")
assert(app.view == "loot" and not controls.SessionLootMain.hidden)
SLASH_COMMANDS["/sloot"]("settings")
assert(app.view == "settings")
SLASH_COMMANDS["/sloot"]("icon")
assert(app.sv.settings.showIcon == false and controls.SessionLootLauncher.hidden, "/sloot icon hides")
SLASH_COMMANDS["/sloot"]("icon")
assert(app.sv.settings.showIcon, "/sloot icon shows")

-- Launcher
controls.SessionLootLauncher.handlers.OnMouseEnter(controls.SessionLootLauncher)
assert(tooltips[#tooltips] == InformationTooltip, "launcher tooltip")
local wasHidden = app.window.hidden
controls.SessionLootLauncher.handlers.OnMouseUp(nil, MOUSE_BUTTON_INDEX_LEFT, true)
assert(app.window.hidden ~= wasHidden, "launcher toggles the window")

-- Reload keeps the session, and auto-start resumes a paused one
local saved = app.sv
now = now + 30
function ZO_SavedVars:NewAccountWide() return saved end
load()
SLASH_COMMANDS["/sloot"]()
assert(text("Timer") == "00:00:30", "timer survives a reload")
app = SessionLoot
app:SetRecording(false)
assert(not saved.recording)
assert(saved.settings.autoStart)
load()
assert(saved.recording and saved.startedAt, "auto-start resumes recording at login")

SessionLoot:Contact({ owner = "Unknown player", isSelf = false })
assert(#whispers == 2 and messages[#messages]:find("unavailable", 1, true), "unknown looter is not contacted")
SessionLoot:Contact({ owner = "@me", isSelf = true })
assert(#whispers == 2, "cannot whisper yourself")
assert(queries > 0)
print("Session Loot tests passed")
