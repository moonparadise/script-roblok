-- ride_obf.lua — Langkah 9: deteksi checkpoint + teleport otomatis 1 lap
-- Uji di game sendiri, akun alt. Dijalankan di Delta (eksternal executor).

local Players = game:GetService("Players")
local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")

-- bersihkan GUI lama
for _, n in ipairs({"TestClipGUI","InventarisGUI","DeltaAttachTest","KontrolDiagGUI","RekamGUI","TeleportGUI","AutoLapGUI"}) do
    local g = pg:FindFirstChild(n); if g then g:Destroy() end
end

-- ========== KONFIGURASI ==========
local TARGET_RACE_NAME  = "Race1"   -- ganti ke "Race9" / "Race3" kalau perlu
local TELEPORT_INTERVAL = 0.6       -- detik antar checkpoint
local TELEPORT_CP_H     = 2.0       -- offset Y di atas checkpoint
local TELEPORT_START_H  = 1.0       -- offset Y di atas StartingArea
local JOIN_WAIT         = 6         -- tunggu setelah teleport ke StartingArea
-- =================================

local running = false

local function log(msg) print("[AUTOLAP]", msg) end

local function findVehicle()
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return nil, nil end
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("VehicleSeat") and d.Occupant == hum then
            return d:FindFirstAncestorOfClass("Model"), d
        end
    end
    return nil, nil
end

local function collectCheckpoints(race)
    local cpFolder = race:FindFirstChild("Checkpoints")
    if not cpFolder then return {} end
    local list = {}
    for _, p in ipairs(cpFolder:GetChildren()) do
        if p:IsA("BasePart") then
            local num = tonumber(p.Name:match("(%d+)$"))
            if num then table.insert(list, { part = p, num = num }) end
        end
    end
    table.sort(list, function(a, b) return a.num < b.num end)
    return list
end

local function zeroVelocities(vehicle, char)
    if vehicle then
        for _, p in ipairs(vehicle:GetDescendants()) do
            if p:IsA("BasePart") then
                pcall(function()
                    p.AssemblyLinearVelocity = Vector3.zero
                    p.AssemblyAngularVelocity = Vector3.zero
                end)
            end
        end
    end
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp then
        pcall(function()
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end)
    end
end

local function teleportTo(vehicle, seat, pos, yOffset)
    if not vehicle or not seat then return false end
    local cf = CFrame.new(pos + Vector3.new(0, yOffset or 2, 0))
    local char = lp.Character
    zeroVelocities(vehicle, char)
    pcall(function() seat.Throttle = 0; seat.Steer = 0 end)
    local ok = pcall(function() vehicle:PivotTo(cf) end)
    if not ok then pcall(function() seat.CFrame = cf end) end
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp then
        pcall(function() hrp.CFrame = cf * CFrame.new(0, 1.5, 0) end)
    end
    return true
end

local function getRace()
    return workspace:FindFirstChild(TARGET_RACE_NAME)
end

-- ============== UI ==============
local gui = Instance.new("ScreenGui")
gui.Name = "AutoLapGUI"
gui.ResetOnSpawn = false
gui.Parent = pg

local box = Instance.new("TextLabel")
box.Size = UDim2.new(0.92, 0, 0.30, 0)
box.Position = UDim2.new(0.04, 0, 0.05, 0)
box.BackgroundColor3 = Color3.fromRGB(0,0,0)
box.BackgroundTransparency = 0.15
box.TextColor3 = Color3.fromRGB(0,255,120)
box.TextSize = 13
box.TextXAlignment = Enum.TextXAlignment.Left
box.TextYAlignment = Enum.TextYAlignment.Top
box.TextWrapped = true
box.Text = "Auto Lap — checkpoint teleport. Klik DIAG untuk lihat race."
box.Parent = gui

local function setStatus(msg) box.Text = msg; log(msg) end

local function mkBtn(text, pos, color, fn)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0.22, 0, 0.09, 0)
    b.Position = pos
    b.BackgroundColor3 = color
    b.TextColor3 = Color3.new(1,1,1)
    b.TextSize = 14
    b.Text = text
    b.Parent = gui
    b.MouseButton1Click:Connect(fn)
    return b
end

mkBtn("DIAG", UDim2.new(0.04,0,0.37,0), Color3.fromRGB(40,40,100), function()
    local lines = {}
    for _, ch in ipairs(workspace:GetChildren()) do
        if ch:IsA("Model") and ch:FindFirstChild("Checkpoints") then
            local cps = collectCheckpoints(ch)
            table.insert(lines, string.format("%s | id=%s | name=%s | cps=%d | laps=%s | reward=%s | minP=%s | mode=%s | phase=%s",
                ch.Name,
                tostring(ch:GetAttribute("id")),
                tostring(ch:GetAttribute("FriendlyName")),
                #cps,
                tostring(ch:GetAttribute("numberOfLaps")),
                tostring(ch:GetAttribute("reward")),
                tostring(ch:GetAttribute("minPlayers")),
                tostring(ch:GetAttribute("GameMode")),
                tostring(ch:GetAttribute("RacePhase"))))
        end
    end
    box.Text = table.concat(lines, "\n")
    log("DIAG selesai")
end)

mkBtn("MULAI 1 LAP", UDim2.new(0.28,0,0.37,0), Color3.fromRGB(40,100,40), function()
    if running then return end
    local race = getRace()
    if not race then setStatus("Race tidak ditemukan: " .. TARGET_RACE_NAME); return end
    running = true
    task.spawn(function()
        local vehicle, seat = findVehicle()
        if not vehicle or not seat then setStatus("GAGAL: duduk di motor dulu."); running = false; return end

        local startArea = race:FindFirstChild("StartingArea")
        local cps = collectCheckpoints(race)
        if not startArea or #cps == 0 then setStatus("GAGAL: StartingArea/checkpoint tidak ada."); running = false; return end

        setStatus("Teleport ke StartingArea untuk join race...")
        teleportTo(vehicle, seat, startArea.Position, TELEPORT_START_H)
        task.wait(JOIN_WAIT)
        setStatus(string.format("Join: RacePhase=%s minPlayers=%s",
            tostring(race:GetAttribute("RacePhase")),
            tostring(race:GetAttribute("minPlayers"))))

        for i, cp in ipairs(cps) do
            if not running then break end
            teleportTo(vehicle, seat, cp.part.Position, TELEPORT_CP_H)
            setStatus(string.format("CP %d/%d (%.1f, %.1f, %.1f)", cp.num, #cps, cp.part.Position.X, cp.part.Position.Y, cp.part.Position.Z))
            task.wait(TELEPORT_INTERVAL)
        end

        if running then
            teleportTo(vehicle, seat, startArea.Position, TELEPORT_START_H)
            setStatus("Kembali ke start — tunggu reward...")
            task.wait(2.5)
            local ls = lp:FindFirstChild("leaderstats")
            local cash = ls and ls:FindFirstChild("Cash")
            setStatus(string.format("Selesai. Cash: %s", tostring(cash and cash.Value)))
        end
        running = false
    end)
end)

mkBtn("STOP", UDim2.new(0.52,0,0.37,0), Color3.fromRGB(100,40,40), function()
    running = false; setStatus("Dihentikan.")
end)

mkBtn("TUTUP", UDim2.new(0.76,0,0.37,0), Color3.fromRGB(40,40,40), function()
    running = false; gui:Destroy()
end)

setStatus("Auto Lap siap. Duduk di motor, lalu MULAI 1 LAP.")
