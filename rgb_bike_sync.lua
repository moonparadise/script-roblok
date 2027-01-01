--!nonstrict
-- rgb_bike_sync.lua — RGB motor (lokal) + sinkron warna ke pemain lain lewat remote paint game
-- Pakai:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/moonparadise/script-roblok/main/rgb_bike_sync.lua?v=1"))()
-- Langkah:
--   1) Jalankan script, lalu di game buka menu warna motor dan ganti warna SEKALI (mis. merah).
--      Script menyadap remote paint (status bar: rem: <nama remote>).
--   2) Tekan SYNC ON -> script mem-fire remote itu dengan warna RGB baru tiap RATE.
--   3) Kalau rem: tetap "-" setelah ganti warna, berarti warna game hanya lokal / remote tidak lewat FireServer.

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")

local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")
local genv = (type(getgenv) == "function" and getgenv()) or _G

local old = genv.RGBBikeColor
if type(old) == "table" then
    pcall(function() old.stop = true end)
    if type(old.conns) == "table" then
        for _, c in ipairs(old.conns) do pcall(function() c:Disconnect() end) end
    end
    if old.gui and old.gui.Parent then pcall(function() old.gui:Destroy() end) end
end
local oldGui = pg:FindFirstChild("RGBBikeGUI")
if oldGui then oldGui:Destroy() end

local CTX = { stop = false, conns = {}, gui = nil }
genv.RGBBikeColor = CTX

-- ===================== konfigurasi =====================

local SPEEDS = { 0.15, 0.3, 0.5, 0.8, 1.2 }      -- hue per detik
local RATES  = { 0.05, 0.1, 0.15, 0.25, 0.5 }    -- jeda antar fire remote (detik)
local speedIdx, rateIdx = 3, 4                   -- default 0.5 hue/s, 0.25 s (4x/detik)

local state = {
    localOn = true,
    sync = false,
    filter = true,
    hue = 0,
    col = Color3.new(1, 1, 1),
    parts = 0,
    remoteName = "-",
    captured = nil,      -- { remote, method, args }
    replaying = false,
    lastErr = "",
    hookOk = false,
}

local SKIP = {
    "wheel","tire","tyre","rim","hub","spoke","fork","shock","spring","axle","swingarm",
    "seat","saddle","glass","window","screen","windshield","windscreen","visor","lens",
    "lamp","light","bulb","indicator","signal",
    "exhaust","pipe","muffler","silencer","chain","sprocket","gear","cog",
    "brake","disc","rotor","caliper","pad",
    "engine","motor","battery","radiator",
    "handle","grip","mirror","plate","foot","pedal","peg",
    "stand","cable","wire","bolt","screw","nut","hose","clamp","bracket","mount",
    "knob","switch","button","gauge","meter","speedo","tacho","dial","needle",
    "logo","badge","sticker","decal","emblem",
}

local function curSpeed() return SPEEDS[speedIdx] end
local function curRate()  return RATES[rateIdx] end

-- ===================== cari motor =====================

local function findBikeInFolder()
    local veh = workspace:FindFirstChild("Vehicles")
    local f = veh and veh:FindFirstChild(lp.Name)
    if not f then return nil end
    local best, bestSeat = nil, nil
    local c = lp.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    for _, ch in ipairs(f:GetChildren()) do
        if ch:IsA("Model") then
            local seat = ch:FindFirstChildWhichIsA("VehicleSeat", true)
            if seat then
                if h and seat.Occupant == h then return ch, seat end
                if not best then best, bestSeat = ch, seat end
            end
        end
    end
    return best, bestSeat
end

local function bikeRootFromSeat(st)
    local veh = workspace:FindFirstChild("Vehicles")
    local f = veh and veh:FindFirstChild(lp.Name)
    local n = st
    local best = st:FindFirstAncestorOfClass("Model")
    while n and n ~= workspace do
        if n:IsA("Model") and f and n.Parent == f then return n end
        n = n.Parent
    end
    return best
end

