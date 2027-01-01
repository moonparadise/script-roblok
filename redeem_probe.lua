--!nonstrict
-- redeem_probe.lua — v2: REPEAT ON/OFF + PROBE varian + DIAG overlay (copyable, ala ride_obf)
-- Pakai (file harus ADA di repo dengan nama persis redeem_probe.lua):
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/moonparadise/script-roblok/main/redeem_probe.lua"))()
-- Atau paste langsung seluruh kode ini ke executor.
print("[RP] loading v2...")

local Players = game:GetService("Players")
local RS      = game:GetService("ReplicatedStorage")
local RF      = game:GetService("ReplicatedFirst")
local UIS     = game:GetService("UserInputService")
local lp      = Players.LocalPlayer
local pg      = lp:WaitForChild("PlayerGui")
local genv    = (type(getgenv) == "function" and getgenv()) or _G

local old = genv.RedeemProbe
if type(old) == "table" then
    pcall(function() old.stop = true end)
    if type(old.conns) == "table" then
        for _, c in ipairs(old.conns) do pcall(function() c:Disconnect() end) end
    end
    if old.gui and old.gui.Parent then pcall(function() old.gui:Destroy() end) end
end
for _, nm in ipairs({ "RedeemProbeGUI", "RedeemDiagGUI" }) do
    local g = pg:FindFirstChild(nm)
    if g then pcall(function() g:Destroy() end) end
end

local CTX = { stop = false, conns = {}, gui = nil }
genv.RedeemProbe = CTX

-- ===== panel dibuat PALING AWAL supaya pasti muncul =====
local gui = Instance.new("ScreenGui")
gui.Name = "RedeemProbeGUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 60
gui.Parent = pg
CTX.gui = gui

local fr = Instance.new("Frame", gui)
fr.Size = UDim2.new(0, 240, 0, 130)
fr.Position = UDim2.new(1, -250, 1, -340)
fr.BackgroundColor3 = Color3.fromRGB(60, 15, 15)
fr.BackgroundTransparency = 0.2
fr.Active = false
Instance.new("UICorner", fr).CornerRadius = UDim.new(0, 8)
local stk = Instance.new("UIStroke", fr)
stk.Color = Color3.fromRGB(200, 60, 60)
stk.Transparency = 0.45
stk.Thickness = 1

local dgh = Instance.new("TextLabel", fr)
dgh.Size = UDim2.new(0, 16, 0, 26)
dgh.Position = UDim2.new(0, 4, 0, 4)
dgh.BackgroundTransparency = 1
dgh.Text = "≡"
dgh.TextColor3 = Color3.fromRGB(210, 210, 220)
dgh.TextSize = 14
dgh.Font = Enum.Font.GothamBold
dgh.Active = true

local stt = Instance.new("TextLabel", fr)
stt.Size = UDim2.new(1, -12, 0, 60)
stt.Position = UDim2.new(0, 6, 0, 64)
stt.BackgroundTransparency = 1
stt.Text = "boot..."
stt.TextColor3 = Color3.fromRGB(255, 150, 150)
stt.TextSize = 9
stt.Font = Enum.Font.Code
stt.TextXAlignment = Enum.TextXAlignment.Left
stt.TextWrapped = true
stt.TextYAlignment = Enum.TextYAlignment.Top

