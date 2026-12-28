SessionLootModel = {}
local M = SessionLootModel

function M.Elapsed(seconds, startedAt, now)
    return math.max(0, seconds or 0) + (startedAt and math.max(0, now - startedAt) or 0)
end

function M.FormatDuration(seconds)
    seconds = math.max(0, math.floor(seconds))
    return string.format("%02d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
end

function M.Add(entries, entry)
    if type(entry.link) ~= "string" or not entry.link:find("|H%d*:item:") or
        type(entry.quantity) ~= "number" or entry.quantity <= 0 then
        return false
    end
    entries[#entries + 1] = entry
    return true
end

function M.Price(link, getPrice)
    if not getPrice then return nil end
    local info = getPrice(link)
    if type(info) ~= "table" then return nil end
    local price = info.Avg
    if type(price) ~= "number" or price <= 0 or price ~= price or price == math.huge then return nil end
    return price
end

function M.Summarize(entries, getPrice, prices)
    prices = prices or {}
    local total, unpriced, count = 0, 0, 0
    for _, entry in ipairs(entries) do
        if prices[entry.link] == nil then prices[entry.link] = M.Price(entry.link, getPrice) or false end
        local price = prices[entry.link]
        count = count + entry.quantity
        if price then total = total + price * entry.quantity else unpriced = unpriced + entry.quantity end
    end
    return total, count, unpriced, prices
end

-- Entries arrive newest first (as returned by Filter). Ties keep that order.
function M.Sort(entries, key, desc, prices)
    local list = {}
    for i, entry in ipairs(entries) do list[i] = entry end
    if key == nil or key == "time" then
        if not desc then
            for i = 1, math.floor(#list / 2) do list[i], list[#list - i + 1] = list[#list - i + 1], list[i] end
        end
        return list
    end
    local index = {}
    for i, entry in ipairs(list) do index[entry] = i end
    local function value(entry)
        if key == "name" then return string.lower(entry.name or "") end
        if key == "owner" then return string.lower(entry.owner or "") end
        if key == "quantity" then return entry.quantity end
        local price = prices[entry.link] or -1
        if key == "unit" or price < 0 then return price end
        return price * entry.quantity
    end
    table.sort(list, function(a, b)
        local va, vb = value(a), value(b)
        if va ~= vb then
            if desc then return va > vb end
            return va < vb
        end
        return index[a] < index[b]
    end)
    return list
end

-- Sums identical items per looter into one row; the row keeps the newest time.
function M.Stack(entries)
    local stacks, byKey = {}, {}
    for _, entry in ipairs(entries) do
        local key = entry.link .. "\n" .. tostring(entry.ownerKey)
        local stack = byKey[key]
        if stack then
            stack.quantity = stack.quantity + entry.quantity
            stack.drops = stack.drops + 1
            if (entry.time or 0) > (stack.time or 0) then stack.time = entry.time end
        else
            stack = {
                link = entry.link, name = entry.name, quality = entry.quality, owner = entry.owner,
                ownerKey = entry.ownerKey, isSelf = entry.isSelf, quantity = entry.quantity,
                time = entry.time, drops = 1,
            }
            byKey[key] = stack
            stacks[#stacks + 1] = stack
        end
    end
    return stacks
end

-- Newest run first; the oldest runs fall off once the limit is reached.
function M.Archive(history, run, limit)
    table.insert(history, 1, run)
    while #history > limit do table.remove(history) end
end

function M.Filter(entries, options, prices)
    local filtered = {}
    local query = string.lower(options.query or "")
    for i = #entries, 1, -1 do
        local entry = entries[i]
        local price = prices[entry.link]
        local matchesOwner = options.owner == "all" or
            (options.owner == "mine" and entry.isSelf) or
            (options.owner == "team" and not entry.isSelf) or
            options.owner == entry.ownerKey
        if matchesOwner and not options.hidden[entry.ownerKey] and
            (options.quality == 0 or (entry.quality or 0) >= options.quality) and
            (options.minPrice == 0 or (price and price >= options.minPrice)) and
            (query == "" or string.find(string.lower(entry.name .. " " .. entry.owner), query, 1, true)) then
            filtered[#filtered + 1] = entry
        end
    end
    return filtered
end
