-- ride_obf.lua — INVENTARIS v6 ringkas
local Players = game:GetService("Players")
local lp = Players.LocalPlayer

local lines, seen = {}, {}
local function add(s)
    if not seen[s] then seen[s] = true; table.insert(lines, s) end
end

local function isNoise(path)
    return string.find(path, "Workspace.Vehicles.", 1, true) ~= nil
        or string.find(path, "PlayerGui.", 1, true) ~= nil
        or string.find(path, "TopbarPlus", 1, true) ~= nil
        or string.find(path, "HD Admin", 1, true) ~= nil
end

add("PLAYER: " .. lp.Name .. " | " .. tostring(lp.UserId))
add("")

add("=== REMOTES (di luar Vehicles/UI/Admin) ===")
for _, d in ipairs(game:GetDescendants()) do
    if d:IsA("RemoteEvent") or d:IsA("UnreliableRemoteEvent") or d:IsA("RemoteFunction")
       or d:IsA("BindableEvent") or d:IsA("BindableFunction") then
        local path = d:GetFullName()
        if not isNoise(path) then
            add(d.ClassName .. " | " .. path)
        end
    end
end

add("")
add("=== KENDARAAN MILIK SENDIRI ===")

local myVeh = nil
local char = lp.Character
local hum = char and char:FindFirstChildOfClass("Humanoid")
if hum then
    for _, d in ipairs(workspace:GetDescendants()) do
        if d:IsA("VehicleSeat") and d.Occupant == hum then
            local model = d:FindFirstAncestorOfClass("Model")
            if model then myVeh = model; break end
        end
    end
end
if not myVeh then
    local vehicles = workspace:FindFirstChild("Vehicles")
    local folder = vehicles and vehicles:FindFirstChild(lp.Name)
    if folder then
        for _, ch in ipairs(folder:GetChildren()) do
            if ch:IsA("Model") then myVeh = ch; break end
        end
    end
end

if myVeh then
    add("Model: " .. myVeh:GetFullName())
    local primary = nil
    pcall(function()
        if myVeh:IsA("Model") then primary = myVeh.PrimaryPart end
    end)
    add("PrimaryPart: " .. tostring(primary and primary.Name))

    local vehLines = 0
    for _, d in ipairs(myVeh:GetDescendants()) do
        if d:IsA("VehicleSeat") or d:IsA("Seat") then
            add("SEAT | " .. d.ClassName .. " | " .. d:GetFullName())
            vehLines = vehLines + 1
        elseif d:IsA("Constraint") or d:IsA("VectorForce") or d:IsA("Torque")
            or d:IsA("AngularVelocity") or d:IsA("LinearVelocity") or d:IsA("AlignOrientation")
            or d:IsA("BodyVelocity") or d:IsA("BodyAngularVelocity") or d:IsA("BodyGyro") then
            add("PHYS | " .. d.ClassName .. " | " .. d:GetFullName())
            vehLines = vehLines + 1
        elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") then
            add("SCRIPT | " .. d.ClassName .. " | " .. d:GetFullName())
            vehLines = vehLines + 1
        elseif d:IsA("ValueBase") then
            local okv, val = pcall(function() return d.Value end)
            add("VAL | " .. d.ClassName .. " | " .. d:GetFullName() .. " = " .. (okv and tostring(val) or "?"))
            vehLines = vehLines + 1
        end
        if vehLines >= 60 then add("... (motor dipotong 60 baris)"); break end
    end

    local root = primary or myVeh:FindFirstChildWhichIsA("BasePart", true)
    if root then
        add("ROOT: " .. root:GetFullName() .. " | Size=" .. tostring(root.Size) .. " | Mass=" .. tostring(root.AssemblyMass))
    end
else
    add("TIDAK DITEMUKAN kendaraan milik " .. lp.Name .. " — pastikan sudah duduk di motor")
end

