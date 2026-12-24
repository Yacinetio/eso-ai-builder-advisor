AIBuildAdvisor = AIBuildAdvisor or {}
local ADDON = AIBuildAdvisor

-- Visual theme + small widget toolkit shared by all pages.
local T = {}
ADDON.Theme = T

T.COLORS = {
    window     = { 0.04, 0.04, 0.06, 0.97 },
    header     = { 0.09, 0.08, 0.07, 1.00 },
    sidebar    = { 0.07, 0.07, 0.09, 1.00 },
    card       = { 0.12, 0.12, 0.15, 0.95 },
    cardHover  = { 0.16, 0.16, 0.20, 0.95 },
    cardActive = { 0.22, 0.19, 0.11, 0.95 },
    border     = { 0.28, 0.25, 0.18, 0.90 },
    gold       = { 0.86, 0.73, 0.42, 1.00 },
    goldDark   = { 0.55, 0.45, 0.22, 1.00 },
    text       = { 0.93, 0.90, 0.83, 1.00 },
    muted      = { 0.62, 0.60, 0.56, 1.00 },
    dark       = { 0.08, 0.07, 0.05, 1.00 },
    ok         = { 0.40, 0.85, 0.45, 1.00 },
    warn       = { 1.00, 0.68, 0.25, 1.00 },
    bad        = { 1.00, 0.38, 0.35, 1.00 },
    info       = { 0.45, 0.70, 1.00, 1.00 },
    health     = { 0.78, 0.22, 0.22, 1.00 },
    magicka    = { 0.27, 0.47, 0.95, 1.00 },
    stamina    = { 0.33, 0.72, 0.33, 1.00 },
    overlay    = { 0.00, 0.00, 0.00, 0.75 },
    track      = { 0.20, 0.20, 0.24, 1.00 },
}

T.HEX = {
    gold = "DDBB6B", text = "EEE6D4", muted = "9E9A8F",
    ok = "66D973", warn = "FFAD40", bad = "FF6159", info = "73B3FF",
}

T.FONTS = {
    title    = "$(BOLD_FONT)|26|soft-shadow-thick",
    h1       = "$(BOLD_FONT)|22|soft-shadow-thin",
    h2       = "$(BOLD_FONT)|18|soft-shadow-thin",
    h3       = "$(BOLD_FONT)|16|soft-shadow-thin",
    body     = "$(MEDIUM_FONT)|16|soft-shadow-thin",
    small    = "$(MEDIUM_FONT)|14|soft-shadow-thin",
    tiny     = "$(MEDIUM_FONT)|12|soft-shadow-thin",
    button   = "$(BOLD_FONT)|16|soft-shadow-thin",
    big      = "$(BOLD_FONT)|30|soft-shadow-thick",
}

-- Accessibility: the base look is remembered so the options can be switched back.
-- Colors are updated in place because widget styles keep references to these tables.
T.BASE_FONTS = {}
for name, font in pairs(T.FONTS) do T.BASE_FONTS[name] = font end
T.BASE_COLORS, T.BASE_HEX = {}, {}
for name, color in pairs(T.COLORS) do T.BASE_COLORS[name] = { color[1], color[2], color[3], color[4] } end
for name, hex in pairs(T.HEX) do T.BASE_HEX[name] = hex end

