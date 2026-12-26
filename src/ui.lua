-- language: Luau, file: src/ui.lua, target: KzuHUB
-- *KzuHUB UI — Fluent-style custom, toggle knob liquid glass, tab indicator pill animated*

local UIS   = game:GetService("UserInputService")
local Tween = game:GetService("TweenService")

local UI = {}
UI.tabs              = {}
UI._current          = nil
UI._controls         = {}
UI._searchQ          = ""
UI._currentSea       = "Sea1"
UI._seaHooks         = {}
UI._themeAppliers    = {}
UI._themePickerAdded = false
UI.TR                = {}

local function register(page, title, api)
    if page and title and api and api.Get and api.Set then
        UI._controls[page.Name .. "/" .. title] = { get = api.Get, set = api.Set }
    end
end

local function seaMatches(tag, sea)
    if not tag or tag == "" then return true end
    return tag == sea or (tag:find(sea, 1, true) ~= nil)
end

-- ========== THEMES ==========
local THEMES = {
    ["Đỏ"]   = { accent = Color3.fromRGB(255,  70, 110), glow = Color3.fromRGB(190,  30,  70), bg2 = Color3.fromRGB(24,  8,  12) },
    ["Xanh"] = { accent = Color3.fromRGB( 70, 200, 255), glow = Color3.fromRGB( 30, 150, 220), bg2 = Color3.fromRGB( 8, 14,  24) },
    ["Vàng"] = { accent = Color3.fromRGB(255, 200,  70), glow = Color3.fromRGB(200, 150,  30), bg2 = Color3.fromRGB( 22, 16,  6) },
    ["Tím"]  = { accent = Color3.fromRGB(190,  92, 255), glow = Color3.fromRGB(130,  50, 200), bg2 = Color3.fromRGB( 16,  8,  24) },
}
local THEME_ORDER   = { "Đỏ", "Xanh", "Vàng", "Tím" }
local DEFAULT_THEME = "Tím"
UI._currentTheme    = DEFAULT_THEME

local C = {
    bg       = Color3.fromRGB( 10,  10,  14),
    bg_top   = Color3.fromRGB( 16,  16,  24),
    side     = Color3.fromRGB( 12,  12,  18),
    panel    = Color3.fromRGB( 22,  22,  32),
    card     = Color3.fromRGB( 18,  18,  26),
    hover    = Color3.fromRGB( 28,  28,  40),
    line     = Color3.fromRGB( 42,  42,  58),
    accent   = THEMES[DEFAULT_THEME].accent,
    glow     = THEMES[DEFAULT_THEME].glow,
    bg2      = THEMES[DEFAULT_THEME].bg2,
    text     = Color3.fromRGB(245, 245, 250),
    dim      = Color3.fromRGB(140, 140, 165),
    danger   = Color3.fromRGB(255,  85,  95),
    warn     = Color3.fromRGB(255, 195,  65),
    ok       = Color3.fromRGB( 85, 225, 135),
}

local function regTheme(fn)
    table.insert(UI._themeAppliers, fn)
    pcall(fn)
end
local function applyThemeAll()
    for _, fn in ipairs(UI._themeAppliers) do pcall(fn) end
end

function UI.setTheme(name)
    local t = THEMES[name]
    if not t then return end
    C.accent = t.accent
    C.glow   = t.glow
    C.bg2    = t.bg2
    UI._currentTheme = name
    applyThemeAll()
end
function UI.getTheme() return UI._currentTheme end

function UI.tr(s)
    if type(s) ~= "string" then return s end
    return UI.TR[s] or s
end
function UI.addTranslations(tbl)
    if type(tbl) ~= "table" then return end
    for k, v in pairs(tbl) do UI.TR[k] = v end
end

local TOGGLE_KEY = Enum.KeyCode.RightShift
local ICON_TEXT  = ":3"

local TAB_LABELS = {
    Info             = "Thông tin",
    Farm             = "Farm",
    ["Farm 2"]       = "Farm 2",
    ["Farm 3"]       = "Farm 3",
    PVP              = "Đấu (PVP)",
    Teleport         = "Dịch chuyển",
    Sea              = "Đổi biển",
    Fruit            = "Trái",
    Shop             = "Shop",
    ["Shop 2"]       = "Shop 2",
    ["Shop 3"]       = "Shop 3",
    ["Raids/Events"] = "Raid / Sự kiện",
    Extras           = "Nâng cao",
    Player           = "Người chơi",
    Config           = "Cài đặt",
    Logs             = "Log",
}

local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    o.Parent = parent
    return o
end
local function corner(o, r) new("UICorner", { CornerRadius = UDim.new(0, r or 8) }, o) end
local function stroke(o, color, thickness, transparency)
    return new("UIStroke", {
        Color = color or C.line,
        Thickness = thickness or 1,
        Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, o)
end
local function gradient(o, c1, c2, rot)
    return new("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, c1),
            ColorSequenceKeypoint.new(1, c2),
        }),
        Rotation = rot or 90,
    }, o)
