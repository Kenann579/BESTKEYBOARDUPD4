local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local VIM = game:GetService("VirtualInputManager")
local HTTP = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local LAYOUT_FILE = "MobileKeyboardLayout.json"
local CONFIG_FILE = "MobileKeyboardConfigs.json"
local Y_OFFSET = 0
local MIN_CLICK = 0.03

local env = (getgenv and getgenv()) or _G
if env.MobileKeyboardCleanup then pcall(env.MobileKeyboardCleanup) end
env.MobileKeyboardCleanup = nil

local conns = {}
local function C(signal, fn)
    conns[#conns + 1] = signal:Connect(fn)
end

local function getParent()
    local ok, ui = pcall(function() return gethui() end)
    if ok and ui then return ui end
    ok, ui = pcall(function() return game:GetService("CoreGui") end)
    if ok and ui then return ui end
    return Players.LocalPlayer:WaitForChild("PlayerGui")
end

local Parent = getParent()
local oldGui = Parent:FindFirstChild("MobileKeyboard")
if oldGui then oldGui:Destroy() end

local cfgErr = nil
local ok, err = pcall(function()

local Gui = Instance.new("ScreenGui")
Gui.Name = "MobileKeyboard"
Gui.ResetOnSpawn = false
Gui.IgnoreGuiInset = true
Gui.DisplayOrder = 600
Gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
Gui.Parent = Parent

local KEYCOL = Color3.fromRGB(45, 45, 55)
local PRESS = Color3.fromRGB(50, 200, 100)
local ON = PRESS
local SPAWNCOL = Color3.new(0, 0, 0)
local RED = Color3.fromRGB(220, 50, 50)
local GREY = Color3.fromRGB(190, 190, 200)
local KC = Enum.KeyCode
local BS, BT, KS, KT = 1, 0.45, 1, 0
local DEF_BT = 0.45

local function btn(par, txt, x, y, w, h, col, ts, z, r)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, w, 0, h)
    b.Position = UDim2.new(0, x, 0, y)
    b.BackgroundColor3 = col
    b.BorderSizePixel = 0
    b.AutoButtonColor = false
    b.Text = txt
    b.TextColor3 = Color3.new(1, 1, 1)
    b.TextSize = ts
    b.TextWrapped = true
    b.ZIndex = z or 100
    b.Active = true
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, r or 5)
    b.Parent = par
    return b
end

local function lbl(par, txt, x, y, w, h, ts, col)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(0, w, 0, h)
    l.Position = UDim2.new(0, x, 0, y)
    l.BackgroundTransparency = 1
    l.Text = txt
    l.TextColor3 = col or Color3.new(1, 1, 1)
    l.TextSize = ts
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.ZIndex = 131
    l.Parent = par
    return l
end

local held = {}
local function key(k, down)
    if not k then return end
    if down then
        held[k] = (held[k] or 0) + 1
        if held[k] == 1 then pcall(VIM.SendKeyEvent, VIM, true, k, false, game) end
    elseif held[k] then
        held[k] = held[k] - 1
        if held[k] <= 0 then
            held[k] = nil
            pcall(VIM.SendKeyEvent, VIM, false, k, false, game)
        end
    end
end

local lastDt = 1 / 60
local function clickPos()
    local c = env.MobileCursorPos
    if c then return c.X, c.Y end
    local p = UIS:GetMouseLocation()
    return p.X, p.Y
end

local blocks = 0
local function setCursorActive(a)
    local f = env.MobileCursorSetActive
    if f then pcall(f, a) end
end
local function block()
    blocks = blocks + 1
    setCursorActive(false)
end
local function unblock()
    blocks = math.max(0, blocks - 1)
    if blocks == 0 then
        task.delay(0.08, function()
            if blocks == 0 then setCursorActive(true) end
        end)
    end
end

local function sendMouse(idx, down)
    local x, y = clickPos()
    y = y + Y_OFFSET
    local m = UIS:GetMouseLocation()
    if math.abs(m.X - x) > 1 or math.abs(m.Y - y) > 1 then
        pcall(VIM.SendMouseMoveEvent, VIM, x, y, game)
    end
    pcall(VIM.SendMouseButtonEvent, VIM, x, y, idx, down, game, 0)
end

local function pressMouse(idx)
    local t0 = os.clock()
    sendMouse(idx, true)
    block()
    return function()
        local wait = math.max(MIN_CLICK, lastDt * 1.5) - (os.clock() - t0)
        local function up()
            sendMouse(idx, false)
            unblock()
        end
        if wait > 0 then task.delay(wait, up) else up() end
    end
end

local active = {}
local function isPointer(i)
    return i.UserInputType == Enum.UserInputType.Touch
        or i.UserInputType == Enum.UserInputType.MouseButton1
end
local function track(input, fn, grace)
    local e = { input = input, fn = fn, grace = grace or 0.4 }
    table.insert(active, e)
    return e
end
local function endEntry(e)
    for n = #active, 1, -1 do
        if active[n] == e then
            table.remove(active, n)
            e.fn()
            return
        end
    end
end
local function isStale(e)
    local st = e.input.UserInputState
    return st == Enum.UserInputState.End or st == Enum.UserInputState.Cancel
end

C(UIS.InputEnded, function(input)
    if not isPointer(input) then return end
    for n = #active, 1, -1 do
        local e = active[n]
        if e.input == input or (input.UserInputType == Enum.UserInputType.MouseButton1
            and e.input.UserInputType == Enum.UserInputType.MouseButton1) then
            table.remove(active, n)
            e.fn()
        end
    end
end)

