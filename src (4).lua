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
    bell = 10709775704, pencil = 10734919691, star = 10734966248, file = 10723374641,
    eye = 10723346959, sun = 10734974297, image = 10723415040, palette = 10734910430,
    toggle = 10734984834, sliders = 10734963191, settings = 10734950309, keyboard = 10723416765,
    minus = 10734896206, maximize = 10734886735, x = 10747384394, chevron = 10709790948,
    resize = 10734898934, bolt = 10723345749, configs = 10723385213, skull = 10734962068, chevronUp = 10709791523,
}
local LOGO_PATH = "deadlink/logo.png"
local SIDE, HEAD, FOOT, GAP, MIN_COL = 140, 38, 0, 12, 260
local MIN_W, MIN_H = 450, 380
local MAX_SUBTABS = 7
local TOP = 84 -- место над окном под маскота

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
    title = rgb(250, 250, 252), dark = rgb(16, 17, 20), white = rgb(255, 255, 255),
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
local accent2 = colorState(C.white)
local function gradientAccented(inst, prop) -- градиент акцент -> акцент 2
    local grad = new("UIGradient", {}, inst)
    inst[prop] = C.white
    local function paint() grad.Color = ColorSequence.new(toColor(accent.v), toColor(accent2.v)) end
    accent:bind(inst, paint)
    accent2:bind(inst, paint)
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

    local logo = new("ImageLabel", {BackgroundTransparency = 1, Size = px(16, 16), LayoutOrder = nextOrder()}, bar)
    corner(logo, 5)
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
    wmName = gradientAccented(item("deadlink.cc", BOLD), "TextColor3")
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

---------------------------------------------------------------- sounds and notifications
local menuVisible = value(false)
local menuAnim = value("Fade")
-- k: стартовый масштаб, x/y: стартовый сдвиг, fold: окно разворачивается по высоте
local ANIMS = {
    {name = "Fade"}, {name = "Scale", k = .92}, {name = "Zoom", k = 1.08}, {name = "Pop", k = .8, back = true},
    {name = "Slide up", y = 44}, {name = "Slide down", y = -44}, {name = "Slide left", x = -70},
    {name = "Fold", fold = true},
    {name = "iOS", k = .07, ios = true},
}
local mascotOn, mascotKind = value(false), value("boykisser")
-- line: доля высоты картинки, лежащая на краю окна (больше = картинка выше)
local MASCOTS = {
    {name = "boykisser", file = "1798732818247.png", line = .93},
    {name = "mimi typh", file = "1798733037462.png", line = .97},
    {name = "kot dolbaeb", file = "file_0000000000349210bb8e40f33cde7b54.png", line = .97},
    {name = "miku", file = "1798733676484.png", line = .93},
}
local soundOn, soundVolume, bindNotify = value(true), value(40), value(true)
-- звуки: кусочки записи печати на клавиатуре из библиотеки Roblox.
-- Свои файлы deadlink/sounds/click.mp3 и notify.mp3 имеют приоритет.
local TYPING = "rbxassetid://9058815929"
local SOUNDS = {notify = {key = "notify", speed = 1, length = .6}}
local voices = {}
local function makeVoice(key, id)
    local v = voices[key] or {sound = new("Sound", {Name = "Deadlink_" .. key}, game:GetService("SoundService")),
        token = 0}
    v.custom = id ~= TYPING
    v.sound.SoundId = id
    voices[key] = v
end
for _, key in ipairs({"notify"}) do
    makeVoice(key, customAsset("deadlink/sounds/" .. key .. ".mp3") or TYPING)
end
local function setSoundId(key, text)
    local digits = text:match("%d+")
    makeVoice(key, digits and "rbxassetid://" .. digits or customAsset("deadlink/sounds/" .. key .. ".mp3") or TYPING)
end
-- встроенный в Roblox щелчок: играет, если основной звук не загрузился
local fallback = new("Sound", {Name = "Deadlink_fallback", SoundId = "rbxasset://sounds/clickfast.wav"},
    game:GetService("SoundService"))
task.spawn(function()
    pcall(function()
        game:GetService("ContentProvider"):PreloadAsync({voices.notify.sound, fallback})
    end)
end)
local function sfx(name)
    if not soundOn.v then return end
    local def = SOUNDS[name]
    local v = voices[def.key]
    local sound = v.sound
    if not sound.IsLoaded or sound.TimeLength <= 0 then sound = fallback end
    v.token += 1
    local mine = v.token
    v.sound:Stop()
    fallback:Stop()
    sound.PlaybackSpeed, sound.Volume = def.speed, soundVolume.v / 50
    sound.TimePosition = 0
    sound:Play()
    if sound == v.sound and not v.custom then -- из длинной записи берётся только начало
        task.delay(def.length * 2, function()
            if v.token == mine then sound:Stop() end
        end)
    end
end
local function soundStatus()
    local sound = voices.notify.sound
    return sound.IsLoaded and sound.TimeLength > 0 and "запись загружена" or "запись не загрузилась, играет запасной щелчок"
end

local toasts = new("Frame", {BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1),
    Position = UDim2.new(1, -10, 1, -10), Size = UDim2.new(0, 230, 1, -20), ZIndex = 15}, gui)
new("UIListLayout", {Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Bottom,
    SortOrder = Enum.SortOrder.LayoutOrder}, toasts)
local toastOrder, live = 0, {}

local function notify(o)
    toastOrder += 1
    local slot = frame(toasts, px(0, 0), px(230, 0))
    slot.LayoutOrder = toastOrder
    local card = frame(slot, px(250, 0), px(230, 46), C.bg, 7)
    card.ClipsDescendants = true
    stroke(card)
    local img = icon(card, "bell", px(11, 14), 17)
    accented(img, "ImageColor3")
    if o.Image then img.Image = o.Image end
    label(card, o.Title or "deadlink", px(38, 6), px(184, 17), 12, C.title, BOLD)
    label(card, o.Text or "", px(38, 23), px(184, 16), 11, C.dim)
    local duration = o.Duration or 3
    local bar = gradientAccented(frame(card, UDim2.new(0, 0, 1, -2), UDim2.new(1, 0, 0, 2), C.white), "BackgroundColor3")
    tween(slot, .2, {Size = px(230, 46)})
    tween(card, .35, {Position = px(0, 0)})
    TweenService:Create(bar, TweenInfo.new(duration, Enum.EasingStyle.Linear), {Size = UDim2.new(0, 0, 0, 2)}):Play()
    sfx("notify")
    local function close()
        if not slot.Parent then return end
        tween(card, .25, {Position = px(250, 0)})
        task.delay(.25 / animSpeed, function()
            tween(slot, .2, {Size = px(230, 0)})
            task.delay(.2 / animSpeed, function() slot:Destroy() end)
        end)
    end
    table.insert(live, close)
    if #live > 5 then table.remove(live, 1)() end
    task.delay(duration, close)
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
    label(panel, "Keybinds", px(10, 5), px(110, 18), 12, C.title, BOLD)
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
                if b.state and bindNotify.v then
                    notify({Title = b.name, Text = b.state.v and "включено  [" .. name .. "]" or "выключено  [" .. name .. "]"})
                end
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
    return Vector2.new(math.clamp(viewport.X - 40, MIN_W, 760), math.clamp(viewport.Y - 40 - TOP, MIN_H, 500))