end
local function tween(obj, time, props, style)
    local t = Tween:Create(obj, TweenInfo.new(
        time or 0.2,
        style or Enum.EasingStyle.Quart,
        Enum.EasingDirection.Out
    ), props)
    t:Play()
    return t
end

-- ========== BUILD ==========
function UI.build(Core)
    local host = (gethui and gethui()) or game:GetService("CoreGui")

    local gui = new("ScreenGui", {
        Name = "KzuHUB",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, host)
    UI.gui, UI._core = gui, Core

    local quickGui = new("ScreenGui", {
        Name = "KzuHUBToggle",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, host)

    Core.onCleanup(function()
        gui:Destroy()
        quickGui:Destroy()
    end)

    -- QUICK TOGGLE :3
    local quickToggle = new("TextButton", {
        Name = "OpenCloseIcon",
        Text = ICON_TEXT,
        Font = Enum.Font.GothamBold,
        TextSize = 18,
        TextColor3 = C.text,
        AutoButtonColor = false,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -18, 1, -18),
        Size = UDim2.fromOffset(46, 46),
    }, quickGui)
    corner(quickToggle, 16)
    local qStroke = stroke(quickToggle, C.glow, 1.5, 0.4)
    regTheme(function()
        qStroke.Color = C.glow
        quickToggle.TextColor3 = C.text
    end)
    gradient(quickToggle, C.panel, C.bg_top, 135)

    local qDragging, qMoved, qStart, qPos = false, false, nil, nil
    Core.track(quickToggle.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1
            or i.UserInputType == Enum.UserInputType.Touch then
            qDragging, qMoved, qStart, qPos = true, false, i.Position, quickToggle.Position
            tween(quickToggle, 0.15, { Size = UDim2.fromOffset(52, 52) })
        end
    end))
    Core.track(UIS.InputChanged:Connect(function(i)
        if qDragging and (i.UserInputType == Enum.UserInputType.MouseMovement
            or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - qStart
            if d.Magnitude > 4 then qMoved = true end
            quickToggle.Position = UDim2.new(
                qPos.X.Scale, qPos.X.Offset + d.X,
                qPos.Y.Scale, qPos.Y.Offset + d.Y
            )
        end
    end))
    Core.track(UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1
            or i.UserInputType == Enum.UserInputType.Touch then
            qDragging = false
            tween(quickToggle, 0.15, { Size = UDim2.fromOffset(46, 46) })
        end
    end))
    quickToggle.MouseButton1Click:Connect(function()
        if not qMoved then gui.Enabled = not gui.Enabled end
        qMoved = false
    end)

    -- HALO
    local halo = new("Frame", {
        Name = "Glow",
        Size = UDim2.fromOffset(660, 448),
        Position = UDim2.fromScale(0.5, 0.5),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 0,
    }, gui)
    corner(halo, 18)
    local haloStroke = stroke(halo, C.glow, 2, 0.85)
    regTheme(function() haloStroke.Color = C.glow end)

    -- ROOT
    local root = new("Frame", {
        Name = "Root",
        Size = UDim2.fromOffset(640, 430),
        Position = UDim2.fromScale(0.5, 0.5),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = C.bg,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, gui)
    corner(root, 14)
    local rootStroke = stroke(root, C.line, 1, 0.4)
    regTheme(function() rootStroke.Color = C.accent end)
    local rootGrad = gradient(root, C.bg, C.bg2, 130)
    regTheme(function()
        rootGrad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, C.bg),
            ColorSequenceKeypoint.new(1, C.bg2),
        })
    end)

    local acrylic = new("Frame", {
        Name = "Acrylic",
        Size = UDim2.new(1, -2, 1, -2),
        Position = UDim2.fromOffset(1, 1),
        BackgroundColor3 = C.bg_top,
        BackgroundTransparency = 0.5,
        BorderSizePixel = 0,
        ZIndex = 3,
    }, root)
    corner(acrylic, 13)

    -- HEADER
    local header = new("Frame", {
        Name = "Header",
        Size = UDim2.new(1, 0, 0, 56),
        BackgroundTransparency = 1,
        ZIndex = 4,
    }, root)

    local logoWrap = new("Frame", {
        Name = "Logo",
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(38, 38),
        Position = UDim2.fromOffset(12, 9),
        ZIndex = 5,
    }, header)
    corner(logoWrap, 12)
    local logoStroke = stroke(logoWrap, C.glow, 1.5, 0.5)
    regTheme(function() logoStroke.Color = C.glow end)
    gradient(logoWrap, C.bg_top, C.panel, 135)

    local logoText = new("TextLabel", {
        Name = "LogoText",
        Text = ICON_TEXT,
        Font = Enum.Font.GothamBold,
        TextSize = 17,
        TextColor3 = C.accent,
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 6,
    }, logoWrap)
    regTheme(function() logoText.TextColor3 = C.accent end)

    new("TextLabel", {
        Name = "Title",
        Text = "KzuHUB",
        Font = Enum.Font.GothamBold,
        TextSize = 17,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -160, 0, 22),
        Position = UDim2.fromOffset(60, 10),
        ZIndex = 5,
    }, header)

    new("TextLabel", {
        Name = "Subtitle",
        Text = "Blox Fruits Hub",
        Font = Enum.Font.Gotham,
        TextSize = 11,
        TextColor3 = C.dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -160, 0, 16),
        Position = UDim2.fromOffset(60, 32),
        ZIndex = 5,
    }, header)

    local toggleIcon = new("TextButton", {
        Name = "ToggleIcon",
        Text = ICON_TEXT,
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        TextColor3 = C.dim,
        AutoButtonColor = false,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(32, 32),
        Position = UDim2.new(1, -136, 0, 12),
        ZIndex = 5,
    }, header)
    corner(toggleIcon, 10)
    stroke(toggleIcon, C.line, 1, 0.4)
    toggleIcon.MouseEnter:Connect(function() tween(toggleIcon, 0.12, { BackgroundColor3 = C.hover }) end)
    toggleIcon.MouseLeave:Connect(function() tween(toggleIcon, 0.12, { BackgroundColor3 = C.panel }) end)
    toggleIcon.MouseButton1Click:Connect(function() gui.Enabled = not gui.Enabled end)

    local function winDot(color, x, cb)
        local b = new("TextButton", {
            Text = "",
            AutoButtonColor = false,
            BackgroundColor3 = color,
            BorderSizePixel = 0,
            Size = UDim2.fromOffset(12, 12),
            Position = UDim2.new(1, x, 0, 22),
            ZIndex = 5,
        }, header)
        corner(b, 6)
        b.MouseEnter:Connect(function()
            tween(b, 0.1, { Size = UDim2.fromOffset(14, 14), Position = UDim2.new(1, x - 1, 0, 21) })
        end)
        b.MouseLeave:Connect(function()
            tween(b, 0.1, { Size = UDim2.fromOffset(12, 12), Position = UDim2.new(1, x, 0, 22) })
        end)
        if cb then b.MouseButton1Click:Connect(cb) end
        return b
    end
    local closeBtn = winDot(C.danger, -30, function() Core.unload() end)
    local minBtn   = winDot(C.warn,   -52)
    winDot(C.ok,                      -74)

    new("Frame", {
        Name = "HeaderLine",
        BackgroundColor3 = C.line,
        BackgroundTransparency = 0.5,
        BorderSizePixel = 0,
        Size = UDim2.new(1, -24, 0, 1),
        Position = UDim2.new(0, 12, 1, -1),
        ZIndex = 5,
    }, header)

    -- SIDEBAR
    local side = new("Frame", {
        Name = "Side",
        Size = UDim2.new(0, 180, 1, -56),
        Position = UDim2.fromOffset(0, 56),
        BackgroundColor3 = C.side,
        BackgroundTransparency = 0.25,
        BorderSizePixel = 0,
        ZIndex = 4,
    }, root)
    local sideStroke = stroke(side, C.line, 1, 0.7)
    regTheme(function() sideStroke.Color = C.line end)

    local searchWrap = new("Frame", {
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Size = UDim2.new(1, -20, 0, 32),
        Position = UDim2.fromOffset(10, 10),
        ZIndex = 5,
    }, side)
    corner(searchWrap, 10)
    local searchStroke = stroke(searchWrap, C.line, 1, 0.6)
    regTheme(function() searchStroke.Color = C.accent end)

    local search = new("TextBox", {
        PlaceholderText = "Tìm tab...",
        Text = "",
        ClearTextOnFocus = false,
        Font = Enum.Font.Gotham,
        TextSize = 13,
        TextColor3 = C.text,
        PlaceholderColor3 = C.dim,
        BackgroundTransparency = 1,
        TextXAlignment = Enum.TextXAlignment.Left,
        Size = UDim2.new(1, -20, 1, 0),
        Position = UDim2.fromOffset(10, 0),
        ZIndex = 6,
    }, searchWrap)

    local tabList = new("ScrollingFrame", {
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = C.line,
        Size = UDim2.new(1, 0, 1, -52),
        Position = UDim2.fromOffset(0, 52),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ZIndex = 5,
    }, side)
    new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, tabList)
    new("UIPadding", {
        PaddingLeft = UDim.new(0, 8),
        PaddingRight = UDim.new(0, 8),
        PaddingTop = UDim.new(0, 4),
        PaddingBottom = UDim.new(0, 8),
    }, tabList)
    UI._tabList = tabList

    local content = new("Frame", {
        Name = "Content",
        Size = UDim2.new(1, -180, 1, -56),
        Position = UDim2.fromOffset(180, 56),
        BackgroundTransparency = 1,
        ZIndex = 4,
    }, root)
    UI._pages = content

    search:GetPropertyChangedSignal("Text"):Connect(function()
        UI._searchQ = search.Text:lower()
        UI.refreshTabs()
    end)

    -- DRAG
    local dragging, ds, sp
    Core.track(header.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1
            or i.UserInputType == Enum.UserInputType.Touch then
            dragging, ds, sp = true, i.Position, root.Position
        end
    end))
    Core.track(UIS.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement
            or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - ds
            root.Position = UDim2.new(
                sp.X.Scale, sp.X.Offset + d.X,
                sp.Y.Scale, sp.Y.Offset + d.Y
            )
            halo.Position = root.Position
        end
    end))
    Core.track(UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1
            or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))

    -- MINIMIZE
    local minOverlay = new("TextButton", {
        Name = "MinOverlay",
        Text = ICON_TEXT,
        Font = Enum.Font.GothamBold,
        TextSize = 24,
        TextColor3 = C.accent,
        BackgroundTransparency = 1,
        Visible = false,
        Size = UDim2.new(1, 0, 1, 0),
        ZIndex = 10,
        AutoButtonColor = false,
    }, root)
    regTheme(function() minOverlay.TextColor3 = C.accent end)

    local minimized = false
    local function setMinimized(v)
        minimized = v and true or false
        side.Visible    = not minimized
        content.Visible = not minimized
        header.Visible  = not minimized
        minOverlay.Visible = minimized
        tween(root, 0.2, {
            Size = minimized and UDim2.fromOffset(100, 50) or UDim2.fromOffset(640, 430),
        })
        tween(halo, 0.2, {
            Size = minimized and UDim2.fromOffset(112, 62) or UDim2.fromOffset(660, 448),
        })
    end

    Core.track(minBtn.MouseButton1Click:Connect(function() setMinimized(true) end))
    Core.track(minOverlay.MouseButton1Click:Connect(function()
        if minimized then setMinimized(false) end
    end))

    Core.track(UIS.InputBegan:Connect(function(i, gpe)
        if not gpe and i.KeyCode == TOGGLE_KEY then
            gui.Enabled = not gui.Enabled
        end
    end))

    Core.info("KzuHUB UI built — toggle:", TOGGLE_KEY.Name, "theme:", UI._currentTheme)
    return UI
