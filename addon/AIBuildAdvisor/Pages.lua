AIBuildAdvisor = AIBuildAdvisor or {}
local ADDON = AIBuildAdvisor
local T = ADDON.Theme

local Pages = {}
ADDON.Pages = Pages

Pages.ORDER = { "advisor", "character", "gear", "skills", "champion", "advice", "compare", "builds", "versus", "library", "reagents", "support" }
Pages.filter = "all"
Pages.hideDone = false

local function UI() return ADDON.UI end
local L = ADDON.L

-- "Analyze only this tab" block shown on the Character, Gear, Skills and Champion pages (defined below).
local TabAnalysis

local function Number(value)
    if type(value) ~= "number" then return value == nil and "-" or tostring(value) end
    if ZO_CommaDelimitNumber then return ZO_CommaDelimitNumber(math.floor(value + 0.5)) end
    return tostring(math.floor(value + 0.5))
end

-- ---------------------------------------------------------------------------
-- Shared building blocks
-- ---------------------------------------------------------------------------

-- Generic card with an icon, title and wrapped body text. Returns the card.
local function InfoCard(canvas, key, opts)
    local W = canvas.width
    local card = canvas:Get(key, function(p)
        local c = T.Panel(p)
        c.aibaIcon = T.Texture(c, nil, 48)
        c.aibaIcon:SetAnchor(TOPLEFT, c, TOPLEFT, 20, 18)
        c.aibaTitle = T.Label(c, T.FONTS.h2)
        c.aibaTitle:SetAnchor(TOPLEFT, c, TOPLEFT, 84, 18)
        c.aibaBody = T.Label(c, T.FONTS.body, T.COLORS.muted)
        c.aibaBody:SetAnchor(TOPLEFT, c.aibaTitle, BOTTOMLEFT, 0, 6)
        c.aibaButton = T.Button(c, "", 180, 34, "primary")
        c.aibaButton2 = T.Button(c, "", 180, 34, "secondary")
        return c
    end)
    T.SetPanelColors(card, opts.center or T.COLORS.card, opts.edge or T.COLORS.border)
    card.aibaIcon:SetTexture(opts.icon or T.ICONS.empty)
    card.aibaIcon:SetColor(T.Unpack(opts.iconColor or T.COLORS.gold))
    card.aibaTitle:SetText(opts.title or "")
    card.aibaTitle:SetColor(T.Unpack(opts.titleColor or T.COLORS.text))
    local bodyWidth = W - 84 - 24
    card.aibaTitle:SetWidth(bodyWidth)
    card.aibaBody:SetWidth(bodyWidth)
    card.aibaBody:SetText(opts.body or "")

    local height = 18 + card.aibaTitle:GetTextHeight() + 6 + card.aibaBody:GetTextHeight() + 18
    local buttons = { { card.aibaButton, opts.button }, { card.aibaButton2, opts.button2 } }
    local x = 84
    local hasButtons = false
    for _, entry in ipairs(buttons) do
        local button, spec = entry[1], entry[2]
        if spec then
            hasButtons = true
            T.ConfigureButton(button, spec.label, spec.style or "primary", spec.onClick, spec.enabled, spec.tooltip)
            button:ClearAnchors()
            button:SetAnchor(TOPLEFT, card, TOPLEFT, x, height)
            button:SetHidden(false)
            x = x + 192
        else
            button:SetHidden(true)
        end
    end
    if hasButtons then height = height + 34 + 18 end
    height = math.max(height, 86)

    card:SetDimensions(W, height)
    canvas:Place(card, 0, canvas.y)
    canvas.y = canvas.y + height + 12
    return card
end

-- Numbered wizard step header.
local function StepHeader(canvas, key, number, title, hint)
    canvas:Space(8)
    local header = canvas:Get(key, function(p)
        local c = T.Container(p)
        c:SetDimensions(canvas.width, 32)
        c.aibaBadge = T.Panel(c, T.COLORS.gold, T.COLORS.goldDark)
        c.aibaBadge:SetDimensions(28, 28)
        c.aibaBadge:SetAnchor(LEFT, c, LEFT, 0, 0)
        c.aibaNumber = T.Label(c.aibaBadge, T.FONTS.h3, T.COLORS.dark)
        c.aibaNumber:SetAnchor(CENTER, c.aibaBadge, CENTER, 0, 0)
        c.aibaTitle = T.Label(c, T.FONTS.h2, T.COLORS.text)
        c.aibaTitle:SetAnchor(LEFT, c.aibaBadge, RIGHT, 12, -1)
        c.aibaHint = T.Label(c, T.FONTS.small, T.COLORS.muted)
        c.aibaHint:SetAnchor(RIGHT, c, RIGHT, 0, 0)
        return c
    end)
    header.aibaNumber:SetText(tostring(number))
    header.aibaTitle:SetText(title)
    header.aibaHint:SetText(hint or "")
    canvas:Place(header, 0, canvas.y)
    canvas.y = canvas.y + 42
end

-- Wrapping row of selectable chips.
local function ChipRow(canvas, key, items, isSelected, onSelect)
    local x, chipH, gap = 0, 32, 8
    for index, item in ipairs(items) do
        local chip = canvas:Get(key .. index, function(p)
            local c = T.Selectable(p)
            c.aibaLabel = T.Label(c, T.FONTS.small)
            c.aibaLabel:SetAnchor(CENTER, c, CENTER, 0, 0)
            return c
        end)
        local selected = isSelected(item)
        chip.aibaLabel:SetText(item.label)
        chip.aibaLabel:SetColor(T.Unpack(selected and T.COLORS.gold or T.COLORS.text))
        local width = chip.aibaLabel:GetTextWidth() + 36
        chip:SetDimensions(width, chipH)
        if x > 0 and x + width > canvas.width then
            x = 0
            canvas.y = canvas.y + chipH + gap
        end
        canvas:Place(chip, x, canvas.y)
        chip.aibaOnClick = function() onSelect(item) end
        T.SetSelected(chip, selected)
        x = x + width + gap
    end
    canvas.y = canvas.y + chipH + 12
end

-- Drop-down list: a button showing the choice; clicking it opens the list under it. One list is open at a time (Pages.openDropdown).
local function Dropdown(canvas, key, items, selectedId, onSelect, emptyLabel)
    local current
    for _, item in ipairs(items) do if item.id == selectedId then current = item end end
    local header = canvas:Get(key, function(p)
        local c = T.Selectable(p)
        c.aibaLabel = T.Label(c, T.FONTS.body)
        c.aibaLabel:SetAnchor(LEFT, c, LEFT, 14, 0)
        c.aibaCaret = T.Label(c, T.FONTS.body, T.COLORS.gold)
        c.aibaCaret:SetAnchor(RIGHT, c, RIGHT, -14, 0)
        return c
    end)
    local open = Pages.openDropdown == key
    header:SetDimensions(canvas.width, 36)
    header.aibaLabel:SetWidth(canvas.width - 60)
    header.aibaLabel:SetText(current and current.label or emptyLabel or "")
    header.aibaLabel:SetColor(T.Unpack(current and T.COLORS.text or T.COLORS.muted))
    header.aibaCaret:SetText(open and "^" or "v")
    header.aibaOnClick = function()
        Pages.openDropdown = (not open) and key or nil
        UI().Refresh()
    end
    T.SetSelected(header, open)
    canvas:Place(header, 0, canvas.y)
    canvas.y = canvas.y + 40
    if not open then
        canvas.y = canvas.y + 6
        return
    end
    for index, item in ipairs(items) do
        local row = canvas:Get(key .. "Row" .. index, function(p)
            local c = T.Selectable(p)
            c.aibaLabel = T.Label(c, T.FONTS.small)
            c.aibaLabel:SetAnchor(LEFT, c, LEFT, 14, 0)
            return c
        end)
        local selected = item.id == selectedId
        row:SetDimensions(canvas.width - 24, 30)
        row.aibaLabel:SetWidth(canvas.width - 60)
        row.aibaLabel:SetText(item.label)
        row.aibaLabel:SetColor(T.Unpack(selected and T.COLORS.gold or T.COLORS.text))
        row.aibaOnClick = function()
            Pages.openDropdown = nil
            onSelect(item)
        end
        T.SetSelected(row, selected)
        canvas:Place(row, 24, canvas.y)
        canvas.y = canvas.y + 32
    end
    canvas.y = canvas.y + 10
end