T.HIGH_CONTRAST_COLORS = {
    window     = { 0.00, 0.00, 0.00, 1.00 },
    header     = { 0.00, 0.00, 0.00, 1.00 },
    sidebar    = { 0.00, 0.00, 0.00, 1.00 },
    card       = { 0.05, 0.05, 0.05, 1.00 },
    cardHover  = { 0.18, 0.18, 0.18, 1.00 },
    cardActive = { 0.25, 0.20, 0.00, 1.00 },
    border     = { 1.00, 1.00, 1.00, 1.00 },
    gold       = { 1.00, 0.88, 0.30, 1.00 },
    goldDark   = { 0.90, 0.78, 0.30, 1.00 },
    text       = { 1.00, 1.00, 1.00, 1.00 },
    muted      = { 0.85, 0.85, 0.85, 1.00 },
    ok         = { 0.30, 1.00, 0.40, 1.00 },
    warn       = { 1.00, 0.80, 0.20, 1.00 },
    bad        = { 1.00, 0.45, 0.40, 1.00 },
    info       = { 0.50, 0.80, 1.00, 1.00 },
    track      = { 0.30, 0.30, 0.30, 1.00 },
}
T.HIGH_CONTRAST_HEX = {
    gold = "FFE04D", text = "FFFFFF", muted = "D9D9D9",
    ok = "4DFF66", warn = "FFCC33", bad = "FF7366", info = "80CCFF",
}

-- fontPercent scales every font (100 = normal). Controls created afterwards use the new sizes,
-- so this must run before the UI is built (changing it in the settings needs a UI reload).
function T.ApplyAppearance(fontPercent, highContrast)
    local scale = (fontPercent or 100) / 100
    for name, base in pairs(T.BASE_FONTS) do
        T.FONTS[name] = (base:gsub("|(%d+)|", function(size)
            return "|" .. math.floor(tonumber(size) * scale + 0.5) .. "|"
        end, 1))
    end
    local colors = highContrast and T.HIGH_CONTRAST_COLORS or T.BASE_COLORS
    for name, base in pairs(T.BASE_COLORS) do
        local color = colors[name] or base
        for i = 1, 4 do T.COLORS[name][i] = color[i] end
    end
    local hex = highContrast and T.HIGH_CONTRAST_HEX or T.BASE_HEX
    for name, base in pairs(T.BASE_HEX) do T.HEX[name] = hex[name] or base end
end

T.ICONS = {
    logo      = "/esoui/art/mainmenu/menubar_champion_up.dds",
    advisor   = "/esoui/art/mainmenu/menubar_journal_up.dds",
    character = "/esoui/art/mainmenu/menubar_character_up.dds",
    gear      = "/esoui/art/mainmenu/menubar_inventory_up.dds",
    skills    = "/esoui/art/mainmenu/menubar_skills_up.dds",
    champion  = "/esoui/art/mainmenu/menubar_champion_up.dds",
    advice    = "/esoui/art/mainmenu/menubar_notifications_up.dds",
    compare   = "/esoui/art/mainmenu/menubar_collections_up.dds",
    builds    = "/esoui/art/mainmenu/menubar_journal_up.dds",
    versus    = "/esoui/art/mainmenu/menubar_group_up.dds",
    library   = "/esoui/art/mainmenu/menubar_guilds_up.dds",
    support   = "/esoui/art/mainmenu/menubar_mail_up.dds",
    reagents  = "/esoui/art/mainmenu/menubar_map_up.dds",
    crown     = "/esoui/art/mainmenu/menubar_crownstore_up.dds",
    dps        = "/esoui/art/lfg/lfg_icon_dps.dds",
    tank      = "/esoui/art/lfg/lfg_icon_tank.dds",
    healer    = "/esoui/art/lfg/lfg_icon_healer.dds",
    hybrid    = "/esoui/art/mainmenu/menubar_character_up.dds",
    checked   = "/esoui/art/cadwell/checkboxicon_checked.dds",
    unchecked = "/esoui/art/cadwell/checkboxicon_unchecked.dds",
    empty     = "/esoui/art/miscellaneous/help_icon.dds",
    slotEmpty = "/esoui/art/actionbar/abilityframe64_up.dds",
}