end

-- ========== TAB — indicator pill animated ==========
function UI.addTab(name, desc, sea)
    local btn = new("TextButton", {
        Name = name,
        Text = "",
        AutoButtonColor = false,
        BackgroundColor3 = C.side,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 46),
        Visible = seaMatches(sea, UI._currentSea),
        ZIndex = 6,
    }, UI._tabList)
    corner(btn, 10)

    local nameLbl = new("TextLabel", {
        Name = "Name",
        Text = TAB_LABELS[name] or UI.tr(name),
        Font = Enum.Font.Gotham,
        TextSize = 13,
        TextColor3 = C.dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -20, 0, 18),
        Position = UDim2.fromOffset(12, 5),
        ZIndex = 7,
    }, btn)

    new("TextLabel", {
        Name = "Desc",
        Text = UI.tr(desc or ""),
        Font = Enum.Font.Gotham,
        TextSize = 10,
        TextColor3 = C.dim,
        TextTransparency = 0.35,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.new(1, -20, 0, 13),
        Position = UDim2.fromOffset(12, 24),
        ZIndex = 7,
    }, btn)

    -- INDICATOR PILL — idle nhỏ + solid, active bung + liquid glass
    local indicator = new("Frame", {
        Name = "Indicator",
        BackgroundColor3 = C.accent,
        BackgroundTransparency = 0,
        BorderSizePixel = 0,
        Size = UDim2.new(0, 14, 0, 3),
        Position = UDim2.new(0.5, -7, 1, -6),
        AnchorPoint = Vector2.new(0.5, 0),
        ZIndex = 8,
    }, btn)
    corner(indicator, 2)

    local indicatorGrad = new("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
            ColorSequenceKeypoint.new(1, C.accent),
        }),
        Rotation = 90,
        Enabled = false,
    }, indicator)

    local indicatorStroke = stroke(indicator, C.accent, 1, 1)

    regTheme(function()
        indicator.BackgroundColor3 = C.accent
        indicatorStroke.Color = C.accent
        indicatorGrad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
            ColorSequenceKeypoint.new(1, C.accent),
        })
    end)

    local page = new("ScrollingFrame", {
        Name = name,
        Visible = false,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 1, 0),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = C.line,
        ZIndex = 5,
    }, UI._pages)
    new("UIListLayout", { Padding = UDim.new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder }, page)
    new("UIPadding", {
        PaddingTop = UDim.new(0, 8),
        PaddingLeft = UDim.new(0, 14),
        PaddingRight = UDim.new(0, 14),
        PaddingBottom = UDim.new(0, 12),
    }, page)

    btn.MouseEnter:Connect(function()
        if UI._current ~= name then
            tween(btn, 0.12, { BackgroundTransparency = 0.85, BackgroundColor3 = C.hover })
        end
    end)
    btn.MouseLeave:Connect(function()
        if UI._current ~= name then
            tween(btn, 0.12, { BackgroundTransparency = 1 })
        end
    end)
    btn.MouseButton1Click:Connect(function() UI.select(name) end)

    UI.tabs[name] = {
        button = btn,
        page = page,
        sea = sea,
        indicator = indicator,
        indicatorGrad = indicatorGrad,
        indicatorStroke = indicatorStroke,
        nameLbl = nameLbl,
    }
    if not UI._current then UI.select(name) end

    if (name == "Config" or name == "Settings" or name == "Cài đặt")
        and not UI._themePickerAdded then
        UI._themePickerAdded = true
        UI.addThemePicker(page)
    end

    return page
