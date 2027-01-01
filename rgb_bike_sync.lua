--!nonstrict
-- rgb_bike_sync.lua — RGB motor + capture remote paint (garasi TRL Customs), maks 100 warna
-- Pakai:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/moonparadise/script-roblok/main/rgb_bike_sync.lua"))()
print("[RGBSYNC] loading...")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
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
pcall(function()
    local g = pg:FindFirstChild("RGBBikeGUI")
    if g then g:Destroy() end
end)

local CTX = { stop = false, conns = {}, gui = nil }
genv.RGBBikeColor = CTX

-- ===== GUI dibuat paling awal supaya panel pasti muncul =====
local gui = Instance.new("ScreenGui")
gui.Name = "RGBBikeGUI"
gui.ResetOnSpawn = false
gui.Parent = pg
CTX.gui = gui

local fr = Instance.new("Frame", gui)
fr.Size = UDim2.new(0, 236, 0, 112)
fr.Position = UDim2.new(1, -248, 0, 196)
fr.BackgroundColor3 = Color3.fromRGB(12, 12, 16)
fr.BackgroundTransparency = 0.3
fr.Active = false
local cr = Instance.new("UICorner", fr)
cr.CornerRadius = UDim.new(0, 8)

local dg = Instance.new("TextLabel", fr)
dg.Size = UDim2.new(0, 16, 0, 26)
dg.Position = UDim2.new(0, 6, 0, 4)
dg.BackgroundTransparency = 1
dg.Text = "≡"
dg.TextColor3 = Color3.fromRGB(200, 200, 210)
dg.TextSize = 18
dg.Font = Enum.Font.GothamBold
dg.Active = true

local stt = Instance.new("TextLabel", fr)
stt.Size = UDim2.new(1, -12, 0, 20)
stt.Position = UDim2.new(0, 6, 0, 88)
stt.BackgroundTransparency = 1
stt.Text = "boot..."
stt.TextColor3 = Color3.fromRGB(0, 255, 150)
stt.TextSize = 9
stt.Font = Enum.Font.Code
stt.TextXAlignment = Enum.TextXAlignment.Left
stt.TextTruncate = Enum.TextTruncate.AtEnd

local swatch = Instance.new("Frame", fr)
swatch.Size = UDim2.new(0, 20, 0, 20)
swatch.Position = UDim2.new(0, 190, 0, 64)
swatch.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
swatch.BorderSizePixel = 0
local swc = Instance.new("UICorner", swatch)
swc.CornerRadius = UDim.new(0, 6)

