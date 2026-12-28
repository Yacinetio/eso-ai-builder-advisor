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
function methods:GetBottom() return 120 end
local mouseY = 70
function GetUIMousePosition() return 0, mouseY end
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
EVENT_MANAGER = { events = {}, updates = {} }
function EVENT_MANAGER:RegisterForEvent(_, event, callback) self.events[event] = callback end
function EVENT_MANAGER:UnregisterForEvent() end
function EVENT_MANAGER:RegisterForUpdate(name, _, callback)
    self.updates[name] = callback
    if name:find("Timer", 1, true) then self.update = callback end
end
function EVENT_MANAGER:UnregisterForUpdate(name) self.updates[name] = nil end
ZO_SavedVars = {}
function ZO_SavedVars:NewAccountWide(_, _, _, defaults) return defaults end
SLASH_COMMANDS = {}
function ZO_CreateStringId(id, text) _G[id] = text end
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

-- Sorting by clicking the column titles (default: newest first)
assert(text("Name1") == "Unpriced" and caption("Sorttime") == "WHEN  v")
click("Sortvalue")
assert(text("Name1") == "Wax" and text("Value1") == "302g" and text("Value3") == "--", "value descending")
assert(caption("Sortvalue") == "VALUE  v")
click("Sortvalue")
assert(text("Value1") == "--" and caption("Sortvalue") == "VALUE  ^", "value ascending")
click("Sortname")
assert(text("Name1") == "Unpriced" and caption("Sortname") == "ITEM  ^", "names start ascending")
click("Sortname")
assert(text("Name1") == "Wax", "names descending")
click("Sortowner")
assert(text("Looter1") == "@friend" and caption("Sortowner") == "LOOTER  ^")
click("Sortquantity")
assert(text("Qty1") == "x4", "quantity descending")
click("Sorttime")
assert(text("Name1") == "Unpriced" and caption("Sorttime") == "WHEN  v", "back to newest first")
click("Sorttime")
assert(text("Name1") == "Wax" and text("Looter1") == "@me", "oldest first")
click("Sorttime")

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
assert(not controls.SessionLootOwnerMenu.hidden and not controls.SessionLootOwnerCatcherHit.hidden, "dropdown opens")
assert(caption("OwnerOpt1") == "Everyone" and caption("OwnerOpt2") == "Only me" and caption("OwnerOpt3") == "Team only")
assert(caption("OwnerOpt4") == "@friend" and controls.SessionLootOwnerOpt5.hidden, "dropdown lists the players")
click("OwnerOpt2")
assert(controls.SessionLootOwnerMenu.hidden and controls.SessionLootOwnerCatcherHit.hidden, "dropdown closes")
assert(caption("Owner") == "Looter: Only me  v" and text("Looter1") == "@me", "only me filter")
click("Owner")
click("OwnerOpt3")
assert(text("Looter1") == "@friend" and controls.SessionLootRow3.hidden, "team filter")
click("Owner")
click("OwnerOpt4")
assert(caption("Owner") == "Looter: @friend  v" and text("Looter1") == "@friend", "one player")
click("Owner")
controls.SessionLootOwnerCatcherHit.handlers.OnMouseUp(controls.SessionLootOwnerCatcherHit, MOUSE_BUTTON_INDEX_LEFT, true)
assert(controls.SessionLootOwnerMenu.hidden and app.owner == app.owner and caption("Owner") == "Looter: @friend  v", "click outside closes")
click("Owner")
click("OwnerOpt1")
assert(app.owner == "all")
click("Owner")
click("OwnerOpt3")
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

