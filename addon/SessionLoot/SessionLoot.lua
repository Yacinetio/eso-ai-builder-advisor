local NAME = "SessionLoot"
local M = SessionLootModel
local unpack = table.unpack or unpack

-- Keybinding labels must exist before Bindings.xml is processed.
ZO_CreateStringId("SI_BINDING_NAME_SESSIONLOOT_TOGGLE_WINDOW", "Open / close Session Loot")
ZO_CreateStringId("SI_BINDING_NAME_SESSIONLOOT_TOGGLE_RECORDING", "Start / pause recording")

local ROWS = 14
local WIDTH, HEIGHT, PAD = 1160, 800, 24
local CONTENT_W = WIDTH - PAD * 2
local TABLE_W = CONTENT_W - 22
local HEADER_H = 64
local ROW_H = 30
local HIST_ROWS, HIST_ROW_H = 11, 42
local HISTORY_LIMIT = 25
local ICON = "/esoui/art/mainmenu/menubar_inventory_up.dds"
local VERSION = "0.5.1"
local SUPPORT_ACCOUNT = "@Garokt"
local CROWN_ICON = "/esoui/art/mainmenu/menubar_crownstore_up.dds"

local app = {
    scroll = 0, histScroll = 0, sortKey = "time", sortDesc = true,
    query = "", owner = "all", quality = 0, minPrice = 0, hidden = {}, view = "loot",
}
SessionLoot = app

-- ---------------------------------------------------------------------------
-- Look
-- ---------------------------------------------------------------------------
local C = {
    window = { 0.04, 0.055, 0.075, 0.98 },
    header = { 0.065, 0.095, 0.12, 1 },
    card = { 0.09, 0.12, 0.15, 1 },
    cardHover = { 0.13, 0.17, 0.21, 1 },
    row = { 0.07, 0.095, 0.12, 1 },
    rowAlt = { 0.085, 0.115, 0.145, 1 },
    rowHover = { 0.14, 0.21, 0.23, 1 },
    edge = { 0.2, 0.27, 0.31, 1 },
    clear = { 0, 0, 0, 0 },
    accent = { 0.32, 0.73, 0.66, 1 },
    accentDark = { 0.14, 0.38, 0.36, 1 },
    accentHover = { 0.19, 0.5, 0.46, 1 },
    gold = { 0.93, 0.78, 0.42, 1 },
    text = { 0.91, 0.93, 0.94, 1 },
    muted = { 0.56, 0.63, 0.67, 1 },
    faint = { 0.38, 0.43, 0.46, 1 },
    ok = { 0.46, 0.85, 0.62, 1 },
    warn = { 0.93, 0.72, 0.36, 1 },
    bad = { 0.9, 0.38, 0.38, 1 },
    badDark = { 0.36, 0.13, 0.13, 1 },
}

local STYLES = {
    primary = { fill = C.accentDark, hover = C.accentHover, edge = C.accent, text = C.text },
    secondary = { fill = C.card, hover = C.cardHover, edge = C.edge, text = C.text },
    ghost = { fill = C.clear, hover = C.cardHover, edge = C.clear, text = C.muted },
    chip = { fill = C.card, hover = C.cardHover, edge = C.edge, text = C.muted },
    chipOn = { fill = C.accentDark, hover = C.accentHover, edge = C.accent, text = C.text },
    danger = { fill = C.badDark, hover = { 0.5, 0.17, 0.17, 1 }, edge = C.bad, text = C.text },
}

local FONT = { title = "ZoFontWinH1", heading = "ZoFontWinH2", body = "ZoFontGame", bold = "ZoFontGameBold", small = "ZoFontGameSmall" }

-- ---------------------------------------------------------------------------
-- Controls
-- ---------------------------------------------------------------------------
local function say(text) d("|c71d4c3[Session Loot]|r " .. text) end

local function make(parent, name, kind, x, y, w, h)
    local c = WINDOW_MANAGER:CreateControl(NAME .. name, parent, kind)
    c:SetAnchor(TOPLEFT, parent, TOPLEFT, x, y)
    c:SetDimensions(w, h)
    return c
end

local function rect(parent, name, x, y, w, h, fill, edge)
    local c = make(parent, name, CT_BACKDROP, x, y, w, h)
    c:SetCenterColor(unpack(fill))
    c:SetEdgeTexture("", 1, 1, 1, 0)
    c:SetEdgeColor(unpack(edge or C.clear))
    return c
end

local function label(parent, name, x, y, w, h, font, color, align, value)
    local c = make(parent, name, CT_LABEL, x, y, w, h)
    c:SetFont(font or FONT.body)
    c:SetColor(unpack(color or C.text))
    c:SetHorizontalAlignment(align or TEXT_ALIGN_LEFT)
    c:SetVerticalAlignment(TEXT_ALIGN_CENTER)
    c:SetText(value or "")
    return c
end

-- Invisible mouse area on top of a control: a transparent backdrop never gets the mouse in game.
local function hitArea(owner, name)
    local h = WINDOW_MANAGER:CreateControl(NAME .. name .. "Hit", owner, CT_CONTROL)
    h:SetAnchorFill(owner)
    h:SetMouseEnabled(true)
    return h
end

local function paintButton(b)
    local s = STYLES[b.style]
    b:SetCenterColor(unpack((b.hover and b.enabled) and s.hover or s.fill))
    b:SetEdgeColor(unpack(s.edge))
    b.label:SetColor(unpack(b.enabled and s.text or C.faint))
end

local function setButton(b, caption, style, enabled)
    if caption then b.label:SetText(caption) end
    if style then b.style = style end
    if enabled ~= nil then b.enabled = enabled end
    paintButton(b)
end

local function button(parent, name, x, y, w, h, caption, style, onClick)
    local b = rect(parent, name, x, y, w, h, C.card)
    b.label = label(b, name .. "Label", 0, 0, w, h, FONT.bold, C.text, TEXT_ALIGN_CENTER, caption)
    b.style, b.enabled, b.onClick = style, true, onClick
    paintButton(b)
    local hit = hitArea(b, name)
    hit:SetHandler("OnMouseEnter", function() b.hover = true paintButton(b) end)
    hit:SetHandler("OnMouseExit", function() b.hover = false paintButton(b) end)
    hit:SetHandler("OnMouseUp", function(_, mouseButton, upInside)
        if upInside and mouseButton == MOUSE_BUTTON_INDEX_LEFT and b.enabled and b.onClick then
            if PlaySound and SOUNDS then PlaySound(SOUNDS.DEFAULT_CLICK) end
            b.onClick(b)
        end
    end)
    b.hit = hit
    return b
end