local function getBike()
    local b, s = findBikeInFolder()
    if b then return b, s end
    local c = lp.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    local st = h and h.SeatPart
    if st and st:IsA("VehicleSeat") then
        local v = bikeRootFromSeat(st)
        if v then return v, st end
    end
    return nil
end

-- ===================== filter & warna lokal =====================

local originals = setmetatable({}, { __mode = "k" })
local origSA    = setmetatable({}, { __mode = "k" })

local function hasTagPaint(inst)
    local ok, tags = pcall(function() return CollectionService:GetTags(inst) end)
    if ok and tags then
        for _, t in ipairs(tags) do
            local lt = tostring(t):lower()
            if string.find(lt, "paint", 1, true) or string.find(lt, "color", 1, true)
               or string.find(lt, "warna", 1, true) then return true end
        end
    end
    return false
end

local function hasAttrPaint(inst)
    local ok, attrs = pcall(function() return inst:GetAttributes() end)
    if ok and attrs then
        for k in pairs(attrs) do
            local lk = tostring(k):lower()
            if string.find(lk, "paint", 1, true) or string.find(lk, "color", 1, true)
               or string.find(lk, "warna", 1, true) then return true end
        end
    end
    return false
end

local function skipped(part)
    local low = part.Name:lower()
    for _, w in ipairs(SKIP) do
        if string.find(low, w, 1, true) then return true end
    end
    return false
end

local function paintable(part)
    if not part:IsA("BasePart") then return false end
    if part:IsA("VehicleSeat") then return false end
    if part.Transparency >= 1 then return false end
    if hasTagPaint(part) or hasAttrPaint(part) then return true end
    if state.filter then return not skipped(part) end
    return true
end

local function collectParts(bike)
    local out = {}
    local function add(p)
        local sas = {}
        for _, ch in ipairs(p:GetChildren()) do
            if ch:IsA("SurfaceAppearance") then table.insert(sas, ch) end
        end
        table.insert(out, { p = p, sa = sas })
    end
    for _, d in ipairs(bike:GetDescendants()) do
        if paintable(d) then add(d) end
    end
    if #out == 0 then
        for _, d in ipairs(bike:GetDescendants()) do
            if d:IsA("BasePart") and not d:IsA("VehicleSeat") and d.Transparency < 1 then add(d) end
        end
    end
    return out
end

local function applyItems(items, col)
    for _, e in ipairs(items) do
        local p = e.p
        if p and p.Parent then
            if originals[p] == nil then originals[p] = p.Color end
            pcall(function() p.Color = col end)
            for _, sa in ipairs(e.sa) do
                if sa and sa.Parent then
                    if origSA[sa] == nil then origSA[sa] = sa.Color end
                    pcall(function() sa.Color = col end)
                end
            end
        end
    end
end

local function restoreAll()
    for p, col in pairs(originals) do
        pcall(function() if p and p.Parent then p.Color = col end end)
    end
    for sa, col in pairs(origSA) do
        pcall(function() if sa and sa.Parent then sa.Color = col end end)
    end
    originals = setmetatable({}, { __mode = "k" })
    origSA    = setmetatable({}, { __mode = "k" })
end

-- ===================== ganti Color3 di args remote =====================

local function hexOf(col)
    local r = math.floor(col.R * 255 + 0.5)
    local g = math.floor(col.G * 255 + 0.5)
    local b = math.floor(col.B * 255 + 0.5)
    return string.format("#%02X%02X%02X", r, g, b)
end

local function replaceInValue(v, col, depth)
    local t = typeof(v)
    if t == "Color3" then return col end
    if t == "BrickColor" then return BrickColor.new(col) end
    if t == "string" then
        if string.match(v, "^#?%x%x%x%x%x%x$") then
            return hexOf(col)
        end
        return v
    end
    if t == "table" and depth < 2 then
        local out = {}
        for k, val in pairs(v) do
            out[k] = replaceInValue(val, col, depth + 1)
        end
        return out
    end
    return v
end

local function buildArgs(c, col)
    local out = {}
    local n = c.args.n or #c.args
    for i = 1, n do
        out[i] = replaceInValue(c.args[i], col, 0)
    end
    return out, n
end