C(RunService.Heartbeat, function(dt)
    lastDt = dt
    for n = #active, 1, -1 do
        local e = active[n]
        local st = e.input.UserInputState
        if st == Enum.UserInputState.End then
            table.remove(active, n)
            e.fn()
        elseif st == Enum.UserInputState.Cancel then
            e.cancelAt = e.cancelAt or os.clock()
            if os.clock() - e.cancelAt >= e.grace then
                table.remove(active, n)
                e.fn()
            end
        else
            e.cancelAt = nil
        end
    end
end)

local function releaseAll()
    for n = #active, 1, -1 do
        local e = table.remove(active, n)
        e.fn()
    end
    for k in pairs(held) do pcall(VIM.SendKeyEvent, VIM, false, k, false, game) end
    held = {}
end
local function p2(i) return Vector2.new(i.Position.X, i.Position.Y) end

env.MobileKeyboardCleanup = function()
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    for k in pairs(held) do pcall(VIM.SendKeyEvent, VIM, false, k, false, game) end
    pcall(function() Gui:Destroy() end)
end

local function drag(gui, onTap)
    local e, start, from, moved
    gui.InputBegan:Connect(function(input)
        if not isPointer(input) then return end
        if e then
            if isStale(e) then endEntry(e) else return end
        end
        start, from, moved = p2(input), gui.Position, false
        e = track(input, function()
            local tap = not moved
            e = nil
            if tap and onTap then onTap() end
        end)
    end)
    C(UIS.InputChanged, function(input)
        if not e then return end
        if input == e.input or input.UserInputType == Enum.UserInputType.MouseMovement then
            local d = p2(input) - start
            if not moved and d.Magnitude > 10 then moved = true end
            if moved then
                gui.Position = UDim2.new(from.X.Scale, from.X.Offset + d.X, from.Y.Scale, from.Y.Offset + d.Y)
            end
        end
    end)
end

local function dragTo(gui, from, d)
    local s = Gui.AbsoluteSize
    if s.X <= 0 or s.Y <= 0 then s = workspace.CurrentCamera.ViewportSize end
    local x = from.X.Scale * s.X + from.X.Offset + d.X
    local y = from.Y.Scale * s.Y + from.Y.Offset + d.Y
    x = math.clamp(x, 0, math.max(0, s.X - gui.AbsoluteSize.X))
    y = math.clamp(y, 0, math.max(0, s.Y - gui.AbsoluteSize.Y))
    gui.Position = UDim2.new(0, x, 0, y)
end

local Toggle = btn(Gui, "\u{2328}", 0, 0, 50, 50, Color3.fromRGB(80, 150, 255), 22, 100, 10)
Toggle.Position = UDim2.new(0.5, -25, 0, 10)

local Panel = Instance.new("Frame")
Panel.Size = UDim2.new(0, 680, 0, 196)
Panel.AnchorPoint = Vector2.new(0.5, 0)
Panel.Position = UDim2.new(0.5, 0, 0, 70)
Panel.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
Panel.BorderSizePixel = 0
Panel.Visible = false
Panel.ZIndex = 99
Panel.Active = true
Instance.new("UICorner", Panel).CornerRadius = UDim.new(0, 8)
Panel.Parent = Gui

local UIScaleObj = Instance.new("UIScale", Panel)
local baseScale = 1
local cam = workspace.CurrentCamera
if cam then baseScale = math.clamp((cam.ViewportSize.X - 20) / 680, 0.4, 1) end
UIScaleObj.Scale = baseScale

local function applyKbStyle()
    UIScaleObj.Scale = math.clamp(baseScale * KS, 0.25, 1.6)
    Panel.BackgroundTransparency = KT
    for _, d in ipairs(Panel:GetDescendants()) do
        if d:IsA("TextButton") then d.BackgroundTransparency = KT end
    end
end

local function makePage()
    local f = Instance.new("Frame")
    f.Size = UDim2.new(1, 0, 1, 0)
    f.BackgroundTransparency = 1
    f.ZIndex = 99
    f.Parent = Panel
    return f
end
local KeysPage, OtherPage, StylePage, EditPage = makePage(), makePage(), makePage(), makePage()
OtherPage.Visible, StylePage.Visible, EditPage.Visible = false, false, false

local locked, isAdding, spawnN = false, false, 0
local editMode, curTab, selected = false, 1, nil
local selectItem, saveLayout

-- shapes a generated button can have (tap "Shape" in the Edit tab to cycle)
local SHAPES = { "round", "soft", "square", "circle" }
local SHAPE_NAMES = { round = "Rounded", soft = "Soft", square = "Square", circle = "Circle/Pill" }

local function applyShape(c)
    local shape = c:GetAttribute("Shape") or "round"
    local w, h = c.Size.X.Offset, c.Size.Y.Offset
    local r
    if shape == "square" then
        r = 0
    elseif shape == "soft" then
        r = 6
    elseif shape == "circle" then
        r = math.min(w, h) / 2
    else
        r = (c:GetAttribute("BaseR") or 8) * BS * (c:GetAttribute("US") or 1)
    end
    local uc = c:FindFirstChildOfClass("UICorner")
    if uc then uc.CornerRadius = UDim.new(0, r) end
    local sb = c:FindFirstChild("SelBox")
    local sc = sb and sb:FindFirstChildOfClass("UICorner")
    if sc then sc.CornerRadius = UDim.new(0, r) end
end

