-- language: Luau, file: src/ui.lua, target: KzuHUB
-- *KzuHUB UI — theme 4 màu, icon ":3", minimize về ":3"*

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

UI.TR = {
    ["Thông tin"]              = "Thông tin",
    ["Farm"]               = "Farm",
    ["Farm 2"]             = "Farm 2",
    ["Farm 3"]             = "Farm 3",
    ["Chiến đấu (PVP)"]        = "Đấu (PVP)",
    ["Dịch chuyển"]               = "Dịch chuyển",
    ["Di chuyển qua biển"]     = "Đổi biển",
    ["Trái"]               = "Trái",
    ["Cửa hàng"]             = "Shop",
    ["Cửa hàng 2"]           = "Shop 2",
    ["Cửa hàng 3"]           = "Shop 3",
    ["Raid / Sự kiện"]       = "Raid / Sự kiện",
    ["Đặc biệt"]               = "Nâng cao",
    ["Người chơi"]             = "Người chơi",
    ["Cài đặt"]             = "Cài đặt",
    ["Lưu"]              = "Log",
    ["Bật"]                = "Bật",
    ["Tắt"]                 = "Tắt",
    ["Bật"]          = "Bật",
    ["Tốc độ"]            = "Tốc độ",
    ["Lực nhảy"]          = "Lực nhảy",
    ["Dịch tới"]             = "Dịch tới",
    ["Chọn"]               = "Chọn",
    ["Bắt đầu"]               = "Bắt đầu",
    ["Dừng"]                = "Dừng",
    ["Tự động"]           = "Tự động",
    ["Tự động"]               = "Tự động",
    ["Boss"]                 = "Boss",
    ["Cấp"]               = "Cấp",
    ["Shop"]                = "Shop",
    ["Mua"]                = "Mua",
    ["Hồi sinh"]                = "Hồi sinh",
    ["Chết"]                 = "Chết",
    ["Máu"]               = "Máu",
    ["Sát thương"]               = "Sát thương",
    ["Sát thương"]         = "Sát thương",
    ["Tầm"]                = "Tầm",
    ["Tốc độ đánh"]       = "Tốc đánh",
    ["Tấn công"]               = "Đánh",
    ["Đánh tụ"]                 = "Đánh tụ",
    ["Farm cấp"]          = "Farm cấp",
    ["Farm Boss"]            = "Farm boss",
    ["Nhặt đồ"]             = "Nhặt đồ",
    ["Bán"]                 = "Bán",
    ["Danh sách"]              = "Danh sách",
    ["Mở menu"]             = "Mở menu",
    ["Đóng menu"]              = "Đóng menu",
    ["Hiển thị"]                = "Hiển thị",
    ["Ẩn"]                = "Ẩn",
    ["Màu"]                  = "Màu",
    ["Kích cỡ"]                = "Kích cỡ",
    ["Vị trí"]             = "Vị trí",
    ["Độ cao"]             = "Độ cao",
    ["Bay"]                 = "Bay",
    ["Đi trên nước"]           = "Đi trên nước",
    ["Xuyên tường"]             = "Xuyên tường",
    ["Bất tử"]              = "Bất tử",
    ["Camera"]               = "Camera",
    ["Âm thanh"]               = "Âm thanh",
    ["환생"]                = "Tái sinh",
    ["Chọn trái"]          = "Chọn trái",
    ["Trái ngẫu nhiên"]           = "Trái ngẫu nhiên",
    ["Luyện"]                = "Luyện",
    ["Thức tỉnh"]                = "Thức tỉnh",
    ["Chiêu cuối"]           = "Chiêu cuối",
    ["Kỹ năng"]                = "Kỹ năng",
    ["Vũ khí"]               = "Vũ khí",
    ["Kiếm"]                 = "Kiếm",
    ["Súng"]                 = "Súng",
    ["Dao"]                 = "Dao",
    ["주먹"]                = "Nắm đấm",
}

local function tr(s)
    if type(s) ~= "string" then return s end
    local v = UI.TR[s]
    if v then return v end
    local out = s
    for k, v2 in pairs(UI.TR) do
        if out:find(k, 1, true) then
            out = out:gsub(k, v2)
        end
    end
    return out
end
UI.tr = tr

