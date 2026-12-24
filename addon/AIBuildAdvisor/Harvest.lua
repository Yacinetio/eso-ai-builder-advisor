AIBuildAdvisor = AIBuildAdvisor or {}
local ADDON = AIBuildAdvisor

-- Reagent harvest recorder. Every time you pick up an alchemy reagent plant, the zone and
-- the map position are remembered, so the Reagents tab can tell where each plant is most common.
-- Only your own pickups are stored (in the saved variables); no other addon is needed.
local Harvest = {}
ADDON.Harvest = Harvest

-- Plant reagent item ids (mushrooms, flowers, water plants, Nirnroot).
Harvest.REAGENTS = {}
for _, id in ipairs({ 30148, 30149, 30151, 30152, 30153, 30154, 30155, 30156,
    30157, 30158, 30159, 30160, 30161, 30162, 30163, 30164, 77590,
    30165, 30166, 150672 }) do
    Harvest.REAGENTS[id] = true
end

Harvest.MIN_SAMPLE = 5     -- plants needed in a zone before its percentage is ranked
Harvest.MAX_CELLS = 2000   -- map spots remembered per zone
Harvest.CELLS_PER_AXIS = 100 -- the map is split into 1% x 1% spots
local PIN_TYPE = "AIBA_REAGENT"
local PIN_TEXTURE = "/esoui/art/compass/quest_icon_assisted.dds"

local function Data()
    local sv = ADDON.sv
    sv.harvest = sv.harvest or {}
    local data = sv.harvest
    data.zones = data.zones or {}
    data.names = data.names or {}
    if data.pins == nil then data.pins = true end
    return data
end
Harvest.Data = Data

-- Full-length item link, which the client always accepts.
local function FullLink(itemId)
    return "|H1:item:" .. itemId .. ":0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0:0|h|h"
end

local function Clean(text)
    if type(text) ~= "string" or text == "" then return nil end
    text = zo_strformat("<<1>>", text)
    return text ~= "" and text or nil
end

-- The loot event's own link is tried first, then a generated one.
function Harvest.ItemName(itemId, eventLink)
    local data = Data()
    if data.names[itemId] then return data.names[itemId] end
    for _, link in ipairs({ eventLink or "", FullLink(itemId), "|H1:item:" .. itemId .. ":0:0|h|h" }) do
        if link ~= "" then
            local ok, name = pcall(GetItemLinkName, link)
            name = ok and Clean(name)
            if name then
                data.names[itemId] = name
                return name
            end
        end
    end
    return "Reagent " .. itemId
end

local function ZoneName(mapId)
    for _, fname in ipairs({ "GetMapName", "GetPlayerLocationName", "GetPlayerActiveZoneName" }) do
        local getter = rawget(_G, fname)
        if type(getter) == "function" then
            local ok, name = pcall(getter)
            name = ok and Clean(name)
            if name then return name end
        end
    end
    return "Map " .. mapId
end

local function CurrentMap()
    local okId, mapId = pcall(GetCurrentMapId)
    if not okId or type(mapId) ~= "number" or mapId <= 0 then return nil end
    local name = ZoneName(mapId)
    local okPos, x, y, _, shown = pcall(GetMapPlayerPosition, "player")
    if not okPos or type(x) ~= "number" or type(y) ~= "number" or shown == false or (x == 0 and y == 0) then
        x, y = nil, nil
    end
    return mapId, name, x, y
end
Harvest.CurrentMap = CurrentMap

local function CellKey(x, y)
    local n = Harvest.CELLS_PER_AXIS
    local cx = math.max(0, math.min(n - 1, math.floor(x * n)))
    local cy = math.max(0, math.min(n - 1, math.floor(y * n)))
    return cx .. ":" .. cy
end

-- Stores one pickup. x and y are normalized map coordinates and may be nil.
function Harvest.Record(itemId, quantity, mapId, mapName, x, y, itemLink)
    if not Harvest.REAGENTS[itemId] or not mapId then return false end
    quantity = math.max(1, math.min(10, math.floor(tonumber(quantity) or 1)))
    local data = Data()
    local zone = data.zones[mapId]
    if not zone then
        zone = { name = mapName, total = 0, items = {}, cells = {}, cellCount = 0 }
        data.zones[mapId] = zone
    end
    -- Replace a placeholder name saved earlier ("Map 123") once a real one is known.
    if mapName and not (mapName:match("^Map %d+$") and zone.name) then zone.name = mapName end
    zone.total = zone.total + quantity
    zone.items[itemId] = (zone.items[itemId] or 0) + quantity
    if x and y then
        local key = CellKey(x, y)
        local cell = zone.cells[key]
        if not cell and (zone.cellCount or 0) < Harvest.MAX_CELLS then
            cell = {}
            zone.cells[key] = cell
            zone.cellCount = (zone.cellCount or 0) + 1
        end
        if cell then cell[itemId] = (cell[itemId] or 0) + quantity end
    end
    Harvest.ItemName(itemId, itemLink) -- remember the name
    return true