local function shell(w, h, pos, radius, opts)
    spawnN = spawnN + 1
    local off = (spawnN % 6) * 14
    local us = (opts and opts.us) or 1
    local ut = opts and opts.ut
    local sw, sh = w * BS * us, h * BS * us
    local b = btn(Gui, "", 0, 0, sw, sh, SPAWNCOL, math.clamp(17 * BS * us, 10, 40), 110, radius * BS * us)
    b.Name = "CustomSpawnedBtn"
    b.Position = pos or UDim2.new(0.5, -sw / 2 + off, 0.5, -sh / 2 + off)
    b.BackgroundTransparency = ut or BT
    b:SetAttribute("BaseW", w)
    b:SetAttribute("BaseH", h)
    b:SetAttribute("BaseR", radius)
    b:SetAttribute("US", us)
    if ut then b:SetAttribute("UT", ut) end
    if opts and opts.shape then b:SetAttribute("Shape", opts.shape) end
    local x = btn(b, "X", 0, 0, 14, 14, RED, 8, 115, 7)
    x.Name = "DeleteBtn"
    x.Position = UDim2.new(1, -9, 0, -5)
    x.Visible = not locked
    local sel = Instance.new("Frame")
    sel.Name = "SelBox"
    sel.Size = UDim2.new(1, 0, 1, 0)
    sel.BackgroundTransparency = 1
    sel.ZIndex = 113
    sel.Visible = false
    Instance.new("UICorner", sel).CornerRadius = UDim.new(0, radius * BS * us)
    local st = Instance.new("UIStroke")
    st.Color = Color3.fromRGB(255, 220, 60)
    st.Thickness = 3
    st.Parent = sel
    sel.Parent = b
    applyShape(b)
    return b, x
end

local function styleItem(c)
    local bw, bh = c:GetAttribute("BaseW"), c:GetAttribute("BaseH")
    if not bw or not bh then return end
    local us = c:GetAttribute("US") or 1
    local nw, nh = bw * BS * us, bh * BS * us
    local ow, oh = c.Size.X.Offset, c.Size.Y.Offset
    c.Size = UDim2.new(0, nw, 0, nh)
    c.Position = c.Position + UDim2.new(0, (ow - nw) / 2, 0, (oh - nh) / 2)
    c.BackgroundTransparency = c:GetAttribute("UT") or BT
    c.TextSize = math.clamp(17 * BS * us, 10, 40)
    applyShape(c)
    if c:GetAttribute("Kind") == "joy" then
        local k = c:FindFirstChild("Knob")
        if k then k.Size = UDim2.new(0, 44 * BS * us, 0, 44 * BS * us) end
    end
    local s = Gui.AbsoluteSize
    if s.X > 0 and s.Y > 0 then
        local x = c.Position.X.Scale * s.X + c.Position.X.Offset
        local y = c.Position.Y.Scale * s.Y + c.Position.Y.Offset
        c.Position = UDim2.new(0, math.clamp(x, 0, math.max(0, s.X - nw)), 0, math.clamp(y, 0, math.max(0, s.Y - nh)))
    end
end

local function applyBtnStyle()
    for _, c in ipairs(Gui:GetChildren()) do
        if c.Name == "CustomSpawnedBtn" then styleItem(c) end
    end
end

-- one generated item; hk = { down, up, move } hooks for what it does
local function item(kind, w, h, pos, radius, opts, hk, exact, grace)
    local b, x = shell(w, h, pos, radius, opts)
    b:SetAttribute("Kind", kind)
    local e, start, from, moved
    b.InputBegan:Connect(function(input)
        if not isPointer(input) then return end
        if e then
            if isStale(e) then endEntry(e) else return end
        end
        start, from, moved = p2(input), b.Position, false
        e = track(input, function()
            local m = moved
            e = nil
            if hk.up then hk.up() end
            if m then saveLayout() end
        end, grace)
        if editMode then selectItem(b) elseif hk.down then hk.down() end
    end)
    local conn = UIS.InputChanged:Connect(function(input)
        if not e then return end
        if input ~= e.input and input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
        local d = p2(input) - start
        if locked and not editMode then
            if hk.move then hk.move(d) end
            return
        end
        if not moved and d.Magnitude > 10 then
            moved = true
            if hk.up then hk.up() end
        end
        if moved then dragTo(b, from, d) end
    end)
    x.Activated:Connect(function()
        b:Destroy()
        saveLayout()
    end)
    b.Destroying:Connect(function()
        conn:Disconnect()
        if hk.up then hk.up() end
        if selected == b then pcall(selectItem, nil) end
    end)
    if not exact then task.delay(0.3, saveLayout) end
    return b
end

local function spawnKey(text, code, w, h, pos, exact, opts)
    if not exact then
        w = math.max((w or 50) * 1.3, 60)
        h = math.max((h or 40) * 1.6, 52)
    end
    local b
    local pressed = false
    local hk = {}
    hk.down = function()
        if code then
            pressed = true
            key(code, true)
            b.BackgroundColor3 = PRESS
        end
    end
    hk.up = function()
        if pressed then
            pressed = false
            key(code, false)
            b.BackgroundColor3 = SPAWNCOL
        end
    end
    b = item("key", w, h, pos, 8, opts, hk, exact)
    b.Text = text
    b:SetAttribute("KeyName", code and code.Name or "")
end

