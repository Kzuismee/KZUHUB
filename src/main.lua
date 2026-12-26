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