-- A vertical scroll bar: the thumb can be dragged, onSet receives a 0..1 position.
local function scrollbar(parent, name, x, y, h, onSet)
    local bar = { h = h, ratio = 1 }
    bar.track = rect(parent, name .. "Track", x, y, 12, h, C.card, C.edge)
    bar.thumb = rect(bar.track, name .. "Thumb", 1, 1, 10, 40, C.accentDark, C.accent)
    bar.thumb:SetHidden(true)
    local hit = hitArea(bar.track, name)
    local updateName = NAME .. name .. "Drag"
    local function follow()
        if IsMouseButtonPressed and not IsMouseButtonPressed(MOUSE_BUTTON_INDEX_LEFT) then
            EVENT_MANAGER:UnregisterForUpdate(updateName)
            return
        end
        local _, mouseY = GetUIMousePosition()
        local top = bar.track:GetTop()
        local span = bar.track:GetBottom() - top
        if span <= 0 then return end
        local frac = ((mouseY - top) / span - bar.ratio / 2) / (1 - bar.ratio)
        onSet(math.max(0, math.min(1, frac)))
    end
    hit:SetHandler("OnMouseDown", function(_, mouseButton)
        if mouseButton ~= MOUSE_BUTTON_INDEX_LEFT or bar.ratio >= 1 then return end
        follow()
        EVENT_MANAGER:RegisterForUpdate(updateName, 30, follow)
    end)
    hit:SetHandler("OnMouseUp", function() EVENT_MANAGER:UnregisterForUpdate(updateName) end)
    bar.hit = hit

    function bar:Update(total, visible, offset)
        local scrollable = total > visible
        self.ratio = scrollable and math.max(visible / total, 24 / self.h) or 1
        self.thumb:SetHidden(not scrollable)
        if scrollable then
            local thumbH = math.floor(self.ratio * self.h) - 2
            self.thumb:SetDimensions(10, thumbH)
            self.thumb:ClearAnchors()
            self.thumb:SetAnchor(TOPLEFT, self.track, TOPLEFT, 1,
                1 + math.floor((self.h - 2 - thumbH) * offset / (total - visible)))
        end
    end
    return bar
end

-- Game tooltips would otherwise draw behind the window.
local function raiseTooltips()
    for _, tooltip in ipairs({ ItemTooltip, InformationTooltip }) do
        local c = tooltip
        while c and c ~= GuiRoot do
            pcall(function()
                c:SetDrawTier(DT_HIGH)
                c:SetDrawLayer(DL_OVERLAY)
                c:SetDrawLevel(200)
            end)
            c = c.GetParent and c:GetParent() or nil
        end
    end
end

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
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

-- A total that is only unknown prices shows "--" instead of a misleading 0g.
local function money(total, unpriced)
    if total == 0 and unpriced > 0 then return "--" end
    return gold(total)
end

local function formatTime(timestamp, pattern)
    if not timestamp then return "--" end
    local ok, text = pcall(os.date, pattern, timestamp)
    return ok and text or "--"
end
local function formatDate(timestamp) return formatTime(timestamp, "%Y-%m-%d  %H:%M") end

local function plural(count, word) return count .. " " .. word .. (count == 1 and "" or "s") end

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

-- ---------------------------------------------------------------------------
-- Recording and session state
-- ---------------------------------------------------------------------------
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

function app:SetRecording(on)
    local now = GetTimeStamp()
    if on and self.sv.stopped then
        -- A stopped session is already in History: starting again begins a fresh one.
        self.sv.entries, self.sv.elapsedSeconds, self.sv.stopped = {}, 0, false
        self.hidden, self.owner, self.scroll = {}, "all", 0
    end
    if on and not self.sv.recording then
        self.sv.startedAt = now
        self.sv.recording = true
    elseif not on and self.sv.recording then
        self.sv.elapsedSeconds = M.Elapsed(self.sv.elapsedSeconds, self.sv.startedAt, now)
        self.sv.startedAt = nil
        self.sv.recording = false
    end
    self.confirmReset = false
    self:Refresh()
end

-- Used by the key binding, so it also prints what happened (the window may be closed).
function app:ToggleRecording()
    self:SetRecording(not self.sv.recording)
    say(self.sv.recording and "Recording started." or "Recording paused.")
end

function app:Entries()
    return self.viewing and self.viewing.entries or self.sv.entries
end

-- Saves the running session into the history (newest first).
function app:SaveRun()
    local sv = self.sv
    local total, count, unpriced = M.Summarize(sv.entries, priceProvider)
    local now = GetTimeStamp()
    M.Archive(sv.history, {
        endedAt = now, elapsed = M.Elapsed(sv.elapsedSeconds, sv.recording and sv.startedAt, now),
        drops = #sv.entries, items = count, total = total, unpriced = unpriced, entries = sv.entries,
    }, HISTORY_LIMIT)
end

-- Ends the run and saves it to History, but leaves it on screen. Start then begins a new one; Discard clears it.
function app:StopSession()
    if #self.sv.entries == 0 then
        self:ClearSession()
        say("Session stopped. Press Start to record a new one.")
        return
    end
    self:SetRecording(false)
    self:SaveRun()
    self.sv.stopped = true
    say("Session stopped and saved to History. It stays here until you press New session or Discard.")
    self:Refresh()
end

function app:ResetSession()
    self:ClearSession()
    say("Session discarded. Press Start to record a new one.")
end

function app:ClearSession()
    self.sv.entries = {}
    self.sv.recording = false
    self.sv.stopped = false
    self.sv.elapsedSeconds = 0
    self.sv.startedAt = nil
    self.hidden, self.owner, self.scroll = {}, "all", 0
    self.confirmReset = false
    self:Refresh()
end

function app:ViewRun(run)
    self.viewing = run
    self.hidden, self.owner, self.scroll = {}, "all", 0
    self:ShowView("loot")
end

function app:LeaveRun()
    self.viewing = nil
    self.hidden, self.owner, self.scroll = {}, "all", 0
    self:Refresh()
end

function app:DeleteRun(run)
    for i, saved in ipairs(self.sv.history) do
        if saved == run then
            table.remove(self.sv.history, i)
            break
        end
    end
    if self.viewing == run then self.viewing = nil end
    self:RefreshHistory()
end

function app:ClearHistory()
    self.sv.history = {}
    self.viewing = nil
    self.confirmClear = false
    self:RefreshHistory()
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
    for _, entry in ipairs(self:Entries()) do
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

function app:SetOwner(id)
    self.owner = id
    self.scroll = 0
    self:CloseOwnerMenu()
    self:Refresh()
end

function app:CloseOwnerMenu()
    if self.ownerMenu then
        self.ownerMenu:SetHidden(true)
        self.ownerCatcher:SetHidden(true)
    end
end