-- drag
local dg0, sp0, drag = nil, nil, false
dgh.InputBegan:Connect(function(inp)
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
table.insert(CTX.conns, UIS.InputChanged:Connect(function(inp)
    if drag and (inp.UserInputType == Enum.UserInputType.MouseMovement
        or inp.UserInputType == Enum.UserInputType.Touch) then
        local d = inp.Position - dg0
        fr.Position = UDim2.new(sp0.X.Scale, sp0.X.Offset + d.X,
            sp0.Y.Scale, sp0.Y.Offset + d.Y)
    end
end))

-- ===== state & helper =====
local state = {
    on = false, code = nil, boxText = nil, box = nil, btn = nil,
    remote = nil, remoteName = "-",
    replies = {}, probeLog = {}, cleared = {}, errors = {},
    fires = 0, msg = "", probeBusy = false,
    cands = {}, candMap = {}, remoteByName = {}, replyHooked = {},
    hooked = {}, origText = nil,
    rsScanned = false, rsScanning = false,
    lastScan = 0, lastClear = 0, lastBurst = 0, lastUpd = 0,
}

local function getCash()
    local ls = lp:FindFirstChild("leaderstats")
    if ls then
        local c = ls:FindFirstChild("Cash") or ls:FindFirstChild("Money")
        if c and (c:IsA("IntValue") or c:IsA("NumberValue")) then return c.Value end
    end
    return nil
end

local function short(s)
    s = tostring(s or "-")
    local i = string.find(s, ".", 1, true)
    while i do
        s = string.sub(s, i + 1)
        i = string.find(s, ".", 1, true)
    end
    if #s > 22 then s = string.sub(s, #s - 21) end
    return s
end

local toggle, probeBtn, diagBtn, closeBtn

local upd
upd = function()
    if not toggle then return end
    local onCol = Color3.fromRGB(35, 145, 75)
    local offCol = Color3.fromRGB(170, 45, 45)
    local col = state.on and onCol or offCol
    toggle.BackgroundColor3 = col
    toggle.Text = state.on and "REPEAT ON" or "REPEAT OFF"
    stk.Color = col
    fr.BackgroundColor3 = state.on and Color3.fromRGB(10, 45, 25) or Color3.fromRGB(60, 15, 15)
    stt.TextColor3 = state.on and Color3.fromRGB(120, 255, 170) or Color3.fromRGB(255, 150, 150)
    local cs = getCash()
    local rp = state.replies[1] or "-"
    stt.Text = ("rem:%s | code:%s | x%d | RM:%s%s\n%s"):format(
        short(state.remoteName),
        state.code and short(state.code) or "-",
        state.fires,
        cs ~= nil and tostring(cs) or "-",
        state.msg ~= "" and (" | " .. state.msg) or "",
        short(rp))
end

-- ===== DIAG overlay (layar penuh, scroll, COPY, CLOSE, auto-tutup) =====
local function showDiag(text, secs)
    secs = secs or 8
    pcall(print, "[RPDIAG]\n" .. text)
    pcall(function() writefile("redeem_diag.txt", text) end)
    local oldD = pg:FindFirstChild("RedeemDiagGUI")
    if oldD then pcall(function() oldD:Destroy() end) end
    local osg = Instance.new("ScreenGui")
    osg.Name = "RedeemDiagGUI"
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
    hdr.Text = ("REDEEM DIAG — auto-close %ds — scroll / COPY"):format(secs)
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
        pcall(function() writefile("redeem_diag.txt", text) end)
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
    lbl.TextSize = 13
    lbl.Font = Enum.Font.Code
    lbl.TextWrapped = true
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextYAlignment = Enum.TextYAlignment.Top
    task.delay(secs, function()
        pcall(function() if osg and osg.Parent then osg:Destroy() end end)
    end)
end

-- ===== tombol panel =====
local onEnabled, onProbe, onDiag

local function mk(t, x, w, c, fn, y)
    local b = Instance.new("TextButton", fr)
    b.Size = UDim2.new(0, w, 0, 26)
    b.Position = UDim2.new(0, x, 0, y)
    b.BackgroundColor3 = c
    b.BackgroundTransparency = 0.15
    b.Text = t
    b.TextColor3 = Color3.new(1, 1, 1)
    b.TextSize = 11
    b.Font = Enum.Font.GothamBold
    b.AutoButtonColor = false
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    b.MouseButton1Click:Connect(fn)
    return b
end

toggle = mk("REPEAT OFF", 22, 128, Color3.fromRGB(170, 45, 45), function()
    state.on = not state.on
    state.lastBurst = 0
    state.msg = state.on and "on" or "off"
    if state.on and onEnabled then pcall(onEnabled) end
    upd()
end, 4)

closeBtn = mk("X", 206, 28, Color3.fromRGB(70, 35, 35), function()
    state.on = false
    CTX.stop = true
    pcall(function() if CTX.gui and CTX.gui.Parent then CTX.gui:Destroy() end end)
    local d = pg:FindFirstChild("RedeemDiagGUI")
    if d then pcall(function() d:Destroy() end) end
end, 4)

probeBtn = mk("PROBE", 22, 98, Color3.fromRGB(45, 65, 110), function()
    if onProbe then pcall(onProbe) end
end, 34)

diagBtn = mk("DIAG", 124, 110, Color3.fromRGB(45, 45, 90), function()
    if onDiag then pcall(onDiag) end
end, 34)

upd()

-- ===== setup (semua logika) =====
local setupOk, setupErr = pcall(function()
    local UI_KW = { "redeem", "promo", "voucher", "gift", "kode", "code" }
    local BTN_KW = { "redeem", "claim", "tukar", "klaim", "submit", "enter", "apply" }
    local REMOTE_KW = { "redeem", "code", "promo", "voucher", "gift", "kode" }
    local FLAG_KW = { "redeem", "redeemed", "claimed", "used", "promo", "voucher", "code", "gift" }

    local function kwHit(s, list)
        s = string.lower(tostring(s or ""))
        for _, w in ipairs(list) do
            if string.find(s, w, 1, true) then return true end
        end
        return false
    end

    local function btnText(b)
        local parts = {}
        if b:IsA("TextButton") and b.Text ~= "" then parts[#parts + 1] = b.Text end
        for _, ch in ipairs(b:GetDescendants()) do
            if ch:IsA("TextLabel") and ch.Text ~= "" then parts[#parts + 1] = ch.Text end
        end
        return table.concat(parts, " ")
    end

    local function isRemote(inst)
        if inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") then return true end
        local ok, r = pcall(function() return inst:IsA("UnreliableRemoteEvent") end)
        return ok and r
    end

    local function isDescendantOf(inst, ancestor)
        local p = inst
        while p do
            if p == ancestor then return true end
            p = p.Parent
        end
        return false
    end

    local function guiOf(inst)
        local n = inst
        while n and n ~= pg do
            if n:IsA("LayerCollector") then return n.Name end
            n = n.Parent
        end
        return "?"
    end

    local function pushList(list, item, max)
        table.insert(list, 1, item)
        while #list > max do table.remove(list) end
    end

    local function fireWith(remote, ...)
        local ok, ret = pcall(function()
            if remote:IsA("RemoteFunction") then
                return remote:InvokeServer(...)
            else
                remote:FireServer(...)
                return nil
            end
        end)
        if not ok then
            pcall(print, "[RP] fire err: " .. tostring(ret))
            pushList(state.errors, "fire: " .. tostring(ret), 6)
        end
        return ok, ret
    end

    -- ===== reply listener =====
    local function attachReply(remote)
        if state.replyHooked[remote] then return end
        state.replyHooked[remote] = true
        pcall(function()
            local c = remote.OnClientEvent:Connect(function(...)
                local parts = {}
                local n = select("#", ...)
                for i = 1, math.min(n, 4) do
                    parts[#parts + 1] = tostring(select(i, ...))
                end
                local s = table.concat(parts, " | ")
                pushList(state.replies, s, 8)
                pcall(print, "[RP] reply " .. remote.Name .. ": " .. s)
                upd()
            end)
            table.insert(CTX.conns, c)
        end)
    end

    -- ===== kandidat remote =====
    local function sortCands()
        table.sort(state.cands, function(a, b)
            if a.score == b.score then return a.name < b.name end
            return a.score > b.score
        end)
    end

    local function refreshTop()
        local c = state.cands[1]
        if c then
            state.remote = c.remote
            state.remoteName = c.name
            attachReply(c.remote)
        end
    end

    local function addCandidate(remote, src, scoreOverride)
        if not remote or not remote.Parent then return end
        if not isRemote(remote) then return end
        local full = remote:GetFullName()
        local sc = scoreOverride
        if not sc then
            sc = 0
            local low = string.lower(full)
            for _, w in ipairs(REMOTE_KW) do
                if string.find(low, w, 1, true) then sc = sc + 40; break end
            end
            if src == "upval" then sc = sc + 120
            elseif src == "rs" then sc = sc + 10 end
        end
        local ex = state.candMap[remote]
        if ex then
            if sc > ex.score then
                ex.score = sc
                sortCands()
                refreshTop()
            end
            return
        end
        local c = { remote = remote, name = full, score = sc, src = src }
        state.candMap[remote] = c
        table.insert(state.cands, c)
        sortCands()
        refreshTop()
        pcall(print, ("[RP] cand +%d %s (%s)"):format(sc, full, src))
        upd()
    end

    -- ===== upvalue scan (tanpa hookmetamethod) =====
    local ownFns = setmetatable({}, { __mode = "k" })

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
            if isRemote(v) then addCandidate(v, src) end
            return
        end
        if t == "string" then
            if #v >= 3 and #v <= 80 then
                local r = state.remoteByName[string.lower(v)]
                if r then addCandidate(r, src .. "/str") end
            end
            return
        end
        if t == "table" and depth < 3 then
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

    local function scanButtonUps(btn)
        if type(getconnections) ~= "function" then return end
        local budget = { n = 0, max = 4000 }
        local visited = setmetatable({}, { __mode = "k" })
        for _, sn in ipairs({ "MouseButton1Click", "Activated", "MouseButton1Down" }) do
            local sig = nil
            pcall(function() sig = btn[sn] end)
            if sig then
                for _, conn in ipairs(getConns(sig)) do
                    local fn = connFn(conn)
                    if type(fn) == "function" and not ownFns[fn] then
                        budget.n = budget.n + 1
                        if budget.n <= budget.max then
                            for _, val in ipairs(getUps(fn)) do
                                scanVal(val, "upval", budget, 1, visited)
                            end
                        end
                    end
                end
            end
        end
    end

    -- ===== scan remote RS/RF =====
    local function scanRemotes()
        if state.rsScanned or state.rsScanning then return end
        state.rsScanning = true
        task.spawn(function()
            local okr, errr = pcall(function()
                for _, root in ipairs({ RS, RF }) do
                    local list = {}
                    pcall(function() list = root:GetDescendants() end)
                    local n = 0
                    for _, d in ipairs(list) do
                        n = n + 1
                        if isRemote(d) then
                            local nm = string.lower(d.Name)
                            if not state.remoteByName[nm] then state.remoteByName[nm] = d end
                            local full = string.lower(d:GetFullName())
                            if not state.remoteByName[full] then state.remoteByName[full] = d end
                            if kwHit(full, REMOTE_KW) then addCandidate(d, "rs", 10) end
                        end
                        if n % 200 == 0 then
                            if CTX.stop then return end
                            task.wait()
                        end
                    end
                end
            end)
            state.rsScanned = true
            state.rsScanning = false
            if not okr then pcall(print, "[RP] rs scan err " .. tostring(errr)) end
            pcall(print, ("[RP] rs scan done, cand %d"):format(#state.cands))
        end)
    end

    -- ===== UI redeem =====
    local function getCodeFrom(box)
        if not box or not box.Parent then return nil end
        local txt = tostring(box.Text or "")
        txt = txt:gsub("^%s+", ""):gsub("%s+$", "")
        if txt == "" then return nil end
        return txt
    end

    local function findRedeemUI()
        local box, btn
        local seen = 0
        for _, d in ipairs(pg:GetDescendants()) do
            seen = seen + 1
            if seen > 4000 then break end
            if d:IsA("TextBox") and d.Visible then
                if kwHit((d.Name or "") .. " " .. (d.PlaceholderText or ""), UI_KW) then
                    box = d
                    break
                end
            end
        end
        if not box then
            local seen2 = 0
            for _, d in ipairs(pg:GetDescendants()) do
                seen2 = seen2 + 1
                if seen2 > 4000 then break end
                if d:IsA("TextBox") and d.Visible then box = d; break end
            end
        end
        local best, bestScore = nil, -1
        local seen3 = 0
        for _, d in ipairs(pg:GetDescendants()) do
            seen3 = seen3 + 1
            if seen3 > 4000 then break end
            if d:IsA("GuiButton") and d.Visible then
                local t = string.lower(btnText(d) .. " " .. d.Name)
                if kwHit(t, BTN_KW) then
                    local sc = 0
                    if string.find(t, "redeem", 1, true) then sc = sc + 10 end
                    if box then
                        local p = d.Parent
                        local depth = 0
                        while p and p ~= pg and depth < 8 do
                            if box:IsDescendantOf(p) then sc = sc + 50; break end
                            p = p.Parent
                            depth = depth + 1
                        end
                    end
                    if sc > bestScore then bestScore = sc; best = d end
                end
            end
        end
        return box, best
    end

    local function reenableUI()
        local btn = state.btn
        if btn and btn.Parent then
            pcall(function()
                if not btn.Visible then btn.Visible = true end
                if not btn.Active then btn.Active = true end
                if btn:IsA("TextButton") and state.origText and btn.Text ~= state.origText then
                    btn.Text = state.origText
                end
            end)
        end
        local box = state.box
        if box and box.Parent then
            pcall(function()
                box.TextEditable = true
                box.Active = true
                if state.code and box.Text == state.code then box.Text = "" end
            end)
        end
    end

    local function hookButton(btn, box)
        state.btn = btn
        if box then state.box = box end
        if not state.origText and btn:IsA("TextButton") and btn.Text ~= "" then
            state.origText = btn.Text
        end
        if state.hooked[btn] then return end
        state.hooked[btn] = true
        local function onClick()
            local code = getCodeFrom(state.box or box) or state.boxText
            if not code then return end
            state.code = code
            pcall(print, "[RP] code captured: " .. code)
            task.spawn(function()
                scanButtonUps(btn)
                scanRemotes()
            end)
            upd()
        end
        local c1 = btn.MouseButton1Click:Connect(onClick)
        local c2 = btn.Activated:Connect(onClick)
        local c3 = btn.MouseButton1Down:Connect(onClick)
        table.insert(CTX.conns, c1)
        table.insert(CTX.conns, c2)
        table.insert(CTX.conns, c3)
        pcall(print, "[RP] hooked button: " .. string.lower(btnText(btn) .. " " .. btn.Name))
        upd()
    end

    local function reenableHiddenBtns()
        local seen = 0
        for _, d in ipairs(pg:GetDescendants()) do
            seen = seen + 1
            if seen > 4000 then break end
            if d:IsA("GuiButton") and not d.Visible then
                local t = string.lower(btnText(d) .. " " .. d.Name)
                if kwHit(t, { "redeem", "promo", "voucher", "gift", "kode" }) then
                    local p = d.Parent
                    local ok = true
                    local depth = 0
                    while p and p ~= pg and depth < 6 do
                        if p:IsA("GuiObject") and not p.Visible then ok = false; break end
                        p = p.Parent
                        depth = depth + 1
                    end
                    if ok then
                        pcall(function() d.Visible = true end)
                        pcall(function() if not d.Active then d.Active = true end end)
                        pcall(print, "[RP] reenabled hidden btn: " .. tostring(d.Name))
                    end
                end
            end
        end
    end

    -- ===== bersihkan flag lokal "sudah redeem" =====
    local function kwName(s)
        s = string.lower(tostring(s or ""))
        for _, w in ipairs(FLAG_KW) do
            if string.find(s, w, 1, true) then return true end
        end
        return false
    end

    local function clearFlags()
        local cleared = {}
        local targets = { lp }
        if lp.Character then table.insert(targets, lp.Character) end
        for _, t in ipairs(targets) do
            local ok, attrs = pcall(function() return t:GetAttributes() end)
            if ok and attrs then
                for k in pairs(attrs) do
                    if kwName(k) then
                        pcall(function() t:SetAttribute(k, nil) end)
                        cleared[#cleared + 1] = t.Name .. "." .. k
                    end
                end
            end
        end
        for _, root in ipairs({ lp, pg }) do
            local ok, list = pcall(function() return root:GetDescendants() end)
            if ok and list then
                local n = 0
                for _, d in ipairs(list) do
                    n = n + 1
                    if n > 3000 then break end
                    if (d:IsA("BoolValue") or d:IsA("IntValue")
                        or d:IsA("NumberValue") or d:IsA("StringValue")) and kwName(d.Name) then
                        local nm = ""
                        pcall(function() nm = d:GetFullName() end)
                        pcall(function()
                            if d:IsA("BoolValue") then d.Value = false
                            elseif d:IsA("StringValue") then d.Value = ""
                            else d.Value = 0 end
                        end)
                        if nm ~= "" then cleared[#cleared + 1] = nm end
                    end
                end
            end
        end
        local ok, kids = pcall(function() return workspace:GetChildren() end)
        if ok and kids then
            for _, ch in ipairs(kids) do
                if (ch:IsA("Folder") or ch:IsA("Model")) and kwName(ch.Name) then
                    for _, d in ipairs(ch:GetDescendants()) do
                        if d:IsA("BoolValue") or d:IsA("IntValue") then
                            local nm = ""
                            pcall(function() nm = d:GetFullName() end)
                            pcall(function() d.Value = false end)
                            if nm ~= "" then cleared[#cleared + 1] = nm end
                        end
                    end
                end
            end
        end
        if #cleared > 0 then
            state.msg = "flags cleared " .. #cleared
            state.cleared = cleared
            pcall(print, "[RP] flags cleared: " .. table.concat(cleared, ", "))
            upd()
        end
        return #cleared
    end

    -- ===== race burst =====
    local function burst(n)
        local r = state.remote
        if not r or not r.Parent or not state.code then return end
        local before = getCash()
        n = n or 6
        for i = 1, n do
            task.spawn(function()
                fireWith(r, state.code)
            end)
        end
        task.wait(0.7)
        local after = getCash()
        state.fires = state.fires + n
        local delta = (before ~= nil and after ~= nil) and (after - before) or nil
        local line = ("burst %d dRM=%s"):format(n, tostring(delta))
        state.msg = line
        pushList(state.probeLog, line, 12)
        pcall(print, "[RP] " .. line)
        upd()
    end

    -- ===== probe variasi argumen =====
    local function runProbe()
        if state.probeBusy then return end
        if not state.remote or not state.code then
            state.msg = "probe: belum ada remote/code"
            upd()
            return
        end
        state.probeBusy = true
        task.spawn(function()
            local r = state.remote
            local code = state.code
            local variants = {
                { name = "code",              args = function() return { code } end },
                { name = "code,1",            args = function() return { code, 1 } end },
                { name = "code,time",         args = function() return { code, os.time() } end },
                { name = "code,SESSION_ID",   args = function() return { code, "SESSION_ID" } end },
                { name = "code,USER_ID",      args = function() return { code, lp.UserId } end },
                { name = "{code}",            args = function() return { { code = code } } end },
                { name = "{code,userId,ts}",  args = function() return { { code = code, userId = lp.UserId, ts = os.time() } } end },
            }
            for _, v in ipairs(variants) do
                if CTX.stop then break end
                local before = getCash()
                local repBefore = #state.replies
                local a = v.args()
                local ok, ret = fireWith(r, table.unpack(a, 1, #a))
                task.wait(0.6)
                local after = getCash()
                local delta = (before ~= nil and after ~= nil) and (after - before) or nil
                local repNew = #state.replies - repBefore
                local line = ("%s ok=%s dRM=%s rep=%d ret=%s"):format(
                    v.name, tostring(ok), tostring(delta), repNew, tostring(ret))
                pcall(print, "[RP] probe " .. line)
                state.msg = line
                pushList(state.probeLog, line, 12)
                upd()
                task.wait(0.3)
            end
            state.probeBusy = false
            upd()
        end)
    end

    -- ===== DIAG =====
    local function diagText()
        local L = {}
        local function add(s) L[#L + 1] = s end
        add(("place=%d  %s  redeem_probe v2"):format(game.PlaceId, os.date("%H:%M:%S")))
        add(("state: on=%s fires=%d busy=%s"):format(tostring(state.on), state.fires, tostring(state.probeBusy)))
        add(("msg=[%s]"):format(tostring(state.msg)))
        add(("code=[%s] boxText=[%s] remote=[%s]"):format(
            tostring(state.code or "-"), tostring(state.boxText or "-"), tostring(state.remoteName)))
        add(("cash=%s btn=%s box=%s"):format(
            tostring(getCash()),
            state.btn and tostring(state.btn.Name) or "-",
            state.box and tostring(state.box.Name) or "-"))
        if state.btn and state.btn.Parent then
            add(("  btnText=[%s] visible=%s active=%s orig=[%s]"):format(
                tostring(btnText(state.btn)), tostring(state.btn.Visible),
                tostring(state.btn.Active), tostring(state.origText or "-")))
        end
        if state.box and state.box.Parent then
            add(("  boxVisible=%s editable=%s"):format(
                tostring(state.box.Visible), tostring(state.box.TextEditable)))
        end
        add("")
        local guis = {}
        for _, g in ipairs(pg:GetChildren()) do
            if g:IsA("LayerCollector") then
                local ok, en = pcall(function() return g.Enabled end)
                guis[#guis + 1] = ("%s=%s"):format(g.Name, (ok and en) and "on" or "off")
            end
        end
        add("GUI: " .. table.concat(guis, " | "))
        add("")
        local bl = {}
        local cnt = 0
        for _, d in ipairs(pg:GetDescendants()) do
            cnt = cnt + 1
            if cnt > 5000 then break end
            if d:IsA("GuiButton") and d.Visible and not isDescendantOf(d, CTX.gui) then
                local txt = btnText(d)
                if #txt > 36 then txt = string.sub(txt, 1, 36) end
                bl[#bl + 1] = ("%s {%s}"):format(string.lower(txt ~= "" and txt or d.Name), guiOf(d))
                if #bl >= 40 then break end
            end
        end
        add(("BTN (%d): %s"):format(#bl, table.concat(bl, " | ")))
        local tbs = {}
        for _, d in ipairs(pg:GetDescendants()) do
            if d:IsA("TextBox") and d.Visible then
                tbs[#tbs + 1] = ("%s=[%s] ph=[%s]"):format(d.Name, tostring(d.Text), tostring(d.PlaceholderText))
                if #tbs >= 10 then break end
            end
        end
        add(("TEXTBOX (%d): %s"):format(#tbs, table.concat(tbs, " | ")))
        add("")
        add(("CANDS (%d):"):format(#state.cands))
        for i, c in ipairs(state.cands) do
            if i > 12 then break end
            add(("  %d) +%d %s [%s]"):format(i, c.score, c.name, c.src))
        end
        add(("REPLIES (%d):"):format(#state.replies))
        for i, r in ipairs(state.replies) do
            if i > 8 then break end
            add(("  %d) %s"):format(i, r))
        end
        add(("PROBELOG (%d):"):format(#state.probeLog))
        for i, r in ipairs(state.probeLog) do
            if i > 10 then break end
            add(("  %d) %s"):format(i, r))
        end
        add(("CLEARED (%d): %s"):format(#state.cleared, table.concat(state.cleared, ", ")))
        add("")
        local rem = {}
        for _, root in ipairs({ RS, RF }) do
            local list = {}
            pcall(function() list = root:GetDescendants() end)
            local n = 0
            for _, d in ipairs(list) do
                n = n + 1
                if n > 6000 then break end
                if isRemote(d) then
                    local full = d:GetFullName()
                    if kwHit(full, REMOTE_KW) then
                        rem[#rem + 1] = full
                        if #rem >= 40 then break end
                    end
                end
            end
        end
        add(("REMOTE (%d): %s"):format(#rem, table.concat(rem, " | ")))
        add("")
        local flags = {}
        pcall(function()
            for k, v in pairs(lp:GetAttributes()) do
                if kwHit(k, FLAG_KW) then
                    flags[#flags + 1] = ("attr %s=%s"):format(k, tostring(v))
                end
            end
        end)
        pcall(function()
            for _, root in ipairs({ lp, pg }) do
                local list = {}
                pcall(function() list = root:GetDescendants() end)
                local n = 0
                for _, d in ipairs(list) do
                    n = n + 1
                    if n > 3000 then break end
                    if (d:IsA("BoolValue") or d:IsA("IntValue")
                        or d:IsA("StringValue") or d:IsA("NumberValue")) and kwHit(d.Name, FLAG_KW) then
                        flags[#flags + 1] = ("%s=%s"):format(d:GetFullName(), tostring(d.Value))
                        if #flags >= 20 then break end
                    end
                end
            end
        end)
        add(("FLAGS (%d): %s"):format(#flags, table.concat(flags, " | ")))
        add("")
        add(("ERRORS (%d): %s"):format(#state.errors, table.concat(state.errors, " || ")))
        return table.concat(L, "\n")
    end

    onEnabled = function()
        state.msg = "on"
        pcall(scanRemotes)
        if state.btn then task.spawn(function() scanButtonUps(state.btn) end) end
    end
    onProbe = runProbe
    onDiag = function() showDiag(diagText(), 8) end

    -- ===== loop =====
    pcall(scanRemotes)
    task.spawn(function()
        while not CTX.stop do
            local ok, err = pcall(function()
                local now = os.clock()
                if state.on then
                    if now - state.lastScan > 0.4 then
                        state.lastScan = now
                        local box, btn = findRedeemUI()
                        if box then
                            state.box = box
                            local t = getCodeFrom(box)
                            if t then state.boxText = t end
                        end
                        if btn then hookButton(btn, box) end
                    end
                    if not state.rsScanned and not state.rsScanning then scanRemotes() end
                    if now - state.lastClear > 1.0 then
                        state.lastClear = now
                        clearFlags()
                        reenableUI()
                        reenableHiddenBtns()
                    end
                    if now - state.lastBurst > 3.0 and state.code and state.remote then
                        state.lastBurst = now
                        task.spawn(function() burst(4) end)
                    end
                    if now - state.lastUpd > 0.5 then
                        state.lastUpd = now
                        upd()
                    end
                end
            end)
            if not ok then
                state.msg = "ERR " .. tostring(err)
                pushList(state.errors, tostring(err), 6)
                pcall(print, "[RP] loop err: " .. tostring(err))
                pcall(upd)
            end
            task.wait(0.15)
        end
    end)

    pcall(print, "[RP] setup ok")
end)

if not setupOk then
    stt.Text = "ERR: " .. tostring(setupErr)
    stt.TextColor3 = Color3.fromRGB(255, 120, 120)
    warn("[RP] ERROR: " .. tostring(setupErr))
    onDiag = function()
        local L = {}
        L[#L + 1] = "redeem_probe v2 — SETUP ERROR"
        L[#L + 1] = tostring(setupErr)
        L[#L + 1] = ("place=%d  %s"):format(game.PlaceId, os.date("%H:%M:%S"))
        L[#L + 1] = ("cash=%s"):format(tostring(getCash()))
        showDiag(table.concat(L, "\n"), 10)
    end
else
    print("[RP] v2 ready")
end
