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
