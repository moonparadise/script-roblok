-- ride_obf.lua — Langkah 7: diagnosis variabel kontrol motor
local Players = game:GetService("Players")
local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")

for _, n in ipairs({"TestClipGUI","InventarisGUI","DeltaAttachTest","KontrolDiagGUI"}) do
    local g = pg:FindFirstChild(n); if g then g:Destroy() end
end

local function findVehicle()
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then
        for _, d in ipairs(workspace:GetDescendants()) do
            if d:IsA("VehicleSeat") and d.Occupant == hum then
                return d:FindFirstAncestorOfClass("Model"), d
            end
        end
    end
    local vehicles = workspace:FindFirstChild("Vehicles")
    local folder = vehicles and vehicles:FindFirstChild(lp.Name)
    if folder then
        for _, ch in ipairs(folder:GetChildren()) do
            if ch:IsA("Model") then
                local seat = ch:FindFirstChildWhichIsA("VehicleSeat", true)
                if seat then return ch, seat end
            end
        end
    end
    return nil, nil
end

local veh, seat = findVehicle()
local iface = pg:FindFirstChild("Interface")
local values = iface and iface:FindFirstChild("Values")
local moneyHolder = workspace:FindFirstChild(lp.Name)
local moneySys = moneyHolder and moneyHolder:FindFirstChild("MoneySystem")
local leaderstats = lp:FindFirstChild("leaderstats")

local function num(inst, name)
    local v = inst and inst:FindFirstChild(name)
    return v and v.Value or nil
end

local monitors = {
    {name = "seat.Throttle",   get = function() return seat and seat.Throttle end},
    {name = "seat.Steer",      get = function() return seat and seat.Steer end},
    {name = "seat.BA_T",       get = function() return seat and seat:GetAttribute("BA_T") end},
    {name = "seat.BA_BT",      get = function() return seat and seat:GetAttribute("BA_BT") end},
    {name = "seat.BA_BS",      get = function() return seat and seat:GetAttribute("BA_BS") end},
    {name = "seat.BA_G",       get = function() return seat and seat:GetAttribute("BA_G") end},
    {name = "seat.BA_S",       get = function() return seat and seat:GetAttribute("BA_S") end},
    {name = "seat.BA_K",       get = function() return seat and seat:GetAttribute("BA_K") end},
    {name = "seat.BA_M",       get = function() return seat and seat:GetAttribute("BA_M") end},
    {name = "seat.BA_N",       get = function() return seat and seat:GetAttribute("BA_N") end},
    {name = "seat.RS",         get = function() return seat and seat:GetAttribute("RS") end},
    {name = "val.Throttle",    get = function() return num(values, "Throttle") end},
    {name = "val.SteerT",      get = function() return num(values, "SteerT") end},
    {name = "val.SteerC",      get = function() return num(values, "SteerC") end},
    {name = "val.Brake",       get = function() return num(values, "Brake") end},
    {name = "val.PBrake",      get = function() return values and values:FindFirstChild("PBrake") and values.PBrake.Value end},
    {name = "val.Gear",        get = function() return num(values, "Gear") end},
    {name = "val.RPM",         get = function() return num(values, "RPM") end},
    {name = "val.Clutch",      get = function() return num(values, "Clutch") end},
    {name = "val.Boost",       get = function() return num(values, "Boost") end},
    {name = "val.Torque",      get = function() return num(values, "Torque") end},
    {name = "val.VelocityMag", get = function() local v = values and values:FindFirstChild("Velocity"); return v and v.Value.Magnitude or nil end},
    {name = "seat.PosY",       get = function() return seat and seat.Position.Y end},
    {name = "seat.VelMag",     get = function() return seat and seat.AssemblyLinearVelocity.Magnitude end},
    {name = "money.Distance",  get = function() return moneySys and moneySys:GetAttribute("Distance") end},
    {name = "ls.Cash",         get = function() return num(leaderstats, "Cash") end},
    {name = "ls.Miles",        get = function() return num(leaderstats, "Miles") end},
}

local summary, rawRows = {}, {}
local recording = false

local gui = Instance.new("ScreenGui")
gui.Name = "KontrolDiagGUI"
gui.ResetOnSpawn = false
gui.Parent = pg

local box = Instance.new("TextLabel")
box.Size = UDim2.new(0.92, 0, 0.66, 0)
box.Position = UDim2.new(0.04, 0, 0.08, 0)
box.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
box.BackgroundTransparency = 0.1
box.TextColor3 = Color3.fromRGB(0, 255, 120)
box.TextSize = 12
box.TextXAlignment = Enum.TextXAlignment.Left
box.TextYAlignment = Enum.TextYAlignment.Top
box.TextWrapped = true
box.Text = ""
box.Parent = gui

