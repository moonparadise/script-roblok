-- ride_obf.lua — Langkah 9: capture checkpoint 1 lap manual + teleport loop
local Players = game:GetService("Players")
local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")

for _, n in ipairs({"TestClipGUI","InventarisGUI","DeltaAttachTest","KontrolDiagGUI","RekamGUI","TeleportGUI","AutoLapGUI"}) do
    local g = pg:FindFirstChild(n); if g then g:Destroy() end
end

local CONFIG = {
    POLL_HZ           = 20,
    TELEPORT_INTERVAL = 0.7,
    BOX_MARGIN        = -2,   -- deteksi sedikit di dalam kotak checkpoint
    LOOP_DELAY        = 1.2,
    MIN_CP_FOR_FINISH = 5,    -- CP start dianggap finish kalau sudah lewat >=5 checkpoint
}

local state = "WAITING"       -- WAITING | CAPTURING | READY | TELEPORTING
local captured = {}           -- { {name=..., cf=...}, ... }
local inside = {}             -- [part] = bool (hysteresis)
local lockedRace = nil        -- { model=..., cps={...}, startCpNum=... }
local loopEnabled = false
local stopRequested = false
local races = {}
local lapDone = false

local gui, statusBox, btnLoop

local function log(msg) print("[AUTOLAP]", msg) end

local function getVehicle()
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local seat = hum and hum.SeatPart
    if seat and seat:IsA("VehicleSeat") then
        local veh = seat:FindFirstAncestorOfClass("Model")
        if veh then return veh, seat, char, hum end
    end
    return nil, nil, char, hum
end

local function refreshRaces()
    races = {}
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("Model") and d:FindFirstChild("Checkpoints") then
            local cpFolder = d.Checkpoints
            local cps = {}
            for _, p in ipairs(cpFolder:GetChildren()) do
                if p:IsA("BasePart") then table.insert(cps, p) end
            end
            if #cps > 0 then
                local startArea = d:FindFirstChild("StartingArea")
                local anchor = startArea and startArea.Position or cps[1].Position
                local startNum = tonumber(d:GetAttribute("StartCheckpoint")) or 1
                table.insert(races, {
                    model = d, cps = cps, anchor = anchor, startCpNum = startNum
                })
            end
        end
    end
end

local function nearestRace(pos)
    local best, bestDist = nil, math.huge
    for _, r in ipairs(races) do
        local d = (r.anchor - pos).Magnitude
        if d < bestDist then bestDist = d; best = r end
    end
    return best, bestDist
end

local function insideCheckpoint(cp, pos)
    local rel = cp.CFrame:PointToObjectSpace(pos)
    local half = cp.Size * 0.5
    local m = CONFIG.BOX_MARGIN
    return math.abs(rel.X) <= math.max(half.X + m, 0.5)
       and math.abs(rel.Y) <= math.max(half.Y + m, 0.5)
       and math.abs(rel.Z) <= math.max(half.Z + m, 0.5)
end

