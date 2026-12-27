local NAME = "SessionLoot"
local M = SessionLootModel
local ROWS = 9
local app = { page = 1, query = "", owner = "all", quality = 0, minPrice = 0, hidden = {} }
SessionLoot = app

local function say(text) d("|c71d4c3[Session Loot]|r " .. text) end
local function control(parent, name, kind, x, y, w, h)
    local c = WINDOW_MANAGER:CreateControl(NAME .. name, parent, kind)
    c:SetAnchor(TOPLEFT, parent, TOPLEFT, x, y)
    c:SetDimensions(w, h)
    return c
end
local function label(parent, name, x, y, w, h, font, text)
    local c = control(parent, name, CT_LABEL, x, y, w, h)
    c:SetFont(font or "ZoFontGameSmall")
    c:SetText(text or "")
    return c
end
local function button(parent, name, x, y, w, h, text, callback)
    local c = CreateControlFromVirtual(NAME .. name, parent, "ZO_DefaultButton")
    c:SetAnchor(TOPLEFT, parent, TOPLEFT, x, y)
    c:SetDimensions(w, h)
    c:SetText(text)
    c:SetHandler("OnClicked", callback)
    return c
end
local function priceProvider(link)
    if TamrielTradeCentrePrice and TamrielTradeCentrePrice.GetPriceInfo then
        local ok, result = pcall(TamrielTradeCentrePrice.GetPriceInfo, TamrielTradeCentrePrice, link)
        if ok then return result end
        if not app.ttcErrorReported then
            app.ttcErrorReported = true
            say("TTC price lookup failed: " .. tostring(result) .. ". Affected items are marked unpriced.")
        end
    end
end
local function gold(value)
    local text = tostring(math.floor(value + 0.5))
    local changed
    repeat text, changed = text:gsub("^(%-?%d+)(%d%d%d)", "%1,%2") until changed == 0
    return text .. "g"
end
local function ownerFor(receivedBy, isSelf)
    if isSelf then
        local name = GetDisplayName()
        return name, name
    end
    local character = receivedBy or ""
    for i = 1, GetGroupSize() do
        local tag = GetGroupUnitTagByIndex(i)
        if tag then
            local raw = GetRawUnitName(tag)
            if raw and (raw == character or zo_strformat("<<C:1>>", raw) == zo_strformat("<<C:1>>", character)) then
                local display = GetUnitDisplayName(tag)
                if display and display ~= "" then return display, display end
            end
        end
    end
    if character == "" then character = "Unknown player" end
    return character, character
end

function app:Record(receivedBy, link, quantity, lootType, isSelf)
    if not self.sv.recording or lootType ~= LOOT_TYPE_ITEM then return end
    if type(link) ~= "string" or not link:find("|H%d*:item:") then return end
    local owner, ownerKey = ownerFor(receivedBy, isSelf)
    local name = GetItemLinkName(link)
    if not name or name == "" then name = "Unknown item" end
    local entry = {
        link = link, name = zo_strformat("<<C:1>>", name), quantity = quantity,
        quality = GetItemLinkDisplayQuality(link), owner = owner, ownerKey = ownerKey,
        isSelf = isSelf == true, time = GetTimeStamp(),
    }
    if M.Add(self.sv.entries, entry) and self.window and not self.window:IsHidden() then self:Refresh() end
end

function app:Contact(entry)
    if not entry or entry.isSelf then return end
    if entry.owner == "Unknown player" then
        say("Cannot whisper this looter because their name is unavailable.")
        return
    end
    local message = self.sv.linkInWhisper and ("Hi! Are you keeping " .. entry.link .. "?") or ""
    if CHAT_SYSTEM and CHAT_SYSTEM.StartTextEntry then
        CHAT_SYSTEM:StartTextEntry(message, CHAT_CHANNEL_WHISPER, entry.owner)
    else
        say("Chat is unavailable; could not open a whisper.")
    end
end

