AIBuildAdvisor = AIBuildAdvisor or {}
local ADDON = AIBuildAdvisor
local T = ADDON.Theme

local Pages = {}
ADDON.Pages = Pages

Pages.ORDER = { "advisor", "character", "gear", "skills", "champion", "advice" }
Pages.filter = "all"
Pages.hideDone = false

local function UI() return ADDON.UI end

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
    return { label = "Refresh", style = "ghost", onClick = function() UI().Refresh(); UI().Toast("Build data refreshed.", "ok") end }
end

-- ---------------------------------------------------------------------------
-- Page: Advisor (wizard)
-- ---------------------------------------------------------------------------
local function RenderAdvisor(canvas)
    local prefs = ADDON.sv.preferences
    local status = ADDON.GetStatus()
    local connected = ADDON.IsConnected()

    StepHeader(canvas, "s1", 1, "Connect your AI", connected and T.Hex("ok", "Ready") or T.Hex("warn", "Action needed"))
    if not status then
        InfoCard(canvas, "conn", {
            icon = T.ICONS.advice, iconColor = T.COLORS.bad, title = "Companion app not detected",
            body = "Start the AI Build Advisor companion on your PC, then type /reloadui. The companion signs you in to your AI provider and analyzes your build.",
            button = { label = "Reload UI", style = "secondary", onClick = function() ReloadUI("ingame") end },
        })
    elseif connected then
        InfoCard(canvas, "conn", {
            icon = T.ICONS.advice, iconColor = T.COLORS.ok, title = "Connected to " .. tostring(status.provider or "AI"),
            body = "Model: " .. tostring(status.model or "default") .. (status.companionRunning and "" or
                "\n" .. T.Hex("warn", "The companion was stopped at your last reload. Start it before analyzing.")),
        })
    else
        InfoCard(canvas, "conn", {
            icon = T.ICONS.advice, iconColor = T.COLORS.warn, title = "Sign in to your AI provider",
            body = "A browser page opens so you can sign in. Your key stays on your PC; requests are billed to your own provider account. Type /reloadui after signing in.",
            button = { label = "Connect AI", style = "primary", onClick = ADDON.ConnectAI },
        })
    end

    StepHeader(canvas, "s2", 2, "Choose your goal", "What should your build excel at?")
    CardChoiceRow(canvas, "goal", ADDON.GOALS, 138,
        function(item) return prefs.goal == item.id end,
        function(item) prefs.goal = item.id; UI().Refresh() end)

    StepHeader(canvas, "s3", 3, "Where will you play?", "Content changes the best choices")
    ChipRow(canvas, "content", ADDON.CONTENT,
        function(item) return prefs.content == item.id end,
        function(item) prefs.content = item.id; UI().Refresh() end)

    StepHeader(canvas, "s4", 4, "How much can change?", "The AI will respect this strictly")
    CardChoiceRow(canvas, "change", ADDON.CHANGE_LEVELS, 112,
        function(item) return prefs.changeLevel == item.id end,
        function(item) prefs.changeLevel = item.id; UI().Refresh() end,
        DecorateLevel)

    StepHeader(canvas, "s5", 5, "Analyze", nil)
    local goal = ADDON.FindById(ADDON.GOALS, prefs.goal)
    local content = ADDON.FindById(ADDON.CONTENT, prefs.content)
    local change = ADDON.FindById(ADDON.CHANGE_LEVELS, prefs.changeLevel)
    InfoCard(canvas, "go", {
        icon = T.ICONS[goal.icon], title = string.format("%s build for %s", goal.label, content.label),
        body = "Change level: " .. T.Hex("gold", change.label) .. "\nYour gear, sets, skills, passives, champion points, attributes and stats will be sent to the AI.",
        center = T.COLORS.cardActive, edge = T.COLORS.gold,
        button = {
            label = "Analyze my build", style = "primary",
            onClick = function()
                local warning = connected and "" or "\n\n" .. T.Hex("warn", "You are not connected yet - the analysis will fail until you connect.")
                UI().Confirm("Send your build?",
                    "Your UI will reload for a few seconds so the companion app can read your build. Results appear in the AI Advice tab." .. warning,
                    "Send build", ADDON.SubmitAnalysis)
            end,
        },
        button2 = { label = "Review my build", style = "secondary", onClick = function() UI().ShowPage("character") end },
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
        body = string.format("%s %s  -  Level %s  -  %s CP\n%s", tostring(character.race), tostring(character.class),
            tostring(character.level), Number(character.championPoints), tostring(character.server or "")),
        center = T.COLORS.cardActive, edge = T.COLORS.gold,
    })

    canvas:Section("attr", "Attributes", attributes.unspent and attributes.unspent > 0 and
        T.Hex("warn", attributes.unspent .. " unspent point(s)!") or nil)
    local bars = {
        { "Health", attributes.health, T.COLORS.health, stats.maxHealth },
        { "Magicka", attributes.magicka, T.COLORS.magicka, stats.maxMagicka },
        { "Stamina", attributes.stamina, T.COLORS.stamina, stats.maxStamina },
    }
    for i, entry in ipairs(bars) do
        local _, label = canvas:Text("attrL" .. i, entry[1], T.FONTS.h3, T.COLORS.text, 0, 120)
        canvas.y = canvas.y - label:GetTextHeight()
        local bar = canvas:Get("attrB" .. i, function(p) return T.ProgressBar(p, W - 260, 20) end)
        canvas:Place(bar, 120, canvas.y + 1)
        T.SetProgress(bar, (entry[2] or 0) / 64, entry[3], tostring(entry[2] or 0) .. " / 64 points")
        local _, max = canvas:Text("attrM" .. i, Number(entry[4]) .. " max", T.FONTS.small, T.COLORS.muted, W - 125, 125)
        max:SetHorizontalAlignment(TEXT_ALIGN_RIGHT)
        canvas.y = canvas.y + 12
    end

    canvas:Section("stats", "Combat stats", "Hover for details")
    local colW = (W - 24) / 3
    local h1 = StatCard(canvas, "offense", "Offense", {
        { "Weapon damage", Number(stats.weaponDamage) },
        { "Spell damage", Number(stats.spellDamage) },
        { "Weapon crit", Number(stats.weaponCritical), "Critical rating (not %)" },
        { "Spell crit", Number(stats.spellCritical), "Critical rating (not %)" },
        { "Phys. penetration", Number(stats.physPenetration) },
        { "Spell penetration", Number(stats.spellPenetration) },
    }, 0, colW, T.COLORS.bad)
    local h2 = StatCard(canvas, "resources", "Resources", {
        { "Max health", Number(stats.maxHealth) },
        { "Max magicka", Number(stats.maxMagicka) },
        { "Max stamina", Number(stats.maxStamina) },
        { "Health recovery", Number(stats.healthRecovery) },
        { "Magicka recovery", Number(stats.magickaRecovery) },
        { "Stamina recovery", Number(stats.staminaRecovery) },
    }, colW + 12, colW, T.COLORS.info)
    local h3 = StatCard(canvas, "defense", "Defense", {
        { "Physical resist", Number(stats.physResistance) },
        { "Spell resist", Number(stats.spellResistance) },
        { "Crit resistance", Number(stats.critResistance) },
    }, (colW + 12) * 2, colW, T.COLORS.ok)
    canvas.y = canvas.y + math.max(h1, h2, h3) + 12

    canvas:Section("buffs", "Long-lasting buffs", "Mundus, food, passives")
    local buffs = {}
    for _, buff in ipairs(C.CollectBuffs()) do
        if buff.permanent or (buff.remainingSeconds or 0) > 600 then
            buffs[#buffs + 1] = { label = buff.name }
        end
        if #buffs >= 24 then break end
    end
    if #buffs == 0 then
        canvas:Text("noBuffs", "No long-lasting buffs. Consider food/drink and a mundus stone!", T.FONTS.body, T.COLORS.warn)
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

    canvas:Section("sets", "Sets", #sets .. " equipped")
    if #sets == 0 then
        canvas:Text("noSets", "No set items equipped.", T.FONTS.body, T.COLORS.muted)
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
        T.SetPill(row.aibaPill, complete and "Complete" or "Partial", complete and T.COLORS.ok or T.COLORS.warn)
        canvas.y = canvas.y + 50
    end

    canvas:Section("gear", "Equipped items", "Hover an item for its tooltip")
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
        card.aibaSlot:SetText(zo_strupper(ADDON.Collector.SLOT_LABELS[item.slot] or item.slot))
        card.aibaName:SetText(item.name or "?")
        card.aibaName:SetColor(T.Unpack(quality))
        card.aibaName:SetWidth(colW - 92)
        local details = { item.trait or "No trait" }
        if item.set then details[#details + 1] = item.set end
        card.aibaDetail:SetText(table.concat(details, "  -  "))
        card.aibaDetail:SetWidth(colW - 92)
    end
    canvas.y = canvas.y + math.ceil(#gear / 2) * (cardH + 10)
    if #gear == 0 then canvas:Text("noGear", "Nothing equipped.", T.FONTS.body, T.COLORS.muted) end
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
        slot.aibaName:SetText(entry and entry.name or "Empty")
        slot.aibaName:SetColor(T.Unpack(entry and (isUltimate and T.COLORS.gold or T.COLORS.text) or T.COLORS.muted))
    end
    canvas.y = canvas.y + 106
end

local function RenderSkills(canvas)
    local C = ADDON.Collector
    local bars = C.CollectSkillBars(true)
    canvas:Section("bars", "Action bars", "Hover a skill for details")
    RenderBar(canvas, "front", "FRONT BAR", bars.front)
    RenderBar(canvas, "back", "BACK BAR", bars.back)

    canvas:Section("lines", "Skill lines & passives", "Only lines with purchased skills")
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
        T.SetPill(card.aibaRank, "Rank " .. tostring(line.rank), T.COLORS.gold)
        card.aibaPassives:SetWidth(canvas.width - 32)
        card.aibaPassives:SetText(#names > 0 and table.concat(names, "  -  ") or "No passives purchased")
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
        icon = T.ICONS.champion, title = Number(champion.total) .. " Champion Points",
        body = #champion.slotted .. " / 12 slottable stars equipped. Hover a star for its points.",
    })
    canvas:Section("slotted", "Slotted stars")
    local colW = (canvas.width - 24) / 3
    local maxHeight = 0
    for d, discipline in ipairs(DISCIPLINES) do
        local rows = {}
        for _, star in ipairs(champion.slotted) do
            if star.discipline == discipline.id then
                rows[#rows + 1] = { star.name or "?", star.points and tostring(star.points) or "", "Points invested: " .. tostring(star.points or "?") }
            end
        end
        for _ = #rows + 1, 4 do rows[#rows + 1] = { T.Hex("muted", "Empty slot"), "" } end
        local height = StatCard(canvas, "disc" .. d, discipline.id, rows, (d - 1) * (colW + 12), colW, discipline.color)
        maxHeight = math.max(maxHeight, height)
    end
    canvas.y = canvas.y + maxHeight + 12
end

-- ---------------------------------------------------------------------------
-- Page: AI Advice
-- ---------------------------------------------------------------------------
local function SuggestionCard(canvas, key, suggestion, index, requestId)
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
        c.aibaCheckLabel:SetText("APPLIED")
        c.aibaCheckLabel:SetAnchor(RIGHT, c.aibaCheck, LEFT, -4, 0)
        c.aibaCheck:SetHandler("OnMouseUp", function(self, mouseButton, upInside)
            if upInside and mouseButton == MOUSE_BUTTON_INDEX_LEFT then
                T.Click()
                ADDON.SetSuggestionDone(self.aibaRequestId, self.aibaIndex, not ADDON.IsSuggestionDone(self.aibaRequestId, self.aibaIndex))
                UI().Refresh()
            end
        end)
        T.Tooltip(c.aibaCheck, "Mark this suggestion as applied")
        c.aibaCurrentTag = T.Label(c, T.FONTS.tiny, T.COLORS.muted)
        c.aibaCurrentTag:SetText("CURRENT")
        c.aibaCurrent = T.Label(c, T.FONTS.body, T.COLORS.muted)
        c.aibaRecTag = T.Label(c, T.FONTS.tiny, T.COLORS.ok)
        c.aibaRecTag:SetText("CHANGE TO")
        c.aibaRec = T.Label(c, T.FONTS.h3, T.COLORS.text)
        c.aibaReason = T.Label(c, T.FONTS.small, T.COLORS.muted)
        return c
    end)

    local category = T.CATEGORIES[suggestion.category] or T.CATEGORIES.other
    local priority = T.PRIORITY[suggestion.priority] or T.PRIORITY.medium
    local priorityColor = T.COLORS[priority.color]
    local done = ADDON.IsSuggestionDone(requestId, index)

    card.aibaStripe:SetColor(T.Unpack(priorityColor))
    card.aibaIcon:SetTexture(category.icon)
    card.aibaIcon:SetColor(T.Unpack(T.COLORS.gold))
    T.SetPill(card.aibaPill, priority.label, priorityColor)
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
    card.aibaMeta:SetText(zo_strupper(category.label) .. "  -  SUGGESTION " .. index)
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
    y = y + 2 + card.aibaReason:GetTextHeight() + 16

    local height = math.max(y, 96)
    card:SetDimensions(W, height)
    card:SetAlpha(done and 0.5 or 1)
    canvas:Place(card, 0, canvas.y)
    canvas.y = canvas.y + height + 10
end

local function RenderAdviceResults(canvas, response)
    local suggestions = response.suggestions or {}
    local requestId = response.requestId
    local doneCount = 0
    for i = 1, #suggestions do
        if ADDON.IsSuggestionDone(requestId, i) then doneCount = doneCount + 1 end
    end

    local request = ADDON.GetPendingRequest()
    local prefs = request and request.preferences or {}
    local goal = ADDON.FindById(ADDON.GOALS, prefs.goal)
    InfoCard(canvas, "summary", {
        icon = T.ICONS[goal.icon], title = response.archetype and tostring(response.archetype) or "Build analysis",
        body = tostring(response.summary or ""),
        center = T.COLORS.cardActive, edge = T.COLORS.gold,
    })
    local progress = canvas:Get("progress", function(p) return T.ProgressBar(p, canvas.width, 20) end)
    canvas:Place(progress, 0, canvas.y - 4)
    T.SetProgress(progress, #suggestions > 0 and doneCount / #suggestions or 0, T.COLORS.ok,
        string.format("%d of %d suggestions applied", doneCount, #suggestions))
    canvas.y = canvas.y + 26

    if type(response.warnings) == "table" and #response.warnings > 0 then
        local lines = {}
        for _, warning in ipairs(response.warnings) do lines[#lines + 1] = "-  " .. tostring(warning) end
        InfoCard(canvas, "warnings", {
            icon = T.ICONS.empty, iconColor = T.COLORS.warn, title = "Things to double-check",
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
    local chips = { { id = "all", label = "All  " .. #suggestions } }
    for _, cat in ipairs(T.CATEGORY_ORDER) do
        if counts[cat] then chips[#chips + 1] = { id = cat, label = T.CATEGORIES[cat].label .. "  " .. counts[cat] } end
    end
    chips[#chips + 1] = { id = "__hideDone", label = Pages.hideDone and "Show applied" or "Hide applied" }

    canvas:Section("filters", "Recommendations", "Filter by category")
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
            SuggestionCard(canvas, "sug" .. index, suggestion, index, requestId)
        end
    end
    if shown == 0 then
        canvas:Text("noneShown", "Nothing to show with the current filter.", T.FONTS.body, T.COLORS.muted)
    end
    canvas:Space(8)
    canvas:Text("model", T.Hex("muted", "Generated by " .. tostring(response.provider or "AI") .. " / " ..
        tostring(response.model or "?") .. ". AI advice can be wrong - verify before spending gold or transmutes."),
        T.FONTS.tiny, T.COLORS.muted)

    ADDON.MarkResponseSeen(response)
end

local function RenderAdvice(canvas)
    local state = ADDON.GetRequestState()
    if state == "none" then
        EmptyState(canvas, "empty", T.ICONS.advice, "No analysis yet",
            "Pick your goal and how much you accept to change in the Advisor tab, then press Analyze my build.",
            { label = "Go to Advisor", onClick = function() UI().ShowPage("advisor") end })
    elseif state == "waiting" or state == "analyzing" then
        EmptyState(canvas, "wait", T.ICONS.advice, state == "analyzing" and "The AI is analyzing your build..." or "Waiting for the companion...",
            "This usually takes 10-60 seconds. The companion app shows when it's done - then press Check for results (reloads the UI).",
            { label = "Check for results", onClick = ADDON.ReloadForResults })
    elseif state == "error" then
        local response = ADDON.GetMatchingResponse()
        InfoCard(canvas, "error", {
            icon = T.ICONS.advice, iconColor = T.COLORS.bad, title = "The analysis failed", titleColor = T.COLORS.bad,
            body = tostring(response and response.error or "Unknown error"), edge = T.COLORS.bad,
            button = { label = "Back to Advisor", onClick = function() UI().ShowPage("advisor") end },
            button2 = { label = "Check again", style = "secondary", onClick = ADDON.ReloadForResults },
        })
    else
        RenderAdviceResults(canvas, ADDON.GetMatchingResponse())
    end
end

-- ---------------------------------------------------------------------------
-- Page definitions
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
    advice = {
        title = "AI Advice", subtitle = "Personalized recommendations for your goal",
        icon = T.ICONS.advice, render = RenderAdvice,
        badge = function()
            if ADDON.HasUnseenResults() then return { text = "New", color = T.COLORS.ok } end
            local state = ADDON.GetRequestState()
            if state == "waiting" or state == "analyzing" then return { text = "Wait", color = T.COLORS.warn } end
            if state == "error" then return { text = "Error", color = T.COLORS.bad } end
            return nil
        end,
        action = function()
            local state = ADDON.GetRequestState()
            if state == "waiting" or state == "analyzing" or state == "error" then
                return { label = "Check for results", style = "primary", onClick = ADDON.ReloadForResults,
                    tooltip = "Reloads the UI to load the latest results from the companion." }
            elseif state == "done" then
                return { label = "New analysis", style = "secondary", onClick = function() UI().ShowPage("advisor") end }
            end
            return nil
        end,
    },
}