add("")
add("=== KATA KUNCI RELEVAN (tanpa PlayerGui/Vehicles) ===")
local keywords = {"cash","money","coin","uang","race","balap","lap","circuit","sirkuit","reward","checkpoint","finish","timer","speed","boost","win","prize","hadiah","leaderboard"}
local count = 0
for _, d in ipairs(game:GetDescendants()) do
    local name = d.Name:lower()
    local hit = false
    for _, k in ipairs(keywords) do
        if string.find(name, k, 1, true) then hit = true; break end
    end
    if hit then
        local path = d:GetFullName()
        if not isNoise(path) then
            local extra = ""
            if d:IsA("ValueBase") then
                local okv, val = pcall(function() return d.Value end)
                extra = " = " .. (okv and tostring(val) or "?")
            end
            add(d.ClassName .. " | " .. path .. extra)
            count = count + 1
            if count >= 80 then add("... (kata kunci dipotong 80 baris)"); break end
        end
    end
end

add("")
add("=== PLAYERGUI (hanya ScreenGui + LocalScript langsung) ===")
local pg = lp:FindFirstChild("PlayerGui")
if pg then
    local pgCount = 0
    for _, g in ipairs(pg:GetChildren()) do
        if g:IsA("ScreenGui") then
            add("ScreenGui | " .. g.Name)
            pgCount = pgCount + 1
            for _, ch in ipairs(g:GetChildren()) do
                if ch:IsA("LocalScript") then
                    add("  LocalScript | " .. ch:GetFullName())
                    pgCount = pgCount + 1
                end
            end
        end
        if pgCount >= 60 then add("... (PlayerGui dipotong)"); break end
    end
end

local txt = table.concat(lines, "\n")
pcall(function() writefile("inventaris6.txt", txt) end)
local folderPath = "?"
pcall(function()
    if getworkspacefolder then folderPath = getworkspacefolder() end
end)

if pg then
    for _, name in ipairs({"TestClipGUI", "InventarisGUI", "DeltaAttachTest"}) do
        local g = pg:FindFirstChild(name)
        if g then g:Destroy() end
    end
end

local PER_PAGE = 18
local page = 1
local totalPages = math.max(1, math.ceil(#lines / PER_PAGE))

local gui = Instance.new("ScreenGui")
gui.Name = "InventarisGUI"
gui.ResetOnSpawn = false
gui.Parent = lp:WaitForChild("PlayerGui")

local box = Instance.new("TextLabel")
box.Size = UDim2.new(0.92, 0, 0.70, 0)
box.Position = UDim2.new(0.04, 0, 0.06, 0)
box.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
box.BackgroundTransparency = 0.1
box.TextColor3 = Color3.fromRGB(0, 255, 120)
box.TextSize = 14
box.TextXAlignment = Enum.TextXAlignment.Left
box.TextYAlignment = Enum.TextYAlignment.Top
box.TextWrapped = true
box.Text = ""
box.Parent = gui

local pageLabel = Instance.new("TextLabel")
pageLabel.Size = UDim2.new(0.5, 0, 0.08, 0)
pageLabel.Position = UDim2.new(0.25, 0, 0.77, 0)
pageLabel.BackgroundTransparency = 1
pageLabel.TextColor3 = Color3.fromRGB(255, 255, 0)
pageLabel.TextSize = 18
pageLabel.Text = ""
pageLabel.Parent = gui

local function render()
    local startIdx = (page - 1) * PER_PAGE + 1
    local endIdx = math.min(#lines, startIdx + PER_PAGE - 1)
    local chunk = {}
    for i = startIdx, endIdx do table.insert(chunk, lines[i]) end
    box.Text = table.concat(chunk, "\n")
    pageLabel.Text = ("HAL %d/%d (%d baris) | file:%s"):format(page, totalPages, #lines, folderPath)
end

local function makeBtn(text, pos, fn)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0.18, 0, 0.08, 0)
    b.Position = pos
    b.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.TextSize = 20
    b.Text = text
    b.Parent = gui
    b.MouseButton1Click:Connect(fn)
end

makeBtn("<< PREV", UDim2.new(0.04, 0, 0.87, 0), function() page = math.max(1, page - 1); render() end)
makeBtn("NEXT >>", UDim2.new(0.24, 0, 0.87, 0), function() page = math.min(totalPages, page + 1); render() end)
makeBtn("CLOSE", UDim2.new(0.74, 0, 0.87, 0), function() gui:Destroy() end)

render()
