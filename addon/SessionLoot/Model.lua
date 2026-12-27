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
