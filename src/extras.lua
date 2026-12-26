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