end

function UI.page(name)
    local t = UI.tabs[name]
    return t and t.page
end

function UI.refreshTabs()
    local firstVisible
    for name, t in pairs(UI.tabs) do
        local seaOk = seaMatches(t.sea, UI._currentSea)
        local display = (TAB_LABELS[name] or UI.tr(name)):lower()
        local sOk = UI._searchQ == "" or display:find(UI._searchQ, 1, true) ~= nil
        t.button.Visible = seaOk and sOk
        if seaOk and sOk then firstVisible = firstVisible or name end
    end
    local cur = UI.tabs[UI._current]
    if firstVisible and (not cur or not cur.button.Visible) then
        UI.select(firstVisible)
    end
end

function UI.onSea(fn)
    UI._seaHooks[#UI._seaHooks + 1] = fn
    pcall(fn, UI._currentSea)
end

function UI.setSea(sea)
    if sea and sea ~= UI._currentSea then
        UI._currentSea = sea
        UI.refreshTabs()
        for _, fn in ipairs(UI._seaHooks) do pcall(fn, sea) end
    end
end

function UI.select(name)
    for n, t in pairs(UI.tabs) do
        local on = (n == name)

        t.page.Visible = on

        if t.nameLbl then
            tween(t.nameLbl, 0.18, { TextColor3 = on and C.text or C.dim })
        end

        -- INDICATOR: bung to + liquid glass khi active
        if on then
            t.indicatorGrad.Enabled = true
            tween(t.indicator, 0.28, {
                Size = UDim2.new(0, 52, 0, 4),
                Position = UDim2.new(0.5, -26, 1, -7),
                BackgroundTransparency = 0.35,
            }, Enum.EasingStyle.Back)
            tween(t.indicatorStroke, 0.28, { Transparency = 0.25 })
        else
            t.indicatorGrad.Enabled = false
            tween(t.indicator, 0.22, {
                Size = UDim2.new(0, 14, 0, 3),
                Position = UDim2.new(0.5, -7, 1, -6),
                BackgroundTransparency = 0,
            })
            tween(t.indicatorStroke, 0.22, { Transparency = 1 })
        end

        tween(t.button, 0.18, {
            BackgroundTransparency = on and 0.82 or 1,
            BackgroundColor3 = on and C.panel or C.side,
        })
    end
    UI._current = name
end

-- ========== ROW BASE ==========
local function rowBase(page, h, title, desc)
    local f = new("Frame", {
        BackgroundColor3 = C.card,
        BackgroundTransparency = 0.35,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, h or 52),
        ZIndex = 6,
    }, page)
    corner(f, 10)

    local acc = new("Frame", {
        Name = "Accent",
        BackgroundColor3 = C.accent,
        BackgroundTransparency = 0.6,
        BorderSizePixel = 0,
        Size = UDim2.new(0, 3, 0, (h or 52) - 20),
        Position = UDim2.new(0, 0, 0.5, -((h or 52) - 20) / 2),
        ZIndex = 7,
    }, f)
    corner(acc, 2)
    regTheme(function() acc.BackgroundColor3 = C.accent end)

    new("TextLabel", {
        Name = "Title",
        Text = UI.tr(title or ""),
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -110, 0, 18),
        Position = UDim2.fromOffset(14, desc and desc ~= "" and 8 or 17),
        ZIndex = 7,
    }, f)

    if desc and desc ~= "" then
        new("TextLabel", {
            Name = "Desc",
            Text = UI.tr(desc),
            Font = Enum.Font.Gotham,
            TextSize = 11,
            TextColor3 = C.dim,
            TextXAlignment = Enum.TextXAlignment.Left,
            BackgroundTransparency = 1,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Size = UDim2.new(1, -110, 0, 14),
            Position = UDim2.fromOffset(14, 26),
            ZIndex = 7,
        }, f)
    end
    return f