-- The looter drop-down: Everyone, Only me, Team only, then each teammate.
function app:ToggleOwnerMenu()
    if not self.ownerMenu:IsHidden() then
        self:CloseOwnerMenu()
        return
    end
    local choices = self:OwnerChoices()
    for i, option in ipairs(self.ownerOptions) do
        local choice = choices[i]
        option:SetHidden(choice == nil)
        if choice then
            option.choice = choice.id
            setButton(option, choice.text, choice.id == self.owner and "chipOn" or "secondary")
        end
    end
    self.ownerMenu:SetDimensions(220, 8 + #choices * 30)
    self.ownerCatcher:SetHidden(false)
    self.ownerMenu:SetHidden(false)
end

-- ---------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------
local SETTINGS_ROWS = {
    { key = "showIcon", kind = "toggle", name = "Show the loot button",
        desc = "A draggable button on your screen. Click it to open this window." },
    { key = "autoStart", kind = "toggle", name = "Start recording at login",
        desc = "Recording resumes by itself when you log in. Off keeps a new session paused." },
    { key = "linkInWhisper", kind = "toggle", root = true, name = "Item link in whispers",
        desc = "Whisper opens an unsent message that mentions the item. You send it yourself." },
    { key = "scale", kind = "step", min = 70, max = 130, step = 10, name = "Window size",
        desc = "Makes this window smaller or bigger." },
    { key = "opacity", kind = "step", min = 50, max = 100, step = 10, name = "Window opacity",
        desc = "Lower values let you see the game behind the window." },
}

function app:GetSetting(row)
    if row.root then return self.sv[row.key] end
    return self.sv.settings[row.key]
end

function app:SetSetting(key, value)
    for _, row in ipairs(SETTINGS_ROWS) do
        if row.key == key then
            if row.root then self.sv[key] = value else self.sv.settings[key] = value end
        end
    end
    self:ApplySettings()
end

function app:ApplySettings()
    local settings = self.sv.settings
    if self.window then
        self.window:SetScale(settings.scale / 100)
        self.window:SetAlpha(settings.opacity / 100)
    end
    if self.launcher then
        if self.launcherFragment then
            self.launcherFragment:SetHiddenForReason("disabled", not settings.showIcon)
        else
            self.launcher:SetHidden(not settings.showIcon)
        end
    end
    if self.settingsRows then self:RefreshSettings() end
    self:RefreshLauncher()
end

-- Text of the key assigned to an action, or nil when it is not bound.
local function bindingText(action)
    if ZO_Keybindings_GetBindingStringFromAction then
        local ok, text = pcall(ZO_Keybindings_GetBindingStringFromAction, action, false, 1)
        if ok and text and text ~= "" then return text end
    end
end

function app:RefreshKeys()
    if not self.keyLabels then return end
    for _, entry in ipairs(self.keyLabels) do
        entry.value:SetText(bindingText(entry.action) or "Not set")
    end
end

function app:OpenControls()
    SCENE_MANAGER:HideTopLevel(self.window)
    say("Open the game menu > Controls > Keybindings > Session Loot to choose your keys.")
    pcall(function() SCENE_MANAGER:Show("gameMenuInGame") end)
end

function app:RefreshSettings()
    self:RefreshKeys()
    for _, entry in ipairs(self.settingsRows) do
        local row, value = entry.row, self:GetSetting(entry.row)
        if row.kind == "toggle" then
            setButton(entry.toggle, value and "ON" or "OFF", value and "primary" or "secondary")
        else
            entry.value:SetText(value .. "%")
            setButton(entry.minus, nil, nil, value > row.min)
            setButton(entry.plus, nil, nil, value < row.max)
        end
    end
end

function app:ResetLauncherPosition()
    self.sv.launcherPos = nil
    self.launcher:ClearAnchors()
    self.launcher:SetAnchor(RIGHT, GuiRoot, RIGHT, -40, -160)
end

function app:ShowView(view)
    self.view = view
    self:CloseOwnerMenu()
    self.main:SetHidden(view ~= "loot")
    self.settingsView:SetHidden(view ~= "settings")
    self.historyView:SetHidden(view ~= "history")
    self.supportView:SetHidden(view ~= "support")
    setButton(self.supportButton, view == "support" and "Back" or "Support", view == "support" and "primary" or "secondary")
    setButton(self.settingsButton, view == "settings" and "Back" or "Settings", view == "settings" and "primary" or "secondary")
    setButton(self.historyButton, view == "history" and "Back" or "History", view == "history" and "primary" or "secondary")
    if view == "settings" then
        self:RefreshSettings()
    elseif view == "history" then
        self.confirmClear = false
        self:RefreshHistory()
    else
        self:Refresh()
    end
end

-- Mouse wheel and scroll bar: the table is a window onto the sorted list, so there are no pages.
function app:ScrollBy(delta)
    self.scroll = self.scroll + delta
    self:RenderRows()
end

function app:HistoryScrollBy(delta)
    self.histScroll = self.histScroll + delta
    self:RefreshHistory()
end

function app:SortBy(key)
    if self.sortKey == key then
        self.sortDesc = not self.sortDesc
    else
        self.sortKey = key
        self.sortDesc = key ~= "name" and key ~= "owner"
    end
    self.scroll = 0
    self:Refresh()
end

local COLUMNS = {
    { key = "name", text = "ITEM", x = 40, w = 330, align = TEXT_ALIGN_LEFT },
    { key = "quantity", text = "QTY", x = 380, w = 50, align = TEXT_ALIGN_LEFT },
    { key = "owner", text = "LOOTER", x = 440, w = 200, align = TEXT_ALIGN_LEFT },
    { key = "unit", text = "TTC AVG", x = 650, w = 110, align = TEXT_ALIGN_RIGHT },
    { key = "value", text = "VALUE", x = 770, w = 120, align = TEXT_ALIGN_RIGHT },
    { key = "time", text = "WHEN", x = 900, w = 70, align = TEXT_ALIGN_LEFT },
}

function app:RefreshHistory()
    local history = self.sv.history
    self.histScroll = math.max(0, math.min(self.histScroll, math.max(0, #history - HIST_ROWS)))
    self.histEmpty:SetHidden(#history > 0)
    self.histEmptyHint:SetHidden(#history > 0)
    self.histSummary:SetText(plural(#history, "saved run") .. " (the last " .. HISTORY_LIMIT .. " are kept)")
    setButton(self.clearHistoryButton, self.confirmClear and "Click again to clear all" or "Clear history",
        self.confirmClear and "danger" or "secondary", #history > 0)
    for i, row in ipairs(self.histRows) do
        local run = history[self.histScroll + i]
        row.data = run
        row.base:SetHidden(not run)
        if run then
            row.date:SetText(formatDate(run.endedAt))
            row.duration:SetText(M.FormatDuration(run.elapsed or 0))
            row.drops:SetText(tostring(run.drops or 0))
            row.items:SetText(tostring(run.items or 0))
            row.value:SetText(money(run.total or 0, run.unpriced or 0))
        end
    end
    self.histBar:Update(#history, HIST_ROWS, self.histScroll)
end

-- ---------------------------------------------------------------------------
-- Refresh
-- ---------------------------------------------------------------------------
function app:RefreshTimer()
    local elapsed = M.Elapsed(self.sv.elapsedSeconds, self.sv.recording and self.sv.startedAt, GetTimeStamp())
    self.timer:SetText(M.FormatDuration(elapsed))
    return elapsed
end

local function setCard(card, value, sub)
    card.value:SetText(value)
    card.sub:SetText(sub)
end

function app:Refresh()
    local sv = self.sv
    local entries = self:Entries()
    local viewing = self.viewing ~= nil
    local total, count, unpriced, prices = M.Summarize(entries, priceProvider)
    local mine = {}
    for _, entry in ipairs(entries) do if entry.isSelf then mine[#mine + 1] = entry end end
    local myTotal, myCount, myUnpriced = M.Summarize(mine, priceProvider, prices)
    local filtered = M.Filter(entries, self, prices)
    if self.sv.stack then filtered = M.Stack(filtered) end
    filtered = M.Sort(filtered, self.sortKey, self.sortDesc, prices)
    local filteredTotal, filteredCount, filteredUnpriced = M.Summarize(filtered, priceProvider, prices)
    self.filtered, self.prices = filtered, prices

    local recording, stopped = sv.recording, sv.stopped
    self.pill.label:SetText(recording and "RECORDING" or (stopped and "STOPPED" or "PAUSED"))
    local pillColor = recording and C.ok or (stopped and C.muted or C.warn)
    self.pill.label:SetColor(unpack(pillColor))
    self.pill:SetEdgeColor(unpack(pillColor))
    local elapsed = self:RefreshTimer()
    setButton(self.recordButton, recording and "Pause" or (stopped and "New session" or (elapsed > 0 and "Resume" or "Start")),
        recording and "secondary" or "primary", not viewing)
    setButton(self.stopButton, nil, nil, not viewing and not stopped and (recording or elapsed > 0 or #entries > 0))
    setButton(self.resetButton, self.confirmReset and "Click again to discard" or "Discard session",
        self.confirmReset and "danger" or "ghost", not viewing)
    self.liveButton:SetHidden(not viewing)

    local noun = sv.stack and "stack" or "drop"
    local function sub(items, missing)
        return plural(items, "item") .. (missing > 0 and ("  -  " .. missing .. " unpriced") or "")
    end
    setCard(self.cards.mine, money(myTotal, myUnpriced), sub(myCount, myUnpriced))
    setCard(self.cards.all, money(total, unpriced), sub(count, unpriced))
    setCard(self.cards.shown, money(filteredTotal, filteredUnpriced),
        plural(#filtered, noun) .. ", " .. plural(filteredCount, "item") .. (filteredUnpriced > 0 and ("  -  " .. filteredUnpriced .. " unpriced") or ""))

    local ownerText = "Everyone"
    for _, choice in ipairs(self:OwnerChoices()) do if choice.id == self.owner then ownerText = choice.text break end end
    setButton(self.ownerButton, "Looter: " .. ownerText .. "  v", self.owner ~= "all" and "chipOn" or "chip")
    setButton(self.stackButton, "Stack items: " .. (sv.stack and "On" or "Off"), sv.stack and "chipOn" or "chip")
    local qualities = { [0] = "Any", "White+", "Green+", "Blue+", "Purple+", "Gold+" }
    setButton(self.qualityButton, "Quality: " .. qualities[self.quality], self.quality > 0 and "chipOn" or "chip")
    setButton(self.priceButton, "Min price: " .. (self.minPrice == 0 and "Any" or gold(self.minPrice)), self.minPrice > 0 and "chipOn" or "chip")
    self.hiddenButton:SetHidden(next(self.hidden) == nil)
    if viewing then
        self.ttcStatus:SetText("Saved run from " .. formatDate(self.viewing.endedAt) .. " (read only)")
    else
        self.ttcStatus:SetText(TamrielTradeCentrePrice and TamrielTradeCentrePrice.GetPriceInfo and
            "Prices: TTC average per item (estimates)" or "Tamriel Trade Centre not found: prices are unknown")
    end
    for _, column in ipairs(COLUMNS) do
        local arrow = column.key == self.sortKey and (self.sortDesc and "  v" or "  ^") or ""
        setButton(self.sortButtons[column.key], column.text .. arrow, column.key == self.sortKey and "chipOn" or "ghost")
    end
    self:RenderRows()
    self:RefreshLauncher()
end

-- Draws the visible slice of the last computed list starting at self.scroll.
function app:RenderRows()
    local filtered, prices = self.filtered or {}, self.prices or {}
    self.scroll = math.max(0, math.min(self.scroll, math.max(0, #filtered - ROWS)))
    local last = math.min(#filtered, self.scroll + ROWS)
    local noun = self.sv.stack and "stack" or "drop"
    self.filterSummary:SetText(#filtered == 0 and ("No " .. noun .. "s shown") or
        ("Showing " .. (self.scroll + 1) .. " - " .. last .. " of " .. plural(#filtered, noun)))
    self.bar:Update(#filtered, ROWS, self.scroll)

    self.emptyTitle:SetHidden(#filtered > 0)
    self.emptyHint:SetHidden(#filtered > 0)
    if #filtered == 0 then
        if #self:Entries() > 0 then
            self.emptyTitle:SetText("No loot matches your filters")
            self.emptyHint:SetText("Clear the search or change a filter above.")
        elseif self.sv.recording then
            self.emptyTitle:SetText("Waiting for loot")
            self.emptyHint:SetText("Pick something up or defeat an enemy. Group loot shows up when the game reports it.")
        else
            self.emptyTitle:SetText("Recording is paused")
            self.emptyHint:SetText("Press Start to begin tracking your loot and your group's loot.")
        end
    end

    for i, row in ipairs(self.rows) do
        local entry = filtered[self.scroll + i]
        row.data = entry
        row.base:SetHidden(not entry)
        if entry then
            local p = prices[entry.link]
            row.icon:SetTexture(GetItemLinkIcon and GetItemLinkIcon(entry.link) or ICON)
            row.name:SetText(entry.name)
            row.name:SetColor(GetItemQualityColor(entry.quality or 1):UnpackRGBA())
            row.quantity:SetText("x" .. entry.quantity)
            row.owner:SetText(entry.owner)
            row.owner:SetColor(unpack(entry.isSelf and C.accent or C.text))
            row.unit:SetText(p and gold(p) or "--")
            row.value:SetText(p and gold(p * entry.quantity) or "--")
            row.value:SetColor(unpack(p and C.gold or C.faint))
            row.when:SetText(formatTime(entry.time, "%H:%M:%S"))
            row.contact:SetHidden(entry.isSelf)
            row.hide:SetHidden(entry.isSelf)
        end
    end
end

function app:RefreshLauncher()
    if not self.launcher or not self.sv then return end
    self.launcherDot:SetColor(unpack(self.sv.recording and C.ok or C.warn))
end

-- ---------------------------------------------------------------------------
-- Window
-- ---------------------------------------------------------------------------
local function buildCard(parent, key, x, w, caption, accent)
    local card = rect(parent, "Card" .. key, x, 16, w, 78, C.card, C.edge)
    rect(card, "CardBar" .. key, 0, 0, 3, 78, accent)
    label(card, "CardCaption" .. key, 16, 8, w - 24, 18, FONT.small, C.muted, TEXT_ALIGN_LEFT, caption)
    card.value = label(card, "CardValue" .. key, 16, 26, w - 24, 32, FONT.title, C.gold, TEXT_ALIGN_LEFT, "--")
    card.sub = label(card, "CardSub" .. key, 16, 56, w - 24, 18, FONT.small, C.muted, TEXT_ALIGN_LEFT, "")
    return card
end

function app:BuildHeader(window)
    rect(window, "Header", 0, 0, WIDTH, HEADER_H, C.header)
    rect(window, "HeaderLine", 0, HEADER_H - 2, WIDTH, 2, C.accent)
    local icon = make(window, "HeaderIcon", CT_TEXTURE, PAD, 14, 36, 36)
    icon:SetTexture(ICON)
    icon:SetColor(unpack(C.accent))
    label(window, "Title", PAD + 48, 8, 320, 30, FONT.title, C.text, TEXT_ALIGN_LEFT, "SESSION LOOT")
    label(window, "Subtitle", PAD + 48, 36, 320, 20, FONT.small, C.muted, TEXT_ALIGN_LEFT, "Your loot and your group's loot, with prices")

    button(window, "Close", WIDTH - PAD - 32, 16, 32, 32, "X", "secondary", function() SCENE_MANAGER:HideTopLevel(window) end)
    local settingsX = WIDTH - PAD - 32 - 8 - 92
    self.settingsButton = button(window, "SettingsToggle", settingsX, 16, 92, 32, "Settings", "secondary", function()
        self:ShowView(self.view == "settings" and "loot" or "settings")
    end)
    local historyX = settingsX - 8 - 92
    self.historyButton = button(window, "HistoryToggle", historyX, 16, 92, 32, "History", "secondary", function()
        self:ShowView(self.view == "history" and "loot" or "history")
    end)
    local supportX = historyX - 8 - 92
    self.supportButton = button(window, "SupportToggle", supportX, 16, 92, 32, "Support", "secondary", function()
        self:ShowView(self.view == "support" and "loot" or "support")
    end)
    self.timer = label(window, "Timer", supportX - 8 - 130, 16, 130, 32, FONT.heading, C.text, TEXT_ALIGN_RIGHT, "00:00:00")
    self.pill = rect(window, "Pill", supportX - 8 - 130 - 8 - 120, 20, 120, 24, C.card, C.warn)
    self.pill.label = label(self.pill, "PillLabel", 0, 0, 120, 24, FONT.small, C.warn, TEXT_ALIGN_CENTER, "PAUSED")
end

function app:BuildMain(window)
    local main = make(window, "Main", CT_CONTROL, 0, HEADER_H, WIDTH, HEIGHT - HEADER_H)
    self.main = main

    local cardW = math.floor((CONTENT_W - 28) / 3)
    self.cards = {
        mine = buildCard(main, "Mine", PAD, cardW, "MY LOOT", C.accent),
        all = buildCard(main, "All", PAD + cardW + 14, cardW, "ALL LOOT (YOU AND YOUR GROUP)", C.gold),
        shown = buildCard(main, "Shown", PAD + (cardW + 14) * 2, cardW, "SHOWN WITH THE FILTERS", C.muted),
    }

    self.recordButton = button(main, "Record", PAD, 108, 150, 34, "Start", "primary", function()
        self:SetRecording(not self.sv.recording)
    end)
    self.stopButton = button(main, "Stop", PAD + 158, 108, 100, 34, "Stop", "secondary", function()
        self:StopSession()
    end)
    self.resetButton = button(main, "Reset", PAD + 266, 108, 190, 34, "Discard session", "ghost", function()
        if self.confirmReset then
            self:ResetSession()
        else
            self.confirmReset = true
            self:Refresh()
        end
    end)
    self.liveButton = button(main, "Live", PAD + 466, 108, 210, 34, "Back to live session", "chipOn", function()
        self:LeaveRun()
    end)
    self.liveButton:SetHidden(true)
    self.ttcStatus = label(main, "TTCStatus", PAD + CONTENT_W - 420, 108, 420, 34, FONT.small, C.muted, TEXT_ALIGN_RIGHT, "")

    local searchBg = CreateControlFromVirtual(NAME .. "SearchBg", main, "ZO_EditBackdrop")
    searchBg:SetAnchor(TOPLEFT, main, TOPLEFT, PAD, 154)
    searchBg:SetDimensions(280, 32)
    local search = CreateControlFromVirtual(NAME .. "Search", searchBg, "ZO_DefaultEditForBackdrop")
    search:SetMaxInputChars(60)
    search:SetMouseEnabled(true)
    search:SetEditEnabled(true)
    local hint = label(searchBg, "SearchHint", 8, 0, 264, 32, FONT.small, C.faint, TEXT_ALIGN_LEFT, "Search item or looter")
    local function updateHint(c) hint:SetHidden((c:GetText() or "") ~= "") end
    search:SetHandler("OnTextChanged", function(c)
        self.query = c:GetText()
        self.scroll = 0
        updateHint(c)
        self:Refresh()
    end)
    search:SetHandler("OnFocusGained", function() hint:SetHidden(true) end)
    search:SetHandler("OnFocusLost", function(c) updateHint(c) end)
    search:SetHandler("OnEscape", function(c) c:LoseFocus() end)
    search:SetHandler("OnEnter", function(c) c:LoseFocus() end)
    searchBg:SetMouseEnabled(true)
    searchBg:SetHandler("OnMouseDown", function() search:TakeFocus() end)

    self.ownerButton = button(main, "Owner", PAD + 292, 154, 220, 32, "", "chip", function() self:ToggleOwnerMenu() end)
    self.qualityButton = button(main, "Quality", PAD + 522, 154, 160, 32, "", "chip", function()
        self.quality = (self.quality + 1) % 6
        self.scroll = 0
        self:Refresh()
    end)
    local priceSteps = { 0, 100, 1000, 10000, 100000 }
    self.priceButton = button(main, "Price", PAD + 692, 154, 190, 32, "", "chip", function()
        local index = 1
        for i, price in ipairs(priceSteps) do if price == self.minPrice then index = i break end end
        self.minPrice = priceSteps[index % #priceSteps + 1]
        self.scroll = 0
        self:Refresh()
    end)
    self.stackButton = button(main, "Stack", PAD + 892, 154, 130, 32, "", "chip", function()
        self.sv.stack = not self.sv.stack
        self.scroll = 0
        self:Refresh()
    end)
    self.hiddenButton = button(main, "Unhide", PAD + 1030, 154, 106, 32, "Unhide all", "chipOn", function()
        self.hidden = {}
        self:Refresh()
    end)

    -- Table: the column titles sort the list.
    local headY = 198
    rect(main, "TableHead", PAD, headY, TABLE_W, 26, C.header, C.edge)
    self.sortButtons = {}
    for _, column in ipairs(COLUMNS) do
        local b = button(main, "Sort" .. column.key, PAD + column.x, headY, column.w, 26, column.text, "ghost", function()
            self:SortBy(column.key)
        end)
        b.label:SetFont(FONT.small)
        b.label:SetHorizontalAlignment(column.align)
        self.sortButtons[column.key] = b
    end

    local function wheel(control)
        control:SetHandler("OnMouseWheel", function(_, delta) self:ScrollBy(-delta * 3) end)
    end
    self.rows = {}
    for i = 1, ROWS do
        local row = {}
        row.base = make(main, "Row" .. i, CT_CONTROL, PAD, headY + 30 + (i - 1) * ROW_H, TABLE_W, ROW_H - 2)
        row.stripe = rect(row.base, "Stripe" .. i, 0, 0, TABLE_W, ROW_H - 2, i % 2 == 0 and C.rowAlt or C.row)
        row.icon = make(row.base, "Icon" .. i, CT_TEXTURE, 10, 3, 22, 22)
        row.name = label(row.base, "Name" .. i, 40, 0, 330, ROW_H - 2, FONT.body, C.text)
        row.quantity = label(row.base, "Qty" .. i, 380, 0, 50, ROW_H - 2, FONT.small, C.text)
        row.owner = label(row.base, "Looter" .. i, 440, 0, 200, ROW_H - 2, FONT.small, C.text)
        row.unit = label(row.base, "Unit" .. i, 650, 0, 110, ROW_H - 2, FONT.small, C.muted, TEXT_ALIGN_RIGHT)
        row.value = label(row.base, "Value" .. i, 770, 0, 120, ROW_H - 2, FONT.small, C.gold, TEXT_ALIGN_RIGHT)
        row.when = label(row.base, "When" .. i, 900, 0, 70, ROW_H - 2, FONT.small, C.faint)
        row.contact = button(row.base, "Whisper" .. i, 978, 3, 66, 22, "Whisper", "secondary", function() self:Contact(row.data) end)
        row.contact.label:SetFont(FONT.small)
        row.hide = button(row.base, "Hide" .. i, 1048, 3, 40, 22, "Hide", "ghost", function()
            if row.data then
                self.hidden[row.data.ownerKey] = true
                self:Refresh()
            end
        end)
        row.hide.label:SetFont(FONT.small)
        -- Hover the item for its tooltip.
        row.tip = make(row.base, "Tip" .. i, CT_CONTROL, 0, 0, 640, ROW_H - 2)
        row.tip:SetMouseEnabled(true)
        row.tip:SetHandler("OnMouseEnter", function(c)
            row.stripe:SetCenterColor(unpack(C.rowHover))
            if row.data then
                InitializeTooltip(ItemTooltip, c, TOPRIGHT, -4, 0, TOPLEFT)
                ItemTooltip:SetLink(row.data.link)
            end
        end)
        row.tip:SetHandler("OnMouseExit", function()
            row.stripe:SetCenterColor(unpack(i % 2 == 0 and C.rowAlt or C.row))
            ClearTooltip(ItemTooltip)
        end)
        wheel(row.tip)
        wheel(row.contact.hit)
        wheel(row.hide.hit)
        self.rows[i] = row
    end
    self.bar = scrollbar(main, "Scroll", PAD + TABLE_W + 10, headY + 30, ROWS * ROW_H - 2, function(frac)
        self.scroll = math.floor(frac * math.max(0, #(self.filtered or {}) - ROWS) + 0.5)
        self:RenderRows()
    end)
    wheel(self.bar.hit)
    window:SetHandler("OnMouseWheel", function(_, delta)
        if self.view == "loot" then
            self:ScrollBy(-delta * 3)
        elseif self.view == "history" then
            self:HistoryScrollBy(-delta * 2)
        end
    end)
    self.emptyTitle = label(main, "EmptyTitle", PAD, headY + 90, TABLE_W, 30, FONT.heading, C.text, TEXT_ALIGN_CENTER)
    self.emptyHint = label(main, "EmptyHint", PAD + 80, headY + 124, TABLE_W - 160, 24, FONT.body, C.muted, TEXT_ALIGN_CENTER)

    local footY = headY + 30 + ROWS * ROW_H + 6
    self.filterSummary = label(main, "FilterSummary", PAD, footY, 520, 28, FONT.body, C.muted)
    label(main, "ScrollHint", PAD + CONTENT_W - 560, footY, 560, 28, FONT.small, C.faint, TEXT_ALIGN_RIGHT,
        "Scroll with the mouse wheel or the bar. Click a column title to sort.")
    label(main, "Footnote", PAD, footY + 32, CONTENT_W, 18, FONT.small, C.faint, TEXT_ALIGN_LEFT,
        "Only loot reported by ESO is recorded. Prices are estimates; -- means TTC has no price.")

    -- The looter drop-down is created last so it draws above the table.
    self.ownerCatcher = hitArea(main, "OwnerCatcher")
    self.ownerCatcher:SetHandler("OnMouseUp", function() self:CloseOwnerMenu() end)
    self.ownerCatcher:SetHidden(true)
    self.ownerMenu = rect(main, "OwnerMenu", PAD + 292, 188, 220, 8 + 30, C.card, C.accent)
    self.ownerMenu:SetHidden(true)
    self.ownerOptions = {}
    for i = 1, 16 do
        self.ownerOptions[i] = button(self.ownerMenu, "OwnerOpt" .. i, 4, 4 + (i - 1) * 30, 212, 28, "", "secondary", function()
            local option = self.ownerOptions[i]
            if option.choice then self:SetOwner(option.choice) end
        end)
        self.ownerOptions[i]:SetHidden(true)
    end
end

function app:BuildHistory(window)
    local view = make(window, "HistoryView", CT_CONTROL, 0, HEADER_H, WIDTH, HEIGHT - HEADER_H)
    view:SetHidden(true)
    self.historyView = view
    label(view, "HistoryTitle", PAD, 14, 140, 30, FONT.heading, C.gold, TEXT_ALIGN_LEFT, "HISTORY")
    self.histSummary = label(view, "HistorySummary", PAD + 130, 14, 600, 30, FONT.small, C.muted, TEXT_ALIGN_LEFT)
    self.clearHistoryButton = button(view, "ClearHistory", PAD + CONTENT_W - 220, 12, 220, 32, "Clear history", "secondary", function()
        if self.confirmClear then
            self:ClearHistory()
        else
            self.confirmClear = true
            self:RefreshHistory()
        end
    end)

    local headY = 58
    rect(view, "HistoryHead", PAD, headY, TABLE_W, 26, C.header, C.edge)
    local function heading(x, w, align, text)
        label(view, "HistoryHeading" .. text, PAD + x, headY, w, 26, FONT.small, C.muted, align, text)
    end
    heading(16, 240, TEXT_ALIGN_LEFT, "SAVED")
    heading(270, 120, TEXT_ALIGN_LEFT, "DURATION")
    heading(400, 90, TEXT_ALIGN_LEFT, "DROPS")
    heading(500, 90, TEXT_ALIGN_LEFT, "ITEMS")
    heading(600, 160, TEXT_ALIGN_RIGHT, "VALUE")

    local function wheel(control)
        control:SetHandler("OnMouseWheel", function(_, delta) self:HistoryScrollBy(-delta * 2) end)
    end
    self.histRows = {}
    for i = 1, HIST_ROWS do
        local row = {}
        row.base = make(view, "HistoryRow" .. i, CT_CONTROL, PAD, headY + 30 + (i - 1) * HIST_ROW_H, TABLE_W, HIST_ROW_H - 2)
        rect(row.base, "HistoryStripe" .. i, 0, 0, TABLE_W, HIST_ROW_H - 2, i % 2 == 0 and C.rowAlt or C.row)
        row.date = label(row.base, "HistoryDate" .. i, 16, 0, 240, HIST_ROW_H - 2, FONT.body, C.text)
        row.duration = label(row.base, "HistoryDuration" .. i, 270, 0, 120, HIST_ROW_H - 2, FONT.body, C.muted)
        row.drops = label(row.base, "HistoryDrops" .. i, 400, 0, 90, HIST_ROW_H - 2, FONT.body, C.text)
        row.items = label(row.base, "HistoryItems" .. i, 500, 0, 90, HIST_ROW_H - 2, FONT.body, C.text)
        row.value = label(row.base, "HistoryValue" .. i, 600, 0, 160, HIST_ROW_H - 2, FONT.bold, C.gold, TEXT_ALIGN_RIGHT)
        row.view = button(row.base, "HistoryView" .. i, TABLE_W - 224, 6, 100, 28, "View", "primary", function()
            if row.data then self:ViewRun(row.data) end
        end)
        row.delete = button(row.base, "HistoryDelete" .. i, TABLE_W - 114, 6, 100, 28, "Delete", "danger", function()
            if row.data then self:DeleteRun(row.data) end
        end)
        wheel(row.view.hit)
        wheel(row.delete.hit)
        self.histRows[i] = row
    end
    self.histBar = scrollbar(view, "HistoryScroll", PAD + TABLE_W + 10, headY + 30, HIST_ROWS * HIST_ROW_H - 2, function(frac)
        self.histScroll = math.floor(frac * math.max(0, #self.sv.history - HIST_ROWS) + 0.5)
        self:RefreshHistory()
    end)
    wheel(self.histBar.hit)
    self.histEmpty = label(view, "HistoryEmpty", PAD, headY + 110, TABLE_W, 30, FONT.heading, C.text, TEXT_ALIGN_CENTER, "No saved runs yet")
    self.histEmptyHint = label(view, "HistoryEmptyHint", PAD + 80, headY + 146, TABLE_W - 160, 24, FONT.body, C.muted, TEXT_ALIGN_CENTER,
        "When you reset a session that has loot, it is saved here so you can look at it later.")
    label(view, "HistoryNote", PAD, headY + 30 + HIST_ROWS * HIST_ROW_H + 8, CONTENT_W, 40, FONT.small, C.faint, TEXT_ALIGN_LEFT,
        "View opens a saved run in the loot table (read only). Delete removes one run. Clear history removes all of them.")
end

-- Opens a mail to the author (or tells the player how to send one by hand).
function app:SupportByMail()
    SCENE_MANAGER:HideTopLevel(self.window)
    if MAIL_SEND and type(MAIL_SEND.ComposeMailTo) == "function" then
        MAIL_SEND:ComposeMailTo(SUPPORT_ACCOUNT, "Session Loot - thank you")
    else
        say("Open your mailbox and send a mail to " .. SUPPORT_ACCOUNT .. " with the gold you want to give. Thank you!")
    end
end

function app:SupportByGift()
    SCENE_MANAGER:HideTopLevel(self.window)
    say("In the Crown Store, pick an item, press Gift and enter " .. SUPPORT_ACCOUNT .. " as the recipient. Thank you!")
    local opened = pcall(function() SCENE_MANAGER:Show("market") end)
    if not opened then say("Open the Crown Store from the main menu.") end
end

function app:BuildSupport(window)
    local view = make(window, "SupportView", CT_CONTROL, 0, HEADER_H, WIDTH, HEIGHT - HEADER_H)
    view:SetHidden(true)
    self.supportView = view
    label(view, "SupportTitle", PAD, 14, 400, 30, FONT.heading, C.gold, TEXT_ALIGN_LEFT, "SUPPORT")
    label(view, "SupportHint", PAD + 120, 14, 700, 30, FONT.small, C.muted, TEXT_ALIGN_LEFT, "Optional. The addon is free and stays free.")

    local card = rect(view, "ThanksCard", PAD, 58, CONTENT_W, 220, C.card, C.edge)
    local icon = make(card, "ThanksIcon", CT_TEXTURE, 24, 24, 48, 48)
    icon:SetTexture(CROWN_ICON)
    icon:SetColor(unpack(C.gold))
    label(card, "ThanksTitle", 92, 22, 700, 30, FONT.heading, C.text, TEXT_ALIGN_LEFT, "Thank the author")
    label(card, "ThanksBody", 92, 60, CONTENT_W - 130, 70, FONT.body, C.muted, TEXT_ALIGN_LEFT,
        "Session Loot is made in spare time. If it helped you, you can send some gold by mail or gift something from the Crown Store to "
        .. SUPPORT_ACCOUNT .. ". Thank you!")
    self.supportAccount = label(card, "ThanksAccount", 92, 134, 300, 30, FONT.heading, C.gold, TEXT_ALIGN_LEFT, SUPPORT_ACCOUNT)
    button(card, "SupportMail", 92, 170, 190, 34, "Mail gold", "primary", function() self:SupportByMail() end)
    button(card, "SupportGift", 292, 170, 210, 34, "Crown Store gift", "secondary", function() self:SupportByGift() end)

    local contact = rect(view, "ContactCard", PAD, 296, CONTENT_W, 130, C.card, C.edge)
    label(contact, "ContactTitle", 24, 16, 700, 30, FONT.heading, C.text, TEXT_ALIGN_LEFT, "Ideas, enhancements and bugs")
    label(contact, "ContactBody", 24, 54, CONTENT_W - 48, 30, FONT.body, C.muted, TEXT_ALIGN_LEFT,
        "Send an in-game mail to " .. SUPPORT_ACCOUNT .. " or open an issue on GitHub (Yacinetio/eso-ai-builder-advisor).")
    button(contact, "ContactMail", 24, 86, 190, 34, "Mail an idea", "secondary", function()
        SCENE_MANAGER:HideTopLevel(self.window)
        if MAIL_SEND and type(MAIL_SEND.ComposeMailTo) == "function" then
            MAIL_SEND:ComposeMailTo(SUPPORT_ACCOUNT, "Session Loot - idea")
        else
            say("Open your mailbox and send a mail to " .. SUPPORT_ACCOUNT .. ". Thank you!")
        end
    end)
end

function app:BuildSettings(window)
    local view = make(window, "SettingsView", CT_CONTROL, 0, HEADER_H, WIDTH, HEIGHT - HEADER_H)
    view:SetHidden(true)
    self.settingsView = view
    label(view, "SettingsTitle", PAD, 14, 400, 30, FONT.heading, C.gold, TEXT_ALIGN_LEFT, "SETTINGS")
    label(view, "SettingsHint", PAD + 120, 14, 500, 30, FONT.small, C.muted, TEXT_ALIGN_LEFT, "Changes apply right away and are saved for all your characters.")

    self.settingsRows = {}
    local y = 58
    for index, row in ipairs(SETTINGS_ROWS) do
        local card = rect(view, "SettingCard" .. index, PAD, y, CONTENT_W, 60, C.card, C.edge)
        label(card, "SettingName" .. index, 18, 6, 560, 26, FONT.bold, C.text, TEXT_ALIGN_LEFT, row.name)
        label(card, "SettingDesc" .. index, 18, 32, 600, 20, FONT.small, C.muted, TEXT_ALIGN_LEFT, row.desc)
        local entry = { row = row }
        if row.kind == "toggle" then
            entry.toggle = button(card, "SettingToggle" .. index, CONTENT_W - 18 - 100, 15, 100, 30, "", "secondary", function()
                self:SetSetting(row.key, not self:GetSetting(row))
            end)
        else
            local function change(delta)
                local value = math.max(row.min, math.min(row.max, self:GetSetting(row) + delta))
                self:SetSetting(row.key, value)
            end
            entry.plus = button(card, "SettingPlus" .. index, CONTENT_W - 18 - 34, 15, 34, 30, "+", "secondary", function() change(row.step) end)
            entry.value = label(card, "SettingValue" .. index, CONTENT_W - 18 - 34 - 76, 15, 72, 30, FONT.bold, C.gold, TEXT_ALIGN_CENTER)
            entry.minus = button(card, "SettingMinus" .. index, CONTENT_W - 18 - 34 - 76 - 38, 15, 34, 30, "-", "secondary", function() change(-row.step) end)
        end
        self.settingsRows[index] = entry
        y = y + 68
    end

    local card = rect(view, "SettingCardPos", PAD, y, CONTENT_W, 60, C.card, C.edge)
    label(card, "SettingNamePos", 18, 6, 560, 26, FONT.bold, C.text, TEXT_ALIGN_LEFT, "Loot button position")
    label(card, "SettingDescPos", 18, 32, 600, 20, FONT.small, C.muted, TEXT_ALIGN_LEFT, "Lost the button? Put it back at the right edge of the screen.")
    button(card, "SettingPos", CONTENT_W - 18 - 100, 15, 100, 30, "Reset", "secondary", function() self:ResetLauncherPosition() end)
    y = y + 68

    -- Key bindings: they live in the game's Controls menu; this shows what is set and opens the menu.
    local keys = rect(view, "SettingCardKeys", PAD, y, CONTENT_W, 100, C.card, C.edge)
    label(keys, "SettingNameKeys", 18, 6, 560, 26, FONT.bold, C.text, TEXT_ALIGN_LEFT, "Key bindings")
    label(keys, "SettingDescKeys", 18, 32, 600, 20, FONT.small, C.muted, TEXT_ALIGN_LEFT,
        "Pick your keys in Controls > Keybindings > Session Loot.")
    self.keyLabels = {}
    local actions = {
        { action = "SESSIONLOOT_TOGGLE_WINDOW", text = "Open / close window:" },
        { action = "SESSIONLOOT_TOGGLE_RECORDING", text = "Start / pause recording:" },
    }
    for i, item in ipairs(actions) do
        label(keys, "KeyName" .. i, 18, 52 + (i - 1) * 22, 220, 20, FONT.small, C.muted, TEXT_ALIGN_LEFT, item.text)
        self.keyLabels[i] = { action = item.action, value = label(keys, "KeyValue" .. i, 240, 52 + (i - 1) * 22, 240, 20, FONT.small, C.gold, TEXT_ALIGN_LEFT) }
    end
    button(keys, "SettingKeys", CONTENT_W - 18 - 160, 35, 160, 30, "Set keys", "primary", function() self:OpenControls() end)
    y = y + 108
    label(view, "SettingsNote", PAD, y, CONTENT_W, 40, FONT.small, C.faint, TEXT_ALIGN_LEFT,
        "Chat commands: /sloot opens or closes the window, /sloot settings opens this page, /sloot icon shows or hides the loot button.")
end

function app:BuildLauncher()
    local launcher = WINDOW_MANAGER:CreateTopLevelWindow(NAME .. "Launcher")
    self.launcher = launcher
    launcher:SetDimensions(54, 54)
    launcher:SetMouseEnabled(true)
    launcher:SetMovable(true)
    launcher:SetClampedToScreen(true)
    local pos = self.sv.launcherPos
    if pos then
        launcher:SetAnchor(TOPLEFT, GuiRoot, TOPLEFT, pos.x, pos.y)
    else
        launcher:SetAnchor(RIGHT, GuiRoot, RIGHT, -40, -160)
    end
    local frame = rect(launcher, "LauncherFrame", 0, 0, 54, 54, C.header, C.accent)
    frame:SetAnchorFill(launcher)
    local icon = make(launcher, "LauncherIcon", CT_TEXTURE, 9, 9, 36, 36)
    icon:SetTexture(ICON)
    icon:SetColor(unpack(C.accent))
    self.launcherDot = make(launcher, "LauncherDot", CT_TEXTURE, 38, 4, 12, 12)
    self.launcherDot:SetColor(unpack(C.warn))

    launcher:SetHandler("OnMoveStop", function(c)
        self.sv.launcherPos = { x = c:GetLeft(), y = c:GetTop() }
    end)
    launcher:SetHandler("OnMouseEnter", function(c)
        frame:SetCenterColor(unpack(C.cardHover))
        local total, count, unpriced = M.Summarize(self.sv.entries, priceProvider)
        local state = self.sv.recording and "Recording" or (self.sv.stopped and "Stopped" or "Paused")
        InitializeTooltip(InformationTooltip, c, LEFT, -6, 0)
        SetTooltipText(InformationTooltip, "Session Loot  -  " .. state .. "\n" .. money(total, unpriced) .. ", " ..
            plural(count, "item") .. "\n|c9AA3A8Click to open, drag to move.|r")
    end)
    launcher:SetHandler("OnMouseExit", function()
        frame:SetCenterColor(unpack(C.header))
        ClearTooltip(InformationTooltip)
    end)
    launcher:SetHandler("OnMouseUp", function(_, mouseButton, upInside)
        if upInside and mouseButton == MOUSE_BUTTON_INDEX_LEFT then self:Toggle() end
    end)

    if ZO_HUDFadeSceneFragment and HUD_SCENE and HUD_UI_SCENE then
        self.launcherFragment = ZO_HUDFadeSceneFragment:New(launcher)
        HUD_SCENE:AddFragment(self.launcherFragment)
        HUD_UI_SCENE:AddFragment(self.launcherFragment)
    end
end

function app:CreateUI()
    local window = WINDOW_MANAGER:CreateTopLevelWindow(NAME .. "Window")
    self.window = window
    window:SetDimensions(WIDTH, HEIGHT)
    local pos = self.sv.windowPos
    if pos then
        window:SetAnchor(TOPLEFT, GuiRoot, TOPLEFT, pos.x, pos.y)
    else
        window:SetAnchor(CENTER, GuiRoot, CENTER, 0, 0)
    end
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:SetMouseEnabled(true)
    window:SetDrawTier(DT_HIGH)
    window:SetDrawLayer(DL_OVERLAY)
    window:SetHidden(true)
    window:SetHandler("OnMoveStop", function(c)
        self.sv.windowPos = { x = c:GetLeft(), y = c:GetTop() }
    end)
    rect(window, "Background", 0, 0, WIDTH, HEIGHT, C.window, C.accent):SetAnchorFill(window)

    self:BuildHeader(window)
    self:BuildMain(window)
    self:BuildHistory(window)
    self:BuildSettings(window)
    self:BuildSupport(window)
    self:BuildLauncher()
    SCENE_MANAGER:RegisterTopLevel(window, false)
    self:ApplySettings()
end

function app:Open(view)
    if self.window:IsHidden() then self.viewing = nil end
    self:ShowView(view or "loot")
    if self.window:IsHidden() then
        raiseTooltips()
        self:Refresh()
        SCENE_MANAGER:ShowTopLevel(self.window)
    end
end

function app:Toggle()
    if self.window:IsHidden() then
        self:Open("loot")
    else
        SCENE_MANAGER:HideTopLevel(self.window)
    end
end

-- ---------------------------------------------------------------------------
-- Optional LibAddonMenu panel (same options as the Settings page)
-- ---------------------------------------------------------------------------
function app:RegisterPanel()
    local lam = LibAddonMenu2
    if not lam then return end
    local panelName = NAME .. "Settings"
    lam:RegisterAddonPanel(panelName, {
        type = "panel", name = "Session Loot", displayName = "Session Loot",
        author = "Deal Radar contributors", version = VERSION,
    })
    local options = {}
    for _, row in ipairs(SETTINGS_ROWS) do
        if row.kind == "toggle" then
            options[#options + 1] = {
                type = "checkbox", name = row.name, tooltip = row.desc, default = row.key ~= "autoStart" or false,
                getFunc = function() return self:GetSetting(row) end,
                setFunc = function(value) self:SetSetting(row.key, value) end,
            }
        else
            options[#options + 1] = {
                type = "slider", name = row.name .. " (%)", tooltip = row.desc,
                min = row.min, max = row.max, step = row.step, default = 100,
                getFunc = function() return self:GetSetting(row) end,
                setFunc = function(value) self:SetSetting(row.key, value) end,
            }
        end
    end
    lam:RegisterOptionControls(panelName, options)
end

local function loaded(_, addon)
    if addon ~= NAME then return end
    EVENT_MANAGER:UnregisterForEvent(NAME, EVENT_ADD_ON_LOADED)
    app.sv = ZO_SavedVars:NewAccountWide("SessionLootSavedVariables", 1, nil, {
        recording = false, linkInWhisper = true, stack = false, entries = {}, elapsedSeconds = 0, history = {},
        settings = { showIcon = true, autoStart = false, scale = 100, opacity = 100 },
    })
    app.sv.history = app.sv.history or {}
    if app.sv.settings.autoStart and not app.sv.recording then
        if app.sv.stopped then app.sv.entries, app.sv.elapsedSeconds, app.sv.stopped = {}, 0, false end
        app.sv.startedAt = GetTimeStamp()
        app.sv.recording = true
    end
    if app.sv.recording and not app.sv.startedAt then app.sv.startedAt = GetTimeStamp() end
    app:CreateUI()
    app:RegisterPanel()
    EVENT_MANAGER:RegisterForUpdate(NAME .. "Timer", 1000, function()
        if not app.window:IsHidden() then app:RefreshTimer() end
    end)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_LOOT_RECEIVED, function(_, receivedBy, link, quantity, _, lootType, isSelf)
        app:Record(receivedBy, link, quantity, lootType, isSelf)
    end)
    SLASH_COMMANDS["/sessionloot"] = function(args)
        local command = string.lower(args or "")
        if command == "settings" then
            app:Open("settings")
        elseif command == "support" then
            app:Open("support")
        elseif command == "icon" then
            app:SetSetting("showIcon", not app.sv.settings.showIcon)
            say(app.sv.settings.showIcon and "Loot button shown." or "Loot button hidden. Type /sloot icon to show it again.")
        else
            app:Toggle()
        end
    end
    SLASH_COMMANDS["/sloot"] = SLASH_COMMANDS["/sessionloot"]
end
EVENT_MANAGER:RegisterForEvent(NAME, EVENT_ADD_ON_LOADED, loaded)
