-- ride_obf.lua — Langkah 18: replay mulus (anchor + PivotTo), tanpa deteksi checkpoint
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")

for _, n in ipairs({"TestClipGUI","InventarisGUI","DeltaAttachTest","KontrolDiagGUI",
    "RekamGUI","TeleportGUI","AutoLapGUI","ReplayGUI"}) do
    local g = pg:FindFirstChild(n); if g then g:Destroy() end
end

local CONFIG = { SAMPLE_HZ = 30, MAX_SECONDS = 300, LOOP_DELAY = 0.5, SAVE_NAME = "replay_lap.json" }
local S = { recording = false, replaying = false, waitingRec = false, samples = {}, recStart = 0, loop = false, stop = false }

local log = function(m) print("[REPLAY]", m) end
local updateStatus, startRecording, runReplayLoop

local function getSeatAndVeh()
    local char = lp.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local seat = hum and hum.SeatPart
    if seat and seat:IsA("VehicleSeat") then
        local veh = seat:FindFirstAncestorOfClass("Model")
        if veh then return veh, seat, char, hum end
    end
    local vehicles = workspace:FindFirstChild("Vehicles")
    local folder = vehicles and vehicles:FindFirstChild(lp.Name)
    if folder then
        for _, ch in ipairs(folder:GetChildren()) do
            if ch:IsA("Model") then
                local s = ch:FindFirstChildWhichIsA("VehicleSeat", true)
                if s then return ch, s, char, hum end
            end
        end
    end
    return nil, nil, char, hum
end

local function getNearestRace(pos)
    local best, bd = nil, math.huge
    for _, d in ipairs(workspace:GetChildren()) do
        if d:IsA("Model") and d:FindFirstChild("Checkpoints") then
            local sa = d:FindFirstChild("StartingArea")
            local anchor = sa and sa.Position or d:GetPivot().Position
            local dist = (anchor - pos).Magnitude
            if dist < bd then bd = dist; best = d end
        end
    end
    return best
end

local function waitRaceRunning(maxWait)
    local deadline = os.clock() + (maxWait or 30)
    while os.clock() < deadline do
        local veh = getSeatAndVeh()
        if veh then
            local race = getNearestRace(veh:GetPivot().Position)
            if race and race:GetAttribute("RacePhase") == "Running" then return true end
        end
        task.wait(0.1)
    end
    return false
end

local function sampleOnce(veh)
    local pivot = veh:GetPivot()
    local pos = pivot.Position
    local look = pivot.LookVector
    local up = pivot.UpVector
    return {
        t = os.clock() - S.recStart,
        px = pos.X, py = pos.Y, pz = pos.Z,
        lx = look.X, ly = look.Y, lz = look.Z,
        ux = up.X, uy = up.Y, uz = up.Z,
    }
end