end

function UI.section(page, title)
    local f = new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 30),
        ZIndex = 6,
    }, page)
    local lbl = new("TextLabel", {
        Text = "-- " .. UI.tr(title or ""):upper() .. " --",
        Font = Enum.Font.GothamBold,
        TextSize = 10,
        TextColor3 = C.dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Bottom,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 1, -6),
        Position = UDim2.fromOffset(4, 0),
        ZIndex = 6,
    }, f)
    regTheme(function() lbl.TextColor3 = C.accent end)
    return f
end

function UI.button(page, title, desc, cb)
    local f = rowBase(page, 52, title, desc)
    local arrow = new("TextLabel", {
        Text = "›",
        Font = Enum.Font.GothamBold,
        TextSize = 20,
        TextColor3 = C.dim,
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(20, 52),
        Position = UDim2.new(1, -24, 0, 0),
        ZIndex = 7,
    }, f)
    local hit = new("TextButton", {
        Text = "",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 1, 0),
        ZIndex = 8,
        AutoButtonColor = false,
    }, f)
    hit.MouseEnter:Connect(function()
        tween(f, 0.12, { BackgroundColor3 = C.hover })
        tween(arrow, 0.12, { Position = UDim2.new(1, -20, 0, 0), TextColor3 = C.accent })
    end)
    hit.MouseLeave:Connect(function()
        tween(f, 0.12, { BackgroundColor3 = C.card })
        tween(arrow, 0.12, { Position = UDim2.new(1, -24, 0, 0), TextColor3 = C.dim })
    end)
    hit.MouseButton1Click:Connect(function()
        if cb then cb() end
    end)
    return hit