end
local size = fitSize()
local userScale = 1
local function fitScale() return math.min(1, (viewport.X - 20) / size.X, (viewport.Y - 20) / (size.Y + TOP)) * userScale end

local root = frame(gui, px(0, 0), px(size.X, size.Y), C.bg, RADIUS)
root.ClipsDescendants, root.Active, root.ZIndex = true, true, 5
stroke(root)
local rootScale = new("UIScale", {Scale = fitScale()}, root)
local function centered()
    local s = fitScale()
    return px(math.floor((viewport.X - size.X * s) / 2), math.floor((viewport.Y - (size.Y + TOP) * s) / 2 + TOP * s))
end
root.Position = centered()

---------------------------------------------------------------- controls
local function button(parent, text, pos, sz, onClick)
    local b = new("TextButton", {Position = pos, Size = sz, BackgroundColor3 = C.field, Text = text,
        TextColor3 = C.text, FontFace = REGULAR, TextSize = 14}, parent)
    corner(b)
    b.MouseEnter:Connect(function() tween(b, .15, {BackgroundColor3 = C.line}) end)
    b.MouseLeave:Connect(function() tween(b, .15, {BackgroundColor3 = C.field}) end)
    b.Activated:Connect(function()
        if onClick then onClick(b) end
    end)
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
    b.Activated:Connect(function()
        state:set(not state.v)
    end)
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
    local layout = new("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, g)
    new("UIPadding", {PaddingLeft = UDim.new(0, 11), PaddingRight = UDim.new(0, 11),
        PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 10)}, g)
    label(add(g, 22), title, px(0, 0), UDim2.fromScale(1, 1), 15, C.title, BOLD)
    local head = g:FindFirstChildOfClass("Frame")
    local arrow = icon(head, "chevronUp", UDim2.new(1, -14, 0, 4), 14)
    local hit = new("TextButton", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 3}, head)
    local collapsed, lastTap = false, 0
    local hidden = {}
    local function flip()
        collapsed = not collapsed
        local k = math.max(rootScale.Scale, .01)
        arrow.Image = iconId(collapsed and "chevron" or "chevronUp")
        if collapsed then
            local height = g.AbsoluteSize.Y / k
            g.AutomaticSize, g.Size, g.ClipsDescendants = Enum.AutomaticSize.None, UDim2.new(1, -2, 0, height), true
            tween(g, .25, {Size = UDim2.new(1, -2, 0, 36)}).Completed:Connect(function(st)
                if st ~= Enum.PlaybackState.Completed or not collapsed then return end
                for _, child in ipairs(g:GetChildren()) do
                    if child:IsA("GuiObject") and child ~= head and child.Visible then
                        child.Visible = false
                        table.insert(hidden, child)
                    end
                end
            end)
        else
            for _, child in ipairs(hidden) do child.Visible = true end
            table.clear(hidden)
            tween(g, .25, {Size = UDim2.new(1, -2, 0, layout.AbsoluteContentSize.Y / k + 17)}).Completed:Connect(function(st)
                if st == Enum.PlaybackState.Completed and not collapsed then
                    g.Size, g.AutomaticSize, g.ClipsDescendants = UDim2.new(1, -2, 0, 0), Enum.AutomaticSize.Y, false
                end
            end)
        end
    end
    hit.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then
            flip()
        elseif i.UserInputType == Enum.UserInputType.Touch then
            if os.clock() - lastTap < .4 then
                lastTap = 0
                flip()
            else
                lastTap = os.clock()
            end
        end
    end)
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
    local fill = gradientAccented(frame(track, px(0, 0), px(0, 4), C.white, 2), "BackgroundColor3")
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
-- list под пикером: Custom, Theme (второй цвет темы), Accent, RGB
local colorModes, rgbColors = {}, {}
local function linkMode(st, flag)
    if not flag or flag == "accent" or flag == "accent2" or flag:match("^theme_") or colorModes[st] then return end
    local mode = state(flag .. "_mode", "Custom")
    colorModes[st] = mode
    local saved, last = st.v, "Custom"
    local function follow(source)
        local c = table.clone(source.v)
        c.a = st.v.a
        st:set(c)
    end
    mode.subs[{}] = function(m)
        if last == "Custom" and m ~= "Custom" then saved = st.v end
        last = m
        rgbColors[st] = m == "RGB" or nil
        if m == "Accent" then follow(accent)
        elseif m == "Theme" then follow(accent2)
        elseif m == "Custom" then st:set(saved) end
    end
    accent.subs[{}] = function() if mode.v == "Accent" then follow(accent) end end
    accent2.subs[{}] = function() if mode.v == "Theme" then follow(accent2) end end
end
local rgbClock = 0
connect(RunService.Heartbeat, function(dt)
    rgbClock += dt
    if rgbClock < .05 then return end
    rgbClock = 0
    for st in pairs(rgbColors) do
        st:set({h = (os.clock() * .2) % 1, s = .7, v = 1, a = st.v.a})
    end
end)

local function colorFlag(o)
    local st = state(o.Flag, colorState(o.Default or C.white, o.Alpha).v)
    if o.Callback then st.subs[{}] = function(c) task.spawn(o.Callback, toColor(c), c.a) end end
    linkMode(st, o.Flag)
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
    local open = expander(g, function(p)
        picker(p, st)
        if colorModes[st] then dropdownRow(p, "list", colorModes[st], {"Custom", "Theme", "Accent", "RGB"}) end
    end)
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

-- пустой блок заданной высоты под свой контент (например превью)
function Section:Custom(height) return add(self.g, height) end

-- {Name, Flag, Options, Default = "a,b", Callback}
function Section:MultiDropdown(o)
    local g = self.g
    local st = state(o.Flag or o.Name, o.Default or o.Options[1], o.Callback)
    local function has(name) return ("," .. st.v .. ","):find("," .. name .. ",", 1, true) ~= nil end
    local row = add(g, 26)
    label(row, o.Name, px(0, 0), UDim2.new(1, -136, 1, 0))
    local field = button(row, "", UDim2.new(1, -128, 0, 0), px(128, 26))
    local text = label(field, "", px(9, 0), UDim2.new(1, -16, 1, 0), 13)
    local open = expander(g, function(p)
        for i, opt in ipairs(o.Options) do
            local b = button(p, opt, px(0, 0), UDim2.new(1, 0, 0, 24), function()
                local picked = {}
                for _, name in ipairs(o.Options) do
                    if has(name) ~= (name == opt) then table.insert(picked, name) end
                end
                st:set(table.concat(picked, ","))
            end)
            b.LayoutOrder = i
            local function paint() b.TextColor3 = has(opt) and toColor(accent.v) or C.dim end
            st:bind(b, paint)
            accent:bind(b, paint)
        end
    end)
    field.Activated:Connect(function() open() end)
    st:bind(field, function(v) text.Text = v == "" and "ничего" or (v:gsub(",", ", ")) end)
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

