AIBuildAdvisor = AIBuildAdvisor or {}
local ADDON = AIBuildAdvisor

-- Item links for sets named in builds (eso-hub, saved builds, AI advice), so they can show the game's own item
-- tooltip, open like a linked item in chat, or be linked in chat. Set names are looked up in the Sets
-- collection, which knows every set even if it is not collected yet; crafted sets are not in it, so for those
-- only the pieces you wear are found. Names compare in the client's language.
local Items = {}
ADDON.Items = Items

local MAX_SETS = 3000
local index, byLength, display
local linkCache = {}

local function Clean(name)
    if type(name) ~= "string" or name == "" then return nil end
    local ok, clean = pcall(zo_strformat, "<<1>>", name)
    return ok and type(clean) == "string" and clean or name
end

local function Key(name)
    local key = zo_strlower(zo_strtrim(tostring(name)))
    key = key:gsub("\226\128\153", "'"):gsub("%s*%(%d+%)$", ""):gsub("%s+", " ")
    return key
end
Items.Key = Key

local function BuildIndex()
    index, byLength, display = {}, {}, {}
    if type(GetNextItemSetCollectionId) ~= "function" or type(GetItemSetName) ~= "function" then return end
    local ok = pcall(function()
        local id = GetNextItemSetCollectionId()
        local count = 0
        while id and id ~= 0 and count < MAX_SETS do
            count = count + 1
            local name = Clean(GetItemSetName(id))
            if name then
                local key = Key(name)
                if key ~= "" and not index[key] then
                    index[key] = id
                    display[key] = name
                    byLength[#byLength + 1] = key
                end
            end
            id = GetNextItemSetCollectionId(id)
        end
    end)
    if not ok then index, byLength, display = {}, {}, {} end
    table.sort(byLength, function(a, b) return #a > #b end)
end

function Items.SetId(name)
    if not index then BuildIndex() end
    local key = Key(name or "")
    return index[key] or index[(key:gsub("^perfected ", ""))]
end

local function CollectionLink(setId)
    if type(GetNumItemSetCollectionPieces) ~= "function" then return nil end
    local ok, link = pcall(function()
        local fallback
        for i = 1, GetNumItemSetCollectionPieces(setId) do
            local pieceId, slot = GetItemSetCollectionPieceInfo(setId, i)
            if pieceId then
                local link = GetItemSetCollectionPieceItemLink(pieceId, LINK_STYLE_BRACKETS, ITEM_TRAIT_TYPE_NONE)
                if type(link) == "string" and link ~= "" then
                    if slot == EQUIP_SLOT_CHEST then return link end
                    fallback = fallback or link
                end
            end
        end
        return fallback
    end)
    return ok and link or nil
end

-- A piece of that set you are wearing (also covers crafted sets).
local function WornLink(key)
    for slot = 0, 22 do
        local link = GetItemLink(BAG_WORN, slot)
        if link and link ~= "" then
            local ok, hasSet, setName = pcall(GetItemLinkSetInfo, link, false)
            if ok and hasSet and Key(Clean(setName) or "") == key then return link end
        end
    end
    return nil
end

-- Item link for a set name, or nil when the game does not know that name.
function Items.SetLink(name)
    if type(name) ~= "string" or name == "" then return nil end
    local key = Key(name)
    if linkCache[key] == nil then
        local setId = Items.SetId(name)
        linkCache[key] = (setId and CollectionLink(setId)) or WornLink(key) or false
    end
    return linkCache[key] or nil
end

-- Set names written in a text (e.g. an AI suggestion), longest names first, without overlaps.
function Items.FindSets(text, limit)
    if type(text) ~= "string" or text == "" then return {} end
    if not index then BuildIndex() end
    local lower = Key(text)
    local found, taken = {}, {}
    for _, key in ipairs(byLength) do
        if #found >= (limit or 4) then break end
        if #key >= 4 then
            local first, last = lower:find(key, 1, true)
            if first then
                local free = true
                for _, range in ipairs(taken) do
                    if first <= range[2] and last >= range[1] then free = false end
                end
                local before, after = lower:sub(first - 1, first - 1), lower:sub(last + 1, last + 1)
                if free and not before:match("[%w]") and not after:match("[%w]") then
                    taken[#taken + 1] = { first, last }
                    found[#found + 1] = { name = display[key], first = first }
                end
            end
        end
    end
    table.sort(found, function(a, b) return a.first < b.first end)
    return found
end

function Items.ShowTooltip(control, link)
    InitializeTooltip(ItemTooltip, control, RIGHT, -8, 0, LEFT)
    ItemTooltip:SetLink(link)
end

function Items.HideTooltip()
    ClearTooltip(ItemTooltip)
end

-- Click opens the item like a link clicked in chat; Shift+click puts the link in the chat box.
function Items.Open(link)
    if IsShiftKeyDown() then
        ZO_LinkHandler_InsertLink(link)
        return "chat"
    end
    -- The addon window draws above normal windows; raise the popup so it is not hidden behind it.
    if PopupTooltipTopLevel then
        PopupTooltipTopLevel:SetDrawTier(DT_HIGH)
        PopupTooltipTopLevel:SetDrawLayer(DL_OVERLAY)
        PopupTooltipTopLevel:SetDrawLevel(100)
    end
    ZO_PopupTooltip_SetLink(link)
    return "popup"
end