end

-- ========== TOGGLE — knob liquid glass khi ON ==========
function UI.toggle(page, title, desc, default, cb)
    local f = rowBase(page, 54, title, desc)

    local knob = new("TextButton", {
        Text = "",
        AutoButtonColor = false,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(48, 26),
        Position = UDim2.new(1, -60, 0.5, -13),
        ZIndex = 8,
        ClipsDescendants = false,
    }, f)
    corner(knob, 13)

    local knobStroke = stroke(knob, C.line, 1, 0.3)

    -- Liquid glass knob — bắt đầu nhỏ, solid
    local dot = new("Frame", {
        BackgroundColor3 = C.dim,
        BackgroundTransparency = 0,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(18, 18),
        Position = UDim2.fromOffset(4, 4),
        ZIndex = 9,
    }, knob)
    corner(dot, 9)

    local dotGrad = new("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
            ColorSequenceKeypoint.new(1, C.accent),
        }),
        Rotation = 135,
        Enabled = false,
    }, dot)

    local dotStroke = stroke(dot, C.accent, 1, 1)

    local state = default and true or false
    local api = {}

    regTheme(function()
        knobStroke.Color = state and C.accent or C.line
        dotGrad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
            ColorSequenceKeypoint.new(1, C.accent),
        })
        dotStroke.Color = C.accent
        if state then
            dot.BackgroundColor3 = C.accent
            knob.BackgroundColor3 = C.accent
        end
    end)

    local function apply_visual()
        if state then
            -- ON: knob to hơn, blur (trong suốt + gradient + stroke glow)
            tween(knob, 0.24, {
                BackgroundColor3 = C.accent,
                BackgroundTransparency = 0.4,
            })
            tween(dot, 0.3, {
                Position = UDim2.new(1, -24, 0, 3),
                Size = UDim2.fromOffset(21, 21),
                BackgroundColor3 = C.accent,
                BackgroundTransparency = 0.35,
            }, Enum.EasingStyle.Back)
            tween(dotStroke, 0.28, { Transparency = 0.25, Thickness = 1.5 })
            dotGrad.Enabled = true
            tween(knobStroke, 0.24, { Color = C.accent, Transparency = 0.3, Thickness = 1.5 })
        else
            -- OFF: knob nhỏ, solid
            tween(knob, 0.22, {
                BackgroundColor3 = C.panel,
                BackgroundTransparency = 0,
            })
            tween(dot, 0.22, {
                Position = UDim2.fromOffset(4, 4),
                Size = UDim2.fromOffset(18, 18),
                BackgroundColor3 = C.dim,
                BackgroundTransparency = 0,
            })
            tween(dotStroke, 0.22, { Transparency = 1, Thickness = 1 })
            dotGrad.Enabled = false
            tween(knobStroke, 0.22, { Color = C.line, Transparency = 0.3, Thickness = 1 })
        end
    end

    function api.Set(v)
        state = v and true or false
        apply_visual()
        if cb then cb(state) end
    end
    function api.Get() return state end

    knob.MouseButton1Click:Connect(function() api.Set(not state) end)
    if state then apply_visual() end

    register(page, title, api)
    return api