function UI.addTranslations(tbl)
    if type(tbl) ~= "table" then return end
    for k, v in pairs(tbl) do
        UI.TR[k] = v
    end
end

local THEMES = {
    ["Đỏ"]   = { accent = Color3.fromRGB(230,  70,  90), glow = Color3.fromRGB(180,  40,  60) },
    ["Xanh"] = { accent = Color3.fromRGB( 70, 200, 255), glow = Color3.fromRGB( 45, 150, 220) },
    ["Vàng"] = { accent = Color3.fromRGB(250, 210,  80), glow = Color3.fromRGB(200, 160,  50) },
    ["Tím"]  = { accent = Color3.fromRGB(190,  92, 255), glow = Color3.fromRGB(137,  55, 255) },
}
local THEME_ORDER   = { "Đỏ", "Xanh", "Vàng", "Tím" }
local DEFAULT_THEME = "Xanh"
UI._currentTheme    = DEFAULT_THEME

local C = {
    bg     = Color3.fromRGB(10, 12, 16),
    side   = Color3.fromRGB(14, 17, 23),
    panel  = Color3.fromRGB(22, 27, 36),
    line   = Color3.fromRGB(40, 55, 72),
    accent = THEMES[DEFAULT_THEME].accent,
    glow   = THEMES[DEFAULT_THEME].glow,
    text   = Color3.fromRGB(235, 242, 250),
    dim    = Color3.fromRGB(130, 148, 170),
    danger = Color3.fromRGB(230,  90,  90),
    warn   = Color3.fromRGB(240, 200,  80),
    ok     = Color3.fromRGB(110, 220, 140),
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
    UI._currentTheme = name
    applyThemeAll()
end
function UI.getTheme() return UI._currentTheme end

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
local function corner(o, r) new("UICorner", { CornerRadius = UDim.new(0, r or 6) }, o) end
local function stroke(o, color, thickness, transparency)
    return new("UIStroke", {
        Color = color or C.glow,
        Thickness = thickness or 1.5,
        Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, o)
end
local function gradient(o, c1, c2, rot)
    return new("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, c1 or Color3.fromRGB(14, 18, 26)),
            ColorSequenceKeypoint.new(1, c2 or Color3.fromRGB(8, 12, 18)),
        }),
        Rotation = rot or 115,
    }, o)
