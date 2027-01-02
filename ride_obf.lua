--!nonstrict
-- ride_obf.lua — REPLAY LAP + PERF MAX v2 + ANTI-AFK + AUTO HOST RACE 20 LAPS + IDLE-120 AUTO START
-- FIX v53: IDLE pakai partisipasi pemain (S.play+CP, HUD RacingUI tampil, modal hasil), bukan RacePhase
-- Pakai:
--   loadstring(game:HttpGet("https://raw.githubusercontent.com/moonparadise/script-roblok/main/ride_obf.lua?v=53"))()

local function __main()
    local Players          = game:GetService("Players")
    local RunService       = game:GetService("RunService")
    local UserInputService = game:GetService("UserInputService")
    local HttpService      = game:GetService("HttpService")
    local Lighting         = game:GetService("Lighting")

    local lp = Players.LocalPlayer
    local pg = lp:WaitForChild("PlayerGui")

    local genv = (type(getgenv) == "function" and getgenv()) or _G

    for _, n in ipairs({"ReplayGUI","DiagGUI","MiniRec","LoadDebugGUI","LoadResultGUI","FetchTestGUI","LineTestGUI","FileCheckGUI"}) do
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
    local stt
    local startPlay
    local doStallReset
    local IDLE

    -- ===================== anti "Gameplay Paused" (nuke NetworkPause) =====================
    local PAUSE_NAMES = { ["NetworkPause"] = true, ["PauseMenu"] = true, ["PauseScreen"] = true }

    local function nukePauseIn(container)
        if not container then return end
        pcall(function()
            for _, d in ipairs(container:GetChildren()) do
                if PAUSE_NAMES[d.Name] then
                    pcall(function() d:Destroy() end)
                end
            end
        end)
    end

    local function nukePauseAll()
        local ok, cg = pcall(function() return game:GetService("CoreGui") end)
        if not ok or not cg then return end
        nukePauseIn(cg)
        local rg = nil
        pcall(function() rg = cg:FindFirstChild("RobloxGui") end)
        if rg then nukePauseIn(rg) end
    end

    pcall(function()
        local cg = game:GetService("CoreGui")
        local conn = cg.ChildAdded:Connect(function(d)
            if PAUSE_NAMES[d.Name] then
                task.defer(function() pcall(function() d:Destroy() end) end)
            end
        end)
        table.insert(CTX.conns, conn)
        local rg = cg:FindFirstChild("RobloxGui")
        if rg then
            local conn2 = rg.ChildAdded:Connect(function(d)
                if PAUSE_NAMES[d.Name] then
                    task.defer(function() pcall(function() d:Destroy() end) end)
                end
            end)
            table.insert(CTX.conns, conn2)
        end
    end)

    nukePauseAll()

    task.spawn(function()
        while not CTX.stop do
            task.wait(0.5)
            if CTX.stop then break end
            nukePauseAll()
        end
    end)

    local function each(root, f)
        for _, d in ipairs(root:GetDescendants()) do f(d) end
    end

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

    local SPEED = 1.9
    local AUTO_LAPS_OVERRIDE = 20
    local HZ, MAXT, LOOPD, SAVE = 30, 240, 0.5, "replay_lap.json"
    local S = { rec = false, play = false, wait = false, sm = {}, t0 = 0, loop = false, stop = false, startIdx = 1 }
    local AUTO = { enabled = false, laps = 20, busy = false, lastTrigger = 0, hostedOnce = false }
    local HOST_LOG = {}
    local function logHost(s)
        table.insert(HOST_LOG, s)
        if #HOST_LOG > 30 then table.remove(HOST_LOG, 1) end
    end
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
        local i0 = tonumber(S.startIdx) or 1
        if i0 < 1 or i0 >= n then i0 = 1 end
        local tOffset = (sm[i0] and sm[i0].t) or 0
        if tOffset < 0 then tOffset = 0 end
        if tOffset >= sm[n].t then i0 = 1; tOffset = 0 end
        local t0 = os.clock()
        local i = i0
        local done = false
        local dur = (sm[n].t - tOffset) / SPEED
        if dur < 0.2 then dur = 0.2 end

        local function apply(t)
            local ts = t * SPEED + tOffset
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
        S.startIdx = 1
        S.play = false
        return true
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
                if not isDescendantOf(d, CTX.gui) and isShown(d) then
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
        return o
    end

    local function fire(b)
        pcall(function() if type(firesignal) == "function" then firesignal(b.MouseButton1Click) end end)
        pcall(function() if type(firesignal) == "function" then firesignal(b.Activated) end end)
    end

    local function fireHard(b)
        fire(b)
        pcall(function() if type(firesignal) == "function" then firesignal(b.MouseButton1Down) end end)
        task.wait(0.03)
        pcall(function() if type(firesignal) == "function" then firesignal(b.MouseButton1Up) end end)
    end

    local function fireMode(b, mode)
        if mode == "click" then
            pcall(function() if type(firesignal) == "function" then firesignal(b.MouseButton1Click) end end)
        elseif mode == "act" then
            pcall(function() if type(firesignal) == "function" then firesignal(b.Activated) end end)
        elseif mode == "downup" then
            pcall(function() if type(firesignal) == "function" then firesignal(b.MouseButton1Down) end end)
            task.wait(0.05)
            pcall(function() if type(firesignal) == "function" then firesignal(b.MouseButton1Up) end end)
        else
            fireHard(b)
        end
    end

    local function btnSet()
        local s = {}
        for _, bb in ipairs(btns()) do s[bb.b] = true end
        return s
    end

    local function newButtons(before)
        local out = {}
        for _, bb in ipairs(btns()) do
            if not before[bb.b] then table.insert(out, bb) end
        end
        return out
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

    local function clickCloseNow()
        for _, bb in ipairs(btns()) do
            if bb.t == "close" or bb.t == "tutup" then
                fire(bb.b)
                task.wait(0.8)
                return true
            end
        end
        return false
    end

    local function isResultModalVisible()
        local hasPrizes = false
        for _, d in ipairs(pg:GetDescendants()) do
            if d:IsA("TextLabel") and d.Visible and isShown(d) then
                if string.find(norm(d.Text), "prize", 1, true) then
                    hasPrizes = true
                    break
                end
            end
        end
        if not hasPrizes then return false end
        for _, bb in ipairs(btns()) do
            if bb.t == "close" or bb.t == "tutup" then
                return true
            end
        end
        return false
    end

    -- ===================== checkpoint stall monitor =====================
    local CP = {
        active = false,
        busy = false,
        stallSec = 10,
        lastNum = nil,
        lastLap = nil,
        everNum = false,
        lastHit = 0,
        lastReset = 0,
        resets = 0,
        label = nil,
        lapLabel = nil,
        labelText = "-",
        lastLabelScan = 0,
        lastLapScan = 0,
        lastFullScan = 0,
        lastPlayT = 0,
    }

    local function parseCPNumber(text)
        local low = tostring(text or ""):lower()
        local n = string.match(low, "next[^%d]-cp%s*(%d+)")
        if not n then n = string.match(low, "cp%s*(%d+)") end
        if not n then n = string.match(low, "checkpoint%s*#?%s*(%d+)") end
        if not n then n = string.match(low, "next[^%d]*(%d+)") end
        if n then return tonumber(n) end
        return nil
    end

    local function parseLapInfo(text)
        local low = tostring(text or ""):lower()
        local a, b = string.match(low, "lap%s*(%d+)%s*/%s*(%d+)")
        if a then return tonumber(a), tonumber(b) end
        return nil
    end

    local function findLabelByParser(root, parser)
        for _, d in ipairs(root:GetDescendants()) do
            if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Visible
                and isShown(d) and not isDescendantOf(d, CTX.gui) then
                local a = parser(d.Text or "")
                if a then return d, a end
            end
        end
        return nil
    end

    local function readCPNumber(now)
        -- FIX v53: cache hanya valid kalau label masih tampil (isShown)
        if CP.label and CP.label.Parent and CP.label.Visible and isShown(CP.label) then
            CP.labelText = tostring(CP.label.Text or "")
            local n = parseCPNumber(CP.label.Text or "")
            if n then return n end
            CP.label = nil
        elseif CP.label and (not CP.label.Parent or not CP.label.Visible or not isShown(CP.label)) then
            CP.label = nil
        end
        if now - CP.lastLabelScan > 0.5 then
            CP.lastLabelScan = now
            local rg = pg:FindFirstChild("RacingUI")
            if rg then
                local d, n = findLabelByParser(rg, parseCPNumber)
                if d then
                    CP.label = d
                    CP.labelText = tostring(d.Text or "")
                    pcall(print, "[ride_obf] CP label: " .. CP.labelText)
                    return n
                end
            end
        end
        if now - CP.lastFullScan > 3 then
            CP.lastFullScan = now
            local d, n = findLabelByParser(pg, parseCPNumber)
            if d then
                CP.label = d
                CP.labelText = tostring(d.Text or "")
                pcall(print, "[ride_obf] CP label: " .. CP.labelText)
                return n
            end
        end
        return nil
    end

    local function readLapNum(now)
        if CP.lapLabel and CP.lapLabel.Parent and CP.lapLabel.Visible and isShown(CP.lapLabel) then
            local a = parseLapInfo(CP.lapLabel.Text or "")
            if a then return a end
            CP.lapLabel = nil
        elseif CP.lapLabel and (not CP.lapLabel.Parent or not CP.lapLabel.Visible or not isShown(CP.lapLabel)) then
            CP.lapLabel = nil
        end
        if now - CP.lastLapScan > 0.5 then
            CP.lastLapScan = now
            local rg = pg:FindFirstChild("RacingUI")
            if rg then
                local d, a = findLabelByParser(rg, parseLapInfo)
                if d then CP.lapLabel = d; return a end
            end
        end
        return nil
    end

    local function findResetCheckpointBtn()
        local function scan(root)
            for _, d in ipairs(root:GetDescendants()) do
                if d:IsA("GuiButton") and d.Visible and not isDescendantOf(d, CTX.gui) and isShown(d) then
                    local parts = {}
                    if d:IsA("TextButton") and d.Text ~= "" then table.insert(parts, d.Text) end
                    for _, ch in ipairs(d:GetDescendants()) do
                        if ch:IsA("TextLabel") and ch.Text ~= "" then table.insert(parts, ch.Text) end
                    end
                    local t = norm(table.concat(parts, " ") .. " " .. d.Name)
                    if string.find(t, "reset to checkpoint", 1, true)
                        or string.find(t, "reset checkpoint", 1, true)
                        or (string.find(t, "reset", 1, true) and string.find(t, "checkpoint", 1, true)) then
                        return d
                    end
                end
            end
            return nil
        end
        local rg = pg:FindFirstChild("RacingUI")
        local b = nil
        if rg then b = scan(rg) end
        if not b then b = scan(pg) end
        return b
    end

    -- FIX v53: penanda pemain sedang di dalam balapan (HUD RacingUI terlihat)
    local function playerInRaceHUD()
        local rg = pg:FindFirstChild("RacingUI")
        if rg then
            local okE, en = pcall(function() return rg.Enabled end)
            if not okE or en then
                local d = findLabelByParser(rg, parseCPNumber)
                if d then return true end
                local l = findLabelByParser(rg, parseLapInfo)
                if l then return true end
            end
        end
        if findResetCheckpointBtn() then return true end
        return false
    end

    local function pressResetCheckpoint()
        local b = findResetCheckpointBtn()
        if not b then
            pcall(print, "[ride_obf] tombol Reset to checkpoint tidak ditemukan")
            return false
        end
        fire(b)
        task.wait(0.15)
        pcall(function()
            if type(firesignal) == "function" then
                pcall(firesignal, b.MouseButton1Down)
                task.wait(0.03)
                pcall(firesignal, b.MouseButton1Up)
            end
        end)
        pcall(print, "[ride_obf] Reset to checkpoint ditekan")
        return true
    end

    local function cpStart()
        CP.active = true
        CP.busy = false
        CP.lastNum = nil
        CP.lastLap = nil
        CP.everNum = false
        CP.lastHit = os.clock()
        CP.lastReset = 0
        CP.resets = 0
        CP.label = nil
        CP.lapLabel = nil
        CP.labelText = "-"
        CP.lastPlayT = os.clock()
        pcall(print, "[ride_obf] CP monitor start (stall " .. tostring(CP.stallSec) .. "s)")
    end

    local function cpStop()
        if CP.active then
            CP.active = false
            CP.busy = false
            pcall(print, "[ride_obf] CP monitor stop (resets=" .. tostring(CP.resets) .. ")")
        end
    end

    doStallReset = function()
        if CP.busy then return end
        CP.busy = true
        CP.resets = CP.resets + 1
        CP.lastReset = os.clock()
        CP.lastHit = os.clock()
        local msg = ("CP stall -> reset #%d (CP %s)"):format(CP.resets, tostring(CP.lastNum))
        if stt then stt.Text = msg end
        S.diagUntil = os.clock() + 2
        pcall(print, "[ride_obf] " .. msg)

        pcall(RunService.UnbindFromRenderStep, "REP_IN")
        S.stop = true
        local dl = os.clock() + 2
        while S.play and os.clock() < dl do task.wait(0.05) end
        task.wait(0.15)

        local ok = pressResetCheckpoint()
        task.wait(0.35)
        if not ok then
            ok = pressResetCheckpoint()
            task.wait(0.35)
        end
        if not ok then
            local b = findResetCheckpointBtn()
            if b then
                pcall(function()
                    local ap = b.AbsolutePosition
                    local as = b.AbsoluteSize
                    if type(mousemoveabs) == "function" then
                        mousemoveabs(ap.X + as.X / 2, ap.Y + as.Y / 2)
                    end
                end)
                task.wait(0.05)
                pcall(function() if type(mouse1click) == "function" then mouse1click() end end)
                task.wait(0.3)
            end
        end
        task.wait(0.6)

        local v = getV()
        if v and #S.sm >= 10 then
            local p = v:GetPivot().Position
            local best, bd = 1, 1e9
            for idx = 1, #S.sm do
                local s = S.sm[idx]
                if s then
                    local d = (Vector3.new(s.px, s.py, s.pz) - p).Magnitude
                    if d < bd then bd = d; best = idx end
                end
            end
            S.startIdx = best
            pcall(print, ("[ride_obf] resume replay sample %d/%d (dist %.1f)"):format(best, #S.sm, bd))
        else
            S.startIdx = 1
        end

        CP.busy = false
        S.stop = false
        if S.loop and not CTX.stop and startPlay then
            pcall(startPlay)
        end
    end

    task.spawn(function()
        while not CTX.stop do
            task.wait(0.25)
            if CTX.stop then break end
            if CP.active then
                local now = os.clock()
                if CP.busy then
                elseif S.stop then
                    cpStop()
                else
                    if S.play then CP.lastPlayT = now end

                    local num = readCPNumber(now)
                    if num ~= nil then
                        CP.everNum = true
                        if CP.lastNum == nil then
                            CP.lastNum = num
                            CP.lastHit = now
                        elseif num ~= CP.lastNum then
                            CP.lastNum = num
                            CP.lastHit = now
                        end
                    end

                    local lapA = readLapNum(now)
                    if lapA ~= nil then
                        if CP.lastLap == nil then
                            CP.lastLap = lapA
                            CP.lastHit = now
                        elseif lapA ~= CP.lastLap then
                            CP.lastLap = lapA
                            CP.lastHit = now
                        end
                    end

                    if CP.everNum and (now - CP.lastHit >= CP.stallSec) then
                        if now - CP.lastReset >= 6 then
                            doStallReset()
                        end
                    end

                    if (now - CP.lastPlayT) > 6 then
                        cpStop()
                    end
                end
            end
        end
    end)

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
                if d:IsA("TextLabel") and d.Visible and isShown(d) then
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

    local function openRaceMenu()
        local names = {"race", "play", "race now", "play race", "race menu", "open race", "race again", "teleport"}
        for _, nm in ipairs(names) do
            for _, bb in ipairs(btns()) do
                if bb.t == nm then
                    fire(bb.b)
                    task.wait(0.4)
                    return true
                end
            end
        end
        return false
    end

    local function waitRaceIdle(r, timeout)
        local dl = os.clock() + (timeout or 8)
        while os.clock() < dl and not CTX.stop do
            if not r or not r.Parent then return true end
            local ph = r:GetAttribute("RacePhase")
            if ph ~= "Running" then return true end
            task.wait(0.2)
        end
        return true
    end

    local function tryReuseRoom()
        if not AUTO.hostedOnce then return false end
        local myStart = findMyRoomStart()
        if myStart then
            fire(myStart.b)
            task.wait(0.5)
            return true
        end
        for _, bb in ipairs(btns()) do
            if bb.t == "racing" or string.find(bb.t, lp.Name:lower(), 1, true) then
                fire(bb.b)
                task.wait(0.6)
                local s2 = findMyRoomStart()
                if s2 then
                    fire(s2.b)
                    task.wait(0.5)
                    return true
                end
            end
        end
        return false
    end

    local function forceLapsValue(laps)
        local rs = game:GetService("ReplicatedStorage")
        local hit = false
        for _, d in ipairs(rs:GetDescendants()) do
            if d:IsA("IntValue") or d:IsA("NumberValue") then
                local n = d.Name:lower()
                if n == "laps" or n == "lap" or n == "lapcount"
                   or n == "selectedlaps" or n == "racelaps" or n == "lapsselected" then
                    pcall(function() d.Value = laps; hit = true end)
                end
            end
        end
        return hit
    end

    local function tryFireHostRemote(laps)
        local rs = game:GetService("ReplicatedStorage")
        local fired = false
        for _, d in ipairs(rs:GetDescendants()) do
            if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("UnreliableRemoteEvent") then
                local n = d.Name:lower()
                local isHost = string.find(n, "host", 1, true) ~= nil
                    or (string.find(n, "create", 1, true) ~= nil and string.find(n, "room", 1, true) ~= nil)
                if isHost then
                    pcall(function()
                        if d:IsA("RemoteFunction") then
                            d:InvokeServer(laps)
                        else
                            d:FireServer(laps)
                        end
                        fired = true
                    end)
                end
            end
        end
        return fired
    end

    local function lapPanelOpen()
        for _, x in ipairs(btns()) do
            if string.find(x.t, "lap", 1, true) then return true end
        end
        return false
    end

    -- ===================== pemilihan lap (scroll + verify) =====================
    local function inRacingUI(inst)
        local rg = pg:FindFirstChild("RacingUI")
        if not rg then return false end
        return isDescendantOf(inst, rg)
    end

    local function rawButtonText(inst)
        local parts = {}
        if inst:IsA("TextButton") and inst.Text ~= "" then
            table.insert(parts, inst.Text)
        end
        for _, ch in ipairs(inst:GetDescendants()) do
            if ch:IsA("TextLabel") and ch.Text ~= "" then
                table.insert(parts, ch.Text)
            end
        end
        return table.concat(parts, " ")
    end

    local function inScrollWithNumbers(inst)
        local p = inst
        while p and p ~= pg do
            if p:IsA("ScrollingFrame") then
                local cnt = 0
                for _, ch in ipairs(p:GetDescendants()) do
                    if ch:IsA("GuiButton") then
                        local nm = norm(ch.Name)
                        local txt = ""
                        if ch:IsA("TextButton") then txt = norm(ch.Text) end
                        if string.match(nm, "^opt_?%d+$")
                           or string.match(txt, "^%d+%s*laps?$")
                           or string.match(txt, "^laps?%s*%d+$")
                           or tonumber(txt) then
                            cnt = cnt + 1
                        end
                    end
                end
                if cnt >= 2 then return true end
            end
            p = p.Parent
        end
        return false
    end

    local function lapNumberFrom(inst)
        local nm = norm(inst.Name)
        local t = norm(rawButtonText(inst))
        local n = nil
        local m = string.match(nm, "^opt_?(%d+)$") or string.match(nm, "lap_?(%d+)")
        if m then n = tonumber(m) end
        if not n and #t <= 30 then
            local m1 = string.match(t, "^(%d+)%s*laps?$")
            local m2 = string.match(t, "^laps?%s*(%d+)$")
            local m3 = string.match(t, "^(%d+)$")
            n = tonumber(m1 or m2 or m3 or "")
        end
        return n, t, nm
    end

    local function lapButtonsAll()
        local out = {}
        for _, d in ipairs(pg:GetDescendants()) do
            if d:IsA("GuiButton") and not isDescendantOf(d, CTX.gui) then
                local n, t, nm = lapNumberFrom(d)
                if n and n >= 1 and n <= 500 then
                    local optName = string.match(nm, "^opt_?%d+$") ~= nil
                    local hasLapWord = (#t <= 30) and (string.find(t, "lap", 1, true) ~= nil)
                    local numericOnly = (#t <= 6) and (tonumber(t) ~= nil)
                    if optName or hasLapWord
                       or (numericOnly and (inRacingUI(d) or inScrollWithNumbers(d))) then
                        local vis = d.Visible and isShown(d)
                        table.insert(out, { b = d, n = n, t = t, nm = nm, vis = vis, raw = rawButtonText(d) })
                    end
                end
            end
        end
        return out
    end

    local function findVisibleLap(laps)
        for _, o in ipairs(lapButtonsAll()) do
            if o.n == laps and o.vis then return o.b end
        end
        return nil
    end

    local function findAnyLap(laps)
        for _, o in ipairs(lapButtonsAll()) do
            if o.n == laps then return o.b end
        end
        return nil
    end

    local function lapSelectedRaw(laps)
        for _, o in ipairs(lapButtonsAll()) do
            if o.vis and o.n == laps then
                if string.find(o.raw, "✓", 1, true) or string.find(o.raw, "✔", 1, true) then
                    return true
                end
            end
        end
        return false
    end

    local function visibleLapList()
        local v = {}
        for _, o in ipairs(lapButtonsAll()) do
            if o.vis then table.insert(v, tostring(o.n)) end
        end
        return table.concat(v, ",")
    end

    local function revealGuiChain(inst)
        local p = inst
        while p and p ~= pg do
            if p:IsA("GuiObject") then
                pcall(function() p.Visible = true end)
            end
            p = p.Parent
        end
    end

    local function revealHiddenLapPanel()
        local rg = pg:FindFirstChild("RacingUI")
        if not rg then return false end
        local revealed = false
        local seen = {}
        for _, d in ipairs(rg:GetDescendants()) do
            if d:IsA("GuiButton") then
                local raw = norm(rawButtonText(d))
                local nm = norm(d.Name)
                local isLapOpt = string.match(nm, "^opt_?%d+$") ~= nil
                    or ((#raw <= 30) and string.find(raw, "lap", 1, true) ~= nil)
                if isLapOpt or raw == "host" or string.find(raw, "circuit", 1, true) then
                    local node = d.Parent
                    while node and node ~= rg and node ~= pg do
                        if node:IsA("GuiObject") and not node.Visible then
                            if not seen[node] then
                                seen[node] = true
                                pcall(function() node.Visible = true end)
                                revealed = true
                            end
                        end
                        node = node.Parent
                    end
                end
            end
        end
        return revealed
    end

    local function candidateScrollFrames()
        local out = {}
        for _, d in ipairs(pg:GetDescendants()) do
            if d:IsA("ScrollingFrame") and not isDescendantOf(d, CTX.gui) and isShown(d) then
                local has = false
                for _, ch in ipairs(d:GetDescendants()) do
                    if ch:IsA("GuiButton") then
                        local nm = norm(ch.Name)
                        local t = norm(rawButtonText(ch))
                        if string.match(nm, "^opt_?%d+$")
                           or ((#t <= 30) and string.find(t, "lap", 1, true) ~= nil)
                           or string.match(t, "^%d+$") then
                            has = true
                            break
                        end
                    end
                end
                if has then table.insert(out, d) end
            end
        end
        table.sort(out, function(a, b)
            local ra = inRacingUI(a) and 0 or 1
            local rb = inRacingUI(b) and 0 or 1
            return ra < rb
        end)
        return out
    end

    local function sendWheelAt(x, y, delta)
        if x and y then
            pcall(function() if type(mousemoveabs) == "function" then mousemoveabs(x, y) end end)
        end
        local VIM = game:GetService("VirtualInputManager")
        pcall(function() VIM:SendMouseWheelEvent(delta) end)
        pcall(function() VIM:SendMouseWheelEvent(0, delta) end)
        pcall(function() if type(mousewheel) == "function" then mousewheel(delta) end end)
    end

    local function wheelAt(sf, delta)
        local x, y
        pcall(function()
            local ap = sf.AbsolutePosition
            local as = sf.AbsoluteSize
            x = ap.X + as.X / 2
            y = ap.Y + as.Y / 2
        end)
        sendWheelAt(x, y, delta)
    end

    local function wheelOver(inst, delta)
        local x, y
        pcall(function()
            local ap = inst.AbsolutePosition
            local as = inst.AbsoluteSize
            x = ap.X + as.X / 2
            y = ap.Y + as.Y / 2
        end)
        sendWheelAt(x, y, delta)
    end

    local function clickScrollMoreHint()
        for _, d in ipairs(pg:GetDescendants()) do
            if not isDescendantOf(d, CTX.gui) and isShown(d) then
                local txt = ""
                if d:IsA("TextLabel") or d:IsA("TextButton") then txt = norm(d.Text) end
                if txt ~= "" and string.find(txt, "scroll", 1, true) then
                    if d:IsA("GuiButton") then
                        fire(d)
                        task.wait(0.3)
                        return true
                    else
                        pcall(function()
                            local ap = d.AbsolutePosition
                            if type(mousemoveabs) == "function" then mousemoveabs(ap.X + 10, ap.Y + 10) end
                        end)
                        task.wait(0.05)
                        pcall(function() if type(mouse1click) == "function" then mouse1click() end end)
                        task.wait(0.3)
                        return true
                    end
                end
            end
        end
        return false
    end

    local function scrollToLap(laps, timeout)
        local b = findVisibleLap(laps)
        if b then return b end
        local dl = os.clock() + (timeout or 8)
        local frames = candidateScrollFrames()
        local triedHint = false
        while os.clock() < dl and not CTX.stop do
            for _, sf in ipairs(frames) do
                local winH, canvasH = 400, 0
                pcall(function() winH = sf.AbsoluteSize.Y end)
                pcall(function() canvasH = sf.AbsoluteCanvasSize.Y end)
                if canvasH <= 0 then
                    local cs = sf.CanvasSize
                    canvasH = (cs and cs.Y and cs.Y.Offset or 0)
                        + (cs and cs.Y and cs.Y.Scale or 0) * winH
                end
                if canvasH < winH then canvasH = winH end
                local step = math.max(40, math.floor(winH * 0.35))
                local y = 0
                while y <= canvasH + step do
                    pcall(function() sf.CanvasPosition = Vector2.new(sf.CanvasPosition.X, y) end)
                    task.wait(0.08)
                    b = findVisibleLap(laps); if b then return b end
                    y = y + step
                end
                pcall(function() sf.CanvasPosition = Vector2.new(sf.CanvasPosition.X, math.max(0, canvasH - winH)) end)
                task.wait(0.1)
                b = findVisibleLap(laps); if b then return b end
            end
            for _, sf in ipairs(frames) do
                for i = 1, 3 do
                    wheelAt(sf, -2); task.wait(0.06)
                    b = findVisibleLap(laps); if b then return b end
                    wheelAt(sf, 2); task.wait(0.06)
                    b = findVisibleLap(laps); if b then return b end
                end
            end
            local anchor = findVisibleLap(1) or findVisibleLap(laps)
            if anchor then
                for i = 1, 6 do
                    wheelOver(anchor, -2); task.wait(0.06)
                    b = findVisibleLap(laps); if b then return b end
                    wheelOver(anchor, 2); task.wait(0.06)
                    b = findVisibleLap(laps); if b then return b end
                end
            end
            if not triedHint then
                triedHint = true
                if clickScrollMoreHint() then
                    b = findVisibleLap(laps); if b then return b end
                end
            end
            task.wait(0.2)
        end
        return nil
    end

    local function clickLap(btn, laps)
        if not (btn.Visible and isShown(btn)) then revealGuiChain(btn) end
        local sf = btn:FindFirstAncestorWhichIsA("ScrollingFrame")
        if sf then
            pcall(function()
                local ay = btn.AbsolutePosition.Y
                local sy = sf.AbsolutePosition.Y
                sf.CanvasPosition = Vector2.new(sf.CanvasPosition.X,
                    math.max(0, sf.CanvasPosition.Y + (ay - sy) - 40))
            end)
            task.wait(0.1)
            if not (btn.Visible and isShown(btn)) then revealGuiChain(btn) end
        end
        fire(btn)
        task.wait(0.25)
        if lapSelectedRaw(laps) then return true end
        fireHard(btn)
        task.wait(0.25)
        if lapSelectedRaw(laps) then return true end
        pcall(function() if type(firesignal) == "function" then firesignal(btn.MouseButton1Down) end end)
        task.wait(0.05)
        pcall(function() if type(firesignal) == "function" then firesignal(btn.MouseButton1Up) end end)
        task.wait(0.2)
        return lapSelectedRaw(laps)
    end

    local function selectLap(laps)
        logHost(("selectLap %d: vis=[%s]"):format(laps, visibleLapList()))
        local b = findVisibleLap(laps)
        if not b then
            b = scrollToLap(laps, 8)
            logHost(("after scroll: vis=[%s]"):format(visibleLapList()))
        end
        if not b then
            local hb = findAnyLap(laps)
            if hb then
                revealGuiChain(hb)
                task.wait(0.2)
                b = findVisibleLap(laps) or hb
                logHost("pakai tombol lap tersembunyi (reveal)")
            end
        end
        if not b then
            logHost("lap btn tidak ada")
            return false
        end
        local ok = clickLap(b, laps)
        logHost(("lap click %d -> verified=%s (vis=[%s])"):format(laps, tostring(ok), visibleLapList()))
        if not ok then
            local b2 = findVisibleLap(laps) or findAnyLap(laps)
            if b2 then
                revealGuiChain(b2)
                task.wait(0.15)
                ok = clickLap(b2, laps)
                logHost(("lap retry -> verified=%s"):format(tostring(ok)))
            end
        end
        if ok and stt then stt.Text = ("lap %s dipilih"):format(tostring(laps)) end
        return ok
    end

    -- ===================== DIAG =====================
    local function guiOf(inst)
        local n = inst
        while n and n ~= pg do
            if n:IsA("LayerCollector") then return n.Name end
            n = n.Parent
        end
        return "?"
    end

    local function diagText()
        local L = {}
        table.insert(L, ("place=%d  %s  v53"):format(game.PlaceId, os.date("%H:%M:%S")))
        table.insert(L, "")

        local guis = {}
        for _, g in ipairs(pg:GetChildren()) do
            if g:IsA("LayerCollector") then
                local ok, en = pcall(function() return g.Enabled end)
                table.insert(guis, ("%s=%s"):format(g.Name, (ok and en) and "on" or "off"))
            end
        end
        table.insert(L, "GUI: " .. table.concat(guis, " | "))
        table.insert(L, "")

        local bl = {}
        for _, bb in ipairs(btns()) do
            table.insert(bl, ("%s {%s}"):format(bb.t, guiOf(bb.b)))
        end
        table.insert(L, ("BTN (%d): %s"):format(#bl, table.concat(bl, " | ")))
        table.insert(L, "")

        local visL, hidL = {}, {}
        for _, o in ipairs(lapButtonsAll()) do
            if o.vis then table.insert(visL, tostring(o.n)) else table.insert(hidL, tostring(o.n)) end
        end
        table.insert(L, ("LAP vis=[%s] hid=[%s]"):format(table.concat(visL, ","), table.concat(hidL, ",")))
        table.insert(L, "")

        local hidden = {}
        local rg = pg:FindFirstChild("RacingUI")
        if rg then
            for _, d in ipairs(rg:GetDescendants()) do
                if d:IsA("GuiButton") and not d.Visible then
                    local parts = {}
                    if d:IsA("TextButton") and d.Text ~= "" then table.insert(parts, d.Text) end
                    for _, ch in ipairs(d:GetDescendants()) do
                        if ch:IsA("TextLabel") and ch.Text ~= "" then table.insert(parts, ch.Text) end
                    end
                    table.insert(hidden, ("%s/%s"):format(norm(d.Name), norm(table.concat(parts, " "))))
                    if #hidden >= 40 then break end
                end
            end
        end
        table.insert(L, ("HIDDEN RacingUI (%d): %s"):format(#hidden, table.concat(hidden, " | ")))
        table.insert(L, "")

        local rem2 = {}
        for _, root in ipairs({game:GetService("ReplicatedStorage"), workspace, game:GetService("ReplicatedFirst")}) do
            for _, d in ipairs(root:GetDescendants()) do
                if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") or d:IsA("UnreliableRemoteEvent") then
                    local nm = d.Name:lower()
                    if string.find(nm, "race", 1, true) or string.find(nm, "lap", 1, true)
                       or string.find(nm, "host", 1, true) or string.find(nm, "room", 1, true)
                       or string.find(nm, "start", 1, true) then
                        table.insert(rem2, d:GetFullName())
                        if #rem2 >= 60 then break end
                    end
                end
            end
        end
        table.insert(L, ("REM RACE (%d): %s"):format(#rem2, table.concat(rem2, " | ")))
        table.insert(L, "")

        local vals2 = {}
        for _, root in ipairs({game:GetService("ReplicatedStorage"), workspace, pg}) do
            for _, d in ipairs(root:GetDescendants()) do
                if d:IsA("IntValue") or d:IsA("NumberValue") or d:IsA("StringValue") then
                    local nm = d.Name:lower()
                    if string.find(nm, "lap", 1, true) or string.find(nm, "racephase", 1, true)
                       or string.find(nm, "phase", 1, true) then
                        table.insert(vals2, ("%s=%s"):format(d:GetFullName(), tostring(d.Value)))
                        if #vals2 >= 40 then break end
                    end
                end
            end
        end
        table.insert(L, ("VAL2 (%d): %s"):format(#vals2, table.concat(vals2, " | ")))
        table.insert(L, "")

        local races = {}
        for _, d in ipairs(workspace:GetChildren()) do
            if d:IsA("Model") and d:FindFirstChild("Checkpoints") then
                local ph = d:GetAttribute("RacePhase")
                table.insert(races, ("%s phase=%s"):format(d.Name, tostring(ph)))
            end
        end
        table.insert(L, "RACE: " .. table.concat(races, " | "))
        table.insert(L, "")
        table.insert(L, ("CP: active=%s busy=%s last=%s everNum=%s resets=%d stall=%ds label=[%s]"):format(
            tostring(CP.active), tostring(CP.busy), tostring(CP.lastNum), tostring(CP.everNum),
            CP.resets, CP.stallSec, tostring(CP.labelText)))
        table.insert(L, ("HUD: inRaceHUD=%s raceModal=%s play=%s"):format(
            tostring(playerInRaceHUD()), tostring(isResultModalVisible()), tostring(S.play)))
        if IDLE then
            table.insert(L, ("IDLE: enabled=%s busy=%s timeout=%ds retry=%ds lastInRace=%.1f lastCp=%.1f lastTrigger=%.1f"):format(
                tostring(AUTO.enabled), tostring(AUTO.busy), IDLE.timeoutSec, IDLE.retrySec,
                os.clock() - IDLE.lastInRace, os.clock() - IDLE.lastCp, os.clock() - IDLE.lastTrigger))
        end
        table.insert(L, ("HOSTLOG (%d): %s"):format(#HOST_LOG, table.concat(HOST_LOG, " || ")))
        return table.concat(L, "\n")
    end

    local function showDiag(text, secs)
        secs = secs or 5
        S.diagUntil = os.clock() + secs
        pcall(print, "[DIAG]\n" .. text)
        pcall(function() writefile("diag_output.txt", text) end)

        local old = pg:FindFirstChild("DiagGUI")
        if old then old:Destroy() end

        local osg = Instance.new("ScreenGui")
        osg.Name = "DiagGUI"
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
        lbl.TextSize = 14
        lbl.Font = Enum.Font.Code
        lbl.TextWrapped = true
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.TextYAlignment = Enum.TextYAlignment.Top

        task.delay(secs, function()
            pcall(function() if osg and osg.Parent then osg:Destroy() end end)
        end)
    end

    local function findHostBtn()
        for _, b in ipairs(btns()) do
            if b.t == "host race" or string.find(b.t, "host race", 1, true) then
                return b
            end
        end
        return nil
    end

    local function doHostFlow(laps)
        laps = tonumber(laps) or 20

        local hostOk = false
        local modes = {"click", "act", "downup"}
        for mi, mode in ipairs(modes) do
            if CTX.stop then break end
            local before = btnSet()
            local hb = findHostBtn()
            if not hb then
                openRaceMenu()
                task.wait(0.5)
                hb = findHostBtn()
            end
            if hb then
                if stt then stt.Text = ("host %s %d/3"):format(mode, mi) end
                fireMode(hb.b, mode)
                task.wait(0.8)
                local nb = newButtons(before)
                local names = {}
                for i = 1, math.min(#nb, 5) do table.insert(names, nb[i].t) end
                logHost(("%s -> %d new btn [%s]"):format(mode, #nb, table.concat(names, ", ")))
                if #nb > 0 or lapPanelOpen() then hostOk = true; break end
            else
                logHost(("mode %s: host btn tidak ada"):format(mode))
            end
            task.wait(0.2)
        end
        if not hostOk then
            if revealHiddenLapPanel() then
                task.wait(0.4)
                logHost("reveal hidden panel")
                hostOk = lapPanelOpen()
            end
        end
        if not hostOk then
            pcall(function() showDiag("HOST RACE GAGAL (semua mode)\n\n" .. diagText(), 8) end)
            return false
        end
        task.wait(0.3)

        local circuitBtn = nil
        for _, bb in ipairs(btns()) do
            if bb.t == "circuit" then circuitBtn = bb; break end
        end
        if circuitBtn then
            local raw = circuitBtn.raw or ""
            local already = string.find(raw, "✓", 1, true) ~= nil
                or string.find(raw, "✔", 1, true) ~= nil
            if not already then
                fire(circuitBtn.b)
                task.wait(0.4)
                logHost("mode circuit clicked")
            else
                logHost("mode circuit already selected")
            end
        else
            logHost("tombol circuit tidak terlihat")
        end

        local okLap = selectLap(laps)
        if not okLap then
            logHost(("lap %d tidak terverifikasi"):format(laps))
        end
        task.wait(0.3)

        for _, mode in ipairs({"click", "act", "downup"}) do
            local hb2 = nil
            for _, bb in ipairs(btns()) do
                if bb.t == "host" then hb2 = bb; break end
            end
            if not hb2 then break end
            fireMode(hb2.b, mode)
            task.wait(0.6)
            if findMyRoomStart() then break end
            local foundStart = false
            for _, nb in ipairs(btns()) do
                if nb.t == "start race" then foundStart = true; break end
            end
            if foundStart then break end
        end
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

        logHost("start room tidak muncul")
        pcall(function() showDiag("START ROOM TIDAK MUNCUL\n\n" .. diagText(), 8) end)
        return false
    end

    startPlay = function()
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
        cpStop()
        pcall(RunService.UnbindFromRenderStep, "REP_IN")
        local dg2 = pg:FindFirstChild("DiagGUI")
        if dg2 then dg2:Destroy() end
        gui:Destroy()
    end, 32)

    ba = mk("AUTO OFF", 26, 86, Color3.fromRGB(35, 35, 42), function()
        AUTO.enabled = not AUTO.enabled
        ba.Text = "AUTO " .. (AUTO.enabled and "ON" or "OFF")
        upd()
    end, 60)

    bd = mk("DIAG", 118, 46, Color3.fromRGB(45, 45, 90), function()
        local old = pg:FindFirstChild("DiagGUI")
        if old then old:Destroy() end
        showDiag(diagText(), 5)
    end, 60)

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

    local function racePhase(r)
        if not r or not r.Parent then return nil end
        local ph = r:GetAttribute("RacePhase")
        if ph ~= nil then return tostring(ph) end
        for _, d in ipairs(r:GetDescendants()) do
            if d:IsA("StringValue") then
                local n = d.Name:lower()
                if n == "racephase" or n == "phase" or n == "state" or n == "status" then
                    return tostring(d.Value)
                end
            end
        end
        return nil
    end

    local function waitPhaseRunning(r, timeout)
        local dl = os.clock() + (timeout or 30)
        while os.clock() < dl and not CTX.stop do
            local ph = racePhase(r)
            if ph and ph:lower() == "running" then
                AUTO.race = r
                return true
            end
            task.wait(0.2)
        end
        return false
    end

    runCycle = function(isFirst, fromIdle)
        cpStop()
        S.stop = true
        task.wait(0.2)
        local dlp = os.clock() + 3
        while S.play and os.clock() < dlp do task.wait(0.05) end

        clickCloseNow()
        task.wait(0.5)
        if fromIdle then
            task.wait(1)
        else
            task.wait(15)
        end

        local r = findBestRace()
        if not r then
            stt.Text = "race tidak ditemukan"
            return false
        end
        AUTO.race = r

        if not teleportToStartArea(r) then
            stt.Text = "gagal teleport"
            return false
        end
        task.wait(1.2)

        local dlUI = os.clock() + 8
        while os.clock() < dlUI and not CTX.stop do
            if findHostBtn() or lapPanelOpen() then break end
            task.wait(0.3)
        end
        if not findHostBtn() and not lapPanelOpen() then
            revealHiddenLapPanel()
            task.wait(0.5)
        end

        waitRaceIdle(r, 8)

        local laps = AUTO_LAPS_OVERRIDE or AUTO.laps or 20

        local okFlow = tryReuseRoom()
        if not okFlow then
            okFlow = doHostFlow(laps)
        end

        if not okFlow then
            stt.Text = "host gagal, coba remote..."
            forceLapsValue(laps)
            if tryFireHostRemote(laps) then
                task.wait(1.0)
                local dl = os.clock() + 10
                while os.clock() < dl and not CTX.stop do
                    local myStart = findMyRoomStart()
                    if myStart then
                        fire(myStart.b)
                        task.wait(0.5)
                        okFlow = true
                        break
                    end
                    task.wait(0.4)
                end
            end
        end

        if not okFlow then
            stt.Text = "gagal host/start room"
            return false
        end
        AUTO.hostedOnce = true

        if not waitPhaseRunning(r, 30) then
            stt.Text = "race tidak Running"
            return false
        end

        while S.play and not CTX.stop do task.wait(0.1) end

        task.wait(5)
        if stt then stt.Text = "tunggu lampu selesai..." end
        task.wait(0.01)

        S.loop = true
        bl.Text = "LOOP ON"
        bl.BackgroundColor3 = Color3.fromRGB(50, 80, 190)
        S.stop = false
        S.startIdx = 1
        cpStart()
        startPlay()
        return true
    end

    doStart = function(isIdle)
        if S.rec or AUTO.busy then return end
        AUTO_LAPS_OVERRIDE = 20
        AUTO.laps = 20
        AUTO.enabled = true
        AUTO.lastTrigger = os.clock()
        if IDLE then
            IDLE.lastTrigger = os.clock()
            IDLE.lastInRace = os.clock()
            IDLE.lastCp = os.clock()
        end
        ba.Text = "AUTO ON"
        AUTO.busy = true
        S.stop = true
        task.wait(0.3)
        task.spawn(function()
            local ok, err = pcall(runCycle, true, isIdle)
            if not ok then
                stt.Text = "ERR: " .. tostring(err)
            end
            AUTO.busy = false
            if IDLE then
                IDLE.lastInRace = os.clock()
                IDLE.lastCp = os.clock()
            end
            upd()
        end)
    end

    -- ===================== IDLE monitor v53: pakai partisipasi pemain, BUKAN RacePhase =====================
    IDLE = {
        timeoutSec = 120,
        retrySec = 60,
        lastInRace = 0,
        lastCp = 0,
        lastTrigger = 0,
        lastCPNum = nil,
        lastLap = nil,
    }

    task.spawn(function()
        IDLE.lastInRace = os.clock()
        IDLE.lastCp = os.clock()
        while not CTX.stop do
            task.wait(0.5)
            if CTX.stop then break end
            local now = os.clock()
            if not AUTO.enabled then
                IDLE.lastInRace = now
                IDLE.lastCp = now
            elseif AUTO.busy or S.rec or S.play or CP.active then
                -- countdown / host flow / replay / CP monitor dihitung sebagai aktivitas
                IDLE.lastInRace = now
                IDLE.lastCp = now
            else
                -- v53: in-race hanya jika pemain benar-benar ikut balapan
                local inRace = false
                if S.play and CP.active then inRace = true end
                if playerInRaceHUD() then inRace = true end
                if isResultModalVisible() then inRace = true end
                if inRace then IDLE.lastInRace = now end

                if CP.lastNum ~= nil and CP.lastNum ~= IDLE.lastCPNum then
                    IDLE.lastCPNum = CP.lastNum
                    IDLE.lastCp = now
                end
                if CP.lastLap ~= nil and CP.lastLap ~= IDLE.lastLap then
                    IDLE.lastLap = CP.lastLap
                    IDLE.lastCp = now
                end

                local notInRaceLong = (now - IDLE.lastInRace) >= IDLE.timeoutSec
                local noCpLong = (now - IDLE.lastCp) >= IDLE.timeoutSec
                if (notInRaceLong or noCpLong) and (now - IDLE.lastTrigger) >= IDLE.retrySec then
                    IDLE.lastTrigger = now
                    IDLE.lastInRace = now
                    IDLE.lastCp = now
                    if stt then stt.Text = "IDLE 120s -> auto START" end
                    pcall(print, "[ride_obf] IDLE 120s -> auto restart via START")
                    if bst then
                        bst.Text = "START..."
                        task.delay(2, function() if bst then bst.Text = "START" end end)
                    end
                    pcall(doStart, true)
                end
            end
        end
    end)

    task.spawn(function()
        while not CTX.stop do
            task.wait(0.25)
            if AUTO.enabled and not AUTO.busy and not S.rec then
                if os.clock() - AUTO.lastTrigger >= 10 then
                    local r = AUTO.race
                    local running = false
                    if r and r.Parent then
                        running = (racePhase(r) or ""):lower() == "running"
                    end
                    if not running and isResultModalVisible() then
                        AUTO.lastTrigger = os.clock()
                        AUTO.busy = true
                        S.stop = true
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