-- игроки сервера в меню: аватар и ник, клик открывает панель; {Callback(player, key, value)}
function Section:Players(o)
    o = o or {}
    local g, data, cards, selected = self.g, {}, {}, nil
    local status = self:Label("")
    local body
    local openPanel = expander(g, function(p) body = p end)
    local grid = add(g, 0)
    grid.AutomaticSize = Enum.AutomaticSize.Y
    new("UIGridLayout", {CellSize = px(68, 88), CellPadding = px(6, 6), SortOrder = Enum.SortOrder.Name}, grid)

    local function stateFor(player)
        local st = data[player.UserId]
        if st then return st end
        st = {toggle = value(false), slider = value(50), color = colorState(rgb(100, 180, 255))}
        data[player.UserId] = st
        for key, v in pairs(st) do
            if o.Callback then v.subs[{}] = function(x) task.spawn(o.Callback, player, key, x) end end
        end
        return st
    end

    local function close()
        if selected and cards[selected] then cards[selected].ring.Transparency = 1 end
        selected = nil
        openPanel(false)
    end

    local function show(player)
        if selected == player.UserId then close() return end
        close()
        selected = player.UserId
        cards[selected].ring.Transparency = 0
        for _, child in ipairs(body:GetChildren()) do
            if child:IsA("GuiObject") then child:Destroy() end
        end
        local st = stateFor(player)
        label(add(body, 18), player.DisplayName .. "  @" .. player.Name, px(0, 0), UDim2.fromScale(1, 1), 13, C.title, BOLD)
        local row = add(body, 22)
        label(row, "Test toggle", px(0, 0), UDim2.new(1, -36, 1, 0))
        toggle(row, UDim2.new(1, -28, 0, 3), st.toggle)
        sliderRow(body, "Test slider", st.slider, 0, 100, "")
        local colorRow = add(body, 22)
        label(colorRow, "Test color", px(0, 0), UDim2.new(1, -36, 1, 0))
        colorButton(body, colorRow, st.color, 0)
        buttonRow(body, {
            {"Test action", function() if o.Callback then o.Callback(player, "action", true) end end},
            {"Close", close},
        })
        openPanel(true)
    end

    local function makeCard(player)
        local b = new("TextButton", {Name = player.Name, BackgroundColor3 = C.field, Text = ""}, grid)
        corner(b, 8)
        local ring = stroke(b)
        ring.Thickness, ring.Transparency = 2, 1
        accented(ring, "Color")
        new("ImageLabel", {BackgroundTransparency = 1, Position = px(4, 2), Size = px(60, 66),
            ScaleType = Enum.ScaleType.Fit, Image = "rbxthumb://type=Avatar&id=" .. player.UserId .. "&w=150&h=150"}, b)
        label(b, player.DisplayName, px(3, 69), px(62, 16), 10, C.text, REGULAR, Enum.TextXAlignment.Center)
        b.Activated:Connect(function() show(player) end)
        return {button = b, ring = ring}
    end

    local left = 30
    local function refresh()
        left = 30
        local present = {}
        for _, player in ipairs(Players:GetPlayers()) do
            present[player.UserId] = true
            cards[player.UserId] = cards[player.UserId] or makeCard(player)
        end
        for id, card in pairs(cards) do
            if not present[id] then
                if selected == id then close() end
                card.button:Destroy()
                cards[id], data[id] = nil, nil
            end
        end
    end
    buttonRow(g, {{"Refresh now", refresh}})
    refresh()
    task.spawn(function()
        while gui.Parent do
            status.Text = "Игроков: " .. #grid:GetChildren() - 1 .. "  |  обновление через " .. left .. " с"
            task.wait(1)
            left -= 1
            if left <= 0 then refresh() end
        end
    end)
end

---------------------------------------------------------------- configs
local rgbOn, rgbSpeed = state("rgb", false), state("rgb_speed", 25)
local savedAccent, savedAccent2 = accent.v, accent2.v
Library.Flags.accent2 = accent2
rgbOn.subs[{}] = function(on)
    if on then
        savedAccent, savedAccent2 = accent.v, accent2.v
    else
        accent:set(savedAccent)
        accent2:set(savedAccent2)
    end
end
local elapsed = 0
connect(RunService.Heartbeat, function(dt)
    elapsed += dt
    if not rgbOn.v or elapsed < 1 / 30 then return end
    elapsed = 0
    instantPaint = true
    local hue = (os.clock() * rgbSpeed.v / 100) % 1
    pcall(accent.set, accent, {h = hue, s = .65, v = 1, a = 1})
    pcall(accent2.set, accent2, {h = (hue + .15) % 1, s = .65, v = 1, a = 1})
    instantPaint = false
end)

Library.Flags.accent = accent
Library.Flags.keybinds_show, Library.Flags.keybinds_active = showBinds, onlyActive
for _, key in ipairs({"enabled", "opacity", "scale", "position"}) do Library.Flags["wm_" .. key] = wm[key] end

local function snapshot()
    local data = {}
    for flag, st in pairs(Library.Flags) do data[flag] = st.v end
    if rgbOn.v then data.accent, data.accent2 = savedAccent, savedAccent2 end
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

-- все иконки Lucide: читаем только пары "имя = id" из набора Fluent, чужой код не выполняется
local lucide
local function lucideSet()
    if lucide then return lucide end
    lucide = {}
    pcall(function()
        local text = game:HttpGet("https://raw.githubusercontent.com/dawid-scripts/Fluent/master/src/Icons.lua")
        for name, id in text:gmatch('%["lucide%-([%w%-]+)"%]%s*=%s*"(rbxassetid://%d+)"') do lucide[name] = id end
    end)
    if not next(lucide) then
        for name in pairs(ICONS) do lucide[name] = iconId(name) end
    end
    return lucide
end

local AUTOLOAD = "_autoload.txt"
local function readConfig(name)
    local ok, file = pcall(function() return HttpService:JSONDecode(readfile(configPath(name))) end)
    if not ok or type(file) ~= "table" then return nil end
    if type(file.data) ~= "table" then file = {data = file} end -- конфиги прошлой версии
    local meta = type(file.meta) == "table" and file.meta or {}
    file.meta = {author = tostring(meta.author or "?"), icon = tostring(meta.icon or "file"),
        color = type(meta.color) == "string" and meta.color:match("^%x%x%x%x%x%x$") or "8A8F9E",
        favorite = meta.favorite == true}
    return file
end
local function writeConfig(name, file)
    return pcall(function()
        if not isfolder(CONFIG_DIR) then makefolder(CONFIG_DIR) end
        writefile(configPath(name), HttpService:JSONEncode(file))
    end)
end
local function autoloadName()
    local ok, name = pcall(function() return readfile(CONFIG_DIR .. "/" .. AUTOLOAD) end)
    return ok and name or ""