end
local function tween(obj, time, props)
    local t = Tween:Create(obj, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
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

    -- ========== QUICK TOGGLE — ":3" thay vì icon ==========
    local quickToggle = new("TextButton", {
        Name = "OpenCloseIcon",
        Text = ICON_TEXT,
        Font = Enum.Font.GothamBold,
        TextSize = 18,
        TextColor3 = C.text,
        AutoButtonColor = true,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -18, 1, -18),
        Size = UDim2.fromOffset(46, 46),
    }, quickGui)
    corner(quickToggle, 13)
    local qStroke = stroke(quickToggle, C.glow, 2, 0.1)
    regTheme(function()
        qStroke.Color = C.glow
        quickToggle.TextColor3 = C.text
    end)
    gradient(quickToggle, Color3.fromRGB(24, 32, 44), Color3.fromRGB(14, 20, 30), 135)

    local qDragging, qMoved, qStart, qPos = false, false, nil, nil
    Core.track(quickToggle.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1
            or i.UserInputType == Enum.UserInputType.Touch then
            qDragging, qMoved, qStart, qPos = true, false, i.Position, quickToggle.Position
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
        end
    end))
    quickToggle.MouseButton1Click:Connect(function()
        if not qMoved then gui.Enabled = not gui.Enabled end
        qMoved = false
    end)

    -- ========== HALO ==========
    local halo = new("Frame", {
        Name = "Glow",
        Size = UDim2.fromOffset(652, 442),
        Position = UDim2.fromScale(0.5, 0.5),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 0,
    }, gui)
    corner(halo, 13)
    local haloStroke = stroke(halo, C.glow, 6, 0.7)
    regTheme(function() haloStroke.Color = C.glow end)

    -- ========== ROOT ==========
    local root = new("Frame", {
        Name = "Root",
        Size = UDim2.fromOffset(640, 430),
        Position = UDim2.fromScale(0.5, 0.5),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = C.bg,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, gui)
    corner(root, 10)
    local rootStroke = stroke(root, C.accent, 2, 0.1)
    regTheme(function() rootStroke.Color = C.accent end)
    gradient(root)

    -- ========== HEADER ==========
    local header = new("Frame", {
        Name = "Header",
        Size = UDim2.new(1, 0, 0, 56),
        BackgroundTransparency = 1,
    }, root)

    local headerLine = new("Frame", {
        Name = "HeaderLine",
        BackgroundColor3 = C.glow,
        BorderSizePixel = 0,
        Size = UDim2.new(1, -24, 0, 1),
        Position = UDim2.new(0, 12, 1, -1),
        BackgroundTransparency = 0.3,
    }, header)
    regTheme(function() headerLine.BackgroundColor3 = C.glow end)

    -- Logo ":3"
    local logoWrap = new("Frame", {
        Name = "Logo",
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(36, 36),
        Position = UDim2.fromOffset(12, 10),
    }, header)
    corner(logoWrap, 10)
    local logoStroke = stroke(logoWrap, C.glow, 1.5, 0.15)
    regTheme(function() logoStroke.Color = C.glow end)
    gradient(logoWrap, Color3.fromRGB(28, 38, 52), Color3.fromRGB(16, 22, 30), 135)

    local logoText = new("TextLabel", {
        Name = "LogoText",
        Text = ICON_TEXT,
        Font = Enum.Font.GothamBold,
        TextSize = 16,
        TextColor3 = C.accent,
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Center,
        ZIndex = 2,
    }, logoWrap)
    regTheme(function() logoText.TextColor3 = C.accent end)

    local titleLbl = new("TextLabel", {
        Name = "Title",
        Text = "KzuHUB",
        Font = Enum.Font.GothamBold,
        TextSize = 18,
        TextColor3 = C.accent,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -160, 0, 22),
        Position = UDim2.fromOffset(58, 10),
    }, header)
    regTheme(function() titleLbl.TextColor3 = C.accent end)

    new("TextLabel", {
        Name = "Subtitle",
        Text = "Blox Fruits Hub",
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextColor3 = C.dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -160, 0, 16),
        Position = UDim2.fromOffset(58, 32),
    }, header)

    -- ToggleIcon ":3"
    local toggleIcon = new("TextButton", {
        Name = "ToggleIcon",
        Text = ICON_TEXT,
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        TextColor3 = C.text,
        AutoButtonColor = true,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(30, 30),
        Position = UDim2.new(1, -132, 0, 13),
    }, header)
    corner(toggleIcon, 8)
    local toggleIconStroke = stroke(toggleIcon, C.glow, 1.5, 0.2)
    regTheme(function() toggleIconStroke.Color = C.glow end)
    toggleIcon.MouseButton1Click:Connect(function() gui.Enabled = not gui.Enabled end)

    local function dot(color, x)
        return new("TextButton", {
            Text = "",
            AutoButtonColor = true,
            BackgroundColor3 = color,
            BorderSizePixel = 0,
            Size = UDim2.fromOffset(12, 12),
            Position = UDim2.new(1, x, 0, 16),
        }, header)
    end
    local green    = dot(C.ok, -66);    corner(green, 6)
    local minBtn   = dot(C.warn, -46);  corner(minBtn, 6)
    local closeBtn = dot(C.danger, -26); corner(closeBtn, 6)

    -- ========== SIDEBAR ==========
    local side = new("Frame", {
        Name = "Side",
        Size = UDim2.new(0, 176, 1, -56),
        Position = UDim2.fromOffset(0, 56),
        BackgroundColor3 = C.side,
        BorderSizePixel = 0,
    }, root)
    stroke(side, C.line, 1, 0.2)

    local searchWrap = new("Frame", {
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Size = UDim2.new(1, -20, 0, 30),
        Position = UDim2.fromOffset(10, 8),
    }, side)
    corner(searchWrap, 6)
    local searchStroke = stroke(searchWrap, C.glow, 1, 0.3)
    regTheme(function() searchStroke.Color = C.glow end)

    local search = new("TextBox", {
        PlaceholderText = "Tìm tab...",
        Text = "",
        ClearTextOnFocus = false,
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextColor3 = C.text,
        PlaceholderColor3 = C.dim,
        BackgroundTransparency = 1,
        TextXAlignment = Enum.TextXAlignment.Left,
        Size = UDim2.new(1, -16, 1, 0),
        Position = UDim2.fromOffset(8, 0),
    }, searchWrap)

    local tabList = new("ScrollingFrame", {
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 3,
        Size = UDim2.new(1, 0, 1, -46),
        Position = UDim2.fromOffset(0, 46),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, side)
    new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }, tabList)
    new("UIPadding", {
        PaddingLeft = UDim.new(0, 8),
        PaddingRight = UDim.new(0, 8),
        PaddingTop = UDim.new(0, 4),
    }, tabList)
    UI._tabList = tabList

    local content = new("Frame", {
        Name = "Content",
        Size = UDim2.new(1, -176, 1, -56),
        Position = UDim2.fromOffset(176, 56),
        BackgroundTransparency = 1,
    }, root)
    UI._pages = content

    search:GetPropertyChangedSignal("Text"):Connect(function()
        UI._searchQ = search.Text:lower()
        UI.refreshTabs()
    end)

    -- ========== DRAG ==========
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

    -- ========== MINIMIZE OVERLAY — ":3" ==========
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
        TextXAlignment = Enum.TextXAlignment.Center,
        TextYAlignment = Enum.TextYAlignment.Center,
    }, root)
    regTheme(function() minOverlay.TextColor3 = C.accent end)

    local minimized = false
    local function setMinimized(v)
        minimized = v and true or false
        side.Visible    = not minimized
        content.Visible = not minimized
        header.Visible  = not minimized
        minOverlay.Visible = minimized
        tween(root, 0.18, {
            Size = minimized and UDim2.fromOffset(100, 50) or UDim2.fromOffset(640, 430),
        })
        tween(halo, 0.18, {
            Size = minimized and UDim2.fromOffset(112, 62) or UDim2.fromOffset(652, 442),
        })
    end

    Core.track(minBtn.MouseButton1Click:Connect(function() setMinimized(true) end))
    Core.track(minOverlay.MouseButton1Click:Connect(function()
        if minimized then setMinimized(false) end
    end))

    Core.track(closeBtn.MouseButton1Click:Connect(function() Core.unload() end))
    Core.track(UIS.InputBegan:Connect(function(i, gpe)
        if not gpe and i.KeyCode == TOGGLE_KEY then
            gui.Enabled = not gui.Enabled
        end
    end))

    Core.info("KzuHUB UI built — toggle:", TOGGLE_KEY.Name, "theme:", UI._currentTheme)
    return UI
