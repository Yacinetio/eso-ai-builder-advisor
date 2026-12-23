AIBuildAdvisor = AIBuildAdvisor or {}
local ADDON = AIBuildAdvisor

-- Build library shown on the Library page. Two sources, both only read and cleaned with the same whitelist as
-- imported codes:
--   * Bundled/EsoHubBuilds.lua: every build listed on eso-hub.com (used with ESO-Hub's permission), shipped with
--     the addon and refreshed by the companion ("aiba library eso-hub").
--   * Data/Library.lua: your own and community builds written by the companion ("aiba library sync").
local Library = {}
ADDON.Library = Library

Library.MAX_ENTRIES = 300
Library.MAX_BUNDLED = 2000
Library.PAGE_SIZE = 5
Library.MAX_CLASSES = 8

-- eso-hub roles, in display order (`tags`: how eso-hub writes them). Builds from other sources fall back to their goal.
Library.ROLES = {
    { id = "Stamina", label = "Stamina DPS", tags = { "Stamina Damage Dealer", "Stamina DD" } },
    { id = "Magicka", label = "Magicka DPS", tags = { "Magicka Damage Dealer", "Magicka DD" } },
    { id = "Tank", label = "Tank" }, { id = "Healer", label = "Healer" }, { id = "Support", label = "Support" },
    { id = "Solo", label = "Solo" }, { id = "dps", label = "Damage" }, { id = "Other", label = "Other" },
}
local GOAL_ROLES = { dps = "dps", tank = "Tank", healer = "Healer", hybrid = "Solo" }

local cache, facets, haystacks

local function Table(value) return type(value) == "table" and value or nil end

local function Sources()
    local data, bundled = Table(AIBuildAdvisor_Library), Table(AIBuildAdvisor_EsoHub)
    return {
        { data = data, max = Library.MAX_ENTRIES },
        { data = bundled, max = Library.MAX_BUNDLED },
    }
end

local function KeyOf(build)
    return build.url or (build.name:lower() .. "|" .. (build.author or ""):lower())
end

local function HasTag(build, tag)
    for _, value in ipairs(build.tags or {}) do
        if value == tag then return true end
    end
    return false
end

local function RoleOf(build)
    for _, role in ipairs(Library.ROLES) do
        if HasTag(build, role.id) then return role.id end
        for _, tag in ipairs(role.tags or {}) do
            if HasTag(build, tag) then return role.id end
        end
    end
    return build.goal and GOAL_ROLES[build.goal] or nil
end

local function ModeOf(build)
    if HasTag(build, "PvP") or build.content == "pvp" then return "PvP" end
    if HasTag(build, "PvE") then return "PvE" end
    return nil
end

-- All library builds (your Data/Library.lua first, then eso-hub), cleaned, without duplicates, cached until reload.
function Library.All()
    if cache then return cache end
    cache, facets, haystacks = {}, {}, {}
    local seen = {}
    for _, source in ipairs(Sources()) do
        local count = 0
        for _, raw in ipairs(source.data and Table(source.data.builds) or {}) do
            if count >= source.max then break end
            local build = ADDON.Builds.Sanitize(raw)
            if build and not seen[KeyOf(build)] then
                seen[KeyOf(build)] = true
                count = count + 1
                cache[#cache + 1] = build
                facets[build] = { order = #cache, role = RoleOf(build), mode = ModeOf(build), subclassing = HasTag(build, "Subclassing") }
            end
        end
    end
    return cache
end

function Library.Reset() cache, facets, haystacks = nil, nil, nil end

-- Number of builds and the newest sync time of both sources.
function Library.Info()
    local updatedAt, source
    for _, entry in ipairs(Sources()) do
        local data = entry.data
        if data and type(data.updatedAt) == "number" and (not updatedAt or data.updatedAt > updatedAt) then
            updatedAt = data.updatedAt
        end
        if data and type(data.source) == "string" then source = source or data.source end
    end
    return { count = #Library.All(), updatedAt = updatedAt, source = source }
end

-- Role, game mode and subclassing of a library build (nil for builds not from the library).
function Library.Facets(build)
    Library.All()
    return facets[build]
end

function Library.RoleLabel(id)
    for _, role in ipairs(Library.ROLES) do
        if role.id == id then return role.label end
    end
    return id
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

-- Roles that occur in the library, in display order.
function Library.Roles()
    local present = {}
    for _, build in ipairs(Library.All()) do
        local role = facets[build].role
        if role then present[role] = true end
    end
    local roles = {}
    for _, role in ipairs(Library.ROLES) do
        if present[role.id] then roles[#roles + 1] = role.id end
    end
    return roles
end

-- Game modes that occur in the library ("PvE", "PvP").
function Library.Modes()
    local present = {}
    for _, build in ipairs(Library.All()) do
        local mode = facets[build].mode
        if mode then present[mode] = true end
    end
    local modes = {}
    for _, mode in ipairs({ "PvE", "PvP" }) do
        if present[mode] then modes[#modes + 1] = mode end
    end
    return modes
end

function Library.HasSubclassing()
    for _, build in ipairs(Library.All()) do
        if facets[build].subclassing then return true end
    end
    return false
end

-- Lower-case text searched by the search box: name, author, class, tags, sets, skills, stars, mundus.
local function Haystack(build)
    local text = haystacks[build]
    if text then return text end
    local parts = { build.name, build.author or "", build.class or "", build.archetype or "", build.mundus or "" }
    for _, tag in ipairs(build.tags or {}) do parts[#parts + 1] = tag end
    for _, set in ipairs(build.sets or {}) do parts[#parts + 1] = set.name end
    for _, bar in ipairs({ "front", "back" }) do
        for _, skill in ipairs(build.skillBars[bar] or {}) do parts[#parts + 1] = skill.name end
    end
    for _, star in ipairs(build.champion or {}) do parts[#parts + 1] = star.name end
    text = table.concat(parts, "\n"):lower()
    haystacks[build] = text
    return text
end

local function Names(list, into)
    for _, entry in ipairs(list or {}) do
        if entry.name then into[entry.name:lower()] = true end
    end
    return into
end

-- How much of `build` the `current` build already has, compared by name (skill slots and set piece counts are ignored).
-- Returns { percent, sets = {have, total}, skills = {have, total}, stars = {have, total} } or nil when there is nothing to compare.
function Library.Match(build, current)
    if not build or not current then return nil end
    local function Count(list, owned)
        local have, total, counted = 0, 0, {}
        for _, entry in ipairs(list or {}) do
            local key = entry.name and entry.name:lower()
            if key and not counted[key] then
                counted[key] = true
                total = total + 1
                if owned[key] then have = have + 1 end
            end
        end
        return { have = have, total = total }
    end
    local skills = {}
    for _, bar in ipairs({ "front", "back" }) do
        for _, skill in ipairs(build.skillBars and build.skillBars[bar] or {}) do skills[#skills + 1] = skill end
    end
    local ownedSkills = {}
    for _, bar in ipairs({ "front", "back" }) do Names(current.skillBars and current.skillBars[bar], ownedSkills) end
    local result = {
        sets = Count(build.sets, Names(current.sets, {})),
        skills = Count(skills, ownedSkills),
        stars = Count(build.champion, Names(current.champion, {})),
    }
    local have = result.sets.have + result.skills.have + result.stars.have
    local total = result.sets.total + result.skills.total + result.stars.total
    if total == 0 then return nil end
    result.percent = math.floor(have * 100 / total + 0.5)
    return result
end

-- Builds matching the filters, one page of them, the number of pages, the page shown and the number of matches.
-- `filters`: { class, role, mode, subclassing = "only"|"none", search, sort = "popular"|"liked"|"match", current }.
-- A plain string is accepted as the class (older callers).
function Library.Filter(filters, page)
    if type(filters) ~= "table" then filters = { class = filters } end
    local all = Library.All()
    local search = type(filters.search) == "string" and filters.search:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
    local words = {}
    for word in search:gmatch("%S+") do words[#words + 1] = word end

    local matches = {}
    for _, build in ipairs(all) do
        local facet = facets[build]
        local ok = (filters.class == nil or build.class == filters.class)
            and (filters.role == nil or facet.role == filters.role)
            and (filters.mode == nil or facet.mode == filters.mode)
            and (filters.subclassing == nil or (filters.subclassing == "only") == facet.subclassing)
        if ok and #words > 0 then
            local text = Haystack(build)
            for _, word in ipairs(words) do
                if not text:find(word, 1, true) then ok = false; break end
            end
        end
        if ok then matches[#matches + 1] = build end
    end

    if filters.sort == "liked" then
        table.sort(matches, function(a, b)
            local la, lb = a.likes or 0, b.likes or 0
            if la ~= lb then return la > lb end
            return facets[a].order < facets[b].order
        end)
    elseif filters.sort == "match" and filters.current then
        local score = {}
        for _, build in ipairs(matches) do
            local match = Library.Match(build, filters.current)
            score[build] = match and match.percent or -1
        end
        table.sort(matches, function(a, b)
            if score[a] ~= score[b] then return score[a] > score[b] end
            return facets[a].order < facets[b].order
        end)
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