local statusLbl = Instance.new("TextLabel")
statusLbl.Size = UDim2.new(0.9, 0, 0.08, 0)
statusLbl.Position = UDim2.new(0.05, 0, 0.75, 0)
statusLbl.BackgroundTransparency = 1
statusLbl.TextColor3 = Color3.fromRGB(255, 255, 0)
statusLbl.TextSize = 18
statusLbl.Text = ""
statusLbl.Parent = gui

local startBtn = Instance.new("TextButton")
startBtn.Size = UDim2.new(0.4, 0, 0.1, 0)
startBtn.Position = UDim2.new(0.05, 0, 0.86, 0)
startBtn.BackgroundColor3 = Color3.fromRGB(40, 90, 40)
startBtn.TextColor3 = Color3.new(1, 1, 1)
startBtn.TextSize = 18
startBtn.Text = "MULAI REKAM 20 DETIK"
startBtn.Parent = gui

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0.4, 0, 0.1, 0)
closeBtn.Position = UDim2.new(0.55, 0, 0.86, 0)
closeBtn.BackgroundColor3 = Color3.fromRGB(90, 40, 40)
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.TextSize = 18
closeBtn.Text = "TUTUP"
closeBtn.Parent = gui
closeBtn.MouseButton1Click:Connect(function() gui:Destroy() end)

local function resetStats()
    summary, rawRows = {}, {}
    for _, m in ipairs(monitors) do
        summary[m.name] = {min = nil, max = nil, prev = nil, changes = 0, last = nil}
    end
end

local function fmt(v)
    if type(v) == "number" then return string.format("%.3f", v) end
    return tostring(v)
end

local function sampleTick(t)
    local row = {t}
    for _, m in ipairs(monitors) do
        local ok, v = pcall(m.get)
        if not ok then v = nil end
        table.insert(row, v)
        local s = summary[m.name]
        if type(v) == "number" then
            if s.min == nil or v < s.min then s.min = v end
            if s.max == nil or v > s.max then s.max = v end
            if s.prev ~= nil and v ~= s.prev then s.changes = s.changes + 1 end
            s.prev = v; s.last = v
        elseif v ~= nil then
            if s.prev ~= nil and tostring(v) ~= tostring(s.prev) then s.changes = s.changes + 1 end
            s.prev = v; s.last = v
        end
    end
    table.insert(rawRows, row)
end

startBtn.MouseButton1Click:Connect(function()
    if recording then return end
    veh, seat = findVehicle()
    if not seat then
        statusLbl.Text = "GAGAL: duduk di motor dulu, lalu tekan lagi"
        return
    end
    resetStats()
    recording = true
    local DURATION = 20
    local t0 = tick()
    statusLbl.Text = "MEREKAM... kemudikan motor sekarang!"
    task.spawn(function()
        while recording and tick() - t0 < DURATION do
            sampleTick(tick() - t0)
            box.Text = "Merekam... " .. string.format("%.1f", tick() - t0) .. " / 20 dtk | sampel: " .. #rawRows
            task.wait(0.05)
        end
        recording = false
        statusLbl.Text = "SELESAI. Lihat ringkasan di kotak."

        local lines = {}
        table.insert(lines, "=== RINGKASAN (20 dtk @20Hz) ===")
        table.insert(lines, string.format("%-20s %10s %10s %10s %8s", "VAR", "MIN", "MAX", "CHANGES", "LAST"))
        for _, m in ipairs(monitors) do
            local s = summary[m.name]
            table.insert(lines, string.format("%-20s %10s %10s %10d %10s",
                m.name,
                s.min and fmt(s.min) or "-",
                s.max and fmt(s.max) or "-",
                s.changes,
                s.last and fmt(s.last) or "-"))
        end
        table.insert(lines, "")
        table.insert(lines, "=== SAMPEL MENTAH ===")
        local header = {"t"}
        for _, m in ipairs(monitors) do table.insert(header, m.name) end
        table.insert(lines, table.concat(header, ","))
        for i = 1, #rawRows do
            local row = rawRows[i]
            local cells = {}
            for j = 1, #row do table.insert(cells, fmt(row[j])) end
            table.insert(lines, table.concat(cells, ","))
        end

        local txt = table.concat(lines, "\n")
        pcall(function() writefile("kontrol_diag.txt", txt) end)

        local screenLines = {}
        for i = 1, math.min(#lines, 30) do table.insert(screenLines, lines[i]) end
        box.Text = table.concat(screenLines, "\n")
        print("[DIAG] selesai, baris:", #lines)
    end)
end)

statusLbl.Text = seat and "Motor terdeteksi. Tekan MULAI REKAM lalu kemudikan." or "Duduk di motor dulu!"