local function spawnMouse(idx, pos, exact, opts)
    local b
    local rel = nil
    local hk = {}
    hk.down = function()
        if locked then
            rel = pressMouse(idx)
            b.BackgroundColor3 = PRESS
        end
    end
    hk.up = function()
        if rel then
            local f = rel
            rel = nil
            b.BackgroundColor3 = SPAWNCOL
            f()
        end
    end
    b = item("mouse", 72, 72, pos, 12, opts, hk, exact, 0)
    if opts and opts.name and opts.name ~= "" then
        b.Text = opts.name
    else
        b.Text = (idx == 0) and "LMB" or "RMB"
    end
    b:SetAttribute("Mouse", idx)
end

local JOYSZ, JOYR, DEAD = 110, 38, 13

local function spawnJoy(pos, exact, opts)
    local scheme = (opts and opts.scheme) or "wasd"
    local codes
    if scheme == "arrows" then
        codes = { KC.Up, KC.Down, KC.Left, KC.Right }
    else
        codes = { KC.W, KC.S, KC.A, KC.D }
    end
    local b, knob
    local dirs = { false, false, false, false }
    local function setDir(n, want)
        if dirs[n] ~= want then
            dirs[n] = want
            key(codes[n], want)
        end
    end
    local function applyDirs(v)
        local dz = DEAD * BS * (b:GetAttribute("US") or 1)
        setDir(1, v.Y < -dz)
        setDir(2, v.Y > dz)
        setDir(3, v.X < -dz)
        setDir(4, v.X > dz)
    end
    local hk = {}
    hk.move = function(d)
        local v = d
        local r = JOYR * BS * (b:GetAttribute("US") or 1)
        if v.Magnitude > r then v = v.Unit * r end
        knob.Position = UDim2.new(0.5, v.X, 0.5, v.Y)
        applyDirs(v)
    end
    hk.up = function()
        if knob then knob.Position = UDim2.new(0.5, 0, 0.5, 0) end
        applyDirs(Vector2.new(0, 0))
    end
    b = item("joy", JOYSZ, JOYSZ, pos, JOYSZ / 2, opts, hk, exact)
    b:SetAttribute("Scheme", scheme)
    if opts and opts.name then b.Text = opts.name end
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.new(1, 1, 1)
    stroke.Transparency = 0.5
    stroke.Thickness = 2
    stroke.Parent = b
    local us0 = (opts and opts.us) or 1
    knob = Instance.new("Frame")
    knob.Name = "Knob"
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.new(0.5, 0, 0.5, 0)
    knob.Size = UDim2.new(0, 44 * BS * us0, 0, 44 * BS * us0)
    knob.BackgroundColor3 = Color3.new(1, 1, 1)
    knob.BackgroundTransparency = 0.25
    knob.BorderSizePixel = 0
    knob.ZIndex = 111
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)
    knob.Parent = b
end

local function collect()
    local s = Gui.AbsoluteSize
    if s.X <= 0 or s.Y <= 0 then return nil end
    local list = {}
    for _, c in ipairs(Gui:GetChildren()) do
        if c.Name == "CustomSpawnedBtn" then
            table.insert(list, {
                kind = c:GetAttribute("Kind") or "key",
                text = c.Text,
                key = c:GetAttribute("KeyName") or "",
                mouse = c:GetAttribute("Mouse"),
                w = c:GetAttribute("BaseW") or c.Size.X.Offset,
                h = c:GetAttribute("BaseH") or c.Size.Y.Offset,
                us = c:GetAttribute("US"),
                ut = c:GetAttribute("UT"),
                shape = c:GetAttribute("Shape"),
                scheme = c:GetAttribute("Scheme"),
                sx = c.Position.X.Scale + c.Position.X.Offset / s.X,
                sy = c.Position.Y.Scale + c.Position.Y.Offset / s.Y,
            })
        end
    end
    return list
end

saveLayout = function()
    if not writefile then return end
    local list = collect()
    if not list then return end
    pcall(function()
        writefile(LAYOUT_FILE, HTTP:JSONEncode({
            locked = locked,
            buttons = list,
            style = { bs = BS, bt = BT, ks = KS, kt = KT },
        }))
    end)
end

local function kc(name)
    local ok2, v = pcall(function() return KC[name] end)
    if ok2 then return v end
    return nil
end

local function makeKey(page, label, code, w, h, x, y, sw, sh)
    local b = btn(page, label, x, y, w, h, KEYCOL, 11, 100, 4)
    local e
    b.InputBegan:Connect(function(input)
        if not isPointer(input) then return end
        if e then
            if isStale(e) then endEntry(e) else return end
        end
        if isAdding then
            spawnKey(label, code, sw or w, sh or h)
            return
        end
        key(code, true)
        b.BackgroundColor3 = PRESS
        e = track(input, function()
            e = nil
            key(code, false)
            b.BackgroundColor3 = KEYCOL
        end)
    end)
    return b
end

local NUM = { ["1"] = "One", ["2"] = "Two", ["3"] = "Three", ["4"] = "Four", ["5"] = "Five",
    ["6"] = "Six", ["7"] = "Seven", ["8"] = "Eight", ["9"] = "Nine", ["0"] = "Zero" }
local SYM = { ["`"] = "Backquote", ["-"] = "Minus", ["="] = "Equals", ["["] = "LeftBracket",
    ["]"] = "RightBracket", ["\\"] = "BackSlash", [";"] = "Semicolon", ["'"] = "Quote",
    [","] = "Comma", ["."] = "Period", ["/"] = "Slash" }

local function row(page, y, h, gap, dw, items)
    local x = 10
    for _, it in ipairs(items) do
        local label, name, w
        if type(it) == "table" then
            label, name, w = it[1], it[2], it[3]
        else
            label, name, w = it, NUM[it] or SYM[it] or it, dw
        end
        local code = kc(name)
        if code then makeKey(page, label, code, w, h, x, y) end
        x = x + w + gap
    end
