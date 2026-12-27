dofile("SessionLoot\\Model.lua")

local controls = {}
local methods = {}
function methods:SetText(text) self.text = text end
function methods:GetText() return self.text or "" end
function methods:SetHidden(hidden) self.hidden = hidden end
function methods:IsHidden() return self.hidden end
function methods:SetHandler(name, handler) self.handlers[name] = handler end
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
TOPLEFT, TOPRIGHT, CENTER, CT_BACKDROP, CT_LABEL, CT_CONTROL, DT_HIGH, DL_OVERLAY = 1, 2, 3, 4, 5, 6, 7, 8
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

dofile("SessionLoot\\SessionLoot.lua")
EVENT_MANAGER.events[EVENT_ADD_ON_LOADED](nil, "SessionLoot")
local app = SessionLoot
local item = "|H1:item:1:1:1:0|h|h"
local unknown = "|H1:item:2:1:1:0|h|h"
local function loot(owner, link, qty, kind, isSelf)
    EVENT_MANAGER.events[EVENT_LOOT_RECEIVED](nil, owner, link, qty, nil, kind, isSelf)
end
loot("Me", item, 2, LOOT_TYPE_ITEM, true)
assert(#app.sv.entries == 0, "paused by default")
SLASH_COMMANDS["/sloot"]()
controls.SessionLootRecord.handlers.OnClicked()
assert(controls.SessionLootTimer.text == "SESSION  00:00:00")
now = 1062
EVENT_MANAGER.update()
assert(controls.SessionLootTimer.text == "SESSION  00:01:02", "timer updates while recording")
controls.SessionLootRecord.handlers.OnClicked()
now = 1100
EVENT_MANAGER.update()
assert(controls.SessionLootTimer.text == "SESSION  00:01:02", "paused time excluded")
controls.SessionLootRecord.handlers.OnClicked()
now = 4700
EVENT_MANAGER.update()
assert(controls.SessionLootTimer.text == "SESSION  01:01:02", "timer resumes without losing elapsed time")
loot("Me", item, 2, LOOT_TYPE_ITEM, true)
loot("Friend", item, 3, LOOT_TYPE_ITEM, false)
loot("Friend", unknown, 4, LOOT_TYPE_ITEM, false)
loot("Friend", "not a link", 1, LOOT_TYPE_ITEM, false)
loot("Friend", item, 1, 99, false)
loot("Friend", item, 0, LOOT_TYPE_ITEM, false)
assert(#app.sv.entries == 3, "record item events and reject invalid entries")
assert(app.sv.entries[2].owner == "@friend", "resolve group account")
assert(controls.SessionLootSummary.text:find("My loot: 201g", 1, true))
assert(controls.SessionLootSummary.text:find("All: 503g", 1, true))
assert(controls.SessionLootSummary.text:find("4 unpriced", 1, true))
assert(controls.SessionLootRow1.hidden == false and controls.SessionLootLooter1.text == "@friend")

controls.SessionLootWhisper2.handlers.OnClicked()
assert(whispers[1].target == "@friend" and whispers[1].channel == CHAT_CHANNEL_WHISPER)
assert(whispers[1].text:find(item, 1, true))
controls.SessionLootLink.handlers.OnClicked()
controls.SessionLootWhisper2.handlers.OnClicked()
assert(whispers[2].text == "", "optional item link")
controls.SessionLootHide1.handlers.OnClicked()
assert(controls.SessionLootLooter1.text == "@me", "hide team member")
assert(controls.SessionLootSummary.text:find("All: 503g", 1, true), "hide does not change overall totals")
controls.SessionLootUnhide.handlers.OnClicked()
assert(controls.SessionLootLooter1.text == "@friend", "unhide")
controls.SessionLootOwner.handlers.OnClicked()
assert(controls.SessionLootLooter1.text == "@me", "only me filter")
controls.SessionLootOwner.handlers.OnClicked()
assert(controls.SessionLootLooter1.text == "@friend" and controls.SessionLootRow3.hidden, "team filter")
controls.SessionLootSearch.text = "wax"
controls.SessionLootSearch.handlers.OnTextChanged(controls.SessionLootSearch)
assert(controls.SessionLootName1.text == "Wax" and controls.SessionLootRow2.hidden, "search filter")
controls.SessionLootSearch.text = ""
controls.SessionLootSearch.handlers.OnTextChanged(controls.SessionLootSearch)
controls.SessionLootPrice.handlers.OnClicked()
assert(controls.SessionLootName1.text == "Wax" and controls.SessionLootRow2.hidden, "price excludes unknown")

controls.SessionLootReset.handlers.OnClicked()
assert(#app.sv.entries == 3, "reset asks for confirmation")
controls.SessionLootReset.handlers.OnClicked()
assert(#app.sv.entries == 0 and not app.sv.recording, "reset clears and pauses")
assert(controls.SessionLootTimer.text == "SESSION  00:00:00", "reset clears timer")
controls.SessionLootRecord.handlers.OnClicked()
TamrielTradeCentrePrice = nil
loot("Me", item, 1, LOOT_TYPE_ITEM, true)
assert(controls.SessionLootSummary.text:find("1 unpriced", 1, true), "missing TTC is not zero price")
assert(controls.SessionLootTTCStatus.text:find("unavailable", 1, true))
TamrielTradeCentrePrice = { GetPriceInfo = function() error("price database failed") end }
app:Refresh()
assert(messages[#messages]:find("TTC price lookup failed", 1, true), "TTC errors are surfaced")
for _ = 1, 10 do loot("Friend", item, 1, LOOT_TYPE_ITEM, false) end
controls.SessionLootPrice.handlers.OnClicked()
controls.SessionLootPrice.handlers.OnClicked()
controls.SessionLootPrice.handlers.OnClicked()
controls.SessionLootPrice.handlers.OnClicked()
app.owner = "all"
app:Refresh()
assert(controls.SessionLootFilterSummary.text:find("Page 1 / 2", 1, true))
controls.SessionLootNext.handlers.OnClicked()
assert(controls.SessionLootFilterSummary.text:find("Page 2 / 2", 1, true))
local saved = app.sv
now = now + 30
function ZO_SavedVars:NewAccountWide() return saved end
dofile("SessionLoot\\SessionLoot.lua")
EVENT_MANAGER.events[EVENT_ADD_ON_LOADED](nil, "SessionLoot")
SLASH_COMMANDS["/sloot"]()
assert(controls.SessionLootTimer.text == "SESSION  00:00:30", "timer survives a reload")
SessionLoot:Contact({ owner = "Unknown player", isSelf = false })
assert(#whispers == 2 and messages[#messages]:find("unavailable", 1, true), "unknown looter is not contacted")
SessionLoot:Contact({ owner = "@me", isSelf = true })
assert(#whispers == 2, "cannot whisper yourself")
assert(queries > 0)
print("Session Loot tests passed")
