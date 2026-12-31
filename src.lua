--[[
    deadlink.cc UI library (src.lua). Запуск и пример: loader.lua
    Одно окно на скрипт. Значения всех элементов с Flag лежат в Library.Flags и пишутся в конфиг.
]]
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local HttpService = game:GetService("HttpService")
local CONFIG_DIR = "Scripts"
local RADIUS = 10

local ICONS = {
    eye = 10723346959, sun = 10734974297, image = 10723415040, palette = 10734910430,
    toggle = 10734984834, sliders = 10734963191, settings = 10734950309, keyboard = 10723416765,
    minus = 10734896206, maximize = 10734886735, x = 10747384394, chevron = 10709790948,
    resize = 10734898934, bolt = 10723345749, configs = 10723385213, skull = 10734962068, chevronUp = 10709791523,
}
local LOGO_PATH = "deadlink/logo.png"
local SIDE, HEAD, FOOT, GAP, MIN_COL = 140, 38, 0, 12, 260
local MIN_W, MIN_H = 450, 380
local MAX_SUBTABS = 7

local env = (typeof(getgenv) == "function" and getgenv()) or shared
if env.DeadlinkCleanup then pcall(env.DeadlinkCleanup) end

local connections = {}
local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(connections, c)
    return c
end

---------------------------------------------------------------- helpers
local rgb = Color3.fromRGB
local C = {
    bg = rgb(20, 21, 25), bar = rgb(24, 25, 30), card = rgb(25, 26, 31), field = rgb(35, 36, 43),
    line = rgb(49, 51, 60), text = rgb(206, 208, 214), dim = rgb(132, 135, 146), dot = rgb(37, 39, 46),
    dark = rgb(20, 21, 25), white = rgb(255, 255, 255),
}
local FAMILY = "rbxasset://fonts/families/Ubuntu.json"
local REGULAR = Font.new(FAMILY, Enum.FontWeight.Medium)
local BOLD = Font.new(FAMILY, Enum.FontWeight.Bold)

local function new(class, props, parent)
    local o = Instance.new(class)
    if o:IsA("GuiObject") then o.BorderSizePixel = 0 end
    if o:IsA("GuiButton") then o.AutoButtonColor = false end
    for k, v in pairs(props or {}) do o[k] = v end
    o.Parent = parent
    return o
end
local animSpeed = 1
local instantPaint = false -- для RGB: без тысяч твинов в секунду
local function tween(o, t, props)
    if instantPaint then
        for k, v in pairs(props) do o[k] = v end
        return
    end
    local tw = TweenService:Create(o, TweenInfo.new(t / animSpeed, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), props)
    tw:Play()
    return tw
end
local function corner(o, r) new("UICorner", {CornerRadius = UDim.new(0, r or 4)}, o) return o end
local function stroke(o, color)
    return new("UIStroke", {Color = color or C.line, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, o)
end
local function frame(parent, pos, size, color, radius)
    local f = new("Frame", {Position = pos, Size = size, BackgroundColor3 = color or C.bg,
        BackgroundTransparency = color and 0 or 1}, parent)
    if radius then corner(f, radius) end
    return f
end
local px = UDim2.fromOffset
local function label(parent, text, pos, size, textSize, color, font, align)
    return new("TextLabel", {BackgroundTransparency = 1, Position = pos, Size = size, Text = text,
        TextSize = textSize or 14, TextColor3 = color or C.text, FontFace = font or REGULAR,
        TextXAlignment = align or Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd}, parent)
end
local function customAsset(path)
    local ok, id = pcall(function()
        if getcustomasset and isfile and isfile(path) then return getcustomasset(path) end
    end)
    return ok and id or nil
end

local REPO = "https://raw.githubusercontent.com/Botfatherxd/assets/main/"
local LOGO_FILE = "file_000000007304921089def4f3dbcab4c4.png"
local function remoteAsset(file)
    local ok, id = pcall(function()
        local path = "deadlink/assets/" .. file
        local signature = "\137PNG"
        if not (isfile(path) and readfile(path):sub(1, 4) == signature) then
            local data = game:HttpGet(REPO .. file)
            assert(data:sub(1, 4) == signature, "not a png")
            if not isfolder("deadlink") then makefolder("deadlink") end
            if not isfolder("deadlink/assets") then makefolder("deadlink/assets") end
            writefile(path, data)
        end
        return getcustomasset(path)
    end)
    if ok then return id end
    warn("[deadlink] asset " .. file .. ": " .. tostring(id))
    return nil
end

local function iconId(name)
    return "rbxassetid://" .. ICONS[name]
end
local function icon(parent, name, pos, size, color)
    return new("ImageLabel", {BackgroundTransparency = 1, Position = pos, Size = px(size, size),
        Image = iconId(name), ImageColor3 = color or C.dim, ScaleType = Enum.ScaleType.Fit}, parent)
end

local function value(initial)
    local o = {v = initial, subs = {}}
    function o:set(x)
        self.v = x
        for _, fn in pairs(self.subs) do fn(x) end
    end
    function o:bind(inst, fn)
        local key = {}
        self.subs[key] = fn
        inst.Destroying:Connect(function() self.subs[key] = nil end)
        fn(self.v)
    end
    return o
end
local function colorState(color, alpha)
    local h, s, v = color:ToHSV()
    return value({h = h, s = s, v = v, a = alpha or 1})
end
local function toColor(c) return Color3.fromHSV(c.h, c.s, c.v) end

local accent = colorState(C.white)
local function accented(inst, prop)
    accent:bind(inst, function(c) inst[prop] = toColor(c) end)
    return inst
end
local function onAccent(col) -- читаемый цвет поверх акцента
    return (col.R * .3 + col.G * .59 + col.B * .11) > .55 and C.dark or C.white
end

---------------------------------------------------------------- input
local activeDrag
local function isPress(i)
    return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
end
local function endDrag()
    if activeDrag and activeDrag.scroll then activeDrag.scroll.ScrollingEnabled = true end
    activeDrag = nil
end
local function draggable(obj, onMove, onBegin)
    obj.Active = true
    obj.InputBegan:Connect(function(i)
        if not isPress(i) then return end
        endDrag()
        if onBegin then onBegin(i) end
        local scroll = obj:FindFirstAncestorOfClass("ScrollingFrame")
        if scroll then scroll.ScrollingEnabled = false end
        activeDrag = {input = i, move = onMove, scroll = scroll}
        onMove(i)
    end)
end
connect(UIS.InputChanged, function(i)
    if not activeDrag then return end
    local mouse = activeDrag.input.UserInputType == Enum.UserInputType.MouseButton1
        and i.UserInputType == Enum.UserInputType.MouseMovement
    if mouse or i == activeDrag.input then activeDrag.move(i) end
end)
connect(UIS.InputEnded, function(i)
    if activeDrag and (i == activeDrag.input or i.UserInputType == Enum.UserInputType.MouseButton1) then endDrag() end
end)
local function ratio(obj, i)
    return math.clamp((i.Position.X - obj.AbsolutePosition.X) / math.max(obj.AbsoluteSize.X, 1), 0, 1),
        math.clamp((i.Position.Y - obj.AbsolutePosition.Y) / math.max(obj.AbsoluteSize.Y, 1), 0, 1)
end
local function movable(handle, target)
    local from, start
    draggable(handle, function(i)
        local d = i.Position - from
        target.Position = UDim2.new(start.X.Scale, start.X.Offset + d.X, start.Y.Scale, start.Y.Offset + d.Y)
    end, function(i) from, start = i.Position, target.Position end)
end

---------------------------------------------------------------- gui
local gui = new("ScreenGui", {Name = "DeadlinkDemoUI", ResetOnSpawn = false, IgnoreGuiInset = true,
    DisplayOrder = 999, ZIndexBehavior = Enum.ZIndexBehavior.Sibling})
do
    local targets = {}
    pcall(function() table.insert(targets, gethui()) end)
    pcall(function() table.insert(targets, game:GetService("CoreGui")) end)
    table.insert(targets, Players.LocalPlayer:WaitForChild("PlayerGui"))
    for _, t in ipairs(targets) do
        pcall(function()
            local old = t:FindFirstChild(gui.Name)
            if old then old:Destroy() end
        end)
    end
    for _, t in ipairs(targets) do
        if pcall(function() gui.Parent = t end) and gui.Parent == t then break end
    end
end
local Library = {Flags = {}}
local binds, unloadCallbacks = {}, {}
local function cleanup()
    for _, b in ipairs(binds) do
        if b.mode.v == "Hold" and b.state and b.state.v then b.state:set(false) end
    end
    for _, fn in ipairs(unloadCallbacks) do task.spawn(fn) end
    table.clear(unloadCallbacks)
    for _, c in ipairs(connections) do c:Disconnect() end
    table.clear(connections)
    endDrag()
    gui:Destroy()
    env.DeadlinkCleanup = nil
end
env.DeadlinkCleanup = cleanup

---------------------------------------------------------------- HUD state
local wm = {enabled = value(true), opacity = value(96), scale = value(100),
    position = value("Top-Right"), logo = value(customAsset(LOGO_PATH) or remoteAsset(LOGO_FILE))}
local showBinds, onlyActive = value(true), value(true)
local toggleMenu = function() end
local wmName
local wmParts = {logo = value(true), fps = value(true), ping = value(true), time = value(true)}

local camera = workspace.CurrentCamera
local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
local screen = value(viewport)
local function hudFactor() return math.clamp(math.min(viewport.X / 1280, viewport.Y / 720), .65, 1) end

---------------------------------------------------------------- watermark
do
    local bar = new("Frame", {BackgroundColor3 = C.bg, AutomaticSize = Enum.AutomaticSize.X, Size = px(0, 26)}, gui)
    corner(bar, 6)
    local border = stroke(bar)
    new("UIPadding", {PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 10)}, bar)
    new("UIListLayout", {FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8),
        VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder}, bar)
    local scale = new("UIScale", {}, bar)
    local texts, seps, order = {}, {}, 0
    local function nextOrder() order += 1 return order end

    local logo = new("ImageLabel", {BackgroundTransparency = 1, Size = px(14, 14), LayoutOrder = nextOrder()}, bar)
    local function item(text, font, color)
        local t = label(bar, text, px(0, 0), px(0, 26), 11, color, font)
        t.AutomaticSize, t.TextTruncate, t.LayoutOrder = Enum.AutomaticSize.X, Enum.TextTruncate.None, nextOrder()
        table.insert(texts, t)
        return t
    end
    local function sep()
        local f = frame(bar, px(0, 0), px(1, 12), C.line)
        f.LayoutOrder = nextOrder()
        table.insert(seps, f)
    end
    wmName = accented(item("deadlink.cc", BOLD), "TextColor3")
    bar.Active = true -- клик по ватермарке открывает меню
    bar.InputBegan:Connect(function(i)
        if isPress(i) then toggleMenu() end
    end)
    sep() local fps = item("-- fps")
    sep() local ping = item("-- ms")
    sep() local clock = item(os.date("%H:%M"))
    wmParts.logo:bind(logo, function(on) logo.Visible = on end)
    for i, pair in ipairs({{"fps", fps}, {"ping", ping}, {"time", clock}}) do
        wmParts[pair[1]]:bind(pair[2], function(on) pair[2].Visible, seps[i].Visible = on, on end)
    end

    local function fit() -- масштаб под экран, не шире экрана
        local natural = bar.AbsoluteSize.X / math.max(scale.Scale, .01)
        local k = hudFactor() * wm.scale.v / 100
        if natural > 0 then k = math.min(k, (viewport.X - 16) / natural) end
        scale.Scale = k
    end
    local frames, last = 0, os.clock()
    connect(RunService.RenderStepped, function()
        frames += 1
        local now = os.clock()
        if now - last < .5 then return end
        fps.Text = math.floor(frames / (now - last) + .5) .. " fps"
        frames, last = 0, now
        local ok, ms = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
        if not ok then ms = Players.LocalPlayer:GetNetworkPing() * 1000 end
        ping.Text = math.floor(ms + .5) .. " ms"
        clock.Text = os.date("%H:%M")
        fit()
    end)

    local function fade()
        local t = 1 - wm.opacity.v / 100
        tween(bar, .15, {BackgroundTransparency = t})
        border.Transparency, logo.ImageTransparency = t, t
        for _, x in ipairs(texts) do x.TextTransparency = t end
        for _, x in ipairs(seps) do x.BackgroundTransparency = t end
    end
    wm.opacity:bind(bar, fade)
    wm.logo:bind(bar, function(id) logo.Image = id or "" end)
    wm.enabled:bind(bar, function(on) bar.Visible = on end)
    wm.scale:bind(bar, fit)
    screen:bind(bar, fit)
    wm.position:bind(bar, function(name)
        local x, y = name:find("Right") and 1 or 0, name:find("Bottom") and 1 or 0
        bar.AnchorPoint = Vector2.new(x, y)
        tween(bar, .35, {Position = UDim2.new(x, x == 0 and 8 or -8, y, y == 0 and 8 or -8)})
    end)
