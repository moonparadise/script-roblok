-- ride_obf.lua — inventaris v5 (fix Folder vs Model)
local Players = game:GetService("Players")
local lp = Players.LocalPlayer

local lines, seen = {}, {}
local function add(s)
    if not seen[s] then seen[s] = true; table.insert(lines, s) end
end

local function isVehicleNoise(path)
    return string.find(path, "Workspace.Vehicles.", 1, true) ~= nil
end

add("PLAYER: " .. lp.Name .. " | " .. tostring(lp.UserId))
add("")

add("=== REMOTES (di luar Workspace.Vehicles) ===")
for _, d in ipairs(game:GetDescendants()) do
    if d:IsA("RemoteEvent") or d:IsA("UnreliableRemoteEvent") or d:IsA("RemoteFunction")
       or d:IsA("BindableEvent") or d:IsA("BindableFunction") then
        local path = d:GetFullName()
        if not isVehicleNoise(path) then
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

    for _, d in ipairs(myVeh:GetDescendants()) do
        if d:IsA("VehicleSeat") or d:IsA("Seat") then
            add("SEAT | " .. d.ClassName .. " | " .. d:GetFullName())
        elseif d:IsA("Constraint") or d:IsA("VectorForce") or d:IsA("Torque")
            or d:IsA("AngularVelocity") or d:IsA("LinearVelocity") or d:IsA("AlignOrientation")
            or d:IsA("BodyVelocity") or d:IsA("BodyAngularVelocity") or d:IsA("BodyGyro") then
            add("PHYS | " .. d.ClassName .. " | " .. d:GetFullName())
        elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") then
            add("SCRIPT | " .. d.ClassName .. " | " .. d:GetFullName())
        elseif d:IsA("ValueBase") then
            local okv, val = pcall(function() return d.Value end)
            add("VAL | " .. d.ClassName .. " | " .. d:GetFullName() .. " = " .. (okv and tostring(val) or "?"))
        end
    end

    local root = primary or myVeh:FindFirstChildWhichIsA("BasePart", true)
    if root then
        add("ROOT: " .. root:GetFullName() .. " | Size=" .. tostring(root.Size) .. " | Mass=" .. tostring(root.AssemblyMass))
    end
else
    add("TIDAK DITEMUKAN kendaraan milik " .. lp.Name .. " — pastikan sudah duduk di motor")
end

add("")
add("=== KATA KUNCI RELEVAN (di luar Vehicles) ===")
local keywords = {"cash","money","coin","uang","race","balap","lap","circuit","sirkuit","reward","checkpoint","finish","start","timer","speed","boost","win","prize","hadiah","leaderboard","time"}
local count = 0
for _, d in ipairs(game:GetDescendants()) do
    local name = d.Name:lower()
    local hit = false
    for _, k in ipairs(keywords) do
        if string.find(name, k, 1, true) then hit = true; break end
    end
    if hit then
        local path = d:GetFullName()
        if not isVehicleNoise(path) then
            local extra = ""
            if d:IsA("ValueBase") then
                local okv, val = pcall(function() return d.Value end)
                extra = " = " .. (okv and tostring(val) or "?")
            end
            add(d.ClassName .. " | " .. path .. extra)
            count = count + 1
            if count >= 200 then add("... (dibatasi 200)"); break end
        end
    end
end

add("")
add("=== PLAYERGUI ===")
local pg = lp:FindFirstChild("PlayerGui")
if pg then
    for _, d in ipairs(pg:GetDescendants()) do
        if d:IsA("ScreenGui") or d:IsA("LocalScript") then
            add(d.ClassName .. " | " .. d:GetFullName())
        end
    end
end

pcall(function() writefile("inventaris5.txt", table.concat(lines, "\n")) end)

if pg then
    for _, name in ipairs({"TestClipGUI", "InventarisGUI", "DeltaAttachTest"}) do
        local g = pg:FindFirstChild(name)
        if g then g:Destroy() end
    end
end

local PER_PAGE = 16
local page = 1
local totalPages = math.max(1, math.ceil(#lines / PER_PAGE))

local gui = Instance.new("ScreenGui")
gui.Name = "InventarisGUI"
gui.ResetOnSpawn = false
gui.Parent = lp:WaitForChild("PlayerGui")

local box = Instance.new("TextLabel")
box.Size = UDim2.new(0.92, 0, 0.72, 0)
box.Position = UDim2.new(0.04, 0, 0.06, 0)
box.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
box.BackgroundTransparency = 0.1
box.TextColor3 = Color3.fromRGB(0, 255, 120)
box.TextSize = 15
box.TextXAlignment = Enum.TextXAlignment.Left
box.TextYAlignment = Enum.TextYAlignment.Top
box.TextWrapped = true
box.Text = ""
box.Parent = gui

local pageLabel = Instance.new("TextLabel")
pageLabel.Size = UDim2.new(0.4, 0, 0.08, 0)
pageLabel.Position = UDim2.new(0.3, 0, 0.80, 0)
pageLabel.BackgroundTransparency = 1
pageLabel.TextColor3 = Color3.fromRGB(255, 255, 0)
pageLabel.TextSize = 20
pageLabel.Text = ""
pageLabel.Parent = gui

local function render()
    local startIdx = (page - 1) * PER_PAGE + 1
    local endIdx = math.min(#lines, startIdx + PER_PAGE - 1)
    local chunk = {}
    for i = startIdx, endIdx do table.insert(chunk, lines[i]) end
    box.Text = table.concat(chunk, "\n")
    pageLabel.Text = ("HAL %d/%d (%d baris)"):format(page, totalPages, #lines)
end

local function makeBtn(text, pos, fn)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0.18, 0, 0.09, 0)
    b.Position = pos
    b.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
    b.TextColor3 = Color3.fromRGB(255, 255, 255)
    b.TextSize = 22
    b.Text = text
    b.Parent = gui
    b.MouseButton1Click:Connect(fn)
end

makeBtn("<< PREV", UDim2.new(0.04, 0, 0.80, 0), function()
    page = math.max(1, page - 1); render()
end)
makeBtn("NEXT >>", UDim2.new(0.24, 0, 0.80, 0), function()
    page = math.min(totalPages, page + 1); render()
end)
makeBtn("CLOSE", UDim2.new(0.72, 0, 0.80, 0), function()
    gui:Destroy()
end)

render()
print("[INV5] total baris:", #lines, "halaman:", totalPages)