-- Stop saves the session in the history and keeps it on screen
assert(controls.SessionLootStop.enabled, "stop is available with loot")
click("Reset")
assert(#app.sv.entries == 3, "discard asks for confirmation")
assert(caption("Reset") == "Click again to discard")
click("Stop")
assert(caption("Reset") == "Discard session" and #app.sv.history == 1, "stop saved and cleared the confirm")
local savedEntries = app.sv.history[1].entries
assert(#app.sv.entries == 3 and not app.sv.recording and app.sv.stopped, "stop keeps the session and ends recording")
assert(text("Name1") == "Wax" and not controls.SessionLootRow1.hidden, "stopped session stays in the table")
assert(text("CardValueAll") == "503g", "stopped session keeps its totals")
assert(text("Timer") == "01:01:02", "stopped timer is frozen")
assert(text("PillLabel") == "STOPPED" and caption("Record") == "New session")
assert(controls.SessionLootStop.enabled == false, "stop is disabled once stopped")
assert(controls.SessionLootLauncherDot.color[1] > 0.8, "launcher dot is amber while not recording")
assert(#savedEntries == 3, "stop saves the run")
assert(app.sv.history[1].drops == 3 and app.sv.history[1].items == 9 and app.sv.history[1].total == 502.5)
loot("Me", item, 1, LOOT_TYPE_ITEM, true)
assert(#app.sv.entries == 3, "nothing is recorded after stop")
click("Record")
assert(app.sv.recording and not app.sv.stopped and #app.sv.entries == 0 and #app.sv.history == 1, "new session starts empty, history kept")
assert(text("Timer") == "00:00:00" and caption("Record") == "Pause")
app:SetRecording(false)
app.minPrice, app.quality = 0, 0
app:StopSession()
assert(#app.sv.history == 1 and not app.sv.stopped, "an empty session is not saved")

-- History page
click("HistoryToggle")
assert(app.view == "history" and not controls.SessionLootHistoryView.hidden and controls.SessionLootMain.hidden)
assert(caption("HistoryToggle") == "Back")
assert(not controls.SessionLootHistoryRow1.hidden and controls.SessionLootHistoryRow2.hidden)
assert(text("HistoryDuration1") == "01:01:02" and text("HistoryDrops1") == "3" and text("HistoryItems1") == "9")
assert(text("HistoryValue1") == "503g" and controls.SessionLootHistoryEmpty.hidden)
click("HistoryView1")
assert(app.view == "loot" and app.viewing == app.sv.history[1], "view a saved run")
assert(text("CardValueAll") == "503g" and text("Name1") == "Unpriced", "saved run is shown in the table")
assert(controls.SessionLootRecord.enabled == false and controls.SessionLootReset.enabled == false, "read only")
assert(text("TTCStatus"):find("read only", 1, true) and not controls.SessionLootLive.hidden)
click("Record")
assert(not app.sv.recording, "cannot record while viewing")
click("Live")
assert(app.viewing == nil and text("CardValueAll") == "0g" and controls.SessionLootLive.hidden)
for i = 1, 2 do
    app:SetRecording(true)
    loot("Me", item, i, LOOT_TYPE_ITEM, true)
    app:StopSession()
end
assert(#app.sv.history == 3 and app.sv.history[1].items == 2, "newest run first")
click("HistoryToggle")
click("HistoryDelete1")
assert(#app.sv.history == 2 and app.sv.history[1].items == 1, "delete one run")
assert(not controls.SessionLootHistoryRow2.hidden and controls.SessionLootHistoryRow3.hidden)
click("ClearHistory")
assert(#app.sv.history == 2 and caption("ClearHistory") == "Click again to clear all", "clear asks to confirm")
click("ClearHistory")
assert(#app.sv.history == 0 and not controls.SessionLootHistoryEmpty.hidden, "clear history")
click("HistoryToggle")
assert(app.view == "loot")
local runs = {}
for i = 1, 30 do SessionLootModel.Archive(runs, { id = i }, 25) end
assert(#runs == 25 and runs[1].id == 30 and runs[25].id == 6, "history is capped")

-- Stacking and discarding
app:SetRecording(true)
loot("Me", item, 2, LOOT_TYPE_ITEM, true)
loot("Friend", item, 5, LOOT_TYPE_ITEM, false)
loot("Me", item, 1, LOOT_TYPE_ITEM, true)
assert(not controls.SessionLootRow3.hidden and controls.SessionLootRow4.hidden, "three separate drops")
click("Stack")
assert(app.sv.stack and caption("Stack") == "Stack items: On")
assert(not controls.SessionLootRow2.hidden and controls.SessionLootRow3.hidden, "stacked per looter")
assert(text("Qty1") ~= text("Qty2"), "stacks have their own quantities")
assert(text("CardValueAll") == "804g", "stacking does not change totals")
assert(text("FilterSummary") == "Showing 1 - 2 of 2 stacks", text("FilterSummary"))
click("Stack")
assert(not app.sv.stack and controls.SessionLootRow3.hidden == false)
click("Reset")
click("Reset")
assert(#app.sv.entries == 0 and #app.sv.history == 0, "discard throws the session away")

local stacked = SessionLootModel.Stack({
    { link = "a", ownerKey = "x", quantity = 2, time = 5, name = "A" },
    { link = "b", ownerKey = "x", quantity = 1, time = 4, name = "B" },
    { link = "a", ownerKey = "x", quantity = 3, time = 3, name = "A" },
    { link = "a", ownerKey = "y", quantity = 1, time = 2, name = "A" },
})
assert(#stacked == 3 and stacked[1].quantity == 5 and stacked[1].time == 5 and stacked[1].drops == 2)
assert(stacked[2].link == "b" and stacked[3].ownerKey == "y", "first appearance order")

-- TTC problems
click("Record")
TamrielTradeCentrePrice = nil
loot("Me", item, 1, LOOT_TYPE_ITEM, true)
assert(text("CardValueAll") == "--", "missing TTC is not zero price")
assert(text("TTCStatus"):find("not found", 1, true))
TamrielTradeCentrePrice = { GetPriceInfo = function() error("price database failed") end }
app:Refresh()
assert(messages[#messages]:find("TTC price lookup failed", 1, true), "TTC errors are surfaced")

-- Scrolling (no pages)
app.minPrice, app.quality = 0, 0
for _ = 1, 20 do loot("Friend", item, 1, LOOT_TYPE_ITEM, false) end
app:Refresh()
assert(text("FilterSummary") == "Showing 1 - 14 of 21 drops", text("FilterSummary"))
assert(not controls.SessionLootScrollThumb.hidden and not controls.SessionLootRow14.hidden)
controls.SessionLootTip1.handlers.OnMouseWheel(nil, -1)
assert(text("FilterSummary") == "Showing 4 - 17 of 21 drops", "wheel scrolls three rows")
controls.SessionLootTip1.handlers.OnMouseWheel(nil, 1)
assert(text("FilterSummary") == "Showing 1 - 14 of 21 drops", "wheel scrolls back")
controls.SessionLootTip1.handlers.OnMouseWheel(nil, 1)
assert(app.scroll == 0, "cannot scroll above the top")
for _ = 1, 10 do controls.SessionLootWindow.handlers.OnMouseWheel(nil, -1) end
assert(text("FilterSummary") == "Showing 8 - 21 of 21 drops" and app.scroll == 7, "cannot scroll past the end")
mouseY = 20
controls.SessionLootScrollHit.handlers.OnMouseDown(nil, MOUSE_BUTTON_INDEX_LEFT)
assert(app.scroll == 0, "bar click jumps to the top")
mouseY = 120
EVENT_MANAGER.updates["SessionLootScrollDrag"]()
assert(app.scroll == 7, "dragging the bar scrolls")
controls.SessionLootScrollHit.handlers.OnMouseUp()
assert(EVENT_MANAGER.updates["SessionLootScrollDrag"] == nil, "drag ends on mouse up")
app.scroll = 5
controls.SessionLootSearch.text = "wax"
controls.SessionLootSearch.handlers.OnTextChanged(controls.SessionLootSearch)
assert(app.scroll == 0, "searching goes back to the top")
controls.SessionLootSearch.text = "nothing like this"
controls.SessionLootSearch.handlers.OnTextChanged(controls.SessionLootSearch)
assert(controls.SessionLootScrollThumb.hidden and text("FilterSummary") == "No drops shown", "no bar when it all fits")
controls.SessionLootSearch.text = ""
controls.SessionLootSearch.handlers.OnTextChanged(controls.SessionLootSearch)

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

-- Key bindings
assert(SI_BINDING_NAME_SESSIONLOOT_TOGGLE_WINDOW and SI_BINDING_NAME_SESSIONLOOT_TOGGLE_RECORDING, "binding names exist")
local bindings = io.open("SessionLoot/Bindings.xml"):read("a")
assert(bindings:find("SESSIONLOOT_TOGGLE_WINDOW", 1, true) and bindings:find("SessionLoot:Toggle()", 1, true))
assert(bindings:find("SESSIONLOOT_TOGGLE_RECORDING", 1, true) and bindings:find("SessionLoot:ToggleRecording()", 1, true))
app:Open("settings")
assert(text("KeyValue1") == "Not set" and text("KeyValue2") == "Not set", "unbound keys")
function ZO_Keybindings_GetBindingStringFromAction(action) return action:find("WINDOW") and "F9" or "Shift+F9" end
app:Open("settings")
assert(text("KeyValue1") == "F9" and text("KeyValue2") == "Shift+F9", "shows the assigned keys")
local before = app.sv.recording
app:ToggleRecording()
assert(app.sv.recording ~= before and messages[#messages]:find("Recording", 1, true), "binding toggles recording")
app:ToggleRecording()
assert(app.sv.recording == before)
local shownMenu
function SCENE_MANAGER:Show(scene) shownMenu = scene end
click("SettingKeys")
assert(app.window.hidden and shownMenu == "gameMenuInGame" and messages[#messages]:find("Keybindings", 1, true), "set keys opens the menu")
SCENE_MANAGER.Show = nil
app:Open("settings")
-- Support tab
SLASH_COMMANDS["/sloot"]("support")
assert(app.view == "support" and not controls.SessionLootSupportView.hidden and controls.SessionLootMain.hidden)
assert(caption("SupportToggle") == "Back" and text("ThanksAccount") == "@Garokt")
local mails = {}
click("SupportMail")
assert(app.window.hidden and messages[#messages]:find("@Garokt", 1, true), "manual mail help without a mail window")
app:Open("support")
MAIL_SEND = { ComposeMailTo = function(_, to, subject) mails[#mails + 1] = { to = to, subject = subject } end }
click("SupportMail")
assert(mails[1].to == "@Garokt" and mails[1].subject:find("Session Loot", 1, true), "compose a mail to the author")
app:Open("support")
click("ContactMail")
assert(mails[2].to == "@Garokt" and mails[2].subject:find("idea", 1, true))
app:Open("support")
click("SupportGift")
assert(app.window.hidden and messages[#messages]:find("Crown Store", 1, true), "gift help")
local shown
function SCENE_MANAGER:Show(scene) shown = scene end
app:Open("support")
click("SupportGift")
assert(shown == "market", "opens the Crown Store")
app:Open("support")
click("SupportToggle")
assert(app.view == "loot" and not controls.SessionLootMain.hidden and controls.SessionLootSupportView.hidden)
app:Toggle()
assert(app.window.hidden)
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