end

function UI.addTab(name, desc, sea)
    local btn = new("TextButton", {
        Name = name,
        Text = "",
        AutoButtonColor = false,
        BackgroundColor3 = C.side,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 46),
        Visible = seaMatches(sea, UI._currentSea),
    }, UI._tabList)
    corner(btn, 6)

    new("TextLabel", {
        Name = "Name",
        Text = TAB_LABELS[name] or tr(name),
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -16, 0, 18),
        Position = UDim2.fromOffset(10, 5),
    }, btn)

    new("TextLabel", {
        Name = "Desc",
        Text = tr(desc or ""),
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextColor3 = C.dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.new(1, -16, 0, 14),
        Position = UDim2.fromOffset(10, 24),
    }, btn)

    local page = new("ScrollingFrame", {
        Name = name,
        Visible = false,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 1, 0),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 4,
    }, UI._pages)
    new("UIListLayout", { Padding = UDim.new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder }, page)
    new("UIPadding", {
        PaddingTop = UDim.new(0, 6),
        PaddingLeft = UDim.new(0, 14),
        PaddingRight = UDim.new(0, 14),
    }, page)

    btn.MouseButton1Click:Connect(function() UI.select(name) end)
    UI.tabs[name] = { button = btn, page = page, sea = sea }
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
        local display = (TAB_LABELS[name] or tr(name)):lower()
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
        t.button.BackgroundColor3 = on and C.panel or C.side
        local lbl = t.button:FindFirstChild("Name")
        if lbl then lbl.TextColor3 = on and C.accent or C.text end
    end
    UI._current = name
end

regTheme(function()
    for name, t in pairs(UI.tabs) do
        local on = (name == UI._current)
        t.button.BackgroundColor3 = on and C.panel or C.side
        local lbl = t.button:FindFirstChild("Name")
        if lbl then lbl.TextColor3 = on and C.accent or C.text end
    end
end)

