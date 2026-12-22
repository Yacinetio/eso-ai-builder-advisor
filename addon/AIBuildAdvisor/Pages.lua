AIBuildAdvisor = AIBuildAdvisor or {}
local ADDON = AIBuildAdvisor
local T = ADDON.Theme

local Pages = {}
ADDON.Pages = Pages

Pages.ORDER = { "advisor", "character", "gear", "skills", "champion", "advice", "compare" }
Pages.filter = "all"
Pages.hideDone = false

local function UI() return ADDON.UI end
local L = ADDON.L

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
            r:SetMouseEnabled(true)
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

    StepHeader(canvas, "s5", 5, L("Analyze"), nil)
    local goal = ADDON.FindById(ADDON.GOALS, prefs.goal)
    local content = ADDON.FindById(ADDON.CONTENT, prefs.content)
    local change = ADDON.FindById(ADDON.CHANGE_LEVELS, prefs.changeLevel)
    InfoCard(canvas, "go", {
        icon = T.ICONS[goal.icon], title = L("%s build for %s", L(goal.label), L(content.label)),
        body = L("Change level: %s", T.Hex("gold", L(change.label))) .. "\n" .. L("Your gear, sets, skills, passives, champion points, attributes and stats will be sent to the AI."),
        center = T.COLORS.cardActive, edge = T.COLORS.gold,
        button = {
            label = L("Analyze my build"), style = "primary",
            onClick = function()
                local warning = connected and "" or "\n\n" .. T.Hex("warn", L("You are not connected yet - the analysis will fail until you connect."))
                UI().Confirm(L("Send your build?"),
                    L("Your UI will reload for a few seconds so the companion app can read your build. Results appear in the AI Advice tab.") .. warning,
                    L("Send build"), ADDON.SubmitAnalysis)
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
local function RenderGear(canvas)
    local gear, sets = ADDON.Collector.CollectGear(true)
    local W = canvas.width

    canvas:Section("sets", L("Sets"), L("%d equipped", #sets))
    if #sets == 0 then
        canvas:Text("noSets", L("No set items equipped."), T.FONTS.body, T.COLORS.muted)
        canvas:Space(12)
    end
    for i, set in ipairs(sets) do
        local row = canvas:Get("set" .. i, function(p)
            local c = T.Panel(p)
            c.aibaName = T.Label(c, T.FONTS.h3)
            c.aibaName:SetAnchor(LEFT, c, LEFT, 16, 0)
            c.aibaBar = T.ProgressBar(c, 220, 16)
            c.aibaBar:SetAnchor(RIGHT, c, RIGHT, -130, 0)
            c.aibaPill = T.Pill(c)
            c.aibaPill:SetAnchor(RIGHT, c, RIGHT, -14, 0)
            return c
        end)
        row:SetDimensions(W, 44)
        canvas:Place(row, 0, canvas.y)
        local equipped, max = set.equipped or 0, set.max or 5
        local complete = equipped >= max
        row.aibaName:SetText(set.name)
        T.SetProgress(row.aibaBar, equipped / math.max(1, max), complete and T.COLORS.ok or T.COLORS.warn,
            string.format("%d / %d", equipped, max))
        T.SetPill(row.aibaPill, complete and L("Complete") or L("Partial"), complete and T.COLORS.ok or T.COLORS.warn)
        canvas.y = canvas.y + 50
    end

    canvas:Section("gear", L("Equipped items"), L("Hover an item for its tooltip"))
    local colW = (W - 12) / 2
    local cardH = 78
    for i, item in ipairs(gear) do
        local card = canvas:Get("item" .. i, function(p)
            local c = T.Panel(p)
            c:SetMouseEnabled(true)
            c.aibaFrame = T.Panel(c, T.COLORS.dark, T.COLORS.border)
            c.aibaFrame:SetDimensions(54, 54)
            c.aibaFrame:SetAnchor(LEFT, c, LEFT, 12, 0)
            c.aibaIcon = T.Texture(c.aibaFrame, nil, 48)
            c.aibaIcon:SetAnchor(CENTER, c.aibaFrame, CENTER, 0, 0)
            c.aibaSlot = T.Label(c, T.FONTS.tiny, T.COLORS.muted)
            c.aibaSlot:SetAnchor(TOPLEFT, c, TOPLEFT, 80, 10)
            c.aibaName = T.Label(c, T.FONTS.h3)
            c.aibaName:SetAnchor(TOPLEFT, c.aibaSlot, BOTTOMLEFT, 0, 1)
            c.aibaName:SetMaxLineCount(1)
            c.aibaDetail = T.Label(c, T.FONTS.tiny, T.COLORS.muted)
            c.aibaDetail:SetAnchor(TOPLEFT, c.aibaName, BOTTOMLEFT, 0, 2)
            c.aibaDetail:SetMaxLineCount(1)
            c:SetHandler("OnMouseEnter", function(self)
                self:SetCenterColor(T.Unpack(T.COLORS.cardHover))
                if self.aibaLink then
                    InitializeTooltip(ItemTooltip, self, RIGHT, -8, 0, LEFT)
                    ItemTooltip:SetLink(self.aibaLink)
                end
            end)
            c:SetHandler("OnMouseExit", function(self)
                self:SetCenterColor(T.Unpack(T.COLORS.card))
                ClearTooltip(ItemTooltip)
            end)
            return c
        end)
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        card:SetDimensions(colW, cardH)
        canvas:Place(card, col * (colW + 12), canvas.y + row * (cardH + 10))
        local quality = QualityColor(item.qualityId)
        card.aibaLink = item.link
        card.aibaFrame:SetEdgeColor(T.Unpack(quality))
        card.aibaIcon:SetTexture(item.icon or T.ICONS.empty)
        card.aibaSlot:SetText(zo_strupper(L(ADDON.Collector.SLOT_LABELS[item.slot] or item.slot)))
        card.aibaName:SetText(item.name or "?")
        card.aibaName:SetColor(T.Unpack(quality))
        card.aibaName:SetWidth(colW - 92)
        local details = { item.trait or L("No trait") }
        if item.set then details[#details + 1] = item.set end
        card.aibaDetail:SetText(table.concat(details, "  -  "))
        card.aibaDetail:SetWidth(colW - 92)
    end
    canvas.y = canvas.y + math.ceil(#gear / 2) * (cardH + 10)
    if #gear == 0 then canvas:Text("noGear", L("Nothing equipped."), T.FONTS.body, T.COLORS.muted) end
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
            c:SetMouseEnabled(true)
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
            c:SetHandler("OnMouseEnter", function(self)
                if self.aibaAbilityId then
                    InitializeTooltip(AbilityTooltip, self, BOTTOM, 0, -6)
                    AbilityTooltip:SetAbilityId(self.aibaAbilityId)
                end
            end)
            c:SetHandler("OnMouseExit", function() ClearTooltip(AbilityTooltip) end)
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
        c.aibaCheck:SetMouseEnabled(true)
        c.aibaCheck:SetAnchor(TOPRIGHT, c.aibaPill, BOTTOMRIGHT, 0, 10)
        c.aibaCheckLabel = T.Label(c, T.FONTS.tiny, T.COLORS.muted)
        c.aibaCheckLabel:SetText(L("APPLIED"))
        c.aibaCheckLabel:SetAnchor(RIGHT, c.aibaCheck, LEFT, -4, 0)
        c.aibaCheck:SetHandler("OnMouseUp", function(self, mouseButton, upInside)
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
local COMPARE_STATS = {
    { "maxHealth", "Max health" }, { "maxMagicka", "Max magicka" }, { "maxStamina", "Max stamina" },
    { "weaponDamage", "Weapon damage" }, { "spellDamage", "Spell damage" },
    { "weaponCritical", "Weapon crit" }, { "spellCritical", "Spell crit" },
    { "physPenetration", "Phys. penetration" }, { "spellPenetration", "Spell penetration" },
    { "healthRecovery", "Health recovery" }, { "magickaRecovery", "Magicka recovery" }, { "staminaRecovery", "Stamina recovery" },
    { "physResistance", "Physical resist" }, { "spellResistance", "Spell resist" }, { "critResistance", "Crit resistance" },
}

local function SignedNumber(value)
    return (value > 0 and "+" or value < 0 and "-" or "") .. Number(math.abs(value))
end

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
            r:SetMouseEnabled(true)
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