end

---------------------------------------------------------------- keybinds
local listening, menuOpen = nil, false
local refreshBinds
do
    local panel = frame(gui, UDim2.new(0, 10, .5, -46), px(164, 28), C.bg, 6)
    panel.ClipsDescendants = true
    stroke(panel)
    movable(panel, panel)
    local scale = new("UIScale", {}, panel)
    screen:bind(panel, function()
        scale.Scale = hudFactor()
        panel.Position = UDim2.new(0, 10, .5, -46)
    end)
    label(panel, "Keybinds", px(10, 5), px(110, 18), 12, C.white, BOLD)
    icon(panel, "keyboard", UDim2.new(1, -23, 0, 7), 13)

    local function makeRow(b)
        local row = frame(panel, px(0, 26), px(164, 0))
        row.ClipsDescendants = true
        local name = label(row, b.name, px(-18, 0), px(90, 18), 11, C.dim)
        local key = label(row, "", px(104, 0), px(50, 18), 11, C.dim, REGULAR, Enum.TextXAlignment.Right)
        name.TextTransparency, key.TextTransparency = 1, 1
        accent:bind(row, function() if b.paint then b.paint() end end)
        b.row, b.nameLabel, b.keyLabel = row, name, key
        b.paint = function()
            local col = (b.state and b.state.v) and toColor(accent.v) or C.dim
            name.TextColor3, key.TextColor3 = col, col
        end
    end
    refreshBinds = function()
        local y = 26
        for _, b in ipairs(binds) do
            if not b.row then makeRow(b) end
            local show = b.key.v ~= "" and (not onlyActive.v or (b.state and b.state.v) or false)
            b.keyLabel.Text = (b.mode.v == "Hold" and "hold " or "") .. b.key.v
            b.paint()
            tween(b.row, .25, {Size = px(164, show and 19 or 0), Position = px(0, y)})
            tween(b.nameLabel, .35, {Position = px(show and 10 or -18, 0), TextTransparency = show and 0 or 1})
            tween(b.keyLabel, .35, {TextTransparency = show and 0 or 1})
            if show then y += 19 end
        end
        tween(panel, .25, {Size = px(164, y + 3)})
        panel.Visible = showBinds.v and (y > 26 or menuOpen)
    end
    showBinds:bind(panel, function() refreshBinds() end)
    onlyActive:bind(panel, function() refreshBinds() end)

    local function inputName(input)
        if input.KeyCode ~= Enum.KeyCode.Unknown then return input.KeyCode.Name end
        local kind = input.UserInputType.Name
        if kind == "MouseButton2" or kind == "MouseButton3" then return kind end
    end
    connect(UIS.InputBegan, function(input)
        local name = inputName(input)
        if not name or UIS:GetFocusedTextBox() then return end
        if listening then
            local b = listening
            listening = nil
            b.key:set((name == "Escape" or name == "Backspace") and "" or name)
            return
        end
        for _, b in ipairs(binds) do
            if b.key.v == name then
                if b.action then b.action()
                elseif b.mode.v == "Hold" then b.state:set(true)
                else b.state:set(not b.state.v) end
            end
        end
    end)
    connect(UIS.InputEnded, function(input)
        local name = inputName(input)
        for _, b in ipairs(binds) do
            if b.state and b.mode.v == "Hold" and b.key.v == name then b.state:set(false) end
        end
    end)