local function fireCaptured(col)
    local c = state.captured
    if not c or not c.remote or not c.remote.Parent then return false end
    local args, n = buildArgs(c, col)
    state.replaying = true
    local ok, err = pcall(function()
        if c.remote:IsA("RemoteFunction") or c.method == "InvokeServer" then
            c.remote:InvokeServer(table.unpack(args, 1, n))
        else
            c.remote:FireServer(table.unpack(args, 1, n))
        end
    end)
    state.replaying = false
    if not ok then state.lastErr = tostring(err) end
    return ok
end

-- fallback kalau hook tidak tersedia / belum ada capture: tebak remote bernama paint/color
local function fallbackFire(col)
    local roots = { game:GetService("ReplicatedStorage"), workspace }
    for _, root in ipairs(roots) do
        for _, d in ipairs(root:GetDescendants()) do
            if d:IsA("RemoteEvent") then
                local nm = d.Name:lower()
                for _, kw in ipairs({"paint","color","colour","skin","livery","wrap"}) do
                    if string.find(nm, kw, 1, true) then
                        state.replaying = true
                        pcall(function() d:FireServer(col) end)
                        state.replaying = false
                        return true
                    end
                end
            end
        end
    end
    return false
end

-- ===================== sadap remote paint (hookmetamethod) =====================

local function isPaintCall(remote, args)
    local nm = remote.Name:lower()
    local nameHit = false
    for _, kw in ipairs({"paint","color","colour","skin","livery","wrap","custom","styling","garage","apply"}) do
        if string.find(nm, kw, 1, true) then nameHit = true; break end
    end
    local argHit = false
    local n = args.n or #args
    for i = 1, n do
        local v = args[i]
        local t = typeof(v)
        if t == "Color3" or t == "BrickColor" then argHit = true end
        if t == "string" and string.match(v, "^#?%x%x%x%x%x%x$") then argHit = true end
        if t == "table" then
            for _, vv in pairs(v) do
                local tv = typeof(vv)
                if tv == "Color3" or tv == "BrickColor" then argHit = true end
            end
        end
    end
    if nameHit then return true end
    if argHit then
        for _, kw in ipairs({"bike","vehicle","moto","motor","helmet","part","update","set","spawn","equip","custom"}) do
            if string.find(nm, kw, 1, true) then return true end
        end
    end
    return false
end

