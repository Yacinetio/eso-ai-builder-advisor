-- Strict headless mock of the ESO client API used by the AIBuildAdvisor addon tests.
-- Runs on fengari (Lua 5.3); ESO uses Lua 5.1, so a few 5.1 globals are shimmed.
unpack = unpack or table.unpack
table.maxn = table.maxn or function(t)
    local max = 0
    for k in pairs(t) do if type(k) == "number" and k > max then max = k end end
    return max
end

__log = { chat = {}, reloads = 0, urls = {}, sounds = 0, tooltips = {}, pieceTraits = {} }

-- ---------------------------------------------------------------------------
-- Constants
-- ---------------------------------------------------------------------------
TOPLEFT, TOPRIGHT, BOTTOMLEFT, BOTTOMRIGHT = 3, 9, 6, 12
TOP, BOTTOM, LEFT, RIGHT, CENTER = 1, 4, 2, 8, 128
CT_CONTROL, CT_LABEL, CT_TEXTURE, CT_BACKDROP, CT_TOPLEVELCONTROL, CT_BUTTON = 0, 1, 4, 5, 6, 2
TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP = 0, 1, 2, 0
ORIENTATION_HORIZONTAL = 0
DT_LOW, DT_MEDIUM, DT_HIGH = 0, 1, 2
DL_OVERLAY = 3
MOUSE_BUTTON_INDEX_LEFT = 1
SCENE_SHOWING, SCENE_SHOWN, SCENE_HIDING, SCENE_HIDDEN = "showing", "shown", "hiding", "hidden"
EVENT_ADD_ON_LOADED, EVENT_PLAYER_ACTIVATED = 65536, 131072
EVENT_LOOT_RECEIVED = 131073
SOUNDS = { DEFAULT_CLICK = "Click" }
FRAGMENT_GROUP = { MOUSE_DRIVEN_UI_WINDOW = { "mouse" } }

BAG_WORN = 0
EQUIP_SLOT_HEAD, EQUIP_SLOT_NECK, EQUIP_SLOT_CHEST, EQUIP_SLOT_SHOULDERS = 0, 1, 2, 3
EQUIP_SLOT_MAIN_HAND, EQUIP_SLOT_OFF_HAND, EQUIP_SLOT_WAIST, EQUIP_SLOT_LEGS = 4, 5, 6, 8
EQUIP_SLOT_FEET, EQUIP_SLOT_RING1, EQUIP_SLOT_RING2, EQUIP_SLOT_HAND = 9, 11, 12, 16
EQUIP_SLOT_BACKUP_MAIN, EQUIP_SLOT_BACKUP_OFF = 20, 21
EQUIP_SLOT_POISON, EQUIP_SLOT_BACKUP_POISON = 13, 14
ARMORTYPE_NONE, ARMORTYPE_LIGHT, ARMORTYPE_MEDIUM, ARMORTYPE_HEAVY = 0, 1, 2, 3
WEAPONTYPE_NONE = 0
ITEM_DISPLAY_QUALITY_MYTHIC_OVERRIDE = 6
ITEMTYPE_POTION = 7
SKILL_TYPE_CLASS = 1
HOTBAR_CATEGORY_PRIMARY, HOTBAR_CATEGORY_BACKUP, HOTBAR_CATEGORY_CHAMPION, HOTBAR_CATEGORY_QUICKSLOT_WHEEL = 0, 1, 13, 14
ACTION_TYPE_ABILITY, ACTION_TYPE_CRAFTED_ABILITY = 1, 13
ATTRIBUTE_HEALTH, ATTRIBUTE_MAGICKA, ATTRIBUTE_STAMINA = 1, 2, 3
STAT_HEALTH_MAX, STAT_MAGICKA_MAX, STAT_STAMINA_MAX = 7, 4, 29
STAT_SPELL_POWER, STAT_POWER, STAT_SPELL_CRITICAL, STAT_CRITICAL_STRIKE = 25, 35, 23, 16
STAT_SPELL_PENETRATION, STAT_PHYSICAL_PENETRATION = 33, 34
STAT_MAGICKA_REGEN_COMBAT, STAT_STAMINA_REGEN_COMBAT, STAT_HEALTH_REGEN_COMBAT = 5, 30, 8
STAT_SPELL_RESIST, STAT_PHYSICAL_RESIST, STAT_CRITICAL_RESISTANCE = 13, 22, 47

-- ---------------------------------------------------------------------------
-- Controls (strict: unknown methods, bad argument types and duplicate names error)
-- ---------------------------------------------------------------------------
__controls = {}
local Control = {}
Control.__index = Control

local function assertNumber(value, what)
    assert(type(value) == "number", what .. " must be a number, got " .. type(value))
end

