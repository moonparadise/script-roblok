--!nonstrict
-- redeem_probe.lua — v6: deep upvalue dump (getupvalues), deep scan 6 level,
--   semua remote RS masuk kandidat, TRYALL + dispatcher UUID, reply capture, DIAG gaya ride_obf
-- PENTING: pakai URL RAW, bukan halaman github.com/.../blob/...
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/moonparadise/script-roblok/main/redeem_probe.lua"))()
-- Atau paste langsung seluruh kode ini ke executor.
print("[RP] loading...")

local function __main()
    local Players = game:GetService("Players")
    local RS = game:GetService("ReplicatedStorage")
    local RF = game:GetService("ReplicatedFirst")
    local UIS = game:GetService("UserInputService")
    local lp = Players.LocalPlayer
    local pg = lp:WaitForChild("PlayerGui", 10)
    if not pg then
        warn("[RP] PlayerGui tidak ditemukan")
        return
    end
    local genv = (type(getgenv) == "function" and getgenv()) or _G

    local old = genv.RedeemProbe
    if type(old) == "table" then
        pcall(function() old.stop = true end)
        if type(old.conns) == "table" then
            for _, c in ipairs(old.conns) do pcall(function() c:Disconnect() end) end
        end
        if old.gui and old.gui.Parent then pcall(function() old.gui:Destroy() end) end
    end
    for _, n in ipairs({ "RedeemProbeGUI", "RedeemDiagGUI" }) do
        local g = pg:FindFirstChild(n)
        if g then pcall(function() g:Destroy() end) end
    end

    local CTX = { stop = false, conns = {}, gui = nil }
    genv.RedeemProbe = CTX

    local EVENTS = {}
    local function logEv(s)
        s = tostring(s)
        local line = ("%7.1f %s"):format(os.clock() % 10000, s)
        table.insert(EVENTS, line)
        if #EVENTS > 150 then table.remove(EVENTS, 1) end
        pcall(print, "[RP] " .. s)
    end

    local UI_KW = { "redeem", "promo", "voucher", "gift", "kode", "code" }
    local BTN_KW = { "redeem", "claim", "tukar", "klaim", "submit", "enter", "apply" }
    local REMOTE_KW = { "redeem", "code", "promo", "voucher", "gift", "kode" }
    local FLAG_KW = { "redeem", "redeemed", "claimed", "used", "promo", "voucher", "code", "gift", "kode" }

    local state = {
        on = false, code = nil, remote = nil, remoteName = "-",
        fires = 0, msg = "", lastReply = "", lastReplyKind = "-",
        lastRet = "", probeBusy = false, probeLog = {},
        hitVariant = "-", cands = {}, candMap = {}, remoteByName = {},
        rsRemotes = {}, rsRFs = {}, replies = {}, replyHooked = {},
        replyCount = {}, hooked = {}, uiBox = nil, uiBtn = nil, origText = nil,
        rsScanned = false, rsScanning = false,
        clearedTotal = 0, reenabledTotal = 0, reenabledSeen = {},
        lastFlagSig = "", lastErr = "", lastScan = 0, lastClear = 0,
        lastFire = 0, lastUpd = 0, scanLogs = 0,
        candIdx = 1, userPick = false, confident = false,
        upRemotes = {}, upDump = {}, upLogs = 0,
        lastBoxText = nil, lastBoxT = 0, boxHooked = nil,
        warnedConf = false, dumpDone = {}, autoDumps = 0,
        tryAllBusy = false,
    }
    local setupErrText = ""

    local function kwHit(s, list)
        s = string.lower(tostring(s or ""))
        for _, w in ipairs(list) do
            if string.find(s, w, 1, true) then return true end
        end
        return false
    end
    local function kwName(s) return kwHit(s, FLAG_KW) end

    local function btnText(b)
        local parts = {}
        pcall(function()
            if b:IsA("TextButton") and b.Text ~= "" then parts[#parts + 1] = b.Text end
            for _, ch in ipairs(b:GetDescendants()) do
                if ch:IsA("TextLabel") and ch.Text ~= "" then parts[#parts + 1] = ch.Text end
            end
        end)
        return table.concat(parts, " ")
    end

    local function isRemote(inst)
        if inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") then return true end
        local ok, r = pcall(function() return inst:IsA("UnreliableRemoteEvent") end)
        return ok and r
    end

    local function isEventRemote(inst)
        if inst:IsA("RemoteEvent") then return true end
        local ok, r = pcall(function() return inst:IsA("UnreliableRemoteEvent") end)
        return ok and r
    end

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
        if #s > 24 then s = string.sub(s, #s - 23) end
        return s
    end

    local function dumpVal(v, depth, seen)
        depth = depth or 0
        if depth > 2 then return tostring(v) end
        local t = typeof(v)
        if t == "table" then
            seen = seen or {}
            if seen[v] then return "{...}" end
            seen[v] = true
            local parts = {}
            local n = 0
            pcall(function()
                for k, val in pairs(v) do
                    n = n + 1
                    if n > 12 then parts[#parts + 1] = "..."; break end
                    parts[#parts + 1] = tostring(k) .. "=" .. dumpVal(val, depth + 1, seen)
                end
            end)
            return "{" .. table.concat(parts, ", ") .. "}"
        elseif t == "Instance" then
            return v:GetFullName()
        elseif t == "string" then
            return string.format("%q", v)
        else
            return tostring(v)
        end
    end

    local function dumpKeys(tbl, limit)
        local out = {}
        local n = 0
        pcall(function()
            for k, v in pairs(tbl) do
                n = n + 1
                if n > limit then out[#out + 1] = "..."; break end
                local tv = typeof(v)
                if tv == "Instance" then
                    if isRemote(v) then
                        out[#out + 1] = tostring(k) .. "->REM:" .. v.Name
                    else
                        out[#out + 1] = tostring(k) .. "->" .. tv
                    end
                elseif tv == "function" then
                    out[#out + 1] = tostring(k) .. "()"
                elseif tv == "string" then
                    out[#out + 1] = tostring(k) .. "=" .. string.format("%q", v)
                else
                    out[#out + 1] = tostring(k) .. ":" .. tv
                end
            end
        end)
        return table.concat(out, ",")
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

    -- v6: getupvalues (array nilai) dipakai dulu; fallback debug.getupvalue menangani
    -- executor yang mengembalikan value di slot pertama (b == nil)
    local function getUps(fn)
        local out = {}
        if type(getupvalues) == "function" then
            local ok, ups = pcall(getupvalues, fn)
            if ok and type(ups) == "table" and #ups > 0 then
                for i = 1, math.min(#ups, 80) do out[#out + 1] = ups[i] end
                return out
            end
        end
        if debug and debug.getupvalue then
            for i = 1, 80 do
                local ok, a, b = pcall(debug.getupvalue, fn, i)
                if not ok or a == nil then break end
                if b == nil then
                    out[#out + 1] = a
                else
                    out[#out + 1] = b
                end
            end
        end
        return out
    end

    -- v6: summarizeVal rekursif (table/fungsi beberapa level) + metatable
    local function summarizeVal(val, depth, visited, lines, prefix, budget)
        if #lines >= budget.max then return end
        if val == nil then
            lines[#lines + 1] = prefix .. "nil"
            return
        end
        local t = typeof(val)
        if t == "Instance" then
            if isRemote(val) then
                lines[#lines + 1] = prefix .. "REM:" .. val:GetFullName()
            else
                lines[#lines + 1] = prefix .. val.ClassName .. ":" .. val:GetFullName()
            end
            return
        end
        if t == "string" then
            local s = string.format("%q", val)
            if #s > 110 then s = string.sub(s, 1, 110) .. "..." end
            lines[#lines + 1] = prefix .. s
            return
        end
        if t == "number" or t == "boolean" then
            lines[#lines + 1] = prefix .. tostring(val)
            return
        end
        if t == "table" then
            if visited[val] then
                lines[#lines + 1] = prefix .. "{seen}"
                return
            end
            visited[val] = true
            if depth > 4 then
                lines[#lines + 1] = prefix .. "{...}"
                return
            end
            local keys = {}
            local n = 0
            pcall(function()
                for k in pairs(val) do
                    n = n + 1
                    if n > 24 then break end
                    keys[#keys + 1] = k
                end
            end)
            lines[#lines + 1] = prefix .. ("table(%d keys)"):format(#keys)
            for _, k in ipairs(keys) do
                local ok, v = pcall(function() return val[k] end)
                if ok then
                    summarizeVal(v, depth + 1, visited, lines, prefix .. " " .. tostring(k) .. "=", budget)
                end
                if #lines >= budget.max then return end
            end
            local ok, mt = pcall(function() return getmetatable(val) end)
            if ok and mt then
                summarizeVal(mt, depth + 1, visited, lines, prefix .. " __meta=", budget)
            end
            return
        end
        if t == "function" then
            if visited[val] then
                lines[#lines + 1] = prefix .. "fn(seen)"
                return
            end
            visited[val] = true
            if depth > 3 then
                lines[#lines + 1] = prefix .. "fn"
                return
            end
            lines[#lines + 1] = prefix .. "fn"
            for _, v in ipairs(getUps(val)) do
                summarizeVal(v, depth + 1, visited, lines, prefix .. " .up=", budget)
                if #lines >= budget.max then break end
            end
            return
        end
        lines[#lines + 1] = prefix .. t .. "=" .. tostring(val)
    end

    local function dumpUpsOf(fn, maxLines)
        local lines = {}
        local budget = { max = maxLines or 90 }
        local visited = {}
        for i, v in ipairs(getUps(fn)) do
            summarizeVal(v, 0, visited, lines, ("[%d]="):format(i), budget)
            if #lines >= budget.max then break end
        end
        return lines
    end

    local function classifyReply(s)
        local low = string.lower(tostring(s or ""))
        if string.find(low, "already", 1, true) or string.find(low, "sudah", 1, true)
            or string.find(low, "used", 1, true) or string.find(low, "terpakai", 1, true)
            or string.find(low, "claimed", 1, true) or string.find(low, "invalid", 1, true)
            or string.find(low, "tidak", 1, true) or string.find(low, "expired", 1, true) then
            return "REJECTED"
        end
        if string.find(low, "success", 1, true) or string.find(low, "berhasil", 1, true)
            or string.find(low, "received", 1, true) then
            return "OK?"
        end
        return "OTHER"
    end

    local function findRedeemUIPure()
        local box = nil
        local seen = 0
        for _, d in ipairs(pg:GetDescendants()) do
            seen = seen + 1
            if seen > 4000 then break end
            if d:IsA("TextBox") and d.Visible
                and kwHit((d.Name or "") .. " " .. (d.PlaceholderText or ""), UI_KW) then
                box = d
                break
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

    local function readFlagsSnapshot()
        local out = {}
        local function add(k, v)
            if #out < 40 then out[#out + 1] = tostring(k) .. "=" .. tostring(v) end
        end
        local targets = { lp }
        if lp.Character then table.insert(targets, lp.Character) end
        for _, t in ipairs(targets) do
            local ok, attrs = pcall(function() return t:GetAttributes() end)
            if ok and attrs then
                for k, v in pairs(attrs) do
                    if kwName(k) then add(t.Name .. ".attr." .. k, v) end
                end
            end
        end
        for _, root in ipairs({ lp, pg }) do
            local ok, list = pcall(function() return root:GetDescendants() end)
            if ok and list then
                local n = 0
                for _, d in ipairs(list) do
                    n = n + 1
                    if n > 2500 then break end
                    if (d:IsA("BoolValue") or d:IsA("IntValue")
                        or d:IsA("NumberValue") or d:IsA("StringValue")) and kwName(d.Name) then
                        add(d:GetFullName(), d.Value)
                    end
                end
            end
        end
        return out
    end

    local upd, showDiag, diagText
    local onEnabled, onProbe, onClearNow, onNext, onTry, onDumpUp, onTryAll

    showDiag = function(text, secs)
        secs = secs or 5
        pcall(print, "[DIAG]\n" .. text)
        pcall(function() writefile("diag_output.txt", text) end)
        local oldD = pg:FindFirstChild("RedeemDiagGUI")
        if oldD then oldD:Destroy() end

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
        hdr.Text = ("DIAG — auto-close %ds — scroll / COPY"):format(secs)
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
            pcall(function() writefile("diag_output.txt", text) end)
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

    diagText = function()
        local L = {}
        L[#L + 1] = ("place=%d  %s  redeem v6"):format(game.PlaceId, os.date("%H:%M:%S"))
        if setupErrText ~= "" then L[#L + 1] = "SETUP ERR: " .. setupErrText end
        if state.lastErr ~= "" then L[#L + 1] = "LAST ERR: " .. state.lastErr end
        L[#L + 1] = ("cash=%s toggle=%s fires=%d cleared=%d reenabledBtns=%d autoDumps=%d"):format(
            tostring(getCash()), state.on and "ON" or "OFF", state.fires,
            state.clearedTotal, state.reenabledTotal, state.autoDumps)
        L[#L + 1] = ("remote=%s code=%s"):format(tostring(state.remoteName), tostring(state.code or "-"))
        L[#L + 1] = ("candIdx=%d/%d userPick=%s confident=%s tryAll=%s"):format(
            state.candIdx, #state.cands, tostring(state.userPick),
            tostring(state.confident), tostring(state.tryAllBusy))
        L[#L + 1] = ("lastRet=%s"):format(tostring(state.lastRet ~= "" and state.lastRet or "-"))
        L[#L + 1] = ("lastReply[%s]=%s"):format(tostring(state.lastReplyKind), tostring(state.lastReply))
        L[#L + 1] = ("hitVariant=%s probeBusy=%s"):format(tostring(state.hitVariant), tostring(state.probeBusy))
        L[#L + 1] = ""

        local box, btn = state.uiBox, state.uiBtn
        if not box or not box.Parent then
            local okb, bb = pcall(findRedeemUIPure)
            if okb and bb then box = bb end
        end
        if not btn or not btn.Parent then
            local okb, _, b2 = pcall(findRedeemUIPure)
            if okb and b2 then btn = b2 end
        end
        if box then
            L[#L + 1] = ("UIBOX: %s vis=%s edit=%s text=[%s]"):format(
                box:GetFullName(), tostring(box.Visible), tostring(box.TextEditable), tostring(box.Text))
        else
            L[#L + 1] = "UIBOX: -"
        end
        if btn then
            L[#L + 1] = ("UIBTN: %s vis=%s active=%s text=[%s]"):format(
                btn:GetFullName(), tostring(btn.Visible), tostring(btn.Active),
                tostring(btn:IsA("TextButton") and btn.Text or btn.Name))
        else
            L[#L + 1] = "UIBTN: -"
        end
        L[#L + 1] = ""

        local okf, flags = pcall(readFlagsSnapshot)
        if okf and flags then
            L[#L + 1] = ("FLAGS (%d): %s"):format(#flags, table.concat(flags, " | "))
        else
            L[#L + 1] = "FLAGS: scan err"
        end
        L[#L + 1] = ""

        L[#L + 1] = ("CANDS (%d):"):format(#state.cands)
        for i, c in ipairs(state.cands) do
            if i > 25 then break end
            L[#L + 1] = ("  %d) %d %s [%s]"):format(i, c.score, c.name, c.src)
        end
        L[#L + 1] = ""

        L[#L + 1] = ("RS REMOTES (%d): %s"):format(#state.rsRemotes, table.concat(state.rsRemotes, " | "))
        L[#L + 1] = ("RS RFs (%d): %s"):format(#state.rsRFs, table.concat(state.rsRFs, " | "))
        L[#L + 1] = ""

        L[#L + 1] = ("UPREMOTES (%d): %s"):format(#state.upRemotes, table.concat(state.upRemotes, " | "))
        L[#L + 1] = ("UPDUMP (%d lines):"):format(#state.upDump)
        for i, s in ipairs(state.upDump) do
            if i > 70 then break end
            L[#L + 1] = "  " .. s
        end
        L[#L + 1] = ""

        L[#L + 1] = ("CAPS: getconnections=%s getupvalues=%s firesignal=%s setclipboard=%s"):format(
            tostring(type(getconnections) == "function"),
            tostring(type(getupvalues) == "function" or (debug and debug.getupvalue ~= nil)),
            tostring(type(firesignal) == "function"),
            tostring(type(setclipboard) == "function"))
        L[#L + 1] = ""

        if #state.replies > 0 then
            L[#L + 1] = "REPLIES:"
            for i, r in ipairs(state.replies) do
                if i > 8 then break end
                L[#L + 1] = "  " .. r
            end
        end
        if #state.probeLog > 0 then
            L[#L + 1] = "PROBE:"
            for i, r in ipairs(state.probeLog) do
                if i > 10 then break end
                L[#L + 1] = "  " .. r
            end
        end
        L[#L + 1] = ""
        L[#L + 1] = ("EVENTS (%d):"):format(#EVENTS)
        local startI = math.max(1, #EVENTS - 99)
        for i = startI, #EVENTS do
            L[#L + 1] = "  " .. EVENTS[i]
        end
        return table.concat(L, "\n")
    end

    -- ===== GUI panel =====
    local gui = Instance.new("ScreenGui")
    gui.Name = "RedeemProbeGUI"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 50
    gui.Parent = pg
    CTX.gui = gui

    local fr = Instance.new("Frame", gui)
    fr.Size = UDim2.new(0, 236, 0, 200)
    fr.Position = UDim2.new(1, -248, 0, 314)
    fr.BackgroundColor3 = Color3.fromRGB(60, 15, 15)
    fr.BackgroundTransparency = 0.25
    fr.Active = false
    local cr = Instance.new("UICorner", fr)
    cr.CornerRadius = UDim.new(0, 8)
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
    dgh.TextSize = 16
    dgh.Font = Enum.Font.GothamBold
    dgh.Active = true

    local function mkBtn(text, x, y, w, color, fn)
        local b = Instance.new("TextButton", fr)
        b.Size = UDim2.new(0, w, 0, 26)
        b.Position = UDim2.new(0, x, 0, y)
        b.BackgroundColor3 = color
        b.BackgroundTransparency = 0.12
        b.Text = text
        b.TextColor3 = Color3.new(1, 1, 1)
        b.TextSize = 10
        b.Font = Enum.Font.GothamBold
        b.AutoButtonColor = false
        local cc = Instance.new("UICorner", b)
        cc.CornerRadius = UDim.new(0, 6)
        b.MouseButton1Click:Connect(fn)
        return b
    end

    local toggle = mkBtn("REDEEM OFF", 24, 4, 104, Color3.fromRGB(170, 45, 45), function()
        state.on = not state.on
        state.lastFire = 0
        state.warnedConf = false
        state.msg = state.on and "on" or "off"
        logEv("toggle " .. (state.on and "ON" or "OFF"))
        if state.on and onEnabled then pcall(onEnabled) end
        if upd then upd() end
    end)

    local probeBtn = mkBtn("PROBE", 132, 4, 98, Color3.fromRGB(45, 65, 110), function()
        if onProbe then pcall(onProbe) end
    end)

    local diagBtn = mkBtn("DIAG", 24, 34, 54, Color3.fromRGB(45, 45, 90), function()
        if showDiag and diagText then
            pcall(function() showDiag(diagText(), 5) end)
        end
    end)

    local clearBtn = mkBtn("CLEAR", 82, 34, 50, Color3.fromRGB(45, 85, 55), function()
        if onClearNow then pcall(onClearNow) end
    end)

    local nextBtn = mkBtn("NEXT", 136, 34, 46, Color3.fromRGB(70, 60, 35), function()
        if onNext then pcall(onNext) end
    end)

    local tryBtn = mkBtn("TRY", 186, 34, 42, Color3.fromRGB(45, 65, 110), function()
        if onTry then pcall(onTry) end
    end)

    local dumpBtn = mkBtn("DUMPUP", 24, 62, 100, Color3.fromRGB(60, 45, 90), function()
        if onDumpUp then pcall(onDumpUp) end
    end)

    local tryAllBtn = mkBtn("TRYALL", 128, 62, 100, Color3.fromRGB(90, 60, 40), function()
        if onTryAll then pcall(onTryAll) end
    end)

    local stt = Instance.new("TextLabel", fr)
    stt.Size = UDim2.new(1, -12, 0, 100)
    stt.Position = UDim2.new(0, 6, 0, 94)
    stt.BackgroundTransparency = 1
    stt.Text = "siap"
    stt.TextColor3 = Color3.fromRGB(255, 150, 150)
    stt.TextSize = 9
    stt.Font = Enum.Font.Code
    stt.TextXAlignment = Enum.TextXAlignment.Left
    stt.TextYAlignment = Enum.TextYAlignment.Top
    stt.TextWrapped = true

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

    upd = function()
        local onCol = Color3.fromRGB(35, 145, 75)
        local offCol = Color3.fromRGB(170, 45, 45)
        local col = state.on and onCol or offCol
        toggle.BackgroundColor3 = col
        toggle.Text = state.on and "REDEEM ON" or "REDEEM OFF"
        stk.Color = col
        fr.BackgroundColor3 = state.on and Color3.fromRGB(10, 45, 25) or Color3.fromRGB(60, 15, 15)
        stt.TextColor3 = state.on and Color3.fromRGB(120, 255, 170) or Color3.fromRGB(255, 150, 150)
        local cs = getCash()
        local line1 = ("%s rem:%s code:%s x%d"):format(
            state.on and "ON " or "OFF",
            short(state.remoteName), short(state.code or "-"), state.fires)
        local line2 = ("RM:%s clr:%d cand %d/%d %s"):format(
            cs ~= nil and tostring(cs) or "-", state.clearedTotal,
            state.candIdx, math.max(1, #state.cands),
            state.userPick and "PICK" or (state.confident and "CONF" or "LOW"))
        local rl = state.lastReply ~= "" and state.lastReply or (state.lastRet ~= "" and state.lastRet or "-")
        local line3 = "rep/ret:" .. short(rl)
        local line4 = state.msg ~= "" and state.msg or ""
        stt.Text = line1 .. "\n" .. line2 .. "\n" .. line3 .. "\n" .. line4
    end

    upd()

    -- ===== setup =====
    local setupOk, setupErr = pcall(function()
        local ownFns = setmetatable({}, { __mode = "k" })

        local function tryInvoke(remote, waitT, ...)
            local args = { ... }
            local n = select("#", ...)
            local done = false
            local okf, ret
            task.spawn(function()
                okf, ret = pcall(function()
                    if remote:IsA("RemoteFunction") then
                        return remote:InvokeServer(table.unpack(args, 1, n))
                    else
                        remote:FireServer(table.unpack(args, 1, n))
                        return nil
                    end
                end)
                done = true
            end)
            local dl = os.clock() + (waitT or 0.5)
            while not done and os.clock() < dl do task.wait(0.03) end
            return done, okf, ret
        end

        local function fireWith(remote, ...)
            local done, okf, ret = tryInvoke(remote, 0.6, ...)
            if done and not okf then
                state.lastErr = "fire: " .. tostring(ret)
                logEv("fire err " .. tostring(ret))
                return false, ret
            end
            if ret ~= nil then
                local s = dumpVal(ret)
                state.lastRet = s
                logEv("ret " .. remote.Name .. " = " .. s)
            end
            return true, ret
        end

        local function attachReply(remote)
            if state.replyHooked[remote] then return end
            if not isEventRemote(remote) then return end
            state.replyHooked[remote] = true
            pcall(function()
                local c = remote.OnClientEvent:Connect(function(...)
                    local parts = {}
                    local n = select("#", ...)
                    for i = 1, math.min(n, 4) do
                        parts[#parts + 1] = tostring(select(i, ...))
                    end
                    local s = table.concat(parts, " | ")
                    state.lastReply = s
                    state.lastReplyKind = classifyReply(s)
                    table.insert(state.replies, 1, remote.Name .. ": " .. s)
                    if #state.replies > 8 then table.remove(state.replies) end
                    local cnt = (state.replyCount[remote] or 0) + 1
                    state.replyCount[remote] = cnt
                    if cnt <= 3 then
                        logEv("reply " .. remote.Name .. ": " .. s)
                    end
                    if upd then upd() end
                end)
                table.insert(CTX.conns, c)
            end)
        end

        local function sortCands()
            table.sort(state.cands, function(a, b)
                if a.score == b.score then return a.name < b.name end
                return a.score > b.score
            end)
        end

        local function refreshTop()
            if state.userPick then return end
            local c = state.cands[1]
            if c then
                state.remote = c.remote
                state.remoteName = c.name
                state.candIdx = 1
                state.confident = c.score >= 200
                attachReply(c.remote)
            end
        end

        local function addCandidate(remote, src, scoreOverride)
            if not remote or not remote.Parent then return end
            if not isRemote(remote) then return end
            attachReply(remote)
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
                    ex.src = src
                    sortCands()
                    if sc >= 400 then state.userPick = false end
                    refreshTop()
                end
                return
            end
            local c = { remote = remote, name = full, score = sc, src = src }
            state.candMap[remote] = c
            table.insert(state.cands, c)
            sortCands()
            if sc >= 400 then state.userPick = false end
            refreshTop()
            if state.scanLogs < 40 then
                state.scanLogs = state.scanLogs + 1
                logEv(("cand +%d %s (%s)"):format(sc, full, src))
            end
            if upd then upd() end
        end

        local function recordUpRemote(v, keyName)
            if #state.upRemotes >= 80 then return end
            local s = (keyName and (tostring(keyName) .. "=") or "") .. v:GetFullName()
            table.insert(state.upRemotes, s)
        end

        -- v6: deep scan table & function (6 level)
        local function scanVal(v, src, budget, depth, visited, keyName)
            if v == nil then return end
            budget.n = budget.n + 1
            if budget.n > budget.max then return end
            local t = typeof(v)
            if t == "Instance" then
                if isRemote(v) then
                    recordUpRemote(v, keyName)
                    local sc = nil
                    if keyName and kwHit(keyName, REMOTE_KW) then
                        sc = 400 + (src == "upval" and 100 or 0)
                        logEv(("KEYMATCH %s -> %s (%s)"):format(tostring(keyName), v:GetFullName(), src))
                    end
                    addCandidate(v, src, sc)
                end
                return
            end
            if t == "string" then
                if #v >= 3 and #v <= 80 then
                    local r = state.remoteByName[string.lower(v)]
                    if r then addCandidate(r, src .. "/str") end
                end
                return
            end
            if t == "table" and depth < 6 then
                if not visited[v] then
                    visited[v] = true
                    local n = 0
                    for k, val in pairs(v) do
                        n = n + 1
                        if n > 40 then break end
                        scanVal(val, src, budget, depth + 1, visited, tostring(k))
                    end
                    local ok, mt = pcall(function() return getmetatable(v) end)
                    if ok and mt then
                        scanVal(mt, src, budget, depth + 1, visited, nil)
                    end
                end
            elseif t == "function" and depth < 6 then
                if not visited[v] then
                    visited[v] = true
                    for _, val in ipairs(getUps(v)) do
                        scanVal(val, src, budget, depth + 1, visited, nil)
                    end
                end
            end
        end

        local function scanButtonUps(btn)
            if type(getconnections) ~= "function" then return end
            local budget = { n = 0, max = 9000 }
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
                                    scanVal(val, "upval", budget, 1, visited, nil)
                                end
                            end
                        end
                    end
                end
            end
        end

        local function dumpFnsOfBtn(btn, maxLines)
            local lines = {}
            if type(getconnections) ~= "function" then
                lines[#lines + 1] = "no getconnections"
                return lines
            end
            local budget = maxLines or 90
            for _, sn in ipairs({ "MouseButton1Click", "Activated", "MouseButton1Down", "InputBegan" }) do
                local sig = nil
                pcall(function() sig = btn[sn] end)
                if sig then
                    local cs = getConns(sig)
                    lines[#lines + 1] = ("sig=%s conns=%d"):format(sn, #cs)
                    for _, conn in ipairs(cs) do
                        local fn = connFn(conn)
                        if type(fn) == "function" and not ownFns[fn] then
                            local ups = dumpUpsOf(fn, budget)
                            for _, l in ipairs(ups) do
                                lines[#lines + 1] = sn .. " " .. l
                                if #lines >= budget then return lines end
                            end
                        end
                    end
                end
            end
            return lines
        end

        local function dumpNearby(btn, box, maxLines)
            local lines = {}
            local budget = maxLines or 120
            local function addAll(l)
                for _, s in ipairs(l) do
                    lines[#lines + 1] = s
                    if #lines >= budget then return end
                end
            end
            if btn then
                lines[#lines + 1] = "# " .. btn:GetFullName()
                addAll(dumpFnsOfBtn(btn, budget))
            end
            if box then
                local parent = box.Parent
                local depth = 0
                while parent and parent ~= pg and depth < 3 do
                    local cnt = 0
                    for _, d in ipairs(parent:GetDescendants()) do
                        if d:IsA("GuiButton") then
                            cnt = cnt + 1
                            if cnt > 4 or #lines >= budget then break end
                            if d ~= btn then
                                lines[#lines + 1] = "# " .. d:GetFullName()
                                addAll(dumpFnsOfBtn(d, budget))
                            end
                        end
                    end
                    parent = parent.Parent
                    depth = depth + 1
                end
            end
            return lines
        end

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
                                if d:IsA("RemoteFunction") and #state.rsRFs < 80 then
                                    state.rsRFs[#state.rsRFs + 1] = d:GetFullName()
                                end
                                -- v6: SEMUA remote masuk kandidat (skor dasar 10)
                                addCandidate(d, "rs")
                                if kwHit(full, REMOTE_KW) then
                                    if #state.rsRemotes < 40 then
                                        state.rsRemotes[#state.rsRemotes + 1] = d:GetFullName()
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
                state.rsScanned = true
                state.rsScanning = false
                if not okr then
                    state.lastErr = "rs scan: " .. tostring(errr)
                    logEv("rs scan err " .. tostring(errr))
                end
                logEv(("rs scan done, cand %d, rfs %d"):format(#state.cands, #state.rsRFs))
            end)
        end

        local function getCodeFrom(box)
            if not box or not box.Parent then return nil end
            local txt = tostring(box.Text or "")
            txt = txt:gsub("^%s+", ""):gsub("%s+$", "")
            if txt == "" then return nil end
            return txt
        end

        local function hookBox(box)
            if not box or state.boxHooked == box then return end
            state.boxHooked = box
            pcall(function()
                local c = box:GetPropertyChangedSignal("Text"):Connect(function()
                    local txt = tostring(box.Text or "")
                    txt = txt:gsub("^%s+", ""):gsub("%s+$", "")
                    if txt ~= "" then
                        state.lastBoxText = txt
                        state.lastBoxT = os.clock()
                    end
                end)
                table.insert(CTX.conns, c)
            end)
        end

        local function hookButton(btn, box)
            state.uiBtn = btn
            if box then
                state.uiBox = box
                hookBox(box)
            end
            if not state.origText and btn:IsA("TextButton") and btn.Text ~= "" then
                state.origText = btn.Text
            end
            if state.hooked[btn] then return end
            state.hooked[btn] = true
            local onClick = function()
                local code = getCodeFrom(state.uiBox or box)
                if not code and state.lastBoxText and (os.clock() - state.lastBoxT) < 3 then
                    code = state.lastBoxText
                end
                if not code then return end
                state.code = code
                logEv("code captured: " .. code)
                task.spawn(function()
                    local lines = dumpNearby(btn, state.uiBox, 120)
                    state.upDump = lines
                    for _, l in ipairs(lines) do logEv("UP " .. l) end
                    scanButtonUps(btn)
                    scanRemotes()
                end)
                if upd then upd() end
            end
            ownFns[onClick] = true
            local c1 = btn.MouseButton1Click:Connect(onClick)
            local c2 = btn.Activated:Connect(onClick)
            table.insert(CTX.conns, c1)
            table.insert(CTX.conns, c2)
            logEv("hooked button: " .. string.lower(btnText(btn) .. " " .. btn.Name))
            if not state.dumpDone[btn] then
                state.dumpDone[btn] = true
                task.spawn(function()
                    task.wait(0.1)
                    local lines = dumpNearby(btn, state.uiBox, 120)
                    state.upDump = lines
                    state.autoDumps = state.autoDumps + 1
                    logEv(("autodump %s lines=%d"):format(btn.Name, #lines))
                    for _, l in ipairs(lines) do logEv("UPA " .. l) end
                    scanButtonUps(btn)
                end)
            end
            if upd then upd() end
        end

        local function reenableUI()
            local btn = state.uiBtn
            if btn and btn.Parent then
                pcall(function()
                    if not btn.Visible then btn.Visible = true end
                    if not btn.Active then btn.Active = true end
                    if btn:IsA("TextButton") and state.origText and btn.Text ~= state.origText then
                        btn.Text = state.origText
                    end
                end)
            end
            local box = state.uiBox
            if box and box.Parent then
                pcall(function()
                    box.TextEditable = true
                    box.Active = true
                end)
            end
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
                        local okp = true
                        local depth = 0
                        while p and p ~= pg and depth < 6 do
                            if p:IsA("GuiObject") and not p.Visible then okp = false; break end
                            p = p.Parent
                            depth = depth + 1
                        end
                        if okp then
                            pcall(function() d.Visible = true end)
                            pcall(function() if not d.Active then d.Active = true end end)
                            local key = d:GetFullName()
                            if not state.reenabledSeen[key] then
                                state.reenabledSeen[key] = true
                                state.reenabledTotal = state.reenabledTotal + 1
                                logEv("reenabled hidden btn: " .. tostring(d.Name))
                            end
                        end
                    end
                end
            end
        end

        local function clearFlags()
            local cleared = {}
            local targets = { lp }
            if lp.Character then table.insert(targets, lp.Character) end
            for _, t in ipairs(targets) do
                local ok, attrs = pcall(function() return t:GetAttributes() end)
                if ok and attrs then
                    for k, v in pairs(attrs) do
                        if kwName(k) then
                            pcall(function() t:SetAttribute(k, nil) end)
                            cleared[#cleared + 1] = t.Name .. ".attr." .. k .. "=" .. tostring(v)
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
                        if n > 2500 then break end
                        if (d:IsA("BoolValue") or d:IsA("IntValue")
                            or d:IsA("NumberValue") or d:IsA("StringValue")) and kwName(d.Name) then
                            local before = d.Value
                            pcall(function()
                                if d:IsA("BoolValue") then d.Value = false
                                elseif d:IsA("StringValue") then d.Value = ""
                                else d.Value = 0 end
                            end)
                            if tostring(before) ~= tostring(d.Value) then
                                cleared[#cleared + 1] = d:GetFullName() .. "(" .. tostring(before) .. ")"
                            end
                        end
                    end
                end
            end
            if #cleared > 0 then
                state.clearedTotal = state.clearedTotal + #cleared
                local sig = table.concat(cleared, ",")
                if sig ~= state.lastFlagSig then
                    state.lastFlagSig = sig
                    logEv("flags cleared: " .. sig)
                end
            end
            return #cleared
        end

        local function runProbe()
            if state.probeBusy then return end
            if not state.remote or not state.code then
                state.msg = "probe: belum ada remote/code"
                logEv(state.msg)
                if upd then upd() end
                return
            end
            state.probeBusy = true
            logEv("probe start " .. tostring(state.remoteName))
            task.spawn(function()
                local r = state.remote
                local code = state.code
                local variants = {
                    { name = "code",             args = function() return { code } end },
                    { name = "code,1",           args = function() return { code, 1 } end },
                    { name = "code,time",        args = function() return { code, os.time() } end },
                    { name = "code,SESSION_ID",  args = function() return { code, "SESSION_ID" } end },
                    { name = "code,USER_ID",     args = function() return { code, lp.UserId } end },
                    { name = "{code}",           args = function() return { { code = code } } end },
                    { name = "redeem,code",      args = function() return { "redeem", code } end },
                    { name = "RedeemCode,code",  args = function() return { "RedeemCode", code } end },
                }
                for _, v in ipairs(variants) do
                    if CTX.stop then break end
                    local before = getCash()
                    local repBefore = #state.replies
                    local a = v.args()
                    local done, okf, ret = tryInvoke(r, 0.5, table.unpack(a, 1, #a))
                    task.wait(0.15)
                    local after = getCash()
                    local delta = (before ~= nil and after ~= nil) and (after - before) or nil
                    local repNew = #state.replies - repBefore
                    local rtxt = ret ~= nil and dumpVal(ret) or (done and "fired" or "yield")
                    local line = ("%s ok=%s dRM=%s rep=%d ret=%s"):format(
                        v.name, tostring(done and okf), tostring(delta), repNew, tostring(rtxt))
                    table.insert(state.probeLog, 1, line)
                    if #state.probeLog > 10 then table.remove(state.probeLog) end
                    logEv("probe " .. line)
                    if delta and delta > 0 then
                        state.hitVariant = v.name
                        state.confident = true
                        logEv("PROBE HIT " .. v.name .. " dRM=" .. tostring(delta))
                    end
                    if upd then upd() end
                    task.wait(0.2)
                end
                state.probeBusy = false
                if upd then upd() end
            end)
        end

        onEnabled = function()
            state.msg = "on"
            state.warnedConf = false
            pcall(scanRemotes)
            if state.uiBtn then
                task.spawn(function() scanButtonUps(state.uiBtn) end)
            end
            clearFlags()
            reenableUI()
            reenableHiddenBtns()
            state.lastFire = 0
            if upd then upd() end
        end

        onProbe = function() runProbe() end

        onClearNow = function()
            local n = clearFlags()
            reenableUI()
            reenableHiddenBtns()
            state.msg = "clear " .. tostring(n)
            logEv("manual clear " .. tostring(n))
            if upd then upd() end
        end

        onNext = function()
            if #state.cands == 0 then
                state.msg = "no cands"
                if upd then upd() end
                return
            end
            state.candIdx = state.candIdx % #state.cands + 1
            local c = state.cands[state.candIdx]
            state.remote = c.remote
            state.remoteName = c.name
            state.userPick = true
            state.confident = c.score >= 200
            state.warnedConf = false
            logEv(("pick %d/%d %s (score %d)"):format(state.candIdx, #state.cands, c.name, c.score))
            attachReply(c.remote)
            if upd then upd() end
        end

        onTry = function()
            if not state.remote or not state.code then
                state.msg = "try: belum ada remote/code"
                logEv(state.msg)
                if upd then upd() end
                return
            end
            state.userPick = true
            state.warnedConf = false
            local before = getCash()
            local repBefore = #state.replies
            local ok, ret = fireWith(state.remote, state.code)
            task.wait(0.6)
            local after = getCash()
            local delta = (before ~= nil and after ~= nil) and (after - before) or nil
            local repNew = #state.replies - repBefore
            state.msg = ("try %s ok=%s dRM=%s rep=%d"):format(
                short(state.remoteName), tostring(ok), tostring(delta), repNew)
            logEv(state.msg)
            if delta and delta > 0 then
                state.hitVariant = "TRY"
                state.confident = true
                logEv("TRY HIT dRM=" .. tostring(delta))
            end
            if upd then upd() end
        end

        onDumpUp = function()
            local box, btn = state.uiBox, state.uiBtn
            if not btn or not btn.Parent then
                local b2, c2 = findRedeemUIPure()
                if not box or not box.Parent then
                    box = b2
                    state.uiBox = box
                    if box then hookBox(box) end
                end
                if not btn or not btn.Parent then
                    btn = c2
                    state.uiBtn = btn
                end
            end
            if not btn then
                state.msg = "dump: no redeem btn (buka Shop>Codes)"
                logEv(state.msg)
                if upd then upd() end
                return
            end
            local lines = dumpNearby(btn, box, 140)
            state.upDump = lines
            for _, l in ipairs(lines) do logEv("UP " .. l) end
            state.msg = ("updump %d lines"):format(#lines)
            logEv(state.msg)
            scanButtonUps(btn)
            if upd then upd() end
        end

        onTryAll = function()
            if state.tryAllBusy then return end
            if not state.code then
                state.msg = "tryall: belum ada code (klik Redeem dulu)"
                logEv(state.msg)
                if upd then upd() end
                return
            end
            if #state.cands == 0 then
                state.msg = "tryall: no cands"
                logEv(state.msg)
                if upd then upd() end
                return
            end
            state.tryAllBusy = true
            logEv("tryall start, cands " .. #state.cands)
            if upd then upd() end
            task.spawn(function()
                local SKIPW = { "admin","staff","announce","freecam","nametag","gauge","ragdoll",
                    "damper","gasstation","dyno","auction","exhaust","catalog","equip","preview",
                    "cancel","snowball","avalanche","countdown","intro","xmas","logan","abuse",
                    "panel","warp","teleport","bikestands","backfire","showown","giver","serial",
                    "cashmanager","restart","npc","bikeaudio","relay","tyre","blowout","barrier",
                    "deathwobble","freecamfocus","ridestate","tutorial","customization","notification" }
                local function skipName(nm)
                    local low = string.lower(nm)
                    for _, w in ipairs(SKIPW) do
                        if string.find(low, w, 1, true) then return true end
                    end
                    return false
                end
                local tried = 0
                local function checkHit(r, c, tag, before)
                    task.wait(0.1)
                    local after = getCash()
                    local delta = (before ~= nil and after ~= nil) and (after - before) or nil
                    if delta and delta > 0 then
                        state.remote = r
                        state.remoteName = c.name
                        state.confident = true
                        state.userPick = true
                        state.hitVariant = tag
                        logEv("TRYALL HIT " .. tag .. " " .. c.name .. " dRM=" .. tostring(delta))
                        return true
                    end
                    return false
                end
                for _, c in ipairs(state.cands) do
                    if CTX.stop or tried >= 60 then break end
                    local r = c.remote
                    if r and r.Parent and not skipName(c.name) then
                        tried = tried + 1
                        local before = getCash()
                        local done, okf, ret = tryInvoke(r, 0.32, state.code)
                        local rtxt
                        if ret ~= nil then rtxt = dumpVal(ret)
                        elseif not done then rtxt = "yield"
                        elseif r:IsA("RemoteFunction") then rtxt = "ok"
                        else rtxt = "fired" end
                        logEv(("tryall %s => dRM=%s %s"):format(short(c.name), "-", tostring(rtxt)))
                        if checkHit(r, c, "TRYALL", before) then break end
                        local lname = string.lower(c.name)
                        local isDisp = string.find(lname, "__function", 1, true) ~= nil
                            or string.find(lname, "%-%x%x%x%x%-") ~= nil
                        if isDisp then
                            for _, cmd in ipairs({ "redeem", "RedeemCode", "redeem_code", "Redeem", "redeemCode" }) do
                                if CTX.stop then break end
                                local b2 = getCash()
                                local d2, o2, r2 = tryInvoke(r, 0.32, cmd, state.code)
                                local t2 = r2 ~= nil and dumpVal(r2) or (d2 and "fired" or "yield")
                                logEv(("tryall %s cmd=%s => %s"):format(short(c.name), cmd, tostring(t2)))
                                if checkHit(r, c, "TRYALL:" .. cmd, b2) then break end
                            end
                        end
                        if upd then upd() end
                    end
                end
                state.tryAllBusy = false
                state.msg = "tryall done " .. tried
                logEv(state.msg)
                if upd then upd() end
            end)
        end

        logEv("setup ok")
        pcall(scanRemotes)

        task.spawn(function()
            while not CTX.stop do
                local ok, err = pcall(function()
                    local now = os.clock()
                    if state.on then
                        if now - state.lastScan > 0.4 then
                            state.lastScan = now
                            local box, btn = findRedeemUIPure()
                            if box then state.uiBox = box; hookBox(box) end
                            if btn then hookButton(btn, box) end
                        end
                        if not state.rsScanned and not state.rsScanning then scanRemotes() end
                        if now - state.lastClear > 1.2 then
                            state.lastClear = now
                            clearFlags()
                            reenableUI()
                            reenableHiddenBtns()
                        end
                        if state.code and state.remote and state.remote.Parent then
                            if state.confident then
                                if now - state.lastFire >= 1.5 then
                                    state.lastFire = now
                                    local rem = state.remote
                                    local code = state.code
                                    task.spawn(function()
                                        local done, okf, ret = tryInvoke(rem, 0.5, code)
                                        if done and okf then
                                            state.fires = state.fires + 1
                                            if ret ~= nil then
                                                local s = dumpVal(ret)
                                                state.lastRet = s
                                                if state.fires <= 3 or state.fires % 10 == 0 then
                                                    logEv("ret " .. rem.Name .. " = " .. s)
                                                end
                                            end
                                            if state.fires == 1 or state.fires % 10 == 0 then
                                                logEv(("fire #%d -> %s"):format(state.fires, rem.Name))
                                            end
                                            if upd then upd() end
                                        end
                                    end)
                                end
                            elseif not state.warnedConf then
                                state.warnedConf = true
                                logEv("no confident remote — pakai DUMPUP / NEXT+TRY / TRYALL")
                                state.msg = "pilih remote: DUMPUP / NEXT+TRY / TRYALL"
                            end
                        end
                        if now - state.lastUpd > 0.5 then
                            state.lastUpd = now
                            if upd then upd() end
                        end
                    end
                end)
                if not ok then
                    state.lastErr = "loop: " .. tostring(err)
                    if upd then pcall(upd) end
                    task.wait(0.5)
                end
                task.wait(0.15)
            end
        end)
    end)

    if not setupOk then
        setupErrText = tostring(setupErr)
        stt.Text = "SETUP ERR: " .. setupErrText
        stt.TextColor3 = Color3.fromRGB(255, 120, 120)
        logEv("SETUP ERR: " .. setupErrText)
    else
        print("[RP] ready")
    end
end

local ok, err = pcall(__main)
if not ok then
    warn("[RP] ERROR: " .. tostring(err))
else
    print("[RP] loaded")
end
