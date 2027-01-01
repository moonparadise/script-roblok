--!nonstrict
-- rgb_bike_sync_v3.lua — RGB motor + capture remote paint (anti-freeze, anti-kick 267)
-- Pakai:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/moonparadise/script-roblok/main/rgb_bike_sync_v3.lua?v=3"))()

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

local SPEEDS = { 0.15, 0.3, 0.5, 0.8, 1.2 }
local RATES  = { 0.05, 0.1, 0.15, 0.25, 0.5 }
local speedIdx, rateIdx = 3, 4

local state = {
    localOn = false,
    sync = false,
    capturing = true,
    filter = true,
    hue = 0,
    col = Color3.new(1, 1, 1),
    parts = 0,
    remoteName = "-",
    captured = nil,
    captureChanged = false,
    captureStart = os.clock(),
    capChangeT = 0,
    captureTrying = false,
    replaying = false,
    scanDirty = true,
    candIdx = 1,
    scanning = false,
    scanReason = "init",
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

local function hexOf(col)
    local r = math.floor(col.R * 255 + 0.5)
    local g = math.floor(col.G * 255 + 0.5)
    local b = math.floor(col.B * 255 + 0.5)
    return string.format("#%02X%02X%02X", r, g, b)
end

local function isDescendantOf(inst, ancestor)
    local p = inst
    while p do
        if p == ancestor then return true end
        p = p.Parent
    end
    return false
end

local function isShown(inst)
    local p = inst
    while p and p ~= pg do
        if p:IsA("LayerCollector") then
            local okE, en = pcall(function() return p.Enabled end)
            if okE and en == false then return false end
        elseif p:IsA("GuiObject") then
            if not p.Visible then return false end
        end
        p = p.Parent
    end
    return true
end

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

-- ===================== kandidat remote =====================

local candidates = {}
local candidateMap = {}

local PAINT_KW = {
    "paint","color","colour","skin","livery","wrap","custom","style","appearance",
    "garage","apply","update","change","body","fairing","styling","warna",
}
local BIKE_KW = {
    "bike","vehicle","motor","moto","car","ride","kendaraan","helmet",
}
local BLACK = {
    "admin","staff","ban","kick","announce","tutorial","freecam",
    "nametag","gauge","ragdoll","tyre","damper","gasstation","dyno","auction",
    "exhaust","catalog","equip","preview","cancel","snowball","avalanche","countdown",
    "intro","xmas","logan","abuse","panel","warp","teleport","bikestands","backfire",
    "showown","freecamfocus","giver","serial","cash","restart","npc",
}

local candidateLogs = 0

local function clearCandidates()
    candidates = {}
    candidateMap = {}
    state.candIdx = 1
    candidateLogs = 0
end

local function isBlack(full)
    local low = full:lower()
    for _, w in ipairs(BLACK) do
        if string.find(low, w, 1, true) then return true end
    end
    return false
end

local function scoreRemote(remote, source)
    local full = remote:GetFullName()
    if isBlack(full) then return -1 end
    local score = 0
    local low = full:lower()
    for _, w in ipairs(PAINT_KW) do
        if string.find(low, w, 1, true) then score = score + 40; break end
    end
    for _, w in ipairs(BIKE_KW) do
        if string.find(low, w, 1, true) then score = score + 20; break end
    end
    if source == "gui" then score = score + 120
    elseif source == "bike" then score = score + 100
    elseif source == "rf" then score = score + 20
    elseif source == "rs" then score = score + 10
    end
    return score
end

local function addCandidate(remote, source, scoreOverride)
    if not remote or not remote.Parent then return end
    if not (remote:IsA("RemoteEvent") or remote:IsA("RemoteFunction")
        or remote:IsA("UnreliableRemoteEvent")) then return end
    local sc = scoreOverride or scoreRemote(remote, source)
    if sc < 0 then return end
    local existing = candidateMap[remote]
    if existing then
        if sc > existing.score then existing.score = sc end
        return
    end
    local c = { remote = remote, name = remote:GetFullName(), shortName = remote.Name,
                score = sc, source = source }
    candidateMap[remote] = c
    table.insert(candidates, c)
    table.sort(candidates, function(a, b) return a.score > b.score end)
    if candidateLogs < 20 then
        candidateLogs = candidateLogs + 1
        pcall(print, ("[RGBSYNC] cand +%d %s (%s)"):format(sc, c.name, source))
    end
end

-- ===================== indeks nama remote (tanpa FindFirstChild) =====================

local remoteIndex = {}
local remoteIndexBuilt = false

local function indexRemote(inst)
    local nm = inst.Name:lower()
    local arr = remoteIndex[nm]
    if not arr then arr = {}; remoteIndex[nm] = arr end
    if #arr < 8 then arr[#arr + 1] = inst end
    local full = inst:GetFullName():lower()
    arr = remoteIndex[full]
    if not arr then arr = {}; remoteIndex[full] = arr end
    if #arr < 8 then arr[#arr + 1] = inst end
end

local function lookupRemoteByName(s)
    local key = string.lower(s)
    local arr = remoteIndex[key]
    if arr and #arr > 0 then return arr[1] end
    -- coba segmen terakhir (nama) dari path
    local start = 1
    while true do
        local p = string.find(key, ".", start, true)
        if not p then break end
        start = p + 1
    end
    if start > 1 then
        local last = string.sub(key, start)
        arr = remoteIndex[last]
        if arr and #arr > 0 then return arr[1] end
    end
    return nil
end

-- ===================== scan inkremental =====================

local function getFnUpvaluesLight(fn)
    local out = {}
    if type(getupvalues) == "function" then
        local ok, ups = pcall(getupvalues, fn)
        if ok and type(ups) == "table" then
            for i = 1, math.min(#ups, 40) do out[#out + 1] = ups[i] end
            return out
        end
    end
    if debug and debug.getupvalue then
        for i = 1, 40 do
            local ok, name, v = pcall(debug.getupvalue, fn, i)
            if not ok or name == nil then break end
            out[#out + 1] = v
        end
    end
    return out
end

local function getConnectionsSafe(sig)
    if type(getconnections) ~= "function" then return {} end
    local ok, cs = pcall(getconnections, sig)
    if ok and type(cs) == "table" then return cs end
    return {}
end

local function scanValue(v, depth, visited, budget, source)
    if v == nil then return end
    budget.n = budget.n + 1
    if budget.n > budget.max then return end
    local t = typeof(v)
    if t == "Instance" then
        if v:IsA("RemoteEvent") or v:IsA("RemoteFunction") or v:IsA("UnreliableRemoteEvent") then
            addCandidate(v, source)
        end
        return
    end
    if t == "string" then
        if #v >= 3 and #v <= 80 then
            local inst = lookupRemoteByName(v)
            if inst then addCandidate(inst, source .. "/str") end
        end
        return
    end
    if t == "table" and depth < 2 then
        if visited[v] then return end
        visited[v] = true
        local n = 0
        for _, val in pairs(v) do
            n = n + 1
            if n > 25 then break end
            if budget.n > budget.max then break end
            scanValue(val, depth + 1, visited, budget, source)
        end
        return
    end
    if t == "function" and depth < 1 then
        if visited[v] then return end
        visited[v] = true
        for _, val in ipairs(getFnUpvaluesLight(v)) do
            scanValue(val, depth + 1, visited, budget, source)
        end
    end
end

local function collectGuiButtons()
    local prio, vis, hid = {}, {}, {}
    local KWS = {"paint","color","colour","warna","skin","livery","wrap","custom","styling","garage"}
    local seen = 0
    for _, d in ipairs(pg:GetDescendants()) do
        seen = seen + 1
        if seen > 4000 then break end
        if d:IsA("GuiButton") and not isDescendantOf(d, CTX.gui) then
            local shown = false
            pcall(function() shown = d.Visible and isShown(d) end)
            local txt = ""
            pcall(function()
                if d:IsA("TextButton") then txt = string.lower(d.Text) end
            end)
            local nm = string.lower(d.Name)
            local kwHit = false
            for _, w in ipairs(KWS) do
                if string.find(txt, w, 1, true) or string.find(nm, w, 1, true) then
                    kwHit = true
                    break
                end
            end
            if kwHit then
                if #prio < 120 then table.insert(prio, d) end
            elseif shown then
                if #vis < 120 then table.insert(vis, d) end
            else
                if #hid < 60 then table.insert(hid, d) end
            end
        end
    end
    local out = {}
    for _, d in ipairs(prio) do table.insert(out, d) end
    for _, d in ipairs(vis) do table.insert(out, d) end
    for _, d in ipairs(hid) do table.insert(out, d) end
    return out
end

local function scanPassBody(reason)
    local budget = { n = 0, max = 3500 }

    -- 1) indeks remote (sekali, chunked)
    if not remoteIndexBuilt then
        remoteIndexBuilt = true
        local roots = { game:GetService("ReplicatedStorage"), game:GetService("ReplicatedFirst") }
        for ri, root in ipairs(roots) do
            local list = {}
            local ok = pcall(function() list = root:GetDescendants() end)
            if ok then
                local c = 0
                for _, d in ipairs(list) do
                    c = c + 1
                    if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("UnreliableRemoteEvent") then
                        indexRemote(d)
                        local full = d:GetFullName():lower()
                        if not isBlack(full) then
                            for _, w in ipairs(PAINT_KW) do
                                if string.find(full, w, 1, true) then
                                    addCandidate(d, (ri == 1) and "rs" or "rf")
                                    break
                                end
                            end
                        end
                    end
                    if c % 200 == 0 then
                        if CTX.stop then return end
                        task.wait()
                    end
                end
            end
        end
        local bike0 = getBike()
        if bike0 then
            local c = 0
            for _, d in ipairs(bike0:GetDescendants()) do
                c = c + 1
                if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("UnreliableRemoteEvent") then
                    indexRemote(d)
                    addCandidate(d, "bike", 100)
                end
                if c % 60 == 0 then
                    if CTX.stop then return end
                    task.wait()
                end
            end
        end
    end

    -- 2) scan koneksi tombol GUI (incremental)
    local btns = collectGuiButtons()
    local processed = 0
    for _, d in ipairs(btns) do
        processed = processed + 1
        if processed > 200 or budget.n > budget.max then break end
        local signals = { "MouseButton1Click", "Activated", "MouseButton1Down", "MouseButton1Up" }
        for _, sn in ipairs(signals) do
            local sig = nil
            pcall(function() sig = d[sn] end)
            if sig then
                local conns = getConnectionsSafe(sig)
                for _, conn in ipairs(conns) do
                    local fn = nil
                    pcall(function() fn = conn.Function end)
                    if not fn then pcall(function() fn = conn.func end) end
                    if not fn then pcall(function() fn = conn.Callback end) end
                    if type(fn) == "function" then
                        local visited = setmetatable({}, { __mode = "k" })
                        scanValue(fn, 0, visited, budget, "gui")
                    end
                end
            end
        end
        if processed % 10 == 0 then
            if CTX.stop then return end
            task.wait()
        end
    end
    if reason then
        pcall(print, ("[RGBSYNC] scan pass (%s) done: cand %d"):format(reason, #candidates))
    end
end

local scanRunning = false
local scanWanted = false
local lastPassEnd = 0

local function startScanPass(reason)
    if scanRunning then scanWanted = true; return end
    scanRunning = true
    scanWanted = false
    state.scanning = true
    state.scanReason = reason or "loop"
    task.spawn(function()
        local ok, err = pcall(scanPassBody, reason)
        if not ok then pcall(print, "[RGBSYNC] scan err: " .. tostring(err)) end
        scanRunning = false
        state.scanning = false
        lastPassEnd = os.clock()
    end)
end

local function requestScan(reason)
    scanWanted = true
    state.scanReason = reason or "loop"
end

-- ===================== template argumen remote =====================

local TEMPLATES = {
    { "COL" },
    { "paint", "COL" },
    { "color", "COL" },
    { "BIKE", "COL" },
    { "setcolor", "COL" },
    { "COLHEX" },
    { "paint", "COLHEX" },
    { "color", "COLHEX" },
    { "BIKE", "paint", "COL" },
    { "BIKE", "color", "COL" },
}

local function buildArgs(tpl, col, bike, part)
    local out = {}
    for i, v in ipairs(tpl) do
        if v == "COL" then out[i] = col
        elseif v == "COLHEX" then out[i] = hexOf(col)
        elseif v == "BIKE" then out[i] = bike
        elseif v == "PART" then out[i] = part
        else out[i] = v end
    end
    return out
end

local function testBikeColor(col, tol)
    local bike = getBike()
    if not bike then return false end
    local items = collectParts(bike)
    if #items == 0 then return false end
    local match, total = 0, 0
    for _, e in ipairs(items) do
        local p = e.p
        if p and p.Parent then
            total = total + 1
            local c = p.Color
            if math.abs(c.R - col.R) <= tol and math.abs(c.G - col.G) <= tol
               and math.abs(c.B - col.B) <= tol then
                match = match + 1
            end
        end
        for _, sa in ipairs(e.sa) do
            if sa and sa.Parent then
                total = total + 1
                local c = sa.Color
                if math.abs(c.R - col.R) <= tol and math.abs(c.G - col.G) <= tol
                   and math.abs(c.B - col.B) <= tol then
                    match = match + 1
                end
            end
        end
    end
    if total == 0 then return false end
    return match >= math.max(1, math.floor(total * 0.4))
end

local function verifyCandidate(c, testCol, maxTpl)
    if not c or not c.remote or not c.remote.Parent then return nil end
    local bike = getBike()
    local items = bike and collectParts(bike)
    local part = items and items[1] and items[1].p or nil
    for i, tpl in ipairs(TEMPLATES) do
        if maxTpl and i > maxTpl then break end
        if CTX.stop then break end
        local args = buildArgs(tpl, testCol, bike, part)
        state.replaying = true
        pcall(function()
            if c.remote:IsA("RemoteFunction") then
                c.remote:InvokeServer(table.unpack(args, 1, #args))
            else
                c.remote:FireServer(table.unpack(args, 1, #args))
            end
        end)
        task.wait(0.3)
        state.replaying = false
        if testBikeColor(testCol, 0.1) then
            return tpl
        end
    end
    return nil
end

local function markCaptured(c, tpl)
    state.captured = { remote = c.remote, name = c.name,
                       shortName = c.shortName or c.remote.Name, tpl = tpl }
    state.remoteName = c.name
    state.capturing = false
    state.localOn = true
    state.sync = true
    state.captureChanged = false
    pcall(print, ("[RGBSYNC] CAPTURED %s tpl=%s"):format(c.name, table.concat(tpl, ",")))
end

local function autoVerify()
    if state.captureTrying then return end
    if #candidates == 0 then return end
    state.captureTrying = true
    task.spawn(function()
        local testCol = Color3.fromRGB(255, 0, 255)
        local list = {}
        for i, c in ipairs(candidates) do
            if i > 2 then break end
            table.insert(list, c)
        end
        for _, c in ipairs(list) do
            if CTX.stop then break end
            local tpl = verifyCandidate(c, testCol, 4)
            if tpl then
                markCaptured(c, tpl)
                break
            end
        end
        state.captureTrying = false
    end)
end

local function manualTry()
    if #candidates == 0 then
        requestScan("manual")
        if stt then stt.Text = "CAPT: scan..." end
        return
    end
    if state.candIdx > #candidates then state.candIdx = 1 end
    local c = candidates[state.candIdx]
    state.captureTrying = true
    task.spawn(function()
        local tpl = verifyCandidate(c, Color3.fromRGB(0, 255, 0), nil)
        if tpl then
            markCaptured(c, tpl)
        else
            if stt then stt.Text = ("TRY gagal: %s"):format(c.shortName) end
            pcall(print, ("[RGBSYNC] try gagal %s"):format(c.name))
        end
        state.captureTrying = false
    end)
end

local function fireCaptured(col)
    local c = state.captured
    if not c then return false end
    if not c.remote or not c.remote.Parent then return false end
    local bike = getBike()
    local items = bike and collectParts(bike)
    local part = items and items[1] and items[1].p or nil
    local args = buildArgs(c.tpl, col, bike, part)
    state.replaying = true
    local ok = pcall(function()
        if c.remote:IsA("RemoteFunction") then
            c.remote:InvokeServer(table.unpack(args, 1, #args))
        else
            c.remote:FireServer(table.unpack(args, 1, #args))
        end
    end)
    state.replaying = false
    return ok
end

-- ===================== deteksi perubahan warna motor =====================

local watchedParts = setmetatable({}, { __mode = "k" })

local function onBikeColorChanged()
    if CTX.stop then return end
    if not state.capturing then return end
    if state.replaying then return end
    state.captureChanged = true
    state.capChangeT = os.clock()
    requestScan("colorchg")
end

local function watchBike()
    local bike = getBike()
    if not bike then return end
    for _, d in ipairs(bike:GetDescendants()) do
        if (d:IsA("BasePart") or d:IsA("SurfaceAppearance")) and not watchedParts[d] then
            watchedParts[d] = true
            local ok, conn = pcall(function()
                return d:GetPropertyChangedSignal("Color"):Connect(onBikeColorChanged)
            end)
            if ok and conn then table.insert(CTX.conns, conn) end
        end
    end
end

-- ===================== GUI =====================

local swatch, stt

local function shortName(full)
    local s = full or "-"
    local i = string.find(s, ".", 1, true)
    while i do
        s = string.sub(s, i + 1)
        i = string.find(s, ".", 1, true)
    end
    if #s > 24 then s = string.sub(s, #s - 23) end
    return s
end

local function upd()
    local col = state.col or Color3.new(1, 1, 1)
    if swatch then swatch.BackgroundColor3 = col end
    local head
    if state.capturing then
        local n = #candidates
        head = ("CAPT %s%s | cand %d/%d | %s"):format(
            state.captureChanged and "CHG " or "WAIT ",
            state.scanning and "SCAN" or "",
            math.min(state.candIdx, math.max(1, n)), n,
            shortName(state.remoteName))
    else
        head = ("%s%s | %dp | h%.2f | %s | rem:%s"):format(
            state.localOn and "LCL " or "",
            state.sync and "SYNC " or "",
            state.parts or 0, state.hue, hexOf(col), shortName(state.remoteName))
    end
    if stt then
        stt.Text = head
        stt.TextColor3 = state.sync and Color3.fromRGB(100, 210, 255)
            or state.capturing and Color3.fromRGB(255, 210, 90)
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
fr.Size = UDim2.new(0, 240, 0, 114)
fr.Position = UDim2.new(1, -252, 0, 196)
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
stt.Size = UDim2.new(1, -12, 0, 18)
stt.Position = UDim2.new(0, 6, 0, 90)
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
swatch.Size = UDim2.new(0, 24, 0, 24)
swatch.Position = UDim2.new(0, 142, 0, 60)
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

local btnLcl, btnCapt, btnSync, btnSpd, btnRate, btnFlt, btnNext, btnTry

btnLcl = mk("LCL OFF", 26, 54, Color3.fromRGB(45, 45, 50), function()
    state.localOn = not state.localOn
    if state.localOn and state.capturing then
        state.capturing = false
        if btnCapt then
            btnCapt.Text = "CAPT"
            btnCapt.BackgroundColor3 = Color3.fromRGB(45, 45, 70)
        end
    end
    btnLcl.Text = state.localOn and "LCL ON" or "LCL OFF"
    btnLcl.BackgroundColor3 = state.localOn and Color3.fromRGB(35, 120, 60)
        or Color3.fromRGB(45, 45, 50)
    if not state.localOn then
        renderItems, renderColor = nil, nil
        restoreAll()
    end
    upd()
end, 4)

btnCapt = mk("CAPT ON", 84, 64, Color3.fromRGB(40, 90, 160), function()
    if state.capturing then
        state.capturing = false
        btnCapt.Text = "CAPT"
        btnCapt.BackgroundColor3 = Color3.fromRGB(45, 45, 70)
        if stt then stt.Text = "CAPT off" end
    else
        state.capturing = true
        state.localOn = false
        state.sync = false
        state.remoteName = "-"
        state.captureChanged = false
        state.captureStart = os.clock()
        clearCandidates()
        restoreAll()
        renderItems, renderColor = nil, nil
        btnLcl.Text = "LCL OFF"
        btnLcl.BackgroundColor3 = Color3.fromRGB(45, 45, 50)
        btnSync.Text = "SYNC OFF"
        btnSync.BackgroundColor3 = Color3.fromRGB(45, 45, 50)
        btnCapt.Text = "CAPT ON"
        btnCapt.BackgroundColor3 = Color3.fromRGB(40, 90, 160)
        watchBike()
        requestScan("arm")
        if stt then stt.Text = "CAPT: ganti warna di menu..." end
        pcall(print, "[RGBSYNC] CAPT armed — ganti warna di menu motor sekali")
    end
    upd()
end, 4)

btnSync = mk("SYNC OFF", 152, 50, Color3.fromRGB(45, 45, 50), function()
    if not state.sync and not state.captured then
        if stt then stt.Text = "belum captured" end
        return
    end
    state.sync = not state.sync
    btnSync.Text = state.sync and "SYNC ON" or "SYNC OFF"
    btnSync.BackgroundColor3 = state.sync and Color3.fromRGB(40, 90, 160)
        or Color3.fromRGB(45, 45, 50)
    upd()
end, 4)

mk("X", 206, 22, Color3.fromRGB(70, 35, 35), function()
    state.localOn = false
    state.sync = false
    state.capturing = false
    CTX.stop = true
    renderItems, renderColor = nil, nil
    restoreAll()
    pcall(RunService.UnbindFromRenderStep, "RGB_BIKE_PAINT")
    gui:Destroy()
end, 4)

btnSpd = mk(("SPD %.2f"):format(curSpeed()), 26, 58, Color3.fromRGB(45, 45, 70), function()
    speedIdx = speedIdx % #SPEEDS + 1
    btnSpd.Text = ("SPD %.2f"):format(curSpeed())
end, 32)

btnRate = mk(("RATE %.2f"):format(curRate()), 88, 62, Color3.fromRGB(45, 45, 70), function()
    rateIdx = rateIdx % #RATES + 1
    btnRate.Text = ("RATE %.2f"):format(curRate())
end, 32)

btnFlt = mk("FLT ON", 154, 60, Color3.fromRGB(45, 45, 70), function()
    state.filter = not state.filter
    btnFlt.Text = state.filter and "FLT ON" or "FLT OFF"
    btnFlt.BackgroundColor3 = state.filter and Color3.fromRGB(45, 45, 70)
        or Color3.fromRGB(70, 45, 45)
    scanDirty = true
end, 32)

btnNext = mk("NEXT", 26, 52, Color3.fromRGB(45, 45, 70), function()
    if #candidates == 0 then
        requestScan("manual")
        if stt then stt.Text = "CAPT: scan..." end
        return
    end
    state.candIdx = state.candIdx % #candidates + 1
    local c = candidates[state.candIdx]
    if stt then stt.Text = ("cand %d/%d: %s (%d)"):format(state.candIdx, #candidates, c.shortName, c.score) end
    pcall(print, ("[RGBSYNC] next cand %d/%d: %s score=%d"):format(state.candIdx, #candidates, c.name, c.score))
end, 60)

btnTry = mk("TRY", 82, 52, Color3.fromRGB(45, 45, 90), function()
    manualTry()
end, 60)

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

watchBike()
requestScan("init")

task.spawn(function()
    local lastT = os.clock()
    local lastScan = 0
    local lastUpd = 0
    local lastFire = 0
    local lastWatch = 0
    local lastPeriodic = 0
    local bike, items = nil, nil

    while not CTX.stop do
        local now = os.clock()
        local dt = now - lastT
        lastT = now
        if dt < 0 then dt = 0 elseif dt > 0.25 then dt = 0.25 end

        if state.capturing then
            if now - lastWatch > 0.5 then
                lastWatch = now
                watchBike()
            end
            if now - lastPeriodic > 2.5 then
                lastPeriodic = now
                requestScan("periodic")
            end
            if scanWanted and not scanRunning and (now - lastPassEnd > 0.4) then
                startScanPass(state.scanReason or "loop")
            end
            if not state.captureTrying and #candidates > 0 then
                local ready = false
                if state.captureChanged and (now - state.capChangeT > 0.35) then
                    ready = true
                elseif now - state.captureStart > 6 then
                    ready = true
                end
                if ready then
                    autoVerify()
                end
            end
        end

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

        if state.sync and state.captured and (now - lastFire >= curRate()) then
            lastFire = now
            fireCaptured(state.col)
        end

        if now - lastUpd > 0.1 then
            lastUpd = now
            upd()
        end

        task.wait(0.02)
    end
end)

upd()