local function captureTick(seat)
    if state ~= "WAITING" and state ~= "CAPTURING" then return end
    if lapDone then return end

    local race = lockedRace or nearestRace(seat.Position)
    if not race then return end

    for _, cp in ipairs(race.cps) do
        local isIn = insideCheckpoint(cp, seat.Position)
        if isIn then
            if not inside[cp] then
                inside[cp] = true
                if not lockedRace then
                    lockedRace = race
                    log("Race terkunci: " .. race.model.Name)
                end
                table.insert(captured, { name = cp.Name, cf = seat.CFrame })
                log(("CAPTURE %d: %s"):format(#captured, cp.Name))
                state = "CAPTURING"

                local num = tonumber(cp.Name:match("(%d+)$"))
                if num == race.startCpNum and #captured >= CONFIG.MIN_CP_FOR_FINISH then
                    lapDone = true
                    state = "READY"
                    log("FINISH lap terdeteksi (CP " .. cp.Name .. ")")
                end
            end
        else
            if inside[cp] then inside[cp] = false end
        end
    end
end

local function zeroVel(veh, char)
    if veh then
        for _, p in ipairs(veh:GetDescendants()) do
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

local function teleportVehicle(veh, seat, char, hum, targetCF)
    zeroVel(veh, char)
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local rel = nil
    if hrp then rel = seat.CFrame:ToObjectSpace(hrp.CFrame) end

    local ok = pcall(function() veh:PivotTo(targetCF) end)
    if not ok then pcall(function() seat.CFrame = targetCF end) end

    if hrp then
        pcall(function()
            if rel then hrp.CFrame = seat.CFrame * rel
            else hrp.CFrame = seat.CFrame * CFrame.new(0, 2, 0) end
        end)
    end
    zeroVel(veh, char)
    if hum and seat.Occupant ~= hum then
        pcall(function() seat:Sit(hum) end)
    end
end

-- Urutan yang dipakai untuk teleport:
-- kalau captured pertama == captured terakhir (CP1 start & finish), lewati elemen pertama.
local function getTeleportSequence()
    if #captured < 2 then return {} end
    local seq = captured
    if #captured >= 3 and captured[1].name == captured[#captured].name then
        seq = {}
        for i = 2, #captured do table.insert(seq, captured[i]) end
    end
    return seq
end

local function updateStatus(extra)
    if not statusBox then return end
    local veh, seat = getVehicle()
    local phase = lockedRace and tostring(lockedRace.model:GetAttribute("RacePhase")) or "-"
    local cash = "-"
    local ls = lp:FindFirstChild("leaderstats")
    if ls and ls:FindFirstChild("Cash") then cash = tostring(ls.Cash.Value) end
    local lastCp = #captured > 0 and captured[#captured].name or "-"
    local raceName = lockedRace and lockedRace.model.Name or "-"
    local lines = {
        ("STATE: %s | LOOP: %s"):format(state, tostring(loopEnabled)),
        ("RACE: %s | PHASE: %s | CASH: %s"):format(raceName, phase, cash),
        ("CAPTURED: %d | LAST CP: %s"):format(#captured, lastCp),
        ("SEQ TELEPORT: %d"):format(#getTeleportSequence()),
        ("MOTOR: %s"):format(seat and seat.Parent.Name or "belum duduk"),
    }
    if extra then table.insert(lines, extra) end
    statusBox.Text = table.concat(lines, "\n")
end

-- ===== UI =====
gui = Instance.new("ScreenGui")
gui.Name = "AutoLapGUI"
gui.ResetOnSpawn = false
gui.Parent = pg

statusBox = Instance.new("TextLabel")
statusBox.Size = UDim2.new(0.92, 0, 0.28, 0)
statusBox.Position = UDim2.new(0.04, 0, 0.05, 0)
statusBox.BackgroundColor3 = Color3.fromRGB(0,0,0)
statusBox.BackgroundTransparency = 0.15
statusBox.TextColor3 = Color3.fromRGB(0,255,120)
statusBox.TextSize = 14
statusBox.TextXAlignment = Enum.TextXAlignment.Left
statusBox.TextYAlignment = Enum.TextYAlignment.Top
statusBox.TextWrapped = true
statusBox.Text = "Menunggu motor & race..."
statusBox.Parent = gui

local function mkBtn(text, pos, color, fn)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0.28, 0, 0.09, 0)
    b.Position = pos
    b.BackgroundColor3 = color
    b.TextColor3 = Color3.new(1,1,1)
    b.TextSize = 14
    b.Text = text
    b.Parent = gui
    b.MouseButton1Click:Connect(fn)
    return b
end

local function runTeleportLoop()
    if state == "TELEPORTING" then return end
    local veh, seat, char, hum = getVehicle()
    if not veh or not seat then updateStatus("GAGAL: duduk di motor dulu"); return end
    local seq = getTeleportSequence()
    if #seq < 2 then updateStatus("Belum cukup checkpoint. Selesaikan 1 lap manual dulu."); return end

    state = "TELEPORTING"
    stopRequested = false
    task.spawn(function()
        local lapCount = 0
        while not stopRequested do
            lapCount = lapCount + 1
            for i, entry in ipairs(seq) do
                if stopRequested then break end
                veh, seat, char, hum = getVehicle()
                if not veh or not seat then break end
                teleportVehicle(veh, seat, char, hum, entry.cf)
                updateStatus(("TELEPORT lap %d CP %d/%d: %s"):format(lapCount, i, #seq, entry.name or "?"))
                task.wait(CONFIG.TELEPORT_INTERVAL)
            end

            veh, seat, char, hum = getVehicle()
            if seat then pcall(function() seat.Throttle = 0; seat.Steer = 0 end) end

            local phase = lockedRace and lockedRace.model:GetAttribute("RacePhase")
            local ph = tostring(phase or ""):lower()
            updateStatus(("1 lap teleport selesai. phase=%s"):format(tostring(phase)))

            if not loopEnabled then break end
            if stopRequested then break end
            if ph ~= "" and not ph:find("running") then break end
            if not lockedRace then break end
            task.wait(CONFIG.LOOP_DELAY)
        end
        veh, seat = getVehicle()
        if seat then pcall(function() seat.Throttle = 0; seat.Steer = 0 end) end
        state = "READY"
        updateStatus("Teleport berhenti.")
    end)
end

mkBtn("MULAI TELEPORT", UDim2.new(0.04,0,0.36,0), Color3.fromRGB(40,100,40), function()
    runTeleportLoop()
end)

mkBtn("STOP", UDim2.new(0.36,0,0.36,0), Color3.fromRGB(100,40,40), function()
    stopRequested = true
    updateStatus("Stop diminta...")
end)

btnLoop = mkBtn("LOOP: OFF", UDim2.new(0.68,0,0.36,0), Color3.fromRGB(60,60,110), function()
    loopEnabled = not loopEnabled
    btnLoop.Text = "LOOP: " .. (loopEnabled and "ON" or "OFF")
    updateStatus()
end)

mkBtn("RESET CAPTURE", UDim2.new(0.04,0,0.48,0), Color3.fromRGB(80,70,40), function()
    captured = {}
    inside = {}
    lockedRace = nil
    lapDone = false
    state = "WAITING"
    stopRequested = true
    updateStatus("Capture di-reset.")
end)

mkBtn("DIAG", UDim2.new(0.36,0,0.48,0), Color3.fromRGB(40,40,100), function()
    refreshRaces()
    local lines = {}
    local veh, seat = getVehicle()
    local nearest = seat and nearestRace(seat.Position) or nil
    for _, r in ipairs(races) do
        local mark = (nearest and nearest.model == r.model) and " <--" or ""
        table.insert(lines, ("%s | id=%s | cps=%d | laps=%s | reward=%s | phase=%s%s"):format(
            r.model.Name,
            tostring(r.model:GetAttribute("id")),
            #r.cps,
            tostring(r.model:GetAttribute("numberOfLaps")),
            tostring(r.model:GetAttribute("reward")),
            tostring(r.model:GetAttribute("RacePhase")),
            mark))
    end
    statusBox.Text = table.concat(lines, "\n")
end)

mkBtn("TUTUP", UDim2.new(0.68,0,0.48,0), Color3.fromRGB(40,40,40), function()
    stopRequested = true
    gui:Destroy()
end)

-- ===== Loop utama =====
task.spawn(function()
    refreshRaces()
    local lastRefresh = tick()
    while true do
        task.wait(1 / CONFIG.POLL_HZ)
        if tick() - lastRefresh > 3 then
            refreshRaces()
            lastRefresh = tick()
        end

        if state ~= "TELEPORTING" then
            local _, seat = getVehicle()
            if seat then captureTick(seat) end
        end

        -- update status ringan
        if state ~= "TELEPORTING" then updateStatus() end
    end
end)

log("AutoLap siap. Duduk di motor, lalu jalankan 1 lap manual.")