local function rowBase(page, h, title, desc)
    local f = new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, h or 50),
    }, page)
    new("TextLabel", {
        Name = "Title",
        Text = tr(title or ""),
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -150, 0, 18),
        Position = UDim2.fromOffset(2, desc and 8 or 16),
    }, f)
    if desc then
        new("TextLabel", {
            Name = "Desc",
            Text = tr(desc),
            Font = Enum.Font.GothamBold,
            TextSize = 12,
            TextColor3 = C.dim,
            TextXAlignment = Enum.TextXAlignment.Left,
            BackgroundTransparency = 1,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Size = UDim2.new(1, -150, 0, 15),
            Position = UDim2.fromOffset(2, 27),
        }, f)
    end
    new("Frame", {
        BackgroundColor3 = C.line,
        BackgroundTransparency = 0.4,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 1),
        Position = UDim2.new(0, 0, 1, -1),
    }, f)
    return f
end

function UI.section(page, title)
    local f = new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 28),
    }, page)
    local lbl = new("TextLabel", {
        Text = tr(title),
        Font = Enum.Font.GothamBold,
        TextSize = 11,
        TextColor3 = C.accent,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Bottom,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 1, -4),
    }, f)
    regTheme(function() lbl.TextColor3 = C.accent end)
    return f
end

function UI.button(page, title, desc, cb)
    local f = rowBase(page, 50, title, desc)
    new("TextLabel", {
        Text = "›",
        Font = Enum.Font.GothamBold,
        TextSize = 22,
        TextColor3 = C.dim,
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(24, 50),
        Position = UDim2.new(1, -26, 0, 0),
    }, f)
    local hit = new("TextButton", {
        Text = "",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 1, 0),
        ZIndex = 3,
    }, f)
    hit.MouseButton1Click:Connect(function()
        if cb then cb() end
    end)
    return hit
end

function UI.toggle(page, title, desc, default, cb)
    local f = rowBase(page, 50, title, desc)
    local knob = new("TextButton", {
        Text = "",
        AutoButtonColor = false,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(42, 22),
        Position = UDim2.new(1, -50, 0.5, -11),
    }, f)
    corner(knob, 11)
    stroke(knob, C.line, 1, 0.3)

    local dot = new("Frame", {
        BackgroundColor3 = C.dim,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(16, 16),
        Position = UDim2.fromOffset(3, 3),
    }, knob)
    corner(dot, 8)

    local state = default and true or false
    local api = {}

    regTheme(function()
        knob.BackgroundColor3 = state and C.accent or C.panel
        dot.BackgroundColor3 = state and Color3.new(1, 1, 1) or C.dim
    end)

    function api.Set(v)
        state = v and true or false
        tween(dot, 0.15, {
            Position = state and UDim2.new(1, -19, 0, 3) or UDim2.fromOffset(3, 3),
        })
        knob.BackgroundColor3 = state and C.accent or C.panel
        dot.BackgroundColor3 = state and Color3.new(1, 1, 1) or C.dim
        if cb then cb(state) end
    end
    function api.Get() return state end

    knob.MouseButton1Click:Connect(function() api.Set(not state) end)
    if state then api.Set(true) end
    register(page, title, api)
    return api
end

function UI.slider(page, title, desc, min, max, default, cb)
    local f = rowBase(page, 62, title, desc)
    local val = new("TextLabel", {
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextColor3 = C.accent,
        TextXAlignment = Enum.TextXAlignment.Right,
        BackgroundTransparency = 1,
        Size = UDim2.fromOffset(60, 18),
        Position = UDim2.new(1, -62, 0, 8),
    }, f)
    regTheme(function() val.TextColor3 = C.accent end)

    local track = new("Frame", {
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Size = UDim2.new(1, -4, 0, 6),
        Position = UDim2.new(0, 2, 1, -14),
    }, f)
    corner(track, 3)

    local fill = new("Frame", {
        BackgroundColor3 = C.accent,
        BorderSizePixel = 0,
        Size = UDim2.new(0, 0, 1, 0),
    }, track)
    corner(fill, 3)
    regTheme(function() fill.BackgroundColor3 = C.accent end)

    local value = math.clamp(default or min, min, max)
    local api = {}

    function api.Set(v)
        value = math.clamp(math.floor(v + 0.5), min, max)
        local a = (max > min) and (value - min) / (max - min) or 0
        fill.Size = UDim2.new(a, 0, 1, 0)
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
        end
    end))

    api.Set(value)
    register(page, title, api)
    return api
