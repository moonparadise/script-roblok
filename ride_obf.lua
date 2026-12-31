--!nonstrict
-- ride_obf.lua — REPLAY LAP + PERF MAX v2 + ANTI-AFK + AUTO HOST RACE 3 LAPS + AUTO CLOSE
-- FIX: tidak teleport sebelum race selesai (End butuh RacePhase non-Running bertahan 5 detik, pakai race terkunci)
-- Pakai:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/moonparadise/script-roblok/main/ride_obf.lua?v=35"))()

local function __main()
    local Players          = game:GetService("Players")
    local RunService       = game:GetService("RunService")
    local UserInputService = game:GetService("UserInputService")
    local HttpService      = game:GetService("HttpService")
    local Lighting         = game:GetService("Lighting")

    local lp = Players.LocalPlayer
    local pg = lp:WaitForChild("PlayerGui")

    local genv = (type(getgenv) == "function" and getgenv()) or _G

    ---------------------------------------------------------------
    -- 0) bersihkan instance dari eksekusi sebelumnya
    ---------------------------------------------------------------
    for _, n in ipairs({"ReplayGUI","MiniRec","LoadDebugGUI","LoadResultGUI","FetchTestGUI","LineTestGUI","FileCheckGUI"}) do
        local g = pg:FindFirstChild(n)
        if g then g:Destroy() end
    end

    local prev = genv.BRAInfection
    if type(prev) == "table" then
        pcall(function() prev.stop = true end)
        pcall(function()
            local ps = prev.state
            if ps then ps.rec = false; ps.wait = false; ps.stop = true end
        end)
        pcall(function() if prev.gui and prev.gui.Parent then prev.gui:Destroy() end end)
        if type(prev.conns) == "table" then
            for _, c in ipairs(prev.conns) do pcall(function() c:Disconnect() end) end
        end
    end

    local CTX = { stop = false, conns = {}, gui = nil, state = nil }
    genv.BRAInfection = CTX

    local function each(root, f)
        for _, d in ipairs(root:GetDescendants()) do f(d) end
    end

    ---------------------------------------------------------------
    -- 1) PERF MAX v2
    ---------------------------------------------------------------
    pcall(function() settings().RenderSettings.QualityLevel = 1 end)
    pcall(function()
        UserSettings():GetService("UserGameSettings").SavedQualityLevel = Enum.SavedQualityLevel.Level01
    end)

    each(Lighting, function(d)
        if d:IsA("PostEffect") then
            pcall(function() d.Enabled = false end)
        elseif d:IsA("Atmosphere") then
            pcall(function() d.Density = 0; d.Haze = 0 end)
        elseif d:IsA("Clouds") then
            pcall(function() d.Cover = 0; d.Density = 0 end)
        end
    end)

    pcall(function()
        Lighting.GlobalShadows = false
        Lighting.EnvironmentDiffuseScale = 0
        Lighting.EnvironmentSpecularScale = 0
    end)

    local FX = {
        ParticleEmitter = true, Trail = true, Beam = true, Smoke = true, Fire = true,
        Sparkles = true, Explosion = true, Light = true, PointLight = true,
        SpotLight = true, SurfaceLight = true,
    }

    local function killFx(d)
        if FX[d.ClassName] then pcall(function() d.Enabled = false end) end
        if d:IsA("SurfaceAppearance") then pcall(function() d:Destroy() end) end
    end

    local HIDE = {"Map", "SpawnDecor_Additions", "XmasEvent", "XmasWinter", "RaceFence"}

    local function isHideName(name)
        for _, n in ipairs(HIDE) do
            if name == n then return true end
        end
        local low = name:lower()
        return string.find(low, "trees", 1, true) ~= nil
            or string.find(low, "decor", 1, true) ~= nil
            or string.find(low, "fence", 1, true) ~= nil
    end

    local function isHideRoot(inst)
        local a = inst
        while a and a ~= workspace do
            if a:IsA("Folder") or a:IsA("Model") then
                if isHideName(a.Name) then return true end
            end
            a = a.Parent
        end
        return false
    end

    local function protected(d)
        local n = d:GetFullName()
        if string.find(n, "Checkpoints", 1, true) or string.find(n, "StartingArea", 1, true) then
            return true
        end
        local low = d.Name:lower()
        local roadName = string.find(low, "road", 1, true)
            or string.find(low, "track", 1, true)
            or string.find(low, "jalan", 1, true)
            or string.find(low, "circuit", 1, true)
            or string.find(low, "asphalt", 1, true)
        if roadName and string.find(n, "Race", 1, true) then return true end
        return false
    end

    local function hidePart(d)
        if d:IsA("BasePart") then
            if protected(d) then return end
            pcall(function()
                d.Transparency = 1
                d.CastShadow = false
                d.CanQuery = false
                d.Material = Enum.Material.SmoothPlastic
            end)
        elseif d:IsA("Decal") or d:IsA("Texture") then
            pcall(function() d.Transparency = 1 end)
        elseif d:IsA("BillboardGui") or d:IsA("SurfaceGui") then
            pcall(function() d.Enabled = false end)
        end
    end

    local function hideTree(root)
        each(root, function(x)
            killFx(x)
            if x:IsA("BasePart") or x:IsA("Decal") or x:IsA("Texture")
                or x:IsA("BillboardGui") or x:IsA("SurfaceGui") then
                hidePart(x)
            end
        end)
    end

    local function containsRace(root)
        return root:FindFirstChild("Checkpoints", true) ~= nil
            or root:FindFirstChild("StartingArea", true) ~= nil
    end

    for _, ch in ipairs(workspace:GetChildren()) do
        pcall(function()
            if (ch:IsA("Folder") or ch:IsA("Model")) and isHideName(ch.Name) then
                if not containsRace(ch) then hideTree(ch) end
            end
        end)
    end

    each(workspace, function(d) pcall(killFx, d) end)

    local function hideOtherModel(m)
        if not m or m == lp.Character then return end
        each(m, function(x)
            if x:IsA("BasePart") then
                pcall(function()
                    x.Transparency = 1
                    x.CastShadow = false
                    x.CanQuery = false
                    x.CanCollide = false
                    x.Material = Enum.Material.SmoothPlastic
                end)
            end
            if x:IsA("Decal") or x:IsA("Texture") then
                pcall(function() x.Transparency = 1 end)
            end
            if x:IsA("BillboardGui") or x:IsA("SurfaceGui") then
                pcall(function() x.Enabled = false end)
            end
            killFx(x)
        end)
    end

    task.spawn(function()
        while not CTX.stop do
            task.wait(0.5)
            if CTX.stop then break end
            for _, pl in ipairs(Players:GetPlayers()) do
                if pl ~= lp and pl.Character then
                    pcall(hideOtherModel, pl.Character)
                end
            end
            local vf = workspace:FindFirstChild("Vehicles")
            if vf then
                for _, f in ipairs(vf:GetChildren()) do
                    if f.Name ~= lp.Name then
                        for _, m in ipairs(f:GetChildren()) do
                            if m:IsA("Model") then pcall(hideOtherModel, m) end
                        end
                    end
                end
            end
        end
    end)

    table.insert(CTX.conns, workspace.DescendantAdded:Connect(function(d)
        task.defer(function()
            if CTX.stop then return end
            pcall(function()
                killFx(d)
                if isHideRoot(d) then hidePart(d) end
            end)
        end)
    end))

    pcall(function()
        table.insert(CTX.conns, Lighting.DescendantAdded:Connect(function(d)
            pcall(killFx, d)
        end))
    end)

    ---------------------------------------------------------------
    -- 1.5) ANTI-AFK
    ---------------------------------------------------------------
    task.spawn(function()
        local VIM = game:GetService("VirtualInputManager")
        while not CTX.stop do
            task.wait(180)
            if CTX.stop then break end
            pcall(function()
                VIM:SendKeyEvent(true, Enum.KeyCode.RightShift, false, game)
                task.wait(0.05)
                VIM:SendKeyEvent(false, Enum.KeyCode.RightShift, false, game)
            end)
            pcall(function()
                VIM:SendMouseWheelEvent(0, 1)
            end)
        end
    end)

    ---------------------------------------------------------------
    -- 2) REPLAY LAP
    ---------------------------------------------------------------
    local SPEED = 1.9
    local AUTO_LAPS_OVERRIDE = 3
    local HZ, MAXT, LOOPD, SAVE = 30, 240, 0.5, "replay_lap.json"
    local S = { rec = false, play = false, wait = false, sm = {}, t0 = 0, loop = false, stop = false }
    local AUTO = { enabled = false, laps = 3, busy = false, lastPhase = nil, race = nil, endSince = nil }
    CTX.state = S

    local function getV()
        local c = lp.Character
        local h = c and c:FindFirstChildOfClass("Humanoid")
        local st = h and h.SeatPart
        if st and st:IsA("VehicleSeat") then
            local v = st:FindFirstAncestorOfClass("Model")
            if v then return v, st, c, h end
        end
        local veh = workspace:FindFirstChild("Vehicles")
        local f = veh and veh:FindFirstChild(lp.Name)
        if f then
            for _, ch in ipairs(f:GetChildren()) do
                if ch:IsA("Model") then
                    local s = ch:FindFirstChildWhichIsA("VehicleSeat", true)
                    if s then
                        if h then
                            pcall(function() h.PlatformStand = false end)
                            if s.Occupant ~= h then pcall(function() s:Sit(h) end) end
                        end
                        return ch, s, c, h
                    end
                end
            end
        end
    end

    local function nearRace(pos)
        local b, bd = nil, 1e9
        for _, d in ipairs(workspace:GetChildren()) do
            if d:IsA("Model") and d:FindFirstChild("Checkpoints") then
                local sa = d:FindFirstChild("StartingArea")
                local a = sa and sa.Position or d:GetPivot().Position
                local dd = (a - pos).Magnitude
                if dd < bd then bd = dd; b = d end
            end
        end
        return b
    end

    local function waitRun(mw)
        local dl = os.clock() + (mw or 30)
        while os.clock() < dl do
            local v = getV()
            if v then
                local r = nearRace(v:GetPivot().Position)
                if r and r:GetAttribute("RacePhase") == "Running" then return true end
            end
            task.wait(0.1)
        end
        return false
    end

    local function smp(v)
        local p = v:GetPivot()
        local q, l, u = p.Position, p.LookVector, p.UpVector
        return {
            t = os.clock() - S.t0,
            px = q.X, py = q.Y, pz = q.Z,
            lx = l.X, ly = l.Y, lz = l.Z,
            ux = u.X, uy = u.Y, uz = u.Z,
        }
    end

    local function save()
        if #S.sm == 0 then return end
        local ok, enc = pcall(function() return HttpService:JSONEncode({ samples = S.sm }) end)
        if ok then pcall(function() writefile(SAVE, enc) end) end
    end

    local function loadf()
        local ok, c = pcall(function() return readfile(SAVE) end)
        if not ok or not c then return false end
        local ok2, d = pcall(function() return HttpService:JSONDecode(c) end)
        if ok2 and d and d.samples then
            S.sm = d.samples
            return true
        end
        return false
    end

    local function freeze(veh)
        local sv = {}
        local function sp(d, p, v)
            table.insert(sv, { d, p, d[p] })
            pcall(function() d[p] = v end)
        end
        for _, d in ipairs(veh:GetDescendants()) do
            if d:IsA("VectorForce") or d:IsA("LinearVelocity") or d:IsA("AngularVelocity")
                or d:IsA("Torque") or d:IsA("AlignOrientation") or d:IsA("AlignPosition") then
                sp(d, "Enabled", false)
            elseif d:IsA("BodyGyro") or d:IsA("BodyAngularVelocity") then
                sp(d, "MaxTorque", 0)
            elseif d:IsA("BodyVelocity") or d:IsA("BodyPosition") then
                sp(d, "MaxForce", 0)
            elseif d:IsA("BodyForce") or d:IsA("BodyThrust") then
                sp(d, "Force", Vector3.zero)
            elseif d:IsA("HingeConstraint") then
                sp(d, "ActuatorType", Enum.ActuatorType.None)
            elseif d:IsA("SpringConstraint") then
                sp(d, "Enabled", false)
            end
        end
        return function()
            for i = #sv, 1, -1 do
                local e = sv[i]
                pcall(function() e[1][e[2]] = e[3] end)
            end
        end
    end

    local function replayOnce(skipFreeze)
        local v, st, c, h = getV()
        if not v or not st or #S.sm < 10 then return false end
        if h then
            pcall(function() h.PlatformStand = false end)
            if st.Occupant ~= h then
                pcall(function() st:Sit(h) end)
                task.wait(0.05)
            end
        end
        S.play = true
        local restore = nil
        if not skipFreeze then restore = freeze(v) end

        local sm = S.sm
        local n = #sm
        local t0 = os.clock()
        local i = 1
        local done = false
        local dur = sm[n].t / SPEED

        local function apply(t)
            local ts = t * SPEED
            if ts > sm[n].t then ts = sm[n].t end
            while i < n and sm[i + 1].t <= ts do i = i + 1 end
            local a = sm[i]
            local b = sm[i + 1] or a
            local sp = b.t - a.t
            local al = sp > 0 and (ts - a.t) / sp or 0
            if al < 0 then al = 0 elseif al > 1 then al = 1 end

            local pos = Vector3.new(
                a.px + (b.px - a.px) * al,
                a.py + (b.py - a.py) * al,
                a.pz + (b.pz - a.pz) * al
            )
            local lk = Vector3.new(
                a.lx + (b.lx - a.lx) * al,
                a.ly + (b.ly - a.ly) * al,
                a.lz + (b.lz - a.lz) * al
            )
            local up = Vector3.new(
                (a.ux or 0) + ((b.ux or 0) - (a.ux or 0)) * al,
                (a.uy or 1) + ((b.uy or 1) - (a.uy or 1)) * al,
                (a.uz or 0) + ((b.uz or 0) - (a.uz or 0)) * al
            )
            if lk.Magnitude < 1e-4 then lk = Vector3.new(0, 0, -1) end

            local ok, cf = pcall(function() return CFrame.lookAt(pos, pos + lk, up) end)
            if not ok then cf = CFrame.new(pos) end

            pcall(function() v:PivotTo(cf) end)
            pcall(function()
                st.AssemblyLinearVelocity = Vector3.zero
                st.AssemblyAngularVelocity = Vector3.zero
                st.Throttle = 0
                st.Steer = 0
            end)

            local cc = lp.Character
            local hh = cc and cc:FindFirstChildOfClass("Humanoid")
            if hh then
                if st.Occupant ~= hh then pcall(function() st:Sit(hh) end) end
                pcall(function() hh.PlatformStand = false end)
            end
        end

        pcall(RunService.UnbindFromRenderStep, "REP_IN")
        RunService:BindToRenderStep("REP_IN", 301, function()
            if S.stop or CTX.stop then done = true; return end
            local t = os.clock() - t0
            if t >= dur then
                pcall(function() apply(dur) end)
                done = true
                return
            end
            pcall(function() apply(t) end)
        end)

        while not done do
            if S.stop or CTX.stop then break end
            task.wait(0.05)
        end
        pcall(RunService.UnbindFromRenderStep, "REP_IN")

        if restore then restore() end
        local _, st2 = getV()
        if st2 then
            pcall(function()
                st2.AssemblyLinearVelocity = Vector3.zero
                st2.AssemblyAngularVelocity = Vector3.zero
                st2.Throttle = 0
                st2.Steer = 0
            end)
        end
        S.play = false
        return true
    end

    ---------------------------------------------------------------
    -- 2.5) HELPER tombol UI
    ---------------------------------------------------------------
    local function isDescendantOf(inst, ancestor)
        local p = inst
        while p do
            if p == ancestor then return true end
            p = p.Parent
        end
        return false
    end

    local function norm(s)
        s = tostring(s or ""):lower()
        s = s:gsub("✓", ""):gsub("•", ""):gsub("%s+", " ")
        s = s:gsub("^%s+", ""):gsub("%s+$", "")
        return s
    end

    local function btns()
        local o = {}
        for _, d in ipairs(pg:GetDescendants()) do
            if d:IsA("GuiButton") and d.Visible then
                if not isDescendantOf(d, CTX.gui) then
                    local vis = true
                    local p = d.Parent
                    while p and p ~= pg do
                        if p:IsA("GuiObject") and not p.Visible then vis = false; break end
                        p = p.Parent
                    end
                    if vis then
                        local parts = {}
                        if d:IsA("TextButton") and d.Text ~= "" then
                            table.insert(parts, d.Text)
                        end
                        for _, ch in ipairs(d:GetDescendants()) do
                            if ch:IsA("TextLabel") and ch.Text ~= "" then
                                table.insert(parts, ch.Text)
                            end
                        end
                        if #parts == 0 then table.insert(parts, d.Name) end
                        local raw = table.concat(parts, " ")
                        table.insert(o, {
                            b = d,
                            t = norm(raw),
                            raw = raw,
                            n = norm(d.Name),
                        })
                    end
                end
            end
        end
        return o
    end

    local function fire(b)
        pcall(function() if type(firesignal) == "function" then firesignal(b.MouseButton1Click) end end)
        pcall(function() if type(firesignal) == "function" then firesignal(b.Activated) end end)
    end

    local function clickExact(text, exclude)
        text = norm(text)
        for _, bb in ipairs(btns()) do
            if bb.t == text then
                if not exclude or not string.find(bb.t, exclude, 1, true) then
                    fire(bb.b)
                    return true, bb
                end
            end
        end
        return false
    end

    local function clickContains(pat, exclude)
        pat = norm(pat)
        for _, bb in ipairs(btns()) do
            if string.find(bb.t, pat, 1, true) then
                if not exclude or not string.find(bb.t, exclude, 1, true) then
                    fire(bb.b)
                    return true, bb
                end
            end
        end
        return false
    end

    local function clickCloseIfAny(timeout)
        local dl = os.clock() + (timeout or 6)
        while os.clock() < dl and not CTX.stop do
            for _, bb in ipairs(btns()) do
                if bb.t == "close" or bb.t == "tutup" then
                    fire(bb.b)
                    task.wait(0.5)
                    return true
                end
            end
            task.wait(0.2)
        end
        return false
    end

    local function matchLapsButton(bb, laps)
        local s = tostring(laps)
        return string.find(bb.t, s, 1, true) ~= nil
            and string.find(bb.t, "lap", 1, true) ~= nil
    end

    local function findMyRoomStart()
        local nameLow = lp.Name:lower()
        local starts = {}
        for _, bb in ipairs(btns()) do
            if bb.t == "start" or bb.t == "start race" then
                table.insert(starts, bb)
            end
        end

        for _, bb in ipairs(starts) do
            local node = bb.b.Parent
            local depth = 0
            while node and node ~= pg and depth < 8 do
                local foundName = false
                local racing = false
                for _, d in ipairs(node:GetDescendants()) do
                    if d:IsA("TextLabel") or d:IsA("TextButton") then
                        local txt = tostring(d.Text or "")
                        if string.find(txt:lower(), nameLow, 1, true) then
                            foundName = true
                        end
                        if string.find(txt:lower(), "racing", 1, true) then
                            racing = true
                        end
                    end
                end
                if foundName and not racing then
                    return bb
                end
                node = node.Parent
                depth = depth + 1
            end
        end

        if #starts == 1 then
            local anyName = false
            for _, d in ipairs(pg:GetDescendants()) do
                if d:IsA("TextLabel") and d.Visible then
                    if string.find(tostring(d.Text or ""):lower(), nameLow, 1, true) then
                        anyName = true
                        break
                    end
                end
            end
            if anyName then return starts[1] end
        end

        return nil
    end

    local function doHostFlow(laps)
        laps = tonumber(laps) or 3

        local okHostRace = clickExact("host race")
        if not okHostRace then
            okHostRace = clickContains("host race")
        end
        task.wait(0.7)

        for _, bb in ipairs(btns()) do
            if matchLapsButton(bb, laps) then
                fire(bb.b)
                break
            end
        end
        task.wait(0.35)

        for _, bb in ipairs(btns()) do
            if bb.t == "circuit" then
                fire(bb.b)
                break
            end
        end
        task.wait(0.25)

        clickExact("host")
        task.wait(1.0)

        local dl = os.clock() + 18
        while os.clock() < dl and not CTX.stop do
            local myStart = findMyRoomStart()
            if myStart then
                fire(myStart.b)
                task.wait(0.5)
                return true
            end
            task.wait(0.4)
        end

        return false
    end

    local function diagList()
        local o = {}
        for _, bb in ipairs(btns()) do
            table.insert(o, bb.t)
        end
        return table.concat(o, " | ")
    end

    ---------------------------------------------------------------
    -- 2.6) startPlay
    ---------------------------------------------------------------
    local function startPlay()
        if S.rec or S.play then return end
        if #S.sm < 10 then loadf() end
        if #S.sm < 10 then stt.Text = "belum ada rekaman"; return end
        S.stop = false
        task.spawn(function()
            waitRun(30)
            if S.stop or CTX.stop then return end
            local v, st, c, h = getV()
            if not v then stt.Text = "no bike"; return end
            local restore = nil
            if S.loop then restore = freeze(v) end
            repeat
                local v2, st2, c2, h2 = getV()
                if v2 and st2 then
                    if h2 then
                        pcall(function() h2.PlatformStand = false end)
                        if st2.Occupant ~= h2 then pcall(function() st2:Sit(h2) end) end
                    end
                    local ok = replayOnce(S.loop == true)
                    if not ok then task.wait(0.2) end
                else
                    task.wait(0.2)
                end
                if not S.loop or S.stop or CTX.stop then break end
                task.wait(LOOPD)
            until S.stop or CTX.stop
            if restore then restore() end
        end)
    end

    ---------------------------------------------------------------
    -- GUI
    ---------------------------------------------------------------
    local gui = Instance.new("ScreenGui")
    gui.Name = "ReplayGUI"
    gui.ResetOnSpawn = false
    gui.Parent = pg
    CTX.gui = gui

    local fr = Instance.new("Frame", gui)
    fr.Size = UDim2.new(0, 232, 0, 108)
    fr.Position = UDim2.new(1, -244, 0, 78)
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

    local stt = Instance.new("TextLabel", fr)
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
        b.TextSize = 11
        b.Font = Enum.Font.GothamBold
        b.AutoButtonColor = false
        local cc = Instance.new("UICorner", b)
        cc.CornerRadius = UDim.new(0, 6)
        b.MouseButton1Click:Connect(fn)
        return b
    end

    local br, bp, bl, ba, bd, bst
    local doStart, runCycle

    local function upd()
        if S.diagUntil and os.clock() < S.diagUntil then return end
        local _, seat, _, hum = getV()
        local cash = "-"
        local ls = lp:FindFirstChild("leaderstats")
        if ls and ls:FindFirstChild("Cash") then cash = tostring(ls.Cash.Value) end
        local dur = (#S.sm > 0) and (S.sm[#S.sm].t / SPEED) or 0
        local pre = ""
        if S.wait then
            pre = "WAIT "
        elseif S.rec then
            pre = ("REC %.1fs "):format(os.clock() - S.t0)
        elseif S.play then
            pre = ("PLAY x" .. SPEED .. " ")
        end
        local sit = (seat and hum and seat.Occupant == hum) and "sit" or "lepas"
        stt.Text = ("%s%d smp %.1fs | %s | Cash %s"):format(pre, #S.sm, dur, sit, cash)
        stt.TextColor3 = S.rec and Color3.fromRGB(255, 100, 100)
            or S.wait and Color3.fromRGB(255, 210, 90)
            or S.play and Color3.fromRGB(100, 210, 255)
            or Color3.fromRGB(0, 255, 150)
        if br then
            br.BackgroundColor3 = S.rec and Color3.fromRGB(210, 45, 45)
                or S.wait and Color3.fromRGB(160, 130, 30)
                or Color3.fromRGB(35, 35, 42)
        end
        if bp then
            bp.BackgroundColor3 = S.play and Color3.fromRGB(40, 160, 90)
                or Color3.fromRGB(35, 35, 42)
        end
        if ba then
            ba.BackgroundColor3 = AUTO.enabled and Color3.fromRGB(50, 120, 80)
                or Color3.fromRGB(35, 35, 42)
        end
        if bst then
            bst.BackgroundColor3 = AUTO.busy and Color3.fromRGB(160, 130, 30)
                or Color3.fromRGB(35, 120, 60)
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
    UserInputService.InputChanged:Connect(function(inp)
        if drag and (inp.UserInputType == Enum.UserInputType.MouseMovement
            or inp.UserInputType == Enum.UserInputType.Touch) then
            local d = inp.Position - dg0
            fr.Position = UDim2.new(
                sp0.X.Scale, sp0.X.Offset + d.X,
                sp0.Y.Scale, sp0.Y.Offset + d.Y
            )
        end
    end)

    bst = mk("START", 26, 174, Color3.fromRGB(35, 120, 60), function()
        if doStart then doStart() end
    end, 4)

    br = mk("REC", 26, 38, Color3.fromRGB(35, 35, 42), function()
        if S.rec or S.play or S.wait then return end
        task.spawn(function()
            S.wait = true
            waitRun(30)
            S.wait = false
            local v, st = getV()
            if not v or not st then upd(); return end
            S.sm = {}
            S.t0 = os.clock()
            S.rec = true
            task.spawn(function()
                local acc, last = 0, os.clock()
                while S.rec and not CTX.stop do
                    local now = os.clock()
                    acc = acc + (now - last)
                    last = now
                    if acc >= 1 / HZ then
                        acc = acc - 1 / HZ
                        local vv = getV()
                        if vv then table.insert(S.sm, smp(vv)) end
                        if now - S.t0 > MAXT then S.rec = false end
                    end
                    task.wait(0.01)
                end
                save()
            end)
        end)
    end, 32)

    mk("STOP", 68, 40, Color3.fromRGB(60, 40, 40), function()
        S.wait = false
        if S.rec then S.rec = false end
        if S.play then S.stop = true end
    end, 32)

    bp = mk("PLAY", 112, 38, Color3.fromRGB(35, 35, 42), function()
        startPlay()
    end, 32)

    bl = mk("LOOP OFF", 154, 46, Color3.fromRGB(45, 45, 70), function()
        S.loop = not S.loop
        bl.Text = "LOOP " .. (S.loop and "ON" or "OFF")
        bl.BackgroundColor3 = S.loop and Color3.fromRGB(50, 80, 190) or Color3.fromRGB(45, 45, 70)
        upd()
    end, 32)

    mk("X", 204, 22, Color3.fromRGB(70, 35, 35), function()
        S.rec = false
        S.wait = false
        S.stop = true
        AUTO.enabled = false
        pcall(RunService.UnbindFromRenderStep, "REP_IN")
        gui:Destroy()
    end, 32)

    ba = mk("AUTO OFF", 26, 86, Color3.fromRGB(35, 35, 42), function()
        AUTO.enabled = not AUTO.enabled
        ba.Text = "AUTO " .. (AUTO.enabled and "ON" or "OFF")
        upd()
    end, 60)

    bd = mk("DIAG", 118, 46, Color3.fromRGB(45, 45, 90), function()
        S.diagUntil = os.clock() + 8
        stt.Text = diagList()
    end, 60)

    ---------------------------------------------------------------
    -- 2.7) TELEPORT KE KOTAK HIJAU + SIKLUS HOST RACE 3 LAPS
    ---------------------------------------------------------------
    local function teleportToStartArea(r)
        if not r then return false end
        local sa = r:FindFirstChild("StartingArea")
        if not sa then return false end
        local v2, st2 = getV()
        if not v2 or not st2 then return false end
        local target = CFrame.new(sa.Position + Vector3.new(0, 3, 0))
        pcall(function() v2:PivotTo(target) end)
        pcall(function()
            st2.AssemblyLinearVelocity = Vector3.zero
            st2.AssemblyAngularVelocity = Vector3.zero
            st2.Throttle = 0
            st2.Steer = 0
        end)
        local cc = lp.Character
        local hh = cc and cc:FindFirstChildOfClass("Humanoid")
        if hh then
            pcall(function() hh.PlatformStand = false end)
            if st2.Occupant ~= hh then pcall(function() st2:Sit(hh) end) end
        end
        return true
    end

    local function findBestRace()
        local v = getV()
        local pos = v and v:GetPivot().Position
        if not pos then
            local c = lp.Character
            local hrp = c and c:FindFirstChild("HumanoidRootPart")
            pos = hrp and hrp.Position
        end
        if not pos then return AUTO.race end
        local r = nearRace(pos)
        return r or AUTO.race
    end

    local function waitPhaseRunning(r, timeout)
        local dl = os.clock() + (timeout or 30)
        while os.clock() < dl and not CTX.stop do
            if r and r.Parent and r:GetAttribute("RacePhase") == "Running" then
                AUTO.race = r
                return true
            end
            task.wait(0.2)
        end
        return false
    end

    runCycle = function()
        S.stop = true
        task.wait(0.2)
        local dlp = os.clock() + 3
        while S.play and os.clock() < dlp do task.wait(0.05) end

        local r = findBestRace()
        if not r then
            stt.Text = "race tidak ditemukan"
            return false
        end
        AUTO.race = r
        AUTO.endSince = nil

        -- tutup dialog hasil balapan (tombol Close) sebelum teleport
        clickCloseIfAny(6)
        task.wait(0.5)

        if not teleportToStartArea(r) then
            stt.Text = "gagal teleport"
            return false
        end
        task.wait(1.2)

        local laps = AUTO_LAPS_OVERRIDE or AUTO.laps or 3
        local okFlow = doHostFlow(laps)
        if not okFlow then
            stt.Text = "gagal host/start room"
            return false
        end

        if not waitPhaseRunning(r, 30) then
            stt.Text = "race tidak Running"
            return false
        end

        while S.play and not CTX.stop do task.wait(0.1) end
        S.loop = true
        bl.Text = "LOOP ON"
        bl.BackgroundColor3 = Color3.fromRGB(50, 80, 190)
        S.stop = false
        AUTO.lastPhase = "Running"
        AUTO.endSince = nil
        startPlay()
        return true
    end

    doStart = function()
        if S.rec or AUTO.busy then return end
        AUTO_LAPS_OVERRIDE = 3
        AUTO.laps = 3
        AUTO.enabled = true
        ba.Text = "AUTO ON"
        AUTO.busy = true
        S.stop = true
        task.wait(0.3)
        task.spawn(function()
            local ok, err = pcall(runCycle)
            if not ok then
                stt.Text = "ERR: " .. tostring(err)
            end
            AUTO.busy = false
            upd()
        end)
    end

    ---------------------------------------------------------------
    -- 2.8) AUTO RESTART SAAT RACE SELESAI (FIX: pakai race terkunci
    --      + RacePhase non-Running harus bertahan 5 detik)
    ---------------------------------------------------------------
    task.spawn(function()
        while not CTX.stop do
            task.wait(0.25)
            if AUTO.enabled and not AUTO.busy and not S.rec then
                local r = AUTO.race
                if r and r.Parent then
                    local ph = r:GetAttribute("RacePhase")
                    if ph == "Running" then
                        AUTO.lastPhase = "Running"
                        AUTO.endSince = nil
                    elseif AUTO.lastPhase == "Running" then
                        if not AUTO.endSince then
                            AUTO.endSince = os.clock()
                        end
                        if os.clock() - AUTO.endSince >= 5 then
                            AUTO.endSince = nil
                            AUTO.lastPhase = "End"
                            AUTO.busy = true
                            S.stop = true
                            task.wait(1.0)
                            local dlp = os.clock() + 4
                            while S.play and os.clock() < dlp do task.wait(0.1) end
                            task.spawn(function()
                                local ok, err = pcall(runCycle)
                                if not ok then
                                    stt.Text = "ERR: " .. tostring(err)
                                end
                                AUTO.busy = false
                                upd()
                            end)
                        end
                    end
                else
                    local nr = findBestRace()
                    if nr then AUTO.race = nr end
                    AUTO.endSince = nil
                end
            else
                AUTO.endSince = nil
            end
        end
    end)

    task.spawn(function()
        while not CTX.stop and gui.Parent do
            task.wait(0.25)
            upd()
        end
    end)

    upd()
end

local ok, err = pcall(__main)
if not ok then
    warn("[ride_obf] " .. tostring(err))
end