local lastLogT = 0
local function logCapture(c)
    local now = os.clock()
    if now - lastLogT > 1 then
        lastLogT = now
        pcall(print, ("[RGBSYNC] captured %s:%s (%d arg)"):format(
            c.remote:GetFullName(), c.method, c.args.n or #c.args))
    end
end

if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
    local oldNamecall
    local hok = pcall(function()
        oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
            local method = getnamecallmethod()
            if not state.replaying and (method == "FireServer" or method == "InvokeServer") then
                local args = table.pack(...)
                if isPaintCall(self, args) then
                    state.captured = { remote = self, method = method, args = args }
                    state.remoteName = self:GetFullName()
                    logCapture(state.captured)
                end
            end
            return oldNamecall(self, ...)
        end)
    end)
    state.hookOk = hok and oldNamecall ~= nil
else
    state.hookOk = false
end

-- ===================== GUI =====================

local swatch, stt

local function upd()
    local col = state.col or Color3.new(1, 1, 1)
    if swatch then swatch.BackgroundColor3 = col end
    local rem = state.remoteName or "-"
    local short = rem
    local idx = string.find(rem, ".", 1, true)
    while idx do
        short = string.sub(rem, idx + 1)
        idx = string.find(short, ".", 1, true)
        if not idx then break end
    end
    if #short > 22 then short = string.sub(short, #short - 21) end
    local flags = ("L%d S%d | %dp | h%.2f | %s | rem:%s"):format(
        state.localOn and 1 or 0, state.sync and 1 or 0,
        state.parts or 0, state.hue, hexOf(col), short)
    if stt then
        stt.Text = flags
        stt.TextColor3 = state.sync and Color3.fromRGB(100, 210, 255)
            or state.localOn and Color3.fromRGB(0, 255, 150)
            or Color3.fromRGB(160, 160, 160)
    end
end

local gui = Instance.new("ScreenGui")
gui.Name = "RGBBikeGUI"
gui.ResetOnSpawn = false
gui.Parent = pg
CTX.gui = gui

local fr = Instance.new("Frame", gui)
fr.Size = UDim2.new(0, 232, 0, 108)
fr.Position = UDim2.new(1, -244, 0, 196)
fr.BackgroundColor3 = Color3.fromRGB(12, 12, 16)
fr.BackgroundTransparency = 0.35
fr.Active = false

local cr = Instance.new("UICorner", fr)
cr.CornerRadius = UDim.new(0, 8)

local stk = Instance.new("UIStroke", fr)
stk.Color = Color3.new(1, 1, 1)
stk.Transparency = 0.82
stk.Thickness = 1

local dg = Instance.new("TextLabel", fr)
dg.Size = UDim2.new(0, 16, 0, 26)
dg.Position = UDim2.new(0, 6, 0, 4)
dg.BackgroundTransparency = 1
dg.Text = "≡"
dg.TextColor3 = Color3.fromRGB(200, 200, 210)
dg.TextSize = 18
dg.Font = Enum.Font.GothamBold
dg.Active = true

stt = Instance.new("TextLabel", fr)
stt.Size = UDim2.new(1, -12, 0, 16)
stt.Position = UDim2.new(0, 6, 0, 88)
stt.BackgroundTransparency = 1
stt.Text = "siap"
stt.TextColor3 = Color3.fromRGB(0, 255, 150)
stt.TextSize = 10
stt.Font = Enum.Font.Code
stt.TextXAlignment = Enum.TextXAlignment.Left
stt.TextTruncate = Enum.TextTruncate.AtEnd

local function mk(t, x, w, c, fn, y)
    local b = Instance.new("TextButton", fr)
    b.Size = UDim2.new(0, w, 0, 26)
    b.Position = UDim2.new(0, x, 0, y or 4)
    b.BackgroundColor3 = c
    b.BackgroundTransparency = 0.15
    b.Text = t
    b.TextColor3 = Color3.new(1, 1, 1)
    b.TextSize = 10
    b.Font = Enum.Font.GothamBold
    b.AutoButtonColor = false
    local cc = Instance.new("UICorner", b)
    cc.CornerRadius = UDim.new(0, 6)
    b.MouseButton1Click:Connect(fn)
    return b
end

swatch = Instance.new("Frame", fr)
swatch.Size = UDim2.new(0, 32, 0, 26)
swatch.Position = UDim2.new(0, 166, 0, 4)
swatch.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
swatch.BorderSizePixel = 0
local swc = Instance.new("UICorner", swatch)
swc.CornerRadius = UDim.new(0, 6)
local sws = Instance.new("UIStroke", swatch)
sws.Color = Color3.new(1, 1, 1)
sws.Transparency = 0.6
sws.Thickness = 1

local renderItems, renderColor = nil, nil
local scanDirty = true

local btnLcl, btnSync, btnSpd, btnRate, btnFlt

btnLcl = mk("LCL ON", 26, 60, Color3.fromRGB(35, 120, 60), function()
    state.localOn = not state.localOn
    btnLcl.Text = state.localOn and "LCL ON" or "LCL OFF"
    btnLcl.BackgroundColor3 = state.localOn and Color3.fromRGB(35, 120, 60)
        or Color3.fromRGB(45, 45, 50)
    if not state.localOn then
        renderItems, renderColor = nil, nil
        restoreAll()
    end
    upd()
end, 4)

btnSync = mk("SYNC OFF", 90, 72, Color3.fromRGB(45, 45, 50), function()
    state.sync = not state.sync
    btnSync.Text = state.sync and "SYNC ON" or "SYNC OFF"
    btnSync.BackgroundColor3 = state.sync and Color3.fromRGB(40, 90, 160)
        or Color3.fromRGB(45, 45, 50)
    if state.sync and not state.captured then
        pcall(print, "[RGBSYNC] belum ada remote paint — ganti warna di menu game dulu")
    end
    upd()
end, 4)

mk("X", 204, 22, Color3.fromRGB(70, 35, 35), function()
    state.localOn = false
    state.sync = false
    CTX.stop = true
    renderItems, renderColor = nil, nil
    restoreAll()
    pcall(RunService.UnbindFromRenderStep, "RGB_BIKE_PAINT")
    gui:Destroy()
end, 4)

btnSpd = mk(("SPD %.2f"):format(curSpeed()), 26, 60, Color3.fromRGB(45, 45, 70), function()
    speedIdx = speedIdx % #SPEEDS + 1
    btnSpd.Text = ("SPD %.2f"):format(curSpeed())
end, 32)

btnRate = mk(("RATE %.2f"):format(curRate()), 90, 62, Color3.fromRGB(45, 45, 70), function()
    rateIdx = rateIdx % #RATES + 1
    btnRate.Text = ("RATE %.2f"):format(curRate())
end, 32)

btnFlt = mk("FLT ON", 156, 60, Color3.fromRGB(45, 45, 70), function()
    state.filter = not state.filter
    btnFlt.Text = state.filter and "FLT ON" or "FLT OFF"
    btnFlt.BackgroundColor3 = state.filter and Color3.fromRGB(45, 45, 70)
        or Color3.fromRGB(70, 45, 45)
    scanDirty = true
end, 32)

local dg0, sp0, drag = nil, nil, false
dg.InputBegan:Connect(function(inp)
    if inp.UserInputType == Enum.UserInputType.MouseButton1
        or inp.UserInputType == Enum.UserInputType.Touch then
        drag = true
        dg0 = inp.Position
        sp0 = fr.Position
        inp.Changed:Connect(function()
            if inp.UserInputState == Enum.UserInputState.End then drag = false end
        end)
    end
end)
table.insert(CTX.conns, UserInputService.InputChanged:Connect(function(inp)
    if drag and (inp.UserInputType == Enum.UserInputType.MouseMovement
        or inp.UserInputType == Enum.UserInputType.Touch) then
        local d = inp.Position - dg0
        fr.Position = UDim2.new(
            sp0.X.Scale, sp0.X.Offset + d.X,
            sp0.Y.Scale, sp0.Y.Offset + d.Y
        )
    end
end))

-- ===================== render hook lokal =====================

pcall(function() RunService:UnbindFromRenderStep("RGB_BIKE_PAINT") end)
RunService:BindToRenderStep("RGB_BIKE_PAINT", 1500, function()
    if CTX.stop or not state.localOn then return end
    if renderItems and renderColor then
        applyItems(renderItems, renderColor)
    end
end)

-- ===================== loop utama =====================

task.spawn(function()
    local lastT = os.clock()
    local lastScan = 0
    local lastUpd = 0
    local lastFire = 0
    local lastFallback = 0
    local bike, items = nil, nil

    while not CTX.stop do
        local now = os.clock()
        local dt = now - lastT
        lastT = now
        if dt < 0 then dt = 0 elseif dt > 0.25 then dt = 0.25 end

        if state.localOn or state.sync then
            state.hue = (state.hue + curSpeed() * dt) % 1
            state.col = Color3.fromHSV(state.hue, 1, 1)
        end

        if state.localOn then
            if scanDirty or (not bike) or (not bike.Parent) or (now - lastScan > 0.75) then
                scanDirty = false
                lastScan = now
                bike = getBike()
                items = bike and collectParts(bike) or nil
            end
            if items then
                state.parts = #items
                renderItems, renderColor = items, state.col
                applyItems(items, state.col)
            else
                state.parts = 0
                renderItems, renderColor = nil, nil
            end
        else
            state.parts = 0
            renderItems, renderColor = nil, nil
        end

        if state.sync and (now - lastFire >= curRate()) then
            lastFire = now
            if state.captured then
                fireCaptured(state.col)
            elseif now - lastFallback >= 1.0 then
                lastFallback = now
                fallbackFire(state.col)
            end
        end

        if now - lastUpd > 0.08 then
            lastUpd = now
            upd()
        end

        task.wait(0.02)
    end
end)

upd()