end

-- ---------------------------------------------------------------------------
-- Statistics
-- ---------------------------------------------------------------------------

-- Recorded reagents, most picked first: { id, name, count, zones }.
function Harvest.Items()
    local totals, zoneCounts = {}, {}
    for _, zone in pairs(Data().zones) do
        for itemId, count in pairs(zone.items) do
            totals[itemId] = (totals[itemId] or 0) + count
            zoneCounts[itemId] = (zoneCounts[itemId] or 0) + 1
        end
    end
    local list = {}
    for itemId, count in pairs(totals) do
        list[#list + 1] = { id = itemId, name = Harvest.ItemName(itemId), count = count, zones = zoneCounts[itemId] }
    end
    table.sort(list, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.id < b.id
    end)
    return list
end

function Harvest.Total()
    local total = 0
    for _, zone in pairs(Data().zones) do total = total + zone.total end
    return total
end

-- The reagent the Reagents tab and the map pins show: the chosen one, else the most picked.
function Harvest.Selected()
    local data = Data()
    if data.selected and Harvest.REAGENTS[data.selected] then
        for _, zone in pairs(data.zones) do
            if zone.items[data.selected] then return data.selected end
        end
    end
    local items = Harvest.Items()
    return items[1] and items[1].id or nil
end

-- Zones where the reagent was picked: share = its plants / all plants picked there.
-- Zones with enough samples come first, ordered by share.
function Harvest.Zones(itemId)
    local list = {}
    for mapId, zone in pairs(Data().zones) do
        local count = zone.items[itemId]
        if count and count > 0 then
            list[#list + 1] = {
                mapId = mapId, name = zone.name, count = count, total = zone.total,
                share = count / math.max(1, zone.total), reliable = zone.total >= Harvest.MIN_SAMPLE,
            }
        end
    end
    table.sort(list, function(a, b)
        if a.reliable ~= b.reliable then return a.reliable end
        if a.share ~= b.share then return a.share > b.share end
        if a.count ~= b.count then return a.count > b.count end
        return a.mapId < b.mapId
    end)
    return list
end

-- Map spots of a zone where the reagent was picked; each spot also knows the plants picked there in total.
function Harvest.Spots(mapId, itemId, limit)
    local zone = Data().zones[mapId]
    local list = {}
    if not zone then return list end
    for key, cell in pairs(zone.cells) do
        local count = cell[itemId]
        if count and count > 0 then
            local total = 0
            for _, n in pairs(cell) do total = total + n end
            local cx, cy = key:match("^(%d+):(%d+)$")
            list[#list + 1] = {
                key = key, count = count, total = total, share = count / total,
                x = (tonumber(cx) + 0.5) / Harvest.CELLS_PER_AXIS, y = (tonumber(cy) + 0.5) / Harvest.CELLS_PER_AXIS,
            }
        end
    end
    table.sort(list, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        if a.share ~= b.share then return a.share > b.share end
        return a.key < b.key
    end)
    if limit then
        while #list > limit do list[#list] = nil end
    end
    return list
end

-- Best places to go for a reagent across every zone: the spots with the most pickups,
-- each with the reagent's share of all plants picked in that zone.
function Harvest.TopSpots(itemId, limit)
    local list = {}
    for mapId, zone in pairs(Data().zones) do
        local share = (zone.items[itemId] or 0) / math.max(1, zone.total)
        for _, spot in ipairs(Harvest.Spots(mapId, itemId)) do
            list[#list + 1] = {
                mapId = mapId, zone = zone.name, x = spot.x, y = spot.y, count = spot.count,
                share = share, zoneTotal = zone.total, reliable = zone.total >= Harvest.MIN_SAMPLE,
            }
        end
    end
    table.sort(list, function(a, b)
        if a.reliable ~= b.reliable then return a.reliable end
        if a.count ~= b.count then return a.count > b.count end
        if a.share ~= b.share then return a.share > b.share end
        if a.mapId ~= b.mapId then return a.mapId < b.mapId end
        return a.x < b.x or (a.x == b.x and a.y < b.y)
    end)
    if limit then
        while #list > limit do list[#list] = nil end
    end
    return list
end

-- Opens the world map on the zone and drops a waypoint on the spot. Returns false if the client refused.
function Harvest.ShowOnMap(mapId, x, y)
    local ok = pcall(function()
        SCENE_MANAGER:Show("worldMap")
        ZO_WorldMap_SetMapById(mapId)
    end)
    if not ok then return false end
    pcall(PingMap, MAP_PIN_TYPE_PLAYER_WAYPOINT, MAP_TYPE_LOCATION_CENTERED, x, y)
    return true
end

function Harvest.Reset()
    local data = Data()
    data.zones = {}
    data.names = {}
    data.selected = nil
    Harvest.RefreshPins()
end

function Harvest.Select(itemId)
    Data().selected = itemId
    Harvest.RefreshPins()
end

function Harvest.SetPins(enabled)
    Data().pins = enabled and true or false
    Harvest.RefreshPins()
end

-- ---------------------------------------------------------------------------
-- World map pins (guarded: the map API differs between game versions)
-- ---------------------------------------------------------------------------
local pinsReady = false

local function AddPins(pinManager)
    local data = Data()
    if not data.pins then return end
    local itemId = Harvest.Selected()
    local mapId = GetCurrentMapId()
    if not itemId or not mapId then return end
    for index, spot in ipairs(Harvest.Spots(mapId, itemId, 60)) do
        pinManager:CreatePin(_G[PIN_TYPE], { itemId = itemId, count = spot.count, total = spot.total, index = index }, spot.x, spot.y)
    end
end

local function PinTooltip(pin)
    local _, tag = pin:GetPinTypeAndTag()
    if type(tag) ~= "table" then return end
    local text = string.format("%s: %d of %d %s", Harvest.ItemName(tag.itemId), tag.count, tag.total,
        ADDON.L("plants picked here"))
    InformationTooltip:AddLine(text)
end

function Harvest.InitPins()
    if pinsReady or type(ZO_WorldMap_AddCustomPin) ~= "function" then return end
    local tooltipMode = ZO_MAP_TOOLTIP_MODE and ZO_MAP_TOOLTIP_MODE.INFORMATION or 1
    local ok = pcall(function()
        ZO_WorldMap_AddCustomPin(PIN_TYPE, AddPins, nil,
            { level = 30, texture = PIN_TEXTURE, size = 28 },
            { creator = PinTooltip, tooltip = tooltipMode })
        ZO_WorldMap_SetCustomPinEnabled(_G[PIN_TYPE], true)
    end)
    pinsReady = ok
    if ok then Harvest.RefreshPins() end
end

function Harvest.RefreshPins()
    if not pinsReady then return end
    pcall(ZO_WorldMap_RefreshCustomPinsOfType, _G[PIN_TYPE])
end

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------
-- EVENT_LOOT_RECEIVED: receivedBy, itemName, quantity, soundCategory, lootType, self, isPickpocketLoot, questItemIcon, itemId
local function OnLootReceived(_, _, itemLink, quantity, _, _, isSelf, isPickpocket, _, itemId)
    if not isSelf or isPickpocket or not Harvest.REAGENTS[itemId] then return end
    local mapId, name, x, y = CurrentMap()
    if Harvest.Record(itemId, quantity, mapId, name, x, y, itemLink) then
        Harvest.RefreshPins()
        local UI = ADDON.UI
        if UI and UI.window and UI.IsOpen() and UI.currentPage == "reagents" then UI.Refresh() end
    end
end

function Harvest.Init()
    Data()
    if EVENT_LOOT_RECEIVED then
        EVENT_MANAGER:RegisterForEvent(ADDON.name .. "_Harvest", EVENT_LOOT_RECEIVED, OnLootReceived)
    end
    EVENT_MANAGER:RegisterForEvent(ADDON.name .. "_HarvestPins", EVENT_PLAYER_ACTIVATED, function()
        EVENT_MANAGER:UnregisterForEvent(ADDON.name .. "_HarvestPins", EVENT_PLAYER_ACTIVATED)
        Harvest.InitPins()
    end)
end