local function newControl(name, parent, ctype)
    assert(type(name) == "string" and name ~= "", "control name must be a non-empty string")
    assert(__controls[name] == nil, "duplicate control name: " .. name)
    local c = setmetatable({
        name = name, parent = parent, ctype = ctype, hidden = false, alpha = 1,
        width = 0, height = 0, anchors = {}, handlers = {}, fontSize = 16, children = {},
    }, Control)
    if parent then parent.children[#parent.children + 1] = c end
    __controls[name] = c
    return c
end

local function stripMarkup(text)
    return (text:gsub("|c%x%x%x%x%x%x", ""):gsub("|r", ""))
end

function Control:GetName() return self.name end
function Control:GetParent() return self.parent end
function Control:SetHidden(hidden) self.hidden = hidden and true or false end
function Control:IsHidden() return self.hidden end
function Control:SetAlpha(alpha) assertNumber(alpha, "alpha"); self.alpha = alpha end
function Control:SetScale(scale) assertNumber(scale, "scale"); self.scale = scale end
function Control:SetText(text)
    assert(text ~= nil, "SetText(nil) on " .. self.name)
    self.text = tostring(text)
end
function Control:GetText() return self.text or "" end
function Control:SetFont(font)
    assert(type(font) == "string", "font must be a string")
    self.font = font
    self.fontSize = tonumber(font:match("|(%d+)|")) or 16
end
function Control:GetTextWidth()
    local longest = 0
    for line in (stripMarkup(self.text or "") .. "\n"):gmatch("(.-)\n") do
        longest = math.max(longest, #line)
    end
    return longest * self.fontSize * 0.5
end
function Control:GetTextHeight()
    local lines = 0
    for line in (stripMarkup(self.text or "") .. "\n"):gmatch("(.-)\n") do
        local width = #line * self.fontSize * 0.5
        lines = lines + ((self.width > 0 and width > self.width) and math.ceil(width / self.width) or 1)
    end
    if self.maxLines and self.maxLines > 0 then lines = math.min(lines, self.maxLines) end
    return lines * self.fontSize * 1.25
end
function Control:SetMaxLineCount(count) assertNumber(count, "line count"); self.maxLines = count end
function Control:SetDimensions(w, h) assertNumber(w, "width"); assertNumber(h, "height"); self.width, self.height = w, h end
function Control:SetWidth(w) assertNumber(w, "width"); self.width = w end
function Control:SetHeight(h) assertNumber(h, "height"); self.height = h end
function Control:GetDimensions() return self.width, self.height end
function Control:GetWidth() return self.width end
function Control:GetHeight() return self.height end
function Control:GetLeft() return 100 end
function Control:GetTop() return 80 end
function Control:SetAnchor(point, relativeTo, relativePoint, x, y)
    assertNumber(point, "anchor point")
    assert(relativeTo == nil or getmetatable(relativeTo) == Control, "anchor target must be a control")
    assert(#self.anchors < 2, "more than two anchors on " .. self.name)
    self.anchors[#self.anchors + 1] = { point, relativeTo, relativePoint, x or 0, y or 0 }
end
function Control:ClearAnchors() self.anchors = {} end
function Control:SetAnchorFill(target) self.anchors = { { "fill", target } } end
local function colorSetter(field)
    return function(self, r, g, b, a)
        assertNumber(r, field .. " r"); assertNumber(g, field .. " g"); assertNumber(b, field .. " b")
        if a ~= nil then assertNumber(a, field .. " a") end
        self[field] = { r, g, b, a or 1 }
    end
end
Control.SetColor = colorSetter("color")
Control.SetCenterColor = colorSetter("centerColor")
Control.SetEdgeColor = colorSetter("edgeColor")
function Control:SetEdgeTexture(file, w, h, size) assertNumber(size, "edge size") end
function Control:SetGradientColors(orientation, ...) assertNumber(orientation, "orientation") end
function Control:SetTexture(path)
    assert(type(path) == "string", "texture path must be a string on " .. self.name)
    self.texture = path
end
function Control:SetMouseEnabled(enabled) self.mouseEnabled = enabled end
function Control:SetMovable(movable) self.movable = movable end
function Control:SetClampedToScreen(clamped) end
function Control:SetDrawTier(tier) assertNumber(tier, "draw tier"); self.drawTier = tier end
function Control:SetDrawLayer(layer) assertNumber(layer, "draw layer"); self.drawLayer = layer end
function Control:SetDrawLevel(level) assertNumber(level, "draw level") end
function Control:SetHorizontalAlignment(a) assertNumber(a, "alignment") end
function Control:SetVerticalAlignment(a) assertNumber(a, "alignment") end
function Control:SetHandler(event, fn)
    assert(type(event) == "string", "handler event must be a string")
    assert(fn == nil or type(fn) == "function", "handler must be a function")
    self.handlers[event] = fn
end
function Control:GetHandler(event) return self.handlers[event] end
function Control:GetNamedChild(suffix) return __controls[self.name .. suffix] end

GuiRoot = newControl("GuiRoot", nil, CT_CONTROL)
GuiRoot:SetDimensions(1920, 1080)

WINDOW_MANAGER = {}
function WINDOW_MANAGER:CreateControl(name, parent, ctype)
    assert(parent ~= nil, "CreateControl requires a parent: " .. tostring(name))
    assertNumber(ctype, "control type")
    return newControl(name, parent, ctype)
end
function WINDOW_MANAGER:CreateTopLevelWindow(name)
    return newControl(name, GuiRoot, CT_TOPLEVELCONTROL)
end
function WINDOW_MANAGER:CreateControlFromVirtual(name, parent, template)
    local c = newControl(name, parent, CT_CONTROL)
    if template == "ZO_ScrollContainer" then
        newControl(name .. "ScrollChild", c, CT_CONTROL)
    elseif template == "ZO_DefaultEditForBackdrop" then
        c.isEdit = true
        c.multiLine = false
    elseif template ~= "ZO_CloseButton" and template ~= "ZO_DefaultButton" then
        error("unknown virtual template " .. tostring(template))
    end
    return c
end
function Control:SetMaxInputChars(count) assertNumber(count, "max chars"); self.maxChars = count end
function Control:SetMultiLine(multi) self.multiLine = multi and true or false end
function Control:SetEditEnabled(enabled) self.editEnabled = enabled and true or false end
function Control:TakeFocus() self.focused = true end
function Control:LoseFocus() self.focused = false end
function Control:HasFocus() return self.focused == true end
function Control:SelectAll() self.selectedAll = true end

-- ---------------------------------------------------------------------------
-- Scenes, fragments, tooltips
-- ---------------------------------------------------------------------------
local Scene = {}
Scene.__index = Scene
function Scene:AddFragment(fragment) assert(fragment and (fragment.control or fragment.Show), "invalid fragment"); self.fragments[#self.fragments + 1] = fragment end
function Scene:AddFragmentGroup(group) assert(type(group) == "table", "invalid fragment group") end
function Scene:RegisterCallback(event, fn) self.callbacks[event] = fn end

SCENE_MANAGER = { scenes = {} }
function SCENE_MANAGER:RegisterTopLevel(control, canSceneHide)
    assert(getmetatable(control) == Control and control.ctype == CT_TOPLEVELCONTROL, "expected top-level control")
    control.registeredTopLevel = true
    control.canSceneHide = canSceneHide
end
function SCENE_MANAGER:ShowTopLevel(control)
    assert(control.registeredTopLevel, "top-level control not registered")
    control:SetHidden(false)
end
function SCENE_MANAGER:HideTopLevel(control)
    assert(control.registeredTopLevel, "top-level control not registered")
    control:SetHidden(true)
end
ZO_Scene = {}
function ZO_Scene:New(name, manager)
    local scene = setmetatable({ name = name, fragments = {}, callbacks = {}, shown = false }, Scene)
    manager.scenes[name] = scene
    return scene
end
function SCENE_MANAGER:Show(name)
    local scene = assert(self.scenes[name], "unknown scene " .. tostring(name))
    for _, f in ipairs(scene.fragments) do
        if f.control then f.control:SetHidden(false) else f:Show() end
    end
    scene.shown = true
    if scene.callbacks.StateChange then scene.callbacks.StateChange(SCENE_HIDDEN, SCENE_SHOWING) end
end
function SCENE_MANAGER:Hide(name)
    local scene = assert(self.scenes[name], "unknown scene " .. tostring(name))
    for _, f in ipairs(scene.fragments) do
        if f.control then f.control:SetHidden(true) else f:Hide() end
    end
    scene.shown = false
end
function SCENE_MANAGER:Toggle(name)
    if self.scenes[name].shown then self:Hide(name) else self:Show(name) end
end

ZO_SimpleSceneFragment = {}
function ZO_SimpleSceneFragment:New(control) return { control = control } end
ZO_HUDFadeSceneFragment = {}
function ZO_HUDFadeSceneFragment:New(control)
    return { control = control, SetHiddenForReason = function(self, reason, hidden) self.control:SetHidden(hidden) end }
end
HUD_SCENE = { AddFragment = function() end }
HUD_UI_SCENE = { AddFragment = function() end }

InformationTooltip = { kind = "info" }
ItemTooltip = { kind = "item", SetLink = function(self, link) assert(type(link) == "string"); __log.tooltips[#__log.tooltips + 1] = link end }
AbilityTooltip = { kind = "ability", SetAbilityId = function(self, id) assertNumber(id, "ability id"); __log.tooltips[#__log.tooltips + 1] = id end }
function InitializeTooltip(tooltip, owner, point, x, y, relativePoint)
    assert(type(tooltip) == "table", "invalid tooltip")
    assert(getmetatable(owner) == Control, "tooltip owner must be a control")
end
function SetTooltipText(tooltip, text) assert(type(text) == "string", "tooltip text must be a string"); __log.tooltips[#__log.tooltips + 1] = text end
function ClearTooltip(tooltip) end
function ZO_Scroll_ResetToTop(scroll) assert(getmetatable(scroll) == Control) end

-- Item set collection: every set known to the game, collected or not. Crafted sets are not in it.
LINK_STYLE_BRACKETS, ITEM_TRAIT_TYPE_NONE = 1, 0
local SET_COLLECTION = {
    { 301, "Pillar of Nirn^n" }, { 302, "Kinras's Wrath" }, { 303, "Order's Wrath" }, { 304, "Perfected Arms of Relequen" },
    { 305, "Arms of Relequen" }, { 306, "Pearlescent Ward" },
}
function GetNextItemSetCollectionId(last)
    if last == nil then return SET_COLLECTION[1][1] end
    for i, set in ipairs(SET_COLLECTION) do
        if set[1] == last then return SET_COLLECTION[i + 1] and SET_COLLECTION[i + 1][1] or nil end
    end
    error("unknown item set id " .. tostring(last))
end
function GetItemSetName(id)
    for _, set in ipairs(SET_COLLECTION) do if set[1] == id then return set[2] end end
    error("unknown item set id " .. tostring(id))
end
function GetNumItemSetCollectionPieces(id) assertNumber(id, "item set id"); return 2 end
function GetItemSetCollectionPieceInfo(id, index)
    assertNumber(index, "piece index")
    return id * 10 + index, index == 2 and EQUIP_SLOT_CHEST or EQUIP_SLOT_HEAD
end
function GetItemSetCollectionPieceItemLink(pieceId, style, trait)
    assertNumber(pieceId, "piece id"); assertNumber(style, "link style"); assertNumber(trait, "trait")
    __log.pieceTraits[#__log.pieceTraits + 1] = pieceId .. ":" .. trait
    return "|H1:item:" .. pieceId .. ":30:1|h|h"
end
__shift = false
function IsShiftKeyDown() return __shift end
__log.popups, __log.chatLinks = {}, {}
function ZO_PopupTooltip_SetLink(link) assert(type(link) == "string"); __log.popups[#__log.popups + 1] = link end
function ZO_LinkHandler_InsertLink(link) assert(type(link) == "string"); __log.chatLinks[#__log.chatLinks + 1] = link end
PopupTooltipTopLevel = {
    SetDrawTier = function(self, v) assertNumber(v, "draw tier") end,
    SetDrawLayer = function(self, v) assertNumber(v, "draw layer") end,
    SetDrawLevel = function(self, v) assertNumber(v, "draw level") end,
}

-- ---------------------------------------------------------------------------
-- Utilities and framework
-- ---------------------------------------------------------------------------
function d(message) __log.chat[#__log.chat + 1] = tostring(message) end
function zo_strformat(fmt, text) return (tostring(text):gsub("%^.*$", "")) end
zo_strlower, zo_strupper = string.lower, string.upper
function zo_strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function ZO_CommaDelimitNumber(n)
    local s = tostring(math.floor(n))
    return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end
function ZO_CreateStringId(id, text) _G[id] = text end
function GetString(prefix, value) return (prefix:gsub("^SI_", "")) .. "_" .. tostring(value) end
function PlaySound(sound) assert(type(sound) == "string"); __log.sounds = __log.sounds + 1 end
function ReloadUI() __log.reloads = __log.reloads + 1 end
function RequestOpenUnsafeURL(url) __log.urls[#__log.urls + 1] = url end
MAIL_SEND = {}
function MAIL_SEND:ComposeMailTo(address, subject) __log.mail = { to = address, subject = subject } end
SLASH_COMMANDS = {}

__timers = {}
function zo_callLater(fn, ms) assertNumber(ms, "delay"); __timers[#__timers + 1] = fn end
function __runTimers()
    local timers = __timers
    __timers = {}
    for _, fn in ipairs(timers) do fn() end
end

EVENT_MANAGER = { events = {} }
function EVENT_MANAGER:RegisterForEvent(name, event, fn)
    self.events[event] = self.events[event] or {}
    self.events[event][name] = fn
end
function EVENT_MANAGER:UnregisterForEvent(name, event)
    if self.events[event] then self.events[event][name] = nil end
end
EVENT_MANAGER.updates = {}
function EVENT_MANAGER:RegisterForUpdate(name, interval, fn)
    assertNumber(interval, "update interval")
    assert(type(fn) == "function", "update callback must be a function")
    self.updates[name] = fn
end
function EVENT_MANAGER:UnregisterForUpdate(name) self.updates[name] = nil end
function __runUpdates()
    for _, fn in pairs(EVENT_MANAGER.updates) do fn() end
end
__mouseOver = nil
function WINDOW_MANAGER:GetMouseOverControl() return __mouseOver end
function __fire(event, ...)
    local handlers = {}
    for _, fn in pairs(EVENT_MANAGER.events[event] or {}) do handlers[#handlers + 1] = fn end
    for _, fn in ipairs(handlers) do fn(event, ...) end
end

local function applyDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if target[k] == nil then
            if type(v) == "table" then
                target[k] = {}
                applyDefaults(target[k], v)
            else
                target[k] = v
            end
        elseif type(v) == "table" and type(target[k]) == "table" then
            applyDefaults(target[k], v)
        end
    end
end

ZO_SavedVars = {}
function ZO_SavedVars:NewAccountWide(svName, version, namespace, defaults)
    _G[svName] = _G[svName] or {}
    local root = _G[svName]
    root.Default = root.Default or {}
    root.Default["@Tester"] = root.Default["@Tester"] or {}
    local account = root.Default["@Tester"]
    account["$AccountWide"] = account["$AccountWide"] or {}
    local data = account["$AccountWide"]
    applyDefaults(data, defaults or {})
    data.version = version
    return data
end

function GetItemQualityColor(quality)
    local colors = { [1] = { 1, 1, 1 }, [2] = { 0.18, 0.78, 0.02 }, [3] = { 0.23, 0.57, 1 }, [4] = { 0.63, 0.18, 0.97 }, [5] = { 0.93, 0.8, 0.13 } }
    local c = colors[quality] or colors[1]
    return { UnpackRGBA = function() return c[1], c[2], c[3], 1 end }
end

-- ---------------------------------------------------------------------------
-- Character fixture: Dark Elf Dragonknight DPS
-- ---------------------------------------------------------------------------
local ITEMS = {
    [EQUIP_SLOT_HEAD] = { "Pillar of Nirn Hat", "Pillar of Nirn", 5, 101 },
    [EQUIP_SLOT_CHEST] = { "Pillar of Nirn Jerkin", "Pillar of Nirn", 5, 102 },
    [EQUIP_SLOT_SHOULDERS] = { "Pauldrons of Kinras", "Kinras's Wrath", 3, 103 },
    [EQUIP_SLOT_HAND] = { "Pillar of Nirn Bracers", "Pillar of Nirn", 5, 104 },
    [EQUIP_SLOT_WAIST] = { "Kinras's Belt", "Kinras's Wrath", 3, 105 },
    [EQUIP_SLOT_LEGS] = { "Pillar of Nirn Breeches", "Pillar of Nirn", 5, 106 },
    [EQUIP_SLOT_FEET] = { "Pillar of Nirn Boots", "Pillar of Nirn", 5, 107 },
    [EQUIP_SLOT_NECK] = { "Kinras's Necklace", "Kinras's Wrath", 3, 108 },
    [EQUIP_SLOT_RING1] = { "Ring of the Wild Hunt", nil, 0, 109 },
    [EQUIP_SLOT_MAIN_HAND] = { "Maelstrom Dual Daggers", nil, 0, 110 },
    [EQUIP_SLOT_POISON] = { "Lethal Poison", nil, 0, 111 },
}
local POTION_LINK = "|H1:item:201:0:0|h|h"
local function itemFromLink(link)
    local id = tonumber(link:match("item:(%d+)"))
    for _, item in pairs(ITEMS) do if item[4] == id then return item end end
end

function GetItemLink(bag, slot)
    local item = ITEMS[slot]
    return item and ("|H1:item:" .. item[4] .. ":363:50|h|h") or ""
end
function GetItemLinkName(link)
    local reagent = __reagentNames[tonumber(link:match("item:(%d+)"))]
    if reagent then return reagent .. "^n" end
    if link == POTION_LINK then return "Crown Tri-Restoration Potion" end
    return itemFromLink(link)[1]
end
function GetItemLinkItemId(link) return itemFromLink(link)[4] end
-- The ring is mythic.
function GetItemLinkDisplayQuality(link)
    local item = itemFromLink(link)
    if item then return item[4] == 109 and 6 or 5 end
    return tonumber(link:match("item:%d+:(%d+)")) == 370 and 5 or 2
end
function GetItemLinkRequiredChampionPoints(link) return 160 end
function GetItemLinkIcon(link) return "/esoui/art/icons/gear_" .. itemFromLink(link)[4] .. ".dds" end
function GetItemLinkTraitInfo(link) return 18, "Divines" end
-- Ids 101-104 are heavy, 105-107 medium, jewelry/weapons/poison have no armor weight.
function GetItemLinkArmorType(link)
    local id = itemFromLink(link)[4]
    if id <= 104 then return ARMORTYPE_HEAVY end
    if id <= 107 then return ARMORTYPE_MEDIUM end
    return ARMORTYPE_NONE
end
function GetItemLinkItemType(link) return link == POTION_LINK and ITEMTYPE_POTION or 1 end
function GetCurrentQuickslot() return 1 end
function GetSlotItemLink(slot, category)
    assert(category == HOTBAR_CATEGORY_QUICKSLOT_WHEEL, "quickslot category expected")
    return POTION_LINK
end
function HasActiveCompanion() return true end
function GetActiveCompanionDefId() return 9245 end
function GetCompanionName(defId) return "Bastian Hallix" end
function GetItemLinkWeaponType(link) return itemFromLink(link)[4] == 110 and 3 or WEAPONTYPE_NONE end
function GetItemLinkEnchantInfo(link) return true, "Glyph of Magicka", "Adds 868 Maximum Magicka" end
function GetItemLinkRequiredLevel(link) return 50 end
function GetItemLinkArmorRating(link, considerCondition) return itemFromLink(link)[4] <= 107 and 1820 or 0 end
function GetItemLinkWeaponPower(link) return itemFromLink(link)[4] == 110 and 1362 or 0 end
function GetItemLinkCondition(link) return 87 end
function IsItemLinkCrafted(link) return itemFromLink(link)[4] % 2 == 0 end
function GetItemLinkNumEnchantCharges(link) return itemFromLink(link)[4] == 110 and 12 or 0 end
function GetItemLinkMaxEnchantCharges(link) return itemFromLink(link)[4] == 110 and 40 or 0 end
function GetItemLinkSetBonusInfo(link, equipped, index)
    local item = itemFromLink(link)
    return index + 1, "Bonus " .. index .. " of " .. item[2]
end
function GetItemLinkSetInfo(link, equipped)
    local item = itemFromLink(link)
    if not item[2] then return false end
    return true, item[2], 4, item[3], 5, 200 + item[3], 0
end

local BARS = {
    [HOTBAR_CATEGORY_PRIMARY] = { [3] = { 1001, "Molten Whip" }, [4] = { 1002, "Barbed Trap" }, [5] = { 1003, "Flames of Oblivion" }, [8] = { 1004, "Standard of Might" } },
    [HOTBAR_CATEGORY_BACKUP] = { [3] = { 1005, "Cephaliarch's Flail" }, [6] = { 1006, "Engulfing Flames" }, [8] = { 1007, "Shooting Star" } },
}
-- Test hook: swap the skill in a bar slot.
function __setBarSkill(category, slot, id, name) BARS[category][slot] = { id, name } end
local CHAMPION = { 2001, 2002, 2003, 2004, 2005, 2006, 2007, 0, 2009, 2010, 2011, 2012 }
local CP_NAMES = { [2001] = "Steed's Blessing", [2002] = "Treasure Hunter", [2003] = "Gilded Fingers", [2004] = "Liquid Efficiency",
    [2005] = "Deadly Aim", [2006] = "Master-at-Arms", [2007] = "Backstabber", [2009] = "Boundless Vitality",
    [2010] = "Rejuvenation", [2011] = "Celerity", [2012] = "Pain's Refuge" }

function GetSlotBoundId(slotIndex, category)
    assertNumber(slotIndex, "slot index")
    if category == HOTBAR_CATEGORY_CHAMPION then return CHAMPION[slotIndex] or 0 end
    local bar = BARS[category]
    return bar and bar[slotIndex] and bar[slotIndex][1] or 0
end
function GetSlotType(slotIndex, category) return ACTION_TYPE_ABILITY end
function GetSlotName(slotIndex, category) local bar = BARS[category]; return bar and bar[slotIndex] and bar[slotIndex][2] or "" end
function GetSlotTexture(slotIndex, category) return "/esoui/art/icons/ability_" .. GetSlotBoundId(slotIndex, category) .. ".dds" end
function GetAbilityName(id) return "Ability " .. id end
function GetAbilityIcon(id) return "/esoui/art/icons/ability_" .. id .. ".dds" end
function GetChampionSkillName(id) return CP_NAMES[id] end
function GetNumPointsSpentOnChampionSkill(id) return 50 end
function GetPlayerChampionPointsEarned() return 1850 end

local SKILLS = {
    { "Class", { { "Ardent Flame", 50, { { "Combustion", true, true, 2 }, { "Warrior's Fury", true, true, 2 }, { "Molten Whip", false, true, 4 }, { "Ash Cloud", false, true, 4 }, { "Barbed Trap", false, true, 4 } } },
                 { "Herald of the Tome", 3, { { "Fated Fortune", true, true, 1 } } } } },
    { "Weapon", { { "Dual Wield", 50, { { "Slaughter", true, true, 2 }, { "Twin Blade and Blunt", true, true, 2 } } },
                  { "Bow", 12, { { "Long Shots", true, false, 0 } } } } },
}
function GetNumSkillTypes() return #SKILLS end
function GetSkillLineClassId(t, l) return (t == SKILL_TYPE_CLASS and l == 2) and 117 or GetUnitClassId() end
function GetNumSkillLines(t) return #SKILLS[t][2] end
function GetSkillLineInfo(t, l) local line = SKILLS[t][2][l]; return line[1], line[2], true, 100 + l end
function GetNumSkillAbilities(t, l) return #SKILLS[t][2][l][3] end
function GetSkillAbilityInfo(t, l, a)
    local ab = SKILLS[t][2][l][3][a]
    return ab[1], "/icon.dds", 1, ab[2], false, ab[3], 1, ab[4]
end
function SlotSkillAbilityInSlot(t, l, a, slot, hotbar)
    assertNumber(slot, "slot")
    assert(SKILLS[t][2][l][3][a][3], "skill not purchased")
    BARS[hotbar][slot] = { 5000 + a, SKILLS[t][2][l][3][a][1] }
end

local STARS = { { 2001, 2002, 2003, 2004, 2020 }, { 2005, 2006, 2007, 2008, 2021 }, { 2009, 2010, 2011, 2012, 2022 } }
CP_NAMES[2008], CP_NAMES[2020], CP_NAMES[2021], CP_NAMES[2022] = "Eye of the Mage", "Fortune's Favor", "Exploiter", "Hardy"
CHAMPION_DISCIPLINE_TYPE_CRAFT, CHAMPION_DISCIPLINE_TYPE_COMBAT, CHAMPION_DISCIPLINE_TYPE_CONDITIONING = 1, 2, 3
function GetNumChampionDisciplines() return #STARS end
function GetChampionDisciplineId(index) return index end
function GetChampionDisciplineType(id) return id end
function GetNumChampionDisciplineSkills(index) return #STARS[index] end
function GetChampionSkillId(index, skillIndex) return STARS[index][skillIndex] end
function WouldChampionSkillNodeBeUnlocked(id, points) return id ~= 2022 end
local pendingChampion
function PrepareChampionPurchaseRequest(includePoints) pendingChampion = {} end
function AddHotbarSlotToChampionPurchaseRequest(slot, id) assert(pendingChampion, "no purchase request"); pendingChampion[slot] = id end
function SendChampionPurchaseRequest()
    assert(pendingChampion, "no purchase request")
    for slot, id in pairs(pendingChampion) do CHAMPION[slot] = id end
    pendingChampion = nil
end
local inCombat = false
function __setInCombat(value) inCombat = value end
function IsUnitInCombat(unit) return inCombat end
function IsUnitDead(unit) return false end

function GetUnitName() return "Ondrel Ashborn" end
function GetUnitClass() return "Dragonknight" end
function GetUnitClassId() return 1 end
function GetClassIcon(id) return "/esoui/art/icons/class/class_dragonknight.dds" end
function GetUnitRace() return "Dark Elf" end
function GetUnitAlliance() return 2 end
function GetAllianceName() return "Ebonheart Pact" end
function GetUnitLevel() return 50 end
function GetUnitChampionPoints() return 1850 end
function GetAPIVersion() return 101047 end
function GetWorldName() return "EU Megaserver" end
function GetAttributeSpentPoints(attribute) return ({ 0, 64, 0 })[attribute] end
function GetAttributeUnspentPoints() return 0 end
function GetPlayerStat(stat) return stat * 1000 + 123 end
local BUFFS = { { "Boon: The Thief", 0, 0, 3001, "/esoui/art/icons/ability_mundusstones_thief.dds" }, { "Ghastly Eye Bowl", 100, 7300, 3002 }, { "Major Resolve", 100, 110, 3003 } }
function GetNumBuffs() return #BUFFS end
function GetUnitBuffInfo(unit, i)
    local b = BUFFS[i]
    return b[1], b[2], b[3], i, 1, b[5] or "/icon.dds", 1, 1, 1, 0, b[4], false, true
end
function GetFrameTimeSeconds() return 110 end
function GetTimeStamp() return 1766400000 end

-- Harvesting: the player's map position, plus a stand-in for the world map's custom pin API.
__reagentNames = { [30157] = "Columbine", [30160] = "Lady's Smock", [30153] = "Blue Entoloma" }
__map = { id = 1, name = "Summerset^n", x = 0.421, y = 0.173 }
function GetCurrentMapId() return __map.id end
function GetMapName() return __map.name end
function GetMapPlayerPosition(unit) assert(unit == "player"); return __map.x, __map.y, 0, true end
__log.pins = { types = {}, refreshes = 0 }
ZO_Scene:New("worldMap", SCENE_MANAGER)
ZO_MAP_TOOLTIP_MODE = { INFORMATION = 1 }
MAP_PIN_TYPE_PLAYER_WAYPOINT, MAP_TYPE_LOCATION_CENTERED = 1, 2
__log.map = {}
function ZO_WorldMap_SetMapById(mapId) assert(type(mapId) == "number"); __log.map.id = mapId end
function PingMap(pinType, mapType, x, y)
    assert(type(x) == "number" and type(y) == "number", "ping needs coordinates")
    __log.map.ping = { x = x, y = y }
end
function ZO_WorldMap_AddCustomPin(pinType, addCallback, resizeCallback, layout, tooltip)
    assert(type(pinType) == "string" and type(addCallback) == "function", "bad custom pin")
    assert(type(layout.texture) == "string" and type(tooltip.creator) == "function", "bad pin layout")
    _G[pinType] = 9000
    __log.pins.types[#__log.pins.types + 1] = pinType
    __log.pins.add = addCallback
end
function ZO_WorldMap_SetCustomPinEnabled(pinType, enabled) assert(type(pinType) == "number"); __log.pins.enabled = enabled end
function ZO_WorldMap_RefreshCustomPinsOfType(pinType)
    assert(type(pinType) == "number")
    __log.pins.refreshes = __log.pins.refreshes + 1
end

-- Test knobs: the client language and the gamepad preference.
__language, __gamepad = "en", false
function GetCVar(name) assert(name == "language.2", "unexpected cvar " .. tostring(name)); return __language end
function IsInGamepadPreferredMode() return __gamepad end

-- Optional LibAddonMenu-2.0 stand-in; tests call __installLam() before loading the addon.
function __installLam()
    __log.lam = { panels = {}, options = {}, opened = {} }
    LibAddonMenu2 = {}
    function LibAddonMenu2:RegisterAddonPanel(id, data)
        local panel = { id = id, data = data }
        __log.lam.panels[id] = panel
        return panel
    end
    function LibAddonMenu2:RegisterOptionControls(id, options) __log.lam.options[id] = options end
    function LibAddonMenu2:OpenToPanel(panel) __log.lam.opened[#__log.lam.opened + 1] = panel.id end
end

-- ---------------------------------------------------------------------------
-- Test helpers
-- ---------------------------------------------------------------------------
function __isVisible(control)
    local c = control
    while c do
        if c.hidden then return false end
        c = c.parent
    end
    return true
end

-- Visible label texts under a control (markup stripped), in creation order.
function __visibleTexts(root)
    local out = {}
    local function walk(c)
        if c.hidden then return end
        if c.text and c.text ~= "" then out[#out + 1] = stripMarkup(c.text) end
        for _, child in ipairs(c.children) do walk(child) end
    end
    walk(root or GuiRoot)
    return table.concat(out, "\n")
end

local function findVisible(text)
    local matches = {}
    for _, c in pairs(__controls) do
        if c.text and stripMarkup(c.text) == text and __isVisible(c) then matches[#matches + 1] = c end
    end
    assert(#matches > 0, "no visible control with text: " .. text)
    assert(#matches == 1, "ambiguous target: " .. text .. " (" .. #matches .. " matches)")
    return matches[1]
end

-- Interactive widgets keep their handlers on an invisible child that fills them (see T.HitArea).
local function handlerOwner(c, event)
    if c.handlers[event] then return c end
    for _, child in ipairs(c.children) do
        local anchor = child.anchors[1]
        if anchor and anchor[1] == "fill" and anchor[2] == c and child.handlers[event] then
            return child
        end
    end
end

-- Clicks the nearest clickable ancestor of the visible label with exactly this text.
function __click(text)
    local c = findVisible(text)
    while c and not handlerOwner(c, "OnMouseUp") and not handlerOwner(c, "OnClicked") do c = c.parent end
    assert(c, "no clickable ancestor for: " .. text)
    local up = handlerOwner(c, "OnMouseUp")
    if up then up.handlers.OnMouseUp(up, MOUSE_BUTTON_INDEX_LEFT, true) else c.handlers.OnClicked(c) end
end

function __hover(text)
    local c = findVisible(text)
    while c and not handlerOwner(c, "OnMouseEnter") do c = c.parent end
    assert(c, "no hoverable ancestor for: " .. text)
    local h = handlerOwner(c, "OnMouseEnter")
    h.handlers.OnMouseEnter(h)
    if h.handlers.OnMouseExit then h.handlers.OnMouseExit(h) end
end

-- Clicks the first visible control showing the given texture (e.g. a checkbox).
function __clickTexture(path)
    local names = {}
    for name, c in pairs(__controls) do
        if c.texture == path and __isVisible(c) and handlerOwner(c, "OnMouseUp") then names[#names + 1] = name end
    end
    table.sort(names)
    assert(#names > 0, "no visible clickable texture " .. path)
    local c = handlerOwner(__controls[names[1]], "OnMouseUp")
    c.handlers.OnMouseUp(c, MOUSE_BUTTON_INDEX_LEFT, true)
end

local function encode(value, seen)
    local t = type(value)
    if t == "nil" then return "null" end
    if t == "boolean" or t == "number" then return tostring(value) end
    if t == "string" then
        return '"' .. value:gsub('[%c"\\]', function(ch)
            return string.format("\\u%04x", ch:byte())
        end) .. '"'
    end
    if t == "table" then
        assert(not seen[value], "cycle in table")
        seen[value] = true
        local n = 0
        for _ in pairs(value) do n = n + 1 end
        local isArray = n > 0 and #value == n
        local parts = {}
        if isArray then
            for _, v in ipairs(value) do parts[#parts + 1] = encode(v, seen) end
            seen[value] = nil
            return "[" .. table.concat(parts, ",") .. "]"
        end
        for k, v in pairs(value) do
            if type(v) ~= "function" then parts[#parts + 1] = encode(tostring(k), seen) .. ":" .. encode(v, seen) end
        end
        seen[value] = nil
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return "null"
end
function __json(value) return encode(value, {}) end