function app:OwnerChoices()
    local choices = { { id = "all", text = "Everyone" }, { id = "mine", text = "Only me" },
        { id = "team", text = "Team only" } }
    local found = {}
    for _, entry in ipairs(self.sv.entries) do
        if not entry.isSelf and not found[entry.ownerKey] then
            found[entry.ownerKey] = true
            choices[#choices + 1] = { id = entry.ownerKey, text = entry.owner }
        end
    end
    table.sort(choices, function(a, b)
        local rank = { all = 1, mine = 2, team = 3 }
        if rank[a.id] or rank[b.id] then return (rank[a.id] or 4) < (rank[b.id] or 4) end
        return a.text < b.text
    end)
    return choices
end

function app:CycleOwner()
    local choices, index = self:OwnerChoices(), 1
    for i, choice in ipairs(choices) do if choice.id == self.owner then index = i break end end
    self.owner = choices[index % #choices + 1].id
    self.page = 1
    self:Refresh()
end

function app:RefreshTimer()
    local elapsed = M.Elapsed(self.sv.elapsedSeconds, self.sv.recording and self.sv.startedAt, GetTimeStamp())
    self.timer:SetText("SESSION  " .. M.FormatDuration(elapsed))
end

function app:Refresh()
    local total, count, unpriced, prices = M.Summarize(self.sv.entries, priceProvider)
    local mine = {}
    for _, entry in ipairs(self.sv.entries) do if entry.isSelf then mine[#mine + 1] = entry end end
    local myTotal, _, myUnpriced = M.Summarize(mine, priceProvider, prices)
    local filtered = M.Filter(self.sv.entries, self, prices)
    local filteredTotal, filteredCount, filteredUnpriced = M.Summarize(filtered, priceProvider, prices)
    local pages = math.max(1, math.ceil(#filtered / ROWS))
    self.page = math.max(1, math.min(self.page, pages))
    self.recordButton:SetText(self.sv.recording and "Pause" or "Start / Resume")
    self.recordState:SetText(self.sv.recording and "|c75d9a7RECORDING|r" or "|cdbb979PAUSED|r")
    self:RefreshTimer()
    self.summary:SetText("My loot: " .. gold(myTotal) .. "  (" .. myUnpriced .. " unpriced)    |    All: " ..
        gold(total) .. "  /  " .. count .. " items  (" .. unpriced .. " unpriced)")
    self.filterSummary:SetText("Shown: " .. #filtered .. " drops / " .. filteredCount .. " items  |  " ..
        gold(filteredTotal) .. "  (" .. filteredUnpriced .. " unpriced)    |    Page " .. self.page .. " / " .. pages)
    local ownerText = "Everyone"
    for _, choice in ipairs(self:OwnerChoices()) do if choice.id == self.owner then ownerText = choice.text break end end
    self.ownerButton:SetText("Looter: " .. ownerText)
    local qualities = { [0] = "Any", "White+", "Green+", "Blue+", "Purple+", "Gold+" }
    self.qualityButton:SetText("Quality: " .. qualities[self.quality])
    self.priceButton:SetText("Min: " .. (self.minPrice == 0 and "Any" or gold(self.minPrice)))
    self.linkButton:SetText(self.sv.linkInWhisper and "Whisper: item link ON" or "Whisper: item link OFF")
    self.resetButton:SetText(self.confirmReset and "Confirm reset" or "Reset session")
    self.hiddenButton:SetText(next(self.hidden) and "Unhide all" or "None hidden")
    self.ttcStatus:SetText(TamrielTradeCentrePrice and TamrielTradeCentrePrice.GetPriceInfo and
        "TTC average per item (estimates)" or "TTC unavailable: prices are unknown")
    for i, row in ipairs(self.rows) do
        local entry = filtered[(self.page - 1) * ROWS + i]
        row.data = entry
        row.base:SetHidden(not entry)
        if entry then
            local p = prices[entry.link]
            row.name:SetText(entry.name)
            row.quantity:SetText("x" .. entry.quantity)
            row.owner:SetText(entry.owner)
            row.unit:SetText(p and gold(p) or "--")
            row.value:SetText(p and gold(p * entry.quantity) or "--")
            row.contact:SetHidden(entry.isSelf)
            row.hide:SetHidden(entry.isSelf)
        end
    end
end

function app:CreateUI()
    local w, h = 1040, 660
    local window = WINDOW_MANAGER:CreateTopLevelWindow(NAME .. "Window")
    self.window = window
    window:SetDimensions(w, h)
    window:SetAnchor(CENTER, GuiRoot, CENTER, 0, 0)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:SetMouseEnabled(true)
    window:SetDrawTier(DT_HIGH)
    window:SetDrawLayer(DL_OVERLAY)
    window:SetHidden(true)
    local bg = control(window, "Background", CT_BACKDROP, 0, 0, w, h)
    bg:SetCenterColor(0.035, 0.06, 0.075, 0.98)
    bg:SetEdgeColor(0.32, 0.73, 0.66, 1)
    label(window, "Title", 24, 16, 460, 36, "ZoFontWinH1", "SESSION LOOT")
    self.recordState = label(window, "State", 25, 55, 180, 22)
    self.ttcStatus = label(window, "TTCStatus", 200, 55, 530, 22)
    self.timer = label(window, "Timer", 760, 53, 200, 24, "ZoFontGameBold")
    button(window, "Close", 977, 15, 40, 30, "X", function() SCENE_MANAGER:HideTopLevel(window) end)
    self.recordButton = button(window, "Record", 25, 83, 145, 30, "", function()
        local now = GetTimeStamp()
        if self.sv.recording then
            self.sv.elapsedSeconds = M.Elapsed(self.sv.elapsedSeconds, self.sv.startedAt, now)
            self.sv.startedAt = nil
            self.sv.recording = false
        else
            self.sv.startedAt = now
            self.sv.recording = true
        end
        self.confirmReset = false
        self:Refresh()
    end)
    self.resetButton = button(window, "Reset", 178, 83, 140, 30, "", function()
        if self.confirmReset then
            self.sv.entries = {}
            self.sv.recording = false
            self.sv.elapsedSeconds = 0
            self.sv.startedAt = nil
            self.hidden, self.owner, self.page = {}, "all", 1
            self.confirmReset = false
            say("Session reset and paused. Press Start / Resume to record.")
        else
            self.confirmReset = true
            say("Click Confirm reset to clear this session, or Pause / Start to cancel.")
        end
        self:Refresh()
    end)
    self.linkButton = button(window, "Link", 326, 83, 210, 30, "", function()
        self.sv.linkInWhisper = not self.sv.linkInWhisper
        self:Refresh()
    end)
    self.summary = label(window, "Summary", 25, 125, 990, 25, "ZoFontGame")
    local searchBg = CreateControlFromVirtual(NAME .. "SearchBg", window, "ZO_EditBackdrop")
    searchBg:SetAnchor(TOPLEFT, window, TOPLEFT, 25, 160)
    searchBg:SetDimensions(230, 30)
    local search = CreateControlFromVirtual(NAME .. "Search", searchBg, "ZO_DefaultEditForBackdrop")
    search:SetMaxInputChars(60)
    search:SetMouseEnabled(true)
    search:SetEditEnabled(true)
    search:SetHandler("OnTextChanged", function(c) self.query = c:GetText() self.page = 1 self:Refresh() end)
    search:SetHandler("OnEscape", function(c) c:LoseFocus() end)
    search:SetHandler("OnEnter", function(c) c:LoseFocus() end)
    searchBg:SetMouseEnabled(true)
    searchBg:SetHandler("OnMouseDown", function() search:TakeFocus() end)
    self.ownerButton = button(window, "Owner", 262, 160, 205, 30, "", function() self:CycleOwner() end)
    self.qualityButton = button(window, "Quality", 474, 160, 150, 30, "", function()
        self.quality = (self.quality + 1) % 6 self.page = 1 self:Refresh()
    end)
    local priceSteps = { 0, 100, 1000, 10000, 100000 }
    self.priceButton = button(window, "Price", 631, 160, 145, 30, "", function()
        local index = 1
        for i, price in ipairs(priceSteps) do if price == self.minPrice then index = i break end end
        self.minPrice = priceSteps[index % #priceSteps + 1] self.page = 1 self:Refresh()
    end)
    self.hiddenButton = button(window, "Unhide", 783, 160, 140, 30, "", function()
        self.hidden = {} self:Refresh()
    end)
    label(window, "SearchHint", 27, 194, 400, 20, "ZoFontGameSmall", "Search item or looter  |  Hide removes a looter from view")
    local headings = { { "Item", 35 }, { "Qty", 355 }, { "Looter", 410 }, { "TTC avg", 600 }, { "Value", 710 } }
    for i, heading in ipairs(headings) do
        label(window, "Heading" .. i, heading[2], 220, 110, 22, "ZoFontGameBold", heading[1])
    end
    self.rows = {}
    for i = 1, ROWS do
        local row = {}
        row.base = control(window, "Row" .. i, CT_CONTROL, 25, 244 + (i - 1) * 35, 990, 34)
        local stripe = control(row.base, "Stripe" .. i, CT_BACKDROP, 0, 0, 990, 33)
        stripe:SetCenterColor(0.12, 0.2, 0.22, i % 2 == 0 and 0.55 or 0.25)
        stripe:SetEdgeColor(0, 0, 0, 0)
        row.name = label(row.base, "Name" .. i, 10, 7, 310, 22)
        row.name:SetMouseEnabled(true)
        row.name:SetHandler("OnMouseEnter", function(c)
            if row.data then
                InitializeTooltip(ItemTooltip, c, TOPRIGHT, 0, 0, TOPLEFT)
                ItemTooltip:SetLink(row.data.link)
            end
        end)
        row.name:SetHandler("OnMouseExit", function() ClearTooltip(ItemTooltip) end)
        row.quantity = label(row.base, "Qty" .. i, 330, 7, 50, 22)
        row.owner = label(row.base, "Looter" .. i, 385, 7, 185, 22)
        row.unit = label(row.base, "Unit" .. i, 575, 7, 105, 22)
        row.value = label(row.base, "Value" .. i, 685, 7, 110, 22)
        row.contact = button(row.base, "Whisper" .. i, 800, 2, 100, 29, "Whisper", function() self:Contact(row.data) end)
        row.hide = button(row.base, "Hide" .. i, 905, 2, 80, 29, "Hide", function()
            if row.data then self.hidden[row.data.ownerKey] = true self:Refresh() end
        end)
        self.rows[i] = row
    end
    self.filterSummary = label(window, "FilterSummary", 25, 573, 720, 25)
    button(window, "Prev", 740, 570, 125, 30, "Previous", function() self.page = self.page - 1 self:Refresh() end)
    button(window, "Next", 875, 570, 125, 30, "Next", function() self.page = self.page + 1 self:Refresh() end)
    label(window, "Footnote", 25, 615, 990, 24, "ZoFontGameSmall",
        "Only loot reported by ESO is recorded. Prices are estimates; -- means TTC has no price.")
    SCENE_MANAGER:RegisterTopLevel(window, false)
end

function app:Toggle()
    if self.window:IsHidden() then
        self:Refresh()
        SCENE_MANAGER:ShowTopLevel(self.window)
    else
        SCENE_MANAGER:HideTopLevel(self.window)
    end
end

local function loaded(_, addon)
    if addon ~= NAME then return end
    EVENT_MANAGER:UnregisterForEvent(NAME, EVENT_ADD_ON_LOADED)
    app.sv = ZO_SavedVars:NewAccountWide("SessionLootSavedVariables", 1, nil,
        { recording = false, linkInWhisper = true, entries = {}, elapsedSeconds = 0 })
    if app.sv.recording and not app.sv.startedAt then app.sv.startedAt = GetTimeStamp() end
    app:CreateUI()
    EVENT_MANAGER:RegisterForUpdate(NAME .. "Timer", 1000, function()
        if not app.window:IsHidden() then app:RefreshTimer() end
    end)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_LOOT_RECEIVED, function(_, receivedBy, link, quantity, _, lootType, isSelf)
        app:Record(receivedBy, link, quantity, lootType, isSelf)
    end)
    SLASH_COMMANDS["/sessionloot"] = function() app:Toggle() end
    SLASH_COMMANDS["/sloot"] = SLASH_COMMANDS["/sessionloot"]
end
EVENT_MANAGER:RegisterForEvent(NAME, EVENT_ADD_ON_LOADED, loaded)
