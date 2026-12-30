-- ride_obf.lua — Langkah 8: perekam 1 lap + pemutar sederhana
local Players = game:GetService("Players")
local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")

for _, n in ipairs({"TestClipGUI","InventarisGUI","DeltaAttachTest","KontrolDiagGUI","RekamGUI"}) do
    local g = pg:FindFirstChild(n); if g then g:Destroy() end
end

local HZ = 30
local DT = 1 / HZ
local MAX_SECONDS = 180

local function findSeat()
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return nil end
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("VehicleSeat") and d.Occupant == hum then return d end
    end
    return nil
end

local function attr(seat, name)
    local ok, v = pcall(function() return seat:GetAttribute(name) end)
    return ok and v or nil
end

local recording = false
local track = {}
local startedAt = 0
local replayRunning = false

local gui = Instance.new("ScreenGui")
gui.Name = "RekamGUI"
gui.ResetOnSpawn = false
gui.Parent = pg

local box = Instance.new("TextLabel")
box.Size = UDim2.new(0.92, 0, 0.24, 0)
box.Position = UDim2.new(0.04, 0, 0.06, 0)
box.BackgroundColor3 = Color3.fromRGB(0,0,0)
box.BackgroundTransparency = 0.15
box.TextColor3 = Color3.fromRGB(0,255,120)
box.TextSize = 14
box.TextXAlignment = Enum.TextXAlignment.Left
box.TextYAlignment = Enum.TextYAlignment.Top
box.TextWrapped = true
box.Text = "Duduk di motor, tekan MULAI REKAM, jalankan 1 lap penuh, tekan STOP."
box.Parent = gui

local function mkBtn(text, pos, color, fn)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0.30, 0, 0.10, 0)
    b.Position = pos
    b.BackgroundColor3 = color
    b.TextColor3 = Color3.new(1,1,1)
    b.TextSize = 16
    b.Text = text
    b.Parent = gui
    b.MouseButton1Click:Connect(fn)
    return b
end

local btnStart = mkBtn("MULAI REKAM", UDim2.new(0.04,0,0.32,0), Color3.fromRGB(40,90,40), function() end)
local btnStop  = mkBtn("STOP & SIMPAN", UDim2.new(0.35,0,0.32,0), Color3.fromRGB(90,40,40), function() end)
local btnReplay= mkBtn("PUTAR ULANG", UDim2.new(0.66,0,0.32,0), Color3.fromRGB(90,70,30), function() end)
mkBtn("TUTUP", UDim2.new(0.04,0,0.44,0), Color3.fromRGB(40,40,90), function() gui:Destroy() end)

local function sample(seat)
    local cf = seat.CFrame
    local lv = seat.AssemblyLinearVelocity
    return string.format("%.4f,%.3f,%.3f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.3f,%.1f,%.1f,%.1f,%.1f",
        os.clock() - startedAt,
        seat.Throttle, seat.Steer,
        cf.Position.X, cf.Position.Y, cf.Position.Z,
        cf.LookVector.X, cf.LookVector.Y, cf.LookVector.Z,
        lv.Magnitude,
        attr(seat,"BA_T") and 1 or 0,
        attr(seat,"BA_G") or 0,
        attr(seat,"BA_N") and 1 or 0,
        attr(seat,"BA_C") and 1 or 0)
end

local function saveAndReport()
    local header = "t,thr,str,px,py,pz,lx,ly,lz,vel,bat,bag,ban,bac"
    local txt = header .. "\n" .. table.concat(track, "\n")
    pcall(function() writefile("lap_rekam.txt", txt) end)
    local dur = 0
    if #track > 0 then
        dur = tonumber(track[#track]:match("^([^,]+)")) or 0
    end
    box.Text = string.format("REKAMAN SELESAI\n%d sampel, durasi %.1f s\nTersimpan: lap_rekam.txt", #track, dur)
    print("[REKAM] selesai:", #track, "sampel")
end

btnStart.MouseButton1Click:Connect(function()
    if recording then return end
    if not findSeat() then box.Text = "GAGAL: duduk di motor dulu."; return end
    track = {}
    startedAt = os.clock()
    recording = true
    box.Text = "MEREKAM... jalankan 1 lap penuh. Tekan STOP saat selesai."
    task.spawn(function()
        while recording do
            local s = findSeat()
            if s then table.insert(track, sample(s)) end
            if os.clock() - startedAt > MAX_SECONDS then
                recording = false
                saveAndReport()
                break
            end
            box.Text = string.format("MEREKAM... %.1f s | %d sampel", os.clock() - startedAt, #track)
            task.wait(DT)
        end
    end)
end)

btnStop.MouseButton1Click:Connect(function()
    if not recording then return end
    recording = false
    saveAndReport()
end)

btnReplay.MouseButton1Click:Connect(function()
    if replayRunning then return end
    local ok, content = pcall(function() return readfile("lap_rekam.txt") end)
    if not ok or not content then box.Text = "Belum ada rekaman."; return end
    local rows = {}
    for line in string.gmatch(content, "[^\r\n]+") do
        local t,thr,str = string.match(line, "^(%d+%.%d+),([%d%.%-]+),([%d%.%-]+)")
        if t then table.insert(rows, { t=tonumber(t), thr=tonumber(thr), str=tonumber(str) }) end
    end
    if #rows < 5 then box.Text = "Rekaman tidak valid."; return end
    replayRunning = true
    box.Text = "MEMUTAR ULANG..."
    task.spawn(function()
        local t0 = os.clock()
        local idx = 1
        while replayRunning and idx <= #rows do
            local r = rows[idx]
            local targetT = t0 + r.t
            while os.clock() < targetT do task.wait() end
            local seat = findSeat()
            if seat then
                seat.Throttle = r.thr
                seat.Steer = r.str
            end
            idx = idx + 1
        end
        local seat = findSeat()
        if seat then seat.Throttle = 0; seat.Steer = 0 end
        replayRunning = false
        box.Text = "PUTAR ULANG SELESAI."
    end)
end)

print("[REKAM] GUI siap. Motor:", findSeat() and findSeat():GetFullName() or "belum duduk")
