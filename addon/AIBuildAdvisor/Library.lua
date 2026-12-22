AIBuildAdvisor = AIBuildAdvisor or {}
local ADDON = AIBuildAdvisor

-- Community build library: builds shared as JSON files, downloaded by the companion app (`aiba library sync`)
-- and written to Data/Library.lua. The addon only reads them, after the same whitelist cleanup as imported codes.
local Library = {}
ADDON.Library = Library

Library.MAX_ENTRIES = 200
Library.PAGE_SIZE = 5
Library.MAX_CLASSES = 8

local cache

local function Data()
    local data = AIBuildAdvisor_Library
    return type(data) == "table" and data or nil
end

-- All library builds, cleaned and cached until the next reload.
function Library.All()
    if cache then return cache end
    cache = {}
    local data = Data()
    for _, raw in ipairs(data and type(data.builds) == "table" and data.builds or {}) do
        if #cache >= Library.MAX_ENTRIES then break end
        local build = ADDON.Builds.Sanitize(raw)
        if build then cache[#cache + 1] = build end
    end
    return cache
end

function Library.Reset() cache = nil end

-- Where the data came from and when the companion fetched it.
function Library.Info()
    local data = Data()
    return {
        count = #Library.All(),
        updatedAt = data and type(data.updatedAt) == "number" and data.updatedAt or nil,
        source = data and type(data.source) == "string" and data.source or nil,
    }
end

-- Sorted class names that occur in the library.
function Library.Classes()
    local seen, classes = {}, {}
    for _, build in ipairs(Library.All()) do
        if build.class and not seen[build.class] and #classes < Library.MAX_CLASSES then
            seen[build.class] = true
            classes[#classes + 1] = build.class
        end
    end
    table.sort(classes)
    return classes
end

-- Builds of one class (or all of them when `class` is nil), plus the number of pages.
function Library.Filter(class, page)
    local matches = {}
    for _, build in ipairs(Library.All()) do
        if class == nil or build.class == class then matches[#matches + 1] = build end
    end
    local pages = math.max(1, math.ceil(#matches / Library.PAGE_SIZE))
    page = math.min(math.max(1, page or 1), pages)
    local first = (page - 1) * Library.PAGE_SIZE
    local shown = {}
    for i = first + 1, math.min(#matches, first + Library.PAGE_SIZE) do shown[#shown + 1] = matches[i] end
    return shown, pages, page, #matches
end

-- Copies a library build into the player's saved builds. Returns the stored build, or nil and a reason.
function Library.Add(build)
    return ADDON.Builds.Add(build)
end