-- Suggestion categories: label, icon, accent color.
T.CATEGORIES = {
    gear       = { label = "Gear",       icon = "/esoui/art/inventory/inventory_tabicon_armor_up.dds" },
    sets       = { label = "Sets",       icon = "/esoui/art/collections/collections_tabicon_itemsets_up.dds" },
    traits     = { label = "Traits",     icon = "/esoui/art/crafting/smithing_tabicon_research_up.dds" },
    enchants   = { label = "Enchants",   icon = "/esoui/art/crafting/enchantment_tabicon_essence_up.dds" },
    skills     = { label = "Skills",     icon = "/esoui/art/mainmenu/menubar_skills_up.dds" },
    passives   = { label = "Passives",   icon = "/esoui/art/mainmenu/menubar_skills_up.dds" },
    subclass   = { label = "Subclass",   icon = "/esoui/art/mainmenu/menubar_skills_up.dds" },
    champion   = { label = "Champion",   icon = "/esoui/art/mainmenu/menubar_champion_up.dds" },
    attributes = { label = "Attributes", icon = "/esoui/art/mainmenu/menubar_character_up.dds" },
    mundus     = { label = "Mundus",     icon = "/esoui/art/icons/mapkey/mapkey_mundusstone.dds" },
    food       = { label = "Food",       icon = "/esoui/art/inventory/inventory_tabicon_consumables_up.dds" },
    rotation   = { label = "Rotation",   icon = "/esoui/art/mainmenu/menubar_skills_up.dds" },
    other      = { label = "Other",      icon = "/esoui/art/miscellaneous/help_icon.dds" },
}
T.CATEGORY_ORDER = { "gear", "sets", "traits", "enchants", "skills", "passives", "subclass",
    "champion", "attributes", "mundus", "food", "rotation", "other" }

T.PRIORITY = {
    high   = { label = "High impact",   color = "bad" },
    medium = { label = "Medium impact", color = "warn" },
    low    = { label = "Nice to have",  color = "ok" },
}

function T.Hex(colorName, text)
    return "|c" .. (T.HEX[colorName] or T.HEX.text) .. tostring(text) .. "|r"
end

function T.Unpack(color)
    return color[1], color[2], color[3], color[4] or 1
end

function T.Click()
    if SOUNDS and SOUNDS.DEFAULT_CLICK then PlaySound(SOUNDS.DEFAULT_CLICK) end
end

-- ---------------------------------------------------------------------------
-- Primitive factories
-- ---------------------------------------------------------------------------
local wm = WINDOW_MANAGER
local counter = 0
local function NextName(prefix)
    counter = counter + 1
    return "AIBA_" .. prefix .. counter
end

function T.Label(parent, font, color)
    local label = wm:CreateControl(NextName("Label"), parent, CT_LABEL)
    label:SetFont(font or T.FONTS.body)
    label:SetColor(T.Unpack(color or T.COLORS.text))
    label:SetHorizontalAlignment(TEXT_ALIGN_LEFT)
    label:SetVerticalAlignment(TEXT_ALIGN_TOP)
    return label
end

function T.Texture(parent, path, width, height)
    local texture = wm:CreateControl(NextName("Tex"), parent, CT_TEXTURE)
    if path then texture:SetTexture(path) end
    if width then texture:SetDimensions(width, height or width) end
    return texture
end

-- Invisible layout container.
function T.Container(parent)
    return wm:CreateControl(NextName("Box"), parent, CT_CONTROL)
end

-- Solid color rectangle (a texture without file renders as flat color).
function T.Rect(parent, color)
    local rect = wm:CreateControl(NextName("Rect"), parent, CT_TEXTURE)
    rect:SetColor(T.Unpack(color))
    return rect
end

function T.Panel(parent, center, edge)
    local panel = wm:CreateControl(NextName("Panel"), parent, CT_BACKDROP)
    panel:SetCenterColor(T.Unpack(center or T.COLORS.card))
    panel:SetEdgeTexture("", 1, 1, 1, 0)
    panel:SetEdgeColor(T.Unpack(edge or T.COLORS.border))
    return panel
end

function T.SetPanelColors(panel, center, edge)
    panel:SetCenterColor(T.Unpack(center))
    if edge then panel:SetEdgeColor(T.Unpack(edge)) end
