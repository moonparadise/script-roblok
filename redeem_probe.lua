--!nonstrict
-- redeem_probe.lua — diagnosa batas validasi redeem + uji flag lokal / varian argumen / race
-- Pakai: loadstring(game:HttpGet("https://raw.githubusercontent.com/moonparadise/script-roblok/main/redeem_probe.lua"))()
print("[RP] loading...")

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
pcall(function()
    local g = pg:FindFirstChild("RedeemProbeGUI")
    if g then g:Destroy() end
end)

local CTX = { stop = false, conns = {}, gui = nil }
genv.RedeemProbe = CTX

-- ===== panel =====
local gui = Instance.new("ScreenGui")
gui.Name = "RedeemProbeGUI"
gui.ResetOnSpawn = false
gui.Parent = pg
CTX.gui = gui

local fr = Instance.new("Frame", gui)
fr.Size = UDim2.new(0, 232, 0, 108)
fr.Position = UDim2.new(1, -244, 0, 314)
fr.BackgroundColor3 = Color3.fromRGB(60, 15, 15)
fr.BackgroundTransparency = 0.2
fr.Active = false
Instance.new("UICorner", fr).CornerRadius = UDim.new(0, 8)
local stk = Instance.new("UIStroke", fr)
stk.Color = Color3.fromRGB(200, 60, 60)
stk.Transparency = 0.45
stk.Thickness = 1

local toggle = Instance.new("TextButton", fr)
toggle.Size = UDim2.new(0, 108, 0, 28)
toggle.Position = UDim2.new(0, 8, 0, 8)
toggle.Text = "REPEAT OFF"
toggle.TextColor3 = Color3.new(1, 1, 1)
toggle.TextSize = 12
toggle.Font = Enum.Font.GothamBold
toggle.BackgroundColor3 = Color3.fromRGB(170, 45, 45)
toggle.AutoButtonColor = false
Instance.new("UICorner", toggle).CornerRadius = UDim.new(0, 6)

local probeBtn = Instance.new("TextButton", fr)
probeBtn.Size = UDim2.new(0, 100, 0, 28)
probeBtn.Position = UDim2.new(0, 124, 0, 8)
probeBtn.Text = "PROBE"
probeBtn.TextColor3 = Color3.new(1, 1, 1)
probeBtn.TextSize = 12
probeBtn.Font = Enum.Font.GothamBold
probeBtn.BackgroundColor3 = Color3.fromRGB(45, 65, 110)
probeBtn.AutoButtonColor = false
Instance.new("UICorner", probeBtn).CornerRadius = UDim.new(0, 6)

local stt = Instance.new("TextLabel", fr)
stt.Size = UDim2.new(1, -12, 0, 60)
stt.Position = UDim2.new(0, 6, 0, 42)
stt.BackgroundTransparency = 1
stt.Text = "siap"
stt.TextColor3 = Color3.fromRGB(255, 150, 150)
stt.TextSize = 9
stt.Font = Enum.Font.Code
stt.TextXAlignment = Enum.TextXAlignment.Left
stt.TextWrapped = true
stt.TextYAlignment = Enum.TextYAlignment.Top

-- drag
local dgh = Instance.new("TextLabel", fr)
dgh.Size = UDim2.new(0, 16, 0, 28)
dgh.Position = UDim2.new(1, -20, 0, 8)
dgh.BackgroundTransparency = 1
dgh.Text = "≡"
dgh.TextColor3 = Color3.fromRGB(210, 210, 220)
dgh.TextSize = 14
dgh.Font = Enum.Font.GothamBold
dgh.Active = true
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
    on = false, code = nil, box = nil, btn = nil,
    remote = nil, remoteName = "-",
    replies = {}, fires = 0, msg = "", probeBusy = false,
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

local upd
upd = function()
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

local onEnabled, onProbe   -- diisi di dalam setup

toggle.MouseButton1Click:Connect(function()
    state.on = not state.on
    state.lastBurst = 0
    state.msg = state.on and "on" or "off"
    if state.on and onEnabled then pcall(onEnabled) end
    upd()
end)

probeBtn.MouseButton1Click:Connect(function()
    if onProbe then pcall(onProbe) end
end)

upd()

-- ===== setup =====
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

    local function fireWith(remote, ...)
        local ok, ret = pcall(function()
            if remote:IsA("RemoteFunction") then
                return remote:InvokeServer(...)
            else
                remote:FireServer(...)
                return nil
            end
        end)
        if not ok then pcall(print, "[RP] fire err: " .. tostring(ret)) end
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
                table.insert(state.replies, 1, s)
                if #state.replies > 8 then table.remove(state.replies) end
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

    -- ===== scan remote RS =====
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
            local code = getCodeFrom(state.box or box)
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
        table.insert(CTX.conns, c1)
        table.insert(CTX.conns, c2)
        pcall(print, "[RP] hooked button: " .. string.lower(btnText(btn) .. " " .. btn.Name))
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
        state.msg = ("burst %d dRM=%s"):format(n, tostring(delta))
        pcall(print, "[RP] " .. state.msg)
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
                { name = "code",               args = function() return { code } end },
                { name = "code,1",             args = function() return { code, 1 } end },
                { name = "code,time",          args = function() return { code, os.time() } end },
                { name = "code,SESSION_ID",    args = function() return { code, "SESSION_ID" } end },
                { name = "code,USER_ID",       args = function() return { code, lp.UserId } end },
                { name = "{code}",             args = function() return { { code = code } } end },
                { name = "{code,userId,ts}",   args = function() return { { code = code, userId = lp.UserId, ts = os.time() } } end },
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
                upd()
                task.wait(0.3)
            end
            state.probeBusy = false
            upd()
        end)
    end

    onEnabled = function()
        state.msg = "on"
        pcall(scanRemotes)
        if state.btn then task.spawn(function() scanButtonUps(state.btn) end) end
    end
    onProbe = runProbe

    -- ===== loop =====
    pcall(scanRemotes)
    task.spawn(function()
        while not CTX.stop do
            local ok, err = pcall(function()
                if not state.on then return end
                local now = os.clock()
                if now - state.lastScan > 0.4 then
                    state.lastScan = now
                    local box, btn = findRedeemUI()
                    if box then state.box = box end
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
            end)
            if not ok then
                state.msg = "ERR " .. tostring(err)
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
else
    print("[RP] ready")
end