end

---------------------------------------------------------------- window
local function fitSize()
    return Vector2.new(math.clamp(viewport.X - 40, MIN_W, 760), math.clamp(viewport.Y - 40, MIN_H, 500))
end
local size = fitSize()
local userScale = 1
local function fitScale() return math.min(1, (viewport.X - 20) / size.X, (viewport.Y - 20) / size.Y) * userScale end

local root = frame(gui, px(0, 0), px(size.X, size.Y), C.bg, RADIUS)
root.ClipsDescendants, root.Active, root.ZIndex = true, true, 5
stroke(root)
local rootScale = new("UIScale", {Scale = fitScale()}, root)
local function centered()
    local s = fitScale()
    return px(math.floor((viewport.X - size.X * s) / 2), math.floor((viewport.Y - size.Y * s) / 2))
end
root.Position = centered()

---------------------------------------------------------------- controls
local function button(parent, text, pos, sz, onClick)
    local b = new("TextButton", {Position = pos, Size = sz, BackgroundColor3 = C.field, Text = text,
        TextColor3 = C.text, FontFace = REGULAR, TextSize = 14}, parent)
    corner(b)
    b.MouseEnter:Connect(function() tween(b, .15, {BackgroundColor3 = C.line}) end)
    b.MouseLeave:Connect(function() tween(b, .15, {BackgroundColor3 = C.field}) end)
    if onClick then b.Activated:Connect(function() onClick(b) end) end
    return b
end

local function toggle(parent, pos, state)
    local b = new("TextButton", {Position = pos, Size = px(28, 16), Text = ""}, parent)
    corner(b, 8)
    local knob = frame(b, px(2, 2), px(12, 12), C.dim, 6)
    local function paint()
        local on = state.v
        local col = toColor(accent.v)
        tween(b, .18, {BackgroundColor3 = on and col or C.line})
        tween(knob, .18, {Position = px(on and 14 or 2, 2), BackgroundColor3 = on and onAccent(col) or C.dim})
    end
    state:bind(b, paint)
    accent:bind(b, paint)
    b.Activated:Connect(function() state:set(not state.v) end)
    return b
end

local PRESETS = {C.white, rgb(59, 130, 246), rgb(39, 162, 97), rgb(224, 112, 27), rgb(140, 82, 208), rgb(235, 72, 100)}

local function picker(parent, state)
    local box = frame(parent, px(0, 0), UDim2.new(1, 0, 0, 154))
    local function patch(changes)
        local c = table.clone(state.v)
        for k, v in pairs(changes) do c[k] = v end
        state:set(c)
    end
    local function area(pos, sz, color)
        local b = new("TextButton", {Position = pos, Size = sz, BackgroundColor3 = color, Text = ""}, box)
        corner(b)
        return b
    end
    local function cursor(p)
        local f = frame(p, px(0, 0), px(12, 12), C.white, 6)
        f.AnchorPoint, f.ZIndex = Vector2.new(.5, .5), 5
        stroke(f, C.white).Thickness = 2
        return f
    end

    local sv = area(px(0, 0), px(84, 84), C.white)
    local white = frame(sv, px(0, 0), UDim2.fromScale(1, 1), C.white, 4)
    new("UIGradient", {Transparency = NumberSequence.new(0, 1)}, white)
    local black = frame(sv, px(0, 0), UDim2.fromScale(1, 1), Color3.new(), 4)
    new("UIGradient", {Rotation = 90, Transparency = NumberSequence.new(1, 0)}, black)
    local svCur = cursor(sv)
    draggable(sv, function(i) local x, y = ratio(sv, i) patch({s = x, v = 1 - y}) end)

    local hue = area(px(96, 8), UDim2.new(1, -102, 0, 10), C.white)
    local keys = {}
    for i = 0, 6 do keys[i + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6, .9, 1)) end
    new("UIGradient", {Color = ColorSequence.new(keys)}, hue)
    local hueCur = cursor(hue)
    draggable(hue, function(i) patch({h = math.min(ratio(hue, i), .999)}) end)

    local alpha = area(px(96, 34), UDim2.new(1, -102, 0, 10), rgb(215, 215, 218))
    local checks = frame(alpha, px(0, 0), UDim2.fromScale(1, 1))
    checks.ClipsDescendants = true
    for i = 0, 119 do frame(checks, px(i * 5, (i % 2) * 5), px(5, 5), rgb(150, 150, 156)) end
    local alphaFill = frame(alpha, px(0, 0), UDim2.fromScale(1, 1), C.white)
    new("UIGradient", {Transparency = NumberSequence.new(1, 0)}, alphaFill)
    local alphaCur = cursor(alpha)
    draggable(alpha, function(i) patch({a = ratio(alpha, i)}) end)
    local percent = label(box, "", px(96, 56), UDim2.new(1, -102, 0, 20), 13, C.dim, REGULAR, Enum.TextXAlignment.Right)

    local function input(pos, sz, prefix)
        local f = frame(box, pos, sz, C.field, 4)
        label(f, prefix, px(7, 0), px(28, 28), 12, C.dim)
        return new("TextBox", {Position = px(36, 0), Size = UDim2.new(1, -38, 1, 0), BackgroundTransparency = 1,
            TextColor3 = C.text, FontFace = REGULAR, TextSize = 13, Text = "", ClearTextOnFocus = false,
            TextXAlignment = Enum.TextXAlignment.Left, ClipsDescendants = true}, f)
    end
    local hex = input(px(0, 92), px(104, 28), "Hex")
    local rgbBox = input(px(110, 92), UDim2.new(1, -110, 0, 28), "RGB")
    hex.FocusLost:Connect(function()
        local s = hex.Text:gsub("[#%s]", "")
        if #s == 6 and not s:find("%X") then
            local h, sat, v = Color3.fromHex(s):ToHSV()
            patch({h = h, s = sat, v = v})
        else
            patch({})
        end
    end)
    rgbBox.FocusLost:Connect(function()
        local r, g, b = rgbBox.Text:match("(%d+)%D+(%d+)%D+(%d+)")
        if r then
            local h, s, v = rgb(math.min(tonumber(r), 255), math.min(tonumber(g), 255), math.min(tonumber(b), 255)):ToHSV()
            patch({h = h, s = s, v = v})
        else
            patch({})
        end
    end)

    for i, col in ipairs(PRESETS) do
        local b = area(px((i - 1) * 26, 132), px(18, 18), col)
        b.Activated:Connect(function()
            local h, s, v = col:ToHSV()
            patch({h = h, s = s, v = v})
        end)
    end

    state:bind(box, function(c)
        local col = toColor(c)
        sv.BackgroundColor3 = Color3.fromHSV(c.h, 1, 1)
        svCur.Position, svCur.BackgroundColor3 = UDim2.fromScale(c.s, 1 - c.v), col
        hueCur.Position, hueCur.BackgroundColor3 = UDim2.fromScale(c.h, .5), Color3.fromHSV(c.h, 1, 1)
        alphaCur.Position, alphaCur.BackgroundColor3 = UDim2.fromScale(c.a, .5), col
        alphaFill.BackgroundColor3 = col
        percent.Text = "alpha " .. math.floor(c.a * 100 + .5) .. "%"
        hex.Text = "#" .. col:ToHex():upper()
        rgbBox.Text = string.format("%d, %d, %d", math.floor(col.R * 255 + .5), math.floor(col.G * 255 + .5), math.floor(col.B * 255 + .5))
    end)
    return box
end