end

row(KeysPage, 8, 24, 5, 35, { { "Esc", "Escape", 40 }, "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12" })
row(KeysPage, 36, 26, 3, 38, { "`", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=", { "Bksp", "Backspace", 50 } })
row(KeysPage, 64, 26, 3, 38, { { "Tab", "Tab", 50 }, "Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "[", "]", { "\\", "BackSlash", 45 } })
row(KeysPage, 92, 26, 3, 38, { { "Caps", "CapsLock", 58 }, "A", "S", "D", "F", "G", "H", "J", "K", "L", ";", "'", { "Enter", "Return", 75 } })
row(KeysPage, 120, 26, 3, 38, { { "Shift", "LeftShift", 70 }, "Z", "X", "C", "V", "B", "N", "M", ",", ".", "/" })
do
    local up = kc("Up")
    if up then makeKey(KeysPage, "\u{25B2}", up, 38, 26, 496, 120) end
    local rs = kc("RightShift")
    if rs then makeKey(KeysPage, "RShift", rs, 56, 26, 537, 120) end
end
row(KeysPage, 148, 26, 3, 38, { { "Ctrl", "LeftControl", 55 }, { "Alt", "LeftAlt", 50 }, { "Spacebar", "Space", 220 },
    { "Alt", "RightAlt", 50 }, { "Ctrl", "RightControl", 55 }, { "\u{25C4}", "Left", 38 }, { "\u{25BC}", "Down", 38 }, { "\u{25BA}", "Right", 38 } })

do
    local jt = btn(OtherPage, "Joystick\n(WASD)", 10, 8, 130, 80, KEYCOL, 13, 100, 6)
    jt.InputBegan:Connect(function(input)
        if isPointer(input) and isAdding then spawnJoy() end
    end)
    local ja = btn(OtherPage, "Joystick\n(Arrows)", 480, 8, 100, 80, KEYCOL, 13, 100, 6)
    ja.InputBegan:Connect(function(input)
        if isPointer(input) and isAdding then spawnJoy(nil, false, { scheme = "arrows" }) end
    end)
    local jump = kc("Space")
    if jump then makeKey(OtherPage, "Jump\n(Space)", jump, 100, 80, 150, 8, 56, 40) end
    local function mouseTile(label, idx, x)
        local b = btn(OtherPage, label, x, 8, 100, 80, KEYCOL, 14, 100, 6)
        local e
        b.InputBegan:Connect(function(input)
            if not isPointer(input) then return end
            if e then
                if isStale(e) then endEntry(e) else return end
            end
            if isAdding then
                spawnMouse(idx)
                return
            end
            local f = pressMouse(idx)
            b.BackgroundColor3 = PRESS
            e = track(input, function()
                e = nil
                b.BackgroundColor3 = KEYCOL
                f()
            end, 0)
        end)
    end
    mouseTile("LMB\n(Left click)", 0, 260)
    mouseTile("RMB\n(Right click)", 1, 370)
    local hint = lbl(OtherPage, "Turn on + then tap a tile to add it to the screen.\nDrag it, then tap Lock so it works. X deletes it.", 10, 100, 560, 40, 13, GREY)
    hint.TextYAlignment = Enum.TextYAlignment.Top
    hint.ZIndex = 100
end

local refreshers = {}
local SW = 140
local function pct(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end
local function refreshAll()
    for _, f in ipairs(refreshers) do f() end
end

local function makeSlider(page, x0, y, name, lo, hi, get, set)
    lbl(page, name, x0, y + 4, 50, 22, 13)
    local hit = Instance.new("Frame")
    hit.Size = UDim2.new(0, SW + 24, 0, 30)
    hit.Position = UDim2.new(0, x0 + 50, 0, y)
    hit.BackgroundTransparency = 1
    hit.Active = true
    hit.ZIndex = 100
    hit.Parent = page
    local trackF = Instance.new("Frame")
    trackF.Size = UDim2.new(0, SW, 0, 8)
    trackF.Position = UDim2.new(0, 12, 0, 11)
    trackF.BackgroundColor3 = Color3.fromRGB(70, 70, 90)
    trackF.BorderSizePixel = 0
    trackF.ZIndex = 100
    Instance.new("UICorner", trackF).CornerRadius = UDim.new(1, 0)
    trackF.Parent = hit
    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = ON
    fill.BorderSizePixel = 0
    fill.ZIndex = 101
    Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
    fill.Parent = trackF
    local knob = Instance.new("Frame")
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Size = UDim2.new(0, 24, 0, 24)
    knob.BackgroundColor3 = Color3.new(1, 1, 1)
    knob.BorderSizePixel = 0
    knob.ZIndex = 102
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)
    knob.Parent = hit
    local valueL = lbl(page, "", x0 + 50 + SW + 28, y + 4, 56, 22, 13)
    local function refresh()
        local t = math.clamp((get() - lo) / (hi - lo), 0, 1)
        knob.Position = UDim2.new(0, 12 + t * SW, 0, 15)
        fill.Size = UDim2.new(t, 0, 1, 0)
        valueL.Text = pct(get())
    end
    refreshers[#refreshers + 1] = refresh
    refresh()
    local e, startX, startT, sc0
    hit.InputBegan:Connect(function(input)
        if not isPointer(input) then return end
        if e then
            if isStale(e) then endEntry(e) else return end
        end
        startX = p2(input).X
        startT = math.clamp((get() - lo) / (hi - lo), 0, 1)
        sc0 = UIScaleObj.Scale
        e = track(input, function()
            e = nil
            saveLayout()
        end, 0)
    end)
    C(UIS.InputChanged, function(input)
        if not e then return end
        if input == e.input or input.UserInputType == Enum.UserInputType.MouseMovement then
            local t = math.clamp(startT + ((p2(input).X - startX) / sc0) / SW, 0, 1)
            set(lo + t * (hi - lo))
            refresh()
        end
    end)
end

do
    lbl(StylePage, "Generated buttons", 10, 6, 220, 22, 14)
    makeSlider(StylePage, 10, 34, "Size", 0.5, 2, function() return BS end, function(v) BS = v applyBtnStyle() end)
    makeSlider(StylePage, 10, 74, "Clear", 0, 0.9, function() return BT end, function(v) BT = v applyBtnStyle() end)
    lbl(StylePage, "Keyboard", 300, 6, 220, 22, 14)
    makeSlider(StylePage, 300, 34, "Size", 0.5, 1.3, function() return KS end, function(v) KS = v applyKbStyle() end)
    makeSlider(StylePage, 300, 74, "Clear", 0, 0.8, function() return KT end, function(v) KT = v applyKbStyle() end)
    local r1 = btn(StylePage, "Reset buttons", 10, 118, 130, 28, KEYCOL, 12, 100, 5)
    r1.Activated:Connect(function()
        BS, BT = 1, DEF_BT
        applyBtnStyle()
        refreshAll()
        saveLayout()
    end)
    local r2 = btn(StylePage, "Reset keyboard", 300, 118, 130, 28, KEYCOL, 12, 100, 5)
    r2.Activated:Connect(function()
        KS, KT = 1, 0
        applyKbStyle()
        refreshAll()
        saveLayout()
    end)
    lbl(StylePage, "Clear = how see-through it is (0% solid)", 10, 154, 500, 20, 12, GREY)
end

-- Page 4: edit one generated button (size, clear, name, shape) or delete them all
local SelLabel = lbl(EditPage, "Tap a generated button to select it", 10, 6, 560, 22, 14)
local NameBox, ShapeBtn
do
    makeSlider(EditPage, 10, 34, "Size", 0.4, 3,
        function() return selected and (selected:GetAttribute("US") or 1) or 1 end,
        function(v)
            if selected then
                selected:SetAttribute("US", v)
                styleItem(selected)
            end
        end)
    makeSlider(EditPage, 10, 74, "Clear", 0, 0.9,
        function() return selected and (selected:GetAttribute("UT") or BT) or BT end,
        function(v)
            if selected then
                selected:SetAttribute("UT", v)
                styleItem(selected)
            end
        end)

    -- rename the selected button
    lbl(EditPage, "Name", 10, 114, 50, 22, 13)
    NameBox = Instance.new("TextBox")
    NameBox.Size = UDim2.new(0, 180, 0, 28)
    NameBox.Position = UDim2.new(0, 60, 0, 110)
    NameBox.BackgroundColor3 = KEYCOL
    NameBox.BorderSizePixel = 0
    NameBox.TextColor3 = Color3.new(1, 1, 1)
    NameBox.PlaceholderText = "button name"
    NameBox.PlaceholderColor3 = GREY
    NameBox.Text = ""
    NameBox.TextSize = 14
    NameBox.ClearTextOnFocus = false
    NameBox.ZIndex = 100
    Instance.new("UICorner", NameBox).CornerRadius = UDim.new(0, 5)
    NameBox.Parent = EditPage
    local nameTarget = nil
    NameBox.Focused:Connect(function() nameTarget = selected end)
    NameBox.FocusLost:Connect(function()
        local t = nameTarget
        nameTarget = nil
        if t and t.Parent then
            t.Text = NameBox.Text
            saveLayout()
        end
    end)

    -- change the shape of the selected button
    lbl(EditPage, "Shape", 10, 148, 50, 22, 13)
    ShapeBtn = btn(EditPage, "Shape: -", 60, 144, 180, 28, KEYCOL, 13, 100, 5)
    ShapeBtn.Activated:Connect(function()
        if not selected then return end
        local cur = selected:GetAttribute("Shape") or "round"
        local idx = 1
        for i, s in ipairs(SHAPES) do
            if s == cur then idx = i end
        end
        local nxt = SHAPES[(idx % #SHAPES) + 1]
        selected:SetAttribute("Shape", nxt)
        applyShape(selected)
        ShapeBtn.Text = "Shape: " .. SHAPE_NAMES[nxt]
        saveLayout()
    end)

    local resetOne = btn(EditPage, "Reset this", 300, 34, 130, 28, KEYCOL, 12, 100, 5)
    resetOne.Activated:Connect(function()
        if selected then
            selected:SetAttribute("US", 1)
            selected:SetAttribute("UT", nil)
            styleItem(selected)
            refreshAll()
            saveLayout()
        end
    end)
    local delOne = btn(EditPage, "Delete this", 300, 70, 130, 28, Color3.fromRGB(170, 50, 50), 12, 100, 5)
    delOne.Activated:Connect(function()
        if selected then
            local s = selected
            selectItem(nil)
            s:Destroy()
            saveLayout()
        end
    end)
    local delAll = btn(EditPage, "Delete ALL", 300, 106, 130, 28, Color3.fromRGB(200, 40, 40), 12, 100, 5)
    local sureAll = false
    delAll.Activated:Connect(function()
        if not sureAll then
            sureAll = true
            delAll.Text = "Tap again to confirm"
            task.delay(2.5, function()
                sureAll = false
                if delAll.Parent then delAll.Text = "Delete ALL" end
            end)
            return
        end
        sureAll = false
        delAll.Text = "Delete ALL"
        selectItem(nil)
        for _, c in ipairs(Gui:GetChildren()) do
            if c.Name == "CustomSpawnedBtn" then c:Destroy() end
        end
        saveLayout()
    end)
    lbl(EditPage, "Select with one tap, then change it. You can drag it here too.", 10, 176, 560, 18, 12, GREY)
end

selectItem = function(c)
    if selected and selected.Parent then
        local sb = selected:FindFirstChild("SelBox")
        if sb then sb.Visible = false end
    end
    selected = c
    if c then
        local sb = c:FindFirstChild("SelBox")
        if sb then sb.Visible = true end
        local kind = c:GetAttribute("Kind")
        local nm
        if kind == "joy" then
            nm = (c:GetAttribute("Scheme") == "arrows") and "Joystick (Arrows)" or "Joystick (WASD)"
        else
            nm = (c.Text ~= "") and c.Text or "button"
        end
        SelLabel.Text = "Selected: " .. nm
        NameBox.Text = c.Text
        ShapeBtn.Text = "Shape: " .. SHAPE_NAMES[c:GetAttribute("Shape") or "round"]
    else
        SelLabel.Text = "Tap a generated button to select it"
        NameBox.Text = ""
        ShapeBtn.Text = "Shape: -"
    end
    refreshAll()
end

local AddB = btn(Panel, "+", 535, 8, 40, 24, Color3.fromRGB(150, 50, 200), 14, 100, 4)
AddB.Activated:Connect(function()
    isAdding = not isAdding
    AddB.BackgroundColor3 = isAdding and Color3.fromRGB(220, 180, 50) or Color3.fromRGB(150, 50, 200)
end)

local LockB = btn(Panel, "Unlocked", 580, 8, 90, 24, Color3.fromRGB(70, 110, 200), 12, 100, 4)

local tabs = {}
local pages = { KeysPage, OtherPage, StylePage, EditPage }
local tabNames = { "1 Keys", "2 Other", "3 Style", "4 Edit" }

local function showTab(n)
    curTab = n
    editMode = Panel.Visible and (n == 4)
    if n ~= 4 and selected then selectItem(nil) end
    for i = 1, 4 do
        pages[i].Visible = (i == n)
        tabs[i].BackgroundColor3 = (i == n) and ON or KEYCOL
    end
    applyKbStyle()
end
for i = 1, 4 do
    tabs[i] = btn(Panel, tabNames[i], 605, 38 + i * 26, 62, 22, (i == 1) and ON or KEYCOL, 11, 100, 4)
    tabs[i].Activated:Connect(function() showTab(i) end)
end

local isOpen = false
drag(Toggle, function()
    isOpen = not isOpen
    Panel.Visible = isOpen
    Toggle.BackgroundColor3 = isOpen and PRESS or Color3.fromRGB(80, 150, 255)
    editMode = isOpen and (curTab == 4)
    if not isOpen then
        if selected then selectItem(nil) end
        releaseAll()
    end
end)
drag(Panel)

local function setLocked(state, noSave)
    locked = state
    LockB.Text = locked and "Locked" or "Unlocked"
    LockB.BackgroundColor3 = locked and Color3.fromRGB(50, 160, 90) or Color3.fromRGB(70, 110, 200)
    for _, c in ipairs(Gui:GetChildren()) do
        if c.Name == "CustomSpawnedBtn" then
            local xb = c:FindFirstChild("DeleteBtn")
            if xb then xb.Visible = not locked end
        end
    end
    if not noSave then saveLayout() end
end
LockB.Activated:Connect(function() setLocked(not locked) end)

local ConfigWin = nil
local UnloadB = btn(Panel, "Unload UI", 605, 168, 62, 22, Color3.fromRGB(170, 50, 50), 10, 100, 4)
local sureUnload = false
UnloadB.Activated:Connect(function()
    if not sureUnload then
        sureUnload = true
        UnloadB.Text = "Sure?"
        task.delay(2, function()
            sureUnload = false
            if UnloadB.Parent then UnloadB.Text = "Unload UI" end
        end)
        return
    end
    task.defer(function()
        editMode = false
        if selected then selectItem(nil) end
        setLocked(true)
        if ConfigWin then pcall(function() ConfigWin:Destroy() end) end
        pcall(function() Panel:Destroy() end)
        pcall(function() Toggle:Destroy() end)
    end)
end)

local function decodeKey(name)
    if not name or name == "" then return nil end
    local ok2, v = pcall(function() return KC[name] end)
    if ok2 then return v end
    return nil
end

local function applyButtons(list, lockState)
    if selected then selectItem(nil) end
    for _, c in ipairs(Gui:GetChildren()) do
        if c.Name == "CustomSpawnedBtn" then c:Destroy() end
    end
    for _, b in ipairs(list or {}) do
        local pos = UDim2.new(math.clamp(b.sx or 0.5, 0, 0.95), 0, math.clamp(b.sy or 0.5, 0, 0.95), 0)
        local opts = { us = tonumber(b.us), ut = tonumber(b.ut), shape = b.shape, name = b.text, scheme = b.scheme }
        if b.kind == "joy" then
            spawnJoy(pos, true, opts)
        elseif b.kind == "mouse" then
            spawnMouse(tonumber(b.mouse) or 0, pos, true, opts)
        else
            spawnKey(b.text, decodeKey(b.key), b.w, b.h, pos, true, opts)
        end
    end
    setLocked(lockState and true or false, true)
end

local ok2, e2 = pcall(function()
    local cfg = {}
    if isfile and readfile then
        pcall(function()
            if isfile(CONFIG_FILE) then cfg = HTTP:JSONDecode(readfile(CONFIG_FILE)) end
        end)
    end
    if type(cfg) ~= "table" then cfg = {} end
    local function write()
        if not writefile then return false end
        return (pcall(function() writefile(CONFIG_FILE, HTTP:JSONEncode(cfg)) end))
    end

    local Win = Instance.new("Frame")
    Win.Size = UDim2.new(0, 320, 0, 276)
    Win.AnchorPoint = Vector2.new(0.5, 0.5)
    Win.Position = UDim2.new(0.5, 0, 0.5, 0)
    Win.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
    Win.BorderSizePixel = 0
    Win.Visible = false
    Win.ZIndex = 130
    Win.Active = true
    Instance.new("UICorner", Win).CornerRadius = UDim.new(0, 8)
    Win.Parent = Gui
    ConfigWin = Win
    drag(Win)

    lbl(Win, "Configs", 12, 8, 150, 26, 16)
    local CloseB = btn(Win, "X", 284, 8, 28, 24, Color3.fromRGB(200, 50, 50), 12, 131)
    CloseB.Activated:Connect(function() Win.Visible = false end)
    local Status = lbl(Win, "", 12, 244, 296, 24, 12, GREY)

    local labels = {}
    local function refresh()
        for i = 1, 5 do
            local s = cfg[tostring(i)]
            labels[i].Text = "Slot " .. i .. ": " .. ((s and s.buttons) and (#s.buttons .. " items") or "empty")
        end
    end

    for i = 1, 5 do
        local y = 40 + (i - 1) * 40
        local id = tostring(i)
        labels[i] = lbl(Win, "", 12, y, 115, 34, 13)
        local saveB = btn(Win, "Save", 130, y, 54, 34, Color3.fromRGB(70, 110, 200), 13, 131)
        local loadB = btn(Win, "Load", 190, y, 54, 34, Color3.fromRGB(50, 160, 90), 13, 131)
        local delB = btn(Win, "Del", 250, y, 54, 34, Color3.fromRGB(200, 60, 60), 13, 131)
        local sure = false

        saveB.Activated:Connect(function()
            local list = collect()
            if not list then Status.Text = "Screen not ready, try again" return end
            cfg[id] = { locked = locked, buttons = list }
            if write() then
                Status.Text = "Saved to Slot " .. i .. " (" .. #list .. " items)"
            else
                Status.Text = "Can't save file (no writefile)"
            end
            refresh()
        end)

        loadB.Activated:Connect(function()
            local s = cfg[id]
            if not s or not s.buttons then Status.Text = "Slot " .. i .. " is empty" return end
            applyButtons(s.buttons, s.locked)
            task.delay(0.3, saveLayout)
            Status.Text = "Loaded Slot " .. i
        end)

        delB.Activated:Connect(function()
            if not cfg[id] then Status.Text = "Slot " .. i .. " is already empty" return end
            if not sure then
                sure = true
                delB.Text = "Sure?"
                task.delay(2, function() sure = false delB.Text = "Del" end)
                return
            end
            sure = false
            delB.Text = "Del"
            cfg[id] = nil
            write()
            refresh()
            Status.Text = "Deleted Slot " .. i
        end)
    end
    refresh()

    local CfgB = btn(Panel, "Configs", 580, 36, 90, 26, Color3.fromRGB(210, 130, 40), 12, 100, 4)
    CfgB.Activated:Connect(function() Win.Visible = not Win.Visible end)
end)
if not ok2 then cfgErr = "Configs error (keyboard still works): " .. tostring(e2) end

applyKbStyle()
if isfile and readfile then
    pcall(function()
        if isfile(LAYOUT_FILE) then
            local data = HTTP:JSONDecode(readfile(LAYOUT_FILE))
            if type(data) == "table" then
                local st = data.style
                if type(st) == "table" then
                    if type(st.bs) == "number" then BS = math.clamp(st.bs, 0.5, 2) end
                    if type(st.bt) == "number" then BT = math.clamp(st.bt, 0, 0.9) end
                    if type(st.ks) == "number" then KS = math.clamp(st.ks, 0.5, 1.3) end
                    if type(st.kt) == "number" then KT = math.clamp(st.kt, 0, 0.8) end
                    applyKbStyle()
                    refreshAll()
                end
                applyButtons(data.buttons, data.locked)
            end
        end
    end)
end

end)

if not ok or cfgErr then
    local g = Instance.new("ScreenGui")
    g.Name = "MobileKeyboardError"
    g.IgnoreGuiInset = true
    g.DisplayOrder = 700
    g.Parent = Parent
    local m = Instance.new("TextButton")
    m.Size = UDim2.new(0, 420, 0, 130)
    m.Position = UDim2.new(0.5, -210, 0, 70)
    m.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
    m.TextColor3 = Color3.fromRGB(255, 130, 130)
    m.TextSize = 14
    m.TextWrapped = true
    m.Text = (ok and cfgErr or ("Keyboard error: " .. tostring(err))) .. " (tap to close)"
    m.Parent = g
    m.Activated:Connect(function() g:Destroy() end)
    warn(m.Text)
end