end

function UI.slider(page, title, desc, min, max, default, cb)
    local f = rowBase(page, 64, title, desc)
    local val = new("TextLabel", {
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextColor3 = C.accent,
        TextXAlignment = Enum.TextXAlignment.Right,
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(56, 18),
        Position = UDim2.new(1, -60, 0, 8),
        ZIndex = 7,
    }, f)
    regTheme(function() val.TextColor3 = C.accent end)

    local track = new("Frame", {
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Size = UDim2.new(1, -28, 0, 6),
        Position = UDim2.new(0, 14, 1, -16),
        ZIndex = 7,
    }, f)
    corner(track, 3)

    local fill = new("Frame", {
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
        Size = UDim2.new(0, 0, 1, 0),
        ZIndex = 8,
    }, track)
    corner(fill, 3)
    regTheme(function() fill.BackgroundColor3 = C.accent end)

    local thumb = new("Frame", {
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(14, 14),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        ZIndex = 9,
    }, track)
    corner(thumb, 7)
    stroke(thumb, C.bg, 2, 0)
    regTheme(function()
        thumb.BackgroundColor3 = C.accent
        fill.BackgroundColor3 = C.accent
    end)

    local value = math.clamp(default or min, min, max)
    local api = {}

    function api.Set(v)
        value = math.clamp(math.floor(v + 0.5), min, max)
        local a = (max > min) and (value - min) / (max - min) or 0
        fill.Size = UDim2.new(a, 0, 1, 0)
        thumb.Position = UDim2.new(a, 0, 0.5, 0)
        val.Text = tostring(value)
        if cb then cb(value) end
    end
    function api.Get() return value end

    local draggingS = false
    local function setFromX(x)
        local a = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        api.Set(min + a * (max - min))
    end
    track.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1
            or i.UserInputType == Enum.UserInputType.Touch then
            draggingS = true
            tween(thumb, 0.12, { Size = UDim2.fromOffset(18, 18) }, Enum.EasingStyle.Back)
            setFromX(i.Position.X)
        end
    end)
    UI._core.track(UIS.InputChanged:Connect(function(i)
        if draggingS and (i.UserInputType == Enum.UserInputType.MouseMovement
            or i.UserInputType == Enum.UserInputType.Touch) then
            setFromX(i.Position.X)
        end
    end))
    UI._core.track(UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1
            or i.UserInputType == Enum.UserInputType.Touch then
            draggingS = false
            tween(thumb, 0.12, { Size = UDim2.fromOffset(14, 14) })
        end
    end))

    api.Set(value)
    register(page, title, api)
    return api
end

function UI.dropdown(page, title, desc, options, cb, default)
    local ROW, ITEM = 52, 28
    local listH = math.min(#options, 6) * ITEM
    local f = rowBase(page, ROW, title, desc)
    f.ClipsDescendants = false

    local current = default or options[1]
    local btn = new("TextButton", {
        Text = UI.tr(tostring(current)) .. "  ▾",
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Right,
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Size = UDim2.fromOffset(140, ROW),
        Position = UDim2.new(1, -142, 0, 0),
        ZIndex = 8,
    }, f)

    local list = new("ScrollingFrame", {
        Visible = false,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        ZIndex = 10,
        Size = UDim2.new(1, 0, 0, listH),
        Position = UDim2.new(0, 0, 0, ROW + 2),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = C.line,
    }, f)
    corner(list, 10)
    local listStroke = stroke(list, C.line, 1, 0.3)
    regTheme(function() listStroke.Color = C.accent end)
    new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, list)
    new("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) }, list)

    local api = { Get = function() return current end, frame = f }

    local function setOpen(v)
        list.Visible = v
        f.Size = UDim2.new(1, 0, 0, v and (ROW + listH + 6) or ROW)
    end

    function api.Set(opt)
        current = opt
        btn.Text = UI.tr(tostring(opt)) .. "  ▾"
        if cb then cb(opt) end
    end

    for _, opt in ipairs(options) do
        local o = new("TextButton", {
            Text = "  " .. UI.tr(tostring(opt)),
            Font = Enum.Font.Gotham,
            TextSize = 12,
            TextColor3 = C.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            BackgroundColor3 = C.panel,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Size = UDim2.new(1, 0, 0, ITEM),
            ZIndex = 11,
        }, list)
        o.MouseEnter:Connect(function() tween(o, 0.1, { BackgroundColor3 = C.hover }) end)
        o.MouseLeave:Connect(function() tween(o, 0.1, { BackgroundColor3 = C.panel }) end)
        o.MouseButton1Click:Connect(function()
            api.Set(opt)
            setOpen(false)
        end)
    end

    btn.MouseButton1Click:Connect(function() setOpen(not list.Visible) end)
    register(page, title, api)
    return api
end

function UI.addThemePicker(page)
    if not page then return end
    UI.section(page, "Màu giao diện")
    local d = UI.dropdown(
        page,
        "Màu chủ đạo",
        "Đổi màu accent toàn bộ UI (Đỏ / Xanh / Vàng / Tím)",
        THEME_ORDER,
        function(opt) UI.setTheme(opt) end,
        UI._currentTheme or DEFAULT_THEME
    )
    if d and d.Set then
        pcall(function() d.Set(UI._currentTheme or DEFAULT_THEME) end)
    end
    return d
end

function UI.stat(page, label)
    local f = new("Frame", {
        BackgroundColor3 = C.card,
        BackgroundTransparency = 0.35,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 34),
        ZIndex = 6,
    }, page)
    corner(f, 10)
    new("TextLabel", {
        Text = UI.tr(label or ""),
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor3 = C.dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        Size = UDim2.new(0.45, -16, 1, 0),
        Position = UDim2.fromOffset(14, 0),
        ZIndex = 7,
    }, f)
    local v = new("TextLabel", {
        Text = "",
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Right,
        BackgroundTransparency = 1,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.new(0.55, -16, 1, 0),
        Position = UDim2.new(0.45, 0, 0, 0),
        ZIndex = 7,
    }, f)
    new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 4) }, page)
    return v
