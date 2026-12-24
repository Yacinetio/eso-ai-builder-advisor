AIBuildAdvisor = AIBuildAdvisor or {}
local ADDON = AIBuildAdvisor

-- Saved builds: snapshots of the current character that can be listed, compared, re-applied
-- (skills and champion stars) and shared as a text code ("AIBA1:" followed by JSON).
local Builds = {}
ADDON.Builds = Builds

Builds.MAX_BUILDS = 12
Builds.CODE_PREFIX = "AIBA1:"
local MAX_CODE_LENGTH = 20000
local MAX_TEXT = 120

-- ---------------------------------------------------------------------------
-- Minimal JSON (strings, numbers, booleans, arrays, objects). Decoding is size and depth limited.
-- ---------------------------------------------------------------------------
local ESCAPES = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function EncodeString(text)
    return '"' .. text:gsub('[%c"\\]', function(ch) return ESCAPES[ch] or string.format("\\u%04x", ch:byte()) end) .. '"'
end

local function IsArray(value)
    if next(value) == nil then return true end
    local count = 0
    for key in pairs(value) do
        if type(key) ~= "number" then return false end
        count = count + 1
    end
    return count == #value
end

local function Encode(value, out)
    local kind = type(value)
    if kind == "string" then
        out[#out + 1] = EncodeString(value)
    elseif kind == "number" then
        out[#out + 1] = value == math.floor(value) and string.format("%d", value) or string.format("%.14g", value)
    elseif kind == "boolean" then
        out[#out + 1] = value and "true" or "false"
    elseif kind == "table" then
        if IsArray(value) then
            out[#out + 1] = "["
            for i, item in ipairs(value) do
                if i > 1 then out[#out + 1] = "," end
                Encode(item, out)
            end
            out[#out + 1] = "]"
        else
            local keys = {}
            for key in pairs(value) do keys[#keys + 1] = tostring(key) end
            table.sort(keys)
            out[#out + 1] = "{"
            for i, key in ipairs(keys) do
                if i > 1 then out[#out + 1] = "," end
                out[#out + 1] = EncodeString(key) .. ":"
                Encode(value[key], out)
            end
            out[#out + 1] = "}"
        end
    else
        out[#out + 1] = "null"
    end
end

function Builds.EncodeJson(value)
    local out = {}
    Encode(value, out)
    return table.concat(out)
end

local function Utf8(codepoint)
    if codepoint < 0x80 then return string.char(codepoint) end
    if codepoint < 0x800 then return string.char(0xC0 + math.floor(codepoint / 64), 0x80 + codepoint % 64) end
    return string.char(0xE0 + math.floor(codepoint / 4096), 0x80 + math.floor(codepoint / 64) % 64, 0x80 + codepoint % 64)
end

local function Decoder(text)
    local pos = 1

    local function skip()
        pos = text:find("[^ \t\r\n]", pos) or (#text + 1)
    end

    local function fail(message) error({ decode = message }, 0) end

    local parseValue

    local function parseString()
        local out = {}
        pos = pos + 1
        while true do
            local char = text:sub(pos, pos)
            if char == "" then fail("unterminated string") end
            if char == '"' then pos = pos + 1; return table.concat(out) end
            if char == "\\" then
                local esc = text:sub(pos + 1, pos + 1)
                local simple = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
                if simple[esc] then
                    out[#out + 1] = simple[esc]
                    pos = pos + 2
                elseif esc == "u" then
                    local hex = text:sub(pos + 2, pos + 5)
                    if not hex:match("^%x%x%x%x$") then fail("bad escape") end
                    out[#out + 1] = Utf8(tonumber(hex, 16))
                    pos = pos + 6
                else
                    fail("bad escape")
                end
            else
                out[#out + 1] = char
                pos = pos + 1
            end
        end
    end

    function parseValue(depth)
        if depth > 8 then fail("too deep") end
        skip()
        local char = text:sub(pos, pos)
        if char == "{" then
            local result = {}
            pos = pos + 1
            skip()
            if text:sub(pos, pos) == "}" then pos = pos + 1; return result end
            while true do
                skip()
                if text:sub(pos, pos) ~= '"' then fail("expected key") end
                local key = parseString()
                skip()
                if text:sub(pos, pos) ~= ":" then fail("expected colon") end
                pos = pos + 1
                result[key] = parseValue(depth + 1)
                skip()
                local nextChar = text:sub(pos, pos)
                pos = pos + 1
                if nextChar == "}" then return result end
                if nextChar ~= "," then fail("expected comma") end
            end
        elseif char == "[" then
            local result = {}
            pos = pos + 1
            skip()
            if text:sub(pos, pos) == "]" then pos = pos + 1; return result end
            while true do
                result[#result + 1] = parseValue(depth + 1)
                skip()
                local nextChar = text:sub(pos, pos)
                pos = pos + 1
                if nextChar == "]" then return result end
                if nextChar ~= "," then fail("expected comma") end
            end
        elseif char == '"' then
            return parseString()
        elseif text:sub(pos, pos + 3) == "true" then
            pos = pos + 4
            return true
        elseif text:sub(pos, pos + 4) == "false" then
            pos = pos + 5
            return false
        elseif text:sub(pos, pos + 3) == "null" then
            pos = pos + 4
            return nil
        end
        local number = text:match("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
        if not number or number == "" or not tonumber(number) then fail("unexpected character") end
        pos = pos + #number
        return tonumber(number)
    end

    return function()
        local value = parseValue(1)
        skip()
        if pos <= #text then fail("trailing characters") end
        return value
    end
end

function Builds.DecodeJson(text)
    local ok, result = pcall(Decoder(text))
    if ok then return result end
    return nil, type(result) == "table" and result.decode or "invalid JSON"
end

-- ---------------------------------------------------------------------------
-- Snapshots
-- ---------------------------------------------------------------------------
local function Text(value, max)
    max = max or MAX_TEXT
    if type(value) ~= "string" or value == "" then return nil end
    return #value > max and value:sub(1, max) or value
end

local function Whole(value, min, max)
    if type(value) ~= "number" or value ~= math.floor(value) or value < min or value > max then return nil end
    return value
end

-- Combat stats a build can carry, in display order.
Builds.STATS = {
    { key = "maxHealth", label = "Max Health" }, { key = "maxMagicka", label = "Max Magicka" },
    { key = "maxStamina", label = "Max Stamina" }, { key = "weaponDamage", label = "Weapon Damage" },
    { key = "spellDamage", label = "Spell Damage" }, { key = "weaponCritical", label = "Weapon Critical" },
    { key = "spellCritical", label = "Spell Critical" }, { key = "physPenetration", label = "Physical Penetration" },
    { key = "spellPenetration", label = "Spell Penetration" }, { key = "magickaRecovery", label = "Magicka Recovery" },
    { key = "staminaRecovery", label = "Stamina Recovery" }, { key = "healthRecovery", label = "Health Recovery" },
    { key = "physResistance", label = "Physical Resistance" }, { key = "spellResistance", label = "Spell Resistance" },
    { key = "critResistance", label = "Critical Resistance" },
}
local MAX_STATS = 24

local function SanitizeStats(raw)
    if type(raw) ~= "table" then return nil end
    local out, count = {}, 0
    for key, value in pairs(raw) do
        if count < MAX_STATS and type(key) == "string" and #key <= 24 and key:find("^%a%w*$")
            and type(value) == "number" and value == value and value >= 0 and value <= 100000000 then
            out[key] = math.floor(value * 100 + 0.5) / 100
            count = count + 1
        end
    end
    return count > 0 and out or nil
end

local function SanitizeAttributes(raw)
    if type(raw) ~= "table" then return nil end
    local out = {
        health = Whole(raw.health, 0, 64), magicka = Whole(raw.magicka, 0, 64), stamina = Whole(raw.stamina, 0, 64),
    }
    return next(out) and out or nil
end

local function SanitizeTags(raw)
    if type(raw) ~= "table" then return nil end
    local out = {}
    for _, tag in ipairs(raw) do
        local text = Text(tag, 24)
        if text and #out < 6 then out[#out + 1] = text end
    end
    return #out > 0 and out or nil
end

local function SanitizeBar(list)
    local out = {}
    for _, entry in ipairs(type(list) == "table" and list or {}) do
        local slot, name = Whole(type(entry) == "table" and entry.slot, 3, 8), type(entry) == "table" and Text(entry.name)
        if slot and name and #out < 6 then out[#out + 1] = { slot = slot, name = name } end
    end
    return out
end

-- Rebuilds a build from untrusted data, keeping only known fields of the expected type and size.
function Builds.Sanitize(raw)
    if type(raw) ~= "table" then return nil end
    local name = Text(raw.name)
    if not name then return nil end
    local build = {
        name = name,
        savedAt = Whole(raw.savedAt, 0, 4102444800),
        class = Text(raw.class),
        level = Whole(raw.level, 0, 100),
        championPoints = Whole(raw.championPoints, 0, 100000),
        likes = Whole(raw.likes, 0, 10000000),
        gear = {}, sets = {},
        skillBars = {
            front = SanitizeBar(type(raw.skillBars) == "table" and raw.skillBars.front),
            back = SanitizeBar(type(raw.skillBars) == "table" and raw.skillBars.back),
        },
        champion = {},
        author = Text(raw.author, 60),
        url = type(raw.url) == "string" and #raw.url <= 200 and raw.url:find("^https://[^%s\"<>]+$") and raw.url or nil,
        notes = Text(raw.notes, 400),
        goal = Text(raw.goal, 24),
        content = Text(raw.content, 24),
        archetype = Text(raw.archetype, 80),
        summary = Text(raw.summary, 400),
        mundus = Text(raw.mundus, 60),
        food = Text(raw.food, 80),
        tags = SanitizeTags(raw.tags),
        stats = SanitizeStats(raw.stats),
        attributes = SanitizeAttributes(raw.attributes),
    }
    for _, item in ipairs(type(raw.gear) == "table" and raw.gear or {}) do
        local slot, itemName = type(item) == "table" and Text(item.slot), type(item) == "table" and Text(item.name)
        if slot and itemName and #build.gear < 16 then
            build.gear[#build.gear + 1] = {
                slot = slot, name = itemName, set = Text(item.set), trait = Text(item.trait), enchant = Text(item.enchant),
                armorType = Text(item.armorType), weaponType = Text(item.weaponType),
            }
        end
    end
    for _, set in ipairs(type(raw.sets) == "table" and raw.sets or {}) do
        local setName = type(set) == "table" and Text(set.name)
        if setName and #build.sets < 10 then
            build.sets[#build.sets + 1] = { name = setName, equipped = Whole(set.equipped, 0, 12), max = Whole(set.max, 0, 12) }
        end
    end
    for _, star in ipairs(type(raw.champion) == "table" and raw.champion or {}) do
        local slot, starName = Whole(type(star) == "table" and star.slot, 1, 12), type(star) == "table" and Text(star.name)
        if slot and starName and #build.champion < 12 then build.champion[#build.champion + 1] = { slot = slot, name = starName } end
    end
    return build
end

function Builds.Snapshot(name)
    local C = ADDON.Collector
    local gear, sets = C.CollectGear()
    local character = C.CollectCharacter()
    local champion = C.CollectChampion()
    local slotted = {}
    for _, star in ipairs(champion.slotted) do slotted[#slotted + 1] = { slot = star.slot, name = star.name } end
    local consumables = C.CollectConsumables(C.CollectBuffs())
    return Builds.Sanitize({
        name = name,
        savedAt = GetTimeStamp(),
        class = character.class,
        level = character.level,
        championPoints = character.championPoints,
        gear = gear,
        sets = sets,
        skillBars = C.CollectSkillBars(),
        champion = slotted,
        stats = C.CollectStats(),
        attributes = C.CollectAttributes(),
        mundus = consumables.mundus,
        food = consumables.food,
    })
end

-- ---------------------------------------------------------------------------
-- Storage
-- ---------------------------------------------------------------------------
function Builds.List()
    ADDON.sv.builds = ADDON.sv.builds or {}
    return ADDON.sv.builds
end

local function IndexOf(name)
    for index, build in ipairs(Builds.List()) do
        if zo_strlower(build.name) == zo_strlower(name) then return index end
    end
    return nil
end

local function UniqueName(name)
    if not IndexOf(name) then return name end
    for n = 2, 99 do
        local candidate = string.format("%s (%d)", name:sub(1, MAX_TEXT - 6), n)
        if not IndexOf(candidate) then return candidate end
    end
    return name
end

-- Saves the live character under this name. Returns "saved" | "updated" or nil, reason.
function Builds.Save(name)
    name = Text(zo_strtrim(tostring(name or "")))
    if not name then return nil, "Give the build a name first." end
    local build = Builds.Snapshot(name)
    local index = IndexOf(name)
    if index then
        Builds.List()[index] = build
        return "updated"
    end
    if #Builds.List() >= Builds.MAX_BUILDS then
        return nil, string.format("You can keep %d builds. Delete one first.", Builds.MAX_BUILDS)
    end
    table.insert(Builds.List(), build)
    return "saved"
end

-- Replaces the build at this index with the live character, keeping its name.
function Builds.Update(index)
    local existing = Builds.List()[index]
    if not existing then return false end
    Builds.List()[index] = Builds.Snapshot(existing.name)
    return true
end

function Builds.Delete(index)
    if not Builds.List()[index] then return false end
    table.remove(Builds.List(), index)
    return true
end

-- Adds a copy of an already known build (for example from the community library). Returns it, or nil and a reason.
function Builds.Add(build)
    if #Builds.List() >= Builds.MAX_BUILDS then
        return nil, string.format("You can keep %d builds. Delete one first.", Builds.MAX_BUILDS)
    end
    local copy = Builds.Sanitize(build)
    if not copy then return nil, "This build is damaged." end
    copy.name = UniqueName(copy.name)
    copy.savedAt = GetTimeStamp()
    table.insert(Builds.List(), copy)
    return copy
end

-- ---------------------------------------------------------------------------
-- Share codes
-- ---------------------------------------------------------------------------
function Builds.Encode(build)
    return Builds.CODE_PREFIX .. Builds.EncodeJson(build)
end

-- Returns a clean build, or nil and a short reason.
function Builds.Decode(code)
    code = zo_strtrim(tostring(code or ""))
    if code == "" then return nil, "Paste a build code first." end
    if #code > MAX_CODE_LENGTH then return nil, "That code is too long to be a build." end
    if code:sub(1, #Builds.CODE_PREFIX) ~= Builds.CODE_PREFIX then return nil, "This is not an AI Build Advisor code." end
    local raw, err = Builds.DecodeJson(code:sub(#Builds.CODE_PREFIX + 1))
    if raw == nil then return nil, "The code is damaged (" .. tostring(err) .. ")." end
    local build = Builds.Sanitize(raw)
    if not build then return nil, "The code has no build in it." end
    return build
end

-- ---------------------------------------------------------------------------
-- Plain-text builds, e.g. copied by hand from a build guide website:
--   Name: Stamina Arcanist
--   Sets: Pillar of Nirn, Kinras's Wrath
--   Front bar: Skill 1, Skill 2, ...
--   Back bar:
--   - Skill 1
--   Champion: Deadly Aim, Fighting Finesse, Boundless Vitality
-- Headings may hold the values on the same line or on the lines below.
-- ---------------------------------------------------------------------------
Builds.TEXT_TEMPLATE = table.concat({
    "Name: ", "Class: ", "Role: ", "Sets: ", "Front bar: ", "Back bar: ",
    "Warfare: ", "Fitness: ", "Craft: ", "Mundus: ", "Food: ", "Source: ",
}, "\n")

local TEXT_KEYS = {
    name = "name", build = "name", ["build name"] = "name", title = "name",
    class = "class", role = "goal", goal = "goal",
    sets = "sets", set = "sets", ["gear sets"] = "sets", gear = "sets",
    ["front bar"] = "front", front = "front", frontbar = "front", ["bar 1"] = "front", ["main bar"] = "front", ["action bar 1"] = "front",
    ["back bar"] = "back", back = "back", backbar = "back", ["bar 2"] = "back", ["swap bar"] = "back", ["action bar 2"] = "back",
    champion = "champion", ["champion points"] = "champion", cp = "champion", stars = "champion", ["champion stars"] = "champion",
    warfare = "warfare", blue = "warfare", fitness = "fitness", red = "fitness", craft = "craft", green = "craft",
    mundus = "mundus", ["mundus stone"] = "mundus", food = "food", drink = "food", ["food/drink"] = "food",
    notes = "notes", note = "notes", description = "notes",
    source = "author", author = "author", by = "author", url = "author",
}
local TREE_BASE = { craft = 1, warfare = 5, fitness = 9 }
local GOALS = { dps = "dps", damage = "dps", tank = "tank", healer = "healer", heal = "healer", support = "healer" }

local function CleanItem(text)
    text = text:gsub("\226\128\162", ""):gsub("^[%s%-%*%+>#]+", ""):gsub("^%d+[%.%)]%s+", "")
    return zo_strtrim(text)
end

local function SplitItems(text)
    local items = {}
    for part in (text .. ","):gmatch("([^,;|]*)[,;|]") do
        local item = CleanItem(part)
        if item ~= "" then items[#items + 1] = item end
    end
    return items
end

-- Returns a clean build, or nil and a reason.
function Builds.ParseText(text)
    local raw = { gear = {}, sets = {}, skillBars = { front = {}, back = {} }, champion = {} }
    local section, found = nil, 0
    local trees, autoStars = { craft = 0, warfare = 0, fitness = 0 }, {}

    local function addStar(tree, name)
        if trees[tree] >= 4 then return end
        trees[tree] = trees[tree] + 1
        raw.champion[#raw.champion + 1] = { slot = TREE_BASE[tree] + trees[tree] - 1, name = name }
    end

    local function add(key, item)
        if key == "sets" then
            local name, count = item:match("^(.-)%s*%((%d+)[^%)]*%)$")
            if not name then name, count = item:match("^(.-)%s*[xX]%s*(%d+)$") end
            raw.sets[#raw.sets + 1] = { name = zo_strtrim(name or item), equipped = tonumber(count) }
        elseif key == "front" or key == "back" then
            local bar = raw.skillBars[key]
            if #bar < 6 then bar[#bar + 1] = { slot = #bar + 3, name = item } end
        elseif TREE_BASE[key] then
            addStar(key, item)
        elseif key == "champion" then
            autoStars[#autoStars + 1] = item
        else
            return false
        end
        found = found + 1
        return true
    end

    for line in (tostring(text or "") .. "\n"):gmatch("([^\r\n]*)\r?\n") do
        local heading, rest = line:match("^%s*[%*#%-]*%s*([%a][%a%s/%d]-)%s*[:=]%s*(.*)$")
        if rest and rest:find("^//") then heading = nil end -- a URL, not a heading
        local key = heading and TEXT_KEYS[zo_strlower(zo_strtrim(heading))]
        if key then
            section = key
            rest = CleanItem(rest)
            if rest ~= "" then
                if key == "sets" or key == "front" or key == "back" or key == "champion" or TREE_BASE[key] then
                    for _, item in ipairs(SplitItems(rest)) do add(key, item) end
                elseif key == "goal" then
                    raw.goal = GOALS[zo_strlower(rest:match("%a+") or "")] or rest
                else
                    raw[key] = rest
                end
            end
        elseif heading then
            section = nil -- unknown heading such as "Potions:"; ignore its lines
        elseif section then
            local scalar = not (section == "sets" or section == "front" or section == "back" or section == "champion" or TREE_BASE[section])
            if scalar then
                local value = CleanItem(line)
                if value ~= "" and not raw[section] then raw[section] = section == "goal" and (GOALS[zo_strlower(value:match("%a+") or "")] or value) or value end
            else
                for _, item in ipairs(SplitItems(line)) do add(section, item) end
            end
        end
    end

    -- Stars listed without a tree go to the tree the game says they belong to.
    for _, name in ipairs(autoStars) do
        local base = ADDON.Applier and ADDON.Applier.StarSlotBase(name)
        local tree = base == 1 and "craft" or base == 9 and "fitness" or "warfare"
        addStar(tree, name)
    end

    if found == 0 then return nil, "No sets, skills or champion stars found. Use lines like \"Sets: A, B\"." end
    raw.name = raw.name or "Imported build"
    raw.savedAt = GetTimeStamp()
    local build = Builds.Sanitize(raw)
    if not build then return nil, "The text has no build in it." end
    return build
end

-- Adds a decoded build. Returns the stored build, or nil and a reason.
function Builds.Import(code)
    local build, reason = Builds.Decode(code)
    if not build then return nil, reason end
    if #Builds.List() >= Builds.MAX_BUILDS then
        return nil, string.format("You can keep %d builds. Delete one first.", Builds.MAX_BUILDS)
    end
    build.name = UniqueName(build.name)
    table.insert(Builds.List(), build)
    return build
end

-- Reads one or many builds from pasted text: share codes (one per line or run together),
-- a raw JSON build, or a JSON array of builds. Returns the stored builds and a list of problems.
function Builds.ImportMany(text)
    text = zo_strtrim(tostring(text or ""))
    local imported, problems = {}, {}
    if text == "" then return imported, { "Paste a build code first." } end
    if #text > MAX_CODE_LENGTH * Builds.MAX_BUILDS then return imported, { "That text is too long to be builds." } end

    local candidates = {}
    local first = text:sub(1, 1)
    if first == "[" or first == "{" then
        local raw, err = Builds.DecodeJson(text)
        if raw == nil then return imported, { "The JSON is damaged (" .. tostring(err) .. ")." } end
        if first == "{" then raw = { raw } end
        for _, entry in ipairs(raw) do candidates[#candidates + 1] = Builds.Sanitize(entry) or false end
    else
        local starts, pos = {}, 1
        while true do
            local found = text:find(Builds.CODE_PREFIX, pos, true)
            if not found then break end
            starts[#starts + 1] = found
            pos = found + #Builds.CODE_PREFIX
        end
        if #starts == 0 then
            local build, reason = Builds.ParseText(text)
            if not build then return imported, { reason } end
            candidates[1] = build
        end
        for i, startPos in ipairs(starts) do
            local build, reason = Builds.Decode(text:sub(startPos, (starts[i + 1] or (#text + 1)) - 1))
            candidates[#candidates + 1] = build or false
            if not build then problems[#problems + 1] = reason end
        end
    end

    for _, build in ipairs(candidates) do
        if not build then
            if first == "[" or first == "{" then problems[#problems + 1] = "An entry has no build in it." end
        elseif #Builds.List() >= Builds.MAX_BUILDS then
            problems[#problems + 1] = string.format("You can keep %d builds. Delete one first.", Builds.MAX_BUILDS)
            break
        else
            build.name = UniqueName(build.name)
            table.insert(Builds.List(), build)
            imported[#imported + 1] = build
        end
    end
    return imported, problems
end

-- All saved builds as one text block, one code per line.
function Builds.EncodeAll()
    local codes = {}
    for _, build in ipairs(Builds.List()) do codes[#codes + 1] = Builds.Encode(build) end
    return table.concat(codes, "\n")
end

-- ---------------------------------------------------------------------------
-- Comparison of two builds (no AI involved)
-- ---------------------------------------------------------------------------
local GEAR_ORDER = {
    "head", "shoulders", "chest", "hands", "waist", "legs", "feet", "neck", "ring1", "ring2",
    "mainHand", "offHand", "backupMain", "backupOff", "poison", "backupPoison",
}

-- Display text of a piece. Library builds name no exact items (only set, weight, trait and enchant), so the
-- item name is left out and rows are compared on those fields.
local function GearText(item)
    if not item then return nil end
    local parts = {}
    if item.set then parts[#parts + 1] = item.set end
    local weight = item.armorType or item.weaponType
    if weight then parts[#parts + 1] = weight end
    if item.trait then parts[#parts + 1] = item.trait end
    if item.enchant then parts[#parts + 1] = item.enchant end
    if #parts == 0 then return item.name end
    return table.concat(parts, " | ")
end

local function Norm(text)
    if not text then return "" end
    text = string.lower(text)
    text = string.gsub(text, "^perfected ", "")
    text = string.gsub(text, "^glyph of ", "")
    text = string.gsub(text, " enchantment$", "")
    return text
end

-- Equal after normalizing; "Magicka" matches "Maximum Magicka" (the game and eso-hub word enchants differently).
local function Loose(a, b)
    local x, y = Norm(a), Norm(b)
    if x == "" or y == "" then return x == y end
    return x == y or string.find(x, y, 1, true) ~= nil or string.find(y, x, 1, true) ~= nil
end

local function GearSame(a, b)
    if not a or not b then return false end
    return Loose(a.set, b.set) and Loose(a.armorType or a.weaponType, b.armorType or b.weaponType)
        and Loose(a.trait, b.trait) and Loose(a.enchant, b.enchant)
end

local function ByKey(list, key)
    local map = {}
    for _, entry in ipairs(list or {}) do map[entry[key]] = entry end
    return map
end

-- Returns { gear, sets, front, back, champion, differences } where each row is
-- { label, a, b, same } and a/b are display text (nil when empty).
function Builds.Compare(a, b)
    local result = { gear = {}, sets = {}, front = {}, back = {}, champion = {}, differences = 0 }
    local function add(list, label, textA, textB, same, itemA, itemB)
        if same == nil then same = textA == textB end
        if not same then result.differences = result.differences + 1 end
        list[#list + 1] = { label = label, a = textA, b = textB, same = same, itemA = itemA, itemB = itemB }
    end

    local gearA, gearB, seen = ByKey(a.gear, "slot"), ByKey(b.gear, "slot"), {}
    local slots = {}
    for _, slot in ipairs(GEAR_ORDER) do slots[#slots + 1] = slot; seen[slot] = true end
    for _, list in ipairs({ a.gear, b.gear }) do
        for _, item in ipairs(list or {}) do
            if not seen[item.slot] then seen[item.slot] = true; slots[#slots + 1] = item.slot end
        end
    end
    for _, slot in ipairs(slots) do
        if gearA[slot] or gearB[slot] then
            add(result.gear, slot, GearText(gearA[slot]), GearText(gearB[slot]), GearSame(gearA[slot], gearB[slot]),
                gearA[slot], gearB[slot])
        end
    end

    local setsA, setsB, names, seenSet = ByKey(a.sets, "name"), ByKey(b.sets, "name"), {}, {}
    for _, list in ipairs({ a.sets, b.sets }) do
        for _, set in ipairs(list or {}) do
            if not seenSet[set.name] then seenSet[set.name] = true; names[#names + 1] = set.name end
        end
    end
    table.sort(names)
    local function SetText(set) return set and string.format("%d pieces", set.equipped or 0) or nil end
    for _, name in ipairs(names) do add(result.sets, name, SetText(setsA[name]), SetText(setsB[name])) end

    for _, bar in ipairs({ "front", "back" }) do
        local barA, barB = ByKey(a.skillBars and a.skillBars[bar], "slot"), ByKey(b.skillBars and b.skillBars[bar], "slot")
        for slot = 3, 8 do
            if barA[slot] or barB[slot] then
                add(result[bar], tostring(slot), barA[slot] and barA[slot].name, barB[slot] and barB[slot].name)
            end
        end
    end

    local starsA, starsB = ByKey(a.champion, "slot"), ByKey(b.champion, "slot")
    for slot = 1, 12 do
        if starsA[slot] or starsB[slot] then
            add(result.champion, tostring(slot), starsA[slot] and starsA[slot].name, starsB[slot] and starsB[slot].name)
        end
    end

    -- Stats are shown for information only; they depend on the player's gear quality, so they are not counted as differences.
    local function StatText(value)
        if not value then return nil end
        local whole = math.floor(value + 0.5)
        return ZO_CommaDelimitNumber and ZO_CommaDelimitNumber(whole) or tostring(whole)
    end
    result.stats = {}
    if a.stats and b.stats then
        for _, stat in ipairs(Builds.STATS) do
            local va, vb = a.stats[stat.key], b.stats[stat.key]
            if va or vb then
                result.stats[#result.stats + 1] = { label = stat.key, a = StatText(va), b = StatText(vb), same = va == vb }
            end
        end
    end
    return result
end

-- Skill bars and champion stars of a build as Applier actions.
function Builds.ToActions(build)
    local actions = {}
    for _, bar in ipairs({ "front", "back" }) do
        for _, entry in ipairs(build.skillBars and build.skillBars[bar] or {}) do
            actions[#actions + 1] = { type = "slotSkill", bar = bar, slot = entry.slot, name = entry.name }
        end
    end
    for _, star in ipairs(build.champion or {}) do
        actions[#actions + 1] = { type = "slotChampion", slot = star.slot, name = star.name }
    end
    return actions
end