-- ===== semua logika dalam pcall; error ditampilkan di stt =====
local setupOk, setupErr = pcall(function()
    local SPEEDS = { 0.15, 0.3, 0.5, 0.8, 1.2 }
    local RATES = { 0.05, 0.1, 0.15, 0.25, 0.5 }
    local speedIdx, rateIdx = 3, 4
    local MAX_FIRES = 100

    local state = {
        localOn = false, sync = false, capturing = true, filter = true,
        hue = 0, col = Color3.new(1, 1, 1), parts = 0, remoteName = "-",
        captured = nil, changed = false, kind = nil, applyAt = 0, changeAt = 0,
        trying = false, replaying = false, fires = 0, verifyCount = 0,
        lastVerifyT = 0, candIdx = 1,
    }

    local SKIP = { "wheel","tire","tyre","rim","hub","spoke","fork","shock","spring",
        "axle","swingarm","seat","saddle","glass","window","screen","windshield",
        "windscreen","visor","lens","lamp","light","bulb","indicator","signal",
        "exhaust","pipe","muffler","silencer","chain","sprocket","gear","cog","brake",
        "disc","rotor","caliper","pad","engine","motor","battery","radiator","handle",
        "grip","mirror","plate","foot","pedal","peg","stand","cable","wire","bolt",
        "screw","nut","hose","clamp","bracket","mount","knob","switch","button",
        "gauge","meter","speedo","tacho","dial","needle","logo","badge","sticker",
        "decal","emblem" }
    local MENU_KW = { "apply","paint","color","colour","warna","body","rim","buy",
        "beli","pakai","confirm","purchase","custom","livery","skin","wrap","garage" }
    local PAINT_KW = { "paint","color","colour","skin","livery","wrap","custom","style",
        "appearance","garage","apply","update","change","body","warna" }
    local BIKE_KW = { "bike","vehicle","motor","moto","car","ride","kendaraan","helmet" }
    local BLACK = { "admin","staff","ban","kick","announce","tutorial","freecam",
        "nametag","gauge","ragdoll","damper","gasstation","dyno","auction","exhaust",
        "catalog","equip","preview","cancel","snowball","avalanche","countdown","intro",
        "xmas","logan","abuse","panel","warp","teleport","bikestands","backfire",
        "showown","giver","serial","cash","restart","npc" }

    local watchedParts = setmetatable({}, { __mode = "k" })
    local originals = setmetatable({}, { __mode = "k" })
    local origSA = setmetatable({}, { __mode = "k" })
    local ownFns = setmetatable({}, { __mode = "k" })
    local hooked = setmetatable({}, { __mode = "k" })
    local lastClick = { btn = nil, t = 0 }
    local lastViewportT = 0

    local candidates = {}
    local candMap = {}
    local remoteByName = {}
    local candLogs = 0
    local rsScanned = false
    local scanRunning = false

    local renderItems, renderColor = nil, nil
    local scanDirty = true

    local btnLcl, btnCapt, btnSync, btnSpd, btnRate, btnFlt, btnNext, btnTry
    local upd, syncButtons

    local function curSpeed() return SPEEDS[speedIdx] end
    local function curRate() return RATES[rateIdx] end

    local function hexOf(col)
        return string.format("#%02X%02X%02X",
            math.floor(col.R * 255 + 0.5),
            math.floor(col.G * 255 + 0.5),
            math.floor(col.B * 255 + 0.5))
    end

    local function isDesc(inst, anc)
        if not anc then return false end
        local p = inst
        while p do
            if p == anc then return true end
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

    local function isRemote(inst)
        if inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") then return true end
        local ok, res = pcall(function() return inst:IsA("UnreliableRemoteEvent") end)
        return ok and res == true
    end

    local function menuText(btn)
        local parts = {}
        pcall(function()
            if btn:IsA("TextButton") and btn.Text ~= "" then
                parts[#parts + 1] = btn.Text
            end
            for _, ch in ipairs(btn:GetDescendants()) do
                if ch:IsA("TextLabel") and ch.Text ~= "" then
                    parts[#parts + 1] = ch.Text
                end
            end
        end)
        return string.lower(table.concat(parts, " ") .. " " .. btn.Name)
    end

    local function getBike()
        local h = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
        local veh = workspace:FindFirstChild("Vehicles")
        local f = veh and veh:FindFirstChild(lp.Name)
        if f then
            local best
            for _, ch in ipairs(f:GetChildren()) do
                if ch:IsA("Model") then
                    local seat = ch:FindFirstChildWhichIsA("VehicleSeat", true)
                    if seat then
                        if h and seat.Occupant == h then return ch, seat end
                        if not best then best = ch end
                    end
                end
            end
            if best then return best end
        end
        local st = h and h.SeatPart
        if st and st:IsA("VehicleSeat") then
            local v = st:FindFirstAncestorOfClass("Model")
            if v then return v, st end
        end
        return nil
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
        if state.filter then return not skipped(part) end
        return true
    end

    local function collectParts(bike)
        local out = {}
        local function add(p)
            local sas = {}
            for _, ch in ipairs(p:GetChildren()) do
                if ch:IsA("SurfaceAppearance") then sas[#sas + 1] = ch end
            end
            out[#out + 1] = { p = p, sa = sas }
        end
        if bike then
            for _, d in ipairs(bike:GetDescendants()) do
                if paintable(d) then add(d) end
            end
        end
        if #out == 0 then
            local n = 0
            for part in pairs(watchedParts) do
                if n >= 60 then break end
                if part and part.Parent and paintable(part) then
                    add(part)
                    n = n + 1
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
        origSA = setmetatable({}, { __mode = "k" })
    end

    local function isBlack(full)
        local low = full:lower()
        for _, w in ipairs(BLACK) do
            if string.find(low, w, 1, true) then return true end
        end
        return false
    end

    local function sortCands()
        table.sort(candidates, function(a, b)
            if a.score == b.score then return a.name < b.name end
            return a.score > b.score
        end)
    end

    local function addCandidate(remote, score, src)
        if not remote or not remote.Parent then return end
        if not isRemote(remote) then return end
        local full = remote:GetFullName()
        if isBlack(full) then return end
        local ex = candMap[remote]
        if ex then
            if score and score > ex.score then
                ex.score = score
                sortCands()
            end
            return
        end
        local sc = score
        if not sc then
            sc = 0
            local low = full:lower()
            for _, w in ipairs(PAINT_KW) do
                if string.find(low, w, 1, true) then
                    sc = sc + 40
                    break
                end
            end
            for _, w in ipairs(BIKE_KW) do
                if string.find(low, w, 1, true) then
                    sc = sc + 20
                    break
                end
            end
            if src then
                if src == "gui_apply" then
                    sc = sc + 200
                elseif string.find(src, "gui", 1, true) then
                    sc = sc + 80
                elseif src == "bike" then
                    sc = sc + 50
                end
            end
        end
        local c = { remote = remote, name = full, shortName = remote.Name,
            score = sc, src = src or "?" }
        candMap[remote] = c
        candidates[#candidates + 1] = c
        sortCands()
        if candLogs < 25 then
            candLogs = candLogs + 1
            pcall(print, ("[RGBSYNC] cand +%d %s (%s)"):format(sc, full, src or "?"))
        end
    end

    local function getConns(sig)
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

    local function getUps(fn)
        local out = {}
        if type(getupvalues) == "function" then
            local ok, ups = pcall(getupvalues, fn)
            if ok and type(ups) == "table" then
                for i = 1, math.min(#ups, 50) do out[#out + 1] = ups[i] end
                return out
            end
        end
        if debug and debug.getupvalue then
            for i = 1, 50 do
                local ok, name, v = pcall(debug.getupvalue, fn, i)
                if not ok or name == nil then break end
                out[#out + 1] = v
            end
        end
        return out
    end

    local function scanVal(v, src, budget, depth, visited)
        if v == nil then return end
        budget.n = budget.n + 1
        if budget.n > budget.max then return end
        local t = typeof(v)
        if t == "Instance" then
            addCandidate(v, nil, src)
        elseif t == "string" then
            if #v >= 3 and #v <= 80 then
                local r = remoteByName[string.lower(v)]
                if r then addCandidate(r, nil, src .. "/str") end
            end
        elseif t == "table" and depth < 3 then
            if not visited[v] then
                visited[v] = true
                local n = 0
                for _, val in pairs(v) do
                    n = n + 1
                    if n > 30 then break end
                    scanVal(val, src, budget, depth + 1, visited)
                end
            end
        elseif t == "function" and depth < 2 then
            if not visited[v] then
                visited[v] = true
                for _, val in ipairs(getUps(v)) do
                    scanVal(val, src, budget, depth + 1, visited)
                end
            end
        end
    end

    local function scanButton(btn, src, budgetMax)
        if type(getconnections) ~= "function" then return end
        local budget = { n = 0, max = budgetMax or 4000 }
        local visited = setmetatable({}, { __mode = "k" })
        for _, sn in ipairs({ "MouseButton1Click", "Activated", "MouseButton1Down", "MouseButton1Up" }) do
            local sig = nil
            pcall(function() sig = btn[sn] end)
            if sig then
                for _, conn in ipairs(getConns(sig)) do
                    local fn = connFn(conn)
                    if type(fn) == "function" and not ownFns[fn] then
                        budget.n = budget.n + 1
                        if budget.n <= budget.max then
                            for _, val in ipairs(getUps(fn)) do
                                scanVal(val, src, budget, 1, visited)
                            end
                        end
                    end
                end
            end
        end
    end

    local function scanVisibleMenus(src, budgetMax)
        local budget = { n = 0, max = budgetMax or 6000 }
        local visited = setmetatable({}, { __mode = "k" })
        local count, seen = 0, 0
        for _, d in ipairs(pg:GetDescendants()) do
            seen = seen + 1
            if seen > 3000 then break end
            if d:IsA("GuiButton") and not isDesc(d, CTX.gui) then
                local shown = false
                pcall(function() shown = d.Visible and isShown(d) end)
                if shown then
                    local txt = menuText(d)
                    local hit = false
                    for _, w in ipairs(MENU_KW) do
                        if string.find(txt, w, 1, true) then
                            hit = true
                            break
                        end
                    end
                    if hit then
                        count = count + 1
                        if count > 40 then break end
                        for _, sn in ipairs({ "MouseButton1Click", "Activated" }) do
                            local sig = nil
                            pcall(function() sig = d[sn] end)
                            if sig then
                                for _, conn in ipairs(getConns(sig)) do
                                    local fn = connFn(conn)
                                    if type(fn) == "function" and not ownFns[fn] then
                                        budget.n = budget.n + 1
                                        if budget.n <= budget.max then
                                            for _, val in ipairs(getUps(fn)) do
                                                scanVal(val, src, budget, 1, visited)
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
            if seen % 150 == 0 then
                if CTX.stop then return end
                task.wait()
            end
        end
    end

    local function scanRemotes()
        if rsScanned or scanRunning then return end
        scanRunning = true
        task.spawn(function()
            local okr, errr = pcall(function()
                local roots = { game:GetService("ReplicatedStorage"),
                    game:GetService("ReplicatedFirst") }
                for _, root in ipairs(roots) do
                    local list = {}
                    pcall(function() list = root:GetDescendants() end)
                    local n = 0
                    for _, d in ipairs(list) do
                        n = n + 1
                        if isRemote(d) then
                            local nm = d.Name:lower()
                            if not remoteByName[nm] then remoteByName[nm] = d end
                            local full = d:GetFullName():lower()
                            if not remoteByName[full] then remoteByName[full] = d end
                            for _, w in ipairs(PAINT_KW) do
                                if string.find(full, w, 1, true) then
                                    addCandidate(d, 10, "rs")
                                    break
                                end
                            end
                        end
                        if n % 200 == 0 then
                            if CTX.stop then return end
                            task.wait()
                        end
                    end
                end
            end)
            rsScanned = true
            scanRunning = false
            if not okr then pcall(print, "[RGBSYNC] rs scan err " .. tostring(errr)) end
        end)
    end

    local TEMPLATES = {
        { "COL" }, { "paint", "COL" }, { "color", "COL" }, { "BIKE", "COL" },
        { "COLHEX" }, { "paint", "COLHEX" }, { "BIKE", "paint", "COL" },
    }

    local function buildArgs(tpl, col, bike)
        local out = {}
        for i, v in ipairs(tpl) do
            if v == "COL" then out[i] = col
            elseif v == "COLHEX" then out[i] = hexOf(col)
            elseif v == "BIKE" then out[i] = bike
            else out[i] = v end
        end
        return out
    end

    local function testParts()
        local out = {}
        local n = 0
        for part in pairs(watchedParts) do
            if n >= 250 then break end
            if part and part.Parent and (part:IsA("BasePart") or part:IsA("SurfaceAppearance")) then
                out[#out + 1] = part
                n = n + 1
            end
        end
        local bike = getBike()
        if bike then
            for _, d in ipairs(bike:GetDescendants()) do
                if n >= 350 then break end
                if d:IsA("BasePart") or d:IsA("SurfaceAppearance") then
                    out[#out + 1] = d
                    n = n + 1
                end
            end
        end
        return out
    end

    local function colorMatch(col, tol)
        local parts = testParts()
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
        if not c or not c.remote or not c.remote.Parent then return nil end
        local bike = getBike()
        for i, tpl in ipairs(TEMPLATES) do
            if maxTpl and i > maxTpl then break end
            if CTX.stop then break end
            local args = buildArgs(tpl, testCol, bike)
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
            if colorMatch(testCol, 0.1) then return tpl end
        end
        return nil
    end

    local function markCaptured(c, tpl)
        state.captured = { remote = c.remote, tpl = tpl, name = c.name,
            shortName = c.shortName or c.remote.Name }
        state.remoteName = c.name
        state.capturing = false
        state.localOn = true
        state.sync = true
        state.fires = 0
        state.changed = false
        state.applyAt = 0
        if syncButtons then syncButtons() end
        pcall(print, ("[RGBSYNC] CAPTURED %s tpl=%s"):format(c.name, table.concat(tpl, ",")))
        if upd then pcall(upd) end
    end

    local function autoVerify()
        if state.trying or #candidates == 0 or state.verifyCount >= 3 then return end
        state.trying = true
        state.verifyCount = state.verifyCount + 1
        state.lastVerifyT = os.clock()
        task.spawn(function()
            local ok, err = pcall(function()
                local testCol = Color3.fromRGB(255, 0, 255)
                for i = 1, math.min(2, #candidates) do
                    local c = candidates[i]
                    if CTX.stop then break end
                    local tpl = verifyCandidate(c, testCol, (c.src == "gui_apply") and 4 or 3)
                    if tpl then
                        markCaptured(c, tpl)
                        break
                    end
                end
            end)
            if not ok then pcall(print, "[RGBSYNC] verify err " .. tostring(err)) end
            state.trying = false
        end)
    end

    local function manualTry()
        if #candidates == 0 then
            stt.Text = "no candidate"
            return
        end
        if state.candIdx > #candidates then state.candIdx = 1 end
        local c = candidates[state.candIdx]
        state.trying = true
        task.spawn(function()
            local ok, err = pcall(function()
                local tpl = verifyCandidate(c, Color3.fromRGB(0, 255, 0), nil)
                if tpl then
                    markCaptured(c, tpl)
                else
                    stt.Text = "TRY gagal: " .. c.shortName
                    pcall(print, "[RGBSYNC] try gagal " .. c.name)
                end
            end)
            if not ok then pcall(print, "[RGBSYNC] try err " .. tostring(err)) end
            state.trying = false
        end)
    end

    local function fireCaptured(col)
        local c = state.captured
        if not c or not c.remote or not c.remote.Parent then return false end
        local bike = getBike()
        local args = buildArgs(c.tpl, col, bike)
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

    local function onColorChanged()
        if CTX.stop or not state.capturing or state.replaying then return end
        state.changed = true
        if not (state.applyAt > 0 and (os.clock() - state.applyAt) < 6) then
            state.kind = "color"
        end
        state.changeAt = os.clock()
        state.verifyCount = 0
    end

    local function watchPart(d)
        if watchedParts[d] then return end
        if not (d:IsA("BasePart") or d:IsA("SurfaceAppearance")) then return end
        if d:IsA("BasePart") and lp.Character and d:IsDescendantOf(lp.Character) then return end
        local ok, conn = pcall(function()
            return d:GetPropertyChangedSignal("Color"):Connect(onColorChanged)
        end)
        if ok and conn then
            watchedParts[d] = conn
            CTX.conns[#CTX.conns + 1] = conn
        end
    end

    local function watchBike()
        local bike = getBike()
        if not bike then return end
        for _, d in ipairs(bike:GetDescendants()) do
            if d:IsA("BasePart") or d:IsA("SurfaceAppearance") then watchPart(d) end
            if isRemote(d) then addCandidate(d, 100, "bike") end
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
            if not p or not p.Parent then
                remove = true
            elseif p:IsA("BasePart") then
                local ok, d = pcall(function() return (p.Position - pos).Magnitude end)
                if ok and d and d > 90 then remove = true end
            end
            if remove then
                pcall(function() if conn and conn.Disconnect then conn:Disconnect() end end)
                watchedParts[p] = nil
            end
        end
        local ok, parts = pcall(function() return workspace:GetPartBoundsInRadius(pos, 45) end)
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
            local count = 0
            for _, d in ipairs(pg:GetDescendants()) do
                count = count + 1
                if count > 4000 then break end
                if d:IsA("ViewportFrame") then
                    local wm = d:FindFirstChildWhichIsA("WorldModel", true)
                    if wm then
                        for _, x in ipairs(wm:GetDescendants()) do
                            if x:IsA("BasePart") or x:IsA("SurfaceAppearance") then
                                watchPart(x)
                            end
                        end
                    end
                end
            end
        end
    end

    local function onMenuClick(btn)
        if CTX.stop then return end
        local now = os.clock()
        if lastClick.btn == btn and now - lastClick.t < 0.15 then return end
        lastClick.btn = btn
        lastClick.t = now
        local txt = menuText(btn)
        local isApply = string.find(txt, "apply", 1, true) ~= nil
            or string.find(txt, "buy", 1, true) ~= nil
            or string.find(txt, "confirm", 1, true) ~= nil
            or string.find(txt, "purchase", 1, true) ~= nil
            or string.find(txt, "beli", 1, true) ~= nil
            or string.find(txt, "pakai", 1, true) ~= nil
        pcall(print, "[RGBSYNC] menu btn: " .. txt)
        if not state.capturing then return end
        if isApply then
            state.changed = true
            state.kind = "apply"
            state.applyAt = now
            state.changeAt = now
            state.verifyCount = 0
            task.spawn(function()
                task.wait(0.12)
                local ok, err = pcall(function()
                    scanButton(btn, "gui_apply", 5000)
                    scanVisibleMenus("gui", 5000)
                end)
                if not ok then pcall(print, "[RGBSYNC] apply scan err " .. tostring(err)) end
                state.verifyCount = 0
                state.changeAt = os.clock()
                pcall(print, ("[RGBSYNC] apply scan -> cand %d"):format(#candidates))
            end)
        else
            task.spawn(function()
                task.wait(0.05)
                pcall(function() scanButton(btn, "gui", 2500) end)
            end)
        end
    end

    local function hookMenus()
        local n = 0
        for _, d in ipairs(pg:GetDescendants()) do
            n = n + 1
            if n > 3000 then break end
            if d:IsA("GuiButton") and not isDesc(d, CTX.gui) and not hooked[d] then
                local txt = menuText(d)
                local hit = false
                for _, w in ipairs(MENU_KW) do
                    if string.find(txt, w, 1, true) then
                        hit = true
                        break
                    end
                end
                if hit then
                    hooked[d] = true
                    local cb = function() onMenuClick(d) end
                    ownFns[cb] = true
                    pcall(function() d.MouseButton1Click:Connect(cb) end)
                    pcall(function() d.Activated:Connect(cb) end)
                end
            end
        end
    end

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

    btnLcl = mk("LCL OFF", 24, 50, Color3.fromRGB(45, 45, 50), function()
        state.localOn = not state.localOn
        if state.localOn and state.capturing then state.capturing = false end
        if not state.localOn then
            renderItems, renderColor = nil, nil
            restoreAll()
        end
        if syncButtons then syncButtons() end
        if upd then upd() end
    end, 4)

    btnCapt = mk("CAPT ON", 76, 56, Color3.fromRGB(40, 90, 160), function()
        if state.capturing then
            state.capturing = false
        else
            state.capturing = true
            state.localOn = false
            state.sync = false
            state.fires = 0
            state.applyAt = 0
            state.remoteName = "-"
            state.changed = false
            state.kind = nil
            state.verifyCount = 0
            state.lastVerifyT = 0
            candidates = {}
            candMap = {}
            state.candIdx = 1
            candLogs = 0
            restoreAll()
            renderItems, renderColor = nil, nil
            watchBike()
            pcall(print, "[RGBSYNC] CAPT armed")
        end
        if syncButtons then syncButtons() end
        if upd then upd() end
    end, 4)

    btnSync = mk("SYNC OFF", 134, 58, Color3.fromRGB(45, 45, 50), function()
        if not state.captured then
            stt.Text = "belum captured"
            return
        end
        if not state.sync and state.fires >= MAX_FIRES then
            state.fires = 0
            pcall(print, "[RGBSYNC] batch baru 0/" .. MAX_FIRES)
        end
        state.sync = not state.sync
        if syncButtons then syncButtons() end
        if upd then upd() end
    end, 4)

    mk("X", 194, 22, Color3.fromRGB(70, 35, 35), function()
        state.localOn = false
        state.sync = false
        state.capturing = false
        CTX.stop = true
        renderItems, renderColor = nil, nil
        restoreAll()
        pcall(RunService.UnbindFromRenderStep, "RGB_BIKE_PAINT")
        gui:Destroy()
    end, 4)

    btnSpd = mk(("SPD %.2f"):format(curSpeed()), 24, 56, Color3.fromRGB(45, 45, 70), function()
        speedIdx = speedIdx % #SPEEDS + 1
        btnSpd.Text = ("SPD %.2f"):format(curSpeed())
    end, 32)

    btnRate = mk(("RATE %.2f"):format(curRate()), 82, 60, Color3.fromRGB(45, 45, 70), function()
        rateIdx = rateIdx % #RATES + 1
        btnRate.Text = ("RATE %.2f"):format(curRate())
    end, 32)

    btnFlt = mk("FLT ON", 144, 48, Color3.fromRGB(45, 45, 70), function()
        state.filter = not state.filter
        btnFlt.Text = state.filter and "FLT ON" or "FLT OFF"
        btnFlt.BackgroundColor3 = state.filter and Color3.fromRGB(45, 45, 70)
            or Color3.fromRGB(70, 45, 45)
        scanDirty = true
    end, 32)

    btnNext = mk("NEXT", 24, 44, Color3.fromRGB(45, 45, 70), function()
        if #candidates == 0 then
            stt.Text = "no candidate"
            return
        end
        state.candIdx = state.candIdx % #candidates + 1
        local c = candidates[state.candIdx]
        stt.Text = ("cand %d/%d: %s (%d)"):format(state.candIdx, #candidates, c.shortName, c.score)
        pcall(print, ("[RGBSYNC] next cand %d/%d: %s score=%d [%s]"):format(
            state.candIdx, #candidates, c.name, c.score, c.src))
    end, 60)

    btnTry = mk("TRY", 70, 40, Color3.fromRGB(45, 45, 90), function()
        manualTry()
    end, 60)

    upd = function()
        local col = state.col or Color3.new(1, 1, 1)
        swatch.BackgroundColor3 = col
        local head
        if state.capturing then
            head = ("CAPT %s | cand %d/%d | %s"):format(
                state.changed and (state.kind == "apply" and "APPLY" or "CHG") or "WAIT",
                math.min(state.candIdx, math.max(1, #candidates)), #candidates,
                shortName(state.remoteName))
        else
            head = ("L%d S%d %d/%d | %dp | h%.2f | %s | rem:%s"):format(
                state.localOn and 1 or 0, state.sync and 1 or 0,
                state.fires, MAX_FIRES, state.parts or 0, state.hue,
                hexOf(col), shortName(state.remoteName))
        end
        stt.Text = head
        stt.TextColor3 = state.sync and Color3.fromRGB(100, 210, 255)
            or state.capturing and Color3.fromRGB(255, 210, 90)
            or state.localOn and Color3.fromRGB(0, 255, 150)
            or Color3.fromRGB(160, 160, 160)
    end

    syncButtons = function()
        btnLcl.Text = state.localOn and "LCL ON" or "LCL OFF"
        btnLcl.BackgroundColor3 = state.localOn and Color3.fromRGB(35, 120, 60)
            or Color3.fromRGB(45, 45, 50)
        btnCapt.Text = state.capturing and "CAPT ON" or "CAPT"
        btnCapt.BackgroundColor3 = state.capturing and Color3.fromRGB(40, 90, 160)
            or Color3.fromRGB(45, 45, 70)
        if state.sync then
            btnSync.Text = ("SYNC %d/%d"):format(state.fires, MAX_FIRES)
            btnSync.BackgroundColor3 = Color3.fromRGB(40, 90, 160)
        else
            btnSync.Text = "SYNC OFF"
            btnSync.BackgroundColor3 = Color3.fromRGB(45, 45, 50)
        end
    end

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
    CTX.conns[#CTX.conns + 1] = UIS.InputChanged:Connect(function(inp)
        if drag and (inp.UserInputType == Enum.UserInputType.MouseMovement
            or inp.UserInputType == Enum.UserInputType.Touch) then
            local d = inp.Position - dg0
            fr.Position = UDim2.new(sp0.X.Scale, sp0.X.Offset + d.X,
                sp0.Y.Scale, sp0.Y.Offset + d.Y)
        end
    end)

    pcall(function() RunService:UnbindFromRenderStep("RGB_BIKE_PAINT") end)
    RunService:BindToRenderStep("RGB_BIKE_PAINT", 1500, function()
        if CTX.stop or not state.localOn then return end
        if renderItems and renderColor then
            applyItems(renderItems, renderColor)
        end
    end)

    watchBike()
    hookMenus()
    scanRemotes()

    local LS = { lastT = os.clock(), lastScan = 0, lastUpd = 0, lastFire = 0,
        lastWatch = 0, lastHook = 0, bike = nil, items = nil }

    task.spawn(function()
        while not CTX.stop do
            local ok, err = pcall(function()
                local now = os.clock()
                local dt = now - LS.lastT
                LS.lastT = now
                if dt < 0 then dt = 0 elseif dt > 0.25 then dt = 0.25 end

                if state.capturing then
                    if now - LS.lastWatch > 0.6 then
                        LS.lastWatch = now
                        watchBike()
                        watchNearby()
                    end
                    if now - LS.lastHook > 0.6 then
                        LS.lastHook = now
                        hookMenus()
                    end
                    if not rsScanned and not scanRunning then scanRemotes() end
                    local applyRecent = state.applyAt > 0 and (now - state.applyAt) < 6
                    if state.changed and not state.trying and #candidates > 0
                        and state.verifyCount < 3
                        and (now - state.lastVerifyT > 1.2)
                        and (now - state.changeAt > (applyRecent and 0.8 or 0.3))
                        and (state.kind == "apply" or applyRecent) then
                        autoVerify()
                    end
                end

                if state.localOn or state.sync then
                    state.hue = (state.hue + curSpeed() * dt) % 1
                    state.col = Color3.fromHSV(state.hue, 1, 1)
                end

                if state.localOn then
                    if scanDirty or not LS.bike or not LS.bike.Parent
                        or (now - LS.lastScan > 0.75) then
                        scanDirty = false
                        LS.lastScan = now
                        LS.bike = getBike()
                        LS.items = collectParts(LS.bike)
                    end
                    if LS.items and #LS.items > 0 then
                        state.parts = #LS.items
                        renderItems, renderColor = LS.items, state.col
                        applyItems(LS.items, state.col)
                    else
                        state.parts = 0
                        renderItems, renderColor = nil, nil
                    end
                else
                    state.parts = 0
                    renderItems, renderColor = nil, nil
                end

                if state.sync and state.captured and (now - LS.lastFire >= curRate()) then
                    if state.fires < MAX_FIRES then
                        LS.lastFire = now
                        fireCaptured(state.col)
                        state.fires = state.fires + 1
                        if state.fires >= MAX_FIRES then
                            state.sync = false
                            syncButtons()
                            pcall(print, ("[RGBSYNC] selesai: %d warna terkirim"):format(MAX_FIRES))
                        end
                        upd()
                    else
                        state.sync = false
                        syncButtons()
                        upd()
                    end
                end

                if now - LS.lastUpd > 0.1 then
                    LS.lastUpd = now
                    upd()
                end
            end)
            if not ok then
                stt.Text = "LOOP ERR: " .. tostring(err)
                stt.TextColor3 = Color3.fromRGB(255, 120, 120)
                pcall(print, "[RGBSYNC] loop err " .. tostring(err))
                task.wait(0.5)
            end
            task.wait(0.02)
        end
    end)

    syncButtons()
    upd()
    print("[RGBSYNC] ready")
end)

if not setupOk then
    stt.Text = "ERR: " .. tostring(setupErr)
    stt.TextColor3 = Color3.fromRGB(255, 120, 120)
    warn("[RGBSYNC] ERROR: " .. tostring(setupErr))
else
    print("[RGBSYNC] loaded ok")
end