-- Row of equal-width selectable cards: icon (optional), title, description.
local function CardChoiceRow(canvas, key, items, height, isSelected, onSelect, decorate)
    local gap = 12
    local width = (canvas.width - gap * (#items - 1)) / #items
    for index, item in ipairs(items) do
        local card = canvas:Get(key .. index, function(p)
            local c = T.Selectable(p)
            c.aibaIcon = T.Texture(c, nil, 44)
            c.aibaIcon:SetAnchor(TOP, c, TOP, 0, 14)
            c.aibaTitle = T.Label(c, T.FONTS.h3)
            c.aibaTitle:SetHorizontalAlignment(TEXT_ALIGN_CENTER)
            c.aibaDesc = T.Label(c, T.FONTS.tiny, T.COLORS.muted)
            c.aibaDesc:SetHorizontalAlignment(TEXT_ALIGN_CENTER)
            return c
        end)
        local selected = isSelected(item)
        card:SetDimensions(width, height)
        canvas:Place(card, (index - 1) * (width + gap), canvas.y)
        local titleTop = 14
        if item.icon then
            card.aibaIcon:SetHidden(false)
            card.aibaIcon:SetTexture(T.ICONS[item.icon] or item.icon)
            card.aibaIcon:SetColor(T.Unpack(selected and T.COLORS.gold or T.COLORS.text))
            titleTop = 64
        else
            card.aibaIcon:SetHidden(true)
        end
        card.aibaTitle:ClearAnchors()
        card.aibaTitle:SetAnchor(TOP, card, TOP, 0, titleTop)
        card.aibaTitle:SetWidth(width - 16)
        card.aibaTitle:SetText(item.label)
        card.aibaTitle:SetColor(T.Unpack(selected and T.COLORS.gold or T.COLORS.text))
        card.aibaDesc:ClearAnchors()
        card.aibaDesc:SetAnchor(TOP, card.aibaTitle, BOTTOM, 0, 4)
        card.aibaDesc:SetWidth(width - 20)
        card.aibaDesc:SetText(item.desc or "")
        card.aibaOnClick = function() onSelect(item) end
        T.SetSelected(card, selected)
        if decorate then decorate(card, item, selected, width, height) end
    end
    canvas.y = canvas.y + height + 12
end

-- "Change level" meter: 3 small bars, filled up to the level.
local function DecorateLevel(card, item, selected, width, height)
    card.aibaMeter = card.aibaMeter or {}
    for i = 1, 3 do
        local bar = card.aibaMeter[i]
        if not bar then
            bar = T.Rect(card, T.COLORS.track)
            bar:SetDimensions(26, 6)
            card.aibaMeter[i] = bar
        end
        bar:ClearAnchors()
        bar:SetAnchor(BOTTOMLEFT, card, BOTTOMLEFT, width / 2 - 45 + (i - 1) * 32, -14)
        local filled = i <= item.level
        local color = not filled and T.COLORS.track or (item.level == 3 and T.COLORS.bad or (item.level == 2 and T.COLORS.warn or T.COLORS.ok))
        bar:SetColor(T.Unpack(color))
        bar:SetAlpha(selected and 1 or 0.7)
    end
end

-- Key/value rows inside a titled card. rows = { { label, value, tooltip? }, ... }
local function StatCard(canvas, key, title, rows, x, width, accent)
    local rowH = 24
    local card = canvas:Get(key, function(p)
        local c = T.Panel(p)
        c.aibaTitle = T.Label(c, T.FONTS.h3, T.COLORS.gold)
        c.aibaTitle:SetAnchor(TOPLEFT, c, TOPLEFT, 16, 12)
        c.aibaAccent = T.Rect(c, T.COLORS.gold)
        c.aibaAccent:SetAnchor(TOPLEFT, c, TOPLEFT, 0, 0)
        c.aibaAccent:SetAnchor(TOPRIGHT, c, TOPRIGHT, 0, 0)
        c.aibaAccent:SetHeight(3)
        c.aibaRows = {}
        return c
    end)
    card.aibaTitle:SetText(title)
    card.aibaAccent:SetColor(T.Unpack(accent or T.COLORS.gold))
    for i, row in ipairs(rows) do
        local r = card.aibaRows[i]
        if not r then
            r = T.Container(card)
            r.aibaLabel = T.Label(r, T.FONTS.small, T.COLORS.muted)
            r.aibaLabel:SetAnchor(LEFT, r, LEFT, 0, 0)
            r.aibaValue = T.Label(r, T.FONTS.h3, T.COLORS.text)
            r.aibaValue:SetAnchor(RIGHT, r, RIGHT, 0, 0)
            r.aibaValue:SetHorizontalAlignment(TEXT_ALIGN_RIGHT)
            card.aibaRows[i] = r
        end
        r:SetHidden(false)
        r:ClearAnchors()
        r:SetDimensions(width - 32, rowH)
        r:SetAnchor(TOPLEFT, card, TOPLEFT, 16, 42 + (i - 1) * rowH)
        r.aibaLabel:SetText(row[1])
        r.aibaValue:SetText(row[2])
        T.Tooltip(r, row[3])
    end
    for i = #rows + 1, #card.aibaRows do card.aibaRows[i]:SetHidden(true) end
    local height = 42 + #rows * rowH + 12
    card:SetDimensions(width, height)
    canvas:Place(card, x, canvas.y)
    return height
end

local function EmptyState(canvas, key, icon, title, body, button)
    canvas:Space(30)
    return InfoCard(canvas, key, { icon = icon, title = title, body = body, button = button, iconColor = T.COLORS.muted })
end

local function QualityColor(qualityId)
    if qualityId and GetItemQualityColor then
        local ok, color = pcall(GetItemQualityColor, qualityId)
        if ok and color and color.UnpackRGBA then
            return { color:UnpackRGBA() }
        end
    end
    return T.COLORS.text
end

-- Set names as small clickable chips: hover shows the game's item tooltip, click opens it like an item linked in
-- chat, Shift+click puts the link in the chat box. Names the game does not know stay plain.
local SET_LINK_HINT = "Click to open, Shift+click to link in chat."

local function SetChip(row, i)
    local chip = row.aibaChips[i]
    if chip then return chip end
    chip = T.Panel(row, T.COLORS.dark, T.COLORS.border)
    chip.aibaLabel = T.Label(chip, T.FONTS.small)
    chip.aibaLabel:SetAnchor(LEFT, chip, LEFT, 8, 0)
    chip.aibaLabel:SetMaxLineCount(1)
    T.SetMouseHandler(chip, "OnMouseEnter", function(self)
        self:SetEdgeColor(T.Unpack(T.COLORS.gold))
        if self.aibaLink then
            ADDON.Items.ShowTooltip(self, self.aibaLink)
        else
            InitializeTooltip(InformationTooltip, self, BOTTOM, 0, -6)
            SetTooltipText(InformationTooltip, L("No preview: the game has no set with this name (crafted sets you don't wear, or another client language)."))
        end
    end)
    T.SetMouseHandler(chip, "OnMouseExit", function(self)
        self:SetEdgeColor(T.Unpack(T.COLORS.border))
        ADDON.Items.HideTooltip()
        ClearTooltip(InformationTooltip)
    end)
    T.SetMouseHandler(chip, "OnMouseUp", function(self, mouseButton, upInside)
        if upInside and mouseButton == MOUSE_BUTTON_INDEX_LEFT and self.aibaLink then
            T.Click()
            ADDON.Items.Open(self.aibaLink)
        end
    end)
    row.aibaChips[i] = chip
    return chip
end

local function SetChipRow(parent)
    local row = T.Container(parent)
    row.aibaChips = {}
    return row
end

-- entries: { { name = "Pillar of Nirn", text = "Pillar of Nirn (5)" }, ... }. Wraps at width; returns the height.
local function FillSetChips(row, entries, width)
    local x, y, h = 0, 0, 24
    for i, entry in ipairs(entries) do
        local chip = SetChip(row, i)
        chip:SetHidden(false)
        chip.aibaLink = ADDON.Items.SetLink(entry.name)
        chip.aibaLabel:SetText(entry.text or entry.name)
        chip.aibaLabel:SetColor(T.Unpack(chip.aibaLink and T.COLORS.gold or T.COLORS.muted))
        local w = math.min(width, chip.aibaLabel:GetTextWidth() + 16)
        chip.aibaLabel:SetWidth(w - 16)
        if x > 0 and x + w > width then x, y = 0, y + h + 6 end
        chip:SetDimensions(w, h)
        chip:ClearAnchors()
        chip:SetAnchor(TOPLEFT, row, TOPLEFT, x, y)
        x = x + w + 6
    end
    for i = #entries + 1, #row.aibaChips do row.aibaChips[i]:SetHidden(true) end
    local height = #entries > 0 and y + h or 0
    row:SetDimensions(width, math.max(1, height))
    row:SetHidden(#entries == 0)
    return height
end

local function BuildSetEntries(build)
    local entries = {}
    for _, set in ipairs(build.sets or {}) do
        entries[#entries + 1] = { name = set.name, text = set.equipped and string.format("%s (%d)", set.name, set.equipped) or set.name }
    end
    return entries
end

local function RefreshAction()
    return { label = L("Refresh"), style = "ghost", onClick = function() UI().Refresh(); UI().Toast(L("Build data refreshed."), "ok") end }
end

-- Copies a list of options with their label/desc translated.
local function Localized(list)
    local out = {}
    for i, entry in ipairs(list) do
        local copy = {}
        for k, v in pairs(entry) do copy[k] = v end
        copy.label = L(entry.label)
        if entry.desc then copy.desc = L(entry.desc) end
        out[i] = copy
    end
    return out
end

-- Help text for a companion that is missing or stopped. Returns title, body.
local function CompanionHelp(health)
    local lastSeen = ADDON.GetLastSeenText()
    local steps = L("1. Start the companion on your PC: |cDDBB6Baiba watch|r\n2. Make sure the addon is installed (|cDDBB6Baiba install-addon|r) and you are signed in (|cDDBB6Baiba connect|r).\n3. Press Retry. This reloads the UI so the addon can read the companion's files.")
    if health == "stopped" then
        return L("The companion is not running"),
            L("The companion reported that it was stopped.") .. (lastSeen and ("\n" .. lastSeen) or "") .. "\n\n" .. steps
    end
    return L("Companion app not detected"),
        L("The addon has not found any status from the companion yet.") .. "\n\n" .. steps
end

local function RetryButton()
    return { label = L("Retry"), style = "primary", onClick = function() ReloadUI("ingame") end,
        tooltip = L("Reloads the UI to load the latest companion files.") }
end

-- ---------------------------------------------------------------------------
-- Page: Advisor (wizard)
-- ---------------------------------------------------------------------------
local function RenderAdvisor(canvas)
    local prefs = ADDON.sv.preferences
    local status = ADDON.GetStatus()
    local connected = ADDON.IsConnected()
    local health = ADDON.GetCompanionHealth()

    StepHeader(canvas, "s1", 1, L("Connect your AI"), connected and health == "ok" and T.Hex("ok", L("Ready")) or T.Hex("warn", L("Action needed")))
    if health ~= "ok" and not connected then
        local title, body = CompanionHelp(health)
        InfoCard(canvas, "conn", {
            icon = T.ICONS.advice, iconColor = T.COLORS.bad, title = title, body = body,
            button = RetryButton(),
        })
    elseif connected then
        local body = L("Model: %s", tostring(status.model or "default"))
        local button
        if health == "stopped" then
            local _, help = CompanionHelp(health)
            body = body .. "\n" .. T.Hex("warn", help)
            button = RetryButton()
        end
        InfoCard(canvas, "conn", {
            icon = T.ICONS.advice, iconColor = health == "ok" and T.COLORS.ok or T.COLORS.warn,
            title = L("Connected to %s", tostring(status.provider or "AI")), body = body, button = button,
        })
    else
        InfoCard(canvas, "conn", {
            icon = T.ICONS.advice, iconColor = T.COLORS.warn, title = L("Sign in to your AI provider"),
            body = L("A browser page opens so you can sign in. Your key stays on your PC; requests are billed to your own provider account. Type /reloadui after signing in."),
            button = { label = L("Connect AI"), style = "primary", onClick = ADDON.ConnectAI },
        })
    end

    StepHeader(canvas, "s2", 2, L("Choose your goal"), L("What should your build excel at?"))
    CardChoiceRow(canvas, "goal", Localized(ADDON.GOALS), 138,
        function(item) return prefs.goal == item.id end,
        function(item) prefs.goal = item.id; UI().Refresh() end)

    StepHeader(canvas, "s3", 3, L("Where will you play?"), L("Content changes the best choices"))
    ChipRow(canvas, "content", Localized(ADDON.CONTENT),
        function(item) return prefs.content == item.id end,
        function(item) prefs.content = item.id; UI().Refresh() end)

    StepHeader(canvas, "s4", 4, L("How much can change?"), L("The AI will respect this strictly"))
    CardChoiceRow(canvas, "change", Localized(ADDON.CHANGE_LEVELS), 112,
        function(item) return prefs.changeLevel == item.id end,
        function(item) prefs.changeLevel = item.id; UI().Refresh() end,
        DecorateLevel)

    StepHeader(canvas, "s5", 5, L("What should the AI review?"), L("Analyze everything, or only one part of your build"))
    ChipRow(canvas, "focus", Localized(ADDON.FOCUS),
        function(item) return (prefs.focus or "all") == item.id end,
        function(item) prefs.focus = item.id; UI().Refresh() end)

    StepHeader(canvas, "s6", 6, L("Analyze"), nil)
    local goal = ADDON.FindById(ADDON.GOALS, prefs.goal)
    local content = ADDON.FindById(ADDON.CONTENT, prefs.content)
    local change = ADDON.FindById(ADDON.CHANGE_LEVELS, prefs.changeLevel)
    local focus = ADDON.FindById(ADDON.FOCUS, prefs.focus or "all")
    InfoCard(canvas, "go", {
        icon = T.ICONS[goal.icon], title = L("%s build for %s", L(goal.label), L(content.label)),
        body = L("Change level: %s", T.Hex("gold", L(change.label))) .. "\n" .. L("Review: %s", T.Hex("gold", L(focus.label))) .. "\n"
            .. L("Your gear, sets, skills, passives, champion points, attributes and stats will be sent to the AI."),
        center = T.COLORS.cardActive, edge = T.COLORS.gold,
        button = {
            label = L("Analyze my build"), style = "primary",
            onClick = function()
                local warning = connected and "" or "\n\n" .. T.Hex("warn", L("You are not connected yet - the analysis will fail until you connect."))
                UI().Confirm(L("Send your build?"),
                    L("Your UI will reload for a few seconds so the companion app can read your build. Results appear in the AI Advice tab.") .. warning,
                    L("Send build"), function() ADDON.SubmitAnalysis() end)
            end,
        },
        button2 = { label = L("Review my build"), style = "secondary", onClick = function() UI().ShowPage("character") end },
    })
end

-- ---------------------------------------------------------------------------
-- Page: Character
-- ---------------------------------------------------------------------------
local function RenderCharacter(canvas)
    local C = ADDON.Collector
    local character = C.CollectCharacter(true)
    local attributes = C.CollectAttributes()
    local stats = C.CollectStats()
    local W = canvas.width

    InfoCard(canvas, "hero", {
        icon = character.classIcon or T.ICONS.character, iconColor = T.COLORS.text,
        title = tostring(character.name),
        body = string.format("%s %s  -  %s  -  %s CP\n%s", tostring(character.race), tostring(character.class),
            L("Level %s", tostring(character.level)), Number(character.championPoints), tostring(character.server or "")),
        center = T.COLORS.cardActive, edge = T.COLORS.gold,
    })
    TabAnalysis(canvas, "stats", "character")

    canvas:Section("attr", L("Attributes"), attributes.unspent and attributes.unspent > 0 and
        T.Hex("warn", L("%d unspent point(s)!", attributes.unspent)) or nil)
    local bars = {
        { L("Health"), attributes.health, T.COLORS.health, stats.maxHealth },
        { L("Magicka"), attributes.magicka, T.COLORS.magicka, stats.maxMagicka },
        { L("Stamina"), attributes.stamina, T.COLORS.stamina, stats.maxStamina },
    }
    for i, entry in ipairs(bars) do
        local _, label = canvas:Text("attrL" .. i, entry[1], T.FONTS.h3, T.COLORS.text, 0, 120)
        canvas.y = canvas.y - label:GetTextHeight()
        local bar = canvas:Get("attrB" .. i, function(p) return T.ProgressBar(p, W - 260, 20) end)
        canvas:Place(bar, 120, canvas.y + 1)
        T.SetProgress(bar, (entry[2] or 0) / 64, entry[3], L("%s / 64 points", tostring(entry[2] or 0)))
        local _, max = canvas:Text("attrM" .. i, L("%s max", Number(entry[4])), T.FONTS.small, T.COLORS.muted, W - 125, 125)
        max:SetHorizontalAlignment(TEXT_ALIGN_RIGHT)
        canvas.y = canvas.y + 12
    end

    canvas:Section("stats", L("Combat stats"), L("Hover for details"))
    local colW = (W - 24) / 3
    local critTip = L("Critical rating (not %)")
    local h1 = StatCard(canvas, "offense", L("Offense"), {
        { L("Weapon damage"), Number(stats.weaponDamage) },
        { L("Spell damage"), Number(stats.spellDamage) },
        { L("Weapon crit"), Number(stats.weaponCritical), critTip },
        { L("Spell crit"), Number(stats.spellCritical), critTip },
        { L("Phys. penetration"), Number(stats.physPenetration) },
        { L("Spell penetration"), Number(stats.spellPenetration) },
    }, 0, colW, T.COLORS.bad)
    local h2 = StatCard(canvas, "resources", L("Resources"), {
        { L("Max health"), Number(stats.maxHealth) },
        { L("Max magicka"), Number(stats.maxMagicka) },
        { L("Max stamina"), Number(stats.maxStamina) },
        { L("Health recovery"), Number(stats.healthRecovery) },
        { L("Magicka recovery"), Number(stats.magickaRecovery) },
        { L("Stamina recovery"), Number(stats.staminaRecovery) },
    }, colW + 12, colW, T.COLORS.info)
    local h3 = StatCard(canvas, "defense", L("Defense"), {
        { L("Physical resist"), Number(stats.physResistance) },
        { L("Spell resist"), Number(stats.spellResistance) },
        { L("Crit resistance"), Number(stats.critResistance) },
    }, (colW + 12) * 2, colW, T.COLORS.ok)
    canvas.y = canvas.y + math.max(h1, h2, h3) + 12

    canvas:Section("buffs", L("Long-lasting buffs"), L("Mundus, food, passives"))
    local buffs = {}
    for _, buff in ipairs(C.CollectBuffs()) do
        if buff.permanent or (buff.remainingSeconds or 0) > 600 then
            buffs[#buffs + 1] = { label = buff.name }
        end
        if #buffs >= 24 then break end
    end
    if #buffs == 0 then
        canvas:Text("noBuffs", L("No long-lasting buffs. Consider food/drink and a mundus stone!"), T.FONTS.body, T.COLORS.warn)
    else
        ChipRow(canvas, "buff", buffs, function() return false end, function() end)
    end
end

-- ---------------------------------------------------------------------------
-- Page: Gear & sets
-- ---------------------------------------------------------------------------
local NO_GEAR_DETAILS = { poison = true, backupPoison = true }
local JEWELRY_SLOTS = { neck = true, ring1 = true, ring2 = true }

local function GearTypeText(item)
    if item.armorType then return item.armorType end
    if item.weaponType then return item.weaponType end
    if JEWELRY_SLOTS[item.slot] then return L("Jewelry") end
    if NO_GEAR_DETAILS[item.slot] then return L("Poison") end
    return "-"
end

local function GearStatText(item)
    if type(item.armorRating) == "number" and item.armorRating > 0 then return L("Armor %s", Number(item.armorRating)) end
    if type(item.weaponPower) == "number" and item.weaponPower > 0 then return L("Damage %s", Number(item.weaponPower)) end
    return "-"
end

local function GearMetaText(item)
    local parts = {}
    if type(item.requiredCP) == "number" and item.requiredCP > 0 then parts[#parts + 1] = "CP " .. item.requiredCP
    elseif type(item.level) == "number" then parts[#parts + 1] = L("Lv %d", item.level) end
    if type(item.condition) == "number" then parts[#parts + 1] = string.format("%d%%", item.condition) end
    if item.crafted then parts[#parts + 1] = L("Crafted") end
    return table.concat(parts, "  -  ")
end

local function EnchantDetailText(item)
    local text = item.enchantDescription or ""
    if type(item.enchantMaxCharges) == "number" and item.enchantMaxCharges > 0 then
        text = string.format("%s (%s %d/%d)", text, L("charges"), item.enchantCharges or 0, item.enchantMaxCharges)
    end
    return text
end

-- Row layout of the equipped-items table (x offset, width), measured inside the row.
local GEAR_COLUMNS = {
    name = { 58, 206 }, type = { 272, 86 }, trait = { 366, 112 }, enchant = { 486, 128 }, stats = { 622, 60 },
}

local function GearSummary(canvas, gear, sets, weights)
    local W = canvas.width
    local tileW, gap = (W - 30) / 4, 10
    local weightParts = {}
    for _, key in ipairs({ "heavy", "medium", "light" }) do
        if (weights[key] or 0) > 0 then weightParts[#weightParts + 1] = string.format("%d %s", weights[key], L(key == "heavy" and "Heavy" or key == "medium" and "Medium" or "Light")) end
    end
    local armor, missing = 0, 0
    for _, item in ipairs(gear) do
        if type(item.armorRating) == "number" then armor = armor + item.armorRating end
        if not NO_GEAR_DETAILS[item.slot] and (not item.trait or not item.enchant) then missing = missing + 1 end
    end
    local tiles = {
        { L("Armor weight"), #weightParts > 0 and table.concat(weightParts, " / ") or "-", T.COLORS.text },
        { L("Sets"), tostring(#sets), T.COLORS.text },
        { L("Armor rating"), Number(armor), T.COLORS.text },
        { L("Missing trait or enchant"), tostring(missing), missing > 0 and T.COLORS.warn or T.COLORS.ok },
    }
    for i, tile in ipairs(tiles) do
        local card = canvas:Get("sum" .. i, function(p)
            local c = T.Panel(p)
            c.aibaTitle = T.Label(c, T.FONTS.tiny, T.COLORS.muted)
            c.aibaTitle:SetAnchor(TOPLEFT, c, TOPLEFT, 12, 8)
            c.aibaValue = T.Label(c, T.FONTS.h3)
            c.aibaValue:SetAnchor(TOPLEFT, c, TOPLEFT, 12, 28)
            return c
        end)
        card:SetDimensions(tileW, 58)
        canvas:Place(card, (i - 1) * (tileW + gap), canvas.y)
        card.aibaTitle:SetText(zo_strupper(tile[1]))
        card.aibaTitle:SetWidth(tileW - 20)
        card.aibaValue:SetText(tile[2])
        card.aibaValue:SetWidth(tileW - 20)
        card.aibaValue:SetColor(T.Unpack(tile[3]))
    end
    canvas.y = canvas.y + 68
end

local function GearHeader(canvas)
    local head = canvas:Get("gearHead", function(p)
        local c = T.Container(p)
        c:SetDimensions(canvas.width, 20)
        c.aibaCells = {}
        for id, col in pairs(GEAR_COLUMNS) do
            local label = T.Label(c, T.FONTS.tiny, T.COLORS.muted)
            label:SetAnchor(TOPLEFT, c, TOPLEFT, col[1], 0)
            c.aibaCells[id] = label
        end
        return c
    end)
    local titles = { name = "ITEM", type = "TYPE", trait = "TRAIT", enchant = "ENCHANT", stats = "STATS" }
    for id, label in pairs(head.aibaCells) do label:SetText(L(titles[id])) end
    canvas:Place(head, 0, canvas.y)
    canvas.y = canvas.y + 22
end

local function GearRow(canvas, index, item)
    local W = canvas.width
    local row = canvas:Get("item" .. index, function(p)
        local c = T.Panel(p)
        c.aibaFrame = T.Panel(c, T.COLORS.dark, T.COLORS.border)
        c.aibaFrame:SetDimensions(42, 42)
        c.aibaFrame:SetAnchor(LEFT, c, LEFT, 8, 0)
        c.aibaIcon = T.Texture(c.aibaFrame, nil, 38)
        c.aibaIcon:SetAnchor(CENTER, c.aibaFrame, CENTER, 0, 0)
        c.aibaCells = {}
        for id, col in pairs(GEAR_COLUMNS) do
            local top = T.Label(c, id == "name" and T.FONTS.h3 or T.FONTS.small)
            top:SetAnchor(TOPLEFT, c, TOPLEFT, col[1], 8)
            top:SetWidth(col[2])
            top:SetMaxLineCount(1)
            local bottom = T.Label(c, T.FONTS.tiny, T.COLORS.muted)
            bottom:SetAnchor(TOPLEFT, c, TOPLEFT, col[1], 31)
            bottom:SetWidth(col[2])
            bottom:SetMaxLineCount(1)
            c.aibaCells[id] = { top = top, bottom = bottom }
        end
        c.aibaCells.stats.top:SetHorizontalAlignment(TEXT_ALIGN_RIGHT)
        c.aibaCells.stats.bottom:SetHorizontalAlignment(TEXT_ALIGN_RIGHT)
        T.SetMouseHandler(c, "OnMouseEnter", function(self)
            self:SetCenterColor(T.Unpack(T.COLORS.cardHover))
            if self.aibaLink then
                InitializeTooltip(ItemTooltip, self, RIGHT, -8, 0, LEFT)
                ItemTooltip:SetLink(self.aibaLink)
            end
        end)
        T.SetMouseHandler(c, "OnMouseExit", function(self)
            self:SetCenterColor(T.Unpack(T.COLORS.card))
            ClearTooltip(ItemTooltip)
        end)
        T.SetMouseHandler(c, "OnMouseUp", function(self, mouseButton, upInside)
            if upInside and mouseButton == MOUSE_BUTTON_INDEX_LEFT and self.aibaLink then
                T.Click()
                ADDON.Items.Open(self.aibaLink)
            end
        end)
        return c
    end)
    row:SetDimensions(W, 54)
    canvas:Place(row, 0, canvas.y)
    canvas.y = canvas.y + 58

    local quality = QualityColor(item.qualityId)
    local cells = row.aibaCells
    local needsDetails = not NO_GEAR_DETAILS[item.slot]
    row.aibaLink = item.link
    row.aibaFrame:SetEdgeColor(T.Unpack(quality))
    row.aibaIcon:SetTexture(item.icon or T.ICONS.empty)

    cells.name.top:SetText(item.name or "?")
    cells.name.top:SetColor(T.Unpack(quality))
    cells.name.bottom:SetText(item.set and T.Hex("gold", item.set) or L("No set"))

    cells.type.top:SetText(GearTypeText(item))
    cells.type.bottom:SetText(L(ADDON.Collector.SLOT_LABELS[item.slot] or item.slot))

    if item.trait then
        cells.trait.top:SetText(item.trait)
        cells.trait.top:SetColor(T.Unpack(T.COLORS.text))
    else
        cells.trait.top:SetText(needsDetails and L("No trait") or "-")
        cells.trait.top:SetColor(T.Unpack(needsDetails and T.COLORS.warn or T.COLORS.muted))
    end
    cells.trait.bottom:SetText(item.traitDescription or "")

    if item.enchant then
        cells.enchant.top:SetText(item.enchant)
        cells.enchant.top:SetColor(T.Unpack(T.COLORS.text))
    else
        cells.enchant.top:SetText(needsDetails and L("No enchant") or "-")
        cells.enchant.top:SetColor(T.Unpack(needsDetails and T.COLORS.warn or T.COLORS.muted))
    end
    cells.enchant.bottom:SetText(EnchantDetailText(item))

    cells.stats.top:SetText(GearStatText(item))
    cells.stats.bottom:SetText(GearMetaText(item))
end

local function RenderGear(canvas)
    local gear, sets, weights = ADDON.Collector.CollectGear(true)

    GearSummary(canvas, gear, sets, weights)
    TabAnalysis(canvas, "gear", "gear")
    Pages.TabCompare(canvas, "gear")

    canvas:Section("gear", L("Equipped items"), L("Hover an item for its full tooltip, click to open it, Shift+click to link it in chat"))
    if #gear == 0 then canvas:Text("noGear", L("Nothing equipped."), T.FONTS.body, T.COLORS.muted) end
    if #gear > 0 then GearHeader(canvas) end
    for i, item in ipairs(gear) do GearRow(canvas, i, item) end

    canvas:Section("sets", L("Sets"), L("%d equipped", #sets) .. "  -  " .. L(SET_LINK_HINT))
    if #sets == 0 then
        canvas:Text("noSets", L("No set items equipped."), T.FONTS.body, T.COLORS.muted)
        canvas:Space(12)
    end
    local W = canvas.width
    for i, set in ipairs(sets) do
        local row = canvas:Get("set" .. i, function(p)
            local c = T.Panel(p)
            c.aibaName = T.Label(c, T.FONTS.h3)
            c.aibaName:SetAnchor(LEFT, c, LEFT, 16, 0)
            c.aibaBar = T.ProgressBar(c, 220, 16)
            c.aibaBar:SetAnchor(RIGHT, c, RIGHT, -130, 0)
            c.aibaPill = T.Pill(c)
            c.aibaPill:SetAnchor(RIGHT, c, RIGHT, -14, 0)
            T.SetMouseHandler(c, "OnMouseEnter", function(self)
                self:SetCenterColor(T.Unpack(T.COLORS.cardHover))
                if self.aibaLink then ADDON.Items.ShowTooltip(self, self.aibaLink) end
            end)
            T.SetMouseHandler(c, "OnMouseExit", function(self)
                self:SetCenterColor(T.Unpack(T.COLORS.card))
                ADDON.Items.HideTooltip()
            end)
            T.SetMouseHandler(c, "OnMouseUp", function(self, mouseButton, upInside)
                if upInside and mouseButton == MOUSE_BUTTON_INDEX_LEFT and self.aibaLink then
                    T.Click()
                    ADDON.Items.Open(self.aibaLink)
                end
            end)
            return c
        end)
        row:SetDimensions(W, 44)
        canvas:Place(row, 0, canvas.y)
        row.aibaLink = ADDON.Items.SetLink(set.name)
        local equipped, max = set.equipped or 0, set.max or 5
        local complete = equipped >= max
        row.aibaName:SetText(set.name)
        T.SetProgress(row.aibaBar, equipped / math.max(1, max), complete and T.COLORS.ok or T.COLORS.warn,
            string.format("%d / %d", equipped, max))
        T.SetPill(row.aibaPill, complete and L("Complete") or L("Partial"), complete and T.COLORS.ok or T.COLORS.warn)
        canvas.y = canvas.y + 48

        local lines = {}
        for _, bonus in ipairs(set.bonuses or {}) do
            local active = type(bonus.required) == "number" and equipped >= bonus.required
            local text = string.format("(%s) %s", tostring(bonus.required or "?"), tostring(bonus.text))
            lines[#lines + 1] = active and T.Hex("ok", text) or T.Hex("muted", text)
        end
        if #lines > 0 then
            canvas:Text("setBonus" .. i, table.concat(lines, "\n"), T.FONTS.small, T.COLORS.text, 16, W - 32)
        end
        canvas:Space(10)
    end
end

-- ---------------------------------------------------------------------------
-- Page: Skills
-- ---------------------------------------------------------------------------
local function RenderBar(canvas, key, title, bar)
    canvas:Text(key .. "T", title, T.FONTS.h3, T.COLORS.muted)
    canvas:Space(8)
    local slotW = 108
    for i = 1, 6 do
        local entry
        for _, ability in ipairs(bar) do
            if ability.slot == i + 2 then entry = ability end
        end
        local slot = canvas:Get(key .. i, function(p)
            local c = T.Container(p)
            c:SetDimensions(slotW, 100)
            c.aibaFrame = T.Panel(c, T.COLORS.dark, T.COLORS.border)
            c.aibaFrame:SetDimensions(62, 62)
            c.aibaFrame:SetAnchor(TOP, c, TOP, 0, 0)
            c.aibaIcon = T.Texture(c.aibaFrame, nil, 56)
            c.aibaIcon:SetAnchor(CENTER, c.aibaFrame, CENTER, 0, 0)
            c.aibaName = T.Label(c, T.FONTS.tiny)
            c.aibaName:SetHorizontalAlignment(TEXT_ALIGN_CENTER)
            c.aibaName:SetWidth(slotW - 6)
            c.aibaName:SetMaxLineCount(2)
            c.aibaName:SetAnchor(TOP, c.aibaFrame, BOTTOM, 0, 4)
            T.SetMouseHandler(c, "OnMouseEnter", function(self)
                if self.aibaAbilityId then
                    InitializeTooltip(AbilityTooltip, self, BOTTOM, 0, -6)
                    AbilityTooltip:SetAbilityId(self.aibaAbilityId)
                end
            end)
            T.SetMouseHandler(c, "OnMouseExit", function() ClearTooltip(AbilityTooltip) end)
            return c
        end)
        canvas:Place(slot, (i - 1) * (slotW + 6) + (i == 6 and 16 or 0), canvas.y)
        local isUltimate = i == 6
        slot.aibaFrame:SetEdgeColor(T.Unpack(isUltimate and T.COLORS.gold or T.COLORS.border))
        slot.aibaAbilityId = entry and entry.id or nil
        slot.aibaIcon:SetHidden(entry == nil)
        if entry then slot.aibaIcon:SetTexture(entry.icon or T.ICONS.empty) end
        slot.aibaName:SetText(entry and entry.name or L("Empty"))
        slot.aibaName:SetColor(T.Unpack(entry and (isUltimate and T.COLORS.gold or T.COLORS.text) or T.COLORS.muted))
    end
    canvas.y = canvas.y + 106
end

local function RenderSkills(canvas)
    local C = ADDON.Collector
    local bars = C.CollectSkillBars(true)
    TabAnalysis(canvas, "skills", "skills")
    Pages.TabCompare(canvas, "skills")
    canvas:Section("bars", L("Action bars"), L("Hover a skill for details"))
    RenderBar(canvas, "front", L("FRONT BAR"), bars.front)
    RenderBar(canvas, "back", L("BACK BAR"), bars.back)

    canvas:Section("lines", L("Skill lines & passives"), L("Only lines with purchased skills"))
    local lines = C.CollectSkillLines()
    local lastType
    for i, line in ipairs(lines) do
        if line.skillType ~= lastType then
            lastType = line.skillType
            canvas:Space(4)
            canvas:Text("type" .. i, zo_strupper(tostring(line.skillType)), T.FONTS.small, T.COLORS.gold)
            canvas:Space(6)
        end
        local card = canvas:Get("line" .. i, function(p)
            local c = T.Panel(p)
            c.aibaName = T.Label(c, T.FONTS.h3)
            c.aibaName:SetAnchor(TOPLEFT, c, TOPLEFT, 16, 10)
            c.aibaRank = T.Pill(c)
            c.aibaRank:SetAnchor(TOPRIGHT, c, TOPRIGHT, -12, 10)
            c.aibaPassives = T.Label(c, T.FONTS.small, T.COLORS.muted)
            c.aibaPassives:SetAnchor(TOPLEFT, c.aibaName, BOTTOMLEFT, 0, 4)
            return c
        end)
        local names = {}
        for _, passive in ipairs(line.passives) do
            names[#names + 1] = passive.name .. (passive.rank and passive.rank > 1 and (" " .. passive.rank) or "")
        end
        card.aibaName:SetText(line.name)
        T.SetPill(card.aibaRank, L("Rank %s", tostring(line.rank)), T.COLORS.gold)
        card.aibaPassives:SetWidth(canvas.width - 32)
        card.aibaPassives:SetText(#names > 0 and table.concat(names, "  -  ") or L("No passives purchased"))
        local height = 10 + card.aibaName:GetTextHeight() + 4 + card.aibaPassives:GetTextHeight() + 12
        card:SetDimensions(canvas.width, height)
        canvas:Place(card, 0, canvas.y)
        canvas.y = canvas.y + height + 8
    end
end

-- ---------------------------------------------------------------------------
-- Page: Champion
-- ---------------------------------------------------------------------------
local DISCIPLINES = {
    { id = "Craft",   color = { 0.55, 0.80, 0.35, 1 } },
    { id = "Warfare", color = { 0.40, 0.62, 1.00, 1 } },
    { id = "Fitness", color = { 1.00, 0.45, 0.38, 1 } },
}

local function RenderChampion(canvas)
    local champion = ADDON.Collector.CollectChampion()
    InfoCard(canvas, "cpHero", {
        icon = T.ICONS.champion, title = L("%s Champion Points", Number(champion.total)),
        body = L("%d / 12 slottable stars equipped. Hover a star for its points.", #champion.slotted),
    })
    TabAnalysis(canvas, "champion", "champion")
    Pages.TabCompare(canvas, "champion")
    canvas:Section("slotted", L("Slotted stars"))
    local colW = (canvas.width - 24) / 3
    local maxHeight = 0
    for d, discipline in ipairs(DISCIPLINES) do
        local rows = {}
        for _, star in ipairs(champion.slotted) do
            if star.discipline == discipline.id then
                rows[#rows + 1] = { star.name or "?", star.points and tostring(star.points) or "", L("Points invested: %s", tostring(star.points or "?")) }
            end
        end
        for _ = #rows + 1, 4 do rows[#rows + 1] = { T.Hex("muted", L("Empty slot")), "" } end
        local height = StatCard(canvas, "disc" .. d, L(discipline.id), rows, (d - 1) * (colW + 12), colW, discipline.color)
        maxHeight = math.max(maxHeight, height)
    end
    canvas.y = canvas.y + maxHeight + 12
end

local COMPARE_STATS = {
    { "maxHealth", "Max health" }, { "maxMagicka", "Max magicka" }, { "maxStamina", "Max stamina" },
    { "weaponDamage", "Weapon damage" }, { "spellDamage", "Spell damage" },
    { "weaponCritical", "Weapon crit" }, { "spellCritical", "Spell crit" },
    { "physPenetration", "Phys. penetration" }, { "spellPenetration", "Spell penetration" },
    { "healthRecovery", "Health recovery" }, { "magickaRecovery", "Magicka recovery" }, { "staminaRecovery", "Stamina recovery" },
    { "physResistance", "Physical resist" }, { "spellResistance", "Spell resist" }, { "critResistance", "Crit resistance" },
}
local STAT_LABEL = {}
for _, def in ipairs(COMPARE_STATS) do STAT_LABEL[def[1]] = def[2] end

local function SignedNumber(value)
    return (value > 0 and "+" or value < 0 and "-" or "") .. Number(math.abs(value))
end

-- "~3% more damage  |  +250 Weapon damage, +1,200 Max stamina" from a suggestion's estimate.
local function GainText(suggestion)
    local parts = {}
    for _, gain in ipairs(type(suggestion.gains) == "table" and suggestion.gains or {}) do
        local label = type(gain) == "table" and STAT_LABEL[gain.stat]
        if label and type(gain.change) == "number" and gain.change ~= 0 then
            parts[#parts + 1] = T.Hex(gain.change > 0 and "ok" or "bad", SignedNumber(gain.change)) .. " " .. L(label)
        end
    end
    local impact = type(suggestion.impact) == "string" and suggestion.impact ~= "" and T.Hex("gold", suggestion.impact) or nil
    if not impact and #parts == 0 then return nil end
    local text = impact or ""
    if #parts > 0 then text = text .. (impact and "\n" or "") .. table.concat(parts, ",  ") end
    return text
end

-- ---------------------------------------------------------------------------
-- Page: AI Advice
-- ---------------------------------------------------------------------------
local function SuggestionCard(canvas, key, suggestion, index, requestId, response)
    local W = canvas.width
    local card = canvas:Get(key, function(p)
        local c = T.Panel(p)
        c.aibaStripe = T.Rect(c, T.COLORS.gold)
        c.aibaStripe:SetWidth(4)
        c.aibaStripe:SetAnchor(TOPLEFT, c, TOPLEFT, 0, 0)
        c.aibaStripe:SetAnchor(BOTTOMLEFT, c, BOTTOMLEFT, 0, 0)
        c.aibaIcon = T.Texture(c, nil, 36)
        c.aibaIcon:SetAnchor(TOPLEFT, c, TOPLEFT, 18, 16)
        c.aibaTitle = T.Label(c, T.FONTS.h2)
        c.aibaTitle:SetAnchor(TOPLEFT, c, TOPLEFT, 68, 14)
        c.aibaMeta = T.Label(c, T.FONTS.tiny, T.COLORS.muted)
        c.aibaPill = T.Pill(c)
        c.aibaPill:SetAnchor(TOPRIGHT, c, TOPRIGHT, -16, 14)
        c.aibaCheck = T.Texture(c, T.ICONS.unchecked, 26)
        c.aibaCheck:SetAnchor(TOPRIGHT, c.aibaPill, BOTTOMRIGHT, 0, 10)
        c.aibaCheckLabel = T.Label(c, T.FONTS.tiny, T.COLORS.muted)
        c.aibaCheckLabel:SetText(L("APPLIED"))
        c.aibaCheckLabel:SetAnchor(RIGHT, c.aibaCheck, LEFT, -4, 0)
        T.SetMouseHandler(c.aibaCheck, "OnMouseUp", function(self, mouseButton, upInside)
            if upInside and mouseButton == MOUSE_BUTTON_INDEX_LEFT then
                T.Click()
                ADDON.SetSuggestionDone(self.aibaRequestId, self.aibaIndex, not ADDON.IsSuggestionDone(self.aibaRequestId, self.aibaIndex))
                UI().Refresh()
            end
        end)
        T.Tooltip(c.aibaCheck, L("Mark this suggestion as applied"))
        c.aibaCurrentTag = T.Label(c, T.FONTS.tiny, T.COLORS.muted)
        c.aibaCurrentTag:SetText(L("CURRENT"))
        c.aibaCurrent = T.Label(c, T.FONTS.body, T.COLORS.muted)
        c.aibaRecTag = T.Label(c, T.FONTS.tiny, T.COLORS.ok)
        c.aibaRecTag:SetText(L("CHANGE TO"))
        c.aibaRec = T.Label(c, T.FONTS.h3, T.COLORS.text)
        c.aibaSetsTag = T.Label(c, T.FONTS.tiny, T.COLORS.gold)
        c.aibaSetsTag:SetText(L("SETS"))
        c.aibaSets = SetChipRow(c)
        c.aibaGainTag = T.Label(c, T.FONTS.tiny, T.COLORS.gold)
        c.aibaGainTag:SetText(L("EXPECTED GAIN"))
        c.aibaGain = T.Label(c, T.FONTS.small, T.COLORS.text)
        c.aibaReason = T.Label(c, T.FONTS.small, T.COLORS.muted)
        c.aibaWhy = T.Button(c, "", 110, 26, "secondary")
        c.aibaAlt = T.Button(c, "", 140, 26, "secondary")
        c.aibaAnswers = T.Label(c, T.FONTS.small, T.COLORS.text)
        return c
    end)

    local category = T.CATEGORIES[suggestion.category] or T.CATEGORIES.other
    local priority = T.PRIORITY[suggestion.priority] or T.PRIORITY.medium
    local priorityColor = T.COLORS[priority.color]
    local done = ADDON.IsSuggestionDone(requestId, index)

    card.aibaStripe:SetColor(T.Unpack(priorityColor))
    card.aibaIcon:SetTexture(category.icon)
    card.aibaIcon:SetColor(T.Unpack(T.COLORS.gold))
    T.SetPill(card.aibaPill, L(priority.label), priorityColor)
    card.aibaCheck:SetTexture(done and T.ICONS.checked or T.ICONS.unchecked)
    card.aibaCheck.aibaRequestId = requestId
    card.aibaCheck.aibaIndex = index

    local textX, valueX = 68, 160
    local textW = W - textX - 140
    card.aibaTitle:SetWidth(textW)
    card.aibaTitle:SetText(suggestion.title or "")
    local y = 14 + card.aibaTitle:GetTextHeight() + 2
    card.aibaMeta:ClearAnchors()
    card.aibaMeta:SetAnchor(TOPLEFT, card, TOPLEFT, textX, y)
    card.aibaMeta:SetText(zo_strupper(L(category.label)) .. "  -  " .. L("SUGGESTION %d", index))
    y = y + 24

    local function Row(tag, value, valueText, show)
        tag:SetHidden(not show)
        value:SetHidden(not show)
        if not show then return end
        tag:ClearAnchors()
        tag:SetAnchor(TOPLEFT, card, TOPLEFT, textX, y + 3)
        value:ClearAnchors()
        value:SetAnchor(TOPLEFT, card, TOPLEFT, valueX, y)
        value:SetWidth(W - valueX - 24)
        value:SetText(valueText)
        y = y + math.max(20, value:GetTextHeight()) + 8
    end
    Row(card.aibaCurrentTag, card.aibaCurrent, suggestion.current or "", suggestion.current ~= nil and suggestion.current ~= "")
    Row(card.aibaRecTag, card.aibaRec, suggestion.recommended or "", true)

    -- Sets named in the suggestion, so they can be previewed like a linked item.
    local setEntries, seen = {}, {}
    for _, text in ipairs({ suggestion.recommended, suggestion.current }) do
        for _, found in ipairs(ADDON.Items.FindSets(text, 4)) do
            if not seen[found.name] and #setEntries < 6 then
                seen[found.name] = true
                setEntries[#setEntries + 1] = { name = found.name }
            end
        end
    end
    card.aibaSetsTag:SetHidden(#setEntries == 0)
    local chipsHeight = FillSetChips(card.aibaSets, setEntries, W - valueX - 24)
    if chipsHeight > 0 then
        card.aibaSetsTag:ClearAnchors()
        card.aibaSetsTag:SetAnchor(TOPLEFT, card, TOPLEFT, textX, y + 5)
        card.aibaSets:ClearAnchors()
        card.aibaSets:SetAnchor(TOPLEFT, card, TOPLEFT, valueX, y)
        y = y + chipsHeight + 8
    end
    local gain = GainText(suggestion)
    Row(card.aibaGainTag, card.aibaGain, gain and (gain .. "  " .. T.Hex("muted", L("(estimate)"))) or "", gain ~= nil)

    card.aibaReason:ClearAnchors()
    card.aibaReason:SetAnchor(TOPLEFT, card, TOPLEFT, textX, y + 2)
    card.aibaReason:SetWidth(W - textX - 24)
    card.aibaReason:SetText(suggestion.reason or "")
    y = y + 2 + card.aibaReason:GetTextHeight() + 10

    local function FollowUpButton(button, kind, label, tooltip)
        T.ConfigureButton(button, label, "secondary", function() ADDON.SubmitFollowUp(kind, index) end, true, tooltip)
    end
    FollowUpButton(card.aibaWhy, "why", L("Why?"), L("Ask the AI to explain this suggestion"))
    FollowUpButton(card.aibaAlt, "alternative", L("Alternative?"), L("Ask the AI for other options"))
    card.aibaWhy:ClearAnchors()
    card.aibaWhy:SetAnchor(TOPLEFT, card, TOPLEFT, textX, y)
    card.aibaAlt:ClearAnchors()
    card.aibaAlt:SetAnchor(TOPLEFT, card, TOPLEFT, textX + 118, y)
    y = y + 26 + 8

    local answers = {}
    for _, answer in ipairs(ADDON.GetFollowUps(response, index)) do
        local title = answer.kind == "alternative" and L("Alternative") or L("Why")
        answers[#answers + 1] = T.Hex("gold", title .. ": ") .. tostring(answer.text or "")
    end
    card.aibaAnswers:SetHidden(#answers == 0)
    if #answers > 0 then
        card.aibaAnswers:ClearAnchors()
        card.aibaAnswers:SetAnchor(TOPLEFT, card, TOPLEFT, textX, y)
        card.aibaAnswers:SetWidth(W - textX - 24)
        card.aibaAnswers:SetText(table.concat(answers, "\n\n"))
        y = y + card.aibaAnswers:GetTextHeight() + 8
    end
    y = y + 8

    local height = math.max(y, 96)
    card:SetDimensions(W, height)
    card:SetAlpha(done and 0.5 or 1)
    canvas:Place(card, 0, canvas.y)
    canvas.y = canvas.y + height + 10
end

local function RenderAdviceResults(canvas, response)
    local suggestions = response.suggestions or {}
    local requestId = response.baseRequestId or response.requestId
    local doneCount = 0
    for i = 1, #suggestions do
        if ADDON.IsSuggestionDone(requestId, i) then doneCount = doneCount + 1 end
    end

    local request = ADDON.GetPendingRequest()
    local prefs = request and request.preferences or {}
    local goal = ADDON.FindById(ADDON.GOALS, prefs.goal)
    InfoCard(canvas, "summary", {
        icon = T.ICONS[goal.icon], title = response.archetype and tostring(response.archetype) or L("Build analysis"),
        body = tostring(response.summary or ""),
        center = T.COLORS.cardActive, edge = T.COLORS.gold,
    })
    local progress = canvas:Get("progress", function(p) return T.ProgressBar(p, canvas.width, 20) end)
    canvas:Place(progress, 0, canvas.y - 4)
    T.SetProgress(progress, #suggestions > 0 and doneCount / #suggestions or 0, T.COLORS.ok,
        L("%d of %d suggestions applied", doneCount, #suggestions))
    canvas.y = canvas.y + 26

    if type(response.followUpError) == "string" and response.followUpError ~= "" then
        InfoCard(canvas, "followUpError", {
            icon = T.ICONS.empty, iconColor = T.COLORS.bad, title = L("Follow-up failed"),
            titleColor = T.COLORS.bad, body = response.followUpError, edge = T.COLORS.bad,
        })
    end

    if type(response.warnings) == "table" and #response.warnings > 0 then
        local lines = {}
        for _, warning in ipairs(response.warnings) do lines[#lines + 1] = "-  " .. tostring(warning) end
        InfoCard(canvas, "warnings", {
            icon = T.ICONS.empty, iconColor = T.COLORS.warn, title = L("Things to double-check"),
            titleColor = T.COLORS.warn, body = table.concat(lines, "\n"), edge = T.COLORS.warn,
        })
    end

    -- Category filter chips with counts (only categories present in the results).
    local counts = {}
    for _, s in ipairs(suggestions) do
        local cat = T.CATEGORIES[s.category] and s.category or "other"
        counts[cat] = (counts[cat] or 0) + 1
    end
    if Pages.filter ~= "all" and not counts[Pages.filter] then Pages.filter = "all" end
    local chips = { { id = "all", label = L("All") .. "  " .. #suggestions } }
    for _, cat in ipairs(T.CATEGORY_ORDER) do
        if counts[cat] then chips[#chips + 1] = { id = cat, label = L(T.CATEGORIES[cat].label) .. "  " .. counts[cat] } end
    end
    chips[#chips + 1] = { id = "__hideDone", label = Pages.hideDone and L("Show applied") or L("Hide applied") }

    canvas:Section("filters", L("Recommendations"), L("Filter by category"))
    ChipRow(canvas, "chip", chips,
        function(item) return item.id == Pages.filter end,
        function(item)
            if item.id == "__hideDone" then
                Pages.hideDone = not Pages.hideDone
            else
                Pages.filter = item.id
            end
            UI().Refresh()
        end)

    local shown = 0
    for index, suggestion in ipairs(suggestions) do
        local cat = T.CATEGORIES[suggestion.category] and suggestion.category or "other"
        local visible = (Pages.filter == "all" or Pages.filter == cat)
            and not (Pages.hideDone and ADDON.IsSuggestionDone(requestId, index))
        if visible then
            shown = shown + 1
            SuggestionCard(canvas, "sug" .. index, suggestion, index, requestId, response)
        end
    end
    if shown == 0 then
        canvas:Text("noneShown", L("Nothing to show with the current filter."), T.FONTS.body, T.COLORS.muted)
    end
    canvas:Space(8)
    canvas:Text("model", T.Hex("muted", L("Generated by %s / %s. AI advice can be wrong - verify before spending gold or transmutes.",
        tostring(response.provider or "AI"), tostring(response.model or "?"))),
        T.FONTS.tiny, T.COLORS.muted)
    local usageText = ADDON.FormatUsage(response.usage)
    if usageText then
        canvas:Text("usage", T.Hex("muted", usageText), T.FONTS.tiny, T.COLORS.muted)
    end
    canvas:Space(10)
    local support = canvas:Get("support", function(p) return T.Button(p, "", 190, 30, "ghost") end)
    T.ConfigureButton(support, L("Support the addon"), "ghost", function() UI().ShowPage("support") end, true,
        L("Thank the authors or send us an idea."))
    canvas:Place(support, 0, canvas.y)
    canvas.y = canvas.y + 40

    ADDON.MarkResponseSeen(response)
end

-- Suggestion categories shown on each build tab, by analysis focus.
local TAB_CATEGORIES = {
    stats = { attributes = true, mundus = true, food = true },
    gear = { gear = true, sets = true, traits = true, enchants = true },
    skills = { skills = true, passives = true, subclass = true, rotation = true },
    champion = { champion = true },
}

TabAnalysis = function(canvas, focusId, pageId)
    local focus = ADDON.FindById(ADDON.FOCUS, focusId)
    local state = ADDON.GetRequestState()
    local request = ADDON.GetPendingRequest()
    local requestFocus = request and request.preferences and request.preferences.focus or "all"
    local covers = requestFocus == "all" or requestFocus == focusId
    local prefs = ADDON.sv.preferences
    local goal = ADDON.FindById(ADDON.GOALS, prefs.goal)
    local content = ADDON.FindById(ADDON.CONTENT, prefs.content)
    local change = ADDON.FindById(ADDON.CHANGE_LEVELS, prefs.changeLevel)
    local function Analyze()
        UI().Confirm(L("Analyze only %s?", L(focus.label)),
            L("The AI reviews only this part of your build: %s build for %s, change level %s (set these on the Advisor tab).",
                L(goal.label), L(content.label), L(change.label)) .. "\n\n"
                .. L("Your UI will reload for a few seconds so the companion app can read your build. Results appear on this tab."),
            L("Send build"), function() ADDON.SubmitAnalysis(focusId, pageId) end)
    end

    if (state == "waiting" or state == "analyzing") and covers then
        InfoCard(canvas, "tabAi", {
            icon = T.ICONS.advice, iconColor = T.COLORS.warn,
            title = state == "analyzing" and L("The AI is analyzing your build...") or L("Waiting for the companion..."),
            body = L("This usually takes 10-60 seconds. The companion app shows when it's done - then press Check for results (reloads the UI)."),
            button = { label = L("Check for results"), onClick = ADDON.ReloadForResults },
        })
        return
    end

    local response = state == "done" and covers and ADDON.GetMatchingResponse() or nil
    if not response then
        InfoCard(canvas, "tabAi", {
            icon = T.ICONS.advice, title = L("AI review of %s", L(focus.label)),
            body = L("Ask the AI about this tab only. Each suggested change shows what you gain, with real stat numbers when it can estimate them."),
            button = { label = L("Analyze only this"), onClick = Analyze,
                tooltip = L("Sends only this part of your build to the AI.") },
        })
        return
    end

    local requestId = response.baseRequestId or response.requestId
    canvas:Section("tabAiSec", L("AI suggestions for this tab"),
        requestFocus == "all" and L("From your whole-build analysis") or L("From the analysis of %s", L(focus.label)))
    local shown = 0
    for index, suggestion in ipairs(response.suggestions or {}) do
        if TAB_CATEGORIES[focusId][suggestion.category] then
            shown = shown + 1
            SuggestionCard(canvas, "tabSug" .. index, suggestion, index, requestId, response)
        end
    end
    if shown == 0 then
        canvas:Text("tabAiNone", L("The AI suggests no change here."), T.FONTS.body, T.COLORS.muted)
        canvas:Space(10)
    end
    local again = canvas:Get("tabAiAgain", function(p) return T.Button(p, "", 200, 32, "secondary") end)
    T.ConfigureButton(again, L("Analyze only this again"), "secondary", Analyze, true, L("Sends only this part of your build to the AI."))
    canvas:Place(again, 0, canvas.y)
    local all = canvas:Get("tabAiAll", function(p) return T.Button(p, "", 200, 32, "ghost") end)
    T.ConfigureButton(all, L("All suggestions"), "ghost", function() UI().ShowPage("advice") end, true)
    canvas:Place(all, 210, canvas.y)
    canvas.y = canvas.y + 44
    ADDON.MarkResponseSeen(response)
end

local function RenderAdvice(canvas)
    local state = ADDON.GetRequestState()
    if state == "none" then
        EmptyState(canvas, "empty", T.ICONS.advice, L("No analysis yet"),
            L("Pick your goal and how much you accept to change in the Advisor tab, then press Analyze my build."),
            { label = L("Go to Advisor"), onClick = function() UI().ShowPage("advisor") end })
    elseif state == "waiting" or state == "analyzing" then
        local health = ADDON.GetCompanionHealth()
        if state == "waiting" and health ~= "ok" then
            local title, body = CompanionHelp(health)
            EmptyState(canvas, "wait", T.ICONS.advice, title, body, RetryButton())
        else
            EmptyState(canvas, "wait", T.ICONS.advice, state == "analyzing" and L("The AI is analyzing your build...") or L("Waiting for the companion..."),
                L("This usually takes 10-60 seconds. The companion app shows when it's done - then press Check for results (reloads the UI)."),
                { label = L("Check for results"), onClick = ADDON.ReloadForResults })
        end
    elseif state == "error" then
        local response = ADDON.GetMatchingResponse()
        InfoCard(canvas, "error", {
            icon = T.ICONS.advice, iconColor = T.COLORS.bad, title = L("The analysis failed"), titleColor = T.COLORS.bad,
            body = tostring(response and response.error or L("Unknown error")), edge = T.COLORS.bad,
            button = { label = L("Back to Advisor"), onClick = function() UI().ShowPage("advisor") end },
            button2 = { label = L("Check again"), style = "secondary", onClick = ADDON.ReloadForResults },
        })
    else
        RenderAdviceResults(canvas, ADDON.GetMatchingResponse())
    end
end

-- ---------------------------------------------------------------------------
-- Page: Compare (current build vs. what the AI recommends)
-- ---------------------------------------------------------------------------
-- Names of the equipped sets, bar skills, champion stars and gear of an export-shaped build.
local function BuildNames(build)
    local function names(list, format)
        local out = {}
        for _, item in ipairs(type(list) == "table" and list or {}) do
            if type(item) == "table" and type(item.name) == "string" and item.name ~= "" then
                out[#out + 1] = format and format(item) or item.name
            end
        end
        return out
    end
    local bars = type(build.skillBars) == "table" and build.skillBars or {}
    local champion = type(build.champion) == "table" and build.champion or {}
    return {
        { id = "sets", label = "Sets", names = names(build.sets) },
        { id = "front", label = "Front bar", names = names(bars.front) },
        { id = "back", label = "Back bar", names = names(bars.back) },
        { id = "champion", label = "Champion", names = names(champion.slotted) },
        { id = "gear", label = "Gear", names = names(build.gear, function(g) return tostring(g.slot or "?") .. ": " .. g.name end) },
    }
end

-- What the player changed after the build was exported: { { label, added = {}, removed = {} }, ... }
function Pages.DiffSinceExport(request)
    local C = ADDON.Collector
    local gear, sets = C.CollectGear()
    local live = BuildNames({ sets = sets, gear = gear, skillBars = C.CollectSkillBars(), champion = C.CollectChampion() })
    local before = BuildNames(request)
    local result = {}
    for i, group in ipairs(before) do
        local now, was = {}, {}
        for _, name in ipairs(live[i].names) do now[name] = true end
        for _, name in ipairs(group.names) do was[name] = true end
        local entry = { label = group.label, added = {}, removed = {} }
        for _, name in ipairs(live[i].names) do if not was[name] then entry.added[#entry.added + 1] = name end end
        for _, name in ipairs(group.names) do if not now[name] then entry.removed[#entry.removed + 1] = name end end
        if #entry.added > 0 or #entry.removed > 0 then result[#result + 1] = entry end
    end
    return result
end

-- True when a freshly equipped/slotted name is mentioned in the recommendation text.
local function RecommendationDetected(recommended, diff)
    local text = zo_strlower(tostring(recommended or ""))
    for _, entry in ipairs(diff) do
        for _, name in ipairs(entry.added) do
            local plain = zo_strlower((name:gsub("^[^:]+: ", "")))
            if #plain >= 4 and text:find(plain, 1, true) then return true end
        end
    end
    return false
end

-- Table of stats: before (at analysis time), now (live), after (AI estimate) and the change.
-- rows = { { label, before, now, after, note? }, ... }
local function CompareTable(canvas, key, rows)
    local rowH, headH = 26, 30
    local W = canvas.width
    local rw = W - 32
    local columns = {
        { id = "name", right = rw - 452, width = rw - 452, align = TEXT_ALIGN_LEFT },
        { id = "before", right = rw - 348, width = 100 },
        { id = "now", right = rw - 242, width = 100 },
        { id = "after", right = rw - 136, width = 100 },
        { id = "change", right = rw, width = 130 },
    }    local function Cells(parent, font, color)
        local cells = {}
        for _, col in ipairs(columns) do
            local label = T.Label(parent, font, color)
            label:SetWidth(col.width)
            label:SetHorizontalAlignment(col.align or TEXT_ALIGN_RIGHT)
            cells[col.id] = label
        end
        return cells
    end
    local function Place(cells, parent, y)
        for _, col in ipairs(columns) do
            local label = cells[col.id]
            label:ClearAnchors()
            label:SetAnchor(TOPLEFT, parent, TOPLEFT, col.right - col.width, y)
        end
    end

    local card = canvas:Get(key, function(p)
        local c = T.Panel(p)
        c.aibaHeadRow = T.Container(c)
        c.aibaHead = Cells(c.aibaHeadRow, T.FONTS.tiny, T.COLORS.muted)
        c.aibaHead.name:SetText(L("STAT"))
        c.aibaHead.before:SetText(L("BEFORE"))
        c.aibaHead.now:SetText(L("NOW"))
        c.aibaHead.after:SetText(L("AFTER (EST.)"))
        c.aibaHead.change:SetText(L("CHANGE"))
        c.aibaRows = {}
        return c
    end)
    card.aibaHeadRow:ClearAnchors()
    card.aibaHeadRow:SetDimensions(rw, headH)
    card.aibaHeadRow:SetAnchor(TOPLEFT, card, TOPLEFT, 16, 8)
    Place(card.aibaHead, card.aibaHeadRow, 6)

    for i, row in ipairs(rows) do
        local r = card.aibaRows[i]
        if not r then
            r = T.Container(card)
            r.aibaCells = Cells(r, T.FONTS.small, T.COLORS.text)
            r.aibaCells.name:SetColor(T.Unpack(T.COLORS.muted))
            card.aibaRows[i] = r
        end
        r:SetHidden(false)
        r:ClearAnchors()
        r:SetDimensions(rw, rowH)
        r:SetAnchor(TOPLEFT, card, TOPLEFT, 16, 8 + headH + (i - 1) * rowH)
        Place(r.aibaCells, r, 3)
        local delta = row.after - row.before
        local percent = row.before ~= 0 and (delta / row.before * 100) or nil
        local color = delta > 0 and T.COLORS.ok or delta < 0 and T.COLORS.bad or T.COLORS.muted
        r.aibaCells.name:SetText(row.label)
        r.aibaCells.before:SetText(Number(row.before))
        r.aibaCells.now:SetText(Number(row.now))
        r.aibaCells.now:SetColor(T.Unpack(type(row.now) == "number" and delta > 0 and row.now >= row.after and T.COLORS.ok or T.COLORS.text))
        r.aibaCells.after:SetText(Number(row.after))
        r.aibaCells.change:SetText(delta == 0 and "=" or
            SignedNumber(delta) .. (percent and string.format("  (%+.1f%%)", percent) or ""))
        r.aibaCells.change:SetColor(T.Unpack(color))
        T.Tooltip(r, row.note)
    end
    for i = #rows + 1, #card.aibaRows do card.aibaRows[i]:SetHidden(true) end

    local height = 8 + headH + #rows * rowH + 12
    card:SetDimensions(W, height)
    canvas:Place(card, 0, canvas.y)
    canvas.y = canvas.y + height + 10
end

-- One suggestion as "current -> recommended".
local function ChangeCard(canvas, key, suggestion, done, detected)
    local W = canvas.width
    local card = canvas:Get(key, function(p)
        local c = T.Panel(p)
        c.aibaStripe = T.Rect(c, T.COLORS.gold)
        c.aibaStripe:SetWidth(4)
        c.aibaStripe:SetAnchor(TOPLEFT, c, TOPLEFT, 0, 0)
        c.aibaStripe:SetAnchor(BOTTOMLEFT, c, BOTTOMLEFT, 0, 0)
        c.aibaIcon = T.Texture(c, nil, 24)
        c.aibaIcon:SetAnchor(TOPLEFT, c, TOPLEFT, 16, 12)
        c.aibaTitle = T.Label(c, T.FONTS.h3)
        c.aibaTitle:SetAnchor(TOPLEFT, c, TOPLEFT, 48, 12)
        c.aibaStatus = T.Label(c, T.FONTS.tiny, T.COLORS.muted)
        c.aibaStatus:SetAnchor(TOPRIGHT, c, TOPRIGHT, -16, 14)
        c.aibaFromTag = T.Label(c, T.FONTS.tiny, T.COLORS.muted)
        c.aibaFromTag:SetText(L("CURRENT"))
        c.aibaFrom = T.Label(c, T.FONTS.body, T.COLORS.muted)
        c.aibaArrow = T.Label(c, T.FONTS.h2, T.COLORS.gold)
        c.aibaArrow:SetText("->")
        c.aibaToTag = T.Label(c, T.FONTS.tiny, T.COLORS.ok)
        c.aibaToTag:SetText(L("CHANGE TO"))
        c.aibaTo = T.Label(c, T.FONTS.body, T.COLORS.text)
        return c
    end)

    local category = T.CATEGORIES[suggestion.category] or T.CATEGORIES.other
    local priority = T.PRIORITY[suggestion.priority] or T.PRIORITY.medium
    card.aibaStripe:SetColor(T.Unpack(T.COLORS[priority.color]))
    card.aibaIcon:SetTexture(category.icon)
    card.aibaIcon:SetColor(T.Unpack(T.COLORS.gold))
    card.aibaTitle:SetWidth(W - 48 - 120)
    card.aibaTitle:SetText(suggestion.title or "")
    card.aibaStatus:SetText(done and L("APPLIED") or detected and L("DETECTED IN GAME") or L("TO DO"))
    card.aibaStatus:SetColor(T.Unpack((done or detected) and T.COLORS.ok or T.COLORS.muted))

    local textW = (W - 48 - 24 - 36) / 2
    local y = 12 + math.max(24, card.aibaTitle:GetTextHeight()) + 8
    local toX = 48 + textW + 36
    card.aibaFromTag:ClearAnchors()
    card.aibaFromTag:SetAnchor(TOPLEFT, card, TOPLEFT, 48, y)
    card.aibaToTag:ClearAnchors()
    card.aibaToTag:SetAnchor(TOPLEFT, card, TOPLEFT, toX, y)
    y = y + 16
    card.aibaFrom:ClearAnchors()
    card.aibaFrom:SetAnchor(TOPLEFT, card, TOPLEFT, 48, y)
    card.aibaFrom:SetWidth(textW)
    card.aibaFrom:SetText((suggestion.current and suggestion.current ~= "") and suggestion.current or "-")
    card.aibaTo:ClearAnchors()
    card.aibaTo:SetAnchor(TOPLEFT, card, TOPLEFT, toX, y)
    card.aibaTo:SetWidth(textW)
    card.aibaTo:SetText(suggestion.recommended or "")
    card.aibaArrow:ClearAnchors()
    card.aibaArrow:SetAnchor(TOPLEFT, card, TOPLEFT, 48 + textW + 6, y - 2)

    local height = y + math.max(card.aibaFrom:GetTextHeight(), card.aibaTo:GetTextHeight(), 20) + 14
    card:SetDimensions(W, height)
    card:SetAlpha(done and 0.55 or 1)
    canvas:Place(card, 0, canvas.y)
    canvas.y = canvas.y + height + 8
end

-- Where a planned change lands, e.g. "Front bar - Skill 2" or "Champion - Craft 1".
local function ActionSlotLabel(entry)
    if entry.type == "slotChampion" then
        local trees = { L("Craft"), L("Warfare"), L("Fitness") }
        return string.format("%s %d", trees[math.ceil(entry.slot / 4)] or "?", (entry.slot - 1) % 4 + 1)
    end
    if entry.slot == 8 then return L("Ultimate") end
    return L("Skill %d", entry.slot - 2)
end

local function ActionPlanLine(entry)
    local where = L(entry.group or "?") .. " - " .. ActionSlotLabel(entry)
    if entry.status == "change" then
        return T.Hex("ok", string.format("%s: %s  >  %s", where, entry.from ~= "" and entry.from or L("empty"), entry.name))
    elseif entry.status == "same" then
        return T.Hex("muted", string.format("%s: %s (%s)", where, entry.name, L("already set")))
    end
    return T.Hex("warn", string.format("%s: %s (%s)", where, entry.name, L(entry.note or "cannot apply")))
end

-- Two confirmations (what changes, then "are you sure") before anything touches the character.
local function ConfirmApply(actions, isUndo, title)
    local applier = ADDON.Applier
    local blocker = applier.Blocker()
    if blocker then
        UI().Toast(L(blocker), "bad")
        return
    end
    local plan = applier.Plan(actions)
    if #applier.Pending(plan) == 0 then
        UI().Toast(L("Nothing to apply - everything is already in place."), "warn")
        return
    end
    local lines = {}
    for _, entry in ipairs(plan) do lines[#lines + 1] = ActionPlanLine(entry) end

    UI().Confirm(title or (isUndo and L("Undo the last applied changes?") or L("Apply the recommended changes?")),
        table.concat(lines, "\n"), L("Continue"), function()
            UI().Confirm(L("Are you sure?"),
                L("Your action bars and champion bar are changed right now. You can undo the last change from the Compare tab."),
                L("Yes, apply now"), function()
                    local again = applier.Blocker()
                    if again then
                        UI().Toast(L(again), "bad")
                        return
                    end
                    local result = applier.Apply(applier.Plan(actions))
                    if isUndo then
                        ADDON.sv.undo = nil
                    elseif #result.undo > 0 then
                        ADDON.sv.undo = result.undo
                    end
                    local summary = L("%d skills changed, %d champion slots sent, %d failed", result.applied, result.champion, result.failed)
                    ADDON.Print(summary)
                    UI().Toast(summary, result.failed > 0 and "warn" or "ok")
                    UI().Refresh()
                end)
        end)
end

local function RenderApply(canvas, response)
    local W = canvas.width
    local applier = ADDON.Applier
    local actions = response.actions or {}
    local plan = applier.Plan(actions)
    local pending = #applier.Pending(plan)
    local undo = ADDON.sv.undo

    canvas:Section("cmpApply", L("Apply to your character"), L("Skill bars and champion stars suggested by the AI"))
    if #plan == 0 then
        canvas:Text("noApply", L("The AI proposed no one-click changes. Follow the suggestions below by hand."), T.FONTS.body, T.COLORS.muted)
    else
        local lines = {}
        for _, entry in ipairs(plan) do lines[#lines + 1] = ActionPlanLine(entry) end
        canvas:Text("applyList", table.concat(lines, "\n"), T.FONTS.body, T.COLORS.text)
        canvas:Space(6)
        canvas:Text("applyNote", T.Hex("muted", L("Only skills you own and stars with enough points can be applied. Gear, sets and points spending stay manual.")),
            T.FONTS.tiny, T.COLORS.muted)
    end
    canvas:Space(8)

    local applyButton = canvas:Get("applyBtn", function(p) return T.Button(p, "", 300, 38, "primary") end)
    T.ConfigureButton(applyButton, L("Apply %d changes to my character", pending), "primary",
        function() ConfirmApply(actions, false) end, pending > 0,
        pending == 0 and L("Nothing left to apply.") or L("You will be asked to confirm twice."))
    canvas:Place(applyButton, 0, canvas.y)
    if type(undo) == "table" and #undo > 0 then
        local undoButton = canvas:Get("undoBtn", function(p) return T.Button(p, "", 240, 38, "ghost") end)
        T.ConfigureButton(undoButton, L("Undo last apply"), "ghost", function() ConfirmApply(undo, true) end, true,
            L("Puts the previous skills and stars back."))
        canvas:Place(undoButton, 312, canvas.y)
    end
    canvas.y = canvas.y + 50
end

local function RenderCompare(canvas)
    local response = ADDON.GetRequestState() == "done" and ADDON.GetMatchingResponse() or nil
    if not response then
        EmptyState(canvas, "empty", T.ICONS.compare, L("Nothing to compare yet"),
            L("Run an analysis first. This tab then shows your current build next to the recommended one, with the expected stat changes."),
            { label = L("Go to Advisor"), onClick = function() UI().ShowPage("advisor") end })
        return
    end

    local suggestions = response.suggestions or {}
    local requestId = response.baseRequestId or response.requestId
    local live = ADDON.Collector.CollectStats()

    local rows = {}
    local byStat = {}
    for _, change in ipairs(response.statChanges or {}) do
        if type(change) == "table" and type(change.stat) == "string" then byStat[change.stat] = change end
    end
    for _, def in ipairs(COMPARE_STATS) do
        local change = byStat[def[1]]
        if change and type(change.current) == "number" and type(change.expected) == "number" then
            rows[#rows + 1] = {
                label = L(def[2]), before = change.current, after = change.expected,
                now = live[def[1]], note = change.note,
            }
        end
    end

    canvas:Section("cmpStats", L("Stats: before and after"), L("After values are rough AI estimates, not game numbers"))
    if #rows == 0 then
        canvas:Text("noStats", L("The AI gave no stat estimate for this analysis."), T.FONTS.body, T.COLORS.muted)
    else
        CompareTable(canvas, "statTable", rows)
        canvas:Text("statNote", T.Hex("muted", L("Before = your stats when the build was analyzed, Now = your stats at this moment. Hover a row for the AI's note.")),
            T.FONTS.tiny, T.COLORS.muted)
    end

    local request = ADDON.GetPendingRequest()
    local diff = request and Pages.DiffSinceExport(request) or {}
    canvas:Section("cmpSince", L("Changed since the analysis"), L("Compared with the build that was sent to the AI"))
    if #diff == 0 then
        canvas:Text("noSince", L("No changes yet - your build is the same as when it was analyzed."), T.FONTS.body, T.COLORS.muted)
    else
        local lines = {}
        for _, entry in ipairs(diff) do
            lines[#lines + 1] = T.Hex("gold", L(entry.label))
            for _, name in ipairs(entry.added) do lines[#lines + 1] = T.Hex("ok", "+  " .. name) end
            for _, name in ipairs(entry.removed) do lines[#lines + 1] = T.Hex("bad", "-  " .. name) end
        end
        canvas:Text("sinceList", table.concat(lines, "\n"), T.FONTS.body, T.COLORS.text)
    end

    RenderApply(canvas, response)

    local doneCount = 0
    for i = 1, #suggestions do
        if ADDON.IsSuggestionDone(requestId, i) then doneCount = doneCount + 1 end
    end
    canvas:Section("cmpChanges", L("Changes: current to recommended"), L("%d of %d suggestions applied", doneCount, #suggestions))
    for index, suggestion in ipairs(suggestions) do
        ChangeCard(canvas, "chg" .. index, suggestion, ADDON.IsSuggestionDone(requestId, index),
            RecommendationDetected(suggestion.recommended, diff))
    end
    if #suggestions == 0 then
        canvas:Text("noChanges", L("Nothing to change - the AI found no improvements."), T.FONTS.body, T.COLORS.muted)
    end
end

-- ---------------------------------------------------------------------------
-- Page: Builds (save, equip and share)
-- ---------------------------------------------------------------------------
local function NameList(list, limit)
    local names = {}
    for _, entry in ipairs(list or {}) do
        if #names < limit then names[#names + 1] = entry.name end
    end
    return #names > 0 and table.concat(names, ", ") or L("none")
end

local function BuildMeta(build)
    local parts = { build.class or "?" }
    if build.level then parts[#parts + 1] = L("Level %d", build.level) end
    if build.championPoints then parts[#parts + 1] = L("CP %d", build.championPoints) end
    if build.savedAt then parts[#parts + 1] = ADDON.FormatAge(math.max(0, GetTimeStamp() - build.savedAt)) end
    return table.concat(parts, "  -  ")
end

local CURRENT_ID = "@current"
-- Build Compare entry for a library build picked with "Compare with me" (kept in Pages.vsLibrary, not saved).
local LIBRARY_ID = "@library"

local function SetBuildsMessage(text, colorName)
    Pages.buildsMessage = { text = text, color = colorName }
    UI().Refresh()
    UI().Toast(text, colorName)
end

local function BuildCard(canvas, index, build, codeBox)
    local W = canvas.width
    local card = canvas:Get("bld" .. index, function(p)
        local c = T.Panel(p)
        c.aibaName = T.Label(c, T.FONTS.h3, T.COLORS.gold)
        c.aibaName:SetAnchor(TOPLEFT, c, TOPLEFT, 16, 12)
        c.aibaMeta = T.Label(c, T.FONTS.small, T.COLORS.muted)
        c.aibaMeta:SetAnchor(TOPLEFT, c, TOPLEFT, 16, 36)
        c.aibaSets = SetChipRow(c)
        c.aibaSets:SetAnchor(TOPLEFT, c, TOPLEFT, 16, 60)
        c.aibaBody = T.Label(c, T.FONTS.small, T.COLORS.text)
        c.aibaButtons = {
            T.Button(c, "", 150, 30, "primary"), T.Button(c, "", 130, 30, "secondary"), T.Button(c, "", 80, 30, "secondary"),
            T.Button(c, "", 80, 30, "secondary"), T.Button(c, "", 80, 30, "danger"),
        }
        return c
    end)
    T.SetPanelColors(card, T.COLORS.card, T.COLORS.border)
    card.aibaName:SetText(build.name)
    card.aibaMeta:SetText(BuildMeta(build))
    local setsHeight = FillSetChips(card.aibaSets, BuildSetEntries(build), W - 32)
    local bodyY = 60 + (setsHeight > 0 and setsHeight + 8 or 0)
    card.aibaBody:ClearAnchors()
    card.aibaBody:SetAnchor(TOPLEFT, card, TOPLEFT, 16, bodyY)
    card.aibaBody:SetWidth(W - 32)
    local bodyLines = {}
    if setsHeight == 0 then bodyLines[1] = L("Sets") .. ": " .. L("none") end
    bodyLines[#bodyLines + 1] = L("Front bar") .. ": " .. NameList(build.skillBars.front, 6)
    bodyLines[#bodyLines + 1] = L("Back bar") .. ": " .. NameList(build.skillBars.back, 6)
    bodyLines[#bodyLines + 1] = L("Champion") .. ": " .. NameList(build.champion, 12)
    card.aibaBody:SetText(table.concat(bodyLines, "\n"))
    local height = bodyY + card.aibaBody:GetTextHeight() + 12 + 30 + 14
    card:SetDimensions(W, height)

    local buttons = card.aibaButtons
    T.ConfigureButton(buttons[1], L("Equip skills & stars"), "primary", function()
        ConfirmApply(ADDON.Builds.ToActions(build), false, L("Equip \"%s\"?", build.name))
    end, true, L("Puts this build's skill bars and champion stars on your character. You confirm twice."))
    T.ConfigureButton(buttons[2], L("Compare with..."), "secondary", function()
        Pages.vsA = build.name
        if not Pages.vsB or Pages.vsB == build.name then Pages.vsB = "@current" end
        UI().ShowPage("versus")
    end, true, L("Shows this build next to another one, without the AI."))
    T.ConfigureButton(buttons[3], L("Update"), "secondary", function()
        UI().Confirm(L("Overwrite this build?"), L("\"%s\" is replaced by your character as it is right now.", build.name),
            L("Overwrite"), function()
                ADDON.Builds.Update(index)
                SetBuildsMessage(L("Updated \"%s\".", build.name), "ok")
            end)
    end, true, L("Replaces this saved build with your current character."))
    T.ConfigureButton(buttons[4], L("Export"), "secondary", function()
        local edit = codeBox.aibaEdit
        edit:SetText(ADDON.Builds.Encode(build))
        edit:TakeFocus()
        edit:SelectAll()
        SetBuildsMessage(L("Code ready below. Copy it with Ctrl+C."), "ok")
    end, true, L("Puts a share code in the box below."))
    T.ConfigureButton(buttons[5], L("Delete"), "danger", function()
        UI().Confirm(L("Delete this build?"), L("\"%s\" will be removed from this list.", build.name), L("Delete build"), function()
            ADDON.Builds.Delete(index)
            SetBuildsMessage(L("Deleted \"%s\".", build.name), "warn")
        end)
    end, true)
    local x = 16
    for _, button in ipairs(buttons) do
        button:ClearAnchors()
        button:SetAnchor(TOPLEFT, card, TOPLEFT, x, height - 44)
        x = x + button:GetWidth() + 8
    end
    canvas:Place(card, 0, canvas.y)
    canvas.y = canvas.y + height + 8
end

local function RenderBuilds(canvas)
    local W = canvas.width
    local Builds = ADDON.Builds
    local list = Builds.List()

    local nameBox = canvas:Get("saveName", function(p)
        local box = T.EditBox(p, 360, 34, false, 60)
        box.aibaEdit:SetText(L("My build"))
        return box
    end)
    local codeBox = canvas:Get("codeBox", function(p) return T.EditBox(p, W, 110, true, 20000) end)
    -- Both boxes are kept by the canvas; the code box is placed further down.

    canvas:Section("bldSave", L("Save current build"), L("%d of %d slots used", #list, Builds.MAX_BUILDS))
    canvas:Place(nameBox, 0, canvas.y)
    local saveButton = canvas:Get("saveBtn", function(p) return T.Button(p, "", 170, 34, "primary") end)
    T.ConfigureButton(saveButton, L("Save build"), "primary", function()
        local result, reason = Builds.Save(nameBox.aibaEdit:GetText())
        if result then
            SetBuildsMessage(result == "updated" and L("Build updated.") or L("Build saved."), "ok")
        else
            SetBuildsMessage(L(reason), "bad")
        end
    end, true, L("Stores your gear, skill bars and champion stars under this name."))
    saveButton:SetAnchor(TOPLEFT, nameBox, TOPRIGHT, 12, 0)
    canvas.y = canvas.y + 44

    local message = Pages.buildsMessage
    if message then
        canvas:Text("bldMsg", message.text, T.FONTS.small, T.COLORS[message.color] or T.COLORS.text)
        canvas:Space(4)
    end

    canvas:Section("bldList", L("Saved builds"), L("Equip puts skills and stars back on your character"))
    if #list == 0 then
        canvas:Text("noBuilds", L("No saved builds yet. Name your current build above and press Save."), T.FONTS.body, T.COLORS.muted)
    end
    for index, build in ipairs(list) do BuildCard(canvas, index, build, codeBox) end
    canvas:Space(4)
    canvas:Text("bldNote", T.Hex("muted", L("Equipping only changes skill bars and champion stars you already own. Gear is not equipped for you.")),
        T.FONTS.tiny, T.COLORS.muted)

    canvas:Section("bldShare", L("Import and export"), L("Share builds as text"))
    canvas:Text("shareHelp", L("Export fills this box with a code you can send to a friend. To import, paste one or several codes, a JSON build list, or a build written as text (press Text template), then press Import."),
        T.FONTS.body, T.COLORS.muted)
    if Pages.buildsTemplate then
        Pages.buildsTemplate = nil
        codeBox.aibaEdit:SetText(Builds.TEXT_TEMPLATE)
    end
    canvas:Space(6)
    canvas:Place(codeBox, 0, canvas.y)
    canvas.y = canvas.y + 120
    local importButton = canvas:Get("importBtn", function(p) return T.Button(p, "", 170, 34, "primary") end)
    T.ConfigureButton(importButton, L("Import builds"), "primary", function()
        local imported, problems = Builds.ImportMany(codeBox.aibaEdit:GetText())
        if #imported > 0 then
            codeBox.aibaEdit:SetText("")
            local text = #imported == 1 and L("Imported \"%s\".", imported[1].name) or L("Imported %d builds.", #imported)
            if #problems > 0 then text = text .. " " .. L("%d could not be read.", #problems) end
            Pages.vsA, Pages.vsB = imported[#imported].name, CURRENT_ID
            SetBuildsMessage(text, #problems > 0 and "warn" or "ok")
        else
            SetBuildsMessage(L(problems[1] or "Nothing to import."), "bad")
        end
    end, true, L("Adds the pasted builds to your list."))
    canvas:Place(importButton, 0, canvas.y)
    local exportAll = canvas:Get("exportAllBtn", function(p) return T.Button(p, "", 150, 34, "secondary") end)
    T.ConfigureButton(exportAll, L("Export all"), "secondary", function()
        local edit = codeBox.aibaEdit
        edit:SetText(Builds.EncodeAll())
        edit:TakeFocus()
        edit:SelectAll()
        SetBuildsMessage(L("Codes ready above. Copy them with Ctrl+C."), "ok")
    end, #list > 0, L("Puts a code for every saved build in the box."))
    canvas:Place(exportAll, 182, canvas.y)
    local clearButton = canvas:Get("clearBtn", function(p) return T.Button(p, "", 100, 34, "ghost") end)
    T.ConfigureButton(clearButton, L("Clear"), "ghost", function() codeBox.aibaEdit:SetText("") end, true)
    canvas:Place(clearButton, 344, canvas.y)
    local templateButton = canvas:Get("templateBtn", function(p) return T.Button(p, "", 150, 34, "ghost") end)
    T.ConfigureButton(templateButton, L("Text template"), "ghost", function()
        local edit = codeBox.aibaEdit
        edit:SetText(Builds.TEXT_TEMPLATE)
        edit:TakeFocus()
    end, true, L("Fills the box with headings to write or paste a build from a guide, e.g. from eso-hub.com."))
    canvas:Place(templateButton, 456, canvas.y)
    canvas.y = canvas.y + 44
    local compareButton = canvas:Get("toVersusBtn", function(p) return T.Button(p, "", 190, 34, "ghost") end)
    T.ConfigureButton(compareButton, L("Compare two builds"), "ghost", function() UI().ShowPage("versus") end, true,
        L("Opens the side-by-side comparison of saved builds."))
    canvas:Place(compareButton, 0, canvas.y)
    canvas.y = canvas.y + 44
end

-- ---------------------------------------------------------------------------
-- Page: Versus (two saved builds side by side, no AI needed)
-- ---------------------------------------------------------------------------

local function VersusBuild(id)
    if id == CURRENT_ID then return ADDON.Builds.Snapshot(L("Current character")) end
    if id == LIBRARY_ID then return Pages.vsLibrary end
    for _, build in ipairs(ADDON.Builds.List()) do
        if build.name == id then return build end
    end
    return nil
end

local function VersusItems()
    local items = { { id = CURRENT_ID, label = L("Current character") } }
    if Pages.vsLibrary then items[#items + 1] = { id = LIBRARY_ID, label = L("Library: %s", Pages.vsLibrary.name) } end
    for _, build in ipairs(ADDON.Builds.List()) do items[#items + 1] = { id = build.name, label = build.name } end
    return items
end

-- Three-column table: label, build A, build B. Rows that differ get a gold tint.
local function VersusTable(canvas, key, rows, labelFn, nameA, nameB, linkSets)
    local W = canvas.width
    local labelW = 120
    local colW = math.floor((W - 32 - labelW - 16) / 2)
    local card = canvas:Get(key, function(p)
        local c = T.Panel(p)
        c.aibaHeadA = T.Label(c, T.FONTS.small, T.COLORS.gold)
        c.aibaHeadB = T.Label(c, T.FONTS.small, T.COLORS.gold)
        c.aibaRows = {}
        return c
    end)
    local x1, x2 = 16 + labelW, 16 + labelW + colW + 16
    card.aibaHeadA:SetWidth(colW); card.aibaHeadA:SetText(nameA)
    card.aibaHeadB:SetWidth(colW); card.aibaHeadB:SetText(nameB)
    card.aibaHeadA:ClearAnchors(); card.aibaHeadA:SetAnchor(TOPLEFT, card, TOPLEFT, x1, 10)
    card.aibaHeadB:ClearAnchors(); card.aibaHeadB:SetAnchor(TOPLEFT, card, TOPLEFT, x2, 10)

    local y = 36
    for i, row in ipairs(rows) do
        local r = card.aibaRows[i]
        if not r then
            r = {
                bg = T.Rect(card, T.COLORS.gold),
                label = T.Label(card, T.FONTS.small, T.COLORS.muted),
                a = T.Label(card, T.FONTS.small), b = T.Label(card, T.FONTS.small),
            }
            card.aibaRows[i] = r
        end
        local function setCell(cell, text, x)
            cell:SetHidden(false)
            cell:SetWidth(colW)
            cell:SetText(text or L("empty"))
            cell:SetColor(T.Unpack(text and T.COLORS.text or T.COLORS.muted))
            cell:ClearAnchors()
            cell:SetAnchor(TOPLEFT, card, TOPLEFT, x, y + 4)
        end
        setCell(r.a, row.a, x1)
        setCell(r.b, row.b, x2)
        -- Gear cells show the piece as a legendary item tooltip (with its trait) and open it on click.
        for _, side in ipairs({ { r.a, row.itemA }, { r.b, row.itemB } }) do
            local cell, item = side[1], side[2]
            cell.aibaLink = item and ADDON.Items.GearLink(item) or nil
            if cell.aibaLink and not cell.aibaHooked then
                cell.aibaHooked = true
                T.SetMouseHandler(cell, "OnMouseEnter", function(self)
                    if self.aibaLink then ADDON.Items.ShowTooltip(self, self.aibaLink) end
                end)
                T.SetMouseHandler(cell, "OnMouseExit", function() ADDON.Items.HideTooltip() end)
                T.SetMouseHandler(cell, "OnMouseUp", function(self, mouseButton, upInside)
                    if upInside and mouseButton == MOUSE_BUTTON_INDEX_LEFT and self.aibaLink then
                        T.Click()
                        ADDON.Items.Open(self.aibaLink)
                    end
                end)
            end
        end
        r.label:SetHidden(false)
        r.label:SetWidth(labelW - 8)
        r.label:SetText(labelFn(row.label))
        r.label.aibaLink = linkSets and ADDON.Items.SetLink(row.label) or nil
        r.label:SetColor(T.Unpack(r.label.aibaLink and T.COLORS.gold or T.COLORS.muted))
        if r.label.aibaLink and not r.label.aibaHit then
            T.SetMouseHandler(r.label, "OnMouseEnter", function(self)
                if self.aibaLink then ADDON.Items.ShowTooltip(self, self.aibaLink) end
            end)
            T.SetMouseHandler(r.label, "OnMouseExit", function() ADDON.Items.HideTooltip() end)
            T.SetMouseHandler(r.label, "OnMouseUp", function(self, mouseButton, upInside)
                if upInside and mouseButton == MOUSE_BUTTON_INDEX_LEFT and self.aibaLink then
                    T.Click()
                    ADDON.Items.Open(self.aibaLink)
                end
            end)
        end
        r.label:ClearAnchors()
        r.label:SetAnchor(TOPLEFT, card, TOPLEFT, 16, y + 4)
        local height = math.max(r.a:GetTextHeight(), r.b:GetTextHeight(), r.label:GetTextHeight()) + 8
        r.bg:SetHidden(row.same)
        r.bg:SetColor(T.COLORS.gold[1], T.COLORS.gold[2], T.COLORS.gold[3], 0.12)
        r.bg:SetDimensions(W - 16, height)
        r.bg:ClearAnchors()
        r.bg:SetAnchor(TOPLEFT, card, TOPLEFT, 8, y)
        y = y + height
    end
    for i = #rows + 1, #card.aibaRows do
        local r = card.aibaRows[i]
        r.bg:SetHidden(true); r.label:SetHidden(true); r.a:SetHidden(true); r.b:SetHidden(true)
    end
    y = y + 8
    card:SetDimensions(W, y)
    canvas:Place(card, 0, canvas.y)
    canvas.y = canvas.y + y + 10
end

-- ---------------------------------------------------------------------------
-- "Compare with another build" block shown on the Gear, Skills and Champion tabs
-- ---------------------------------------------------------------------------
local function CompareItems()
    local items = {}
    if Pages.vsLibrary then items[#items + 1] = { id = LIBRARY_ID, label = L("Library: %s", Pages.vsLibrary.name) } end
    for _, build in ipairs(ADDON.Builds.List()) do items[#items + 1] = { id = build.name, label = build.name } end
    return items
end

local TAB_COMPARE = {
    gear = { title = "Gear", has = function(b) return #b.gear > 0 end },
    skills = { title = "Skills", has = function(b) return #b.skillBars.front + #b.skillBars.back > 0 end },
    champion = { title = "Champion", has = function(b) return #b.champion > 0 end },
}

function Pages.TabCompare(canvas, tab)
    local Builds = ADDON.Builds
    local spec = TAB_COMPARE[tab]
    local items = CompareItems()
    canvas:Section("tcHead" .. tab, L("Compare with another build"), L("Pick a library or saved build; only this tab is compared"))
    if #items == 0 then
        canvas:Text("tcNone" .. tab, L("Choose a build in the Library (\"Compare with me\") or save one on the Builds page. It then shows here next to your character, with an Apply button."),
            T.FONTS.body, T.COLORS.muted)
        local open = canvas:Get("tcLib" .. tab, function(p) return T.Button(p, "", 200, 34, "secondary") end)
        T.ConfigureButton(open, L("Open Library"), "secondary", function() UI().ShowPage("library") end, true)
        canvas:Place(open, 0, canvas.y)
        canvas.y = canvas.y + 46
        return
    end
    local function valid(id)
        for _, item in ipairs(items) do if item.id == id then return true end end
        return false
    end
    if not valid(Pages.compareId) then Pages.compareId = items[1].id end
    Dropdown(canvas, "tcPick" .. tab, items, Pages.compareId, function(item) Pages.compareId = item.id; UI().Refresh() end)

    local target = VersusBuild(Pages.compareId)
    if not target then return end
    local diff = Builds.Compare(Builds.Snapshot(L("Current character")), target)
    local nameA, nameB = L("You"), target.name
    local tables
    if tab == "gear" then
        tables = {
            { key = "tcGear", rows = diff.gear, label = function(slot) return L(ADDON.Collector.SLOT_LABELS[slot] or slot) end },
            { key = "tcSets", rows = diff.sets, label = function(name) return name end, link = true },
        }
    elseif tab == "skills" then
        local slotLabel = function(slot) return ActionSlotLabel({ slot = tonumber(slot) }) end
        tables = {
            { key = "tcFront", title = L("Front bar"), rows = diff.front, label = slotLabel },
            { key = "tcBack", title = L("Back bar"), rows = diff.back, label = slotLabel },
        }
    else
        tables = { { key = "tcStars", rows = diff.champion, label = function(slot) return ActionSlotLabel({ type = "slotChampion", slot = tonumber(slot) }) end } }
    end

    local differences = 0
    for _, spec2 in ipairs(tables) do
        for _, row in ipairs(spec2.rows) do if not row.same then differences = differences + 1 end end
    end
    local summary
    if not spec.has(target) then
        summary = T.Hex("warn", L("\"%s\" has no %s data (the author did not publish any).", target.name, L(spec.title)))
    elseif differences == 0 then
        summary = T.Hex("ok", L("Your %s matches \"%s\".", L(spec.title), target.name))
    else
        summary = T.Hex("gold", L("%d differences with \"%s\"", differences, target.name))
    end
    canvas:Text("tcSummary" .. tab, summary, T.FONTS.body, T.COLORS.text)
    canvas:Space(4)
    for _, entry in ipairs(tables) do
        if #entry.rows > 0 then
            if entry.title then canvas:Text(entry.key .. "Title" .. tab, entry.title, T.FONTS.small, T.COLORS.gold) end
            VersusTable(canvas, entry.key .. tab, entry.rows, entry.label, nameA, nameB, entry.link)
        end
    end

    if tab == "gear" then
        canvas:Text("tcGearNote", T.Hex("muted", L("An addon cannot swap gear. Click a set name to preview it, then equip the pieces yourself.")), T.FONTS.tiny, T.COLORS.muted)
    else
        local kind = tab == "skills" and "slotSkill" or "slotChampion"
        local actions = {}
        for _, action in ipairs(Builds.ToActions(target)) do
            if action.type == kind then actions[#actions + 1] = action end
        end
        local applier = ADDON.Applier
        local pending = #applier.Pending(applier.Plan(actions))
        local apply = canvas:Get("tcApply" .. tab, function(p) return T.Button(p, "", 320, 38, "primary") end)
        T.ConfigureButton(apply, L("Apply %d changes from this build", pending), "primary", function()
            ConfirmApply(actions, false, L("Equip \"%s\"?", target.name))
        end, pending > 0, pending == 0 and L("Nothing to apply: it is already in place, or the build has none.")
            or L("Puts this build's skills or stars on your character. You confirm twice."))
        canvas:Space(6)
        canvas:Place(apply, 0, canvas.y)
        canvas.y = canvas.y + 50
    end
    local full = canvas:Get("tcFull" .. tab, function(p) return T.Button(p, "", 240, 30, "ghost") end)
    T.ConfigureButton(full, L("Open full comparison"), "ghost", function()
        Pages.vsA, Pages.vsB = CURRENT_ID, Pages.compareId
        UI().ShowPage("versus")
    end, true)
    canvas:Place(full, 0, canvas.y)
    canvas.y = canvas.y + 42
end

local function RenderVersus(canvas)
    local Builds = ADDON.Builds
    local list = Builds.List()
    if #list == 0 and not Pages.vsLibrary then
        EmptyState(canvas, "vsEmpty", T.ICONS.builds, L("No saved builds yet"),
            L("Save your current build, or import builds from friends, on the Builds page. Then compare any two of them here. No AI needed."),
            { label = L("Go to Builds"), onClick = function() UI().ShowPage("builds") end })
        return
    end

    local items = VersusItems()
    local function valid(id)
        for _, item in ipairs(items) do if item.id == id then return true end end
        return false
    end
    if not valid(Pages.vsA) then Pages.vsA = (list[1] and list[1].name) or LIBRARY_ID end
    if not valid(Pages.vsB) or Pages.vsB == Pages.vsA then
        Pages.vsB = (list[2] and list[2].name) or CURRENT_ID
        if Pages.vsB == Pages.vsA then Pages.vsB = CURRENT_ID end
    end

    canvas:Section("vsPickA", L("Build A"), L("The build you start from"))
    Dropdown(canvas, "vsA", items, Pages.vsA, function(item) Pages.vsA = item.id; UI().Refresh() end)
    canvas:Section("vsPickB", L("Build B"), L("The build you compare it with"))
    Dropdown(canvas, "vsB", items, Pages.vsB, function(item) Pages.vsB = item.id; UI().Refresh() end)

    local a, b = VersusBuild(Pages.vsA), VersusBuild(Pages.vsB)
    local diff = Builds.Compare(a, b)
    local nameA, nameB = "A: " .. a.name, "B: " .. b.name

    canvas:Section("vsSummary", L("Summary"))
    local summary = {
        string.format("%s  -  %s", nameA, BuildMeta(a)),
        string.format("%s  -  %s", nameB, BuildMeta(b)),
        "",
        diff.differences == 0 and T.Hex("ok", L("These builds are identical."))
            or T.Hex("gold", L("%d differences", diff.differences)),
    }
    -- Library build next to the character: how much of it the player already has.
    local libraryBuild = (Pages.vsA == LIBRARY_ID and a) or (Pages.vsB == LIBRARY_ID and b) or nil
    local otherBuild = libraryBuild and (libraryBuild == a and b or a)
    local match = libraryBuild and ADDON.Library.Match(libraryBuild, otherBuild)
    if match then
        summary[#summary + 1] = T.Hex("ok", L("%s has %d%% of \"%s\": %d/%d sets, %d/%d skills, %d/%d champion stars.",
            otherBuild.name, match.percent, libraryBuild.name, match.sets.have, match.sets.total,
            match.skills.have, match.skills.total, match.stars.have, match.stars.total))
    end
    canvas:Text("vsSummaryText", table.concat(summary, "\n"), T.FONTS.body, T.COLORS.text)
    canvas:Space(6)
    local equipA = canvas:Get("vsEquipA", function(p) return T.Button(p, "", 240, 34, "secondary") end)
    T.ConfigureButton(equipA, L("Equip skills & stars of A"), "secondary", function()
        ConfirmApply(Builds.ToActions(a), false, L("Equip \"%s\"?", a.name))
    end, true, L("Puts build A's skill bars and champion stars on your character. You confirm twice."))
    canvas:Place(equipA, 0, canvas.y)
    local equipB = canvas:Get("vsEquipB", function(p) return T.Button(p, "", 240, 34, "secondary") end)
    T.ConfigureButton(equipB, L("Equip skills & stars of B"), "secondary", function()
        ConfirmApply(Builds.ToActions(b), false, L("Equip \"%s\"?", b.name))
    end, true, L("Puts build B's skill bars and champion stars on your character. You confirm twice."))
    canvas:Place(equipB, 252, canvas.y)
    canvas.y = canvas.y + 44

    if libraryBuild then
        local addButton = canvas:Get("vsLibAdd", function(p) return T.Button(p, "", 200, 34, "primary") end)
        T.ConfigureButton(addButton, L("Add to my builds"), "primary", function()
            local stored, reason = ADDON.Library.Add(libraryBuild)
            UI().Toast(stored and L("Added \"%s\" to your builds.", stored.name) or L(reason), stored and "ok" or "bad")
        end, true, L("Copies the library build to your saved builds. Nothing changes on your character."))
        canvas:Place(addButton, 0, canvas.y)
        if libraryBuild.url then
            local guide = canvas:Get("vsLibGuide", function(p) return T.Button(p, "", 150, 34, "ghost") end)
            T.ConfigureButton(guide, L("Open guide"), "ghost", function() RequestOpenUnsafeURL(libraryBuild.url) end, true,
                L("Opens the full guide by its author in your browser."))
            canvas:Place(guide, 212, canvas.y)
        end
        local back = canvas:Get("vsLibBack", function(p) return T.Button(p, "", 170, 34, "ghost") end)
        T.ConfigureButton(back, L("Back to Library"), "ghost", function() UI().ShowPage("library") end, true)
        canvas:Place(back, 374, canvas.y)
        canvas.y = canvas.y + 44
    end

    local function empty(rows) return #rows == 0 end
    canvas:Section("vsGear", L("Gear"), L("Rows in gold differ"))
    if empty(diff.gear) then
        canvas:Text("vsNoGear", L("Neither build has gear data."), T.FONTS.body, T.COLORS.muted)
    else
        VersusTable(canvas, "vsGearTable", diff.gear, function(slot) return L(ADDON.Collector.SLOT_LABELS[slot] or slot) end, nameA, nameB)
    end
    canvas:Section("vsSets", L("Sets"), L(SET_LINK_HINT))
    if empty(diff.sets) then
        canvas:Text("vsNoSets", L("No sets in either build."), T.FONTS.body, T.COLORS.muted)
    else
        VersusTable(canvas, "vsSetsTable", diff.sets, function(name) return name end, nameA, nameB, true)
    end
    canvas:Section("vsFront", L("Front bar"))
    if empty(diff.front) then
        canvas:Text("vsNoFront", L("No skills saved."), T.FONTS.body, T.COLORS.muted)
    else
        VersusTable(canvas, "vsFrontTable", diff.front, function(slot) return ActionSlotLabel({ slot = tonumber(slot) }) end, nameA, nameB)
    end
    canvas:Section("vsBack", L("Back bar"))
    if empty(diff.back) then
        canvas:Text("vsNoBack", L("No skills saved."), T.FONTS.body, T.COLORS.muted)
    else
        VersusTable(canvas, "vsBackTable", diff.back, function(slot) return ActionSlotLabel({ slot = tonumber(slot) }) end, nameA, nameB)
    end
    canvas:Section("vsChampion", L("Champion"))
    if empty(diff.champion) then
        canvas:Text("vsNoChampion", L("No champion stars saved."), T.FONTS.body, T.COLORS.muted)
    else
        VersusTable(canvas, "vsChampionTable", diff.champion,
            function(slot) return ActionSlotLabel({ type = "slotChampion", slot = tonumber(slot) }) end, nameA, nameB)
    end
    if #diff.stats > 0 then
        canvas:Section("vsStats", L("Stats"), L("For information. Stats depend on gear quality and are not counted above."))
        VersusTable(canvas, "vsStatsTable", diff.stats, function(key)
            for _, stat in ipairs(Builds.STATS) do
                if stat.key == key then return L(stat.label) end
            end
            return key
        end, nameA, nameB)
    end
end

-- ---------------------------------------------------------------------------
-- Page: Library (builds shared by the community, imported with one click)
-- ---------------------------------------------------------------------------
local LIBRARY_STATS = {
    { "maxHealth", "Health" }, { "maxMagicka", "Magicka" }, { "maxStamina", "Stamina" },
    { "weaponDamage", "Weapon" }, { "spellDamage", "Spell" },
}

local function SetLibraryMessage(text, colorName)
    Pages.libraryMessage = { text = text, color = colorName }
    UI().Refresh()
    UI().Toast(text, colorName)
end

local function LibraryCard(canvas, index, build, current)
    local W = canvas.width
    local card = canvas:Get("lib" .. index, function(p)
        local c = T.Panel(p)
        c.aibaName = T.Label(c, T.FONTS.h3, T.COLORS.gold)
        c.aibaName:SetAnchor(TOPLEFT, c, TOPLEFT, 16, 12)
        c.aibaMatch = T.Label(c, T.FONTS.h3, T.COLORS.ok)
        c.aibaMatch:SetAnchor(TOPRIGHT, c, TOPRIGHT, -16, 12)
        c.aibaMeta = T.Label(c, T.FONTS.small, T.COLORS.muted)
        c.aibaMeta:SetAnchor(TOPLEFT, c, TOPLEFT, 16, 36)
        c.aibaSets = SetChipRow(c)
        c.aibaSets:SetAnchor(TOPLEFT, c, TOPLEFT, 16, 60)
        c.aibaBody = T.Label(c, T.FONTS.small, T.COLORS.text)
        c.aibaButtons = { T.Button(c, "", 170, 30, "primary"), T.Button(c, "", 170, 30, "secondary"), T.Button(c, "", 140, 30, "ghost") }
        return c
    end)
    T.SetPanelColors(card, T.COLORS.card, T.COLORS.border)
    card.aibaName:SetText(build.name)
    card.aibaName:SetWidth(W - 200)

    local match = ADDON.Library.Match(build, current)
    card.aibaMatch:SetHidden(not match)
    if match then
        local color = match.percent >= 70 and "ok" or match.percent >= 35 and "gold" or "muted"
        card.aibaMatch:SetText(L("%d%% match", match.percent))
        card.aibaMatch:SetColor(T.Unpack(T.COLORS[color]))
    end

    local meta = { BuildMeta(build) }
    if build.author then meta[#meta + 1] = L("by %s", build.author) end
    if build.likes and build.likes > 0 then meta[#meta + 1] = L("%d likes", build.likes) end
    card.aibaMeta:SetText(table.concat(meta, "  -  "))

    local lines = {}
    local focus = {}
    for _, value in ipairs({ build.goal, build.content, build.archetype }) do
        if value then focus[#focus + 1] = value end
    end
    if build.tags then focus[#focus + 1] = "[" .. table.concat(build.tags, ", ") .. "]" end
    if #focus > 0 then lines[#lines + 1] = table.concat(focus, "  -  ") end
    local note = build.notes or build.summary
    if note then lines[#lines + 1] = note end
    if build.stats then
        local parts = {}
        for _, stat in ipairs(LIBRARY_STATS) do
            local value = build.stats[stat[1]]
            if value then parts[#parts + 1] = L(stat[2]) .. " " .. Number(value) end
        end
        if #parts > 0 then lines[#lines + 1] = table.concat(parts, "   ") end
    end
    lines[#lines + 1] = L("Front bar") .. ": " .. NameList(build.skillBars.front, 6)
    lines[#lines + 1] = L("Back bar") .. ": " .. NameList(build.skillBars.back, 6)
    if #build.champion > 0 then lines[#lines + 1] = L("Champion") .. ": " .. NameList(build.champion, 12) end
    if match then
        lines[#lines + 1] = T.Hex("muted", L("You already have %d/%d sets, %d/%d skills and %d/%d champion stars of this build.",
            match.sets.have, match.sets.total, match.skills.have, match.skills.total, match.stars.have, match.stars.total))
    end
    local setsHeight = FillSetChips(card.aibaSets, BuildSetEntries(build), W - 32)
    local bodyY = 60 + (setsHeight > 0 and setsHeight + 8 or 0)
    card.aibaBody:ClearAnchors()
    card.aibaBody:SetAnchor(TOPLEFT, card, TOPLEFT, 16, bodyY)
    card.aibaBody:SetWidth(W - 32)
    card.aibaBody:SetText(table.concat(lines, "\n"))
    local height = bodyY + card.aibaBody:GetTextHeight() + 12 + 30 + 14
    card:SetDimensions(W, height)

    local compare, add = card.aibaButtons[1], card.aibaButtons[2]
    T.ConfigureButton(compare, L("Compare with me"), "primary", function()
        Pages.vsLibrary = build
        Pages.compareId = LIBRARY_ID
        Pages.vsA = LIBRARY_ID
        Pages.vsB = CURRENT_ID
        UI().ShowPage("versus")
    end, true, L("Shows this build next to your current character, slot by slot. Nothing is saved or changed."))
    T.ConfigureButton(add, L("Add to my builds"), "secondary", function()
        local stored, reason = ADDON.Library.Add(build)
        if stored then
            SetLibraryMessage(L("Added \"%s\" to your builds.", stored.name), "ok")
        else
            SetLibraryMessage(L(reason), "bad")
        end
    end, true, L("Copies this build to your saved builds. Nothing changes on your character."))
    compare:ClearAnchors(); compare:SetAnchor(TOPLEFT, card, TOPLEFT, 16, height - 44)
    add:ClearAnchors(); add:SetAnchor(TOPLEFT, card, TOPLEFT, 194, height - 44)
    local guide = card.aibaButtons[3]
    guide:SetHidden(not build.url)
    if build.url then
        T.ConfigureButton(guide, L("Open guide"), "ghost", function() RequestOpenUnsafeURL(build.url) end, true,
            L("Opens the full guide by its author in your browser."))
        guide:ClearAnchors(); guide:SetAnchor(TOPLEFT, card, TOPLEFT, 372, height - 44)
    end
    canvas:Place(card, 0, canvas.y)
    canvas.y = canvas.y + height + 8
end

-- Build guide pages on eso-hub.com. They open in the browser (the game asks first); nothing is downloaded.
local ESO_HUB = "https://eso-hub.com/en/"
local ESO_HUB_LINKS = {
    { label = "All builds", path = "builds" },
    { label = "Arcanist builds", path = "builds/arcanist" }, { label = "Dragonknight builds", path = "builds/dragonknight" },
    { label = "Necromancer builds", path = "builds/necromancer" }, { label = "Nightblade builds", path = "builds/nightblade" },
    { label = "Sorcerer builds", path = "builds/sorcerer" }, { label = "Templar builds", path = "builds/templar" },
    { label = "Warden builds", path = "builds/warden" }, { label = "Subclassing builds", path = "builds/subclassing" },
    { label = "One-bar builds", path = "one-bar-builds" },
}

local function EsoHubLinks(canvas)
    canvas:Section("libHub", L("Builds on eso-hub.com"), L("Opens in your browser - no AI needed"))
    local items = {}
    for _, link in ipairs(ESO_HUB_LINKS) do items[#items + 1] = { label = L(link.label), url = ESO_HUB .. link.path } end
    ChipRow(canvas, "libHubLink", items, function() return false end, function(item) RequestOpenUnsafeURL(item.url) end)
    canvas:Text("libHubHelp", L("Found a build you like? Copy its sets, skills and champion stars into the text box on the Builds page (press \"Text template\" there) and import it. Then compare it with your character on Build Compare."),
        T.FONTS.small, T.COLORS.muted)
    local toBuilds = canvas:Get("libHubToBuilds", function(p) return T.Button(p, "", 200, 32, "secondary") end)
    T.ConfigureButton(toBuilds, L("Import a build as text"), "secondary", function()
        Pages.buildsTemplate = true
        UI().ShowPage("builds")
    end, true, L("Opens the Builds page with a template to fill in."))
    canvas:Space(6)
    canvas:Place(toBuilds, 0, canvas.y)
    canvas.y = canvas.y + 44
end

local LIBRARY_SORTS = {
    { id = "popular", label = "Most popular" }, { id = "liked", label = "Most liked" }, { id = "match", label = "Closest to my build" },
}

local function LibraryFilters()
    return {
        class = Pages.libClass, role = Pages.libRole, mode = Pages.libMode, subclassing = Pages.libSubclass,
        search = Pages.libSearch, sort = Pages.libSort or "popular",
    }
end

local function ResetLibraryFilters()
    Pages.libClass, Pages.libRole, Pages.libMode, Pages.libSubclass, Pages.libSearch = nil, nil, nil, nil, nil
    Pages.libPage = 1
end

-- One row of chips for a filter: "All" plus each value; `key` is the Pages field it sets.
local function LibraryChips(canvas, chipKey, allLabel, values, field, labelFn)
    local items = { { id = false, label = allLabel } }
    for _, value in ipairs(values) do items[#items + 1] = { id = value, label = labelFn and labelFn(value) or value } end
    ChipRow(canvas, chipKey, items, function(item) return (Pages[field] or false) == item.id end,
        function(item) Pages[field] = item.id or nil; Pages.libPage = 1; UI().Refresh() end)
end

local function RenderLibrary(canvas)
    local Library = ADDON.Library
    local info = Library.Info()
    if info.count == 0 then
        EsoHubLinks(canvas)
        EmptyState(canvas, "libEmpty", T.ICONS.library, L("The community library is empty"),
            L("Run \"aiba library eso-hub\" (builds from eso-hub.com) or \"aiba library sync\" in the companion, then type /reloadui. You can also share your own builds from the Builds page."),
            { label = L("Go to Builds"), onClick = function() UI().ShowPage("builds") end })
        return
    end

    local subtitle = L("%d builds", info.count)
    if info.updatedAt then
        subtitle = subtitle .. "  -  " .. L("updated %s ago", ADDON.FormatAge(math.max(0, GetTimeStamp() - info.updatedAt)))
    end
    canvas:Section("libFilter", L("Community builds"), subtitle)

    -- Search: build name, author, sets, skills, champion stars, mundus.
    local W = canvas.width
    local searchBox = canvas:Get("libSearchBox", function(p)
        local box = T.EditBox(p, W - 260, 34, false, 60)
        box.aibaEdit:SetHandler("OnEnter", function(edit)
            Pages.libSearch = edit:GetText()
            Pages.libPage = 1
            edit:LoseFocus()
            UI().Refresh()
        end)
        return box
    end)
    if not searchBox.aibaEdit:HasFocus() then searchBox.aibaEdit:SetText(Pages.libSearch or "") end
    canvas:Place(searchBox, 0, canvas.y)
    local searchButton = canvas:Get("libSearchBtn", function(p) return T.Button(p, "", 120, 34, "primary") end)
    T.ConfigureButton(searchButton, L("Search"), "primary", function()
        Pages.libSearch = searchBox.aibaEdit:GetText()
        Pages.libPage = 1
        UI().Refresh()
    end, true, L("Finds builds by name, author, set, skill or champion star. Press Enter in the box to search too."))
    canvas:Place(searchButton, W - 248, canvas.y)
    local resetButton = canvas:Get("libResetBtn", function(p) return T.Button(p, "", 116, 34, "ghost") end)
    T.ConfigureButton(resetButton, L("Reset"), "ghost", function()
        ResetLibraryFilters()
        searchBox.aibaEdit:SetText("")
        UI().Refresh()
    end, true, L("Clears the search and every filter."))
    canvas:Place(resetButton, W - 116, canvas.y)
    canvas.y = canvas.y + 46

    LibraryChips(canvas, "libClass", L("All classes"), Library.Classes(), "libClass")
    local roles = Library.Roles()
    if #roles > 0 then LibraryChips(canvas, "libRole", L("All roles"), roles, "libRole", function(id) return L(Library.RoleLabel(id)) end) end
    local modes = Library.Modes()
    local modeItems = { { id = false, label = L("PvE & PvP") } }
    for _, mode in ipairs(modes) do modeItems[#modeItems + 1] = { id = mode, label = mode } end
    if Library.HasSubclassing() then
        modeItems[#modeItems + 1] = { id = "sub:only", label = L("Subclassing") }
        modeItems[#modeItems + 1] = { id = "sub:none", label = L("Class skills only") }
    end
    if #modeItems > 1 then
        ChipRow(canvas, "libMode", modeItems, function(item)
            if item.id == false then return Pages.libMode == nil and Pages.libSubclass == nil end
            if item.id == "sub:only" or item.id == "sub:none" then return Pages.libSubclass == item.id:sub(5) end
            return Pages.libMode == item.id
        end, function(item)
            if item.id == false then
                Pages.libMode, Pages.libSubclass = nil, nil
            elseif item.id == "sub:only" or item.id == "sub:none" then
                local value = item.id:sub(5)
                Pages.libSubclass = Pages.libSubclass ~= value and value or nil
            else
                Pages.libMode = Pages.libMode ~= item.id and item.id or nil
            end
            Pages.libPage = 1
            UI().Refresh()
        end)
    end
    local sortItems = {}
    for _, sort in ipairs(LIBRARY_SORTS) do sortItems[#sortItems + 1] = { id = sort.id, label = L(sort.label) } end
    ChipRow(canvas, "libSort", sortItems, function(item) return (Pages.libSort or "popular") == item.id end,
        function(item) Pages.libSort = item.id; Pages.libPage = 1; UI().Refresh() end)

    local message = Pages.libraryMessage
    if message then
        canvas:Text("libMsg", message.text, T.FONTS.small, T.COLORS[message.color] or T.COLORS.text)
        canvas:Space(4)
    end

    local filters = LibraryFilters()
    filters.current = ADDON.Builds.Snapshot(L("Current character"))
    local shown, pages, page, total = Library.Filter(filters, Pages.libPage)
    Pages.libPage = page
    canvas:Text("libCount", total == info.count and L("Showing all %d builds", total) or L("%d of %d builds match", total, info.count),
        T.FONTS.small, T.COLORS.muted)
    canvas:Space(6)
    if total == 0 then
        canvas:Text("libNone", L("No build matches. Try fewer words or press Reset."), T.FONTS.body, T.COLORS.muted)
    end
    for index, build in ipairs(shown) do LibraryCard(canvas, index, build, filters.current) end

    if pages > 1 then
        local prev = canvas:Get("libPrev", function(p) return T.Button(p, "", 120, 32, "secondary") end)
        T.ConfigureButton(prev, L("Previous"), "secondary", function() Pages.libPage = page - 1; UI().Refresh() end, page > 1)
        canvas:Place(prev, 0, canvas.y)
        local label = canvas:Get("libPage", function(p) return T.Label(p, T.FONTS.body, T.COLORS.muted) end)
        label:SetText(L("Page %d of %d", page, pages))
        canvas:Place(label, 140, canvas.y + 6)
        local nextButton = canvas:Get("libNext", function(p) return T.Button(p, "", 120, 32, "secondary") end)
        T.ConfigureButton(nextButton, L("Next"), "secondary", function() Pages.libPage = page + 1; UI().Refresh() end, page < pages)
        canvas:Place(nextButton, 260, canvas.y)
        local firstButton = canvas:Get("libFirst", function(p) return T.Button(p, "", 100, 32, "ghost") end)
        T.ConfigureButton(firstButton, L("First"), "ghost", function() Pages.libPage = 1; UI().Refresh() end, page > 1)
        canvas:Place(firstButton, 392, canvas.y)
        local lastButton = canvas:Get("libLast", function(p) return T.Button(p, "", 100, 32, "ghost") end)
        T.ConfigureButton(lastButton, L("Last"), "ghost", function() Pages.libPage = pages; UI().Refresh() end, page < pages)
        canvas:Place(lastButton, 500, canvas.y)
        canvas.y = canvas.y + 44
    end
    canvas:Text("libNote", T.Hex("muted", L("Library builds are checked and cleaned when loaded. Adding or comparing one never changes your character; use Equip for that. Builds from eso-hub.com use English names, so the match % works best with the English game client.")),
        T.FONTS.tiny, T.COLORS.muted)
    canvas:Space(8)
    EsoHubLinks(canvas)
end

-- ---------------------------------------------------------------------------
-- Page: Support & contact
-- ---------------------------------------------------------------------------
local ISSUES_URL = "https://github.com/Yacinetio/eso-ai-builder-advisor/issues"

local function RenderSupport(canvas)
    local author = ADDON.SUPPORT_ACCOUNT
    InfoCard(canvas, "supThanks", {
        icon = T.ICONS.crown, title = L("Thank the authors"),
        body = L("AI Build Advisor is free and made in our spare time. If it helped you, you can send some gold by mail or gift something from the Crown Store to %s.", T.Hex("gold", author))
            .. "\n" .. T.Hex("muted", L("Completely optional - every feature stays free. Thank you!")),
        center = T.COLORS.cardActive, edge = T.COLORS.gold,
        button = { label = L("Mail gold"), onClick = function() ADDON.SupportByMail() end,
            tooltip = L("Opens a new mail to %s. You choose the amount.", author) },
        button2 = { label = L("Crown Store gift"), style = "secondary", onClick = ADDON.SupportByGift,
            tooltip = L("Opens the Crown Store. Choose an item, press Gift and enter %s.", author) },
    })

    InfoCard(canvas, "supContact", {
        icon = T.ICONS.support, title = L("Ideas, enhancements and bugs"),
        body = L("Missing a feature, found a bug or have an idea to make the advice better? Contact us - every message is read.") .. "\n"
            .. L("In game: mail %s.", T.Hex("gold", author)) .. "\n"
            .. L("Online: open an issue on GitHub (the page opens in your browser)."),
        button = { label = L("Mail an idea"), onClick = function() ADDON.SupportByMail("AI Build Advisor - idea") end,
            tooltip = L("Opens a new mail to %s.", author) },
        button2 = { label = L("Open GitHub issues"), style = "secondary", onClick = function() RequestOpenUnsafeURL(ISSUES_URL) end,
            tooltip = ISSUES_URL },
    })

    local support = ADDON.sv.support
    canvas:Section("supPopup", L("Thank-you popup"),
        support.hidden and L("Turned off") or L("Shown after your first analysis, then every %d", ADDON.SUPPORT_EVERY))
    local toggle = canvas:Get("supToggle", function(p) return T.Button(p, "", 220, 32, "ghost") end)
    T.ConfigureButton(toggle, support.hidden and L("Show it again") or L("Don't show it again"), "ghost", function()
        support.hidden = not support.hidden
        UI().Refresh()
    end, true)
    canvas:Place(toggle, 0, canvas.y)
    canvas.y = canvas.y + 44
end

-- ---------------------------------------------------------------------------
-- Page: Reagents (harvest recorder statistics)
-- ---------------------------------------------------------------------------
local function Percent(share) return string.format("%d%%", math.floor(share * 100 + 0.5)) end

-- A row with a name on the left and a share bar on the right. Returns the row.
local function ShareRow(canvas, key, selectable)
    local W = canvas.width
    local row = canvas:Get(key, function(p)
        local c = selectable and T.Selectable(p) or T.Panel(p)
        c.aibaName = T.Label(c, T.FONTS.body)
        c.aibaName:SetAnchor(LEFT, c, LEFT, 14, 0)
        c.aibaBar = T.ProgressBar(c, 300, 20)
        c.aibaBar:SetAnchor(RIGHT, c, RIGHT, -14, 0)
        return c
    end)
    row:SetDimensions(W, 34)
    row.aibaName:SetWidth(W - 360)
    canvas:Place(row, 0, canvas.y)
    canvas.y = canvas.y + 38
    return row
end

local function RenderReagents(canvas)
    local H = ADDON.Harvest
    local data = H.Data()
    local items = H.Items()

    if #items == 0 then
        InfoCard(canvas, "rgEmpty", {
            icon = T.ICONS.reagents, title = L("Nothing recorded yet"),
            body = L("Pick plants (Columbine, Lady's Smock, Blue Entoloma...) as you normally do. Every pickup is remembered with the zone and the spot on the map, so this tab can show where each reagent is most common.")
                .. "\n" .. T.Hex("muted", L("The more you harvest, the better the numbers. Nothing is sent anywhere.")),
        })
    else
        local selected = H.Selected()
        local choices = {}
        for _, item in ipairs(items) do
            choices[#choices + 1] = { id = item.id, label = L("%s  -  %d picked in %d zone(s)", item.name, item.count, item.zones) }
        end
        canvas:Section("rgPick", L("Reagent"), L("%d plants recorded", H.Total()))
        Dropdown(canvas, "rgDrop", choices, selected, function(item)
            H.Select(item.id)
            Pages.reagentZone = nil
            UI().Refresh()
        end)

        local places = H.TopSpots(selected, 5)
        canvas:Section("rgGo", L("Where to go"), L("Click a place to open it on the world map with a waypoint"))
        for index, place in ipairs(places) do
            local row = ShareRow(canvas, "rgGo" .. index, true)
            row.aibaName:SetText(string.format("%s   x %d  y %d", place.zone, math.floor(place.x * 100), math.floor(place.y * 100)))
            T.SetProgress(row.aibaBar, place.share, place.reliable and T.COLORS.ok or T.COLORS.warn,
                L("%s of plants here  (%d picked)", Percent(place.share), place.count))
            row.aibaOnClick = function()
                UI().Close()
                if not H.ShowOnMap(place.mapId, place.x, place.y) then ADDON.Print(L("Could not open the world map.")) end
            end
            T.SetSelected(row, false)
        end

        local zones = H.Zones(selected)
        canvas:Section("rgZones", L("Best zones"),
            L("Share of the plants picked there that were %s (needs %d plants to be ranked)", H.ItemName(selected), H.MIN_SAMPLE))
        local zone
        for _, entry in ipairs(zones) do
            if entry.mapId == Pages.reagentZone then zone = entry end
        end
        zone = zone or zones[1]
        for index, entry in ipairs(zones) do
            if index > 8 then break end
            local row = ShareRow(canvas, "rgZone" .. index, true)
            row.aibaName:SetText(entry.name)
            row.aibaName:SetColor(T.Unpack(entry.reliable and T.COLORS.text or T.COLORS.muted))
            T.SetProgress(row.aibaBar, entry.share, entry.reliable and T.COLORS.ok or T.COLORS.warn,
                string.format("%s  (%d / %d)", Percent(entry.share), entry.count, entry.total))
            row.aibaOnClick = function()
                Pages.reagentZone = entry.mapId
                UI().Refresh()
            end
            T.SetSelected(row, zone ~= nil and zone.mapId == entry.mapId)
        end

        if zone then
            local spots = H.Spots(zone.mapId, selected, 8)
            canvas:Section("rgSpots", L("Hot spots in %s", zone.name),
                L("Map positions (0-100) with the most pickups; open the world map to see them as pins"))
            for index, spot in ipairs(spots) do
                local row = ShareRow(canvas, "rgSpot" .. index, false)
                row.aibaName:SetText(string.format("x %d   y %d", math.floor(spot.x * 100), math.floor(spot.y * 100)))
                T.SetProgress(row.aibaBar, spot.share, T.COLORS.gold,
                    string.format("%s  (%d / %d)", Percent(spot.share), spot.count, spot.total))
            end
        end
    end

    canvas:Section("rgOpt", L("Options"))
    canvas:Text("rgNote", L("Chests and monsters that drop plants are counted too. Percentages are your own pickups, not game-wide drop rates."),
        T.FONTS.small, T.COLORS.muted)
    canvas:Space(10)
    local pins = canvas:Get("rgPins", function(p) return T.Button(p, "", 260, 32, "secondary") end)
    T.ConfigureButton(pins, data.pins and L("Map pins: on") or L("Map pins: off"), "secondary", function()
        H.SetPins(not data.pins)
        UI().Refresh()
    end, true, L("Shows the best spots of the chosen reagent on the world map."))
    canvas:Place(pins, 0, canvas.y)
    local reset = canvas:Get("rgReset", function(p) return T.Button(p, "", 200, 32, "ghost") end)
    T.ConfigureButton(reset, L("Reset recorded data"), "ghost", function()
        UI().Confirm(L("Reset recorded data?"), L("All recorded harvests will be deleted. This cannot be undone."), L("Reset"), function()
            H.Reset()
            Pages.reagentZone = nil
            UI().Refresh()
        end)
    end, #items > 0)
    reset:SetAnchor(TOPLEFT, pins, TOPRIGHT, 12, 0)
    canvas.y = canvas.y + 44
end

-- ---------------------------------------------------------------------------
-- Page definitions (title and subtitle are translated when shown)
-- ---------------------------------------------------------------------------
Pages.DEFS = {
    advisor = {
        title = "Advisor", subtitle = "Set your goal and let the AI review your build",
        icon = T.ICONS.advisor, render = RenderAdvisor,
    },
    character = {
        title = "Character", subtitle = "Attributes, combat stats and buffs",
        icon = T.ICONS.character, render = RenderCharacter, action = RefreshAction,
    },
    gear = {
        title = "Gear & Sets", navLabel = "Gear & Sets", subtitle = "Equipped items, traits and set bonuses",
        icon = T.ICONS.gear, render = RenderGear, action = RefreshAction,
    },
    skills = {
        title = "Skills", subtitle = "Action bars, skill lines and passives",
        icon = T.ICONS.skills, render = RenderSkills, action = RefreshAction,
    },
    champion = {
        title = "Champion", subtitle = "Slotted champion stars",
        icon = T.ICONS.champion, render = RenderChampion, action = RefreshAction,
    },
    compare = {
        title = "Compare", subtitle = "Your current build next to the recommended one",
        icon = T.ICONS.compare, render = RenderCompare,
    },
    builds = {
        title = "Builds", subtitle = "Save your builds, equip them again, import and export",
        icon = T.ICONS.builds, render = RenderBuilds,
    },
    versus = {
        title = "Build Compare", navLabel = "Build Compare", subtitle = "Two saved or imported builds side by side - no AI needed",
        icon = T.ICONS.versus, render = RenderVersus,
    },
    library = {
        title = "Library", subtitle = "Builds shared by the community - add one with a click",
        icon = T.ICONS.library, render = RenderLibrary,
    },
    reagents = {
        title = "Reagents", subtitle = "Where each alchemy plant grows, from your own harvests",
        icon = T.ICONS.reagents, render = RenderReagents,
    },
    support = {
        title = "Support", subtitle = "Thank the authors or contact us for enhancements",
        icon = T.ICONS.support, render = RenderSupport,
    },
    advice = {
        title = "AI Advice", subtitle = "Personalized recommendations for your goal",
        icon = T.ICONS.advice, render = RenderAdvice,
        badge = function()
            if ADDON.HasUnseenResults() then return { text = L("New"), color = T.COLORS.ok } end
            local state = ADDON.GetRequestState()
            if state == "waiting" or state == "analyzing" then return { text = L("Wait"), color = T.COLORS.warn } end
            if state == "error" then return { text = L("Error"), color = T.COLORS.bad } end
            return nil
        end,
        action = function()
            local state = ADDON.GetRequestState()
            if state == "waiting" or state == "analyzing" or state == "error" then
                return { label = L("Check for results"), style = "primary", onClick = ADDON.ReloadForResults,
                    tooltip = L("Reloads the UI to load the latest results from the companion.") }
            elseif state == "done" then
                return { label = L("New analysis"), style = "secondary", onClick = function() UI().ShowPage("advisor") end }
            end
            return nil
        end,
    },
}