local function saveSamples()
    if #S.samples == 0 then return end
    local data = { hz = CONFIG.SAMPLE_HZ, samples = S.samples }
    local ok, enc = pcall(function() return HttpService:JSONEncode(data) end)
    if ok then
        pcall(function() writefile(CONFIG.SAVE_NAME, enc) end)
        log("tersimpan " .. CONFIG.SAVE_NAME .. " (" .. #S.samples .. " sampel)")
    else
        log("gagal encode JSON: " .. tostring(enc))
    end
end

local function loadSamples()
    local ok, content = pcall(function() return readfile(CONFIG.SAVE_NAME) end)
    if not ok or not content then return false end
    local ok2, data = pcall(function() return HttpService:JSONDecode(content) end)
    if ok2 and data and data.samples then
        S.samples = data.samples
        log("dimuat " .. #S.samples .. " sampel")
        return true
    end
    return false
end

local function makeCF(pos, look, up)
    if look.Magnitude < 1e-4 then return CFrame.new(pos) end
    if up.Magnitude < 1e-4 then up = Vector3.yAxis end
    local ok, cf = pcall(function() return CFrame.lookAt(pos, pos + look, up) end)
    if ok then return cf end
    return CFrame.new(pos, pos + look)
end

local function replayOnce()
    local veh, seat, char, hum = getSeatAndVeh()
    if not veh or not seat then return false end
    if #S.samples < 10 then return false end

    S.replaying = true

    -- pastikan karakter duduk
    if hum then
        if seat.Occupant ~= hum then
            pcall(function() seat:Sit(hum) end)
            task.wait(0.05)
        end
        pcall(function() hum.Sit = true; hum.PlatformStand = false end)
    end

    -- kunci fisika motor: anchor semua BasePart (simpan status asli)
    local anchoredState = {}
    for _, d in ipairs(veh:GetDescendants()) do
        if d:IsA("BasePart") then
            anchoredState[d] = d.Anchored
            if not d.Anchored then pcall(function() d.Anchored = true end) end
        end
    end

    local samples = S.samples
    local n = #samples
    local t0 = os.clock()
    local idx = 1
    local done = false
    local conn

    local function segAt(t)
        while idx < n and samples[idx + 1].t <= t do idx = idx + 1 end
        local a = samples[idx]
        local b = samples[idx + 1] or a
        local span = b.t - a.t
        local alpha = span > 0 and (t - a.t) / span or 0
        if alpha < 0 then alpha = 0 elseif alpha > 1 then alpha = 1 end
        return a, b, alpha
    end

    local function applyAt(t)
        local a, b, alpha = segAt(t)
        local pos = Vector3.new(
            a.px + (b.px - a.px) * alpha,
            a.py + (b.py - a.py) * alpha,
            a.pz + (b.pz - a.pz) * alpha)
        local look = Vector3.new(
            a.lx + (b.lx - a.lx) * alpha,
            a.ly + (b.ly - a.ly) * alpha,
            a.lz + (b.lz - a.lz) * alpha)
        local up = Vector3.new(
            (a.ux or 0) + ((b.ux or 0) - (a.ux or 0)) * alpha,
            (a.uy or 1) + ((b.uy or 1) - (a.uy or 1)) * alpha,
            (a.uz or 0) + ((b.uz or 0) - (a.uz or 0)) * alpha)
        local cf = makeCF(pos, look, up)

        pcall(function() veh:PivotTo(cf) end)

        -- jaga karakter tetap duduk (tanpa menyentuh HRP.CFrame)
        local c = lp.Character
        local h = c and c:FindFirstChildOfClass("Humanoid")
        if h then
            if seat.Occupant ~= h then pcall(function() seat:Sit(h) end) end
            if not h.Sit then pcall(function() h.Sit = true) end end
        end
        pcall(function() seat.Throttle = 0; seat.Steer = 0 end)
    end

    conn = RunService.RenderStepped:Connect(function()
        if S.stop then done = true; return end
        local t = os.clock() - t0
        if t >= samples[n].t then
            pcall(function() applyAt(samples[n].t) end)
            done = true; return
        end
        pcall(function() applyAt(t) end)
    end)

    while not done do
        if S.stop then break end
        task.wait(0.05)
    end
    if conn then conn:Disconnect() end

    -- kembalikan status anchored
    for part, was in pairs(anchoredState) do
        pcall(function() part.Anchored = was end)
    end

    -- nolkan kecepatan motor agar tidak terlempar setelah replay
    local _, s2 = getSeatAndVeh()
    if s2 then
        pcall(function()
            s2.AssemblyLinearVelocity = Vector3.zero
            s2.AssemblyAngularVelocity = Vector3.zero
            s2.Throttle = 0; s2.Steer = 0
        end)
    end

    S.replaying = false
    return true
end

-- ===== UI panel transparan =====
local gui = Instance.new("ScreenGui")
gui.Name = "ReplayGUI"
gui.ResetOnSpawn = false
gui.Parent = pg

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 232, 0, 54)
frame.Position = UDim2.new(1, -244, 0, 78)
frame.BackgroundColor3 = Color3.fromRGB(12, 12, 16)
frame.BackgroundTransparency = 0.35
frame.Active = false
frame.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = frame

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(255, 255, 255)
stroke.Transparency = 0.82
stroke.Thickness = 1
stroke.Parent = frame

local drag = Instance.new("TextLabel")
drag.Size = UDim2.new(0, 16, 0, 26)
drag.Position = UDim2.new(0, 6, 0, 4)
drag.BackgroundTransparency = 1
drag.Text = "≡"
drag.TextColor3 = Color3.fromRGB(200, 200, 210)
drag.TextSize = 18
drag.Font = Enum.Font.GothamBold
drag.Active = true
drag.Parent = frame

local status = Instance.new("TextLabel")
status.Size = UDim2.new(1, -12, 0, 16)
status.Position = UDim2.new(0, 6, 0, 34)
status.BackgroundTransparency = 1
status.Text = "siap"
status.TextColor3 = Color3.fromRGB(0, 255, 150)
status.TextSize = 10
status.Font = Enum.Font.Code
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextTruncate = Enum.TextTruncate.AtEnd
status.Active = false
status.Parent = frame

local function mkBtn(text, x, w, color, fn)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, w, 0, 26)
    b.Position = UDim2.new(0, x, 0, 4)
    b.BackgroundColor3 = color
    b.BackgroundTransparency = 0.15
    b.Text = text
    b.TextColor3 = Color3.new(1, 1, 1)
    b.TextSize = 11
    b.Font = Enum.Font.GothamBold
    b.AutoButtonColor = false
    b.Parent = frame
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 6)
    c.Parent = b
    b.MouseButton1Click:Connect(fn)
    return b