end

-- In game, a fully transparent backdrop (sidebar tabs, ghost buttons) never receives the mouse; the
-- window under it gets the click instead. So every interactive control gets an invisible CT_CONTROL
-- hit area on top (the pattern the other working addons use for rows), and its mouse handlers live
-- there. Handlers receive the owner control.
function T.HitArea(control)
    if control.aibaHit then return control.aibaHit end
    local hit = wm:CreateControl(NextName("Hit"), control, CT_CONTROL)
    hit:SetAnchorFill(control)
    hit:SetMouseEnabled(true)
    control.aibaHit = hit
    return hit
end

function T.SetMouseHandler(control, event, fn)
    T.HitArea(control):SetHandler(event, fn and function(_, ...) return fn(control, ...) end)
end

-- The window and its modal draw at DT_HIGH/DL_OVERLAY, which hides the game's tooltips behind them.
-- Raise each tooltip and its top-level container above both.
function T.RaiseTooltips()
    for _, tooltip in ipairs({ ItemTooltip, InformationTooltip, AbilityTooltip, PopupTooltipTopLevel }) do
        local control = tooltip
        while control and control ~= GuiRoot do
            pcall(function()
                control:SetDrawTier(DT_HIGH)
                control:SetDrawLayer(DL_OVERLAY)
                control:SetDrawLevel(200)
            end)
            control = control.GetParent and control:GetParent() or nil
        end
    end
end

function T.Tooltip(control, textOrFn)
    T.SetMouseHandler(control, "OnMouseEnter", function(self)
        local text = type(textOrFn) == "function" and textOrFn() or textOrFn
        if text and text ~= "" then
            InitializeTooltip(InformationTooltip, self, BOTTOM, 0, -6)
            SetTooltipText(InformationTooltip, text)
        end
    end)
    T.SetMouseHandler(control, "OnMouseExit", function() ClearTooltip(InformationTooltip) end)
end

-- ---------------------------------------------------------------------------
-- Interactive widgets
-- ---------------------------------------------------------------------------
local BUTTON_STYLES = {
    primary   = { center = T.COLORS.gold,     hover = { 0.96, 0.83, 0.52, 1 }, edge = T.COLORS.goldDark, text = T.COLORS.dark },
    secondary = { center = T.COLORS.card,     hover = T.COLORS.cardHover,      edge = T.COLORS.gold,     text = T.COLORS.gold },
    ghost     = { center = { 0, 0, 0, 0 },    hover = T.COLORS.cardHover,      edge = { 0, 0, 0, 0 },    text = T.COLORS.text },
    danger    = { center = { 0.35, 0.12, 0.12, 1 }, hover = { 0.45, 0.16, 0.16, 1 }, edge = T.COLORS.bad, text = T.COLORS.text },
}

local function ApplyButtonVisual(button)
    local style = BUTTON_STYLES[button.aibaStyle] or BUTTON_STYLES.secondary
    local center = button.aibaHover and style.hover or style.center
    T.SetPanelColors(button, center, style.edge)
    button.aibaLabel:SetColor(T.Unpack(style.text))
    button:SetAlpha(button.aibaEnabled and 1 or 0.4)
end

-- A clickable panel button. Use T.ConfigureButton to change text/handler when reusing.
function T.Button(parent, text, width, height, style, onClick)
    local button = T.Panel(parent)
    button:SetDimensions(width, height or 34)
    button.aibaLabel = T.Label(button, T.FONTS.button)
    button.aibaLabel:SetAnchor(CENTER, button, CENTER, 0, 0)
    button.aibaEnabled = true
    T.SetMouseHandler(button, "OnMouseEnter", function(self)
        self.aibaHover = true
        ApplyButtonVisual(self)
        if self.aibaTooltip then
            InitializeTooltip(InformationTooltip, self, BOTTOM, 0, -6)
            SetTooltipText(InformationTooltip, self.aibaTooltip)
        end
    end)
    T.SetMouseHandler(button, "OnMouseExit", function(self)
        self.aibaHover = false
        ApplyButtonVisual(self)
        ClearTooltip(InformationTooltip)
    end)
    T.SetMouseHandler(button, "OnMouseUp", function(self, mouseButton, upInside)
        if upInside and mouseButton == MOUSE_BUTTON_INDEX_LEFT and self.aibaEnabled and self.aibaOnClick then
            T.Click()
            self.aibaOnClick(self)
        end
    end)
    T.ConfigureButton(button, text, style, onClick)
    return button
