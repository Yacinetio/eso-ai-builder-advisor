AIBuildAdvisor = AIBuildAdvisor or {}
local ADDON = AIBuildAdvisor
local T = ADDON.Theme

local UI = {}
ADDON.UI = UI

local WIDTH, HEIGHT = 980, 700
local HEADER_H = 76
local SIDEBAR_W = 220
local PAD = 24
local PAGE_HEADER_H = 64
local FOOTER_H = 40
local CONTENT_W = WIDTH - SIDEBAR_W - PAD * 2
local CANVAS_W = CONTENT_W - 22 -- room for the scrollbar

UI.CANVAS_WIDTH = CANVAS_W
UI.pages = {}
UI.navButtons = {}
UI.currentPage = nil

local wm = WINDOW_MANAGER

-- ---------------------------------------------------------------------------
-- Header
-- ---------------------------------------------------------------------------
local function CreateHeader(win)
    local header = T.Panel(win, T.COLORS.header, { 0, 0, 0, 0 })
    header:SetAnchor(TOPLEFT, win, TOPLEFT, 1, 1)
    header:SetAnchor(TOPRIGHT, win, TOPRIGHT, -1, 1)
    header:SetHeight(HEADER_H)

    local accent = T.Rect(header, T.COLORS.gold)
    accent:SetAnchor(BOTTOMLEFT, header, BOTTOMLEFT, 0, 0)
    accent:SetAnchor(BOTTOMRIGHT, header, BOTTOMRIGHT, 0, 0)
    accent:SetHeight(2)
    if accent.SetGradientColors then
        accent:SetGradientColors(ORIENTATION_HORIZONTAL, 0.86, 0.73, 0.42, 1, 0.86, 0.73, 0.42, 0)
    end

    local logo = T.Texture(header, T.ICONS.logo, 52)
    logo:SetColor(T.Unpack(T.COLORS.gold))
    logo:SetAnchor(LEFT, header, LEFT, 16, 0)

    local title = T.Label(header, T.FONTS.title, T.COLORS.gold)
    title:SetText(ADDON.displayName)
    title:SetAnchor(TOPLEFT, logo, TOPRIGHT, 12, 2)

    local subtitle = T.Label(header, T.FONTS.small, T.COLORS.muted)
    subtitle:SetText(ADDON.L("Your personal ESO theorycrafter, powered by AI"))
    subtitle:SetAnchor(TOPLEFT, title, BOTTOMLEFT, 0, 0)

    local close = wm:CreateControlFromVirtual("AIBA_WindowClose", header, "ZO_CloseButton")
    close:SetAnchor(TOPRIGHT, header, TOPRIGHT, -12, 12)
    close:SetHandler("OnClicked", function() UI.Close() end)

    -- Show / hide the floating launcher icon (same as /aiba launcher).
    UI.launcherToggle = T.Button(header, "", 112, 32, "ghost", function() UI.ToggleLauncher() end)
    UI.launcherToggle:SetAnchor(RIGHT, header, RIGHT, -56, 0)

    -- Connection badge: colored dot + provider text.
    UI.connectionPill = T.Panel(header, T.COLORS.card, T.COLORS.border)
    UI.connectionPill:SetAnchor(RIGHT, UI.launcherToggle, LEFT, -10, 0)
    UI.connectionPill:SetHeight(32)
    UI.connectionDot = T.Rect(UI.connectionPill, T.COLORS.bad)
    UI.connectionDot:SetDimensions(10, 10)
    UI.connectionDot:SetAnchor(LEFT, UI.connectionPill, LEFT, 12, 0)
    UI.connectionText = T.Label(UI.connectionPill, T.FONTS.small)
    UI.connectionText:SetAnchor(LEFT, UI.connectionDot, RIGHT, 8, -1)
    T.Tooltip(UI.connectionPill, function()
        local L = ADDON.L
        local status = ADDON.GetStatus()
        if not status then return L("Companion app not detected. Start it, then /reloadui.") end
        local lines = { status.connected and L("Connected") or L("Not connected") }
        if status.model then lines[#lines + 1] = L("Model: %s", tostring(status.model)) end
        if status.companionVersion then lines[#lines + 1] = L("Companion v%s", tostring(status.companionVersion)) end
        if status.companionRunning == false then lines[#lines + 1] = L("The companion is stopped.") end
        local lastSeen = ADDON.GetLastSeenText()
        if lastSeen then lines[#lines + 1] = lastSeen end
        return table.concat(lines, "\n")
    end)
end

function UI.RefreshConnection()
    local L = ADDON.L
    local status = ADDON.GetStatus()
    local color, text
    if not status then
        color, text = T.COLORS.bad, L("Companion offline")
    elseif status.connected then
        color, text = T.COLORS.ok, L("Connected - %s", tostring(status.provider or "AI"))
    else
        color, text = T.COLORS.warn, L("Not connected")
    end
    UI.connectionDot:SetColor(T.Unpack(color))
    UI.connectionText:SetText(text)
    UI.connectionText:SetColor(T.Unpack(color))
    UI.connectionPill:SetWidth(UI.connectionText:GetTextWidth() + 44)
end

-- ---------------------------------------------------------------------------
-- Sidebar navigation
-- ---------------------------------------------------------------------------
local function CreateNavButton(sidebar, pageId, def, index)
    local button = T.Panel(sidebar, { 0, 0, 0, 0 }, { 0, 0, 0, 0 })
    button:SetDimensions(SIDEBAR_W - 24, 42)
    button:SetAnchor(TOPLEFT, sidebar, TOPLEFT, 12, 10 + (index - 1) * 46)

    button.stripe = T.Rect(button, T.COLORS.gold)
    button.stripe:SetDimensions(3, 42)
    button.stripe:SetAnchor(LEFT, button, LEFT, 0, 0)

    button.icon = T.Texture(button, def.icon, 32)
    button.icon:SetAnchor(LEFT, button, LEFT, 14, 0)

    button.label = T.Label(button, T.FONTS.h3)
    button.label:SetText(ADDON.L(def.navLabel or def.title))
    button.label:SetAnchor(LEFT, button.icon, RIGHT, 10, -1)

    button.badge = T.Pill(button)
    button.badge:SetAnchor(RIGHT, button, RIGHT, -10, 0)
    button.badge:SetHidden(true)

    local function refresh(self)
        local active = UI.currentPage == pageId
        if active then
            T.SetPanelColors(self, T.COLORS.cardActive, { 0, 0, 0, 0 })
        elseif self.hover then
            T.SetPanelColors(self, T.COLORS.cardHover, { 0, 0, 0, 0 })
        else
            T.SetPanelColors(self, { 0, 0, 0, 0 }, { 0, 0, 0, 0 })
        end
        self.stripe:SetHidden(not active)
        self.icon:SetColor(T.Unpack(active and T.COLORS.gold or T.COLORS.muted))
        self.label:SetColor(T.Unpack(active and T.COLORS.gold or T.COLORS.text))
    end
    button.aibaRefresh = refresh
    T.SetMouseHandler(button, "OnMouseEnter", function(self) self.hover = true; refresh(self) end)
    T.SetMouseHandler(button, "OnMouseExit", function(self) self.hover = false; refresh(self) end)
    T.SetMouseHandler(button, "OnMouseUp", function(_, mouseButton, upInside)
        if upInside and mouseButton == MOUSE_BUTTON_INDEX_LEFT then
            T.Click()
            UI.ShowPage(pageId)
        end
    end)
    return button
end

local function CreateSidebar(win)
    local sidebar = T.Panel(win, T.COLORS.sidebar, { 0, 0, 0, 0 })
    sidebar:SetAnchor(TOPLEFT, win, TOPLEFT, 1, HEADER_H + 1)
    sidebar:SetAnchor(BOTTOMLEFT, win, BOTTOMLEFT, 1, -1)
    sidebar:SetWidth(SIDEBAR_W)

    local divider = T.Rect(sidebar, T.COLORS.border)
    divider:SetAnchor(TOPRIGHT, sidebar, TOPRIGHT, 0, 0)
    divider:SetAnchor(BOTTOMRIGHT, sidebar, BOTTOMRIGHT, 0, 0)
    divider:SetWidth(1)

    for index, pageId in ipairs(ADDON.Pages.ORDER) do
        UI.navButtons[pageId] = CreateNavButton(sidebar, pageId, ADDON.Pages.DEFS[pageId], index)
    end

    local version = T.Label(sidebar, T.FONTS.tiny, T.COLORS.muted)
    version:SetText(ADDON.L("v%s  -  /aiba for commands", ADDON.version))
    version:SetAnchor(BOTTOMLEFT, sidebar, BOTTOMLEFT, 16, -12)

    UI.sidebarConnect = T.Button(sidebar, ADDON.L("Connect AI"), SIDEBAR_W - 32, 34, "secondary", ADDON.ConnectAI)
    UI.sidebarConnect:SetAnchor(BOTTOMLEFT, version, TOPLEFT, 0, -10)
end

function UI.RefreshNav()
    for pageId, button in pairs(UI.navButtons) do
        button:aibaRefresh()
        local badge = ADDON.Pages.DEFS[pageId].badge and ADDON.Pages.DEFS[pageId].badge()
        if badge then
            T.SetPill(button.badge, badge.text, badge.color)
            button.badge:SetHidden(false)
        else
            button.badge:SetHidden(true)
        end
    end
    local connected = ADDON.IsConnected()
    T.ConfigureButton(UI.sidebarConnect, connected and ADDON.L("Reconnect AI") or ADDON.L("Connect AI"),
        connected and "ghost" or "primary", nil, true,
        ADDON.L("Opens the sign-in page of your AI provider in your browser."))
end

-- ---------------------------------------------------------------------------
-- Content area: page header + one scroll container per page
-- ---------------------------------------------------------------------------
local function CreateContent(win)
    local content = wm:CreateControl("AIBA_Content", win, CT_CONTROL)
    content:SetAnchor(TOPLEFT, win, TOPLEFT, SIDEBAR_W + PAD, HEADER_H + 12)
    content:SetAnchor(BOTTOMRIGHT, win, BOTTOMRIGHT, -PAD, -FOOTER_H)
    UI.content = content

    UI.pageIcon = T.Texture(content, nil, 40)
    UI.pageIcon:SetColor(T.Unpack(T.COLORS.gold))
    UI.pageIcon:SetAnchor(TOPLEFT, content, TOPLEFT, 0, 4)
    UI.pageTitle = T.Label(content, T.FONTS.h1, T.COLORS.text)
    UI.pageTitle:SetAnchor(TOPLEFT, UI.pageIcon, TOPRIGHT, 12, -2)
    UI.pageSubtitle = T.Label(content, T.FONTS.small, T.COLORS.muted)
    UI.pageSubtitle:SetAnchor(TOPLEFT, UI.pageTitle, BOTTOMLEFT, 0, 2)

    UI.pageAction = T.Button(content, "", 170, 34, "secondary")
    UI.pageAction:SetAnchor(TOPRIGHT, content, TOPRIGHT, 0, 6)
    UI.pageAction:SetHidden(true)

    for _, pageId in ipairs(ADDON.Pages.ORDER) do
        local scroll = wm:CreateControlFromVirtual("AIBA_Scroll_" .. pageId, content, "ZO_ScrollContainer")
        scroll:SetAnchor(TOPLEFT, content, TOPLEFT, 0, PAGE_HEADER_H)
        scroll:SetAnchor(BOTTOMRIGHT, content, BOTTOMRIGHT, 0, 0)
        scroll:SetHidden(true)
        local child = scroll:GetNamedChild("ScrollChild")
        child:SetWidth(CANVAS_W)
        UI.pages[pageId] = { scroll = scroll, canvas = T.NewCanvas(child, CANVAS_W) }
    end
end

-- Footer toast line for short feedback messages.
local function CreateFooter(win)
    UI.toast = T.Label(win, T.FONTS.small, T.COLORS.muted)
    UI.toast:SetAnchor(BOTTOMLEFT, win, BOTTOMLEFT, SIDEBAR_W + PAD, -12)
end

local toastToken = 0
function UI.Toast(text, colorName)
    toastToken = toastToken + 1
    local token = toastToken
    UI.toast:SetText(text)
    UI.toast:SetColor(T.Unpack(T.COLORS[colorName or "muted"]))
    zo_callLater(function()
        if token == toastToken then UI.toast:SetText("") end
    end, 5000)
end

-- ---------------------------------------------------------------------------
-- Confirmation modal: its own top-level window above the main one (a child's draw level only
-- orders it inside the main window, so in game page content could draw over it).
-- ---------------------------------------------------------------------------
local function CreateModal(win)
    local overlay = wm:CreateTopLevelWindow("AIBA_Modal")
    overlay:SetDrawTier(DT_HIGH)
    overlay:SetDrawLayer(DL_OVERLAY)
    overlay:SetDrawLevel(10)
    overlay:SetAnchorFill(win)
    overlay:SetHidden(true)
    local dim = T.Panel(overlay, T.COLORS.overlay, { 0, 0, 0, 0 })
    dim:SetAnchorFill(overlay)
    -- The full-window hit area swallows clicks behind the dialog; it is hidden together with it.
    T.HitArea(overlay)
    UI.modal = overlay
    win:SetHandler("OnHide", function() UI.HideModal() end)

    local box = T.Panel(overlay, T.COLORS.header, T.COLORS.gold)
    box:SetDimensions(480, 230)
    box:SetAnchor(CENTER, overlay, CENTER, 0, 0)

    UI.modalBox = box
    UI.modalTitle = T.Label(box, T.FONTS.h1, T.COLORS.gold)
    UI.modalTitle:SetAnchor(TOPLEFT, box, TOPLEFT, 24, 20)
    UI.modalText = T.Label(box, T.FONTS.body, T.COLORS.text)
    UI.modalText:SetAnchor(TOPLEFT, UI.modalTitle, BOTTOMLEFT, 0, 12)
    UI.modalText:SetWidth(432)

    UI.modalCancel = T.Button(box, ADDON.L("Cancel"), 140, 36, "ghost", function() UI.HideModal() end)
    UI.modalCancel:SetAnchor(BOTTOMRIGHT, box, BOTTOMRIGHT, -180, -20)
    UI.modalConfirm = T.Button(box, ADDON.L("Confirm"), 150, 36, "primary")
    UI.modalConfirm:SetAnchor(BOTTOMRIGHT, box, BOTTOMRIGHT, -20, -20)
    -- Extra buttons, only used by the support dialog.
    UI.modalExtra = T.Button(box, "", 150, 36, "secondary")
    UI.modalExtra:SetAnchor(BOTTOMRIGHT, box, BOTTOMRIGHT, -180, -20)
    UI.modalExtra:SetHidden(true)
    UI.modalOptOut = T.Button(box, "", 160, 30, "ghost")
    UI.modalOptOut:SetAnchor(BOTTOMLEFT, box, BOTTOMLEFT, 20, -23)
    UI.modalOptOut:SetHidden(true)
end

local function ModalLayout(width, withExtra)
    UI.modalBox:SetWidth(width)
    UI.modalText:SetWidth(width - 48)
    UI.modalExtra:SetHidden(not withExtra)
    UI.modalOptOut:SetHidden(not withExtra)
    UI.modalCancel:ClearAnchors()
    UI.modalCancel:SetAnchor(BOTTOMRIGHT, UI.modalBox, BOTTOMRIGHT, withExtra and -340 or -180, -20)
end

function UI.Confirm(title, text, confirmLabel, onConfirm)
    ModalLayout(480, false)
    T.ConfigureButton(UI.modalCancel, ADDON.L("Cancel"), "ghost", function() UI.HideModal() end)
    UI.modalTitle:SetText(title)
    UI.modalText:SetText(text)
    UI.modalBox:SetDimensions(480, math.min(560, math.max(230, 130 + UI.modalText:GetTextHeight())))
    T.ConfigureButton(UI.modalConfirm, confirmLabel, "primary", function()
        UI.HideModal()
        onConfirm()
    end)
    UI.modal:SetHidden(false)
end

-- "Support the addon" dialog: in-game gold by mail or a Crown Store gift to the author.
function UI.ShowSupport()
    local L = ADDON.L
    local author = ADDON.SUPPORT_ACCOUNT
    if ADDON.IsGamepadMode() then return end
    if UI.window:IsHidden() then UI.Open() end
    ModalLayout(680, true)
    UI.modalTitle:SetText(L("Enjoying AI Build Advisor?"))
    UI.modalText:SetText(L("This addon is free and made in our spare time. If it helped your build, you can thank us in game:") .. "\n\n"
        .. "-  " .. L("send some gold by mail to %s", T.Hex("gold", author)) .. "\n"
        .. "-  " .. L("or gift something from the Crown Store to %s", T.Hex("gold", author)) .. "\n\n"
        .. T.Hex("muted", L("Completely optional - every feature stays free. Thank you!")))
    UI.modalBox:SetHeight(math.min(560, math.max(250, 140 + UI.modalText:GetTextHeight())))
    T.ConfigureButton(UI.modalConfirm, L("Mail gold"), "primary", function()
        UI.HideModal()
        ADDON.SupportByMail()
    end, true, L("Opens a new mail to %s. You choose the amount.", author))
    T.ConfigureButton(UI.modalExtra, L("Crown Store gift"), "secondary", function()
        UI.HideModal()
        ADDON.SupportByGift()
    end, true, L("Opens the Crown Store. Choose an item, press Gift and enter %s.", author))
    T.ConfigureButton(UI.modalCancel, L("Not now"), "ghost", function() UI.HideModal() end)
    T.ConfigureButton(UI.modalOptOut, L("Don't ask again"), "ghost", function()
        ADDON.sv.support.hidden = true
        UI.HideModal()
        ADDON.Print(L("SUPPORT_HIDDEN"))
    end, true)
    UI.modal:SetHidden(false)
end

function UI.HideModal()
    UI.modal:SetHidden(true)
end

-- ---------------------------------------------------------------------------
-- Floating launcher button (HUD only)
-- ---------------------------------------------------------------------------
local function CreateLauncher()
    local launcher = wm:CreateTopLevelWindow("AIBA_Launcher")
    launcher:SetDimensions(54, 54)
    launcher:SetMouseEnabled(true)
    launcher:SetMovable(true)
    launcher:SetClampedToScreen(true)
    local pos = ADDON.sv.launcher
    if pos.x and pos.y then
        launcher:SetAnchor(TOPLEFT, GuiRoot, TOPLEFT, pos.x, pos.y)
    else
        launcher:SetAnchor(RIGHT, GuiRoot, RIGHT, -40, -120)
    end

    local frame = T.Panel(launcher, T.COLORS.header, T.COLORS.gold)
    frame:SetAnchorFill(launcher)
    local icon = T.Texture(launcher, T.ICONS.logo, 40)
    icon:SetColor(T.Unpack(T.COLORS.gold))
    icon:SetAnchor(CENTER, launcher, CENTER, 0, 0)

    UI.launcherBadge = T.Rect(launcher, T.COLORS.ok)
    UI.launcherBadge:SetDimensions(12, 12)
    UI.launcherBadge:SetAnchor(TOPRIGHT, launcher, TOPRIGHT, -3, 3)

    launcher:SetHandler("OnMoveStop", function(self)
        ADDON.sv.launcher.x, ADDON.sv.launcher.y = self:GetLeft(), self:GetTop()
    end)
    launcher:SetHandler("OnMouseEnter", function(self)
        frame:SetCenterColor(T.Unpack(T.COLORS.cardActive))
        InitializeTooltip(InformationTooltip, self, LEFT, -6, 0)
        SetTooltipText(InformationTooltip, ADDON.displayName .. "\n|c9E9A8F" .. ADDON.L("Click to open, drag to move. /aiba launcher to hide.") .. "|r")
    end)
    launcher:SetHandler("OnMouseExit", function()
        frame:SetCenterColor(T.Unpack(T.COLORS.header))
        ClearTooltip(InformationTooltip)
    end)
    launcher:SetHandler("OnMouseUp", function(_, mouseButton, upInside)
        if upInside and mouseButton == MOUSE_BUTTON_INDEX_LEFT then
            T.Click()
            UI.Toggle()
        end
    end)
    UI.launcher = launcher

    if ZO_HUDFadeSceneFragment and HUD_SCENE and HUD_UI_SCENE then
        UI.launcherFragment = ZO_HUDFadeSceneFragment:New(launcher)
        HUD_SCENE:AddFragment(UI.launcherFragment)
        HUD_UI_SCENE:AddFragment(UI.launcherFragment)
    end
end

function UI.ToggleLauncher()
    local shown = not ADDON.sv.launcher.shown
    ADDON.sv.launcher.shown = shown
    UI.RefreshLauncher()
    UI.Toast(shown and ADDON.L("LAUNCHER_SHOWN") or ADDON.L("LAUNCHER_HIDDEN"), "muted")
end

function UI.RefreshLauncher()
    if not UI.launcher then return end
    local shown = ADDON.sv.launcher.shown
    if UI.launcherFragment then
        UI.launcherFragment:SetHiddenForReason("disabled", not shown)
    else
        UI.launcher:SetHidden(not shown)
    end
    if UI.launcherToggle then
        T.ConfigureButton(UI.launcherToggle, shown and ADDON.L("Icon: shown") or ADDON.L("Icon: hidden"),
            shown and "ghost" or "secondary", nil, true,
            shown and ADDON.L("Hide the floating button on the HUD. Open the window with /aiba or your key binding.")
                or ADDON.L("Show the floating button on the HUD again."))
    end
    local state = ADDON.GetRequestState()
    UI.launcherBadge:SetHidden(not (ADDON.HasUnseenResults() or state == "waiting" or state == "analyzing"))
    UI.launcherBadge:SetColor(T.Unpack(ADDON.HasUnseenResults() and T.COLORS.ok or T.COLORS.warn))
end

-- ---------------------------------------------------------------------------
-- Window
-- ---------------------------------------------------------------------------
function UI.Init()
    local win = wm:CreateTopLevelWindow("AIBA_Window")
    UI.window = win
    win:SetDimensions(WIDTH, HEIGHT)
    win:SetDrawTier(DT_HIGH)
    win:SetDrawLayer(DL_OVERLAY)
    win:SetMouseEnabled(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:SetHidden(true)
    local pos = ADDON.sv.window
    if pos and pos.x and pos.y then
        win:SetAnchor(TOPLEFT, GuiRoot, TOPLEFT, pos.x, pos.y)
    else
        win:SetAnchor(CENTER, GuiRoot, CENTER, 0, 0)
    end
    win:SetHandler("OnMoveStop", function(self)
        ADDON.sv.window = { x = self:GetLeft(), y = self:GetTop() }
    end)

    local background = T.Panel(win, T.COLORS.window, T.COLORS.gold)
    background:SetAnchorFill(win)

    CreateHeader(win)
    CreateSidebar(win)
    CreateContent(win)
    CreateFooter(win)
    CreateModal(win)
    CreateLauncher()

    SCENE_MANAGER:RegisterTopLevel(win, false)
    UI.ShowPage(ADDON.sv.lastPage or "advisor", true)
end

function UI.OnShowing()
    UI.HideModal()
    UI.Refresh()
end

function UI.IsOpen()
    return not UI.window:IsHidden()
end

function UI.Open(pageId)
    if ADDON.IsGamepadMode() then
        ADDON.Print(ADDON.L("GAMEPAD_UNSUPPORTED"))
        return
    end
    if pageId then UI.ShowPage(pageId, true) end
    if not UI.IsOpen() then
        T.RaiseTooltips()
        UI.OnShowing()
        SCENE_MANAGER:ShowTopLevel(UI.window)
    end
end

function UI.Close()
    UI.HideModal()
    SCENE_MANAGER:HideTopLevel(UI.window)
end

function UI.Toggle()
    if UI.IsOpen() then UI.Close() else UI.Open() end
end

-- Diagnostic (/aiba mouse): prints the control under the cursor whenever it changes.
local MOUSE_DEBUG_NAME = "AIBuildAdvisor_MouseDebug"

local function DescribeControl(control)
    if not control then return "(nothing)" end
    local path, node = {}, control
    while node and node ~= GuiRoot and #path < 4 do
        local name = node.GetName and node:GetName() or ""
        path[#path + 1] = name ~= "" and name or "?"
        node = node.GetParent and node:GetParent() or nil
    end
    local clickable = control.GetHandler
        and (control:GetHandler("OnMouseUp") or control:GetHandler("OnClicked")) and "yes" or "no"
    return table.concat(path, " < ") .. "  [click handler: " .. clickable .. "]"
end

function UI.ToggleMouseDebug()
    if UI.mouseDebug then
        EVENT_MANAGER:UnregisterForUpdate(MOUSE_DEBUG_NAME)
        UI.mouseDebug = false
        ADDON.Print("Mouse diagnostic stopped.")
        return
    end
    UI.mouseDebug = true
    UI.lastMouseOver = false
    ADDON.Print(string.format("Mouse diagnostic started (window hidden=%s, modal hidden=%s). Hover the buttons, then /aiba mouse to stop.",
        tostring(UI.window:IsHidden()), tostring(UI.modal:IsHidden())))
    EVENT_MANAGER:RegisterForUpdate(MOUSE_DEBUG_NAME, 200, function()
        local control = WINDOW_MANAGER:GetMouseOverControl()
        if control ~= UI.lastMouseOver then
            UI.lastMouseOver = control
            ADDON.Print("Mouse over: " .. DescribeControl(control))
        end
    end)
end

-- silent = true skips re-rendering (used before the window is visible).
function UI.ShowPage(pageId, silent)
    if not ADDON.Pages.DEFS[pageId] then pageId = "advisor" end
    UI.currentPage = pageId
    ADDON.sv.lastPage = pageId
    for id, page in pairs(UI.pages) do
        page.scroll:SetHidden(id ~= pageId)
    end
    if not silent or UI.IsOpen() then UI.Refresh() end
    if ZO_Scroll_ResetToTop then ZO_Scroll_ResetToTop(UI.pages[pageId].scroll) end
end

-- Re-renders the current page plus the chrome (header, nav, launcher).
function UI.Refresh()
    local pageId = UI.currentPage
    local def = ADDON.Pages.DEFS[pageId]
    UI.pageIcon:SetTexture(def.icon)
    UI.pageTitle:SetText(ADDON.L(def.title))
    UI.pageSubtitle:SetText(def.subtitle and ADDON.L(def.subtitle) or "")

    local action = def.action and def.action()
    if action then
        T.ConfigureButton(UI.pageAction, action.label, action.style or "secondary", action.onClick, action.enabled, action.tooltip)
        UI.pageAction:SetHidden(false)
    else
        UI.pageAction:SetHidden(true)
    end

    local canvas = UI.pages[pageId].canvas
    canvas:Begin()
    def.render(canvas)
    canvas:Finish()

    UI.RefreshConnection()
    UI.RefreshNav()
    UI.RefreshLauncher()
end