end

function UI.dropdown(page, title, desc, options, cb, default)
    local ROW, ITEM = 50, 26
    local listH = math.min(#options, 6) * ITEM
    local f = rowBase(page, ROW, title, desc)
    f.ClipsDescendants = false

    local current = default or options[1]
    local btn = new("TextButton", {
        Text = tostring(tr(current)) .. "  ▾",
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Right,
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Size = UDim2.fromOffset(150, ROW),
        Position = UDim2.new(1, -152, 0, 0),
        ZIndex = 3,
    }, f)

    local list = new("ScrollingFrame", {
        Visible = false,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        ZIndex = 6,
        Size = UDim2.new(1, -4, 0, listH),
        Position = UDim2.new(0, 2, 0, ROW - 4),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 4,
    }, f)
    corner(list, 6)
    stroke(list, C.line, 1, 0.3)
    new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, list)

    local api = { Get = function() return current end, frame = f }

    local function setOpen(v)
        list.Visible = v
        f.Size = UDim2.new(1, 0, 0, v and (ROW + listH) or ROW)
    end

    function api.Set(opt)
        current = opt
        btn.Text = tostring(tr(opt)) .. "  ▾"
        if cb then cb(opt) end
    end

    for _, opt in ipairs(options) do
        local o = new("TextButton", {
            Text = "  " .. tostring(tr(opt)),
            Font = Enum.Font.GothamBold,
            TextSize = 12,
            TextColor3 = C.text,
            TextXAlignment = Enum.TextXAlignment.Left,
            BackgroundColor3 = C.panel,
            BorderSizePixel = 0,
            AutoButtonColor = true,
            Size = UDim2.new(1, 0, 0, ITEM),
            ZIndex = 7,
        }, list)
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
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 30),
    }, page)
    corner(f, 6)
    new("TextLabel", {
        Text = tr(label),
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextColor3 = C.dim,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        Size = UDim2.new(0.45, -12, 1, 0),
        Position = UDim2.fromOffset(12, 0),
    }, f)
    local v = new("TextLabel", {
        Text = "",
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Right,
        BackgroundTransparency = 1,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.new(0.55, -12, 1, 0),
        Position = UDim2.new(0.45, 0, 0, 0),
    }, f)
    new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 4) }, page)
    return v
end

function UI.textbox(page, placeholder, cb)
    local f = rowBase(page, 44)
    local box = new("TextBox", {
        PlaceholderText = tr(placeholder or ""),
        Text = "",
        ClearTextOnFocus = false,
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextColor3 = C.text,
        PlaceholderColor3 = C.dim,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        TextXAlignment = Enum.TextXAlignment.Left,
        Size = UDim2.new(1, -4, 0, 30),
        Position = UDim2.new(0, 2, 0, 7),
    }, f)
    corner(box, 6)
    new("UIPadding", { PaddingLeft = UDim.new(0, 8) }, box)
    box.FocusLost:Connect(function(enter)
        if cb then cb(box.Text, enter) end
    end)
    return box
end

function UI.output(page)
    local f = new("Frame", {
        Size = UDim2.new(1, 0, 0, 220),
        BackgroundColor3 = C.side,
        BorderSizePixel = 0,
    }, page)
    corner(f, 6)
    stroke(f, C.line, 1, 0.4)
    return new("TextLabel", {
        Text = "",
        Font = Enum.Font.Code,
        TextSize = 11,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -12, 1, -12),
        Position = UDim2.fromOffset(6, 6),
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
            Position = UDim2.new(1, -12, 1, -12),
            Size = UDim2.fromOffset(260, 300),
        }, UI.gui)
        local l = new("UIListLayout", {
            Padding = UDim.new(0, 6),
            VerticalAlignment = Enum.VerticalAlignment.Bottom,
        }, holder)
        l.HorizontalAlignment = Enum.HorizontalAlignment.Right
        UI._toasts = holder
    end
    local t = new("TextLabel", {
        Text = "  " .. tr(text),
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundColor3 = C.panel,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 32),
        TextWrapped = true,
    }, holder)
    corner(t, 6)
    stroke(t, C.glow, 1, 0.3)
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