end

function T.ConfigureButton(button, text, style, onClick, enabled, tooltip)
    button.aibaLabel:SetText(text)
    button.aibaStyle = style or button.aibaStyle or "secondary"
    if onClick then button.aibaOnClick = onClick end
    button.aibaEnabled = enabled ~= false
    button.aibaTooltip = tooltip
    ApplyButtonVisual(button)
end

-- Selectable card/chip: highlighted when selected, hover feedback, click handler.
function T.Selectable(parent, onClick)
    local panel = T.Panel(parent)
    panel.aibaSelected = false
    local function refresh(self)
        if self.aibaSelected then
            T.SetPanelColors(self, T.COLORS.cardActive, T.COLORS.gold)
        elseif self.aibaHover then
            T.SetPanelColors(self, T.COLORS.cardHover, T.COLORS.goldDark)
        else
            T.SetPanelColors(self, T.COLORS.card, T.COLORS.border)
        end
    end
    panel.aibaRefresh = refresh
    T.SetMouseHandler(panel, "OnMouseEnter", function(self) self.aibaHover = true; refresh(self) end)
    T.SetMouseHandler(panel, "OnMouseExit", function(self) self.aibaHover = false; refresh(self) end)
    T.SetMouseHandler(panel, "OnMouseUp", function(self, mouseButton, upInside)
        if upInside and mouseButton == MOUSE_BUTTON_INDEX_LEFT and self.aibaOnClick then
            T.Click()
            self.aibaOnClick(self)
        end
    end)
    panel.aibaOnClick = onClick
    refresh(panel)
    return panel
end

function T.SetSelected(selectable, selected)
    selectable.aibaSelected = selected and true or false
    selectable.aibaRefresh(selectable)
end

-- Text input in a dark panel. The edit control is box.aibaEdit; multiLine boxes wrap and scroll.
function T.EditBox(parent, width, height, multiLine, maxChars)
    local box = T.Panel(parent, T.COLORS.track, T.COLORS.border)
    box:SetDimensions(width, height)
    -- Clicking the padding focuses the edit (the edit, created after, sits above this hit area).
    T.SetMouseHandler(box, "OnMouseDown", function(self) self.aibaEdit:TakeFocus() end)
    local edit = wm:CreateControlFromVirtual(NextName("Edit"), box, "ZO_DefaultEditForBackdrop")
    edit:SetMouseEnabled(true)
    edit:SetEditEnabled(true)
    edit:SetHandler("OnEscape", function(self) self:LoseFocus() end)
    edit:SetFont(T.FONTS.body)
    edit:SetColor(T.Unpack(T.COLORS.text))
    edit:SetMaxInputChars(maxChars or 100)
    if multiLine then edit:SetMultiLine(true) end
    box.aibaEdit = edit
    return box
end

-- Horizontal bar with a fill ratio and centered caption.
function T.ProgressBar(parent, width, height)
    local bar = T.Panel(parent, T.COLORS.track, { 0, 0, 0, 0.6 })
    bar:SetDimensions(width, height or 18)
    bar.aibaFill = T.Rect(bar, T.COLORS.gold)
    bar.aibaFill:SetAnchor(TOPLEFT, bar, TOPLEFT, 1, 1)
    bar.aibaCaption = T.Label(bar, T.FONTS.tiny)
    bar.aibaCaption:SetAnchor(CENTER, bar, CENTER, 0, 0)
    return bar