---------------------------------------------------------------- groups and rows
local function add(group, height)
    local f = frame(group, px(0, 0), UDim2.new(1, 0, 0, height))
    f.LayoutOrder = #group:GetChildren()
    return f
end

local function group(column, title)
    local g = new("Frame", {Size = UDim2.new(1, -2, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = C.card, LayoutOrder = #column:GetChildren()}, column)
    corner(g, 6)
    stroke(g)
    new("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, g)
    new("UIPadding", {PaddingLeft = UDim.new(0, 11), PaddingRight = UDim.new(0, 11),
        PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 10)}, g)
    label(add(g, 22), title, px(0, 0), UDim2.fromScale(1, 1), 15, C.white, BOLD)
    return g
end

-- секция выезжает из-под строки; высота следует за содержимым, плашка растёт вместе с ней
local function expander(g, build)
    local holder = add(g, 0)
    holder.ClipsDescendants, holder.Visible = true, false
    local inner = frame(holder, px(0, 0), UDim2.new(1, 0, 0, 0))
    inner.AutomaticSize = Enum.AutomaticSize.Y
    new("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, inner)
    build(inner)
    local open = false
    local function height() return inner.AbsoluteSize.Y / math.max(rootScale.Scale, .01) end
    inner:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        if open then tween(holder, .15, {Size = UDim2.new(1, 0, 0, height())}) end
    end)
    return function(force)
        if force == nil then open = not open else open = force end
        if open then
            holder.Visible = true
            inner.Position = px(0, -height())
        end
        tween(inner, .28, {Position = px(0, open and 0 or -height())})
        tween(holder, .28, {Size = UDim2.new(1, 0, 0, open and height() or 0)}).Completed:Connect(function(st)
            if st == Enum.PlaybackState.Completed and not open then holder.Visible = false end
        end)
        return open
    end
end

local function sliderRow(g, name, state, min, max, suffix)
    local row = add(g, 34)
    label(row, name, px(0, 0), UDim2.new(1, -50, 0, 18))
    local text = label(row, "", UDim2.new(1, -50, 0, 0), px(50, 18), 13, C.dim, REGULAR, Enum.TextXAlignment.Right)
    local hit = new("TextButton", {Position = px(0, 18), Size = UDim2.new(1, 0, 0, 16),
        BackgroundTransparency = 1, Text = ""}, row)
    local track = frame(hit, px(0, 6), UDim2.new(1, 0, 0, 4), C.field, 2)
    local fill = accented(frame(track, px(0, 0), px(0, 4), C.white, 2), "BackgroundColor3")
    local knob = accented(frame(hit, px(0, 8), px(10, 10), C.white, 5), "BackgroundColor3")
    knob.AnchorPoint = Vector2.new(.5, .5)
    state:bind(hit, function(v)
        local a = math.clamp((v - min) / (max - min), 0, 1)
        tween(fill, .1, {Size = UDim2.new(a, 0, 1, 0)})
        tween(knob, .1, {Position = UDim2.new(a, 0, 0, 8)})
        text.Text = math.floor(v + .5) .. (suffix or "%")
    end)
    hit.MouseEnter:Connect(function() tween(knob, .15, {Size = px(13, 13)}) end)
    hit.MouseLeave:Connect(function() tween(knob, .15, {Size = px(10, 10)}) end)
    draggable(hit, function(i) state:set(math.floor(min + (max - min) * ratio(track, i) + .5)) end)
end

local function dropdownRow(g, name, state, options)
    local row = add(g, 26)
    label(row, name, px(0, 0), UDim2.new(1, -136, 1, 0))
    local field = button(row, "", UDim2.new(1, -128, 0, 0), px(128, 26))
    local text = label(field, "", px(9, 0), UDim2.new(1, -30, 1, 0), 13)
    local arrow = icon(field, "chevron", UDim2.new(1, -21, 0, 6), 14)
    local open
    local function set(force) arrow.Image = "rbxassetid://" .. ICONS[open(force) and "chevronUp" or "chevron"] end
    open = expander(g, function(p)
        for i, opt in ipairs(options) do
            local b = button(p, opt, px(0, 0), UDim2.new(1, 0, 0, 24), function()
                state:set(opt)
                set(false)
            end)
            b.LayoutOrder = i
            local function paint() b.TextColor3 = state.v == opt and toColor(accent.v) or C.dim end
            state:bind(b, paint)
            accent:bind(b, paint)
        end
    end)
    field.Activated:Connect(function() set() end)
    state:bind(field, function(v) text.Text = v end)
end

local function buttonRow(g, list)
    local row = add(g, 26)
    for i, item in ipairs(list) do
        button(row, item[1], UDim2.new((i - 1) / #list, i == 1 and 0 or 3, 0, 0),
            UDim2.new(1 / #list, #list > 1 and -3 or 0, 1, 0), item[2])
    end
end

---------------------------------------------------------------- elements
local Section = {}
Section.__index = Section
local function section(container) return setmetatable({g = container}, Section) end

local function state(flag, default, callback)
    local v = flag and Library.Flags[flag]
    if not v then
        v = value(default)
        if flag then Library.Flags[flag] = v end
    end
    if callback then v.subs[{}] = function(x) task.spawn(callback, x) end end
    return v
end
local function colorFlag(o)
    local st = state(o.Flag, colorState(o.Default or C.white, o.Alpha).v)
    if o.Callback then st.subs[{}] = function(c) task.spawn(o.Callback, toColor(c), c.a) end end
    return st
end

local function bindButton(row, b, right)
    local btn = button(row, "", UDim2.new(1, -right - 62, 0, 2), px(62, 18))
    btn.TextSize = 11
    local function paint()
        btn.Text = listening == b and "..." or b.key.v == "" and "none"
            or (b.mode.v == "Hold" and "hold " or "") .. b.key.v
    end
    b.key:bind(btn, paint)
    b.mode:bind(btn, paint)
    b.key.subs[btn] = function() paint() refreshBinds() end
    b.mode.subs[btn] = function() paint() refreshBinds() end
    btn.Activated:Connect(function()
        listening = b
        btn.Text = "..."
    end)
    btn.MouseButton2Click:Connect(function()
        if not b.action then b.mode:set(b.mode.v == "Hold" and "Toggle" or "Hold") end
    end)
end

local function makeBind(name, flag, default, boolState, action)
    local b = {name = name, state = boolState, action = action,
        key = state(flag .. "_key", default and default.Name or ""), mode = state(flag .. "_mode", "Toggle")}
    table.insert(binds, b)
    if boolState then boolState.subs[{}] = function() refreshBinds() end end
    refreshBinds()
    return b
end

local function colorButton(g, row, st, right)
    local sw = new("TextButton", {Position = UDim2.new(1, -right - 24, 0, 4), Size = px(24, 14), Text = ""}, row)
    corner(sw)
    stroke(sw)
    st:bind(sw, function(c) sw.BackgroundColor3, sw.BackgroundTransparency = toColor(c), 1 - c.a end)
    local open = expander(g, function(p) picker(p, st) end)
    sw.Activated:Connect(function() open() end)
end

-- {Name, Flag, Default, Callback, Keybind = true | Enum.KeyCode, Color = {Flag, Default, Callback}, Settings = fn(section)}
function Section:Toggle(o)
    local g, row = self.g, add(self.g, 22)
    local st = state(o.Flag or o.Name, o.Default == true, o.Callback)
    toggle(row, UDim2.new(1, -28, 0, 3), st)
    local right = 36
    local nameLabel = label(row, o.Name, px(0, 0), UDim2.new(1, -36, 1, 0))
    if o.Settings then
        local gear = new("ImageButton", {Position = UDim2.new(1, -right - 16, 0, 3), Size = px(16, 16),
            BackgroundTransparency = 1, Image = iconId("settings"), ImageColor3 = C.dim}, row)
        right += 24
        local open = expander(g, function(p) o.Settings(section(p)) end)
        gear.Activated:Connect(function()
            tween(gear, .2, {ImageColor3 = open() and toColor(accent.v) or C.dim})
        end)
    end
    if o.Color then
        colorButton(g, row, colorFlag(o.Color), right)
        right += 32
    end
    if o.Keybind then
        local default = typeof(o.Keybind) == "EnumItem" and o.Keybind or nil
        bindButton(row, makeBind(o.Name, o.Flag or o.Name, default, st), right)
        right += 68
    end
    nameLabel.Size = UDim2.new(1, -right, 1, 0)
    return st
end

-- {Name, Default = Enum.KeyCode, Flag, Callback} : вызывает Callback при нажатии
function Section:Keybind(o)
    local row = add(self.g, 22)
    label(row, o.Name, px(0, 0), UDim2.new(1, -70, 1, 0))
    bindButton(row, makeBind(o.Name, o.Flag or o.Name, o.Default, nil, o.Callback or function() end), 0)
end

-- {Name, Flag, Min, Max, Default, Suffix, Callback}
function Section:Slider(o)
    local min, max = o.Min or 0, o.Max or 100
    local st = state(o.Flag or o.Name, o.Default or min, o.Callback)
    sliderRow(self.g, o.Name, st, min, max, o.Suffix or "")
    return st
end

-- {Name, Flag, Default = Color3, Alpha, Callback(color, alpha)}
function Section:Colorpicker(o)
    local row = add(self.g, 22)
    label(row, o.Name, px(0, 0), UDim2.new(1, -34, 1, 0))
    local st = colorFlag(o)
    colorButton(self.g, row, st, 0)
    return st
end

-- {Name, Flag, Options, Default, Callback}
function Section:Dropdown(o)
    local st = state(o.Flag or o.Name, o.Default or o.Options[1], o.Callback)
    dropdownRow(self.g, o.Name, st, o.Options)
    return st
end

function Section:Button(o) buttonRow(self.g, {{o.Name, o.Callback}}) end

function Section:Label(text)
    return label(add(self.g, 18), text, px(0, 0), UDim2.fromScale(1, 1), 12, C.dim)
end

-- {Placeholder, Flag, Default, Callback} : срабатывает при потере фокуса
function Section:Textbox(o)
    local box = new("TextBox", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.field,
        PlaceholderText = o.Placeholder or "", TextColor3 = C.text, FontFace = REGULAR, TextSize = 13,
        ClearTextOnFocus = false, ClipsDescendants = true, Text = ""}, add(self.g, 28))
    corner(box, 6)
    local st = state(o.Flag, o.Default or "", o.Callback)
    st:bind(box, function(t) box.Text = t end)
    box.FocusLost:Connect(function() st:set(box.Text) end)
    return st
end

---------------------------------------------------------------- configs
local rgbOn, rgbSpeed = state("rgb", false), state("rgb_speed", 25)
local savedAccent = accent.v
rgbOn.subs[{}] = function(on)
    if on then savedAccent = accent.v else accent:set(savedAccent) end
end
local elapsed = 0
connect(RunService.Heartbeat, function(dt)
    elapsed += dt
    if not rgbOn.v or elapsed < 1 / 30 then return end
    elapsed = 0
    instantPaint = true
    pcall(accent.set, accent, {h = (os.clock() * rgbSpeed.v / 100) % 1, s = .65, v = 1, a = 1})
    instantPaint = false
end)

Library.Flags.accent = accent
Library.Flags.keybinds_show, Library.Flags.keybinds_active = showBinds, onlyActive
for _, key in ipairs({"enabled", "opacity", "scale", "position"}) do Library.Flags["wm_" .. key] = wm[key] end

local function snapshot()
    local data = {}
    for flag, st in pairs(Library.Flags) do data[flag] = st.v end
    if rgbOn.v then data.accent = savedAccent end
    return data
end
local function load1(flag, v)
    local st = Library.Flags[flag]
    if not st or type(v) ~= type(st.v) then return end
    if type(v) == "table" then
        for _, k in ipairs({"h", "s", "v", "a"}) do
            if type(v[k]) ~= "number" then return end
        end
    end
    st:set(v)
end
local function applyConfig(data)
    rgbOn:set(false)
    for flag, v in pairs(data) do
        if flag ~= "rgb" then load1(flag, v) end
    end
    load1("rgb", data.rgb)
end

local function cleanName(text)
    local name = text:gsub('[<>:"/\\|%?%*%c]', "")
    name = name:match("^[%s%.]*(.-)[%s%.]*$")
    if name ~= "" and #name <= 60 then return name end
end
local function configPath(name) return CONFIG_DIR .. "/" .. name .. ".json" end

local function configGroup(column)
    local g = group(column, "Configs")
    local box = new("TextBox", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.field, Text = "",
        PlaceholderText = "название конфига", TextColor3 = C.text, FontFace = REGULAR, TextSize = 13,
        ClearTextOnFocus = false, ClipsDescendants = true}, add(g, 28))
    corner(box, 6)
    local list, status, refresh

    local function say(text) status.Text = text end
    local function save()
        local name = cleanName(box.Text)
        if not name then say("Введите название") return end
        local ok, err = pcall(function()
            if not isfolder(CONFIG_DIR) then makefolder(CONFIG_DIR) end
            writefile(configPath(name), HttpService:JSONEncode(snapshot()))
        end)
        box.Text = name
        say(ok and "Сохранено: " .. configPath(name) or "Не удалось сохранить")
        if not ok then warn("[deadlink] save: " .. tostring(err)) end
        refresh()
    end
    local function load()
        local name = cleanName(box.Text)
        if not name then say("Введите название") return end
        local ok, err = pcall(function()
            local data = HttpService:JSONDecode(readfile(configPath(name)))
            assert(type(data) == "table", "bad config")
            applyConfig(data)
        end)
        say(ok and "Загружено: " .. name or "Нет такого конфига или файл повреждён")
        if not ok then warn("[deadlink] load: " .. tostring(err)) end
    end

    buttonRow(g, {{"Save", save}, {"Load", load}, {"Refresh", function() refresh() end}})
    status = label(add(g, 18), "Папка: " .. CONFIG_DIR, px(0, 0), UDim2.fromScale(1, 1), 12, C.dim)
    list = add(g, 0)
    list.AutomaticSize = Enum.AutomaticSize.Y
    new("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.Name}, list)

    refresh = function()
        for _, child in ipairs(list:GetChildren()) do
            if child:IsA("GuiButton") then child:Destroy() end
        end
        pcall(function()
            for _, path in ipairs(listfiles(CONFIG_DIR)) do
                local name = path:match("([^/\\]+)%.json$")
                if name then
                    button(list, name, px(0, 0), UDim2.new(1, 0, 0, 24), function() box.Text = name end).Name = name
                end
            end
        end)
    end
    refresh()
end

---------------------------------------------------------------- chrome
local header = frame(root, px(0, 0), UDim2.new(1, 0, 0, HEAD), C.bar, RADIUS)
frame(header, UDim2.new(0, 0, 1, -RADIUS), UDim2.new(1, 0, 0, RADIUS), C.bar) -- прямой низ шапки
frame(header, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), C.line)
movable(header, root)
local titleLabel = accented(label(header, "deadlink.cc", UDim2.new(.5, -100, 0, 0), px(200, HEAD), 16, C.white, BOLD,
    Enum.TextXAlignment.Center), "TextColor3")

local sideBg = frame(root, px(0, HEAD), UDim2.new(0, SIDE, 1, -HEAD), C.bar, RADIUS)
frame(sideBg, px(0, 0), UDim2.new(1, 0, 0, RADIUS), C.bar) -- скруглён только нижний левый угол
frame(sideBg, UDim2.new(1, -RADIUS, 0, 0), UDim2.new(0, RADIUS, 1, 0), C.bar)
frame(sideBg, UDim2.new(1, -1, 0, 0), UDim2.new(0, 1, 1, 0), C.line)
local side = new("ScrollingFrame", {Size = UDim2.new(1, -1, 1, -6), BackgroundTransparency = 1, CanvasSize = px(0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 0}, sideBg)

local content = frame(root, px(SIDE, HEAD), UDim2.new(1, -SIDE, 1, -HEAD - FOOT))
content.ClipsDescendants = true
local dots = frame(content, px(0, 0), UDim2.fromScale(1, 1))
local dotsX, dotsY = 0, 0
local function fillDots(w, h) -- добавляет только недостающие точки
    local nx, ny = math.ceil(w / 16), math.ceil(h / 16)
    local mx, my = math.max(nx, dotsX), math.max(ny, dotsY)
    for x = 0, mx - 1 do
        for y = 0, my - 1 do
            if x >= dotsX or y >= dotsY then frame(dots, px(8 + x * 16, 8 + y * 16), px(2, 2), C.dot, 1) end
        end
    end
    dotsX, dotsY = mx, my
end

---------------------------------------------------------------- pages
local pages, navs, current = {}, {}, nil

local function column(parent)
    local s = new("ScrollingFrame", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
        CanvasSize = px(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 2,
        ScrollingDirection = Enum.ScrollingDirection.Y}, parent)
    accented(s, "ScrollBarImageColor3")
    new("UIListLayout", {Padding = UDim.new(0, GAP), SortOrder = Enum.SortOrder.LayoutOrder}, s)
    new("UIPadding", {PaddingTop = UDim.new(0, GAP), PaddingBottom = UDim.new(0, GAP),
        PaddingLeft = UDim.new(0, 1), PaddingRight = UDim.new(0, 3)}, s)
    return s
end

local panes = {}
local twoColumns = nil
local function layoutPane(pane, t, changed)
    local cw = size.X - SIDE
    local lw = twoColumns and math.floor((cw - GAP * 3) / 2) or cw - GAP * 2
    tween(pane.left, t, {Size = UDim2.new(0, lw, 1, 0)})
    local right = pane.right
    if twoColumns then
        right.Visible = true
        tween(right, t, {Position = px(lw + GAP * 2, 0), Size = UDim2.new(0, lw, 1, 0)})
    end
    if t == 0 and not twoColumns then -- скрытая колонка не должна перехватывать клики
        right.GroupTransparency, right.Visible = 1, false
    elseif changed then
        local fade = tween(right, t, {GroupTransparency = twoColumns and 0 or 1})
        if not twoColumns then
            fade.Completed:Connect(function()
                if not twoColumns then right.Visible = false end
            end)
        end
    end
end
local function relayout(instant)
    local cw = size.X - SIDE
    local two = cw >= MIN_COL * 2 + GAP * 3
    local changed = two ~= twoColumns
    twoColumns = two
    for _, pane in ipairs(panes) do layoutPane(pane, instant and 0 or .25, changed) end
    fillDots(cw, size.Y - HEAD - FOOT)
end

local function selectTab(index)
    if current == index then return end
    current = index
    for i, page in ipairs(pages) do
        page.frame.Visible = i == index
        navs[i](i == index)
    end
    pages[index].frame.Position = px(0, 8)
    tween(pages[index].frame, .25, {Position = px(0, 0)})
end

---------------------------------------------------------------- window api
local Tab = {}
Tab.__index = Tab

function Tab:SubTab(name)
    local n = #self.subs + 1
    assert(n <= MAX_SUBTABS, "максимум " .. MAX_SUBTABS .. " подвкладок")
    local f = frame(self.holder, px(0, 0), UDim2.fromScale(1, 1))
    f.Visible = false
    local left = frame(f, px(GAP, 0), UDim2.new(0, MIN_COL, 1, 0))
    local right = new("CanvasGroup", {Size = UDim2.new(0, MIN_COL, 1, 0), BackgroundTransparency = 1}, f)
    local pane = {frame = f, left = left, right = right}
    local columns = {left = column(left), right = column(right)}
    table.insert(panes, pane)
    layoutPane(pane, 0, true)

    local b = new("TextButton", {BackgroundTransparency = 1, Text = name, TextSize = 11, FontFace = BOLD,
        TextColor3 = C.dim, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 2}, self.strip)
    self.subs[n] = {pane = pane, button = b}
    for i, sub in ipairs(self.subs) do
        sub.button.Position, sub.button.Size = UDim2.fromScale((i - 1) / n, 0), UDim2.new(1 / n, -2, 1, 0)
    end
    self.limit.MaxSize = Vector2.new(n * 74 + 6, 28)
    b.Activated:Connect(function() self:open(n) end)
    self:open(self.current or 1)

    local sub = {}
    function sub:Section(title, sideName) return section(group(columns[sideName or "left"], title)) end
    sub.columns = columns
    return sub
end

function Tab:open(index)
    local n = #self.subs
    local previous = self.current
    for i, sub in ipairs(self.subs) do
        sub.pane.frame.Visible = i == index
        tween(sub.button, .2, {TextColor3 = i == index and onAccent(toColor(accent.v)) or C.dim})
    end
    if previous and previous ~= index then
        local f = self.subs[index].pane.frame
        f.Position = px(index > previous and 40 or -40, 0)
        tween(f, .3, {Position = px(0, 0)})
    end
    self.current = index
    self.marker.Size = UDim2.new(1 / n, -2, 1, 0)
    tween(self.marker, .3, {Position = UDim2.fromScale((index - 1) / n, 0)})
end

local Window = {}
Window.__index = Window

function Window:Tab(name, iconName)
    local i = #pages + 1
    local b = new("TextButton", {Position = px(8, 10 + (i - 1) * 34), Size = px(124, 30),
        BackgroundColor3 = C.field, Text = ""}, side)
    corner(b, 5)
    local shine = frame(b, px(0, 0), UDim2.fromScale(1, 1), C.white, 5)
    shine.BackgroundTransparency = 1
    local grad = new("UIGradient", {Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, rgb(165, 167, 174)), ColorSequenceKeypoint.new(.5, rgb(240, 240, 242)),
        ColorSequenceKeypoint.new(1, rgb(170, 172, 180))})}, shine)
    local img = icon(b, ICONS[iconName] and iconName or "toggle", px(9, 7), 16)
    local text = label(b, name, px(32, 0), px(90, 30), 13)
    local selected, hovered = false, false
    local function paint()
        local col = toColor(accent.v)
        tween(b, .18, {BackgroundColor3 = selected and col or C.field})
        tween(shine, .18, {BackgroundTransparency = (hovered and not selected) and .82 or 1})
        tween(text, .18, {TextColor3 = selected and onAccent(col) or C.text})
        tween(img, .18, {ImageColor3 = selected and onAccent(col) or C.dim})
    end
    b.MouseEnter:Connect(function()
        hovered = true
        grad.Offset = Vector2.new(-.6, 0)
        tween(grad, .5, {Offset = Vector2.new(0, 0)})
        paint()
    end)
    b.MouseLeave:Connect(function() hovered = false paint() end)
    b.Activated:Connect(function() selectTab(i) end)
    accent:bind(b, paint)
    navs[i] = function(on) selected = on paint() end

    local page = frame(content, px(0, 0), UDim2.fromScale(1, 1))
    page.Visible = false
    pages[i] = {frame = page}

    local bar = frame(page, px(GAP, 8), UDim2.new(1, -GAP * 2, 0, 28), C.bar, 8)
    stroke(bar)
    local limit = new("UISizeConstraint", {MaxSize = Vector2.new(80, 28)}, bar)
    local strip = frame(bar, px(3, 3), UDim2.new(1, -6, 1, -6))
    local marker = accented(frame(strip, px(0, 0), UDim2.fromScale(1, 1), C.white, 6), "BackgroundColor3")
    local holder = frame(page, px(0, 36), UDim2.new(1, 0, 1, -36))
    holder.ClipsDescendants = true

    local tab = setmetatable({subs = {}, holder = holder, strip = strip, marker = marker, limit = limit}, Tab)
    accent:bind(bar, function(c)
        if tab.current then tab.subs[tab.current].button.TextColor3 = onAccent(toColor(c)) end
    end)
    if not current then selectTab(i) end
    return tab
end

---------------------------------------------------------------- theme
local function setTheme(key, color)
    for other, c in pairs(C) do -- два ключа с одним цветом потом не разделить
        if other ~= key and c == color then
            color = Color3.new(color.R, color.G, color.B > .5 and color.B - 1 / 255 or color.B + 1 / 255)
        end
    end
    local old = C[key]
    if old == color then return end
    C[key] = color
    for _, o in ipairs(gui:GetDescendants()) do
        if o:IsA("UIStroke") then
            if o.Color == old then o.Color = color end
        elseif o:IsA("GuiObject") then
            if o.BackgroundColor3 == old then o.BackgroundColor3 = color end
            if (o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox")) and o.TextColor3 == old then
                o.TextColor3 = color
            end
            if (o:IsA("ImageLabel") or o:IsA("ImageButton")) and o.ImageColor3 == old then o.ImageColor3 = color end
        end
    end
    accent:set(accent.v) -- перерисовать тогглы, вкладки и списки
end

local THEME_KEYS = {"bg", "bar", "card", "field", "line", "text", "dim", "dot"}
local THEMES = {
    Default = {accent = C.white},
    Midnight = {bg = rgb(13, 17, 30), bar = rgb(17, 22, 38), card = rgb(19, 25, 43), field = rgb(29, 37, 60),
        line = rgb(46, 57, 88), dot = rgb(34, 43, 70), accent = rgb(110, 160, 255)},
    ["New Year"] = {bg = rgb(12, 22, 26), bar = rgb(17, 31, 34), card = rgb(20, 36, 39), field = rgb(31, 52, 54),
        line = rgb(55, 84, 82), dot = rgb(45, 72, 76), accent = rgb(232, 68, 82)},
}
for _, key in ipairs(THEME_KEYS) do THEMES.Default[key] = C[key] end

local function applyPreset(name)
    local theme = THEMES[name]
    Library.Flags.rgb:set(false)
    for _, key in ipairs(THEME_KEYS) do
        local st = Library.Flags["theme_" .. key]
        if st then st:set(colorState(theme[key] or THEMES.Default[key]).v) end
    end
    accent:set(colorState(theme.accent).v)
end

---------------------------------------------------------------- new year
local function snowLayer(parent, z)
    local layer = frame(parent, px(0, 0), UDim2.fromScale(1, 1))
    layer.ZIndex, layer.Visible, layer.ClipsDescendants = z, false, true
    return {layer = layer, flakes = {}}
end
local function setFlakes(snow, count)
    while #snow.flakes < count do
        local d = math.random(2, 4)
        local f = frame(snow.layer, px(0, 0), px(d, d), C.white, d)
        f.BackgroundTransparency = math.random(15, 55) / 100
        table.insert(snow.flakes, {o = f, x = math.random(), y = math.random(), v = d / 40, phase = math.random() * 6})
    end
    while #snow.flakes > count do table.remove(snow.flakes).o:Destroy() end
end

local function salute()
    local center = UDim2.fromScale(math.random(20, 80) / 100, math.random(15, 50) / 100)
    local color = Color3.fromHSV(math.random(), .7, 1)
    for i = 1, 36 do
        local f = frame(gui, center, px(5, 5), color, 3)
        f.ZIndex = 20
        local angle, dist = i / 36 * math.pi * 2, math.random(60, 150)
        tween(f, 1.1, {Position = center + px(math.cos(angle) * dist, math.sin(angle) * dist + 30),
            BackgroundTransparency = 1})
        task.delay(1.3 / animSpeed, function() f:Destroy() end)
    end
end

local function countdownText()
    local now = os.date("*t")
    if now.month == 1 and now.day <= 14 then return "С Новым " .. now.year .. " годом!" end
    local left = math.max(0, os.time({year = now.year + 1, month = 1, day = 1, hour = 0}) - os.time())
    local days = math.floor(left / 86400)
    return string.format("До %d года\n%s%02d:%02d:%02d", now.year + 1, days > 0 and days .. " д " or "",
        math.floor(left / 3600) % 24, math.floor(left / 60) % 60, left % 60)
end

local function newYear(sub, o)
    local menuSnow, screenSnow = snowLayer(root, 8), snowLayer(gui, 1)

    local garland = frame(header, px(0, 0), UDim2.new(1, 0, 0, 10))
    frame(garland, px(10, 2), UDim2.new(1, -20, 0, 1), rgb(70, 110, 80))
    local bulbs = {}
    local palette = {rgb(255, 72, 72), rgb(255, 205, 70), rgb(80, 220, 120), rgb(80, 160, 255)}
    for i = 1, 26 do
        bulbs[i] = frame(garland, UDim2.new((i - .5) / 26, -2, 0, i % 2 == 0 and 3 or 2), px(5, 6), palette[(i - 1) % 4 + 1], 3)
    end

    local greeting = label(sideBg, "", UDim2.new(0, 10, 1, -40), px(122, 32), 11, C.dim)
    greeting.TextWrapped = true

    local fx = sub:Section("Snow", "left")
    local inMenu = fx:Toggle({Name = "Snow in menu", Flag = "ny_snow_menu", Default = o.Snow == true})
    local onScreen = fx:Toggle({Name = "Snow on screen", Flag = "ny_snow_screen", Default = o.ScreenSnow == true})
    local amount = fx:Slider({Name = "Snowflakes", Flag = "ny_amount", Min = 10, Max = 120, Default = 45})
    local speed = fx:Slider({Name = "Fall speed", Flag = "ny_speed", Min = 20, Max = 250, Default = 100, Suffix = "%"})

    local mood = sub:Section("Mood", "right")
    local lights = mood:Toggle({Name = "Garland", Flag = "ny_garland", Default = o.Garland == true})
    local count = mood:Toggle({Name = "Countdown", Flag = "ny_countdown", Default = o.Countdown == true})
    mood:Button({Name = "Салют", Callback = salute})
    mood:Button({Name = "New Year theme", Callback = function()
        applyPreset("New Year")
        inMenu:set(true)
        lights:set(true)
    end})

    inMenu:bind(gui, function(on) menuSnow.layer.Visible = on end)
    onScreen:bind(gui, function(on) screenSnow.layer.Visible = on end)
    amount:bind(gui, function(n)
        setFlakes(menuSnow, n)
        setFlakes(screenSnow, n)
    end)
    lights:bind(gui, function(on) garland.Visible = on end)
    count:bind(gui, function(on)
        greeting.Visible = on
        side.Size = UDim2.new(1, -1, 1, on and -46 or -6)
    end)

    connect(RunService.RenderStepped, function(dt)
        for _, snow in ipairs({menuSnow, screenSnow}) do
            if snow.layer.Visible then
                for _, f in ipairs(snow.flakes) do
                    f.y += f.v * dt * speed.v / 100 * 3
                    if f.y > 1.02 then f.y, f.x = -.02, math.random() end
                    f.o.Position = UDim2.fromScale(f.x + math.sin(os.clock() + f.phase) * .012, f.y)
                end
            end
        end
    end)
    task.spawn(function()
        local step = 0
        while gui.Parent do
            step += 1
            for i, b in ipairs(bulbs) do b.BackgroundTransparency = (i + step) % 3 == 0 and .7 or 0 end
            greeting.Text = countdownText()
            task.wait(.45)
        end
    end)
end

-- готовая вкладка настроек: {Snow, ScreenSnow, Garland, Countdown} задают новогодние значения по умолчанию
function Window:SettingsTab(o)
    o = o or {}
    local tab = self:Tab("Settings", "settings")

    local ui = tab:SubTab("UI")
    local menu = ui:Section("Menu", "left")
    menu:Keybind({Name = "Open / close", Flag = "menu", Default = Enum.KeyCode.RightShift,
        Callback = function() toggleMenu() end})
    local scale = menu:Slider({Name = "UI scale", Flag = "ui_scale", Min = 70, Max = 120, Default = 100, Suffix = "%"})
    menu:Button({Name = "Apply scale", Callback = function()
        userScale = scale.v / 100
        tween(rootScale, .25, {Scale = fitScale()})
    end})
    local rounding = menu:Slider({Name = "Rounding", Flag = "ui_rounding", Max = RADIUS, Default = RADIUS})
    local speed = menu:Slider({Name = "Animation speed", Flag = "ui_anim", Min = 50, Max = 250, Default = 100, Suffix = "%"})
    local grid = menu:Toggle({Name = "Dot grid", Flag = "ui_dots", Default = true})
    menu:Button({Name = "Unload", Callback = cleanup})

    local keys = ui:Section("Keybinds", "right")
    keys:Toggle({Name = "Keybinds list", Flag = "keybinds_show"})
    keys:Toggle({Name = "Only active binds", Flag = "keybinds_active"})

    local corners = {}
    for _, c in ipairs(root:GetDescendants()) do
        if c:IsA("UICorner") and c.CornerRadius.Offset == RADIUS then table.insert(corners, c) end
    end
    table.insert(corners, root:FindFirstChildOfClass("UICorner"))
    rounding:bind(gui, function(r)
        for _, c in ipairs(corners) do c.CornerRadius = UDim.new(0, r) end
    end)
    speed:bind(gui, function(v) animSpeed = v / 100 end)
    grid:bind(gui, function(on) dots.Visible = on end)

    local looks = tab:SubTab("Accents")
    local theme = looks:Section("Accent", "left")
    theme:Colorpicker({Name = "Accent color", Flag = "accent"})
    theme:Toggle({Name = "RGB accent", Flag = "rgb"})
    theme:Slider({Name = "RGB speed", Flag = "rgb_speed", Min = 5, Max = 100, Suffix = "%"})
    local presets = looks:Section("Themes", "left")
    for _, name in ipairs({"Default", "Midnight", "New Year"}) do
        presets:Button({Name = name, Callback = function() applyPreset(name) end})
    end
    local custom = looks:Section("Colors", "right")
    local names = {bg = "Background", bar = "Header / sidebar", card = "Sections", field = "Fields",
        line = "Borders", text = "Text", dim = "Muted text", dot = "Dots"}
    for _, key in ipairs(THEME_KEYS) do
        custom:Colorpicker({Name = names[key], Flag = "theme_" .. key, Default = C[key],
            Callback = function(color) setTheme(key, color) end})
    end

    local marks = tab:SubTab("Watermark")
    local mark = marks:Section("Watermark", "left")
    mark:Toggle({Name = "Enabled", Flag = "wm_enabled"})
    mark:Slider({Name = "Opacity", Flag = "wm_opacity", Suffix = "%"})
    mark:Slider({Name = "Scale", Flag = "wm_scale", Min = 70, Max = 160, Suffix = "%"})
    mark:Dropdown({Name = "Position", Flag = "wm_position",
        Options = {"Top-Left", "Top-Right", "Bottom-Left", "Bottom-Right"}})
    local parts = marks:Section("Content", "right")
    local text = parts:Textbox({Placeholder = "текст ватермарки", Flag = "wm_text", Default = wmName.Text})
    text:bind(gui, function(t) wmName.Text = t end)
    for _, item in ipairs({{"Logo", "logo"}, {"FPS", "fps"}, {"Ping", "ping"}, {"Time", "time"}}) do
        Library.Flags["wm_show_" .. item[2]] = wmParts[item[2]]
        parts:Toggle({Name = item[1], Flag = "wm_show_" .. item[2]})
    end

    newYear(tab:SubTab("New Year"), o)
    configGroup(tab:SubTab("Configs").columns.left)
end

---------------------------------------------------------------- resize
local function setSize(w, h, instant)
    size = Vector2.new(math.floor(w), math.floor(h))
    tween(root, instant and 0 or .18, {Size = px(size.X, size.Y)})
    relayout(instant)
end

local grip = new("ImageButton", {Position = UDim2.new(1, -20, 1, -20), Size = px(16, 16), ZIndex = 3,
    BackgroundTransparency = 1, Image = "rbxassetid://" .. ICONS.resize, ImageColor3 = C.dim}, root)
local from, startSize
draggable(grip, function(i)
    local d = (i.Position - from) / rootScale.Scale
    setSize(math.clamp(startSize.X + d.X, MIN_W, math.max(MIN_W, (viewport.X - 20) / rootScale.Scale)),
        math.clamp(startSize.Y + d.Y, MIN_H, math.max(MIN_H, (viewport.Y - 20) / rootScale.Scale)))
end, function(i) from, startSize = i.Position, size end)

---------------------------------------------------------------- window buttons
local shown = false
local pill = button(gui, "deadlink.cc", UDim2.new(.5, -55, 0, 10), px(110, 28))
pill.Visible = false
accented(pill, "TextColor3")
local cover = frame(root, px(0, 0), UDim2.fromScale(1, 1), C.bg, RADIUS)
cover.ZIndex, cover.BackgroundTransparency, cover.Visible = 10, 1, false
local home = root.Position
local generation = 0

local function setShown(state)
    if shown == state then return end
    shown = state
    menuOpen, listening = state, nil
    refreshBinds()
    generation += 1
    local mine = generation
    endDrag()
    cover.Visible = true
    if state then
        root.Visible, pill.Visible = true, false
        tween(root, .3, {Position = home})
        tween(cover, .3, {BackgroundTransparency = 1}).Completed:Connect(function()
            if generation == mine then cover.Visible = false end
        end)
    else
        home = root.Position
        tween(root, .2, {Position = home + px(0, 16)})
        tween(cover, .2, {BackgroundTransparency = 0}).Completed:Connect(function()
            if generation == mine then root.Visible, pill.Visible = false, not wm.enabled.v end
        end)
    end
end
pill.Activated:Connect(function() setShown(true) end)
toggleMenu = function() setShown(not shown) end
wm.enabled:bind(cover, function(on)
    wmName.Parent.Visible = on
    pill.Visible = not on and not shown
end)

local restore
local function windowButton(name, offset, onClick)
    local b = new("ImageButton", {Position = UDim2.new(1, -offset, 0, 12), Size = px(14, 14),
        BackgroundTransparency = 1, Image = "rbxassetid://" .. ICONS[name], ImageColor3 = C.dim}, header)
    b.MouseEnter:Connect(function() tween(b, .12, {ImageColor3 = C.white}) end)
    b.MouseLeave:Connect(function() tween(b, .12, {ImageColor3 = C.dim}) end)
    b.Activated:Connect(onClick)
end
windowButton("minus", 76, function() setShown(false) end)
windowButton("maximize", 50, function()
    if restore then
        setSize(restore.size.X, restore.size.Y)
        tween(root, .25, {Position = restore.position})
        restore = nil
    else
        restore = {size = size, position = root.Position}
        local s = rootScale.Scale
        setSize(math.max(MIN_W, (viewport.X - 40) / s), math.max(MIN_H, (viewport.Y - 40) / s))
        tween(root, .25, {Position = px(20, 20)})
    end
end)
windowButton("x", 24, cleanup)

if camera then
    connect(camera:GetPropertyChangedSignal("ViewportSize"), function()
        viewport = camera.ViewportSize
        screen:set(viewport)
        restore = nil
        local fitted = fitSize()
        setSize(fitted.X, fitted.Y, true)
        rootScale.Scale = fitScale()
        root.Position = centered()
        home = root.Position
    end)
end

relayout(true)
root.Visible = false

-- {Name, ConfigFolder}
function Library:Window(o)
    o = o or {}
    titleLabel.Text, wmName.Text, pill.Text = o.Name or "deadlink.cc", o.Name or "deadlink.cc", o.Name or "deadlink.cc"
    CONFIG_DIR = o.ConfigFolder or CONFIG_DIR
    home = centered()
    root.Position = home + px(0, 16)
    cover.BackgroundTransparency = 0
    setShown(true)
    return setmetatable({}, Window)
end
function Library:OnUnload(fn) table.insert(unloadCallbacks, fn) end
function Library:Unload() cleanup() end

return Library
