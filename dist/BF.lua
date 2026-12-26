-- BUILT FILE - do not edit. Edit src/ then run scripts/build.py

local genv = (getgenv and getgenv()) or _G

genv.__BF_CORE = (function()
-- Core: config, in-memory logs, and lifecycle (connections/threads/modules) cleaned up on unload.
local Core = {}
Core.config = {}
Core.logs = {}
Core._conns = {}
Core._threads = {}
Core._cleanups = {}
Core.modules = {}

local LOG_CAP = 2000
local spawn = (task and task.spawn) or function(f, ...) return coroutine.wrap(f)(...) end
local cancel = task and task.cancel

Core.config = {
    prefix = "[BF]",
    verbose = true,
    logToFile = false,
}
function Core.configure(overrides)
    for k, v in pairs(overrides or {}) do Core.config[k] = v end
    return Core.config
end

function Core.log(level, ...)
    local n = select("#", ...)
    local parts = table.create and table.create(n) or {}
    for i = 1, n do parts[i] = tostring((select(i, ...))) end
    local msg = table.concat(parts, " ")
    local now = (os.clock and os.clock()) or 0
    Core.logs[#Core.logs + 1] = { t = now, level = level, msg = msg }
    if #Core.logs > LOG_CAP then table.remove(Core.logs, 1) end
    if Core.config.verbose then print(("%s %s: %s"):format(Core.config.prefix, level, msg)) end
    if Core.config.logToFile and writefile and appendfile then
        pcall(appendfile, "bf_script.log", ("%.2f %s %s\n"):format(now, level, msg))
    end
    return msg
end
function Core.info(...) return Core.log("INFO", ...) end
function Core.warn(...) return Core.log("WARN", ...) end
function Core.dumpLogs()
    local out = {}
    for i, e in ipairs(Core.logs) do out[i] = ("%.2f %s %s"):format(e.t, e.level, e.msg) end
    return table.concat(out, "\n")
end

function Core.track(conn)
    Core._conns[#Core._conns + 1] = conn
    return conn
end
function Core.spawn(fn, ...)
    local th = spawn(fn, ...)
    Core._threads[#Core._threads + 1] = th
    return th
end
function Core.onCleanup(fn)
    Core._cleanups[#Core._cleanups + 1] = fn
end
function Core.register(name, mod)
    Core.modules[name] = mod
    return mod
end

local HttpService = game:GetService("HttpService")
local CONFIG_FILE = "BF_config.json"
function Core.gatherConfig()
    local t = {}
    local ui = Core.modules.ui
    if ui and ui._controls then
        for key, c in pairs(ui._controls) do
            local ok, v = pcall(c.get)
            if ok and v ~= nil then t[key] = v end
        end
    end
    return t
end
function Core.applyConfig(data)
    local ui = Core.modules.ui
    if not (ui and ui._controls) then return end
    for key, v in pairs(data or {}) do
        local c = ui._controls[key]
        if c then pcall(c.set, v) end
    end
end
function Core.saveConfig(file)
    if not writefile then return false, "no writefile" end
    local ok, s = pcall(function() return HttpService:JSONEncode(Core.gatherConfig()) end)
    if not ok then return false, "encode failed" end
    local wok = pcall(writefile, file or CONFIG_FILE, s)
    return wok
end
function Core.loadConfig(file)
    file = file or CONFIG_FILE
    if not (isfile and readfile) then return false, "no readfile" end
    local ok = pcall(isfile, file)
    if not (ok and isfile(file)) then return false, "no file" end
    local rok, data = pcall(function() return HttpService:JSONDecode(readfile(file)) end)
    if rok and type(data) == "table" then Core.applyConfig(data); return true end
    return false, "decode failed"
end

local LAST_FILE = "BF_lastcfg.txt"
local function cfgFile(name) return "BF_cfg_" .. name .. ".json" end
function Core.listConfigs()
    local names = {}
    if not listfiles then return names end
    local ok, files = pcall(listfiles, "")
    if not ok or not files then ok, files = pcall(listfiles, ".") end
    if files then
        for _, f in ipairs(files) do
            local n = tostring(f):match("BF_cfg_(.+)%.json$")
            if n then names[#names + 1] = n end
        end
    end
    return names
end
function Core.saveNamedConfig(name)
    if not writefile or not name or name == "" then return false end
    local ok, s = pcall(function() return HttpService:JSONEncode(Core.gatherConfig()) end)
    if not ok then return false end
    local wok = pcall(writefile, cfgFile(name), s)
    if wok then pcall(writefile, LAST_FILE, name) end
    return wok
end
function Core.loadNamedConfig(name)
    if not name or name == "" or not (isfile and readfile) then return false end
    local f = cfgFile(name)
    if not (pcall(isfile, f) and isfile(f)) then return false end
    local rok, data = pcall(function() return HttpService:JSONDecode(readfile(f)) end)
    if rok and type(data) == "table" then
        Core.applyConfig(data)
        if writefile then pcall(writefile, LAST_FILE, name) end
        return true
    end
    return false
end
function Core.loadLastConfig()
    if not (isfile and readfile) then return false end
    if not (pcall(isfile, LAST_FILE) and isfile(LAST_FILE)) then return false end
    local ok, name = pcall(readfile, LAST_FILE)
    if ok and name and name ~= "" then return Core.loadNamedConfig(name) end
    return false
end

function Core.unload()
    for _, m in pairs(Core.modules) do
        if type(m) == "table" and type(m.stop) == "function" then pcall(m.stop) end
    end
    for _, fn in ipairs(Core._cleanups) do pcall(fn) end
    for _, c in ipairs(Core._conns) do pcall(function() c:Disconnect() end) end
    for _, th in ipairs(Core._threads) do if cancel then pcall(cancel, th) end end
    Core._conns, Core._threads, Core._cleanups, Core.modules = {}, {}, {}, {}
    Core.info("unloaded")
end

function Core.selfTest()
    Core.configure({ verbose = false })
    assert(Core.config.verbose == false, "configure override")
    Core.info("hello", 42)
    assert(Core.logs[#Core.logs].msg == "hello 42", "log join")
    local closed = 0
    Core.track({ Disconnect = function() closed = closed + 1 end })
    Core.onCleanup(function() closed = closed + 1 end)
    local ran = false
    Core.register("t", { stop = function() ran = true end })
    Core.unload()
    assert(ran, "module.stop called")
    assert(closed == 2, "conn + cleanup fired")
    assert(next(Core.modules) == nil and #Core._conns == 0, "state cleared")
    Core.configure({ verbose = true })
    print("core.selfTest OK")
    return true
end

return Core
end)()

genv.__BF_UI = (function()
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
end)()

genv.__BF_TELEPORT = (function()
-- Teleport: CFrame-tween fly, island/boss lists per sea, waypoints, auto sea travel.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local LP = Players.LocalPlayer

local M = {}
M.config = { speed = 200 }   -- studs/s; 200 suits the huge Sea 3 map. Drop to ~100 if anti-cheat kicks/loopbacks.
M._tween = nil
M.waypoints = {}

M.islands = {
    { name = "Middle Town",        pos = Vector3.new(-1193.9, 12, -549.8) },
    { name = "Pirate Starter",     pos = Vector3.new(1038, 15, 1550) },
    { name = "Marine Starter",     pos = Vector3.new(-2674.5, 32.1, 2187.0) },
    { name = "Jungle",             pos = Vector3.new(-1866.3, 29.9, 21.6) },
    { name = "Buggy Island",       pos = Vector3.new(-981.0, 30.4, 3966.8) },
    { name = "Desert Island",      pos = Vector3.new(999.9, 7.6, 4490.3) },
    { name = "Snow Island",        pos = Vector3.new(1519.5, 78.0, -1510.9) },
    { name = "Marineford",         pos = Vector3.new(-4763.7, 13.4, 4288.8) },
    { name = "Sky Islands",        pos = Vector3.new(-4973.7, 280.7, -1119.4) },
    { name = "Mob Island (Saber)", pos = Vector3.new(-1527.2, 34.1, -33.2) },
    { name = "Impel Down",         pos = Vector3.new(5278.6, 7.1, 391.6) },
    { name = "Colosseum",          pos = Vector3.new(-1973.1, 9.0, -2744.9) },
    { name = "Volcano",            pos = Vector3.new(-5623.8, 17.0, 8314.1) },
    { name = "Fishman Island",     pos = Vector3.new(3894.3, 4.0, -1915.2) },
    { name = "Upper Sky Islands",  pos = Vector3.new(-6040.2, 5468.0, 1734.2) },
    { name = "Water 7",            pos = Vector3.new(5430.4, 78.0, 3953.6) },
}
M.islands2 = {
    { name = "Kingdom of Rose",  pos = Vector3.new(-195.1, 155.3, 279.9) },
    { name = "Café",             pos = Vector3.new(-380.4, 72.8, 303.2) },
    { name = "Mansion",          pos = Vector3.new(-393.3, 367.3, 687.5) },
    { name = "Colosseum",        pos = Vector3.new(-1836.4, 72.8, 1360.2) },
    { name = "Swan's Room",      pos = Vector3.new(2293.7, 12.5, 663.1) },
    { name = "Factory",          pos = Vector3.new(431.0, 238.4, -433.2) },
    { name = "Green Zone",       pos = Vector3.new(-2340.8, 155.3, -3396.3) },
    { name = "Dark Arena",       pos = Vector3.new(3807.1, 11.8, -3452.2) },
    { name = "Graveyard Island", pos = Vector3.new(-5577.9, 87.6, -782.2) },
    { name = "Snow Mountain",    pos = Vector3.new(856.2, 50.3, -5278.3) },
    { name = "Hot and Cold",     pos = Vector3.new(-5734.3, 49.4, -5146.4) },
    { name = "Cursed Ship",      pos = Vector3.new(900.9, 144.0, 33072.6) },
    { name = "Ice Castle",       pos = Vector3.new(6062.3, 155.3, -6880.9) },
    { name = "Forgotten Island", pos = Vector3.new(-3194.2, 155.3, -10795.3) },
}
M.bosses2 = {
    { name = "Diamond", pos = Vector3.new(-1711.4, 206.0, -97.1) },
    { name = "Jeremy", pos = Vector3.new(2338.0, 451.4, 700.1) },
    { name = "Smoke Admiral", pos = Vector3.new(-4857.4, 233.7, -5583.2) },
    { name = "Awakened Ice Admiral", pos = Vector3.new(6551.8, 325.3, -6989.9) },
    { name = "rip_indra", pos = Vector3.new(-26952.3, 21.5, 329.4) },
}
M.islands3 = {
    { name = "Port Town",              pos = Vector3.new(-610.4, 57.8, 6436.3) },
    { name = "Dragon Dojo",            pos = Vector3.new(5704.4, 1168.1, 937.0) },
    { name = "Castle on the Sea",      pos = Vector3.new(-5436.6, 815.6, -2701.7) },
    { name = "Floating Turtle",        pos = Vector3.new(-12164.6, -548.9, -8454.9) },
    { name = "Friendly Arena",         pos = Vector3.new(5012.8, 72.8, -1570.6) },
    { name = "Great Tree",             pos = Vector3.new(3036.3, 815.6, -7149.9) },
    { name = "Haunted Castle",         pos = Vector3.new(-9530.6, -132.9, 5763.1) },
    { name = "Beautiful Pirate Domain",pos = Vector3.new(5366.6, 71.2, -225.9) },
    { name = "Mansion",                pos = Vector3.new(-12547.7, 290.1, -7487.1) },
    { name = "North Pole",             pos = Vector3.new(-1141.1, 57.8, -14480.7) },
    { name = "Sea of Treats",          pos = Vector3.new(-1505.3, 57.8, -10724.1) },
    { name = "Secret Temple",          pos = Vector3.new(5226.2, 63.5, 858.8) },
    { name = "Tiki Outpost",           pos = Vector3.new(-16641.5, 213.3, 435.4) },
    { name = "Heavenly Dimension",     pos = Vector3.new(-22709.6, 5259.0, 3886.6) },
    { name = "Hell Dimension",         pos = Vector3.new(-22737.6, 5120.0, 2234.6) },
}
M.bosses3 = {
    { name = "Kilo Admiral", pos = Vector3.new(2998.3, 508.8, -7344.3) },
    { name = "Captain Elephant", pos = Vector3.new(-13365.5, 321.2, -8485.0) },
    { name = "Longma", pos = Vector3.new(-10156.2, 337.8, -9445.9) },
    { name = "Cake Queen", pos = Vector3.new(-678.5, 381.9, -11114.3) },
    { name = "Cake Prince", pos = Vector3.new(-2089.9, 4536.9, -14800.0) },
}
M.bosses = {
    { name = "Chef", pos = Vector3.new(-1120.5, 54.7, 4121.2) },
    { name = "Yeti", pos = Vector3.new(1181.7, 104.0, -1616.9) },
    { name = "Mob Boss", pos = Vector3.new(-2880.7, 6.7, 5430.9) },
    { name = "Saber Expert", pos = Vector3.new(-1527.2, 34.1, -33.2) },
    { name = "Warden", pos = Vector3.new(5623.2, 1.4, 733.8) },
    { name = "Magma General", pos = Vector3.new(-5625.7, 55.4, 8623.0) },
    { name = "Fishman Lord", pos = Vector3.new(61352.9, 67.2, 1029.1) },
    { name = "Sky Warlord", pos = Vector3.new(-6271.6, 5472.8, 1887.8) },
    { name = "Cyborg", pos = Vector3.new(6252.4, 9.3, 4941.4) },
    { name = "Ice Admiral", pos = Vector3.new(1212.4, 20.4, -1429.6) },
}

function M.hrp() local ch = LP and LP.Character; return ch and ch:FindFirstChild("HumanoidRootPart") end
function M.cancel() if M._tween then pcall(function() M._tween:Cancel() end); M._tween = nil end end

function M.go(pos)
    local hrp = M.hrp()
    if not hrp then return end
    local dist = (hrp.Position - pos).Magnitude
    local t = math.clamp(dist / math.max(M.config.speed, 1), 0.05, 90)
    M.cancel()
    local tw = TweenService:Create(hrp, TweenInfo.new(t, Enum.EasingStyle.Linear), { CFrame = CFrame.new(pos) })
    M._tween = tw
    tw.Completed:Connect(function() if M._tween == tw then M._tween = nil end end)
    tw:Play()
    if M._core then M._core.info("fly ->", pos) end
    return tw
end

M.secondSea = { captain = Vector3.new(-1130.2, 9.2, 1714.9), level = 700 }

local function commF()
    local r = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
    return r and r:FindFirstChild("CommF_")
end
local function playerLevel()
    local ok, lv = pcall(function() return LP.Data.Level.Value end)
    return (ok and lv) or 0
end

function M.setAutoSecondSea(on)
    M._seaOn = on
    if not (on and M._core) then return end
    M._core.spawn(function()
        local function finish(msg)
            if msg and M._ui then M._ui.notify(msg) end
            M._seaOn = false
            if M._seaToggle and M._seaToggle.Get() then M._seaToggle.Set(false) end
        end
        local lv = playerLevel()
        if lv < M.secondSea.level then
            finish(("Tự động tới Biển 2: requires level %d (you are %d)"):format(M.secondSea.level, lv))
            return
        end
        M.go(M.secondSea.captain + Vector3.new(0, 4, 0))
        for _ = 1, 80 do
            if not M._seaOn then return end
            local h = M.hrp()
            if h and (h.Position - M.secondSea.captain).Magnitude < 25 then break end
            task.wait(0.25)
        end
        local c = commF()
        if c then
            local ok, res = pcall(function() return c:InvokeServer("TravelDressrosa") end)
            if M._core then M._core.info("Tự động tới Biển 2", "TravelDressrosa", "ok=" .. tostring(ok), tostring(res)) end
            finish("Traveling to the Second Sea...")
        else
            finish("Tự động tới Biển 2: remote missing")
        end
    end)
end

M.thirdSea = { level = 1500 }
function M.setAutoThirdSea(on)
    M._sea3On = on
    if not (on and M._core) then return end
    M._core.spawn(function()
        local function finish(msg)
            if msg and M._ui then M._ui.notify(msg) end
            M._sea3On = false
            if M._sea3Toggle and M._sea3Toggle.Get() then M._sea3Toggle.Set(false) end
        end
        local lv = playerLevel()
        if lv < M.thirdSea.level then
            finish(("Tự động tới Biển 3: requires level %d (you are %d)"):format(M.thirdSea.level, lv))
            return
        end
        local c = commF()
        if c then
            local ok, res = pcall(function() return c:InvokeServer("TravelZou") end)
            if M._core then M._core.info("Tự động tới Biển 3", "TravelZou", "ok=" .. tostring(ok), tostring(res)) end
            finish("Traveling to the Third Sea...")
        else
            finish("Tự động tới Biển 3: remote missing")
        end
    end)
end

function M.stop() M.cancel(); M._seaOn, M._sea3On = false, false end

function M.init(Core, UI)
    M._core, M._ui = Core, UI

    -- During a tween: zero velocity + noclip. Never Anchor the char — BF then rejects every hit.
    Core.track(RunService.Heartbeat:Connect(function()
        if M._tween then
            local ch = LP.Character
            local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
            if hrp then hrp.AssemblyLinearVelocity = Vector3.zero end
            if ch then
                for _, part in ipairs(ch:GetDescendants()) do
                    if part:IsA("BasePart") and part.CanCollide then part.CanCollide = false end
                end
            end
        end
    end))

    local page = UI.page("Teleport")

    UI.button(page, "Thông báo vị trí hiện tại", "Hiển thị và lưu tọa độ của bạn", function()
        local hrp = M.hrp()
        if not hrp then UI.notify("Không tìm thấy nhân vật"); return end
        local p = hrp.Position
        UI.notify(("X %.1f   Y %.1f   Z %.1f"):format(p.X, p.Y, p.Z))
        Core.info("pos", ("%.1f, %.1f, %.1f"):format(p.X, p.Y, p.Z))
    end)

    UI.button(page, "Đặt điểm hồi sinh tại đây", "Đặt điểm hồi sinh mới tại vị trí này", function()
        local c = commF()
        if not c then UI.notify("Không tìm thấy hệ thống game"); return end
        local ok, res = pcall(function() return c:InvokeServer("SetSpawnPoint") end)
        local done = ok and res ~= 0 and res ~= nil
        UI.notify(done and "Đã đặt điểm hồi sinh" or "Đặt điểm hồi sinh thất bại (Quá xa điểm hồi sinh hay không)")
        Core.info("SetSpawnPoint", "ok=" .. tostring(ok), tostring(res))
    end)

    local groups = {}
    local function goList(sea, section, label, hint, list)
        local g = groups[sea]; if not g then g = {}; groups[sea] = g end
        g[#g + 1] = UI.section(page, section)
        local names = {}
        for _, e in ipairs(list) do names[#names + 1] = e.name end
        local dd = UI.dropdown(page, label, hint, names, function(_) end)
        g[#g + 1] = dd.frame
        local btn = UI.button(page, "Tới " .. label, "Dịch chuyển tới đó", function()
            for _, e in ipairs(list) do if e.name == dd.Get() then M.go(e.pos + Vector3.new(0, 5, 0)); break end end
        end)
        g[#g + 1] = btn.Parent
    end

    goList("Sea1", "Đảo", "Island", "Bay tới đảo", M.islands)
    goList("Sea1", "Boss", "Boss", "Bay tới Boss", M.bosses)
    goList("Sea2", "Đảo", "Island 2", "Bay tới đảo", M.islands2)
    goList("Sea2", "Boss", "Boss 2", "Bay tới Boss", M.bosses2)
    goList("Sea3", "Đảo", "Island 3", "Bay tới đảo", M.islands3)
    goList("Sea3", "Boss", "Boss 3", "Bay tới Boss", M.bosses3)

    UI.onSea(function(sea)
        for s, g in pairs(groups) do
            for _, fr in ipairs(g) do fr.Visible = (s == sea) end
        end
    end)

    UI.section(page, "Điểm lưu")
    local function addBtn(w) UI.button(page, "Đi: " .. w.name, "Điểm lưu đã lưu", function() M.go(w.pos) end) end
    for _, w in ipairs(M.waypoints) do addBtn(w) end
    local nameBox = UI.textbox(page, "Tên điểm lưu mới...")
    UI.button(page, "Lưu vị trí hiện tại", "Lưu vị trí làm điểm lưu", function()
        local hrp = M.hrp()
        if not hrp then UI.notify("Không tìm thấy nhân vật"); return end
        local name = (nameBox.Text ~= "" and nameBox.Text) or ("WP " .. (#M.waypoints + 1))
        local w = { name = name, pos = hrp.Position }
        M.waypoints[#M.waypoints + 1] = w
        addBtn(w); nameBox.Text = ""
        UI.notify("Đã lưu: " .. name)
    end)

    local seaPage = UI.page("Sea")
    if seaPage then
        UI.section(seaPage, "Biển 2")
        M._seaToggle = UI.toggle(seaPage, "Tự động tới Biển 2",
            "Fly to the Experienced Captain and sail to Sea 2 (requires Lv 700)", false,
            function(s) M.setAutoSecondSea(s) end)
        UI.button(seaPage, "Tới tìm Experienced Captain", "Bay tới NPC Di chuyển tới Sea 2", function()
            M.go(M.secondSea.captain + Vector3.new(0, 4, 0))
        end)
        UI.section(seaPage, "Biển 3")
        M._sea3Toggle = UI.toggle(seaPage, "Tự động tới Biển 3",
            "Sail from Sea 2 to Sea 3 via Mr. Captain (requires Lv 1500)", false,
            function(s) M.setAutoThirdSea(s) end)
    end

    Core.register("teleport", M)
    return M
end

return M
end)()

genv.__BF_COMBAT = (function()
-- Combat: auto-attack, kill aura, aimbot, bounty hunt.
-- Hits = RegisterAttack + RegisterHit, both need a server-validated hitId (see installCapture).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local VIM = game:GetService("VirtualInputManager")
local LP = Players.LocalPlayer

local M = {}
M.config = {
    range = 120, delay = 0.15,
    targetPlayers = true, playerRange = 60,
    fast = false,
    auraRange = 60, losCheck = true,
    aimSmooth = 0.15, aimTarget = "Players", aimRange = 200,
    aimMode = "Auto", selectedPlayer = "", stickyAim = true,
    clickInterval = 0.25,
    keys = { Z = true, X = true, C = false, V = false, F = false },
    followDist = 6, attack1v1 = false,
    spectate = false, aim = false,
    aimWeapons = { Melee = true, Gun = true, Sword = true, Fruit = true },
}
M.lastHitId = nil
M._combo, M._hooked = 0, false
M._mobAuto, M._playerAuto, M._aura, M._autoClick, M._follow = false, false, false, false, false
M._wasSpectate = false

M.bounty = {
    noFriends = true, noCup = true,
    safePct = 20,
    invisKen = false,
    chatKill = false, chatMsg = "gg",
    maxTime = 20,
    team = "Both",
    method = "Nearest",
}
M._bountyOn, M._noStunOn = false, false
M._bountySkip = {}

local function net()
    local mods = RS:FindFirstChild("Modules")
    local n = mods and mods:FindFirstChild("Net")
    if not n then return end
    return n:FindFirstChild("RE/RegisterAttack"), n:FindFirstChild("RE/RegisterHit")
end
local function effDelay() return M.config.fast and 0.08 or M.config.delay end

function M.hrp() local ch = LP and LP.Character; return ch and ch:FindFirstChild("HumanoidRootPart") end

local function isFishingRod(t)
    if not t then return false end
    local tip = t.ToolTip
    return (tip and (tostring(tip):find("Fishing") or tostring(tip):find("Rod"))) or t.Name:find("Rod") ~= nil
end
-- A fishing rod hijacks the RegisterAttack hook, so hits never land: unequip it before attacking.
local function ensureNotRod()
    local ch = LP.Character
    local eq = ch and ch:FindFirstChildOfClass("Tool")
    if eq and isFishingRod(eq) then
        local hum = ch:FindFirstChildOfClass("Humanoid")
        if hum then pcall(function() hum:UnequipTools() end) end
    end
end

local function losClear(fromPos, part, ignore)
    local p = RaycastParams.new()
    p.FilterType = Enum.RaycastFilterType.Exclude
    p.FilterDescendantsInstances = { LP.Character, ignore }
    return workspace:Raycast(fromPos, part.Position - fromPos, p) == nil
end

-- Steal a valid hitId from the game's own RegisterHit call. A forged id is rejected on fresh
-- accounts, so we hook __namecall and read the real one the client sends.
function M.installCapture()
    if M._hooked then return end
    if not (hookmetamethod and getnamecallmethod and checkcaller and newcclosure) then
        if M._core then M._core.warn("no hook API: hitId capture unavailable") end
        return
    end
    local _, RegisterHit = net()
    M._capturing = true
    local old
    old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        if M._capturing and not checkcaller() and getnamecallmethod() == "FireServer" and self == RegisterHit then
            local a = table.pack(...)
            if a[4] ~= nil then M.lastHitId = a[4]
            elseif a.n == 1 and type(a[1]) == "string" then M.lastHitId = a[1] end
        end
        return old(self, ...)
    end))
    M._hooked = true
end

local function isRaidChip(t) return t.Name:find("Microchip") ~= nil end
local function reequipWeapon()
    local ch = LP.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    local tool = ch:FindFirstChildOfClass("Tool")
    if tool and (isFishingRod(tool) or isRaidChip(tool)) then tool = nil end
    if not tool then
        local bp = LP:FindFirstChild("Backpack")
        if bp then for _, t in ipairs(bp:GetChildren()) do
            if t:IsA("Tool") and not isFishingRod(t) and not isRaidChip(t) then tool = t; break end
        end end
    end
    if tool then
        pcall(function() hum:UnequipTools() end)
        task.wait(0.15)
        pcall(function() hum:EquipTool(tool) end)
    end
end
function M.setupHitId()
    M.installCapture()
    task.spawn(function()
        ensureNotRod()
        reequipWeapon()
        task.wait(0.5)
        if M.lastHitId then
            if M._core then M._core.info("hitId captured", tostring(M.lastHitId)) end
            return
        end
        local _, RegisterHit = net()
        if RegisterHit then
            local id = tostring(LP.UserId):sub(2, 4) .. tostring(coroutine.running()):sub(11, 15)
            pcall(function() RegisterHit:FireServer(id) end)
            M.lastHitId = id
            if M._core then M._core.warn("hitId fallback generated", tostring(id)) end
        end
    end)
end

function M.nearest(range)
    local hrp, folder = M.hrp(), workspace:FindFirstChild("Enemies")
    if not hrp or not folder then return end
    local best, bestD
    for _, e in ipairs(folder:GetChildren()) do
        local hum = e:FindFirstChildOfClass("Humanoid")
        local part = e:FindFirstChild("HumanoidRootPart") or e.PrimaryPart
        if hum and hum.Health > 0 and part then
            local d = (part.Position - hrp.Position).Magnitude
            if d <= range and (not bestD or d < bestD) then best, bestD = e, d end
        end
    end
    return best
end

function M.nearestAny(range)
    local h = M.hrp(); if not h then return end
    local best, bestD
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("Humanoid") and d.Health > 0 then
            local model = d.Parent
            if model and model ~= LP.Character and not Players:GetPlayerFromCharacter(model) then
                local part = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
                if part then
                    local dd = (part.Position - h.Position).Magnitude
                    if dd <= (range or 1e9) and (not bestD or dd < bestD) then best, bestD = model, dd end
                end
            end
        end
    end
    return best
end

function M.nearestPlayer(range)
    local h = M.hrp()
    if not h then return end
    local best, bestD
    for _, p in ipairs(Players:GetPlayers()) do
        local ch = p ~= LP and p.Character
        local ph = ch and ch:FindFirstChild("HumanoidRootPart")
        local hum = ch and ch:FindFirstChildOfClass("Humanoid")
        if ph and hum and hum.Health > 0 then
            local d = (ph.Position - h.Position).Magnitude
            if (not range or d <= range) and (not bestD or d < bestD) then best, bestD = ch, d end
        end
    end
    return best
end

function M.aimTarget()
    local h = M.hrp()
    if not h then return end
    if M.config.aimMode == "Selected" then
        local p = Players:FindFirstChild(M.config.selectedPlayer or "")
        local ch = p and p.Character
        local ph = ch and ch:FindFirstChild("HumanoidRootPart")
        local hum = ch and ch:FindFirstChildOfClass("Humanoid")
        if ph and hum and hum.Health > 0 and (ph.Position - h.Position).Magnitude <= M.config.aimRange then return ch end
        return nil
    end
    if M.config.stickyAim and M._aimLockedTarget then
        local locked = M._aimLockedTarget
        local hum = locked:FindFirstChildOfClass("Humanoid")
        local part = locked:FindFirstChild("HumanoidRootPart") or locked.PrimaryPart
        if hum and hum.Health > 0 and part and (part.Position - h.Position).Magnitude <= M.config.aimRange then return locked end
        M._aimLockedTarget = nil
    end
    local mode = M.config.aimTarget or "Players"
    local player = (mode == "Mobs") and nil or M.nearestPlayer(M.config.aimRange)
    local mob = (mode == "Players") and nil or M.nearest(M.config.aimRange)
    if mode == "Players" then M._aimLockedTarget = player; return player end
    if mode == "Mobs" then M._aimLockedTarget = mob; return mob end
    if player and mob then
        local pp = player:FindFirstChild("HumanoidRootPart")
        local mp = mob:FindFirstChild("HumanoidRootPart") or mob.PrimaryPart
        if pp and mp then
            local target = (pp.Position - h.Position).Magnitude <= (mp.Position - h.Position).Magnitude and player or mob
            M._aimLockedTarget = target
            return target
        end
    end
    M._aimLockedTarget = player or mob
    return M._aimLockedTarget
end

-- Detect the equipped weapon category from the game's exposed ToolTip/attributes.
local function equippedWeaponKind()
    local ch = LP.Character
    local tool = ch and ch:FindFirstChildOfClass("Tool")
    if not tool then return nil end
    local attr = tostring(tool:GetAttribute("WeaponType") or tool:GetAttribute("Type") or ""):lower()
    local tip = tostring(tool.ToolTip or ""):lower()
    local name = tostring(tool.Name or ""):lower()
    local text = attr .. " " .. tip .. " " .. name
    if attr:find("gun", 1, true) or tip:find("gun", 1, true) or tip:find("firearm", 1, true) then return "Gun" end
    if attr:find("sword", 1, true) or tip:find("sword", 1, true) or tip:find("blade", 1, true) then return "Sword" end
    if attr:find("fruit", 1, true) or tip:find("fruit", 1, true) or text:find("devil", 1, true) then return "Fruit" end
    if attr:find("melee", 1, true) or tip:find("melee", 1, true) or tip:find("fighting", 1, true) then return "Melee" end
    return nil
end

function M.aimWeaponAllowed()
    local kind = equippedWeaponKind()
    return kind == nil or M.config.aimWeapons[kind] == true
end

local function playerOptions()
    local out = { "Tự động" }
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP then out[#out + 1] = p.Name end
    end
    return out
end

function M.attackOnce(enemy)
    ensureNotRod()
    local RegisterAttack, RegisterHit = net()
    if not (RegisterAttack and RegisterHit and enemy) then return end
    local part = enemy:FindFirstChild("HumanoidRootPart") or enemy.PrimaryPart
        or enemy:FindFirstChildWhichIsA("BasePart")
    if not part then return end
    M._combo = (M._combo % 4) + 1
    RegisterAttack:FireServer(0.4, M._combo)
    RegisterHit:FireServer(part, {}, nil, M.lastHitId)   -- 4th arg = captured hitId; without it the hit is ignored
end

function M.attackMany(list)
    ensureNotRod()
    local RegisterAttack, RegisterHit = net()
    if not (RegisterAttack and RegisterHit) or #list == 0 then return end
    M._combo = (M._combo % 4) + 1
    RegisterAttack:FireServer(0.4, M._combo)
    for _, e in ipairs(list) do
        local part = e:FindFirstChild("HumanoidRootPart") or e.PrimaryPart
        if part then RegisterHit:FireServer(part, {}, nil, M.lastHitId) end
    end
end

function M.playersInRange(range)
    local h, list = M.hrp(), {}
    if not h then return list end
    for _, p in ipairs(Players:GetPlayers()) do
        local ch = p ~= LP and p.Character
        local ph = ch and ch:FindFirstChild("HumanoidRootPart")
        local hum = ch and ch:FindFirstChildOfClass("Humanoid")
        if ph and hum and hum.Health > 0 and (ph.Position - h.Position).Magnitude <= range then
            list[#list + 1] = ch
        end
    end
    return list
end
function M.attackPlayersInRange(range)
    for _, ch in ipairs(M.playersInRange(range)) do M.attackOnce(ch) end
end

function M.setMobAuto(on)
    M._mobAuto = on and true or false
    if M._mobAuto and M._core then
        M._core.spawn(function()
            while M._mobAuto do
                M.attackOnce(M.nearest(M.config.range))
                task.wait(effDelay())
            end
        end)
    end
end

function M.setPlayerAuto(on)
    M._playerAuto = on and true or false
    if M._playerAuto and M._core then
        M._core.spawn(function()
            while M._playerAuto do
                M.attackPlayersInRange(M.config.playerRange)
                task.wait(effDelay())
            end
        end)
    end
end

function M.setAura(on)
    M._aura = on and true or false
    if M._aura and M._core then
        M._core.spawn(function()
            while M._aura do
                local h, folder = M.hrp(), workspace:FindFirstChild("Enemies")
                if h and folder then
                    local list = {}
                    for _, e in ipairs(folder:GetChildren()) do
                        local hum = e:FindFirstChildOfClass("Humanoid")
                        local part = e:FindFirstChild("HumanoidRootPart") or e.PrimaryPart
                        if hum and hum.Health > 0 and part and (part.Position - h.Position).Magnitude <= M.config.auraRange then
                            if not M.config.losCheck or losClear(h.Position, part, e) then list[#list + 1] = e end
                        end
                    end
                    M.attackMany(list)
                end
                if M.config.targetPlayers then M.attackPlayersInRange(M.config.auraRange) end
                task.wait(effDelay())
            end
        end)
    end
end

function M.pressKey(name)
    local kc = Enum.KeyCode[name]
    if not kc then return end
    pcall(function()
        VIM:SendKeyEvent(true, kc, false, game)
        task.wait(0.03)
        VIM:SendKeyEvent(false, kc, false, game)
    end)
end
function M.setAutoClick(on)
    M._autoClick = on and true or false
    if M._autoClick and M._core then
        M._core.spawn(function()
            while M._autoClick do
                for k, enabled in pairs(M.config.keys) do
                    if not M._autoClick then break end
                    if enabled then M.pressKey(k) end
                end
                task.wait(M.config.clickInterval)
            end
        end)
    end
end

function M.setFollow(on)
    M._follow = on and true or false
    if M._follow and M._core then
        M._core.spawn(function()
            while M._follow do
                local tp = M._core.modules.teleport
                local ch = M.nearestPlayer()
                local ph = ch and ch:FindFirstChild("HumanoidRootPart")
                if tp and ph then tp.go(ph.Position + ph.CFrame.LookVector * -M.config.followDist) end
                if M.config.attack1v1 and ch then M.attackOnce(ch) end
                task.wait(0.3)
            end
        end)
    end
end

local function myHealthPct()
    local ch = LP.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if hum and hum.MaxHealth > 0 then return hum.Health / hum.MaxHealth * 100 end
    return 100
end
local function holdingCup(ch)
    for _, t in ipairs(ch:GetChildren()) do if t:IsA("Tool") and t.Name == "Cup" then return true end end
    return false
end
local function bountyValid(p)
    if p == LP then return false end
    local ch = p.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    local ph = ch and ch:FindFirstChild("HumanoidRootPart")
    if not (hum and ph and hum.Health > 0) then return false end
    if M.bounty.noFriends then
        local ok, f = pcall(function() return LP:IsFriendsWith(p.UserId) end)
        if ok and f then return false end
    end
    if M.bounty.noCup and holdingCup(ch) then return false end
    if M.bounty.team ~= "Both" and p.Team and p.Team.Name:lower():find(M.bounty.team:lower()) == nil then return false end
    local sk = M._bountySkip[p.UserId]
    if sk and sk > os.clock() then return false end
    return true
end
local function pickBounty()
    local h = M.hrp(); if not h then return end
    local best, bestScore
    for _, p in ipairs(Players:GetPlayers()) do
        if bountyValid(p) then
            local ch = p.Character
            local ph, hum = ch:FindFirstChild("HumanoidRootPart"), ch:FindFirstChildOfClass("Humanoid")
            local score = (M.bounty.method == "Lowest HP") and hum.Health or (ph.Position - h.Position).Magnitude
            if not bestScore or score < bestScore then best, bestScore = p, score end
        end
    end
    return best
end
function M.chat(msg)
    pcall(function()
        local TCS = game:GetService("TextChatService")
        if TCS.ChatVersion == Enum.ChatVersion.TextChatService then
            TCS.TextChannels.RBXGeneral:SendAsync(msg)
        else
            RS.DefaultChatSystemChatEvents.SayMessageRequest:FireServer(msg, "All")
        end
    end)
end
function M.setNoStun(on)
    M._noStunOn = on and true or false
    if M._noStunOn and M._core then
        M._core.spawn(function()
            while M._noStunOn do
                local ch = LP.Character
                local hum = ch and ch:FindFirstChildOfClass("Humanoid")
                if ch and hum then
                    if hum.PlatformStand then hum.PlatformStand = false end
                    for _, a in ipairs({ "Stun", "Stunned" }) do
                        if ch:GetAttribute(a) then ch:SetAttribute(a, false) end
                    end
                end
                task.wait(0.1)
            end
        end)
    end
end
function M.setBounty(on)
    M._bountyOn = on and true or false
    if not (M._bountyOn and M._core) then return end
    M._core.spawn(function()
        local tp = M._core.modules.teleport
        while M._bountyOn do
            if myHealthPct() < M.bounty.safePct then
                local h = M.hrp()
                if tp and h then tp.go(h.Position + Vector3.new(0, 220, 0)) end
                if M._ui then M._ui.notify("Safe zone: low HP, retreating") end
                task.wait(1.2)
            else
                local target = pickBounty()
                if not target then task.wait(0.5) else
                    local start = os.clock()
                    while M._bountyOn and (os.clock() - start) < M.bounty.maxTime do
                        if myHealthPct() < M.bounty.safePct then break end
                        local ch = target.Character
                        local hum = ch and ch:FindFirstChildOfClass("Humanoid")
                        local ph = ch and ch:FindFirstChild("HumanoidRootPart")
                        if not (ch and hum and ph and hum.Health > 0) then
                            if M.bounty.chatKill then M.chat(M.bounty.chatMsg) end
                            break
                        end
                        local off = M.config.followDist
                        local dest = ph.Position + ph.CFrame.LookVector * -off + Vector3.new(0, M.bounty.invisKen and 4 or 0, 0)
                        if tp then tp.go(dest) end
                        M.attackOnce(ch)
                        task.wait(effDelay())
                    end
                    if os.clock() - start >= M.bounty.maxTime then M._bountySkip[target.UserId] = os.clock() + 8 end
                end
            end
        end
    end)
end

function M.stop()
    M._mobAuto, M._playerAuto, M._aura, M._autoClick, M._follow, M._capturing = false, false, false, false, false, false
    M._bountyOn, M._noStunOn = false, false
    M.config.aim, M.config.spectate = false, false
    M._aimLockedTarget = nil
    local cam = workspace.CurrentCamera
    local myHum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
    if cam and myHum then cam.CameraSubject = myHum end
end

function M.init(Core, UI)
    M._core = Core
    M.installCapture()

    Core.track(RunService.RenderStepped:Connect(function()
        local cam = workspace.CurrentCamera
        if not cam then return end
        if M.config.aim and M.aimWeaponAllowed() then
            local ch = M.aimTarget()
            local ph = ch and (ch:FindFirstChild("Head") or ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart)
            if ph then
                cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(cam.CFrame.Position, ph.Position), M.config.aimSmooth)
            end
        end
        if M.config.spectate then
            local ch = M.nearestPlayer()
            local hum = ch and ch:FindFirstChildOfClass("Humanoid")
            if hum then cam.CameraSubject = hum; M._wasSpectate = true end
        elseif M._wasSpectate then
            local myHum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
            if myHum then cam.CameraSubject = myHum end
            M._wasSpectate = false
        end
    end))

    local page = UI.page("PVP")
    UI.toggle(page, "Tự động tấn công người chơi", "Tấn công người chơi ở gần", false, function(s) M.setPlayerAuto(s) end)
    UI.slider(page, "Tầm tìm người chơi", "Bán kính phát hiện người chơi", 10, 200, M.config.playerRange, function(v) M.config.playerRange = v end)
    UI.toggle(page, "Đánh nhanh", "Giảm thời gian trễ giữa các đòn đánh", M.config.fast, function(s) M.config.fast = s end)
    UI.toggle(page, "Tấn công người chơi khi farm", "Tấn công người chơi gần khi farm", M.config.targetPlayers, function(s) M.config.targetPlayers = s end)

    UI.section(page, "Hào quang đánh")
    UI.toggle(page, "Hào quang đánh", "Tấn công mọi mục tiêu trong tầm (Mob và người chơi)", false, function(s) M.setAura(s) end)
    UI.slider(page, "Tầm hào quang", "Bán kính đánh", 10, 200, M.config.auraRange, function(v) M.config.auraRange = v end)
    UI.toggle(page, "Kiểm tra đường ngắm", "Chỉ tấn công mục tiêu nhìn thấy", M.config.losCheck, function(s) M.config.losCheck = s end)

    UI.section(page, "Hệ thống tự động ngắm")
    UI.toggle(page, "Tự động ngắm", "Đã bật, tự động khóa mục tiêu ngay Không cần xoay camera trước", false, function(s)
        M.config.aim = s
        if not s then M._aimLockedTarget = nil end
    end)
    UI.dropdown(page, "Chọn người chơi", "Chọn người chơi muốn khóa Hoặc dùng tự động", playerOptions(), function(s)
        if s == "Tự động" then
            M.config.aimMode, M.config.selectedPlayer = "Auto", ""
        else
            M.config.aimMode, M.config.selectedPlayer = "Selected", s
            M._aimLockedTarget = nil
        end
    end)
    UI.toggle(page, "Khóa mục tiêu cố định", "Không đổi mục tiêu cho đến khi mục tiêu chết hoặc ra khỏi tầm", M.config.stickyAim, function(s)
        M.config.stickyAim = s
        if not s then M._aimLockedTarget = nil end
    end)
    UI.dropdown(page, "Mục tiêu đang ngắm", "Chọn thứ camera theo dõi", { "Người chơi", "Mob", "Gần nhất" }, function(s)
        M.config.aimTarget = ({ ["Người chơi"] = "Players", ["Mob"] = "Mobs", ["Gần nhất"] = "Nearest" })[s] or "Players"
    end)
    UI.slider(page, "Tầm ngắm", "Tầm xa tối đa của mục tiêu", 25, 500, M.config.aimRange, function(v) M.config.aimRange = v end)
    UI.slider(page, "Độ mượt", "Giá trị càng thấp Camera quay càng chậm", 3, 100, math.floor(M.config.aimSmooth * 100), function(v) M.config.aimSmooth = v / 100 end)
    UI.section(page, "Loại vũ khí cung cấp Aimbot Khóa")
    UI.toggle(page, "Khóa khi dùng nắm đấm", "cho Aimbot Hoạt động khi dùng nắm đấm", M.config.aimWeapons.Melee, function(s) M.config.aimWeapons.Melee = s end)
    UI.toggle(page, "Khóa khi dùng súng", "cho Aimbot Hoạt động khi dùng súng", M.config.aimWeapons.Gun, function(s) M.config.aimWeapons.Gun = s end)
    UI.toggle(page, "Khóa khi dùng kiếm", "cho Aimbot Hoạt động khi dùng kiếm", M.config.aimWeapons.Sword, function(s) M.config.aimWeapons.Sword = s end)
    UI.toggle(page, "Khóa khi dùng trái", "cho Aimbot Hoạt động khi dùng trái", M.config.aimWeapons.Fruit, function(s) M.config.aimWeapons.Fruit = s end)

    UI.section(page, "Tự động dùng kỹ năng")
    UI.toggle(page, "Tự động dùng kỹ năng", "Tự động nhấn nút kỹ năng", false, function(s) M.setAutoClick(s) end)
    for _, k in ipairs({ "Z", "X", "C", "V", "F" }) do
        UI.toggle(page, "Dùng nút " .. k, "Gộp nút " .. k .. " Trong lúc nhấn lặp", M.config.keys[k], function(s) M.config.keys[k] = s end)
    end
    UI.slider(page, "Khoảng cách dùng kỹ năng (Mili giây)", "Thời gian trễ giữa mỗi lần nhấn", 100, 1000, math.floor(M.config.clickInterval * 1000), function(v) M.config.clickInterval = v / 1000 end)

    UI.section(page, "Người chơi")
    UI.toggle(page, "Theo dõi người chơi gần nhất", "Dịch chuyển ra sau người chơi gần nhất", false, function(s) M.setFollow(s) end)
    UI.toggle(page, "1v1 (Tấn công mục tiêu)", "Tấn công người chơi đang theo dõi", false, function(s) M.config.attack1v1 = s end)
    UI.toggle(page, "Xem người chơi gần nhất", "Đổi camera tới người chơi gần nhất", false, function(s) M.config.spectate = s end)
    UI.button(page, "Xem mã đòn đánh", "hitId Từ đòn đánh thực tế gần nhất", function()
        UI.notify(M.lastHitId and ("Mã đòn đánh: " .. tostring(M.lastHitId)) or "Chưa có mã Thử đánh thật trước")
    end)

    UI.section(page, "Tự động săn tiền thưởng V4")
    UI.toggle(page, "Tự động săn tiền thưởng", "Truy sát người chơi Dịch chuyển tới đánh và có hệ thống phòng thủ", false, function(s) M.setBounty(s) end)
    UI.dropdown(page, "Đội mục tiêu", "Chọn đội để săn", { "Cả hai đội", "Hải tặc", "Hải quân" }, function(s)
        M.bounty.team = ({ ["Cả hai đội"] = "Both", ["Hải tặc"] = "Pirates", ["Hải quân"] = "Marines" })[s] or "Both"
    end)
    UI.dropdown(page, "Cách chọn mục tiêu", "Cách sắp xếp mục tiêu", { "Gần nhất", "HP tối thiểu" }, function(s)
        M.bounty.method = ({ ["Gần nhất"] = "Nearest", ["HP tối thiểu"] = "Lowest HP" })[s] or "Nearest"
    end)
    UI.toggle(page, "Không tấn công bạn bè", "Bỏ qua bạn bè Roblox Của bạn", M.bounty.noFriends, function(s) M.bounty.noFriends = s end)
    UI.toggle(page, "Không tấn công người cầm cúp", "Bỏ qua người chơi đang cầm Cup Đang ở trạng thái nghỉ chiến đấu", M.bounty.noCup, function(s) M.bounty.noCup = s end)
    UI.toggle(page, "Chống choáng", "Sửa PlatformStand và attribute Choáng", false, function(s) M.setNoStun(s) end)
    UI.toggle(page, "Né Ken", "Cố gắng đánh từ sau hoặc trên cao", M.bounty.invisKen, function(s) M.bounty.invisKen = s end)
    UI.toggle(page, "Chat sau khi hạ gục", "Gửi tin nhắn khi mục tiêu chết", M.bounty.chatKill, function(s) M.bounty.chatKill = s end)
    UI.textbox(page, "Tin nhắn sau khi hạ gục (Giá trị mặc định: gg)", function(t) M.bounty.chatMsg = (t ~= "" and t) or "gg" end)
    UI.slider(page, "Điểm rút lui khi HP Thấp (%)", "Rút lui khi HP dưới giá trị này", 0, 100, M.bounty.safePct, function(v) M.bounty.safePct = v end)
    UI.slider(page, "Thời gian tối đa mỗi mục tiêu (Giây)", "Đổi mục tiêu khi hết thời gian này", 5, 60, M.bounty.maxTime, function(v) M.bounty.maxTime = v end)

    Core.register("combat", M)
    return M
end

return M
end)()

genv.__BF_FARM = (function()
-- Farm: level auto-farm. Flies to the quest mob's spawn (not just the nearest enemy) and
-- attacks through Combat. Mob/quest lists are per-sea (currentList picks by the detected sea).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local LP = Players.LocalPlayer

local M = {}
M.config = {
    questInterval = 5, attackInterval = 0.2, heightOffset = 12,
    hoverRange = 250,
    bring = false,
    equip = false, equipType = "Melee",
    stat = "Melee", statAmount = 1,
}
M._mobName = nil
M._anchor, M._collecting = nil, false
M._fruitSkip = setmetatable({}, { __mode = "k" })
M._fruitTries = setmetatable({}, { __mode = "k" })
M._decollided = setmetatable({}, { __mode = "k" })
M.stats = { "Melee", "Defense", "Sword", "Gun", "Blox Fruit" }

M.sea1 = {
    { id = "BanditNhiệm vụ1",  tier = 1, level = 1,   mob = "Bandit",              label = "Bandit (Lv 1)" },
    { id = "JungleNhiệm vụ",   tier = 1, level = 10,  mob = "Monkey",              label = "Monkey (Lv 10)" },
    { id = "JungleNhiệm vụ",   tier = 2, level = 15,  mob = "Gorilla",             label = "Gorilla (Lv 15)" },
    { id = "BuggyNhiệm vụ1",   tier = 1, level = 30,  mob = "Pirate",              label = "Pirate (Lv 30)" },
    { id = "BuggyNhiệm vụ1",   tier = 2, level = 40,  mob = "Brute",               label = "Brute (Lv 40)" },
    { id = "DesertNhiệm vụ",   tier = 1, level = 60,  mob = "Desert Bandit",       label = "Desert Bandit (Lv 60)" },
    { id = "DesertNhiệm vụ",   tier = 2, level = 75,  mob = "Desert Officer",      label = "Desert Officer (Lv 75)" },
    { id = "SnowNhiệm vụ",     tier = 1, level = 90,  mob = "Snow Bandit",         label = "Snow Bandit (Lv 90)" },
    { id = "SnowNhiệm vụ",     tier = 2, level = 100, mob = "Snowman",             label = "Snowman (Lv 100)" },
    { id = "MarineNhiệm vụ2",  tier = 1, level = 120, mob = "Chief Petty Officer", label = "Chief Petty Officer (Lv 120)" },
    { id = "MarineNhiệm vụ2",  tier = 2, level = 130, mob = "Vice Admiral",        label = "Vice Admiral (Lv 130)" },
    { id = "SkyNhiệm vụ",      tier = 1, level = 150, mob = "Sky Bandit",          label = "Sky Bandit (Lv 150)" },
    { id = "SkyNhiệm vụ",      tier = 2, level = 175, mob = "Dark Master",         label = "Dark Master (Lv 175)" },
    { id = "PrisonerNhiệm vụ", tier = 1, level = 190, mob = "Prisoner",            label = "Prisoner (Lv 190)" },
    { id = "PrisonerNhiệm vụ", tier = 2, level = 210, mob = "Dangerous Prisoner",  label = "Dangerous Prisoner (Lv 210)" },
    { id = "ColosseumNhiệm vụ",tier = 1, level = 250, mob = "Toga Warrior",        label = "Toga Warrior (Lv 250)" },
    { id = "ColosseumNhiệm vụ",tier = 2, level = 275, mob = "Gladiator",           label = "Gladiator (Lv 275)" },
    { id = "MagmaNhiệm vụ",    tier = 1, level = 300, mob = "Military Soldier",    label = "Military Soldier (Lv 300)" },
    { id = "MagmaNhiệm vụ",    tier = 2, level = 325, mob = "Military Spy",        label = "Military Spy (Lv 325)" },
    { id = "FishmanNhiệm vụ",  tier = 1, level = 375, mob = "Fishman Warrior",     label = "Fishman Warrior (Lv 375)" },
    { id = "FishmanNhiệm vụ",  tier = 2, level = 400, mob = "Fishman Commando",    label = "Fishman Commando (Lv 400)" },
    { id = "SkyExp1Nhiệm vụ",  tier = 1, level = 450, mob = "God's Guard",         label = "God's Guard (Lv 450)" },
    { id = "SkyExp1Nhiệm vụ",  tier = 2, level = 475, mob = "Shanda",             label = "Shanda (Lv 475)" },
    { id = "SkyExp2Nhiệm vụ",  tier = 1, level = 525, mob = "Royal Squad",        label = "Royal Squad (Lv 525)" },
    { id = "SkyExp2Nhiệm vụ",  tier = 2, level = 550, mob = "Royal Soldier",      label = "Royal Soldier (Lv 550)" },
    { id = "FountainNhiệm vụ", tier = 1, level = 625, mob = "Galley Pirate",      label = "Galley Pirate (Lv 625)" },
    { id = "FountainNhiệm vụ", tier = 2, level = 650, mob = "Galley Captain",     label = "Galley Captain (Lv 650)" },
}
M.sea2 = {
    { id = "Area1Nhiệm vụ",       tier = 1, level = 700,  mob = "Raider",             label = "Raider (Lv 700)" },
    { id = "Area1Nhiệm vụ",       tier = 2, level = 725,  mob = "Mercenary",          label = "Mercenary (Lv 725)" },
    { id = "Area2Nhiệm vụ",       tier = 1, level = 775,  mob = "Swan Pirate",        label = "Swan Pirate (Lv 775)" },
    { id = "Area2Nhiệm vụ",       tier = 2, level = 800,  mob = "Factory Staff",      label = "Factory Staff (Lv 800)" },
    { id = "MarineNhiệm vụ3",     tier = 1, level = 875,  mob = "Marine Lieutenant",  label = "Marine Lieutenant (Lv 875)" },
    { id = "MarineNhiệm vụ3",     tier = 2, level = 900,  mob = "Marine Captain",     label = "Marine Captain (Lv 900)" },
    { id = "ZombieNhiệm vụ",      tier = 1, level = 950,  mob = "Zombie",             label = "Zombie (Lv 950)" },
    { id = "ZombieNhiệm vụ",      tier = 2, level = 975,  mob = "Vampire",            label = "Vampire (Lv 975)" },
    { id = "SnowMountainNhiệm vụ",tier = 1, level = 1000, mob = "Snow Trooper",       label = "Snow Trooper (Lv 1000)" },
    { id = "SnowMountainNhiệm vụ",tier = 2, level = 1050, mob = "Winter Warrior",     label = "Winter Warrior (Lv 1050)" },
    { id = "IceSideNhiệm vụ",     tier = 1, level = 1100, mob = "Lab Subordinate",    label = "Lab Subordinate (Lv 1100)" },
    { id = "IceSideNhiệm vụ",     tier = 2, level = 1125, mob = "Horned Warrior",     label = "Horned Warrior (Lv 1125)" },
    { id = "FireSideNhiệm vụ",    tier = 1, level = 1175, mob = "Magma Ninja",        label = "Magma Ninja (Lv 1175)" },
    { id = "FireSideNhiệm vụ",    tier = 2, level = 1200, mob = "Lava Pirate",        label = "Lava Pirate (Lv 1200)" },
    { id = "ShipNhiệm vụ1",       tier = 1, level = 1250, mob = "Ship Deckhand",      label = "Ship Deckhand (Lv 1250)" },
    { id = "ShipNhiệm vụ1",       tier = 2, level = 1275, mob = "Ship Engineer",      label = "Ship Engineer (Lv 1275)" },
    { id = "ShipNhiệm vụ2",       tier = 1, level = 1300, mob = "Ship Steward",       label = "Ship Steward (Lv 1300)" },
    { id = "ShipNhiệm vụ2",       tier = 2, level = 1325, mob = "Ship Officer",       label = "Ship Officer (Lv 1325)" },
    { id = "FrostNhiệm vụ",       tier = 1, level = 1350, mob = "Arctic Warrior",     label = "Arctic Warrior (Lv 1350)" },
    { id = "FrostNhiệm vụ",       tier = 2, level = 1375, mob = "Snow Lurker",        label = "Snow Lurker (Lv 1375)" },
    { id = "ForgottenNhiệm vụ",   tier = 1, level = 1425, mob = "Sea Soldier",        label = "Sea Soldier (Lv 1425)" },
    { id = "ForgottenNhiệm vụ",   tier = 2, level = 1450, mob = "Water Fighter",      label = "Water Fighter (Lv 1450)" },
    { id = "BartiloNhiệm vụ",     tier = 1, level = 775,  mob = "Swan Pirate",        kills = 50, label = "Bartilo Nhiệm vụ (50 Swan Pirates)" },
}
M.sea3 = {
    { id = "PiratePortNhiệm vụ",    tier = 1, level = 1500, mob = "Pirate Millionaire",    label = "Pirate Millionaire (Lv 1500)" },
    { id = "PiratePortNhiệm vụ",    tier = 2, level = 1525, mob = "Pistol Billionaire",    label = "Pistol Billionaire (Lv 1525)" },
    { id = "DragonCrewNhiệm vụ",    tier = 1, level = 1575, mob = "Dragon Crew Warrior",   label = "Dragon Crew Warrior (Lv 1575)" },
    { id = "VenomCrewNhiệm vụ",     tier = 4, level = 1700, mob = "Marine Commodore",      label = "Marine Commodore (Lv 1700)" },
    { id = "VenomCrewNhiệm vụ",     tier = 5, level = 1725, mob = "Marine Rear Admiral",   label = "Marine Rear Admiral (Lv 1725)" },
    { id = "VenomCrewNhiệm vụ",     tier = 7, level = 1775, mob = "Fishman Raider",        label = "Fishman Raider (Lv 1775)" },
    { id = "VenomCrewNhiệm vụ",     tier = 8, level = 1800, mob = "Fishman Captain",       label = "Fishman Captain (Lv 1800)" },
    { id = "VenomCrewNhiệm vụ",     tier = 9, level = 1825, mob = "Forest Pirate",         label = "Forest Pirate (Lv 1825)" },
    { id = "VenomCrewNhiệm vụ",     tier = 10, level = 1850, mob = "Mythological Pirate",  label = "Mythological Pirate (Lv 1850)" },
    { id = "VenomCrewNhiệm vụ",     tier = 12, level = 1900, mob = "Jungle Pirate",        label = "Jungle Pirate (Lv 1900)" },
    { id = "VenomCrewNhiệm vụ",     tier = 13, level = 1925, mob = "Musketeer Pirate",     label = "Musketeer Pirate (Lv 1925)" },
    { id = "HauntedNhiệm vụ1",      tier = 1, level = 1975, mob = "Reborn Skeleton",       label = "Reborn Skeleton (Lv 1975)" },
    { id = "HauntedNhiệm vụ1",      tier = 2, level = 2000, mob = "Living Zombie",         label = "Living Zombie (Lv 2000)" },
    { id = "HauntedNhiệm vụ2",      tier = 2, level = 2050, mob = "Posessed Mummy",        label = "Posessed Mummy (Lv 2050)" },
    { id = "NutsIslandNhiệm vụ",    tier = 1, level = 2075, mob = "Peanut Scout",          label = "Peanut Scout (Lv 2075)" },
    { id = "NutsIslandNhiệm vụ",    tier = 2, level = 2100, mob = "Peanut President",      label = "Peanut President (Lv 2100)" },
    { id = "IceCreamIslandNhiệm vụ",tier = 1, level = 2125, mob = "Ice Cream Chef",        label = "Ice Cream Chef (Lv 2125)" },
    { id = "IceCreamIslandNhiệm vụ",tier = 2, level = 2150, mob = "Ice Cream Commander",   label = "Ice Cream Commander (Lv 2150)" },
    { id = "CakeNhiệm vụ2",         tier = 1, level = 2250, mob = "Baking Staff",          label = "Baking Staff (Lv 2250)" },
    { id = "CakeNhiệm vụ2",         tier = 2, level = 2275, mob = "Head Baker",            label = "Head Baker (Lv 2275)" },
    { id = "ChocNhiệm vụ1",         tier = 1, level = 2300, mob = "Cocoa Warrior",         label = "Cocoa Warrior (Lv 2300)" },
    { id = "ChocNhiệm vụ1",         tier = 2, level = 2325, mob = "Chocolate Bar Battler", label = "Chocolate Bar Battler (Lv 2325)" },
    { id = "ChocNhiệm vụ2",         tier = 1, level = 2350, mob = "Sweet Thief",           label = "Sweet Thief (Lv 2350)" },
    { id = "ChocNhiệm vụ2",         tier = 2, level = 2375, mob = "Candy Rebel",           label = "Candy Rebel (Lv 2375)" },
    { id = "CandyNhiệm vụ1",        tier = 1, level = 2400, mob = "Candy Pirate",          label = "Candy Pirate (Lv 2400)" },
    { id = "CandyNhiệm vụ1",        tier = 2, level = 2425, mob = "Snow Demon",            label = "Snow Demon (Lv 2425)" },
    { id = "TikiNhiệm vụ1",         tier = 1, level = 2450, mob = "Isle Outlaw",           label = "Isle Outlaw (Lv 2450)" },
    { id = "TikiNhiệm vụ1",         tier = 2, level = 2475, mob = "Island Boy",            label = "Island Boy (Lv 2475)" },
    { id = "TikiNhiệm vụ2",         tier = 1, level = 2500, mob = "Sun-kissed Warrior",    label = "Sun-kissed Warrior (Lv 2500)" },
    { id = "TikiNhiệm vụ2",         tier = 2, level = 2525, mob = "Isle Champion",         label = "Isle Champion (Lv 2525)" },
    { id = "TikiNhiệm vụ3",         tier = 1, level = 2550, mob = "Serpent Hunter",        label = "Serpent Hunter (Lv 2550)" },
    { id = "TikiNhiệm vụ3",         tier = 2, level = 2575, mob = "Skull Slayer",          label = "Skull Slayer (Lv 2575)" },
    { id = "SubmergedNhiệm vụ1",    tier = 1, level = 2600, mob = "Reef Bandit",           label = "Reef Bandit (Lv 2600)" },
    { id = "SubmergedNhiệm vụ1",    tier = 2, level = 2625, mob = "Coral Pirate",          label = "Coral Pirate (Lv 2625)" },
    { id = "SubmergedNhiệm vụ2",    tier = 1, level = 2650, mob = "Sea Chanter",           label = "Sea Chanter (Lv 2650)" },
    { id = "SubmergedNhiệm vụ2",    tier = 2, level = 2675, mob = "Ocean Prophet",         label = "Ocean Prophet (Lv 2675)" },
    { id = "SubmergedNhiệm vụ3",    tier = 2, level = 2700, mob = "Grand Devotee",         label = "Grand Devotee (Lv 2700)" },
}
M.spawns = {
    ["Monkey"] = Vector3.new(-1866.3, 29.9, 21.6),
    ["Gorilla"] = Vector3.new(-1266.6, 14.5, -462.0),
    ["Pirate"] = Vector3.new(-981.0, 30.4, 3966.8),
    ["Brute"] = Vector3.new(-1085.9, 28.1, 4342.7),
    ["Desert Bandit"] = Vector3.new(999.9, 7.6, 4490.3),
    ["Desert Officer"] = Vector3.new(1523.8, 15.3, 4095.4),
    ["Snow Bandit"] = Vector3.new(1519.5, 78.0, -1510.9),
    ["Snowman"] = Vector3.new(1121.5, 98.2, -1669.0),
    ["Chief Petty Officer"] = Vector3.new(-4763.7, 13.4, 4288.8),
    ["Sky Bandit"] = Vector3.new(-4973.7, 280.7, -1119.4),
    ["Dark Master"] = Vector3.new(-5283.2, 505.1, -221.0),
    ["Prisoner"] = Vector3.new(5278.6, 7.1, 391.6),
    ["Dangerous Prisoner"] = Vector3.new(5058.3, 9.1, 900.9),
    ["Toga Warrior"] = Vector3.new(-1973.1, 9.0, -2744.9),
    ["Gladiator"] = Vector3.new(-1161.9, 11.6, -3097.2),
    ["Military Soldier"] = Vector3.new(-5623.8, 17.0, 8314.1),
    ["Military Spy"] = Vector3.new(-5952.5, 76.9, 8742.4),
    ["Fishman Warrior"] = Vector3.new(60736.8, 23.8, 1396.3),
    ["Fishman Commando"] = Vector3.new(61808.1, 24.6, 1328.6),
    ["God's Guard"] = Vector3.new(-4082.9, 1087.3, -414.1),
    ["Shanda"] = Vector3.new(-6040.2, 5468.0, 1734.2),
    ["Royal Squad"] = Vector3.new(-6706.9, 5551.4, 1155.4),
    ["Royal Soldier"] = Vector3.new(-7138.5, 5541.1, 1050.8),
    ["Galley Pirate"] = Vector3.new(5430.4, 78.0, 3953.6),
    ["Galley Captain"] = Vector3.new(5409.5, 77.7, 4687.0),
    ["Raider"] = Vector3.new(-612.4, 40.0, 2557.4),
    ["Mercenary"] = Vector3.new(-1135.9, 72.9, 1248.3),
    ["Swan Pirate"] = Vector3.new(1067.0, 72.8, 1080.9),
    ["Factory Staff"] = Vector3.new(386.1, 72.8, 91.8),
    ["Marine Lieutenant"] = Vector3.new(-2583.9, 71.0, -3039.6),
    ["Marine Captain"] = Vector3.new(-2103.9, 73.0, -3259.3),
    ["Zombie"] = Vector3.new(-5615.0, 49.3, -938.5),
    ["Vampire"] = Vector3.new(-6132.4, 9.0, -1466.2),
    ["Snow Trooper"] = Vector3.new(484.3, 400.8, -5472.4),
    ["Winter Warrior"] = Vector3.new(1226.3, 428.8, -5216.0),
    ["Lab Subordinate"] = Vector3.new(-5998.3, 90.0, -4386.5),
    ["Horned Warrior"] = Vector3.new(-6540.0, 29.2, -5718.0),
    ["Magma Ninja"] = Vector3.new(-5711.4, 47.4, -5658.5),
    ["Lava Pirate"] = Vector3.new(-5111.3, 32.2, -5115.9),
    ["Ship Deckhand"] = Vector3.new(1157.3, 125.6, 32930.1),
    ["Ship Engineer"] = Vector3.new(834.8, 43.7, 32720.9),
    ["Ship Steward"] = Vector3.new(801.4, 125.8, 33505.2),
    ["Ship Officer"] = Vector3.new(694.5, 179.9, 33112.6),
    ["Arctic Warrior"] = Vector3.new(6271.3, 27.6, -6151.5),
    ["Snow Lurker"] = Vector3.new(5524.2, 27.6, -6583.8),
    ["Sea Soldier"] = Vector3.new(-2550.9, 28.5, -9840.0),
    ["Water Fighter"] = Vector3.new(-3331.7, 239.1, -10553.4),
    ["Pirate Millionaire"] = Vector3.new(-232.9, 57.0, 5757.8),
    ["Pistol Billionaire"] = Vector3.new(-54.8, 83.8, 5947.8),
    ["Dragon Crew Warrior"] = Vector3.new(7217.8, 56.6, -680.8),
    ["Marine Commodore"] = Vector3.new(2577.3, 75.6, -7739.9),
    ["Marine Rear Admiral"] = Vector3.new(3920.1, 146.2, -7175.2),
    ["Fishman Raider"] = Vector3.new(-10223.1, 332.6, -8482.5),
    ["Fishman Captain"] = Vector3.new(-10736.7, 331.8, -8807.6),
    ["Forest Pirate"] = Vector3.new(-13105.5, 332.2, -7705.8),
    ["Mythological Pirate"] = Vector3.new(-13221.0, 519.1, -6689.0),
    ["Jungle Pirate"] = Vector3.new(-12321.3, 331.4, -10669.3),
    ["Musketeer Pirate"] = Vector3.new(-13556.1, 391.4, -9735.9),
    ["Reborn Skeleton"] = Vector3.new(-8710.1, 141.0, 6112.9),
    ["Living Zombie"] = Vector3.new(-10170.9, 141.2, 6159.6),
    ["Posessed Mummy"] = Vector3.new(-9399.6, 12.2, 6118.8),
    ["Peanut Scout"] = Vector3.new(-1924.0, 37.3, -10199.7),
    ["Peanut President"] = Vector3.new(-1993.4, 37.2, -10682.9),
    ["Ice Cream Chef"] = Vector3.new(-502.4, 64.6, -10873.8),
    ["Ice Cream Commander"] = Vector3.new(-366.8, 64.7, -11094.4),
    ["Baking Staff"] = Vector3.new(-1774.1, 34.7, -12850.5),
    ["Head Baker"] = Vector3.new(-2389.2, 51.0, -13018.3),
    ["Cocoa Warrior"] = Vector3.new(-128.7, 26.2, -12249.8),
    ["Chocolate Bar Battler"] = Vector3.new(598.8, 25.6, -12395.1),
    ["Sweet Thief"] = Vector3.new(-77.6, 25.6, -12765.6),
    ["Candy Rebel"] = Vector3.new(166.8, 25.6, -13035.3),
    ["Candy Pirate"] = Vector3.new(-1226.8, 36.3, -14777.6),
    ["Snow Demon"] = Vector3.new(-936.2, 14.0, -14552.5),
    ["Isle Outlaw"] = Vector3.new(-16351.8, 23.5, -282.5),
    ["Island Boy"] = Vector3.new(-16736.2, 22.2, -131.7),
    ["Sun-kissed Warrior"] = Vector3.new(-16413.5, 56.7, 1054.4),
    ["Isle Champion"] = Vector3.new(-16735.7, 23.3, 1110.6),
    ["Serpent Hunter"] = Vector3.new(-16536.0, 106.9, 1347.1),
    ["Skull Slayer"] = Vector3.new(-16829.4, 193.2, 1753.4),
    ["Reef Bandit"] = Vector3.new(10899.9, -2145.2, 9279.3),
    ["Coral Pirate"] = Vector3.new(10703.7, -2087.3, 9255.4),
    ["Sea Chanter"] = Vector3.new(10680.1, -2056.7, 9933.9),
    ["Ocean Prophet"] = Vector3.new(11129.8, -2007.8, 10051.5),
    ["Grand Devotee"] = Vector3.new(9559.2, -1994.4, 9798.7),
}
M.kills = {
    Bandit = 5, Monkey = 6, Gorilla = 8, Pirate = 8, Brute = 8,
    ["Desert Bandit"] = 8, ["Desert Officer"] = 6, ["Snow Bandit"] = 7, Snowman = 8,
    ["Chief Petty Officer"] = 8, ["Vice Admiral"] = 1, ["Sky Bandit"] = 7, ["Dark Master"] = 8,
    Prisoner = 8, ["Dangerous Prisoner"] = 8, ["Toga Warrior"] = 7, Gladiator = 8,
    ["Military Soldier"] = 7, ["Military Spy"] = 8, ["Fishman Warrior"] = 8, ["Fishman Commando"] = 7,
    Shanda = 9, ["Royal Squad"] = 8, ["Royal Soldier"] = 8, ["Galley Pirate"] = 8, ["Galley Captain"] = 9,
    Raider = 8, Mercenary = 8, ["Swan Pirate"] = 8, ["Factory Staff"] = 8,
    ["Marine Lieutenant"] = 8, ["Marine Captain"] = 9, Zombie = 8, Vampire = 8,
    ["Snow Trooper"] = 8, ["Winter Warrior"] = 9, ["Lab Subordinate"] = 8, ["Horned Warrior"] = 9,
    ["Magma Ninja"] = 8, ["Lava Pirate"] = 8, ["Ship Deckhand"] = 8, ["Ship Engineer"] = 8,
    ["Ship Steward"] = 8, ["Ship Officer"] = 8, ["Arctic Warrior"] = 8, ["Snow Lurker"] = 8,
    ["Sea Soldier"] = 8, ["Water Fighter"] = 8,
    ["Pirate Millionaire"] = 8, ["Pistol Billionaire"] = 8, ["Dragon Crew Warrior"] = 8,
    ["Marine Commodore"] = 8, ["Marine Rear Admiral"] = 8, ["Fishman Raider"] = 8, ["Fishman Captain"] = 8,
    ["Forest Pirate"] = 8, ["Mythological Pirate"] = 8, ["Jungle Pirate"] = 8, ["Musketeer Pirate"] = 8,
    ["Reborn Skeleton"] = 8, ["Living Zombie"] = 8, ["Posessed Mummy"] = 8, ["Peanut Scout"] = 8,
    ["Peanut President"] = 8, ["Ice Cream Chef"] = 8, ["Ice Cream Commander"] = 8, ["Baking Staff"] = 8,
    ["Head Baker"] = 8, ["Cocoa Warrior"] = 8, ["Chocolate Bar Battler"] = 8, ["Sweet Thief"] = 8,
    ["Candy Rebel"] = 8, ["Candy Pirate"] = 8, ["Snow Demon"] = 8, ["Isle Outlaw"] = 8, ["Island Boy"] = 8,
    ["Sun-kissed Warrior"] = 8, ["Isle Champion"] = 8, ["Serpent Hunter"] = 8, ["Skull Slayer"] = 8,
    ["Reef Bandit"] = 8, ["Coral Pirate"] = 8, ["Sea Chanter"] = 8, ["Ocean Prophet"] = 8, ["Grand Devotee"] = 8,
}

M.bosses = {
    { name = "Chef", level = 55, pos = Vector3.new(-1120.5, 54.7, 4121.2) },
    { name = "Yeti", level = 110, pos = Vector3.new(1181.7, 104.0, -1616.9) },
    { name = "Mob Boss mục tiêu", level = 120, pos = Vector3.new(-2880.7, 6.7, 5430.9) },
    { name = "Saber Expert", level = 200, pos = Vector3.new(-1527.2, 34.1, -33.2) },
    { name = "Warden", level = 230, pos = Vector3.new(5623.2, 1.4, 733.8) },
    { name = "Magma General", level = 350, pos = Vector3.new(-5625.7, 55.4, 8623.0) },
    { name = "Fishman Lord", level = 425, pos = Vector3.new(61352.9, 67.2, 1029.1) },
    { name = "Sky Warlord", level = 500, pos = Vector3.new(-6271.6, 5472.8, 1887.8) },
    { name = "Cyborg", level = 675, pos = Vector3.new(6252.4, 9.3, 4941.4) },
    { name = "Ice Admiral", level = 700, pos = Vector3.new(1212.4, 20.4, -1429.6) },
}
M.bosses2 = {
    { name = "Diamond", level = 750, pos = Vector3.new(-1711.4, 206.0, -97.1) },
    { name = "Jeremy", level = 850, pos = Vector3.new(2338.0, 451.4, 700.1) },
    { name = "Smoke Admiral", level = 1150, pos = Vector3.new(-4857.4, 233.7, -5583.2) },
    { name = "Awakened Ice Admiral", level = 1400, pos = Vector3.new(6551.8, 325.3, -6989.9) },
    { name = "rip_indra", level = 1500, pos = Vector3.new(-26952.3, 21.5, 329.4) },
}
M.bosses3 = {
    { name = "Kilo Admiral", level = 1750, pos = Vector3.new(2998.3, 508.8, -7344.3) },
    { name = "Captain Elephant", level = 1875, pos = Vector3.new(-13365.5, 321.2, -8485.0) },
    { name = "Longma", level = 2000, pos = Vector3.new(-10156.2, 337.8, -9445.9) },
    { name = "Cake Queen", level = 2175, pos = Vector3.new(-678.5, 381.9, -11114.3) },
    { name = "Cake Prince", level = 2200, pos = Vector3.new(-2089.9, 4536.9, -14800.0) },
}
M.sea3materials = {
    { mat = "Fish Tail",       mob = "Fishman Raider" },
    { mat = "Mystic Droplet",  mob = "Ocean Prophet" },
    { mat = "Ectoplasm",       mob = "Reborn Skeleton" },
    { mat = "Dragon Scale",    mob = "Dragon Crew Warrior" },
    { mat = "Gunpowder",       mob = "Pirate Millionaire" },
}
M.sea2materials = {
    { mat = "Scrap Metal",    mob = "Factory Staff" },
    { mat = "Vampire Fang",   mob = "Vampire" },
    { mat = "Magma Ore",      mob = "Magma Ninja" },
    { mat = "Conjured Cocoa", mob = "Ship Deckhand" },
    { mat = "Mystic Droplet", mob = "Water Fighter" },
}
M.selectedBoss = nil
M.selected = nil
M._statAuto, M._farmOn, M._bossOn, M._nearestOn, M._warn = false, false, false, false, 0
M._curKey, M._target = nil, nil
M._killCount, M._killReq, M._prevAlive = 0, 8, nil

local function commF() local r = RS:FindFirstChild("Remotes"); return r and r:FindFirstChild("CommF_") end
local function hrp() local ch = LP.Character; return ch and ch:FindFirstChild("HumanoidRootPart") end

function M.playerLevel()
    local ok, lv = pcall(function() return LP.Data.Level.Value end)
    return (ok and lv) or 1
end

function M.currentList()
    local info = M._core and M._core.modules.info
    local sea = info and info.sea
    if sea == "Sea3" then return M.sea3 end
    if sea == "Sea2" then return M.sea2 end
    return M.sea1
end

function M.bestForLevel()
    local list = M.currentList()
    local lv, best = M.playerLevel(), list[1]
    for _, q in ipairs(list) do if q.level <= lv then best = q else break end end
    return best
end

function M.aliveMobs(name)
    local folder, list = workspace:FindFirstChild("Enemies"), {}
    if folder then
        for _, e in ipairs(folder:GetChildren()) do
            if e.Name:lower() == name:lower() then
                local hum = e:FindFirstChildOfClass("Humanoid")
                if hum and hum.Health > 0 then list[#list + 1] = e end
            end
        end
    end
    return list
end

function M.nearestMob(name)
    local h, folder = hrp(), workspace:FindFirstChild("Enemies")
    if not h or not folder then return end
    local best, bestD
    for _, e in ipairs(folder:GetChildren()) do
        if e.Name:lower() == name:lower() then
            local hum = e:FindFirstChildOfClass("Humanoid")
            local part = e:FindFirstChild("HumanoidRootPart") or e.PrimaryPart
            if hum and hum.Health > 0 and part then
                local d = (part.Position - h.Position).Magnitude
                if not bestD or d < bestD then best, bestD = e, d end
            end
        end
    end
    return best
end

function M.warnEnemies(want)
    if os.clock() - M._warn < 4 then return end
    M._warn = os.clock()
    local folder, seen, list = workspace:FindFirstChild("Enemies"), {}, {}
    if folder then for _, e in ipairs(folder:GetChildren()) do if not seen[e.Name] then seen[e.Name] = true; list[#list + 1] = e.Name end end end
    if M._core then M._core.warn("no '" .. want .. "' nearby; enemies:", table.concat(list, ", ")) end
end

local function isKind(t, kind)
    if kind == "Fruit" then
        local o = t:GetAttribute("OriginalName")
        return (o and tostring(o):find("-") ~= nil) or t.ToolTip == "Blox Fruit"
    end
    return t.ToolTip == kind
end
function M.equipWeapon(kind)
    local ch = LP.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    if not (ch and hum) then return end
    local eq = ch:FindFirstChildOfClass("Tool")
    if eq and isKind(eq, kind) then return end
    for _, pool in ipairs({ ch, LP:FindFirstChild("Backpack") }) do
        if pool then
            for _, t in ipairs(pool:GetChildren()) do
                if t:IsA("Tool") and isKind(t, kind) then hum:EquipTool(t); return end
            end
        end
    end
end

function M.startQuest()
    local c = commF()
    if not c then return end
    local q = M.selected or M.bestForLevel()
    pcall(function() return c:InvokeServer("StartNhiệm vụ", q.id, q.tier) end)
    if M._core then M._core.info("StartNhiệm vụ", q.id, q.tier, q.label) end
end

function M.addPoint(stat, amount)
    local c = commF()
    if not c then return end
    stat, amount = stat or M.config.stat, amount or M.config.statAmount
    pcall(function() return c:InvokeServer("AddPoint", stat, amount) end)
    if M._core then M._core.info("AddPoint", stat, amount) end
end

local function loop(flag, fn, interval)
    if not M._core then return end
    M._core.spawn(function() while M[flag] do fn(); task.wait(interval) end end)
end

function M.setStatAuto(on) M._statAuto = on; if on then loop("_statAuto", function() M.addPoint() end, 1) end end

function M._farmStep(combat, teleport)
    local q = M.selected or M.bestForLevel()
    M._mobName = q.mob
    local key = q.id .. "#" .. q.tier

    local fr = M._core.modules.fruits
    local ffruit, fpart = nil, nil
    if fr and fr._collect then ffruit, fpart = fr.nearestGroundFruit(M._fruitSkip) end
    if ffruit and fpart and teleport then
        M._collecting = true
        teleport.go(fpart.Position)
        M._fruitTries[ffruit] = (M._fruitTries[ffruit] or 0) + 1
        if M._fruitTries[ffruit] > 5 then M._fruitSkip[ffruit] = true end
        task.wait(0.5)
        return
    end
    M._collecting = false

    local list = M.aliveMobs(q.mob)
    local curr = {}
    for _, e in ipairs(list) do curr[e] = true end
    if M._prevAlive then
        for e in pairs(M._prevAlive) do if not curr[e] then M._killCount = M._killCount + 1 end end
    end
    M._prevAlive = curr
    if key ~= M._curKey then
        M._curKey, M._target, M._anchor = key, nil, nil
        M._killCount, M._killReq, M._prevAlive = 0, (q.kills or M.kills[q.mob] or 8), nil
        M.startQuest()
    elseif M._killCount >= M._killReq then
        M._killCount = 0
        M.startQuest()
    end

    local target = M.nearestMob(q.mob)
    if target and teleport and combat then
        if target ~= M._target then M._target = target end
        local part = target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart
        local h = hrp()
        if M.config.bring then
            if not M._anchor and part and h then
                if (part.Position - h.Position).Magnitude > M.config.hoverRange then
                    teleport.go(part.Position + Vector3.new(0, M.config.heightOffset, 0))
                else
                    M._anchor = part.Position
                    if teleport then teleport.cancel() end
                end
            end
        elseif part and h and (part.Position - h.Position).Magnitude > M.config.hoverRange then
            teleport.go(part.Position + Vector3.new(0, M.config.heightOffset, 0))
        end
        if M.config.equip then M.equipWeapon(M.config.equipType) end
        if M.config.bring then
            for _, e in ipairs(list) do combat.attackOnce(e) end
        else
            combat.attackOnce(target)
        end
        if combat.config.targetPlayers then combat.attackPlayersInRange(combat.config.playerRange) end
        task.wait(M.config.attackInterval)
    elseif M.config.bring and M._anchor then
        task.wait(1)
    else
        local sp, h = M.spawns[q.mob], hrp()
        if sp and teleport and h then
            local dist = (h.Position - sp).Magnitude
            if dist > 150 then
                teleport.go(sp + Vector3.new(0, M.config.heightOffset, 0))
                -- wait the actual fly time (distance / speed) + buffer, so we attack only once arrived
                task.wait(math.clamp(dist / ((teleport.config and teleport.config.speed) or 100), 0.3, 90) + 0.4)
            else
                task.wait(1.2)
            end
        else
            M.warnEnemies(q.mob)
            task.wait(M.config.attackInterval)
        end
    end
end

-- _farmGen versions the loop: a restart bumps the gen so any stale loop exits on its next check.
function M._runFarmLoop()
    local gen = M._farmGen
    M._core.spawn(function()
        local combat, teleport = M._core.modules.combat, M._core.modules.teleport
        if combat and combat.setupHitId then combat.setupHitId() end   -- re-equip weapon -> register a valid hitId
        while M._farmOn and M._farmGen == gen do
            M._lastTick = os.clock()
            local ok, err = pcall(M._farmStep, combat, teleport)
            if not ok and M._core then M._core.warn("farm step:", tostring(err)); task.wait(0.3) end
        end
    end)
end

function M.startWatchdog()
    if M._watchdogOn then return end
    M._watchdogOn = true
    M._core.spawn(function()
        while M._farmOn do
            if M._lastTick and (os.clock() - M._lastTick) > 4 then
                if M._core then M._core.warn("farm watchdog: restarting loop") end
                M._farmGen = (M._farmGen or 0) + 1
                M._lastTick = os.clock()
                M._runFarmLoop()
            end
            task.wait(2)
        end
        M._watchdogOn = false
    end)
end

function M.setFarm(on)
    M._farmOn = on
    if on then M._bossOn, M._nearestOn = false, false end
    if not M._core then return end
    M._curKey, M._target, M._collecting, M._anchor = nil, nil, false, nil
    M._killCount, M._killReq, M._prevAlive = 0, 8, nil
    M._fruitSkip = setmetatable({}, { __mode = "k" })
    M._fruitTries = setmetatable({}, { __mode = "k" })
    M._decollided = setmetatable({}, { __mode = "k" })
    if on and not M.selected and M._ui then M._ui.notify("Tự động nhiệm vụ: " .. M.bestForLevel().label) end
    if on then
        M._farmGen = (M._farmGen or 0) + 1
        M._lastTick = os.clock()
        M._runFarmLoop()
        M.startWatchdog()
    end
    M._core.info("level farm", on and "ON" or "OFF")
end

function M.setNearestFarm(on)
    M._nearestOn = on
    if on then M._farmOn, M._bossOn = false, false end
    if not (on and M._core) then return end
    M._mobName, M._anchor, M._target = nil, nil, nil
    M._core.spawn(function()
        local combat, teleport = M._core.modules.combat, M._core.modules.teleport
        if combat and combat.setupHitId then combat.setupHitId() end
        while M._nearestOn do
            local target = combat and combat.nearest(1e9)
            if target and teleport and combat then
                M._target = target
                local part = target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart
                local h = hrp()
                if part and h and (part.Position - h.Position).Magnitude > M.config.hoverRange then
                    teleport.go(part.Position + Vector3.new(0, M.config.heightOffset, 0))
                end
                if M.config.equip then M.equipWeapon(M.config.equipType) end
                combat.attackOnce(target)
                if combat.config.targetPlayers then combat.attackPlayersInRange(combat.config.playerRange) end
            else
                M._target = nil
            end
            task.wait(M.config.attackInterval)
        end
    end)
    M._core.info("nearest farm", on and "ON" or "OFF")
end

function M.setBossFarm(on)
    M._bossOn = on
    if on then M._farmOn, M._nearestOn = false, false end
    if not (on and M._core) then return end
    M._target = nil
    M._core.spawn(function()
        local combat, teleport = M._core.modules.combat, M._core.modules.teleport
        if combat and combat.setupHitId then combat.setupHitId() end
        while M._bossOn do
            local b = M.selectedBoss
            if not b then task.wait(1) else
                local target = M.nearestMob(b.name)
                if target then
                    M._target = target
                    local part = target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart
                    local h = hrp()
                    if part and h and teleport and (part.Position - h.Position).Magnitude > M.config.hoverRange then
                        teleport.go(part.Position + Vector3.new(0, M.config.heightOffset, 0))
                    end
                    if M.config.equip then M.equipWeapon(M.config.equipType) end
                    if combat then
                        combat.attackOnce(target)
                        if combat.config.targetPlayers then combat.attackPlayersInRange(combat.config.playerRange) end
                    end
                    task.wait(M.config.attackInterval)
                else
                    M._target = nil
                    if teleport and b.pos then teleport.go(b.pos + Vector3.new(0, M.config.heightOffset, 0)) end
                    task.wait(2)
                end
            end
        end
    end)
    M._core.info("boss farm", on and ("ON " .. (M.selectedBoss and M.selectedBoss.name or "")) or "OFF")
end

local function entryByMob(list, mob)
    for _, q in ipairs(list) do if q.mob == mob then return q end end
end

function M.setMaterialFarm(on)
    if on then
        local list = M.currentList()
        local src = M._matMob or (list[1] and list[1].mob)
        local q = src and entryByMob(list, src)
        if not q then if M._ui then M._ui.notify("Chọn vật liệu trước") end return end
        M.selected, M._curKey = q, nil
        if M._ui then M._ui.notify("Farm vật liệu: " .. src) end
    end
    M.setFarm(on)
end

function M.setAutoNextIsland(on)
    if on then M.selected, M._curKey = nil, nil end
    M.setFarm(on)
end

function M.stop()
    M._statAuto, M._farmOn, M._bossOn, M._nearestOn = false, false, false, false
    local h = hrp()
    if h and h.Anchored then h.Anchored = false end
end

function M.init(Core, UI)
    M._core, M._ui = Core, UI

    Core.track(RunService.RenderStepped:Connect(function()
        if not (M._farmOn or M._bossOn or M._nearestOn) then return end
        local h = hrp()
        if not h then return end
        if h.Anchored then h.Anchored = false end
        h.AssemblyLinearVelocity = Vector3.zero
        if M._collecting then return end

        if M.config.bring and M._anchor then
            h.CFrame = CFrame.new(M._anchor + Vector3.new(0, M.config.heightOffset, 0))
            h.AssemblyLinearVelocity = Vector3.zero
            if M._mobName then
                local folder = workspace:FindFirstChild("Enemies")
                if folder then
                    for _, e in ipairs(folder:GetChildren()) do
                        if e.Name:lower() == M._mobName:lower() then
                            local hum = e:FindFirstChildOfClass("Humanoid")
                            local ep = e:FindFirstChild("HumanoidRootPart") or e.PrimaryPart
                            if hum and hum.Health > 0 and ep then
                                if not M._decollided[e] then
                                    for _, bp in ipairs(e:GetDescendants()) do
                                        if bp:IsA("BasePart") then bp.CanCollide = false end
                                    end
                                    M._decollided[e] = true
                                end
                                ep.CFrame = CFrame.new(M._anchor)
                                ep.AssemblyLinearVelocity = Vector3.zero
                            end
                        end
                    end
                end
            end
        else
            local t = M._target
            local part = t and (t:FindFirstChild("HumanoidRootPart") or t.PrimaryPart)
            if part and (part.Position - h.Position).Magnitude < M.config.hoverRange then
                h.CFrame = CFrame.new(part.Position + Vector3.new(0, M.config.heightOffset, 0))
                h.AssemblyLinearVelocity = Vector3.zero
            end
        end
    end))

    local combat = Core.modules.combat

    local function buildFarm(page, mobs, bosses, saber, materials)
        UI.toggle(page, "Tự động farm cấp", "Nhận nhiệm vụ Tới mob và tấn công", false, function(s) M.setFarm(s) end)
        UI.toggle(page, "Farm mob gần nhất", "Farm mob gần nhất không nhận nhiệm vụ", false, function(s) M.setNearestFarm(s) end)
        if materials then
            UI.toggle(page, "Tự động tới đảo tiếp theo", "Farm mob theo cấp và tới đảo tiếp theo", false, function(s) M.setAutoNextIsland(s) end)
        end
        local labels = { "Auto (by level)" }
        for _, q in ipairs(mobs) do labels[#labels + 1] = q.label end
        UI.dropdown(page, "Nhiệm vụ", "Mob mục tiêu (Tự động theo cấp)", labels, function(sel)
            if sel == "Auto (by level)" then M.selected = nil
            else for _, q in ipairs(mobs) do if q.label == sel then M.selected = q; break end end end
            M._curKey = nil
        end)
        UI.slider(page, "Tầm nâng", "Số lượng Studs Trên mob", 0, 40, M.config.heightOffset, function(v) M.config.heightOffset = v end)
        UI.toggle(page, "Gom mob", "Gom mob về một điểm dưới chân bạn", false, function(s) M.config.bring = s end)

        UI.toggle(page, "Tự động tấn công mob", "Tấn công mob gần nhất không cần bật farm", false, function(s)
            if combat then combat.setMobAuto(s) end
        end)
        UI.slider(page, "Tầm đánh", "Bán kính phát hiện mob", 1, 300, combat and combat.config.range or 120, function(v)
            if combat then combat.config.range = v end
        end)

        UI.dropdown(page, "Tự động cầm vũ khí", "Vũ khí dùng khi farm", { "Melee", "Sword", "Gun", "Fruit" }, function(s) M.config.equipType = s end)
        UI.toggle(page, "Tự động cầm vũ khí on", "Cầm vũ khí đã chọn để farm", false, function(s) M.config.equip = s end)

        UI.section(page, "Boss")
        local bl = {}
        for _, b in ipairs(bosses) do bl[#bl + 1] = ("%s (Lv %d)"):format(b.name, b.level) end
        UI.dropdown(page, "Boss mục tiêu", "Boss mục tiêu to farm (long respawn)", bl, function(sel)
            for _, b in ipairs(bosses) do if ("%s (Lv %d)"):format(b.name, b.level) == sel then M.selectedBoss = b; break end end
        end)
        UI.toggle(page, "Farm Boss mục tiêu", "Tới Boss và tiêu diệt khi hồi sinh", false, function(s) M.setBossFarm(s) end)
        if saber then
            UI.toggle(page, "Saber Tự động", "Farm Saber Expert Để mở khóa Saber", false, function(s)
                if s then for _, b in ipairs(bosses) do if b.name == "Saber Expert" then M.selectedBoss = b; break end end end
                M.setBossFarm(s)
            end)
        end

        if materials then
            UI.section(page, "Vật liệu")
            local mlabels = {}
            for _, m in ipairs(materials) do mlabels[#mlabels + 1] = m.mat .. "  (" .. m.mob .. ")" end
            UI.dropdown(page, "Vật liệu", "Vật liệu to farm (its source mob)", mlabels, function(sel)
                for _, m in ipairs(materials) do if (m.mat .. "  (" .. m.mob .. ")") == sel then M._matMob = m.mob; break end end
            end)
            UI.toggle(page, "Farm vật liệu", "Farm mob nguồn của vật liệu đã chọn", false, function(s) M.setMaterialFarm(s) end)
        end

        UI.section(page, "Chỉ số")
        UI.dropdown(page, "Chỉ số", "Chỉ số to level up", M.stats, function(s) M.config.stat = s end)
        UI.slider(page, "Số lượng", "Điểm mỗi lần", 1, 100, M.config.statAmount, function(v) M.config.statAmount = v end)
        UI.toggle(page, "Tự động thêm điểm", "Dùng điểm liên tục", false, function(s) M.setStatAuto(s) end)
    end

    buildFarm(UI.page("Farm"), M.sea1, M.bosses, true, nil)
    buildFarm(UI.page("Farm 2"), M.sea2, M.bosses2, false, M.sea2materials)
    buildFarm(UI.page("Farm 3"), M.sea3, M.bosses3, false, M.sea3materials)

    Core.register("farm", M)
    return M
end

return M
end)()

genv.__BF_PLAYER = (function()
-- Player: ESP, mobility (Xuyên tường / Đi trên nước / Speed / Jump), Haki keep-on, Phòng thủ AFK.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer

local M = {}
M._esp = {}
M._espOn = false
M.config = {
    noclip = false, walkWater = false, speedOn = false, walkSpeed = 50, jumpOn = false, jumpPower = 120,
    ken = false, buso = false,
    antiAfk = true,
}
M._platform, M._hakiRunning = nil, false

local function hrp(ch) return ch and ch:FindFirstChild("HumanoidRootPart") end
local function myHrp() return LP.Character and LP.Character:FindFirstChild("HumanoidRootPart") end
local function myHum() return LP.Character and LP.Character:FindFirstChildOfClass("Humanoid") end

local function makeEsp(ch)
    local hl = Instance.new("Highlight")
    hl.FillColor = Color3.fromRGB(255, 80, 80)
    hl.OutlineColor = Color3.fromRGB(255, 255, 255)
    hl.FillTransparency = 0.6
    hl.Adornee = ch; hl.Parent = ch
    local bb = Instance.new("BillboardGui")
    bb.Size = UDim2.fromOffset(120, 28); bb.StudsOffset = Vector3.new(0, 3, 0)
    bb.AlwaysOnTop = true
    bb.Adornee = ch:FindFirstChild("HumanoidRootPart") or ch; bb.Parent = ch
    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1; lbl.Size = UDim2.fromScale(1, 1)
    lbl.Font = Enum.Font.Gotham; lbl.TextSize = 11; lbl.TextColor3 = Color3.new(1, 1, 1)
    lbl.TextStrokeTransparency = 0.5; lbl.Parent = bb
    return { hl = hl, bb = bb, lbl = lbl, char = ch }
end

function M.others()
    local t = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LP and p.Character then t[#t + 1] = p end
    end
    return t
end

function M.setESP(on)
    M._espOn = on
    if not on then
        for _, e in pairs(M._esp) do pcall(function() e.hl:Destroy(); e.bb:Destroy() end) end
        M._esp = {}
    end
end

local function remotes() return RS:FindFirstChild("Remotes") end
function M.hakiLoop()
    if M._hakiRunning or not M._core then return end
    M._hakiRunning = true
    M._core.spawn(function()
        while M.config.ken or M.config.buso do
            local ch = LP.Character
            local r = remotes()
            if ch and r then
                local kenOn = LP:GetAttribute("KenActive") or ch:GetAttribute("KenActive")
                local busoOn = ch:GetAttribute("BusoEnabled") or LP:GetAttribute("BusoEnabled")
                if M.config.ken and not kenOn then
                    local ce = r:FindFirstChild("CommE")
                    if ce then pcall(function() ce:FireServer("Ken", true) end) end
                end
                if M.config.buso and not busoOn then
                    local cf = r:FindFirstChild("CommF_")
                    if cf then pcall(function() cf:InvokeServer("Buso") end) end
                end
            end
            task.wait(0.5)
        end
        M._hakiRunning = false
    end)
end
function M.setKen(on)
    M.config.ken = on
    if on then M.hakiLoop()
    else
        local r = remotes(); local ce = r and r:FindFirstChild("CommE")
        if ce and LP:GetAttribute("KenActive") then pcall(function() ce:FireServer("Ken", false) end) end
    end
end
function M.setBuso(on)
    M.config.buso = on
    if on then M.hakiLoop()
    else
        local ch = LP.Character; local r = remotes(); local cf = r and r:FindFirstChild("CommF_")
        if ch and cf and ch:GetAttribute("BusoEnabled") then pcall(function() cf:InvokeServer("Buso") end) end
    end
end

function M.setAntiAfk(on) M.config.antiAfk = on and true or false end

function M.stop()
    M.setESP(false)
    M.config.ken, M.config.buso = false, false
    if M._platform then M._platform:Destroy(); M._platform = nil end
    local h = myHum()
    if h then h.WalkSpeed = 16 end
end

function M.init(Core, UI)
    M._core = Core

    local VirtualUser = game:GetService("VirtualUser")
    Core.track(LP.Idled:Connect(function()
        if not M.config.antiAfk then return end
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
    end))

    local page = UI.page("Player")

    UI.toggle(page, "ESP Người chơi", "Hiển thị vị trí và khoảng cách người chơi", true, function(s) M.setESP(s) end)

    UI.section(page, "Di chuyển")
    UI.toggle(page, "Xuyên tường", "Đi xuyên tường", false, function(s) M.config.noclip = s end)
    UI.toggle(page, "Đi trên nước", "Tạo sàn vô hình trên nước", true, function(s) M.config.walkWater = s end)
    UI.toggle(page, "Tăng tốc độ", "Đi nhanh hơn", false, function(s) M.config.speedOn = s end)
    UI.slider(page, "Tốc độ đi bộ", "Giá trị tốc độ", 16, 300, M.config.walkSpeed, function(v) M.config.walkSpeed = v end)
    UI.toggle(page, "Nhảy cao", "Nhảy cao hơn", false, function(s) M.config.jumpOn = s end)
    UI.slider(page, "Lực nhảy", "Giá trị nhảy", 50, 500, M.config.jumpPower, function(v) M.config.jumpPower = v end)

    UI.section(page, "Haki")
    UI.toggle(page, "Bật Ken Tự động", "Bật Haki Quan sát liên tục (Phải mở khóa trước)", true, function(s) M.setKen(s) end)
    UI.toggle(page, "Bật Buso Tự động", "Bật Haki Vũ trang liên tục (Phải mở khóa trước)", true, function(s) M.setBuso(s) end)

    UI.section(page, "Công cụ")
    UI.toggle(page, "Phòng thủ AFK", "Chống bị kick khi đứng yên 20 Phút (Để bật)", true, function(s) M.setAntiAfk(s) end)

    Core.track(RunService.Heartbeat:Connect(function()
        if not M._espOn then return end
        local mh = myHrp()
        for _, p in ipairs(M.others()) do
            local ch = p.Character
            if ch then
                local e = M._esp[p]
                if e and e.char ~= ch then pcall(function() e.hl:Destroy(); e.bb:Destroy() end); e, M._esp[p] = nil, nil end
                if not e then e = makeEsp(ch); M._esp[p] = e end
                local h = hrp(ch)
                local d = (h and mh) and math.floor((h.Position - mh.Position).Magnitude) or 0
                e.lbl.Text = p.Name .. "\n" .. d .. "m"
            end
        end
    end))

    Core.track(RunService.Stepped:Connect(function()
        if not M.config.noclip then return end
        local ch = LP.Character
        if ch then
            for _, part in ipairs(ch:GetDescendants()) do
                if part:IsA("BasePart") and part.CanCollide then part.CanCollide = false end
            end
        end
    end))

    -- RenderStepped runs after the game's own controller, so our values win the frame.
    Core.track(RunService.RenderStepped:Connect(function()
        local h = myHum()
        if h then
            if M.config.speedOn then h.WalkSpeed = M.config.walkSpeed end
            if M.config.jumpOn then h.UseJumpPower = true; h.JumpPower = M.config.jumpPower end
        end
    end))

    Core.track(RunService.Heartbeat:Connect(function()
        local hp = myHrp()
        local h = myHum()
        -- Pause the platform while farming: Sea 3 submerged islands are underwater, and the
        -- platform would shove the character back up to the surface, away from the mobs.
        local farm = M._core and M._core.modules.farm
        local farming = farm and (farm._farmOn or farm._bossOn or farm._nearestOn)
        if M.config.walkWater and not farming and hp and h then
            local swimming = (h:GetState() == Enum.HumanoidStateType.Swimming)
            if swimming and not M._platform then
                M._platform = Instance.new("Part")
                M._platform.Size = Vector3.new(30, 1, 30); M._platform.Anchored = true
                M._platform.CanCollide = true; M._platform.Transparency = 1; M._platform.Parent = workspace
                M._waterY = hp.Position.Y - 1
            end
            if M._platform then
                M._platform.Position = Vector3.new(hp.Position.X, M._waterY, hp.Position.Z)
                if hp.Position.Y < M._waterY + 1 then
                    hp.CFrame = CFrame.new(hp.Position.X, M._waterY + 3, hp.Position.Z)
                end
            end
        elseif M._platform then
            M._platform:Destroy(); M._platform = nil
        end
    end))

    Core.register("player", M)
    return M
end

return M
end)()

genv.__BF_FRUITS = (function()
-- Tráis: devil-fruit finder/teleport + gacha rolls.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer

local M = {}
M.config = { chestCooldown = 3.5, randomCooldown = 90, storePoll = 3, storeHandPoll = 2 }
function M._setStatus(_) end
M.FRUITS = {
    "Barrier", "Blade", "Blizzard", "Bomb", "Buddha", "Chop", "Control", "Creation", "Dark",
    "Diamond", "Door", "Dough", "Dragon", "Eagle", "Falcon", "Flame", "Gas", "Ghost", "Gravity",
    "Ice", "Kilo", "Kitsune", "Leopard", "Light", "Lightning", "Love", "Magma", "Mammoth",
    "Mochi", "Pain", "Paw", "Phoenix", "Portal", "Quake", "Revive", "Rocket", "Rubber", "Rumble",
    "Sand", "Shadow", "Smoke", "Sound", "Spider", "Spike", "Spin", "Spirit", "Spring", "String",
    "T-Rex", "Venom", "Yeti",
}
M.selectedFruit = nil
M._fruitEsp, M._collect, M._snipe, M._store, M._random = false, false, false, false, false
M._chestOn, M._chestEspOn, M._chestEsp, M._collected, M._fruitEspMap = false, false, {}, {}, {}

local fireprompt = fireproximityprompt or function() end

local function hrp() local ch = LP.Character; return ch and ch:FindFirstChild("HumanoidRootPart") end
local function teleport() return M._core and M._core.modules.teleport end
local function commF() local r = RS:FindFirstChild("Remotes"); return r and r:FindFirstChild("CommF_") end

function M.getStock()
    local c = commF()
    if not c then return {} end
    local ok, map = pcall(function() return c:InvokeServer("GetTráis", false) end)
    return (ok and type(map) == "table") and map or {}
end

function M.fruitNames()
    local names = table.clone(M.FRUITS)
    table.sort(names)
    return names
end

function M.buy(name)
    local c = commF()
    if not (c and name) then return end
    local ok, res = pcall(function() return c:InvokeServer("PurchaseRawTrái", name, false) end)
    if M._core then M._core.info("PurchaseRawTrái", name, "ok=" .. tostring(ok), "res=" .. tostring(res)) end
    return res
end

function M.setSnipe(on)
    M._snipe = on
    if not (on and M._core) then return end
    M._core.spawn(function()
        while M._snipe do
            if M.selectedFruit then
                for _, v in pairs(M.getStock()) do
                    if type(v) == "table" and v.OnSale and v.ColorName == M.selectedFruit then
                        M.buy(v.ColorName)
                        if M._ui then M._ui.notify("Mua thành công: " .. v.ColorName) end
                    end
                end
            end
            task.wait(M.config.storePoll)
        end
    end)
end

function M.storeHeld()
    local c = commF()
    if not c then return end
    local pools = {}
    if LP.Character then pools[#pools + 1] = LP.Character end
    local bp = LP:FindFirstChild("Backpack")
    if bp then pools[#pools + 1] = bp end
    for _, pool in ipairs(pools) do
        for _, t in ipairs(pool:GetChildren()) do
            if t:IsA("Tool") then
                local orig = t:GetAttribute("OriginalName")
                if orig and tostring(orig):find("-") then
                    pcall(function() c:InvokeServer("StoreTrái", orig, t) end)
                    if M._core then M._core.info("StoreTrái", orig) end
                end
            end
        end
    end
end

function M.setStore(on)
    M._store = on
    if not (on and M._core) then return end
    M._core.spawn(function()
        while M._store do M.storeHeld(); task.wait(M.config.storeHandPoll) end
    end)
end

local function dealerName()
    local info = M._core and M._core.modules.info
    return (info and info.sea == "Sea2") and "AdvancedTráiDealer" or "TráiDealer"
end

function M.openDealer()
    local ok, err = pcall(function()
        require(RS.Controllers.UI.FruitShop):Open(dealerName())
    end)
    if not ok and M._core then M._core.warn("openDealer failed:", tostring(err)) end
    if not ok and M._ui then M._ui.notify("Không thể mở menu cửa hàng") end
end

function M.awakenAll()
    local c = commF()
    if not c then return end
    local bought = 0
    for _ = 1, 30 do
        local ok, v = pcall(function() return c:InvokeServer("Awakener", "Awaken") end)
        if ok and v == 1 then bought = bought + 1 else break end
        task.wait(0.25)
    end
    if M._ui then M._ui.notify(bought > 0 and ("Đã thức tỉnh " .. bought .. " Kỹ năng") or "Không có gì để thức tỉnh (Phải có Fragments và trái đang cầm)") end
    if M._core then M._core.info("Awaken all", "count=" .. bought) end
end

function M.openAwakening()
    local c = commF()
    if c then pcall(function() c:InvokeServer("AwakeningChanger", "Check") end) end
    local ok = pcall(function() require(RS.Controllers.UI.Awakening):Open() end)
    if M._ui then M._ui.notify(ok and "Đã mở menu thức tỉnh" or "Cần làm Raid trước khi thức tỉnh (Xem log)") end
    if M._core then M._core.info("Awakening", "open ok=" .. tostring(ok)) end
end

local function gachaRF()
    local mods = RS:FindFirstChild("Modules")
    local n = mods and mods:FindFirstChild("Net")
    return n and n:FindFirstChild("RF/GachaNetworkRF")
end

function M.rollGacha()
    local rf = gachaRF()
    if not rf then if M._core then M._core.warn("GachaNetworkRF not found") end return end
    local p = table.pack(pcall(function() return rf:InvokeServer({ Context = "Purchase", BoxName = "ZiolesGacha" }) end))
    if M._core then
        local parts = {}
        for i = 2, p.n do parts[#parts + 1] = tostring(p[i]) end
        M._core.info("Gacha result:", table.concat(parts, " | "))
    end
    return p
end

function M.setRandom(on)
    M._random = on
    if not (on and M._core) then return end
    M._core.spawn(function()
        while M._random do
            local ok, p = pcall(M.rollGacha)
            if M._ui then M._ui.notify("Đang quay Gacha trái") end
            local cd = M.config.randomCooldown
            if ok and p then
                for i = 2, p.n do
                    if type(p[i]) == "number" and p[i] > 3 then cd = math.clamp(math.floor(p[i]), 30, 300); break end
                end
            end
            while M._random and cd > 0 do
                M._setStatus(("Gacha: Lần quay tiếp theo trong %d Giây"):format(cd))
                task.wait(1); cd = cd - 1
            end
        end
        M._setStatus("Gacha: Tắt")
    end)
end

local function fruitPart(f)
    return f:FindFirstChild("Handle") or f:FindFirstChildWhichIsA("BasePart")
end
function M.groundFruits()
    local t = {}
    for _, c in ipairs(workspace:GetChildren()) do
        if c:IsA("Tool") and (c:GetAttribute("OriginalName") or c.Name:find("-")) and fruitPart(c) then
            t[#t + 1] = c
        end
    end
    return t
end

function M.setFruitESP(on)
    M._fruitEsp = on
    if not on then
        for _, e in pairs(M._fruitEspMap) do pcall(function() e.hl:Destroy(); e.bb:Destroy() end) end
        M._fruitEspMap = {}
        return
    end
    if not M._core then return end
    M._core.spawn(function()
        while M._fruitEsp do
            local live, h = {}, hrp()
            for _, f in ipairs(M.groundFruits()) do
                local part = fruitPart(f)
                if part then
                    live[f] = true
                    local e = M._fruitEspMap[f]
                    if not e then
                        local hl = Instance.new("Highlight")
                        hl.FillColor = Color3.fromRGB(120, 220, 255)
                        hl.OutlineColor = Color3.fromRGB(255, 255, 255)
                        hl.Adornee = part; hl.Parent = part
                        local bb = Instance.new("BillboardGui")
                        bb.Size = UDim2.fromOffset(150, 20); bb.StudsOffset = Vector3.new(0, 2.5, 0)
                        bb.AlwaysOnTop = true; bb.Adornee = part; bb.Parent = part
                        local lbl = Instance.new("TextLabel")
                        lbl.BackgroundTransparency = 1; lbl.Size = UDim2.fromScale(1, 1)
                        lbl.Font = Enum.Font.GothamBold; lbl.TextSize = 13
                        lbl.TextColor3 = Color3.fromRGB(120, 220, 255); lbl.TextStrokeTransparency = 0.4
                        lbl.Parent = bb
                        e = { hl = hl, bb = bb, lbl = lbl, part = part }
                        M._fruitEspMap[f] = e
                    end
                    local d = h and math.floor((part.Position - h.Position).Magnitude) or 0
                    e.lbl.Text = ("%s  %dm"):format(f.Name, d)
                end
            end
            for f, e in pairs(M._fruitEspMap) do
                if not live[f] then pcall(function() e.hl:Destroy(); e.bb:Destroy() end); M._fruitEspMap[f] = nil end
            end
            task.wait(0.5)
        end
    end)
end

function M.nearestGroundFruit(skip)
    local h = hrp()
    local best, bestPart, bestD
    for _, f in ipairs(M.groundFruits()) do
        local p = fruitPart(f)
        if p and not (skip and skip[f]) then
            local d = h and (p.Position - h.Position).Magnitude or 0
            if not bestD or d < bestD then best, bestPart, bestD = f, p, d end
        end
    end
    return best, bestPart
end

function M.collectNearestOnce()
    local tp = teleport()
    local f, part = M.nearestGroundFruit()
    if tp and part then
        tp.go(part.Position)
        if M._core then M._core.info("fruit collect", f.Name) end
        return true
    end
    return false
end

function M.setCollect(on)
    M._collect = on
    if not (on and M._core) then return end
    M._core.spawn(function()
        while M._collect do
            local farm = M._core.modules.farm
            if farm and farm._farmOn then
                task.wait(0.5)
            elseif M.collectNearestOnce() then
                task.wait(0.5)
            else
                task.wait(0.8)
            end
        end
    end)
end

function M.chests()
    local t = {}
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("Model") and (d.Name:match("^Chest%d*$") or d.Name == "SilverChest") then
            local ok, piv = pcall(function() return d:GetPivot().Position end)
            if ok then t[#t + 1] = { model = d, pos = piv } end
        end
    end
    return t
end

function M.setChestFarm(on)
    M._chestOn, M._collected = on, {}
    if not (on and M._core) then return end
    M._core.spawn(function()
        while M._chestOn do
            local tp, h = teleport(), hrp()
            if not (tp and h) then task.wait(1) else
                local pending = {}
                for _, ch in ipairs(M.chests()) do if not M._collected[ch.model] then pending[#pending + 1] = ch end end
                if #pending == 0 then
                    if M._ui then M._ui.notify("Không có rương để mở") end
                    M._collected = {}; task.wait(3)
                else
                    table.sort(pending, function(a, b) return (a.pos - h.Position).Magnitude < (b.pos - h.Position).Magnitude end)
                    local ch = pending[1]
                    local dist = (ch.pos - h.Position).Magnitude
                    tp.go(ch.pos + Vector3.new(0, 3, 0))
                    task.wait(math.clamp(dist / 100, 0.2, 8) + 0.3)
                    M._collected[ch.model] = true
                    if M._core then M._core.info("chest ->", ch.model.Name) end
                    task.wait(M.config.chestCooldown)
                end
            end
        end
    end)
end

function M.setChestESP(on)
    M._chestEspOn = on
    if not on then
        for _, hl in pairs(M._chestEsp) do pcall(function() hl:Destroy() end) end
        M._chestEsp = {}
        return
    end
    if not M._core then return end
    M._core.spawn(function()
        local first = true
        while M._chestEspOn do
            local list = M.chests()
            if first and M._ui then M._ui.notify(#list .. " chest(s) found"); first = false end
            for _, ch in ipairs(list) do
                if not M._chestEsp[ch.model] then
                    local hl = Instance.new("Highlight")
                    hl.FillColor = Color3.fromRGB(255, 210, 60)
                    hl.OutlineColor = Color3.fromRGB(255, 255, 255)
                    hl.Adornee = ch.model; hl.Parent = ch.model
                    M._chestEsp[ch.model] = hl
                end
            end
            task.wait(2)
        end
    end)
end

function M.stop()
    M._fruitEsp, M._collect, M._snipe, M._store, M._random, M._chestOn = false, false, false, false, false, false
    M.setFruitESP(false); M.setChestESP(false)
end

function M.init(Core, UI)
    M._core, M._ui = Core, UI

    local fp = UI.page("Trái")
    UI.toggle(fp, "ESP Trái", "Hiển thị trái trên mặt đất", false, function(s) M.setFruitESP(s) end)
    UI.toggle(fp, "Nhặt trái", "Nhặt trái trên khu vực gần nhất", false, function(s) M.setCollect(s) end)
    UI.toggle(fp, "Tự động nhặt trái", "Tự động nhặt trái vào túi", false, function(s) M.setStore(s) end)

    UI.section(fp, "Shop bán trái")
    local names = M.fruitNames()
    if #names == 0 then names = { "(open dealer / retry)" } end
    UI.dropdown(fp, "Trái", "Trái muốn mua khi có bán", names, function(sel) M.selectedFruit = sel end)
    UI.toggle(fp, "Tự động mua trái mục tiêu", "Mua trái đã chọn khi có bán", false, function(s) M.setSnipe(s) end)
    UI.toggle(fp, "Tự động quay trái", "Quay Gacha trái với Zioles Theo hồi chiêu", false, function(s) M.setRandom(s) end)
    UI.button(fp, "Kho trái", "Mở menu shop trái theo biển", function() M.openDealer() end)
    UI.button(fp, "Thức tỉnh tất cả kỹ năng", "Mua toàn bộ thức tỉnh của trái đang cầm (Dùng Fragments)", function() M.awakenAll() end)
    UI.button(fp, "Menu thức tỉnh", "Mở menu thức tỉnh (Thức tỉnh toàn bộ cần làm Raid)", function() M.openAwakening() end)
    local gStat = UI.section(fp, "Gacha: Tắt")
    local gLbl = gStat and gStat:FindFirstChildWhichIsA("TextLabel")
    function M._setStatus(t) if gLbl then gLbl.Text = t end end

    local mp = UI.page("Farm")
    UI.section(mp, "Rương báu")
    UI.toggle(mp, "ESP Rương báu", "Hiển thị rương báu trên bản đồ", false, function(s) M.setChestESP(s) end)
    UI.toggle(mp, "Tự động mở rương", "Dịch chuyển mở rương từng cái Bắt đầu từ cái gần nhất", false, function(s) M.setChestFarm(s) end)

    Core.register("fruits", M)
    return M
end

return M
end)()

genv.__BF_SHOP = (function()
-- Shop: per-sea dealers, auto-buy legendary swords (Rengoku/Oroshi/Shizu).
local RS = game:GetService("ReplicatedStorage")

local M = {}
local function commF() local r = RS:FindFirstChild("Remotes"); return r and r:FindFirstChild("CommF_") end

function M.buy(action, arg)
    local c = commF()
    if not c then return end
    local ok, res = pcall(function()
        if arg ~= nil then return c:InvokeServer(action, arg) else return c:InvokeServer(action) end
    end)
    if M._core then M._core.info("Shop", action, tostring(arg), "ok=" .. tostring(ok), "res=" .. tostring(res)) end
    if M._ui then
        M._ui.notify(ok and ("Mua " .. tostring(arg or action) .. " (res " .. tostring(res) .. ")") or "Lỗi cửa hàng")
    end
end

M.swords = {
    "Katana", "Cutlass", "Iron Mace", "Dual Katana", "Bisento", "Pipe",
    "Dual-Headed Blade", "Soul Cane", "Dark Dagger", "Twin Hooks", "Longsword",
}
M.guns = { "Slingshot", "Refined Slingshot", "Flintlock", "Musket", "Cannon" }
M.styles = {
    { "Black Leg", "BuyBlackLeg" }, { "Electro", "BuyElectro" },
    { "Fishman Karate", "BuyFishmanKarate" }, { "Superhuman", "BuySuperhuman" },
}
M.haki = { "Buso", "Ken", "Geppo", "Soru" }
M.items = { "Black Cape", "Swordsman Hat", "Tomoe Ring" }

M.sea2 = {
    swords = { "Triple Katana" },
    guns = { "Dual Flintlock", "Refined Slingshot" },
    styles = {
        { "Death Step", "BuyDeathStep" }, { "Sharkman Karate", "BuySharkmanKarate" },
        { "Electric Claw", "BuyElectricClaw" }, { "Superhuman", "BuySuperhuman" },
    },
    haki = {},
    items = { "Swan Glasses", "Ghoul Mask", "Musketeer Hat", "Zebra Cap", "Warrior Helmet", "Marine Cap", "Black Spikey Coat" },
}

M.legendary = { "Shark Saw", "Saddi", "Pole (1st Form)" }
M._legendaryWant = "Any"

M.sea3 = {
    swords = {},
    guns = {},
    styles = {
        { "Dragon Talon", "BuyDragonTalon" }, { "Godhuman", "BuyGodhuman" }, { "Sanguine Art", "BuySanguineArt" },
    },
    haki = {},
    items = { "Ghoul Mask", "Pale Scarf", "Dark Coat", "Holy Crown", "Warrior Helmet" },
}

function M.legendaryOnSale()
    local c = commF()
    if not c then return nil end
    local ok, name = pcall(function() return c:InvokeServer("LegendarySwordDealer", "1") end)
    return ok and name or nil
end
function M.buyLegendary()
    local c = commF()
    if not c then return end
    return select(2, pcall(function() return c:InvokeServer("LegendarySwordDealer", "2") end))
end

function M.setAutoLegendary(on)
    M._legendaryOn = on
    if not (on and M._core) then return end
    M._core.spawn(function()
        while M._legendaryOn do
            local name = M.legendaryOnSale()
            if name and (M._legendaryWant == "Any" or name == M._legendaryWant) then
                local res = M.buyLegendary()
                if M._core then M._core.info("LegendarySword", name, "res=" .. tostring(res)) end
                if res == 1 then
                    if M._ui then M._ui.notify("Đã mua kiếm huyền thoại: " .. name) end
                elseif res == 2 then
                    if M._ui then M._ui.notify("Đã có sẵn: " .. name) end
                    M._legendaryOn = false
                    if M._legendaryToggle then M._legendaryToggle.Set(false) end
                end
            end
            task.wait(4)
        end
    end)
end

M.iceCastle = Vector3.new(6062.3, 155.3, -6880.9)
M._rengokuOn = false

local function rengokuDetection()
    local chest = workspace:FindFirstChild("RengokuChest", true)
    if not chest then
        local ice = workspace:FindFirstChild("IceCastle", true) or workspace:FindFirstChild("Ice Castle", true)
        chest = ice and ice:FindFirstChild("RengokuChest", true)
    end
    if not chest then return nil end
    local det = chest:FindFirstChild("Detection", true)
    local part = det or (chest:IsA("BasePart") and chest) or chest:FindFirstChildWhichIsA("BasePart")
    return part
end

function M.setRengoku(on)
    M._rengokuOn = on and true or false
    if not (M._rengokuOn and M._core) then return end
    local c = commF()
    if not c then if M._ui then M._ui.notify("Không tìm thấy hệ thống cửa hàng") end return end
    M._core.spawn(function()
        local tp = M._core.modules.teleport
        while M._rengokuOn do
            local part = rengokuDetection()
            if part then
                if tp then tp.go(part.Position + Vector3.new(0, 2, 0)) end
                task.wait(0.8)
                local ok, res = pcall(function() return c:InvokeServer("OpenRengoku") end)
                if M._core then M._core.info("OpenRengoku", "ok=" .. tostring(ok), tostring(res)) end
                if ok and res then
                    if M._ui then M._ui.notify("Mở rương Rengoku rồi") end
                    M._rengokuOn = false
                    if M._rengokuToggle then M._rengokuToggle.Set(false) end
                    return
                end
            else
                if tp then tp.go(M.iceCastle + Vector3.new(0, 40, 0)) end
                if M._ui then M._ui.notify("Đang tìm rương Rengoku...") end
            end
            task.wait(1.5)
        end
    end)
end

function M.init(Core, UI)
    M._core, M._ui = Core, UI

    local function buildShop(page, d)
        if #d.swords > 0 then
            UI.section(page, "Kiếm")
            for _, s in ipairs(d.swords) do UI.button(page, s, "Mua kiếm này", function() M.buy("BuyItem", s) end) end
        end
        if #d.guns > 0 then
            UI.section(page, "Súng")
            for _, g in ipairs(d.guns) do UI.button(page, g, "Mua súng này", function() M.buy("BuyItem", g) end) end
        end
        if #d.styles > 0 then
            UI.section(page, "Kỹ năng chiến đấu")
            for _, st in ipairs(d.styles) do UI.button(page, st[1], "Mua kỹ năng này", function() M.buy(st[2], true) end) end
        end
        if #d.haki > 0 then
            UI.section(page, "Haki và di chuyển")
            for _, h in ipairs(d.haki) do UI.button(page, h, "Mua " .. h, function() M.buy("BuyHaki", h) end) end
        end
        if #d.items > 0 then
            UI.section(page, "Phụ kiện")
            for _, it in ipairs(d.items) do UI.button(page, it, "Mua vật phẩm này", function() M.buy("BuyItem", it) end) end
        end
    end

    local function buildLegendary(page)
        UI.section(page, "Kiếm huyền thoại (Shop ngẫu nhiên)")
        local want = { "Any" }
        for _, s in ipairs(M.legendary) do want[#want + 1] = s end
        UI.dropdown(page, "Kiếm mục tiêu", "Chọn kiếm để mua (Gì cũng được = Mua khi có bán)", want, function(sel) M._legendaryWant = sel end)
        UI.button(page, "Mua now (if present)", "Mua the sword on sale right now", function()
            local name = M.legendaryOnSale()
            if not name then UI.notify("Không tìm thấy shop bán kiếm huyền thoại"); return end
            if M._legendaryWant ~= "Any" and name ~= M._legendaryWant then UI.notify("Đang bán: " .. name .. " (Không phải mục tiêu)"); return end
            local res = M.buyLegendary()
            UI.notify(res == 1 and ("Đã mua: " .. name) or res == 0 and "Không đủ tiền" or res == 2 and "Đã có sẵn" or "Hết hàng")
        end)
        M._legendaryToggle = UI.toggle(page, "Tự động mua kiếm huyền thoại", "Kiểm tra shop ngẫu nhiên và mua khi kiếm xuất hiện", false, function(s) M.setAutoLegendary(s) end)
    end

    buildShop(UI.page("Shop"), { swords = M.swords, guns = M.guns, styles = M.styles, haki = M.haki, items = M.items })

    local shop2 = UI.page("Shop 2")
    if shop2 then
        buildShop(shop2, M.sea2)
        buildLegendary(shop2)
        UI.section(shop2, "Kiếm đặc biệt")
        M._rengokuToggle = UI.toggle(shop2, "Rengoku Tự động", "Tới rương Ice Castle rồi tự động bật (Tự động tắt khi hoàn thành)", false, function(s) M.setRengoku(s) end)
    end

    local shop3 = UI.page("Shop 3")
    if shop3 then
        buildShop(shop3, M.sea3)
        buildLegendary(shop3)
    end

    Core.register("shop", M)
    return M
end

return M
end)()

genv.__BF_EVENTS = (function()
-- Events: raid automation + sea events (Sea 2 / Sea 3).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TPS = game:GetService("TeleportService")
local LP = Players.LocalPlayer

local M = {}
M.config = { element = "Flame" }
M._raidOn, M._inRaid, M._clearing = false, false, false
M.raidLoc = {
    Sea2 = { tube = Vector3.new(-6546.1, 310.5, -4767.7), button = Vector3.new(-6530.7, 304.8, -4798.4) },
    Sea3 = { tube = Vector3.new(-5010.1, 315.0, -2816.5), button = Vector3.new(-5010.1, 315.0, -2816.5) },
}
function M.currentRaidLoc()
    local info = M._core and M._core.modules.info
    return M.raidLoc[(info and info.sea) or "Sea2"] or M.raidLoc.Sea2
end
M.elements = {
    "Flame", "Ice", "Quake", "Dark", "Light", "Sand", "Magma", "Rumble", "Buddha", "Paw",
    "Gravity", "Dough", "Shadow", "Venom", "Control", "Spirit", "Bomb", "Spike", "Blizzard", "Phoenix",
}

function M._status(_) end
local fireprompt = fireproximityprompt or function() end
local fireclick = fireclickdetector or function() end
local firetouch = firetouchinterest or function() end
local function commF() local r = RS:FindFirstChild("Remotes"); return r and r:FindFirstChild("CommF_") end
local function spiritTree() local r = RS:FindFirstChild("Remotes"); return r and r:FindFirstChild("SpiritTree") end
local function raidsEvent() local r = RS:FindFirstChild("Remotes"); return r and r:FindFirstChild("Raids") end
local function hintRF()
    local mods = RS:FindFirstChild("Modules"); local n = mods and mods:FindFirstChild("Net")
    return n and n:FindFirstChild("RF/RequestNextRaidHint")
end
local function hrp() local ch = LP.Character; return ch and ch:FindFirstChild("HumanoidRootPart") end

function M.raidHint()
    local rf = hintRF(); if not rf then return end
    local ok, res = pcall(function() return rf:InvokeServer() end)
    return ok and type(res) == "table" and res or nil
end
local function isChip(t)
    return t:IsA("Tool") and (t.Name:find("Microchip") or tostring(t:GetAttribute("OriginalName") or ""):find("Microchip"))
end
local function chipTool()
    for _, pool in ipairs({ LP.Character, LP:FindFirstChild("Backpack") }) do
        if pool then for _, t in ipairs(pool:GetChildren()) do if isChip(t) then return t end end end
    end
end
local function chipEquipped()
    local ch = LP.Character
    if ch then for _, t in ipairs(ch:GetChildren()) do if isChip(t) then return true end end end
    return false
end
local function equipChip()
    if chipEquipped() then return true end
    local ch = LP.Character
    local hum = ch and ch:FindFirstChildOfClass("Humanoid")
    local chip = chipTool()
    if not (hum and chip) then return false end
    for _ = 1, 4 do
        pcall(function() hum:EquipTool(chip) end)
        if not chipEquipped() then pcall(function() chip.Parent = ch end) end
        task.wait(0.15)
        if chipEquipped() then return true end
    end
    return chipEquipped()
end
local function firePromptsNear(pos, radius)
    local n = 0
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("ProximityPrompt") then
            local part = d.Parent
            local pp = part and part:IsA("BasePart") and part.Position
            if pp and (pp - pos).Magnitude <= (radius or 30) then pcall(fireprompt, d); n = n + 1 end
        end
    end
    return n
end
local function triggerAround(pos, radius)
    radius = radius or 30
    local h = hrp()
    local n = 0
    for _, d in ipairs(workspace:GetDescendants()) do
        local ok = false
        if d:IsA("ProximityPrompt") or d:IsA("ClickDetector") or d:IsA("TouchTransmitter") then
            local part = d:FindFirstAncestorWhichIsA("BasePart") or (d.Parent and d.Parent:IsA("BasePart") and d.Parent)
            if part and (part.Position - pos).Magnitude <= radius then ok = true
                if d:IsA("ProximityPrompt") then pcall(fireprompt, d)
                elseif d:IsA("ClickDetector") then pcall(fireclick, d)
                elseif d:IsA("TouchTransmitter") and h then
                    pcall(firetouch, part, h, 0); task.wait(0.05); pcall(firetouch, part, h, 1)
                end
                n = n + 1
            end
        end
    end
    return n
end
function M.raidCheck()
    local c = commF(); if not c then return end
    local ok, v = pcall(function() return c:InvokeServer("RaidsNpc", "Check") end)
    if M._core then M._core.info("RaidsNpc Check", "ok=" .. tostring(ok), tostring(v)) end
    return ok and v
end
function M.buyChip()
    local c = commF(); if not c then return end
    local ok, v = pcall(function() return c:InvokeServer("RaidsNpc", "Select", M.config.element) end)
    if M._core then M._core.info("RaidsNpc Select", M.config.element, "ok=" .. tostring(ok), tostring(v)) end
    return v
end

local function setClearing(on)
    if M._clearing == on then return end
    M._clearing = on
    local combat = M._core and M._core.modules.combat
    local farm = M._core and M._core.modules.farm
    if combat then combat.setAura(on) end
    if farm then farm.setNearestFarm(on) end
end

function M.setAutoRaid(on)
    M._raidOn = on and true or false
    if not M._raidOn then
        M._raidClearInit = false
        local combat = M._core and M._core.modules.combat
        if combat then combat.setAura(false) end
        setClearing(false); return
    end
    if not M._core then return end
    M._core.spawn(function()
        local tp = M._core.modules.teleport
        while M._raidOn do
            if M._inRaid then
                setClearing(false)
                local combat = M._core.modules.combat
                if not M._raidClearInit then
                    M._raidClearInit = true
                    if combat and combat.setupHitId then combat.setupHitId() end
                    if combat then combat.setAura(true) end
                end
                local target = combat and combat.nearestAny(1e9)
                if target and combat then
                    local part = target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart
                    local h = hrp()
                    if part and h and (part.Position - h.Position).Magnitude > 60 and tp then
                        tp.go(part.Position + Vector3.new(0, 12, 0))
                    end
                    combat.attackOnce(target)
                    M._status("Raid: Đang tiêu diệt kẻ địch")
                else
                    M._status("Raid: Chờ đợt tiếp theo")
                end
                task.wait(0.35)
            else
                setClearing(false)
                if not chipTool() then M.buyChip(); task.wait(0.8) end
                local eq = equipChip()
                if not eq then
                    M._status("Raid: Không có Microchip — Mua hoặc cầm trước")
                    if M._core then M._core.warn("auto raid: chip not equipped (found=" .. tostring(chipTool() ~= nil) .. ")") end
                    task.wait(1.5)
                else
                    local loc = M.currentRaidLoc()
                    if tp then tp.go(loc.tube + Vector3.new(0, 3, 0)) end
                    task.wait(1.6)
                    equipChip()
                    local n = triggerAround(loc.button, 60)
                    M._status(("Raid: Đang nhấn nút... Chip=%s Đã nhấn=%d"):format(tostring(chipEquipped()), n))
                    if M._core then M._core.info("auto raid", "tube button", "chip=" .. tostring(chipEquipped()), "n=" .. n) end
                    task.wait(2.5)
                end
            end
        end
    end)
    if M._core then M._core.info("auto raid", "ON " .. M.config.element) end
end

function M.teleportEvent()
    local st = spiritTree()
    if not st then if M._ui then M._ui.notify("Không tìm thấy hệ thống sự kiện") end return end
    local ok = pcall(function() return st:InvokeServer("TeleportToEvent") end)
    if M._ui then M._ui.notify(ok and "Đang dịch chuyển tới sự kiện..." or "Không có sự kiện đang diễn ra") end
end
function M.eliteHunter()
    local c = commF(); if not c then return end
    local ok, v = pcall(function() return c:InvokeServer("EliteHunter") end)
    if M._core then M._core.info("EliteHunter", "ok=" .. tostring(ok), tostring(v)) end
    if M._ui then M._ui.notify(ok and "Nhận nhiệm vụ Elite Hunter rồi" or "Elite Hunter Lỗi") end
end
function M.eliteProgress()
    local c = commF(); if not c then return end
    local ok, v = pcall(function() return c:InvokeServer("EliteHunter", "Progress") end)
    if M._ui then M._ui.notify(ok and ("Tiến độ Elite: " .. tostring(v)) or "Elite Hunter Lỗi") end
end
function M.leviathanGate()
    local c = commF(); if not c then return end
    local ok, v = pcall(function() return c:InvokeServer("OpenLeviathanGate") end)
    if M._core then M._core.info("OpenLeviathanGate", "ok=" .. tostring(ok), tostring(v)) end
    if M._ui then M._ui.notify(ok and v and "Mở cửa Leviathan rồi" or "Leviathan Chưa sẵn sàng") end
end
function M.serverHop()
    if M._ui then M._ui.notify("Đang đổi server...") end
    pcall(function() TPS:Teleport(game.PlaceId, LP) end)
end
function M.pullLevers()
    local h = hrp(); if not h then return end
    local n = firePromptsNear(h.Position, 60)
    if M._ui then M._ui.notify(n .. " Gợi ý bị nhấn gần đó") end
end

function M.stop()
    M._raidOn, M._raidClearInit = false, false
    local combat = M._core and M._core.modules.combat
    if combat then combat.setAura(false) end
    setClearing(false)
end

function M.init(Core, UI)
    M._core, M._ui = Core, UI

    local ev = raidsEvent()
    if ev then
        Core.track(ev.OnClientEvent:Connect(function(kind)
            if kind == "StartTimer" then M._inRaid = true; M._raidClearInit = false; Core.info("raid started")
            elseif kind == "Finished" then
                M._inRaid, M._raidClearInit = false, false
                local combat = M._core and M._core.modules.combat
                if combat then combat.setAura(false) end
                setClearing(false); Core.info("raid finished")
            end
        end))
    end

    local page = UI.page("Raids/Events")
    if not page then return M end

    UI.section(page, "Tự động Raid")
    UI.dropdown(page, "Nguyên tố Raid", "Nguyên tố của Microchip Dành cho thức tỉnh trái", M.elements, function(s) M.config.element = s end)
    UI.toggle(page, "Tự động Raid", "Mua chip Bắt đầu Raid và tiêu diệt kẻ địch mỗi đợt", false, function(s) M.setAutoRaid(s) end)
    UI.button(page, "Kiểm tra trạng thái Raid", "Kiểm tra NPC Đồ Raid", function() local v = M.raidCheck(); if M._ui then M._ui.notify("Trạng thái Raid: " .. tostring(v)) end end)
    local statFrame = UI.section(page, "Raid: Chưa bắt đầu")
    M._statusLbl = statFrame and statFrame:FindFirstChildWhichIsA("TextLabel")
    function M._status(t) if M._statusLbl then M._statusLbl.Text = t end end

    UI.section(page, "Sự kiện biển")
    UI.button(page, "Dịch chuyển tới sự kiện", "Tới sự kiện biển đang diễn ra", function() M.teleportEvent() end)
    UI.button(page, "Gạt cần / Gợi ý gần đó", "Nhấn ProximityPrompt Trong tầm 60 studs", function() M.pullLevers() end)
    UI.button(page, "Đổi server", "Vào lại game để tìm server khác", function() M.serverHop() end)

    UI.section(page, "Elite Hunter")
    UI.button(page, "Nhận nhiệm vụ Elite Hunter", "Gọi nhiệm vụ hoặc phần thưởng Elite Hunter", function() M.eliteHunter() end)
    UI.button(page, "Tiến độ Elite", "Hiển thị tiến độ của Elite Hunter", function() M.eliteProgress() end)

    UI.section(page, "Leviathan")
    UI.button(page, "Mở cửa Leviathan", "Mở cửa Leviathan Nếu sự kiện đang diễn ra", function() M.leviathanGate() end)

    Core.register("events", M)
    return M
end

return M
end)()

genv.__BF_EXTRAS = (function()
-- Extras: Sea 3 misc (Race V4, Cake Prince, Rip Indra).
local RS = game:GetService("ReplicatedStorage")

local M = {}
local function commF() local r = RS:FindFirstChild("Remotes"); return r and r:FindFirstChild("CommF_") end
local function call(action, ...)
    local c = commF(); if not c then return end
    local args = table.pack(...)
    local ok, res = pcall(function() return c:InvokeServer(action, table.unpack(args, 1, args.n)) end)
    if M._core then M._core.info("Extras", action, "ok=" .. tostring(ok), tostring(res)) end
    return ok, res
end

local function farmBoss(name)
    local farm = M._core and M._core.modules.farm
    if not farm then return false end
    for _, list in ipairs({ farm.bosses3 or {}, farm.bosses2 or {}, farm.bosses or {} }) do
        for _, b in ipairs(list) do
            if b.name == name then farm.selectedBoss = b; farm.setBossFarm(true); return true end
        end
    end
    return false
end

function M.init(Core, UI)
    M._core, M._ui = Core, UI
    local page = UI.page("Extras")
    if not page then return M end

    UI.section(page, "Chủng tộc V4")
    UI.button(page, "Kiểm tra tiến độ V4", "Hiển thị tiến độ chủng tộc V4", function()
        local ok, v = call("RaceV4Progress", "Check")
        UI.notify(ok and ("Tiến độ V4: " .. tostring(v)) or "Lỗi hệ thống chủng tộc")
    end)
    UI.button(page, "Dịch chuyển tới thử thách V4", "Dịch chuyển tới thử thách chủng tộc V4", function() call("RaceV4Progress", "Teleport") end)
    UI.button(page, "Nâng cấp / Thức tỉnh chủng tộc", "Mua nâng cấp chủng tộc tiếp theo (V2/V3)", function()
        call("UpgradeRace", "Buy", 2); UI.notify("Đã gửi yêu cầu nâng cấp chủng tộc")
    end)
    UI.button(page, "Quay chủng tộc mới", "Quay chủng tộc mới (Phải có vật phẩm ngẫu nhiên)", function()
        call("RerollRace"); UI.notify("Đã gửi yêu cầu quay chủng tộc")
    end)

    UI.section(page, "Boss đặc biệt")
    UI.button(page, "Gọi Cake Prince", "Gọi Boss Cake Prince", function()
        local ok = call("CakePrinceSpawner", true)
        UI.notify(ok and "Gọi Cake Prince rồi" or "Gọi Cake Prince Không thành công")
    end)
    UI.toggle(page, "Cake Prince Tự động", "Gọi Cake Prince rồi farm tiếp", false, function(s)
        if s then call("CakePrinceSpawner", true); task.wait(0.5); if not farmBoss("Cake Prince") then UI.notify("Không tìm thấy Cake Prince Trong danh sách Boss") end
        else local farm = Core.modules.farm; if farm then farm.setBossFarm(false) end end
    end)
    UI.button(page, "Nói chuyện với Indra", "Gọi rip_indra (Boss Raid)", function()
        call("IndraTalk"); UI.notify("Gọi Indra rồi")
    end)
    UI.toggle(page, "Rip Indra Tự động", "Nói chuyện với Indra rồi farm rip_indra", false, function(s)
        if s then call("IndraTalk"); task.wait(0.5); if not farmBoss("rip_indra") then UI.notify("Không tìm thấy rip_indra Trong danh sách Boss") end
        else local farm = Core.modules.farm; if farm then farm.setBossFarm(false) end end
    end)

    Core.register("extras", M)
    return M
end

return M
end)()

genv.__BF_INFO = (function()
-- Info: status tab (executor, sea, player, logs).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer

local M = {}
M.VERSION = "1.0.0"
M._start = os.clock()
M.sea = "Biển1"

local function dataVal(name)
    local ok, v = pcall(function() return LP.Data[name].Value end)
    return ok and v or nil
end

local function equipped(tip)
    for _, pool in ipairs({ LP.Character, LP:FindFirstChild("Backpack") }) do
        if pool then
            for _, t in ipairs(pool:GetChildren()) do
                if t:IsA("Tool") and t.ToolTip == tip then return t.Name end
            end
        end
    end
    return "-"
end

local function comma(n)
    if type(n) ~= "number" then return tostring(n) end
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

local function uptime()
    local s = math.floor(os.clock() - M._start)
    return ("%02d:%02d:%02d"):format(math.floor(s / 3600), math.floor(s % 3600 / 60), s % 60)
end

local function executorName()
    local ok, name, ver = pcall(function() return identifyexecutor() end)
    if ok and name then return (ver and ver ~= "") and (tostring(name) .. " " .. tostring(ver)) or tostring(name) end
    local ok2, n2 = pcall(function() return getexecutorname() end)
    if ok2 and n2 then return tostring(n2) end
    return "Unknown"
end

function M.init(Core, UI)
    M._core, M._ui = Core, UI
    local page = UI.page("Info")
    local v = {}

    UI.section(page, "Script")
    v.sea = UI.stat(page, "Biển")
    v.version = UI.stat(page, "Phiên bản")
    v.executor = UI.stat(page, "Runner")
    v.uptime = UI.stat(page, "Thời gian sử dụng")

    UI.section(page, "Người chơi")
    v.level = UI.stat(page, "Cấp")
    v.beli = UI.stat(page, "Beli")
    v.frag = UI.stat(page, "Fragments")
    v.race = UI.stat(page, "Chủng tộc")

    UI.section(page, "Trang bị")
    v.fruit = UI.stat(page, "Trái")
    v.sword = UI.stat(page, "Kiếm")
    v.gun = UI.stat(page, "Súng")
    v.melee = UI.stat(page, "Cận chiến")

    v.version.Text = M.VERSION
    v.executor.Text = executorName()

    Core.spawn(function()
        while true do
            local ok, sea = pcall(function() return require(RS.Util.Realm).getCurrentSeaAsync() end)
            if ok and sea then M.sea = sea; UI.setSea(sea) end
            v.sea.Text = M.sea
            v.uptime.Text = uptime()
            v.level.Text = tostring(dataVal("Cấp") or "?")
            v.beli.Text = comma(dataVal("Beli") or 0)
            v.frag.Text = comma(dataVal("Fragments") or 0)
            v.race.Text = tostring(dataVal("Chủng tộc") or "?")
            v.fruit.Text = tostring(dataVal("DevilTrái") or "None")
            v.sword.Text = equipped("Kiếm")
            v.gun.Text = equipped("Súng")
            v.melee.Text = equipped("Cận chiến")
            task.wait(2)
        end
    end)

    Core.register("info", M)
    return M
end

return M
end)()

-- language: Luau, file: src/main.lua, target: KzuHUB
-- *Entry point — TABS và Config/Logs đã dịch sang tiếng Việt*

local genv = (getgenv and getgenv()) or _G
if genv.BF then
    genv.BF.unload()
end

local Core = genv.__BF_CORE or require(script.Parent.core)
genv.BF = Core
Core.configure({ verbose = true })
Core.info("core loaded")

local UI = genv.__BF_UI or require(script.Parent.ui)
Core.register("ui", UI)
UI.build(Core)

local TABS = {
    { "Info",         "Thông tin người chơi và script" },
    { "Farm",         "Farm cấp độ và làm nhiệm vụ", "Sea1" },
    { "Farm 2",       "Farm cấp độ và làm nhiệm vụ", "Sea2" },
    { "Farm 3",       "Farm cấp độ và làm nhiệm vụ", "Sea3" },
    { "PVP",          "Đấu, aura, ngắm và người chơi", "" },
    { "Teleport",     "Di chuyển, đảo và điểm lưu" },
    { "Sea",          "Di chuyển qua biển", "Sea1,Sea2" },
    { "Fruit",        "Tìm, nhặt và mua trái" },
    { "Shop",         "Mua đồ ở Sea 1", "Sea1" },
    { "Shop 2",       "Mua đồ ở Sea 2", "Sea2" },
    { "Shop 3",       "Mua đồ ở Sea 3", "Sea3" },
    { "Raids/Events", "Raid, sự kiện biển và Leviathan", "Sea2,Sea3" },
    { "Extras",       "Race V4, thức tỉnh và boss đặc biệt", "Sea3" },
    { "Player",       "ESP người chơi và di chuyển" },
    { "Config",       "Lưu và tải cài đặt" },
    { "Logs",         "Lịch sử hoạt động" },
}
for _, t in ipairs(TABS) do
    UI.addTab(t[1], t[2], t[3])
end

local Teleport = genv.__BF_TELEPORT or require(script.Parent.teleport)
Teleport.init(Core, UI)

local Combat = genv.__BF_COMBAT or require(script.Parent.combat)
Combat.init(Core, UI)

local Farm = genv.__BF_FARM or require(script.Parent.farm)
Farm.init(Core, UI)

local Player = genv.__BF_PLAYER or require(script.Parent.player)
Player.init(Core, UI)

local Fruits = genv.__BF_FRUITS or require(script.Parent.fruits)
Fruits.init(Core, UI)

local Shop = genv.__BF_SHOP or require(script.Parent.shop)
Shop.init(Core, UI)

local Events = genv.__BF_EVENTS or require(script.Parent.events)
Events.init(Core, UI)

local Extras = genv.__BF_EXTRAS or require(script.Parent.extras)
Extras.init(Core, UI)

local Info = genv.__BF_INFO or require(script.Parent.info)
Info.init(Core, UI)

do
    local page = UI.page("Config")
    local nameBox = UI.textbox(page, "Tên cài đặt...")
    UI.button(page, "Lưu cài đặt", "Lưu giá trị hiện tại với tên này", function()
        local n = (nameBox.Text ~= "" and nameBox.Text) or "default"
        UI.notify(Core.saveNamedConfig(n) and ("Đã lưu: " .. n)
            or "Lưu thất bại (executor không hỗ trợ)")
    end)
    UI.section(page, "Tải (nhập tên ở trên hoặc chọn bên dưới)")
    local saved = Core.listConfigs()
    if #saved == 0 then saved = { "(Nhập tên ở trên)" } end
    local dd = UI.dropdown(page, "Danh sách đã lưu",
        "Cài đặt tìm thấy khi bắt đầu script", saved, function(_) end)
    UI.button(page, "Tải cài đặt", "Dùng tên trong ô hoặc chọn từ danh sách", function()
        local n = (nameBox.Text ~= "" and nameBox.Text) or dd.Get()
        UI.notify(Core.loadNamedConfig(n) and ("Đã tải: " .. n)
            or "Không tìm thấy cài đặt: " .. tostring(n))
    end)
    UI.section(page, "Tự động tải cài đặt gần nhất khi khởi động")
end

do
    local page = UI.page("Logs")
    local out
    UI.button(page, "Làm mới", "Tải lại lịch sử hoạt động", function()
        out.Text = Core.dumpLogs()
    end)
    UI.button(page, "Xóa lịch sử", "Xóa toàn bộ lịch sử hoạt động", function()
        Core.logs = {}
        out.Text = ""
    end)
    out = UI.output(page)
    out.Text = Core.dumpLogs()
end

if Core.loadLastConfig() then
    Core.info("last config restored")
end
Core.info("all modules loaded")
return Core