end

function UI.textbox(page, placeholder, cb)
    local f = rowBase(page, 48)
    local box = new("TextBox", {
        PlaceholderText = UI.tr(placeholder or ""),
        Text = "",
        ClearTextOnFocus = false,
        Font = Enum.Font.Gotham,
        TextSize = 13,
        TextColor3 = C.text,
        PlaceholderColor3 = C.dim,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        TextXAlignment = Enum.TextXAlignment.Left,
        Size = UDim2.new(1, -4, 0, 34),
        Position = UDim2.new(0, 2, 0, 7),
        ZIndex = 8,
    }, f)
    corner(box, 8)
    local boxStroke = stroke(box, C.line, 1, 0.4)
    new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, box)
    box.Focused:Connect(function()
        tween(boxStroke, 0.12, { Color = C.accent, Transparency = 0.2 })
    end)
    box.FocusLost:Connect(function(enter)
        tween(boxStroke, 0.12, { Color = C.line, Transparency = 0.4 })
        if cb then cb(box.Text, enter) end
    end)
    regTheme(function() boxStroke.Color = box:IsFocused() and C.accent or C.line end)
    return box
end

function UI.output(page)
    local f = new("Frame", {
        Size = UDim2.new(1, 0, 0, 220),
        BackgroundColor3 = C.card,
        BackgroundTransparency = 0.25,
        BorderSizePixel = 0,
        ZIndex = 6,
    }, page)
    corner(f, 10)
    local fStroke = stroke(f, C.line, 1, 0.6)
    regTheme(function() fStroke.Color = C.line end)
    return new("TextLabel", {
        Text = "",
        Font = Enum.Font.Code,
        TextSize = 11,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -20, 1, -20),
        Position = UDim2.fromOffset(10, 10),
        ZIndex = 7,
    }, f)
end

function UI.notify(text, duration)
    if not UI.gui then return end
    local holder = UI._toasts
    if not holder then
        holder = new("Frame", {
            Name = "Toasts",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(1, 1),
            Position = UDim2.new(1, -16, 1, -16),
            Size = UDim2.fromOffset(280, 300),
            ZIndex = 20,
        }, UI.gui)
        local l = new("UIListLayout", {
            Padding = UDim.new(0, 8),
            VerticalAlignment = Enum.VerticalAlignment.Bottom,
        }, holder)
        l.HorizontalAlignment = Enum.HorizontalAlignment.Right
        UI._toasts = holder
    end
    local t = new("TextLabel", {
        Text = "  " .. UI.tr(text),
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 36),
        TextWrapped = true,
        ZIndex = 21,
    }, holder)
    corner(t, 10)
    stroke(t, C.glow, 1, 0.5)
    new("Frame", {
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
        Size = UDim2.new(0, 3, 0, 24),
        Position = UDim2.new(0, 0, 0.5, -12),
        ZIndex = 22,
    }, t)
    task.delay(duration or 3, function()
        if t then t:Destroy() end
    end)
    return t
end

function UI.stop()
    if UI.gui then UI.gui:Destroy() end
    UI.tabs              = {}
    UI._current          = nil
    UI._themeAppliers    = {}
    UI._themePickerAdded = false
    UI._toasts           = nil
end

return UI