end

function T.SetProgress(bar, ratio, color, caption)
    ratio = math.max(0, math.min(1, ratio or 0))
    local width, height = bar:GetDimensions()
    bar.aibaFill:SetDimensions(math.max(1, (width - 2) * ratio), height - 2)
    bar.aibaFill:SetHidden(ratio <= 0)
    bar.aibaFill:SetColor(T.Unpack(color or T.COLORS.gold))
    bar.aibaCaption:SetText(caption or "")
end

-- Pill/badge with automatic width.
function T.Pill(parent)
    local pill = T.Panel(parent, T.COLORS.card, T.COLORS.border)
    pill.aibaLabel = T.Label(pill, T.FONTS.tiny)
    pill.aibaLabel:SetAnchor(CENTER, pill, CENTER, 0, 0)
    return pill
end

function T.SetPill(pill, text, color)
    pill.aibaLabel:SetText(zo_strupper(text))
    local c = color or T.COLORS.muted
    pill.aibaLabel:SetColor(T.Unpack(c))
    pill:SetEdgeColor(c[1], c[2], c[3], 0.8)
    pill:SetCenterColor(c[1] * 0.18, c[2] * 0.18, c[3] * 0.18, 0.95)
    pill:SetDimensions(pill.aibaLabel:GetTextWidth() + 18, 22)
end

-- ---------------------------------------------------------------------------
-- Canvas: keyed widget reuse for pages that are re-rendered often.
-- Controls can't be destroyed in ESO, so each widget is created once per key and
-- hidden/reshown on every render.
-- ---------------------------------------------------------------------------
local Canvas = {}
Canvas.__index = Canvas

function T.NewCanvas(parent, width)
    return setmetatable({ parent = parent, width = width, widgets = {}, y = 0 }, Canvas)
end

function Canvas:Begin()
    for _, widget in pairs(self.widgets) do widget:SetHidden(true) end
    self.y = 0
end

function Canvas:Get(key, factory)
    local widget = self.widgets[key]
    if not widget then
        widget = factory(self.parent)
        self.widgets[key] = widget
    end
    widget:SetHidden(false)
    widget:ClearAnchors()
    return widget
end

function Canvas:Place(widget, x, y)
    widget:SetAnchor(TOPLEFT, self.parent, TOPLEFT, x or 0, y or self.y)
end

function Canvas:Space(amount)
    self.y = self.y + amount
end

-- Wrapped text block; returns its height and advances the cursor.
function Canvas:Text(key, text, font, color, x, width)
    local label = self:Get(key, function(p) return T.Label(p) end)
    label:SetFont(font or T.FONTS.body)
    label:SetColor(T.Unpack(color or T.COLORS.text))
    label:SetWidth(width or (self.width - (x or 0)))
    label:SetText(text or "")
    self:Place(label, x or 0, self.y)
    local height = label:GetTextHeight()
    self.y = self.y + height
    return height, label
end

-- Section title with a gold underline.
function Canvas:Section(key, title, subtitle)
    self:Space(6)
    local label = self:Get(key .. "_t", function(p) return T.Label(p, T.FONTS.h2, T.COLORS.gold) end)
    label:SetText(zo_strupper(title))
    self:Place(label, 0, self.y)
    if subtitle then
        local sub = self:Get(key .. "_s", function(p) return T.Label(p, T.FONTS.small, T.COLORS.muted) end)
        sub:SetText(subtitle)
        sub:SetAnchor(BOTTOMLEFT, label, BOTTOMRIGHT, 12, -1)
    end
    self.y = self.y + 26
    local line = self:Get(key .. "_l", function(p) return T.Rect(p, T.COLORS.goldDark) end)
    line:SetDimensions(self.width, 1)
    self:Place(line, 0, self.y)
    self.y = self.y + 12
end

function Canvas:Finish()
    self.parent:SetHeight(self.y + 20)
    return self.y
end