end
local function setAutoload(name)
    return pcall(function()
        if not isfolder(CONFIG_DIR) then makefolder(CONFIG_DIR) end
        writefile(CONFIG_DIR .. "/" .. AUTOLOAD, name)
    end)
end
local function say(text) notify({Title = "Configs", Text = text}) end
local function loadConfig(name)
    local file = readConfig(name)
    if not file then say("Не удалось прочитать " .. name) return end
    local ok, err = pcall(applyConfig, file.data)
    if not ok then warn("[deadlink] config: " .. tostring(err)) end
    say(ok and "Загружен " .. name or "Ошибка в " .. name)
end
local function freeName(base)
    local name, n = base, 1
    while isfile(configPath(name)) do
        n += 1
        name = base .. " " .. n
    end
    return name
end

local function input(parent, placeholder)
    local box = new("TextBox", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.field, Text = "",
        PlaceholderText = placeholder, TextColor3 = C.text, FontFace = REGULAR, TextSize = 13,
        ClearTextOnFocus = false, ClipsDescendants = true}, parent)
    corner(box, 6)
    return box
end

local function configGroup(column)
    local g = group(column, "Configs")
    local nameBox = input(add(g, 28), "название конфига")
    local selected, body, list, refresh
    local openEditor, openImport, importBox

    local function current()
        local name = cleanName(nameBox.Text)
        if not name then say("Введите название") end
        return name
    end
    local function save(name)
        name = name or current()
        if not name then return end
        local old = readConfig(name)
        local meta = old and old.meta or {author = Players.LocalPlayer.Name, icon = "file",
            color = toColor(accent.v):ToHex(), favorite = false}
        say(writeConfig(name, {meta = meta, data = snapshot()}) and "Сохранён " .. name or "Не удалось сохранить")
        refresh()
    end

    buttonRow(g, {
        {"Save", function() save() end},
        {"Load", function() local name = current() if name then loadConfig(name) end end},
        {"Import", function() openImport() end},
    })
    openImport = expander(g, function(p)
        importBox = input(add(p, 28), "вставьте JSON конфига")
        buttonRow(p, {{"Импортировать под этим названием", function()
            local name = current()
            if not name then return end
            local ok, file = pcall(HttpService.JSONDecode, HttpService, importBox.Text)
            if not ok or type(file) ~= "table" then say("Это не JSON конфига") return end
            name = freeName(name)
            if type(file.data) ~= "table" then
                file = {data = file, meta = {author = "?", icon = "file", color = "8A8F9E", favorite = false}}
            end
            say(writeConfig(name, file) and "Импортирован " .. name or "Не удалось импортировать")
            importBox.Text = ""
            openImport(false)
            refresh()
        end}})
    end)

    openEditor = expander(g, function(p) body = p end)

    local function edit(name)
        local file = readConfig(name)
        if not file then say("Файл повреждён") return end
        selected, nameBox.Text = name, name
        for _, child in ipairs(body:GetChildren()) do
            if child:IsA("GuiObject") then child:Destroy() end
        end
        local function meta(key, v)
            file = readConfig(selected) or file
            file.meta[key] = v
            writeConfig(selected, file)
            refresh()
        end

        local rename = input(add(body, 28), "новое название")
        rename.Text = name
        rename.FocusLost:Connect(function(enter)
            local new_ = cleanName(rename.Text)
            if not enter or not new_ or new_ == selected then return end
            if isfile(configPath(new_)) then say("Такое название уже есть") return end
            local data = readConfig(selected)
            if data and writeConfig(new_, data) then
                pcall(delfile, configPath(selected))
                if autoloadName() == selected then setAutoload(new_) end
                selected, nameBox.Text = new_, new_
                say("Переименован в " .. new_)
                refresh()
            end
        end)

        local colors = add(body, 20)
        for i, hex in ipairs({"8A8F9E", "4F8CFF", "3CC480", "E0A030", "F0607A", "9A6CFF", "40C8D8", "E8E8EC"}) do
            local b = new("TextButton", {Position = px((i - 1) * 25, 0), Size = px(20, 20), Text = "",
                BackgroundColor3 = Color3.fromHex(hex)}, colors)
            corner(b, 6)
            b.Activated:Connect(function() meta("color", hex) end)
        end

        local search = input(add(body, 28), "поиск иконки Lucide (star, sword...)")
        local grid = add(body, 0)
        grid.AutomaticSize = Enum.AutomaticSize.Y
        new("UIGridLayout", {CellSize = px(26, 26), CellPadding = px(4, 4), SortOrder = Enum.SortOrder.Name}, grid)
        local function fill()
            for _, child in ipairs(grid:GetChildren()) do
                if child:IsA("GuiButton") then child:Destroy() end
            end
            local query, names = search.Text:lower(), {}
            for iconName in pairs(lucideSet()) do
                if iconName:find(query, 1, true) then table.insert(names, iconName) end
            end
            table.sort(names)
            for i = 1, math.min(#names, 40) do
                local b = new("ImageButton", {Name = names[i], BackgroundColor3 = C.field, Image = ""}, grid)
                corner(b, 6)
                new("ImageLabel", {BackgroundTransparency = 1, Position = px(5, 5), Size = px(16, 16),
                    Image = lucide[names[i]], ImageColor3 = C.text}, b)
                b.Activated:Connect(function() meta("icon", names[i]) end)
            end
        end
        search:GetPropertyChangedSignal("Text"):Connect(fill)
        fill()

        buttonRow(body, {
            {"Load", function() loadConfig(selected) end},
            {"Overwrite", function() save(selected) end},
            {"Duplicate", function()
                local data = readConfig(selected)
                if not data then return end
                local copy = freeName(selected .. " copy")
                data.meta.favorite = false
                if writeConfig(copy, data) then say("Создана копия " .. copy) refresh() end
            end},
        })
        local armed = 0
        buttonRow(body, {
            {"Export", function()
                local ok = pcall(function() setclipboard(readfile(configPath(selected))) end)
                if ok then
                    say("JSON скопирован в буфер")
                else
                    openImport(true)
                    pcall(function() importBox.Text = readfile(configPath(selected)) end)
                end
            end},
            {"Autoload", function()
                local off = autoloadName() == selected
                if setAutoload(off and "" or selected) then
                    say(off and "Автозагрузка выключена" or "Автозагрузка: " .. selected)
                    refresh()
                end
            end},
            {"Delete", function()
                if os.clock() - armed > 3 then
                    armed = os.clock()
                    say("Нажмите Delete ещё раз")
                    return
                end
                if pcall(delfile, configPath(selected)) then
                    if autoloadName() == selected then setAutoload("") end
                    say("Удалён " .. selected)
                    openEditor(false)
                    refresh()
                end
            end},
            {"Close", function() openEditor(false) end},
        })
        openEditor(true)
    end

    list = add(g, 0)
    list.AutomaticSize = Enum.AutomaticSize.Y
    new("UIListLayout", {Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder}, list)

    refresh = function()
        for _, child in ipairs(list:GetChildren()) do
            if child:IsA("GuiObject") then child:Destroy() end
        end
        local found = {}
        pcall(function()
            for _, path in ipairs(listfiles(CONFIG_DIR)) do
                local name = path:match("([^/\\]+)%.json$")
                local file = name and readConfig(name)
                if file then table.insert(found, {name = name, meta = file.meta}) end
            end
        end)
        table.sort(found, function(a, b) -- избранные первыми
            if a.meta.favorite ~= b.meta.favorite then return a.meta.favorite end
            return a.name:lower() < b.name:lower()
        end)
        local auto = autoloadName()
        for i, item in ipairs(found) do
            local color = Color3.fromHex(item.meta.color)
            local row = new("TextButton", {Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = C.field, Text = "",
                LayoutOrder = i}, list)
            corner(row, 7)
            local tile = frame(row, px(5, 5), px(28, 28), color, 7)
            local img = new("ImageLabel", {BackgroundTransparency = 1, Position = px(6, 6), Size = px(16, 16),
                Image = ICONS[item.meta.icon] and iconId(item.meta.icon) or lucideSet()[item.meta.icon] or iconId("file"),
                ImageColor3 = onAccent(color)}, tile)
            label(row, item.name, px(40, 4), UDim2.new(1, -96, 0, 17), 13, C.text, BOLD)
            label(row, item.meta.author .. (auto == item.name and "  |  auto" or ""), px(40, 21),
                UDim2.new(1, -96, 0, 14), 10, C.dim)
            local function mini(iconName, offset, tint, fn)
                local b = new("ImageButton", {Position = UDim2.new(1, -offset, 0, 11), Size = px(16, 16),
                    BackgroundTransparency = 1, Image = iconId(iconName), ImageColor3 = tint}, row)
                b.Activated:Connect(fn)
            end
            mini("star", 48, item.meta.favorite and rgb(255, 196, 60) or C.dim, function()
                local file = readConfig(item.name)
                if file then
                    file.meta.favorite = not file.meta.favorite
                    writeConfig(item.name, file)
                    refresh()
                end
            end)
            mini("pencil", 24, C.dim, function() edit(item.name) end)
            row.Activated:Connect(function() nameBox.Text = item.name end)
        end
    end
    refresh()

    task.defer(function() -- все элементы уже созданы: SettingsTab вызывается последним
        local auto = autoloadName()
        if auto ~= "" and cleanName(auto) == auto then loadConfig(auto) end
    end)
end

---------------------------------------------------------------- chrome
local header = frame(root, px(0, 0), UDim2.new(1, 0, 0, HEAD), C.bar, RADIUS)
frame(header, UDim2.new(0, 0, 1, -RADIUS), UDim2.new(1, 0, 0, RADIUS), C.bar) -- прямой низ шапки
frame(header, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1), C.line)
movable(header, root)
local titleLabel = gradientAccented(label(header, "deadlink.cc", UDim2.new(.5, -100, 0, 0), px(200, HEAD), 16, C.white, BOLD,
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
    local fillGrad = new("UIGradient", {Enabled = false}, b)
    local function paint()
        local col = toColor(accent.v)
        fillGrad.Enabled = selected
        fillGrad.Color = ColorSequence.new(col, toColor(accent2.v))
        tween(b, .18, {BackgroundColor3 = selected and C.white or C.field})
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
    b.Activated:Connect(function()
        selectTab(i)
    end)
    accent:bind(b, paint)
    accent2:bind(b, paint)
    navs[i] = function(on) selected = on paint() end

    local page = frame(content, px(0, 0), UDim2.fromScale(1, 1))
    page.Visible = false
    pages[i] = {frame = page}

    local bar = frame(page, px(GAP, 8), UDim2.new(1, -GAP * 2, 0, 28), C.bar, 8)
    stroke(bar)
    local limit = new("UISizeConstraint", {MaxSize = Vector2.new(80, 28)}, bar)
    local strip = frame(bar, px(3, 3), UDim2.new(1, -6, 1, -6))
    local marker = gradientAccented(frame(strip, px(0, 0), UDim2.fromScale(1, 1), C.white, 6), "BackgroundColor3")
    local holder = frame(page, px(0, 36), UDim2.new(1, 0, 1, -36))
    holder.ClipsDescendants = true

    local tab = setmetatable({subs = {}, holder = holder, strip = strip, marker = marker, limit = limit}, Tab)
    accent:bind(bar, function(c)
        if tab.current then tab.subs[tab.current].button.TextColor3 = onAccent(toColor(c)) end
    end)
    if not current then selectTab(i) end
    return tab
end

-- отдельная функция: у Luau лимит 200 локальных переменных на функцию
;(function()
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

local THEME_KEYS = {"bg", "bar", "card", "field", "line", "text", "dim", "dot", "title"}
local function base(bg, bar, card, field, line, dot)
    return {bg = bg, bar = bar, card = card, field = field, line = line, dot = dot}
end
local DEFAULTS = {}
for _, key in ipairs(THEME_KEYS) do DEFAULTS[key] = C[key] end

local THEMES = {
    {"Default", C.white, rgb(170, 174, 190)},
    {"Celestial", rgb(178, 132, 255), rgb(100, 180, 255),
        base(rgb(17, 15, 28), rgb(23, 20, 37), rgb(26, 23, 42), rgb(38, 33, 60), rgb(58, 50, 90), rgb(44, 38, 70))},
    {"Midnight", rgb(100, 140, 255), rgb(90, 220, 255),
        base(rgb(13, 17, 30), rgb(17, 22, 38), rgb(19, 25, 43), rgb(29, 37, 60), rgb(46, 57, 88), rgb(34, 43, 70))},
    {"Sunset", rgb(255, 110, 110), rgb(255, 190, 90),
        base(rgb(26, 18, 20), rgb(33, 22, 25), rgb(37, 25, 28), rgb(52, 35, 38), rgb(78, 52, 55), rgb(60, 40, 44))},
    {"Sakura", rgb(255, 130, 185), rgb(205, 150, 255),
        base(rgb(25, 18, 26), rgb(32, 23, 33), rgb(36, 26, 38), rgb(50, 36, 53), rgb(76, 55, 80), rgb(58, 42, 62))},
    {"Mint", rgb(80, 230, 170), rgb(90, 200, 230),
        base(rgb(14, 22, 21), rgb(18, 29, 27), rgb(21, 33, 31), rgb(31, 48, 45), rgb(49, 74, 69), rgb(38, 58, 54))},
    {"Blood", rgb(235, 50, 70), rgb(130, 25, 50),
        base(rgb(19, 14, 15), rgb(26, 18, 20), rgb(29, 20, 22), rgb(43, 29, 32), rgb(66, 43, 47), rgb(50, 33, 36))},
    {"New Year", rgb(232, 68, 82), rgb(255, 196, 80),
        base(rgb(12, 22, 26), rgb(17, 31, 34), rgb(20, 36, 39), rgb(31, 52, 54), rgb(55, 84, 82), rgb(45, 72, 76))},
    {"Light", rgb(72, 110, 235), rgb(150, 95, 230), {
        bg = rgb(238, 240, 244), bar = rgb(247, 248, 250), card = rgb(252, 252, 253), field = rgb(230, 232, 238),
        line = rgb(208, 211, 220), dot = rgb(210, 213, 222), text = rgb(45, 48, 60), dim = rgb(108, 112, 128),
        title = rgb(18, 20, 28)}},
}

local function applyPreset(name)
    for _, theme in ipairs(THEMES) do
        if theme[1] == name then
            local colors = theme[4] or {}
            Library.Flags.rgb:set(false)
            for _, key in ipairs(THEME_KEYS) do
                local st = Library.Flags["theme_" .. key]
                if st then st:set(colorState(colors[key] or DEFAULTS[key]).v) end
            end
            accent:set(colorState(theme[2]).v)
            accent2:set(colorState(theme[3]).v)
        end
    end
end

-- плитки тем: градиент акцент -> акцент 2 -> фон темы
local function themeGrid(g)
    local grid = add(g, 0)
    grid.AutomaticSize = Enum.AutomaticSize.Y
    new("UIGridLayout", {CellSize = px(50, 62), CellPadding = px(8, 6), SortOrder = Enum.SortOrder.LayoutOrder}, grid)
    for i, theme in ipairs(THEMES) do
        local cell = new("TextButton", {BackgroundTransparency = 1, Text = "", LayoutOrder = i}, grid)
        local tile = frame(cell, px(3, 2), px(44, 44), C.white, 11)
        local back = theme[4] and theme[4].bg or DEFAULTS.bg
        new("UIGradient", {Rotation = 45, Color = ColorSequence.new({ColorSequenceKeypoint.new(0, theme[2]),
            ColorSequenceKeypoint.new(.55, theme[3]), ColorSequenceKeypoint.new(1, back)})}, tile)
        local ring = stroke(tile)
        local size = new("UIScale", {}, tile)
        label(cell, theme[1], px(-3, 48), px(56, 14), 10, C.dim, REGULAR, Enum.TextXAlignment.Center)
        cell.MouseEnter:Connect(function() tween(size, .15, {Scale = 1.08}) end)
        cell.MouseLeave:Connect(function() tween(size, .15, {Scale = 1}) end)
        cell.Activated:Connect(function() applyPreset(theme[1]) end)
        local function mark() ring.Thickness = toColor(accent.v):ToHex() == theme[2]:ToHex() and 2 or 1 end
        accent:bind(cell, mark)
    end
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
    mood:Button({Name = "MODE EBANUTSA CHTO NAHUI", Callback = o.Chaos})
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

---------------------------------------------------------------- fonts, constellations, blur, chaos
local FONTS = {"Ubuntu", "BuilderSans", "GothamSSm", "Montserrat", "Nunito", "Roboto", "RobotoMono",
    "Arimo", "SourceSansPro", "FredokaOne", "PatrickHand"}
local function setFont(name)
    FAMILY = "rbxasset://fonts/families/" .. name .. ".json"
    REGULAR, BOLD = Font.new(FAMILY, Enum.FontWeight.Medium), Font.new(FAMILY, Enum.FontWeight.Bold)
    for _, o in ipairs(gui:GetDescendants()) do
        if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then
            o.FontFace = Font.new(FAMILY, o.FontFace.Weight)
        end
    end
end

local stars = frame(content, px(0, 0), UDim2.fromScale(1, 1))
do
    stars.Visible = false
    content.ChildAdded:Connect(function(page) page.ZIndex = 2 end)
    for _, child in ipairs(content:GetChildren()) do
        if child ~= stars and child ~= dots then child.ZIndex = 2 end
    end
    local points, lines, elapsed = {}, {}, 0
    for i = 1, 30 do
        points[i] = {x = math.random(), y = math.random(), vx = math.random(-100, 100) / 5000,
            vy = math.random(-100, 100) / 5000, o = accented(frame(stars, px(0, 0), px(3, 3), C.white, 2), "BackgroundColor3")}
        points[i].o.AnchorPoint = Vector2.new(.5, .5)
    end
    for i = 1, 60 do
        lines[i] = accented(frame(stars, px(0, 0), px(0, 1), C.white), "BackgroundColor3")
        lines[i].AnchorPoint = Vector2.new(.5, .5)
    end
    connect(RunService.RenderStepped, function(dt)
        elapsed += dt
        if elapsed < 1 / 30 or not stars.Visible or not root.Visible then return end
        local w, h = size.X - SIDE, size.Y - HEAD
        for _, p in ipairs(points) do
            p.x, p.y = p.x + p.vx * elapsed, p.y + p.vy * elapsed
            if p.x < 0 or p.x > 1 then p.vx, p.x = -p.vx, math.clamp(p.x, 0, 1) end
            if p.y < 0 or p.y > 1 then p.vy, p.y = -p.vy, math.clamp(p.y, 0, 1) end
            p.o.Position = UDim2.fromScale(p.x, p.y)
        end
        elapsed = 0
        local used = 0
        for i = 1, #points do
            for j = i + 1, #points do
                local a, b = points[i], points[j]
                local dx, dy = (b.x - a.x) * w, (b.y - a.y) * h
                local d = math.sqrt(dx * dx + dy * dy)
                if d < 110 and used < #lines then
                    used += 1
                    local l = lines[used]
                    l.Position, l.Size = UDim2.fromScale((a.x + b.x) / 2, (a.y + b.y) / 2), px(d, 1)
                    l.Rotation, l.BackgroundTransparency, l.Visible = math.deg(math.atan2(dy, dx)), .35 + d / 180, true
                end
            end
        end
        for i = used + 1, #lines do lines[i].Visible = false end
    end)
end

local blur = new("BlurEffect", {Name = "DeadlinkBlur", Size = 0}, game:GetService("Lighting"))
local blurOn, blurSize = value(false), value(14)
table.insert(unloadCallbacks, function()
    blur:Destroy()
    for _, v in pairs(voices) do v.sound:Destroy() end
    fallback:Destroy()
end)
local function updateBlur()
    tween(blur, .3, {Size = (blurOn.v and menuVisible.v) and blurSize.v or 0})
end
for _, v in ipairs({menuVisible, blurOn, blurSize}) do v:bind(gui, updateBlur) end

-- режим-прикол. Смена цветов не чаще 3 раз в секунду, яркость сохраняется, без красного:
-- более частые вспышки могут вызвать приступ у людей с фоточувствительностью.
local chaos, warned = false, 0
local function chaosMode()
    if chaos then chaos = false return end
    if os.clock() - warned > 5 then
        warned = os.clock()
        notify({Title = "Мигающие цвета", Text = "Нажмите ещё раз, чтобы включить", Duration = 5})
        return
    end
    chaos = true
    local saved = {}
    for _, o in ipairs(gui:GetDescendants()) do
        local props = o:IsA("UIStroke") and {"Color"} or o:IsA("GuiObject") and {"BackgroundColor3"} or {}
        if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then table.insert(props, "TextColor3") end
        if o:IsA("ImageLabel") or o:IsA("ImageButton") then table.insert(props, "ImageColor3") end
        for _, prop in ipairs(props) do table.insert(saved, {o, prop, o[prop]}) end
    end
    local home, step = root.Position, 0
    local shake = RunService.RenderStepped:Connect(function()
        step += 1
        if step % math.random(3, 9) == 0 then -- рывки "как будто лагает"
            root.Position = home + px(math.random(-9, 9), math.random(-7, 7))
            rootScale.Scale = fitScale() * (1 + math.random(-3, 3) / 100)
        end
    end)
    table.insert(connections, shake)
    task.spawn(function()
        local started = os.clock()
        while chaos and gui.Parent and os.clock() - started < 15 do
            for _, item in ipairs(saved) do
                local _, _, v = item[3]:ToHSV()
                item[1][item[2]] = Color3.fromHSV(.1 + math.random() * .75, .75, v)
            end
            task.wait(.34)
        end
        chaos = false
        shake:Disconnect()
        if not gui.Parent then return end
        for _, item in ipairs(saved) do item[1][item[2]] = item[3] end
        root.Position, rootScale.Scale = home, fitScale()
        accent:set(accent.v)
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
    local anims = {}
    for _, a in ipairs(ANIMS) do table.insert(anims, a.name) end
    Library.Flags.ui_open_anim = menuAnim
    menu:Dropdown({Name = "Open animation", Flag = "ui_open_anim", Options = anims})
    local scale = menu:Slider({Name = "UI scale", Flag = "ui_scale", Min = 70, Max = 120, Default = 100, Suffix = "%"})
    menu:Button({Name = "Apply scale", Callback = function()
        userScale = scale.v / 100
        tween(rootScale, .25, {Scale = fitScale()})
    end})
    local rounding = menu:Slider({Name = "Rounding", Flag = "ui_rounding", Max = RADIUS, Default = RADIUS})
    local speed = menu:Slider({Name = "Animation speed", Flag = "ui_anim", Min = 50, Max = 250, Default = 100, Suffix = "%"})
    local grid = menu:Toggle({Name = "Dot grid", Flag = "ui_dots", Default = true})
    menu:Button({Name = "Unload", Callback = cleanup})

    local function register(flag, st)
        Library.Flags[flag] = st
        return flag
    end
    local fonts = ui:Section("Font", "right")
    local font = fonts:Dropdown({Name = "Font", Flag = "ui_font", Options = FONTS})
    font:bind(gui, setFont)
    local audio = ui:Section("Sounds and notifications", "right")
    audio:Toggle({Name = "Notification sound", Flag = register("ui_sounds", soundOn)})
    audio:Slider({Name = "Volume", Flag = register("ui_volume", soundVolume), Suffix = "%"})
    audio:Textbox({Placeholder = "ID звука уведомления", Flag = "ui_notify_id",
        Callback = function(t) setSoundId("notify", t) end})
    audio:Toggle({Name = "Bind notifications", Flag = register("ui_bind_notify", bindNotify)})
    audio:Button({Name = "Check sound", Callback = function()
        notify({Title = "Sound", Text = soundStatus(), Duration = 6})
    end})
    audio:Button({Name = "Test notification", Callback = function()
        notify({Title = "Test 1", Text = "Test notification"})
    end})
    local back = ui:Section("Background", "left")
    local constellations = back:Toggle({Name = "Constellations", Flag = "ui_stars", Default = false})
    constellations:bind(gui, function(on) stars.Visible = on end)
    back:Toggle({Name = "Blur", Flag = register("ui_blur", blurOn)})
    local sweet = ui:Section("sweetest on earth", "left")
    sweet:Toggle({Name = "sweetest on earth", Flag = register("ui_mascot", mascotOn)})
    local options = {}
    for _, m in ipairs(MASCOTS) do table.insert(options, m.name) end
    register("ui_mascot_kind", mascotKind)
    sweet:Dropdown({Name = "list", Flag = "ui_mascot_kind", Options = options})
    back:Slider({Name = "Blur size", Flag = register("ui_blur_size", blurSize), Min = 2, Max = 40})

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
    theme:Colorpicker({Name = "Gradient color", Flag = "accent2"})
    theme:Toggle({Name = "RGB accent", Flag = "rgb"})
    theme:Slider({Name = "RGB speed", Flag = "rgb_speed", Min = 5, Max = 100, Suffix = "%"})
    themeGrid(looks:Section("Themes", "right").g)
    local custom = looks:Section("Colors", "right")
    local names = {bg = "Background", bar = "Header / sidebar", card = "Sections", field = "Fields",
        line = "Borders", text = "Text", dim = "Muted text", dot = "Dots", title = "Titles"}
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

    o.Chaos = chaosMode
    newYear(tab:SubTab("New Year"), o)
    configGroup(tab:SubTab("Configs").columns.left)
end

end)()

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
        math.clamp(startSize.Y + d.Y, MIN_H, math.max(MIN_H, (viewport.Y - 20) / rootScale.Scale - TOP)))
end, function(i) from, startSize = i.Position, size end)

---------------------------------------------------------------- window buttons
local shown = false
local pill = button(gui, "deadlink.cc", UDim2.new(.5, -55, 0, 10), px(110, 28))
pill.Visible = false
accented(pill, "TextColor3")
-- на время анимации окно переезжает в CanvasGroup: так вся панель прозрачнеет целиком
local fader = new("CanvasGroup", {Name = "Fader", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
    GroupTransparency = 1, Visible = false, ZIndex = 5}, gui)
local home = root.Position
local generation = 0

local function animate(object, time, props, style, direction)
    local tw = TweenService:Create(object, TweenInfo.new(time / animSpeed, style or Enum.EasingStyle.Quint,
        direction or Enum.EasingDirection.Out), props)
    tw:Play()
    return tw
end

-- заставка для iOS: в свёрнутом виде окно выглядит как значок приложения
local splash = frame(root, px(0, 0), UDim2.fromScale(1, 1), C.bg, RADIUS)
splash.ZIndex, splash.Visible = 9, false
local splashLogo = new("ImageLabel", {BackgroundTransparency = 1, AnchorPoint = Vector2.new(.5, .5),
    Position = UDim2.fromScale(.5, .5), Size = px(220, 220)}, splash)
wm.logo:bind(splashLogo, function(id) splashLogo.Image = id or "" end)

-- точка, из которой «вылетает» приложение: ватермарка или кнопка открытия
local function iconCenter()
    local source = wm.enabled.v and wmName.Parent or pill
    return source.AbsolutePosition + source.AbsoluteSize / 2 - gui.AbsolutePosition
end

local function setShown(state)
    if shown == state then return end
    shown = state
    menuOpen, listening = state, nil
    menuVisible:set(state)
    refreshBinds()
    generation += 1
    local mine = generation
    endDrag()

    local anim = ANIMS[1]
    for _, a in ipairs(ANIMS) do
        if a.name == menuAnim.v then anim = a end
    end
    local idle = root.Parent == gui -- false, если прошлая анимация ещё идёт
    if idle and not state then home = root.Position end
    local scale, k = fitScale(), anim.k or 1
    local away = { -- состояние «закрыто»
        position = home + px(size.X * scale * (1 - k) / 2 + (anim.x or 0), size.Y * scale * (1 - k) / 2 + (anim.y or 0)),
        scale = scale * k,
        size = px(size.X, anim.fold and HEAD or size.Y),
    }
    if anim.ios then
        local center = iconCenter()
        away.position = px(center.X - size.X * scale * k / 2, center.Y - size.Y * scale * k / 2)
    end
    splash.Visible = anim.ios == true
    if state and idle then
        splash.BackgroundTransparency, splashLogo.ImageTransparency = 0, 0
        root.Position, rootScale.Scale, root.Size = away.position, away.scale, away.size
        fader.GroupTransparency = 1
    end
    root.Parent, fader.Visible, root.Visible = fader, true, true
    pill.Visible = false

    local time = state and .42 or .26
    if anim.ios then
        time = state and .55 or .42
        if idle and not state then splash.BackgroundTransparency, splashLogo.ImageTransparency = 1, 1 end
    end
    local style = (state and anim.back) and Enum.EasingStyle.Back or Enum.EasingStyle.Quint
    local direction = state and Enum.EasingDirection.Out or Enum.EasingDirection.InOut
    animate(root, time, state and {Position = home, Size = px(size.X, size.Y)}
        or {Position = away.position, Size = away.size}, style, direction)
    local main = animate(rootScale, time, {Scale = state and scale or away.scale}, style, direction)
    local fadeTime, fadeStyle, fadeDirection = time, Enum.EasingStyle.Sine, Enum.EasingDirection.Out
    if anim.ios then
        if state then
            fadeTime = time * .3 -- значок сразу плотный
        else
            fadeStyle, fadeDirection = Enum.EasingStyle.Quart, Enum.EasingDirection.In -- гаснет в самом конце
        end
        local hidden = state and 1 or 0
        animate(splash, time * .7, {BackgroundTransparency = hidden}, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
        animate(splashLogo, time * .7, {ImageTransparency = hidden}, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
    end
    animate(fader, fadeTime, {GroupTransparency = state and 0 or 1}, fadeStyle, fadeDirection)
    main.Completed:Connect(function()
        if generation ~= mine then return end
        fader.GroupTransparency = state and 0 or 1
        splash.Visible = false
        root.Parent, fader.Visible = gui, false
        if not state then
            root.Visible, pill.Visible = false, not wm.enabled.v
            root.Position, rootScale.Scale, root.Size = home, scale, px(size.X, size.Y)
        end
    end)
end
pill.Activated:Connect(function() setShown(true) end)
toggleMenu = function() setShown(not shown) end
wm.enabled:bind(fader, function(on)
    wmName.Parent.Visible = on
    pill.Visible = not on and not shown
end)

local restore
local function windowButton(name, offset, onClick)
    local b = new("ImageButton", {Position = UDim2.new(1, -offset, 0, 12), Size = px(14, 14),
        BackgroundTransparency = 1, Image = "rbxassetid://" .. ICONS[name], ImageColor3 = C.dim}, header)
    b.MouseEnter:Connect(function() tween(b, .12, {ImageColor3 = C.title}) end)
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
        setSize(math.max(MIN_W, (viewport.X - 40) / s), math.max(MIN_H, (viewport.Y - 40) / s - TOP))
        tween(root, .25, {Position = px(20, 20 + TOP * s)})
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

---------------------------------------------------------------- mascot
do
    local H, X = 84, 92
    local W, image = 86, nil
    local mascot = new("ImageButton", {Name = "Mascot", BackgroundTransparency = 1, Image = "",
        AnchorPoint = Vector2.new(.5, .93), ScaleType = Enum.ScaleType.Stretch, ZIndex = 6}, gui)
    local squashX = new("NumberValue", {Value = 1}, mascot)
    local squashY = new("NumberValue", {Value = 1}, mascot)
    local function squash(x, y, time, style)
        local info = TweenInfo.new(time, style, Enum.EasingDirection.Out)
        TweenService:Create(squashX, info, {Value = x}):Play()
        TweenService:Create(squashY, info, {Value = y}):Play()
    end
    mascot.InputBegan:Connect(function(i)
        if not isPress(i) then return end
        squash(1.12, .84, .1, Enum.EasingStyle.Quad)
    end)
    connect(UIS.InputEnded, function(i)
        if isPress(i) and squashY.Value < 1 then squash(1, 1, .5, Enum.EasingStyle.Elastic) end
    end)
    local cache = {}
    local function load(m) -- картинка и её пропорции из заголовка PNG
        if cache[m.name] then return cache[m.name] end
        local id = remoteAsset(m.file)
        if not id then return nil end
        local aspect = 1
        pcall(function()
            local head = readfile("deadlink/assets/" .. m.file):sub(17, 24)
            local w, h = string.unpack(">I4I4", head)
            aspect = math.clamp(w / h, .5, 1.6)
        end)
        cache[m.name] = {id = id, aspect = aspect}
        return cache[m.name]
    end
    mascotKind:bind(mascot, function(name)
        task.spawn(function()
            for _, m in ipairs(MASCOTS) do
                if m.name == name then
                    local art = load(m)
                    if mascotKind.v ~= name or not mascot.Parent then return end -- выбрали уже другое
                    image = art and art.id
                    if art then
                        mascot.Image, mascot.AnchorPoint = art.id, Vector2.new(.5, m.line)
                        W = H * art.aspect
                    end
                end
            end
        end)
    end)
    -- точка крепления стоит на краю окна, поэтому при сплющивании он не отрывается
    connect(RunService.RenderStepped, function()
        mascot.Visible = root.Visible and mascotOn.v and image ~= nil
        if not mascot.Visible then return end
        local k = rootScale.Scale
        mascot.Position = root.Position + px(X * k, 0)
        mascot.Size = px(W * k * squashX.Value, H * k * squashY.Value)
        mascot.ImageTransparency = fader.Visible and fader.GroupTransparency or 0
    end)
end

-- {Name, ConfigFolder}
function Library:Window(o)
    o = o or {}
    titleLabel.Text, wmName.Text, pill.Text = o.Name or "deadlink.cc", o.Name or "deadlink.cc", o.Name or "deadlink.cc"
    CONFIG_DIR = o.ConfigFolder or CONFIG_DIR
    home = centered()
    root.Position = home
    setShown(true)
    return setmetatable({}, Window)
end
function Library:Notify(o) notify(o) end
-- id иконки Lucide по названию (для своих эффектов и элементов)
function Library:Icon(name) return lucideSet()[name] end
function Library:OnUnload(fn) table.insert(unloadCallbacks, fn) end
function Library:Unload() cleanup() end

return Library