end

-- indikator REC
local ind = Instance.new("Frame")
ind.Name = "RecIndicator"
ind.AnchorPoint = Vector2.new(0.5, 0)
ind.Position = UDim2.new(0.5, 0, 0, 10)
ind.Size = UDim2.new(0, 176, 0, 32)
ind.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
ind.BackgroundTransparency = 0.25
ind.Visible = false
ind.Active = false
ind.Parent = gui

local indCorner = Instance.new("UICorner")
indCorner.CornerRadius = UDim.new(1, 0)
indCorner.Parent = ind

local indStroke = Instance.new("UIStroke")
indStroke.Color = Color3.fromRGB(255, 70, 70)
indStroke.Thickness = 1.5
indStroke.Transparency = 0.4
indStroke.Parent = ind

local indDot = Instance.new("Frame")
indDot.Size = UDim2.new(0, 12, 0, 12)
indDot.AnchorPoint = Vector2.new(0, 0.5)
indDot.Position = UDim2.new(0, 14, 0.5, 0)
indDot.BackgroundColor3 = Color3.fromRGB(255, 60, 60)
indDot.BorderSizePixel = 0
indDot.Parent = ind
local indDotC = Instance.new("UICorner")
indDotC.CornerRadius = UDim.new(1, 0)
indDotC.Parent = indDot

local indTxt = Instance.new("TextLabel")
indTxt.Size = UDim2.new(1, -40, 1, 0)
indTxt.Position = UDim2.new(0, 34, 0, 0)
indTxt.BackgroundTransparency = 1
indTxt.Text = "REC"
indTxt.TextColor3 = Color3.new(1, 1, 1)
indTxt.TextSize = 15
indTxt.Font = Enum.Font.GothamBold
indTxt.TextXAlignment = Enum.TextXAlignment.Left
indTxt.Parent = ind

local vignette = Instance.new("Frame")
vignette.Name = "RecVignette"
vignette.Size = UDim2.new(1, 0, 1, 0)
vignette.Position = UDim2.new(0, 0, 0, 0)
vignette.BackgroundTransparency = 1
vignette.Active = false
vignette.Visible = false
vignette.Parent = gui
local vignetteStroke = Instance.new("UIStroke")
vignetteStroke.Color = Color3.fromRGB(255, 60, 60)
vignetteStroke.Thickness = 3
vignetteStroke.Transparency = 0.55
vignetteStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
vignetteStroke.Parent = vignette

local dragStart, startPos, dragging = nil, nil, false
drag.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = frame.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local d = input.Position - dragStart
        frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end
end)

local btnRec, btnPlay, btnLoop

