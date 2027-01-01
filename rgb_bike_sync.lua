--!nonstrict
-- rgb_bike_sync_v6.lua — RGB motor + capture remote paint, maks 100 warna
-- Pakai:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/moonparadise/script-roblok/main/rgb_bike_sync_v6.lua?v=6"))()

warn("[RGBSYNC] v6 loading...")

local function __main()
    local Players           = game:GetService("Players")
    local RunService        = game:GetService("RunService")
    local UserInputService  = game:GetService("UserInputService")
    local CollectionService = game:GetService("CollectionService")

    local lp = Players.LocalPlayer
    local pg = lp:WaitForChild("PlayerGui")
    local genv = (type(getgenv) == "function" and getgenv()) or _G

    -- ===================== bersihkan instance lama =====================
    local old = genv.RGBBikeColor
    if type(old) == "table" then
        pcall(function() old.stop = true end)
        if type(old.conns) == "table" then
            for _, c in ipairs(old.conns) do pcall(function() c:Disconnect() end) end
        end
        if old.gui and old.gui.Parent then pcall(function() old.gui:Destroy() end) end
    end
    for _, nm in ipairs({"RGBBikeGUI", "RGBDiagGUI"}) do
        local g = pg:FindFirstChild(nm)
        if g then pcall(function() g:Destroy() end) end
    end

    local CTX = { stop = false, conns = {}, gui = nil }
    genv.RGBBikeColor = CTX

    -- ===================== forward declarations =====================
    local stt, swatch
    local upd
    local watchedParts = setmetatable({}, { __mode = "k" })
    local lastViewportT = 0

    -- ===================== konfigurasi =====================
    local SPEEDS = { 0.15, 0.3, 0.5, 0.8, 1.2 }
    local RATES  = { 0.05, 0.1, 0.15, 0.25, 0.5 }
    local speedIdx, rateIdx = 3, 4
    local MAX_FIRES = 100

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
        changeKind = nil,
        applyAt = 0,
        captureStart = os.clock(),
        capChangeT = 0,
        captureTrying = false,
        replaying = false,
        scanDirty = true,
        candIdx = 1,
        scanning = false,
        scanReason = "init",
        fires = 0,
        verifyCount = 0,
        lastVerifyT = 0,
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

    local MENU_KW = {
        "apply","paint","color","colour","warna","body","rim","buy","beli","pakai",
        "confirm","purchase","custom","livery","skin","style","wrap","garage","reset",
        "exit","back","front rim","rear rim",
    }
    local PAINT_KW = {
        "paint","color","colour","skin","livery","wrap","custom","style","appearance",
        "garage","apply","update","change","body","fairing","styling","warna",
    }
    local BIKE_KW = { "bike","vehicle","motor","moto","car","ride","kendaraan","helmet" }
    local BLACK = {
        "admin","staff","ban","kick","announce","tutorial","freecam",
        "nametag","gauge","ragdoll","tyre","damper","gasstation","dyno","auction",
        "exhaust","catalog","equip","preview","cancel","snowball","avalanche","countdown",
        "intro","xmas","logan","abuse","panel","warp","teleport","bikestands","backfire",
        "showown","freecamfocus","giver","serial","cash","restart","npc",
    }
    local SRC_SCORE = { gui_apply = 260, gui = 120, bike = 100, near = 80, rs = 10, rf = 20 }

    -- ===================== util =====================
    local function curSpeed() return SPEEDS[speedIdx] end
    local function curRate()  return RATES[rateIdx] end

    local function hexOf(col)
        local r = math.floor(col.R * 255 + 0.5)
        local g = math.floor(col.G * 255 + 0.5)
        local b = math.floor(col.B * 255 + 0.5)
        return string.format("#%02X%02X%02X", r, g, b)
    end

    local function getCash()
        local ls = lp:FindFirstChild("leaderstats")
        if ls then
            local c = ls:FindFirstChild("Cash") or ls:FindFirstChild("Money")
            if c and (c:IsA("IntValue") or c:IsA("NumberValue")) then return c.Value end
        end
        return nil
    end

    local function isDescendantOf(inst, ancestor)
        if not ancestor then return false end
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

    local function rawButtonText(inst)
        local parts = {}
        if inst:IsA("TextButton") and inst.Text ~= "" then table.insert(parts, inst.Text) end
        for _, ch in ipairs(inst:GetDescendants()) do
            if ch:IsA("TextLabel") and ch.Text ~= "" then table.insert(parts, ch.Text) end
        end
        return table.concat(parts, " ")
    end

    local function menuText(btn)
        local t = ""
        pcall(function() t = rawButtonText(btn) end)
        return string.lower((t or "") .. " " .. btn.Name)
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
        if bike then
            for _, d in ipairs(bike:GetDescendants()) do
                if paintable(d) then add(d) end
            end
        end
        if #out == 0 then
            for part in pairs(watchedParts) do
                if part and part.Parent and part:IsA("BasePart") and paintable(part) then
                    add(part)
                    if #out >= 80 then break end
                end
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

    local function sortCandidates()
        table.sort(candidates, function(a, b)
            if a.score == b.score then
                return (a.name or "") < (b.name or "")
            end
            return a.score > b.score
        end)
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
        local base = string.match(source or "", "^[^/]+") or ""
        score = score + (SRC_SCORE[base] or 0)
        return score
    end

    local function addCandidate(remote, source, scoreOverride)
        if not remote or not remote.Parent then return end
        if not (remote:IsA("RemoteEvent") or remote:IsA("RemoteFunction")
            or remote:IsA("UnreliableRemoteEvent")) then return end
        local sc = scoreOverride or scoreRemote(remote, source)
        if sc < 0 then return end
        local base = string.match(source or "", "^[^/]+") or ""
        local existing = candidateMap[remote]
        if existing then
            if sc > existing.score then
                existing.score = sc
                existing.source = source
                existing.sourceBase = base
                sortCandidates()
            end
            return
        end
        local c = { remote = remote, name = remote:GetFullName(), shortName = remote.Name,
                    score = sc, source = source, sourceBase = base }
        candidateMap[remote] = c
        table.insert(candidates, c)
        sortCandidates()
        if candidateLogs < 25 then
            candidateLogs = candidateLogs + 1
            pcall(print, ("[RGBSYNC] cand +%d %s (%s)"):format(sc, c.name, source))
        end
    end

    -- ===================== indeks nama remote =====================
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

    -- ===================== util koneksi & scanValue =====================
    local ownFns = setmetatable({}, { __mode = "k" })

    local function getConnectionsSafe(sig)
        if type(getconnections) ~= "function" then return {} end
        local ok, cs = pcall(getconnections, sig)
        if ok and type(cs) == "table" then return cs end
        return {}
    end

    local function connFn(conn)
        local fn = nil
        pcall(function() fn = conn.Function end)
        if not fn then pcall(function() fn = conn.func end) end
        if not fn then pcall(function() fn = conn.Callback end) end
        if not fn then pcall(function() fn = conn[1] end) end
        if type(fn) == "function" then return fn end
        return nil
    end

    local function getFnUpvaluesLight(fn)
        local out = {}
        if type(getupvalues) == "function" then
            local ok, ups = pcall(getupvalues, fn)
            if ok and type(ups) == "table" then
                for i = 1, math.min(#ups, 60) do out[#out + 1] = ups[i] end
                return out
            end
        end
        if debug and debug.getupvalue then
            for i = 1, 60 do
                local ok, name, v = pcall(debug.getupvalue, fn, i)
                if not ok or name == nil then break end
                out[#out + 1] = v
            end
        end
        return out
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
        if t == "table" and depth < 3 then
            if visited[v] then return end
            visited[v] = true
            local n = 0
            for _, val in pairs(v) do
                n = n + 1
                if n > 40 then break end
                if budget.n > budget.max then break end
                scanValue(val, depth + 1, visited, budget, source)
            end
            return
        end
        if t == "function" and depth < 3 then
            if visited[v] then return end
            visited[v] = true
            for _, val in ipairs(getFnUpvaluesLight(v)) do
                if budget.n > budget.max then break end
                scanValue(val, depth + 1, visited, budget, source)
            end
        end
    end

    -- ===================== scan chunked =====================
    local function buildRemoteIndex()
        remoteIndexBuilt = true
        local roots = { game:GetService("ReplicatedStorage"), game:GetService("ReplicatedFirst") }
        for ri, root in ipairs(roots) do
            local list = {}
            pcall(function() list = root:GetDescendants() end)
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

    local function scanButtonConns(btn, budget, visited, source)
        for _, sn in ipairs({"MouseButton1Click","Activated","MouseButton1Down","MouseButton1Up"}) do
            local sig = nil
            pcall(function() sig = btn[sn] end)
            if sig then
                local conns = getConnectionsSafe(sig)
                for _, conn in ipairs(conns) do
                    local fn = connFn(conn)
                    if type(fn) == "function" and not ownFns[fn] then
                        scanValue(fn, 0, visited, budget, source)
                    end
                end
            end
        end
    end

    local function deepScanButton(btn, source, budgetMax)
        local budget = { n = 0, max = budgetMax or 6000 }
        local visited = setmetatable({}, { __mode = "k" })
        scanButtonConns(btn, budget, visited, source)
        pcall(print, ("[RGBSYNC] deepScanButton %s -> cand %d"):format(menuText(btn), #candidates))
    end

    local deepSignals = { "MouseButton1Click","Activated","MouseButton1Down","MouseButton1Up",
                          "InputBegan","InputChanged" }

    local function deepScanVisibleGui(source, budgetMax)
        local budget = { n = 0, max = budgetMax or 6000 }
        local visited = setmetatable({}, { __mode = "k" })
        local n = 0
        for _, d in ipairs(pg:GetDescendants()) do
            n = n + 1
            if n > 3000 then break end
            if (d:IsA("GuiButton") or d:IsA("GuiObject")) and not isDescendantOf(d, CTX.gui) then
                local shown = false
                pcall(function() shown = d.Visible and isShown(d) end)
                if shown then
                    for _, sn in ipairs(deepSignals) do
                        local sig = nil
                        pcall(function() sig = d[sn] end)
                        if sig then
                            local conns = getConnectionsSafe(sig)
                            for _, conn in ipairs(conns) do
                                local fn = connFn(conn)
                                if type(fn) == "function" and not ownFns[fn] then
                                    scanValue(fn, 0, visited, budget, source)
                                end
                            end
                        end
                    end
                end
            end
            if n % 20 == 0 then
                if CTX.stop then return end
                task.wait()
            end
            if budget.n > budget.max then break end
        end
    end

    local function collectMenuButtons()
        local out = {}
        local n = 0
        for _, d in ipairs(pg:GetDescendants()) do
            n = n + 1
            if n > 3000 then break end
            if d:IsA("GuiButton") and not isDescendantOf(d, CTX.gui) then
                local txt = menuText(d)
                local hit = false
                for _, w in ipairs(MENU_KW) do
                    if string.find(txt, w, 1, true) then hit = true; break end
                end
                if hit then
                    table.insert(out, d)
                    if #out >= 80 then break end
                end
            end
        end
        return out
    end

    local function scanPassBody(reason)
        if not remoteIndexBuilt then buildRemoteIndex() end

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

        local budget = { n = 0, max = 4000 }
        local visited = setmetatable({}, { __mode = "k" })
        local btns = collectMenuButtons()
        for i, d in ipairs(btns) do
            if i > 40 then break end
            scanButtonConns(d, budget, visited, "gui")
            if i % 5 == 0 then
                if CTX.stop then return end
                task.wait()
            end
            if budget.n > budget.max then break end
        end

        if reason == "apply" or reason == "colorchg" or reason == "manual" or reason == "menu" then
            deepScanVisibleGui("gui", 6000)
        end
        pcall(print, ("[RGBSYNC] scan (%s) cand %d"):format(reason or "?", #candidates))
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

    -- ===================== template & verifikasi =====================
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

    local function collectTestParts()
        local out = {}
        local seen = 0
        for part in pairs(watchedParts) do
            if seen >= 300 then break end
            if part and part.Parent and (part:IsA("BasePart") or part:IsA("SurfaceAppearance")) then
                out[#out + 1] = part
                seen = seen + 1
            end
        end
        local bike = getBike()
        if bike then
            for _, d in ipairs(bike:GetDescendants()) do
                if seen >= 400 then break end
                if d:IsA("BasePart") or d:IsA("SurfaceAppearance") then
                    out[#out + 1] = d
                    seen = seen + 1
                end
            end
        end
        return out
    end

    local function testBikeColor(col, tol)
        local parts = collectTestParts()
        if #parts == 0 then return false end
        local match, total = 0, 0
        for _, p in ipairs(parts) do
            if p and p.Parent then
                total = total + 1
                local c = p.Color
                if math.abs(c.R - col.R) <= tol and math.abs(c.G - col.G) <= tol
                   and math.abs(c.B - col.B) <= tol then
                    match = match + 1
                end
            end
        end
        if total == 0 then return false end
        return match >= math.max(1, math.floor(total * 0.3))
    end

    local function verifyCandidate(c, testCol, maxTpl)
        if not c or not c.remote or not c.remote.Parent then return nil, nil, nil end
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
            task.wait(0.35)
            state.replaying = false
            if testBikeColor(testCol, 0.1) then
                return tpl, bike, part
            end
        end
        return nil, bike, part
    end

    -- ===================== tombol & state helper =====================
    local btnLcl, btnCapt, btnSync, btnSpd, btnRate, btnFlt, btnNext, btnTry, btnDiag

    local function syncButtons()
        if btnLcl then
            btnLcl.Text = state.localOn and "LCL ON" or "LCL OFF"
            btnLcl.BackgroundColor3 = state.localOn and Color3.fromRGB(35, 120, 60)
                or Color3.fromRGB(45, 45, 50)
        end
        if btnCapt then
            btnCapt.Text = state.capturing and "CAPT ON" or "CAPT"
            btnCapt.BackgroundColor3 = state.capturing and Color3.fromRGB(40, 90, 160)
                or Color3.fromRGB(45, 45, 70)
        end
        if btnSync then
            if state.sync then
                btnSync.Text = ("SYNC %d/%d"):format(state.fires, MAX_FIRES)
                btnSync.BackgroundColor3 = Color3.fromRGB(40, 90, 160)
            else
                btnSync.Text = "SYNC OFF"
                btnSync.BackgroundColor3 = Color3.fromRGB(45, 45, 50)
            end
        end
    end

    local function markCaptured(c, tpl, bikeUsed, partUsed)
        state.captured = { remote = c.remote, name = c.name,
                           shortName = c.shortName or c.remote.Name, tpl = tpl,
                           bike = bikeUsed, part = partUsed }
        state.remoteName = c.name
        state.capturing = false
        state.localOn = true
        state.sync = true
        state.fires = 0
        state.captureChanged = false
        state.applyAt = 0
        syncButtons()
        pcall(print, ("[RGBSYNC] CAPTURED %s tpl=%s (batch 0/%d)"):format(
            c.name, table.concat(tpl, ","), MAX_FIRES))
        if upd then pcall(upd) end
    end

    local function autoVerify()
        if state.captureTrying then return end
        if #candidates == 0 then return end
        if state.verifyCount >= 3 then return end
        state.captureTrying = true
        state.verifyCount = state.verifyCount + 1
        state.lastVerifyT = os.clock()
        task.spawn(function()
            local testCol = Color3.fromRGB(255, 0, 255)
            local list = {}
            for i, c in ipairs(candidates) do
                if i > 2 then break end
                list[#list + 1] = c
            end
            for _, c in ipairs(list) do
                if CTX.stop then break end
                local tpl, b, p = verifyCandidate(c, testCol,
                    (c.sourceBase == "gui_apply") and 4 or 3)
                if tpl then
                    markCaptured(c, tpl, b, p)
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
            local tpl, b, p = verifyCandidate(c, Color3.fromRGB(0, 255, 0), nil)
            if tpl then
                markCaptured(c, tpl, b, p)
            else
                if stt then stt.Text = ("TRY gagal: %s"):format(c.shortName) end
                pcall(print, ("[RGBSYNC] try gagal %s"):format(c.name))
            end
            state.captureTrying = false
        end)
    end

    local function fireCaptured(col)
        local c = state.captured
        if not c or not c.remote or not c.remote.Parent then return false end
        local bike = c.bike
        if not bike or not bike.Parent then bike = getBike() end
        local part = c.part
        if not part or not part.Parent then part = nil end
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

    -- ===================== pantau perubahan warna =====================
    local function onBikeColorChanged()
        if CTX.stop then return end
        if not state.capturing then return end
        if state.replaying then return end
        state.captureChanged = true
        if not (state.applyAt > 0 and (os.clock() - state.applyAt) < 6) then
            state.changeKind = "color"
        end
        state.capChangeT = os.clock()
        state.verifyCount = 0
        requestScan("colorchg")
    end

    local function watchPart(d)
        if watchedParts[d] then return end
        if not (d:IsA("BasePart") or d:IsA("SurfaceAppearance")) then return end
        if d:IsA("BasePart") and lp.Character and d:IsDescendantOf(lp.Character) then return end
        local ok, conn = pcall(function()
            return d:GetPropertyChangedSignal("Color"):Connect(onBikeColorChanged)
        end)
        if ok and conn then
            watchedParts[d] = conn
            table.insert(CTX.conns, conn)
        end
    end

    local function watchBike()
        local bike = getBike()
        if not bike then return end
        for _, d in ipairs(bike:GetDescendants()) do
            if d:IsA("BasePart") or d:IsA("SurfaceAppearance") then watchPart(d) end
        end
    end

    local function watchViewports()
        local n = 0
        for _, d in ipairs(pg:GetDescendants()) do
            n = n + 1
            if n > 4000 then break end
            if d:IsA("ViewportFrame") then
                local wm = d:FindFirstChildWhichIsA("WorldModel", true)
                if wm then
                    for _, x in ipairs(wm:GetDescendants()) do
                        if x:IsA("BasePart") or x:IsA("SurfaceAppearance") then watchPart(x) end
                    end
                end
            end
        end
    end

    local function watchNearby()
        if not state.capturing then return end
        local c = lp.Character
        local root = c and c:FindFirstChild("HumanoidRootPart")
        if not root then return end
        local pos = root.Position

        for p, conn in pairs(watchedParts) do
            local remove = false
            if not p or not p.Parent then remove = true
            elseif p:IsA("BasePart") then
                local ok, d = pcall(function() return (p.Position - pos).Magnitude end)
                if ok and d and d > 90 then remove = true end
            end
            if remove then
                pcall(function() if conn and conn.Disconnect then conn:Disconnect() end end)
                watchedParts[p] = nil
            end
        end

        local parts
        local ok = pcall(function() parts = workspace:GetPartBoundsInRadius(pos, 45) end)
        if ok and parts then
            local n = 0
            for _, p in ipairs(parts) do
                n = n + 1
                if n > 400 then break end
                if p and p.Parent and not (c and p:IsDescendantOf(c)) then
                    watchPart(p)
                    for _, ch in ipairs(p:GetChildren()) do
                        if ch:IsA("SurfaceAppearance") then watchPart(ch) end
                    end
                end
            end
        end

        local now = os.clock()
        if now - lastViewportT > 2 then
            lastViewportT = now
            pcall(watchViewports)
        end
    end

    -- ===================== hook tombol menu =====================
    local hookedMenu = setmetatable({}, { __mode = "k" })
    local lastBtnClick = { btn = nil, t = 0 }

    local function onMenuButton(btn)
        if CTX.stop then return end
        local now = os.clock()
        if lastBtnClick.btn == btn and now - lastBtnClick.t < 0.15 then return end
        lastBtnClick.btn = btn
        lastBtnClick.t = now
        local txt = menuText(btn)
        local isApply = string.find(txt, "apply", 1, true)
            or string.find(txt, "buy", 1, true)
            or string.find(txt, "confirm", 1, true)
            or string.find(txt, "purchase", 1, true)
            or string.find(txt, "beli", 1, true)
            or string.find(txt, "pakai", 1, true)
        pcall(print, "[RGBSYNC] menu btn: " .. txt)
        if state.capturing then
            if isApply then
                state.captureChanged = true
                state.changeKind = "apply"
                state.applyAt = os.clock()
                state.capChangeT = os.clock()
                state.verifyCount = 0
                task.spawn(function()
                    task.wait(0.12)
                    deepScanButton(btn, "gui_apply", 6000)
                    state.verifyCount = 0
                    state.capChangeT = os.clock()
                    requestScan("apply")
                end)
            else
                task.spawn(function()
                    task.wait(0.05)
                    deepScanButton(btn, "gui", 3000)
                    requestScan("menu")
                end)
            end
        end
    end

    local function hookMenuButtons()
        local n = 0
        for _, d in ipairs(pg:GetDescendants()) do
            n = n + 1
            if n > 3000 then break end
            if d:IsA("GuiButton") and not isDescendantOf(d, CTX.gui) and not hookedMenu[d] then
                local txt = menuText(d)
                local hit = false
                for _, w in ipairs(MENU_KW) do
                    if string.find(txt, w, 1, true) then hit = true; break end
                end
                if hit then
                    hookedMenu[d] = true
                    local cb = function() onMenuButton(d) end
                    ownFns[cb] = true
                    pcall(function() d.MouseButton1Click:Connect(cb) end)
                    pcall(function() d.Activated:Connect(cb) end)
                end
            end
            if n % 100 == 0 then
                if CTX.stop then return end
                task.wait()
            end
        end
    end

    -- ===================== DIAG =====================
    local function diagText()
        local L = {}
        L[#L + 1] = ("place=%d  %s  rgb v6"):format(game.PlaceId, os.date("%H:%M:%S"))
        L[#L + 1] = ("cash=%s capturing=%s changed=%s kind=%s"):format(
            tostring(getCash()), tostring(state.capturing), tostring(state.captureChanged),
            tostring(state.changeKind))
        L[#L + 1] = ("fires=%d/%d local=%s sync=%s"):format(
            state.fires, MAX_FIRES, tostring(state.localOn), tostring(state.sync))
        L[#L + 1] = ("captured=%s tpl=%s"):format(
            state.captured and state.captured.name or "-",
            state.captured and table.concat(state.captured.tpl, ",") or "-")
        local wp, hm = 0, 0
        for _ in pairs(watchedParts) do wp = wp + 1 end
        for _ in pairs(hookedMenu) do hm = hm + 1 end
        L[#L + 1] = ("watchedParts=%d candidates=%d hookedMenu=%d"):format(wp, #candidates, hm)
        L[#L + 1] = "CANDS:"
        for i, c in ipairs(candidates) do
            if i > 15 then break end
            L[#L + 1] = ("  %d) %d %s [%s]"):format(i, c.score, c.name, c.source)
        end
        local mb = collectMenuButtons()
        local ts = {}
        for i, d in ipairs(mb) do
            if i > 15 then break end
            ts[#ts + 1] = menuText(d)
        end
        L[#L + 1] = "MENUBTN: " .. table.concat(ts, " | ")
        return table.concat(L, "\n")
    end

    local function showDiag(text, secs)
        secs = secs or 6
        pcall(print, "[RGBDIAG]\n" .. text)
        pcall(function() writefile("rgb_diag.txt", text) end)
        local oldD = pg:FindFirstChild("RGBDiagGUI")
        if oldD then oldD:Destroy() end
        local osg = Instance.new("ScreenGui")
        osg.Name = "RGBDiagGUI"
        osg.ResetOnSpawn = false
        osg.IgnoreGuiInset = true
        osg.DisplayOrder = 999
        osg.Parent = pg
        local ov = Instance.new("Frame", osg)
        ov.Size = UDim2.new(1, -20, 1, -20)
        ov.Position = UDim2.new(0, 10, 0, 10)
        ov.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        ov.BackgroundTransparency = 0.05
        local oc = Instance.new("UICorner", ov)
        oc.CornerRadius = UDim.new(0, 8)
        local osk = Instance.new("UIStroke", ov)
        osk.Color = Color3.fromRGB(0, 255, 150)
        osk.Transparency = 0.4
        osk.Thickness = 1
        local hdr = Instance.new("TextLabel", ov)
        hdr.Size = UDim2.new(1, -150, 0, 24)
        hdr.Position = UDim2.new(0, 8, 0, 6)
        hdr.BackgroundTransparency = 1
        hdr.Text = ("RGB DIAG — auto-close %ds — scroll / COPY"):format(secs)
        hdr.TextColor3 = Color3.fromRGB(0, 255, 150)
        hdr.TextSize = 14
        hdr.Font = Enum.Font.Code
        hdr.TextXAlignment = Enum.TextXAlignment.Left
        local close = Instance.new("TextButton", ov)
        close.Size = UDim2.new(0, 56, 0, 22)
        close.Position = UDim2.new(1, -64, 0, 8)
        close.BackgroundColor3 = Color3.fromRGB(70, 35, 35)
        close.Text = "CLOSE"
        close.TextColor3 = Color3.new(1, 1, 1)
        close.TextSize = 12
        close.Font = Enum.Font.GothamBold
        close.MouseButton1Click:Connect(function()
            pcall(function() if osg and osg.Parent then osg:Destroy() end end)
        end)
        local copy = Instance.new("TextButton", ov)
        copy.Size = UDim2.new(0, 56, 0, 22)
        copy.Position = UDim2.new(1, -126, 0, 8)
        copy.BackgroundColor3 = Color3.fromRGB(40, 90, 150)
        copy.Text = "COPY"
        copy.TextColor3 = Color3.new(1, 1, 1)
        copy.TextSize = 12
        copy.Font = Enum.Font.GothamBold
        copy.MouseButton1Click:Connect(function()
            local ok = pcall(function()
                if type(setclipboard) == "function" then setclipboard(text) end
            end)
            copy.Text = ok and "OK" or "NO"
            pcall(function() writefile("rgb_diag.txt", text) end)
        end)
        local sf = Instance.new("ScrollingFrame", ov)
        sf.Size = UDim2.new(1, -16, 1, -44)
        sf.Position = UDim2.new(0, 8, 0, 38)
        sf.BackgroundTransparency = 1
        sf.BorderSizePixel = 0
        sf.ScrollBarThickness = 8
        sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
        sf.CanvasSize = UDim2.new(0, 0, 0, 0)
        local lbl = Instance.new("TextLabel", sf)
        lbl.Size = UDim2.new(1, -10, 0, 0)
        lbl.AutomaticSize = Enum.AutomaticSize.Y
        lbl.BackgroundTransparency = 1
        lbl.Text = text
        lbl.TextColor3 = Color3.fromRGB(0, 255, 150)
        lbl.TextSize = 14
        lbl.Font = Enum.Font.Code
        lbl.TextWrapped = true
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.TextYAlignment = Enum.TextYAlignment.Top
        task.delay(secs, function()
            pcall(function() if osg and osg.Parent then osg:Destroy() end end)
        end)
    end

    -- ===================== GUI =====================
    local function shortName(full)
        local s = full or "-"
        local i = string.find(s, ".", 1, true)
        while i do
            s = string.sub(s, i + 1)
            i = string.find(s, ".", 1, true)
        end
        if #s > 22 then s = string.sub(s, #s - 21) end
        return s
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "RGBBikeGUI"
    gui.ResetOnSpawn = false
    gui.Parent = pg
    CTX.gui = gui

    local fr = Instance.new("Frame", gui)
    fr.Size = UDim2.new(0, 240, 0, 118)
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
    stt.Size = UDim2.new(1, -12, 0, 20)
    stt.Position = UDim2.new(0, 6, 0, 92)
    stt.BackgroundTransparency = 1
    stt.Text = "siap"
    stt.TextColor3 = Color3.fromRGB(0, 255, 150)
    stt.TextSize = 9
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
    swatch.Position = UDim2.new(0, 170, 0, 62)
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

    upd = function()
        local col = state.col or Color3.new(1, 1, 1)
        if swatch then swatch.BackgroundColor3 = col end
        local head
        if state.capturing then
            local n = #candidates
            head = ("CAPT %s%s | cand %d/%d | %s"):format(
                state.captureChanged and (state.changeKind == "apply" and "APPLY " or "CHG ") or "WAIT ",
                state.scanning and "SCAN" or "",
                math.min(state.candIdx, math.max(1, n)), n,
                shortName(state.remoteName))
        else
            head = ("L%d S%d %d/%d | %dp | h%.2f | %s | rem:%s"):format(
                state.localOn and 1 or 0,
                state.sync and 1 or 0,
                state.fires, MAX_FIRES,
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

    btnLcl = mk("LCL OFF", 26, 50, Color3.fromRGB(45, 45, 50), function()
        state.localOn = not state.localOn
        if state.localOn and state.capturing then
            state.capturing = false
        end
        if not state.localOn then
            renderItems, renderColor = nil, nil
            restoreAll()
        end
        syncButtons()
        upd()
    end, 4)

    btnCapt = mk("CAPT ON", 78, 58, Color3.fromRGB(40, 90, 160), function()
        if state.capturing then
            state.capturing = false
            if stt then stt.Text = "CAPT off" end
        else
            state.capturing = true
            state.localOn = false
            state.sync = false
            state.fires = 0
            state.applyAt = 0
            state.remoteName = "-"
            state.captureChanged = false
            state.changeKind = nil
            state.captureStart = os.clock()
            state.verifyCount = 0
            state.lastVerifyT = 0
            clearCandidates()
            restoreAll()
            renderItems, renderColor = nil, nil
            watchBike()
            requestScan("arm")
            pcall(print, "[RGBSYNC] CAPT armed — ganti warna di menu motor lalu tekan APPLY")
        end
        syncButtons()
        upd()
    end, 4)

    btnSync = mk("SYNC OFF", 138, 52, Color3.fromRGB(45, 45, 50), function()
        if not state.sync and not state.captured then
            if stt then stt.Text = "belum captured" end
            return
        end
        if not state.sync and state.captured and state.fires >= MAX_FIRES then
            state.fires = 0
            pcall(print, "[RGBSYNC] mulai batch baru 0/" .. MAX_FIRES)
        end
        state.sync = not state.sync
        syncButtons()
        upd()
    end, 4)

    mk("X", 192, 22, Color3.fromRGB(70, 35, 35), function()
        state.localOn = false
        state.sync = false
        state.capturing = false
        CTX.stop = true
        renderItems, renderColor = nil, nil
        restoreAll()
        pcall(RunService.UnbindFromRenderStep, "RGB_BIKE_PAINT")
        local dg2 = pg:FindFirstChild("RGBDiagGUI")
        if dg2 then dg2:Destroy() end
        gui:Destroy()
    end, 4)

    btnSpd = mk(("SPD %.2f"):format(curSpeed()), 26, 56, Color3.fromRGB(45, 45, 70), function()
        speedIdx = speedIdx % #SPEEDS + 1
        btnSpd.Text = ("SPD %.2f"):format(curSpeed())
    end, 32)

    btnRate = mk(("RATE %.2f"):format(curRate()), 84, 62, Color3.fromRGB(45, 45, 70), function()
        rateIdx = rateIdx % #RATES + 1
        btnRate.Text = ("RATE %.2f"):format(curRate())
    end, 32)

    btnFlt = mk("FLT ON", 148, 54, Color3.fromRGB(45, 45, 70), function()
        state.filter = not state.filter
        btnFlt.Text = state.filter and "FLT ON" or "FLT OFF"
        btnFlt.BackgroundColor3 = state.filter and Color3.fromRGB(45, 45, 70)
            or Color3.fromRGB(70, 45, 45)
        scanDirty = true
    end, 32)

    btnNext = mk("NEXT", 26, 46, Color3.fromRGB(45, 45, 70), function()
        if #candidates == 0 then
            requestScan("manual")
            if stt then stt.Text = "CAPT: scan..." end
            return
        end
        state.candIdx = state.candIdx % #candidates + 1
        local c = candidates[state.candIdx]
        if stt then stt.Text = ("cand %d/%d: %s (%d)"):format(state.candIdx, #candidates, c.shortName, c.score) end
        pcall(print, ("[RGBSYNC] next cand %d/%d: %s score=%d [%s]"):format(
            state.candIdx, #candidates, c.name, c.score, c.source))
    end, 60)

    btnTry = mk("TRY", 74, 42, Color3.fromRGB(45, 45, 90), function()
        manualTry()
    end, 60)

    btnDiag = mk("DIAG", 118, 46, Color3.fromRGB(45, 45, 90), function()
        local oldD = pg:FindFirstChild("RGBDiagGUI")
        if oldD then oldD:Destroy() end
        showDiag(diagText(), 6)
    end, 60)

    -- drag panel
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
        local lastHook = 0
        local lastPeriodic = 0
        local bike, items = nil, nil

        while not CTX.stop do
            local now = os.clock()
            local dt = now - lastT
            lastT = now
            if dt < 0 then dt = 0 elseif dt > 0.25 then dt = 0.25 end

            if state.capturing then
                if now - lastWatch > 0.6 then
                    lastWatch = now
                    watchBike()
                    watchNearby()
                end
                if now - lastHook > 0.6 then
                    lastHook = now
                    hookMenuButtons()
                end
                if now - lastPeriodic > 2.5 then
                    lastPeriodic = now
                    requestScan("periodic")
                end
                if scanWanted and not scanRunning and (now - lastPassEnd > 0.4) then
                    startScanPass(state.scanReason or "loop")
                end

                local applyRecent = state.applyAt > 0 and (now - state.applyAt) < 6
                local delayOk = (now - state.capChangeT > (applyRecent and 1.0 or 0.35))
                if state.captureChanged and delayOk
                   and not state.captureTrying and #candidates > 0
                   and state.verifyCount < 3
                   and (now - state.lastVerifyT > 1.2)
                   and (state.changeKind == "apply" or applyRecent) then
                    autoVerify()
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
                    items = collectParts(bike)
                end
                if items and #items > 0 then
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
                if state.fires < MAX_FIRES then
                    lastFire = now
                    fireCaptured(state.col)
                    state.fires = state.fires + 1
                    if state.fires >= MAX_FIRES then
                        state.sync = false
                        syncButtons()
                        pcall(print, ("[RGBSYNC] selesai: %d warna terkirim — SYNC OFF"):format(MAX_FIRES))
                    end
                    upd()
                else
                    state.sync = false
                    syncButtons()
                    upd()
                end
            end

            if now - lastUpd > 0.1 then
                lastUpd = now
                upd()
            end

            task.wait(0.02)
        end
    end)

    syncButtons()
    upd()
    warn("[RGBSYNC] v6 loaded ok")
end

local ok, err = pcall(__main)
if not ok then
    warn("[RGBSYNC] ERROR: " .. tostring(err))
    pcall(function() print("[RGBSYNC] ERROR: " .. tostring(err)) end)
end