updateStatus = function(extra)
    local _, seat, _, hum = getSeatAndVeh()
    local cash = "-"
    local ls = lp:FindFirstChild("leaderstats")
    if ls and ls:FindFirstChild("Cash") then cash = tostring(ls.Cash.Value) end
    local dur = (#S.samples > 0) and S.samples[#S.samples].t or 0
    local recT = S.recording and (os.clock() - S.recStart) or 0
    local prefix = ""
    if S.waitingRec then prefix = "WAIT start "
    elseif S.recording then prefix = ("REC %.1fs "):format(recT)
    elseif S.replaying then prefix = "PLAY " end
    local sit = (seat and hum and seat.Occupant == hum) and "sit" or "lepas"
    status.Text = ("%s%d sampel %.1fs | %s | Cash %s%s%s"):format(
        prefix, #S.samples, dur, sit, cash,
        seat and "" or " | no bike",
        extra and (" | " .. extra) or "")
    status.TextColor3 = S.recording and Color3.fromRGB(255, 100, 100)
        or S.waitingRec and Color3.fromRGB(255, 210, 90)
        or S.replaying and Color3.fromRGB(100, 210, 255)
        or Color3.fromRGB(0, 255, 150)
    if btnRec then
        btnRec.BackgroundColor3 = S.recording and Color3.fromRGB(210, 45, 45)
            or S.waitingRec and Color3.fromRGB(160, 130, 30)
            or Color3.fromRGB(35, 35, 42)
    end
    if btnPlay then
        btnPlay.BackgroundColor3 = S.replaying and Color3.fromRGB(40, 160, 90) or Color3.fromRGB(35, 35, 42)
    end
end

startRecording = function()
    if S.recording or S.replaying then return end
    local veh, seat = getSeatAndVeh()
    if not veh or not seat then updateStatus("duduk di motor dulu"); return end
    S.samples = {}
    S.recStart = os.clock()
    S.recording = true
    task.spawn(function()
        local acc, last = 0, os.clock()
        local dt = 1 / CONFIG.SAMPLE_HZ
        while S.recording do
            local now = os.clock()
            acc = acc + (now - last); last = now
            if acc >= dt then
                acc = acc - dt
                local v = getSeatAndVeh()
                if v then table.insert(S.samples, sampleOnce(v)) end
                if now - S.recStart > CONFIG.MAX_SECONDS then S.recording = false end
            end
            task.wait(0.01)
        end
        saveSamples()
        updateStatus("rekaman selesai")
    end)
end

runReplayLoop = function()
    if S.replaying or S.recording then return end
    S.stop = false
    task.spawn(function()
        if not waitRaceRunning(30) then log("race tidak Running; replay apa adanya") end
        repeat
            local ok = replayOnce()
            if not ok then break end
            if not S.loop or S.stop then break end
            task.wait(CONFIG.LOOP_DELAY)
            waitRaceRunning(10)
        until S.stop
        log("replay selesai")
    end)
end

btnRec = mkBtn("REC", 26, 38, Color3.fromRGB(35, 35, 42), function()
    if S.recording or S.replaying or S.waitingRec then return end
    task.spawn(function()
        S.waitingRec = true
        waitRaceRunning(30)
        S.waitingRec = false
        startRecording()
    end)
end)

mkBtn("STOP", 68, 40, Color3.fromRGB(60, 40, 40), function()
    S.waitingRec = false
    if S.recording then S.recording = false end
    if S.replaying then S.stop = true end
end)

btnPlay = mkBtn("PLAY", 112, 38, Color3.fromRGB(35, 35, 42), function()
    if S.recording or S.replaying then return end
    if #S.samples < 10 then loadSamples() end
    if #S.samples < 10 then updateStatus("belum ada rekaman"); return end
    runReplayLoop()
end)

btnLoop = mkBtn("LOOP OFF", 154, 46, Color3.fromRGB(45, 45, 70), function()
    S.loop = not S.loop
    btnLoop.Text = "LOOP " .. (S.loop and "ON" or "OFF")
    btnLoop.BackgroundColor3 = S.loop and Color3.fromRGB(50, 80, 190) or Color3.fromRGB(45, 45, 70)
    updateStatus()
end)

mkBtn("✕", 204, 22, Color3.fromRGB(70, 35, 35), function()
    S.recording = false; S.waitingRec = false; S.stop = true; gui:Destroy()
end)

task.spawn(function()
    while gui.Parent do
        local now = os.clock()
        if S.recording then
            local t = now - S.recStart
            local pulse = 0.5 + 0.5 * math.sin(now * 8)
            ind.Visible = true
            vignette.Visible = true
            indDot.BackgroundColor3 = Color3.fromRGB(255, 60, 60)
            indDot.BackgroundTransparency = 0.05 + 0.55 * pulse
            indStroke.Color = Color3.fromRGB(255, 70, 70)
            indStroke.Transparency = 0.35 + 0.45 * pulse
            vignetteStroke.Color = Color3.fromRGB(255, 60, 60)
            vignetteStroke.Transparency = 0.45 + 0.35 * pulse
            indTxt.Text = string.format("REC  %02d:%04.1f", math.floor(t / 60), t % 60)
            btnRec.Text = string.format("REC %ds", math.floor(t))
        elseif S.waitingRec then
            local pulse = 0.5 + 0.5 * math.sin(now * 4)
            ind.Visible = true
            vignette.Visible = false
            indDot.BackgroundColor3 = Color3.fromRGB(255, 210, 90)
            indDot.BackgroundTransparency = 0.15 + 0.4 * pulse
            indStroke.Color = Color3.fromRGB(255, 210, 90)
            indStroke.Transparency = 0.35 + 0.4 * pulse
            indTxt.Text = "WAIT  menunggu start..."
            btnRec.Text = "WAIT"
        elseif S.replaying then
            local pulse = 0.5 + 0.5 * math.sin(now * 6)
            ind.Visible = true
            vignette.Visible = true
            indDot.BackgroundColor3 = Color3.fromRGB(80, 200, 255)
            indDot.BackgroundTransparency = 0.1 + 0.5 * pulse
            indStroke.Color = Color3.fromRGB(80, 200, 255)
            indStroke.Transparency = 0.4 + 0.4 * pulse
            vignetteStroke.Color = Color3.fromRGB(80, 200, 255)
            vignetteStroke.Transparency = 0.5 + 0.3 * pulse
            indTxt.Text = "REPLAY"
            btnRec.Text = "REC"
        else
            ind.Visible = false
            vignette.Visible = false
            btnRec.Text = "REC"
        end
        task.wait(0.05)
    end
end)

updateStatus()
log("ReplayGUI siap (anchor + PivotTo, stop manual).")

task.spawn(function()
    while gui.Parent do
        task.wait(0.5)
        if not S.recording and not S.replaying and not S.waitingRec then updateStatus() end
    end
end)
