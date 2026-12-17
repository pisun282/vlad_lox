local S = {}
S.oldgui = game:GetService("CoreGui"):FindFirstChild("XenoStableGui")
if S.oldgui then S.oldgui:Destroy() end
S.oldhud = game:GetService("CoreGui"):FindFirstChild("XenoStableHud")
if S.oldhud then S.oldhud:Destroy() end

if _G.XenoToggleGuiConn then pcall(function() _G.XenoToggleGuiConn:Disconnect() end) _G.XenoToggleGuiConn = nil end
if _G.XenoFlyDisconnect then pcall(function() _G.XenoFlyDisconnect() end) end

_G.XenoScriptID = tick()
S.currentScriptID = _G.XenoScriptID

local function safeClearTable(tbl)
    if type(table.clear) == "function" then
        pcall(table.clear, tbl)
        return
    end
    for k in pairs(tbl) do
        tbl[k] = nil
    end
end

local function safeCreateArray(n)
    if type(table.create) == "function" then
        local ok, res = pcall(table.create, n)
        if ok and type(res) == "table" then return res end
    end
    return {}
end

S.P = game:GetService("Players")
S.R = game:GetService("RunService")
S.U = game:GetService("UserInputService")
S.Stats = game:GetService("Stats")
S.VU = game:GetService("VirtualUser")
S.TweenService = game:GetService("TweenService")
S.lp = S.P.LocalPlayer

-- Безопасный хелпер плавной анимации (не роняет скрипт на свойствах, которые нельзя твинить)
local function smoothTween(obj, info, props)
    if not obj or not obj.Parent then return nil end
    local ok, tween = pcall(function()
        return S.TweenService:Create(obj, info, props)
    end)
    if ok and tween then
        pcall(function() tween:Play() end)
        return tween
    end
    return nil
end

S.TI_FAST = TweenInfo.new(0.14, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
S.TI_MED = TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
S.TI_SLIDE = TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

S.fly, S.fSpd, S.wSpd, S.jPwr = false, 50, 16, 50
S.isBind, S.isGuiBind, S.speedToggle, S.jumpToggle, S.afkToggle = false, false, false, false, false
S.afkSeconds, S.resetConfirm, S.confirmTime, S.espToggle = 0, false, 0, false
S.flyKey = Enum.KeyCode.F
S.toggleGuiKey = Enum.KeyCode.Insert
S.guiVisible = true
S.bv, S.bg = nil, nil
S.collisionStates = {}
S.movementOriginals = setmetatable({}, {__mode = "k"})

local function restoreCharacterCollisions()
    for part, wasCollidable in pairs(S.collisionStates) do
        if part and part.Parent then
            pcall(function() part.CanCollide = wasCollidable end)
        end
    end
    safeClearTable(S.collisionStates)
end

local function restoreMovement(humanoid)
    local saved = humanoid and S.movementOriginals[humanoid]
    if not saved then return end
    pcall(function()
        humanoid.WalkSpeed = saved.WalkSpeed
        humanoid.UseJumpPower = saved.UseJumpPower
        if saved.UseJumpPower then
            humanoid.JumpPower = saved.JumpPower
        else
            humanoid.JumpHeight = saved.JumpHeight
        end
    end)
    S.movementOriginals[humanoid] = nil
end

S.fovValue = 70
S.fovToggle = false
S.sliderDragging = false

-- Smart FOV: сохраняем изменения FOV самой игры (например, при экипировке оружия
-- или прицеливании) и применяем к ним пользовательскую прибавку.
S.fovCamera = nil
S.fovCameraConn = nil
S.fovApplying = false
S.fovLastGameValue = 70
S.fovOffset = 0

local function disconnectFovCamera()
    if S.fovCameraConn then
        pcall(function() S.fovCameraConn:Disconnect() end)
        S.fovCameraConn = nil
    end
    S.fovCamera = nil
end

local function applySmartFov()
    local camera = workspace.CurrentCamera
    if not camera or not S.fovToggle then return end

    local target = math.clamp(S.fovLastGameValue + S.fovOffset, 1, 120)
    if math.abs(camera.FieldOfView - target) < 0.01 then return end

    S.fovApplying = true
    camera.FieldOfView = target
    S.fovApplying = false
end

local function bindFovCamera(camera)
    disconnectFovCamera()
    if not camera then return end

    S.fovCamera = camera
    S.fovLastGameValue = camera.FieldOfView

    S.fovCameraConn = camera:GetPropertyChangedSignal("FieldOfView"):Connect(function()
        if S.fovApplying or not S.fovToggle or workspace.CurrentCamera ~= camera then
            return
        end

        local observed = camera.FieldOfView
        local expected = math.clamp(S.fovLastGameValue + S.fovOffset, 1, 120)
        if math.abs(observed - expected) < 0.01 then
            return
        end

        S.fovLastGameValue = observed - S.fovOffset
        applySmartFov()
    end)

    if S.fovToggle then
        applySmartFov()
    end
end

local function setFovEnabled(enabled)
    local camera = workspace.CurrentCamera
    if enabled then
        if camera ~= S.fovCamera then
            bindFovCamera(camera)
        elseif camera then
            S.fovLastGameValue = camera.FieldOfView - S.fovOffset
        end
        S.fovToggle = true
        S.fovOffset = S.fovValue - 70
        if camera and camera ~= S.fovCamera then
            bindFovCamera(camera)
        end
        applySmartFov()
    else
        S.fovToggle = false
        if camera then
            S.fovApplying = true
            camera.FieldOfView = math.clamp(S.fovLastGameValue, 1, 120)
            S.fovApplying = false
        end
        disconnectFovCamera()
        S.fovOffset = 0
    end
end

S.strokeRegistry = {}
S.NeonColor1 = Color3.fromRGB(138, 43, 226)
S.NeonColor2 = Color3.fromRGB(255, 0, 128)
S.playerName = S.lp.Name

local function getGuiParent()
    local ok, core = pcall(function() return game:GetService("CoreGui") end)
    if ok and core then
        local testOk = pcall(function()
            local probe = Instance.new("Folder")
            probe.Parent = core
            probe:Destroy()
        end)
        if testOk then return core end
    end
    return S.lp:WaitForChild("PlayerGui")
end

S.guiParent = getGuiParent()

S.sg = Instance.new("ScreenGui")
S.sg.Name = "XenoStableGui"
S.sg.ResetOnSpawn = false
S.sg.DisplayOrder = 99999
S.sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
S.sg.Parent = S.guiParent

S.sgHud = Instance.new("ScreenGui")
S.sgHud.Name = "XenoStableHud"
S.sgHud.ResetOnSpawn = false
S.sgHud.DisplayOrder = 100000
S.sgHud.IgnoreGuiInset = true
S.sgHud.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
S.sgHud.Parent = S.guiParent

S.circleBtn = Instance.new("TextButton", S.sg)
S.circleBtn.Size = UDim2.new(0, 55, 0, 45) S.circleBtn.Position = UDim2.new(0, 10, 0, 10)
S.circleBtn.BackgroundColor3 = Color3.fromRGB(18, 16, 24) S.circleBtn.Font = Enum.Font.GothamBold
S.circleBtn.TextSize = 14 S.circleBtn.TextColor3 = Color3.fromRGB(255, 255, 255) S.circleBtn.Text = "YnSc"
S.circleBtn.Active = true S.circleBtn.AutoButtonColor = false
Instance.new("UICorner", S.circleBtn).CornerRadius = UDim.new(0.4, 0)
S.circleStroke = Instance.new("UIStroke", S.circleBtn) S.circleStroke.Thickness = 2.5 S.circleStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
table.insert(S.strokeRegistry, S.circleStroke)

S.mf = Instance.new("Frame", S.sg)
S.mf.Size = UDim2.new(0, 450, 0, 330)
S.mf.AnchorPoint = Vector2.new(0.5, 0.5)
S.mf.Position = UDim2.new(0.5, 0, 0.4, 0)
S.mf.BackgroundColor3 = Color3.fromRGB(20, 18, 26)
S.mf.Active = true
S.mf.ClipsDescendants = false
Instance.new("UICorner", S.mf).CornerRadius = UDim.new(0, 12)
S.mainStroke = Instance.new("UIStroke", S.mf) S.mainStroke.Thickness = 2.5 S.mainStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border S.mainStroke.LineJoinMode = Enum.LineJoinMode.Round
table.insert(S.strokeRegistry, S.mainStroke)

S.mfScale = Instance.new("UIScale", S.mf)
S.mfScale.Scale = 1

-- Плавное перетаскивание главного окна без конфликта с анимациями
S.mfDragging = false
S.mfDragStart = nil
S.mfStartPos = nil

S.mf.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        if not S.U:GetFocusedTextBox() then
            S.mfDragging = true
            S.mfDragStart = input.Position
            S.mfStartPos = S.mf.Position
        end
    end
end)

S.U.InputChanged:Connect(function(input)
    if not S.mfDragging then return end
    if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
        local delta = input.Position - S.mfDragStart
        S.mf.Position = UDim2.new(
            S.mfStartPos.X.Scale,
            S.mfStartPos.X.Offset + delta.X,
            S.mfStartPos.Y.Scale,
            S.mfStartPos.Y.Offset + delta.Y
        )
    end
end)

S.U.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        S.mfDragging = false
    end
end)

S.menuLogo = Instance.new("TextLabel", S.mf)
S.menuLogo.Size = UDim2.new(0, 100, 0, 30) S.menuLogo.Position = UDim2.new(0, 15, 0, 0) S.menuLogo.BackgroundTransparency = 1
S.menuLogo.Font = Enum.Font.GothamBold S.menuLogo.TextSize = 15 S.menuLogo.Text = "YnSc" S.menuLogo.TextXAlignment = Enum.TextXAlignment.Left

S.toggleGui = nil

S.unloadButton = Instance.new("TextButton", S.mf)
S.unloadButton.Name = "UnloadScriptButton"
S.unloadButton.Size = UDim2.new(0, 28, 0, 26)
S.unloadButton.Position = UDim2.new(1, -36, 0, 8)
S.unloadButton.BackgroundColor3 = Color3.fromRGB(42, 28, 43)
S.unloadButton.BorderSizePixel = 0
S.unloadButton.Font = Enum.Font.GothamBold
S.unloadButton.Text = "×"
S.unloadButton.TextSize = 22
S.unloadButton.TextColor3 = Color3.fromRGB(255, 105, 190)
S.unloadButton.AutoButtonColor = true
S.unloadButton.ZIndex = 20
Instance.new("UICorner", S.unloadButton).CornerRadius = UDim.new(0, 6)
S.unloadButton.MouseButton1Click:Connect(function()
    if type(_G.XenoFlyDisconnect) == "function" then
        _G.XenoFlyDisconnect()
    else
        _G.XenoScriptID = nil
        pcall(function() S.sg:Destroy() end)
        pcall(function() S.sgHud:Destroy() end)
    end
end)

S.mainBar = Instance.new("Frame", S.sgHud)
S.mainBar.Size = UDim2.new(0, 434, 0, 34)
S.mainBar.Position = UDim2.new(0.5, -217, 0, 10)
S.mainBar.BackgroundColor3 = Color3.fromRGB(14, 13, 18)
S.mainBar.BorderSizePixel = 0
S.mainBar.Active = true
Instance.new("UICorner", S.mainBar).CornerRadius = UDim.new(0, 8)

S.hudDragging = false
S.hudDragStart = nil
S.hudStartPosition = nil

S.barStroke = Instance.new("UIStroke", S.mainBar) S.barStroke.Thickness = 1.8 S.barStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
table.insert(S.strokeRegistry, S.barStroke)

task.spawn(function()
    local timeElapsed = 0
    while task.wait(0.02) and (S.sg.Parent or S.sgHud.Parent) do
        if _G.XenoScriptID ~= S.currentScriptID then break end
        timeElapsed = timeElapsed + 0.02
        local alpha = (math.sin(timeElapsed * 2.5) + 1) / 2
        local currentColor = S.NeonColor1:Lerp(S.NeonColor2, alpha)

        if S.menuLogo and S.menuLogo.Parent then S.menuLogo.TextColor3 = currentColor end
        for _, strk in pairs(S.strokeRegistry) do
            if strk and strk.Parent then strk.Color = currentColor end
        end
    end
end)

-- Контейнер вкладок с клиппингом только по области контента (верхняя шапка и рамка mf не обрезаются)
S.tabViewport = Instance.new("Frame", S.mf)
S.tabViewport.Name = "TabViewport"
S.tabViewport.Size = UDim2.new(1, 0, 1, -65)
S.tabViewport.Position = UDim2.new(0, 0, 0, 65)
S.tabViewport.BackgroundTransparency = 1
S.tabViewport.BorderSizePixel = 0
S.tabViewport.ClipsDescendants = true

S.mainContent = Instance.new("ScrollingFrame", S.tabViewport)
S.mainContent.Size = UDim2.new(1, 0, 1, 0)
S.mainContent.Position = UDim2.new(0, 0, 0, 0)
S.mainContent.BackgroundTransparency = 1
S.mainContent.BorderSizePixel = 0
S.mainContent.ScrollBarThickness = 4
S.mainContent.ScrollBarImageColor3 = Color3.fromRGB(138, 43, 226)
S.mainContent.ScrollingDirection = Enum.ScrollingDirection.Y
S.mainContent.CanvasSize = UDim2.new(0, 0, 0, 300)
S.mainContent.Active = true
S.mainContent.Visible = true
S.mainContent.ClipsDescendants = true

S.visualContent = Instance.new("ScrollingFrame", S.tabViewport)
S.visualContent.Size = UDim2.new(1, 0, 1, 0)
S.visualContent.Position = UDim2.new(0, 0, 0, 0)
S.visualContent.BackgroundTransparency = 1
S.visualContent.BorderSizePixel = 0
S.visualContent.ScrollBarThickness = 4
S.visualContent.ScrollBarImageColor3 = Color3.fromRGB(138, 43, 226)
S.visualContent.ScrollingDirection = Enum.ScrollingDirection.Y
S.visualContent.CanvasSize = UDim2.new(0, 0, 0, 460)
S.visualContent.Active = true
S.visualContent.Visible = false
S.visualContent.ClipsDescendants = true

-- Плавная интерполяция CanvasPosition в RenderStepped без конфликта с ручным скроллом
local function attachSmoothScroll(sf)
    local targetY = sf.CanvasPosition.Y
    local lastKnownY = sf.CanvasPosition.Y
    local smoothEnabled = true

    sf:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
        local nowY = sf.CanvasPosition.Y
        if math.abs(nowY - lastKnownY) > 0.5 and math.abs(nowY - targetY) > 1.5 then
            -- Пользователь прокрутил скроллбар или тачпадом напрямую
            targetY = nowY
        end
        lastKnownY = nowY
    end)

    sf.InputChanged:Connect(function(input)
        if not smoothEnabled or not sf.Visible then return end
        if input.UserInputType == Enum.UserInputType.MouseWheel then
            local maxCanvasY = math.max(0, sf.CanvasSize.Y.Offset - sf.AbsoluteSize.Y)
            local step = 46
            targetY = math.clamp(targetY - input.Position.Z * step, 0, maxCanvasY)
        end
    end)

    S.R.RenderStepped:Connect(function(dt)
        if _G.XenoScriptID ~= S.currentScriptID then return end
        if not sf.Visible then
            targetY = sf.CanvasPosition.Y
            lastKnownY = targetY
            return
        end
        local maxCanvasY = math.max(0, sf.CanvasSize.Y.Offset - sf.AbsoluteSize.Y)
        targetY = math.clamp(targetY, 0, maxCanvasY)
        local curY = sf.CanvasPosition.Y
        if math.abs(targetY - curY) > 0.25 then
            local alpha = 1 - math.exp(-14 * math.min(dt, 0.1))
            local nextY = curY + (targetY - curY) * alpha
            lastKnownY = nextY
            sf.CanvasPosition = Vector2.new(0, nextY)
        end
    end)
end

attachSmoothScroll(S.mainContent)
attachSmoothScroll(S.visualContent)

local function attachButtonHover(btnObj, normalColor, hoverColor)
    if not btnObj then return end
    btnObj.MouseEnter:Connect(function()
        if not btnObj.Active then return end
        smoothTween(btnObj, S.TI_FAST, { BackgroundColor3 = hoverColor or Color3.fromRGB(40, 34, 54) })
    end)
    btnObj.MouseLeave:Connect(function()
        if not btnObj.Active then return end
        smoothTween(btnObj, S.TI_FAST, { BackgroundColor3 = normalColor or Color3.fromRGB(30, 26, 40) })
    end)
end

local function lbl(t, s, p, parent, f)
    local l = Instance.new("TextLabel")
    l.Size = s l.Position = p l.BackgroundTransparency = 1
    l.Font = f or Enum.Font.Gotham l.TextSize = f and 15 or 14 l.TextColor3 = Color3.fromRGB(245, 245, 245) l.Text = t
    l.Parent = parent or S.mf
    return l
end
local function box(t, p, parent)
    local b = Instance.new("TextBox")
    b.Size = UDim2.new(0, 60, 0, 30) b.Position = p
    b.BackgroundColor3 = Color3.fromRGB(32, 28, 42) b.Font = Enum.Font.GothamBold b.TextSize = 14 b.TextColor3 = Color3.fromRGB(255, 255, 255) b.Text = t
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    local bStroke = Instance.new("UIStroke", b) bStroke.Thickness = 1.2 bStroke.Color = Color3.fromRGB(65, 60, 80)
    b.Focused:Connect(function()
        smoothTween(bStroke, S.TI_FAST, { Color = S.NeonColor1 })
        smoothTween(b, S.TI_FAST, { BackgroundColor3 = Color3.fromRGB(40, 34, 54) })
    end)
    b.FocusLost:Connect(function()
        smoothTween(bStroke, S.TI_FAST, { Color = Color3.fromRGB(65, 60, 80) })
        smoothTween(b, S.TI_FAST, { BackgroundColor3 = Color3.fromRGB(32, 28, 42) })
    end)
    b.Parent = parent or S.mf
    return b
end
local function tgl(p, parent)
    local t = Instance.new("TextButton")
    t.Size = UDim2.new(0, 30, 0, 30) t.Position = p
    t.BackgroundColor3 = Color3.fromRGB(35, 25, 35) t.Font = Enum.Font.GothamBold t.TextSize = 13 t.TextColor3 = Color3.fromRGB(255, 100, 100) t.Text = "X"
    Instance.new("UICorner", t).CornerRadius = UDim.new(0, 8)
    local tStroke = Instance.new("UIStroke", t) tStroke.Thickness = 1.2 table.insert(S.strokeRegistry, tStroke)
    t.Parent = parent or S.mf
    return t
end
local function styleCustomButton(btnObj, text)
    btnObj.BackgroundColor3 = Color3.fromRGB(30, 26, 40) btnObj.Font = Enum.Font.GothamBold btnObj.TextSize = 13 btnObj.TextColor3 = Color3.fromRGB(240, 240, 240) btnObj.Text = text
    Instance.new("UICorner", btnObj).CornerRadius = UDim.new(0, 8)
    local bStroke = Instance.new("UIStroke", btnObj) bStroke.Thickness = 1.5 table.insert(S.strokeRegistry, bStroke)
    attachButtonHover(btnObj, Color3.fromRGB(30, 26, 40), Color3.fromRGB(42, 35, 58))
end

S.timeLabelTop = lbl("00:00:00", UDim2.new(0, 100, 0, 30), UDim2.new(0, 300, 0, 4), S.mf, Enum.Font.GothamBold) S.timeLabelTop.TextXAlignment = Enum.TextXAlignment.Right S.timeLabelTop.TextColor3 = Color3.fromRGB(160, 150, 180)

S.mainTabBtn = Instance.new("TextButton", S.mf) S.mainTabBtn.Size = UDim2.new(0, 100, 0, 25) S.mainTabBtn.Position = UDim2.new(0, 15, 0, 32) styleCustomButton(S.mainTabBtn, "ГЛАВНОЕ")
S.visualTabBtn = Instance.new("TextButton", S.mf) S.visualTabBtn.Size = UDim2.new(0, 100, 0, 25) S.visualTabBtn.Position = UDim2.new(0, 120, 0, 32) styleCustomButton(S.visualTabBtn, "ВИЗУАЛЫ")

lbl("УПРАВЛЕНИЕ ПОЛЕТОМ", UDim2.new(0, 190, 0, 20), UDim2.new(0, 15, 0, 0), S.mainContent, Enum.Font.GothamBold).TextColor3 = Color3.fromRGB(140, 130, 160)
lbl("НАСТРОЙКИ БЕГА ПРЫЖКА", UDim2.new(0, 190, 0, 20), UDim2.new(0, 225, 0, 0), S.mainContent, Enum.Font.GothamBold).TextColor3 = Color3.fromRGB(140, 130, 160)
S.btn = Instance.new("TextButton", S.mainContent) S.btn.Size = UDim2.new(0, 180, 0, 35) S.btn.Position = UDim2.new(0, 15, 0, 25) styleCustomButton(S.btn, "ВКЛЮЧИТЬ ПОЛЕТ")
S.bBtn = Instance.new("TextButton", S.mainContent) S.bBtn.Size = UDim2.new(0, 180, 0, 25) S.bBtn.Position = UDim2.new(0, 15, 0, 70) styleCustomButton(S.bBtn, "Бинд Fly: [ F ]")

S.lblFSpd = lbl("Скорость полета:", UDim2.new(0, 110, 0, 30), UDim2.new(0, 15, 0, 105), S.mainContent) S.lblFSpd.TextXAlignment = Enum.TextXAlignment.Left
S.fInp = box(tostring(S.fSpd), UDim2.new(0, 135, 0, 105), S.mainContent)
S.lblWSpd = lbl("Скорость бега:", UDim2.new(0, 90, 0, 30), UDim2.new(0, 219, 0, 25), S.mainContent) S.lblWSpd.TextXAlignment = Enum.TextXAlignment.Left
S.lblJPwr = lbl("Сила прыжка:", UDim2.new(0, 90, 0, 30), UDim2.new(0, 225, 0, 70), S.mainContent) S.lblJPwr.TextXAlignment = Enum.TextXAlignment.Left

S.sInp = box(tostring(S.wSpd), UDim2.new(0, 315, 0, 25), S.mainContent) local jInp = box(tostring(S.jPwr), UDim2.new(0, 315, 0, 70), S.mainContent)
S.sTgl = tgl(UDim2.new(0, 385, 0, 25), S.mainContent) local jTgl = tgl(UDim2.new(0, 385, 0, 70), S.mainContent)

S.afkBtn = Instance.new("TextButton", S.mainContent) S.afkBtn.Size = UDim2.new(0, 420, 0, 30) S.afkBtn.Position = UDim2.new(0, 15, 0, 150) styleCustomButton(S.afkBtn, "ВКЛЮЧИТЬ АНТИ-АФК")

S.timeLabel = Instance.new("TextLabel", S.mainContent) S.timeLabel.Size = UDim2.new(0, 200, 0, 25) S.timeLabel.Position = UDim2.new(0, 15, 0, 195) S.timeLabel.BackgroundTransparency = 1 S.timeLabel.Font = Enum.Font.GothamBold S.timeLabel.TextSize = 13 S.timeLabel.TextColor3 = Color3.fromRGB(255, 255, 255) S.timeLabel.Text = "Время АФК: 00:00:00" S.timeLabel.TextXAlignment = Enum.TextXAlignment.Left

S.rBtn = Instance.new("TextButton", S.mainContent) S.rBtn.Size = UDim2.new(0, 150, 0, 25) S.rBtn.Position = UDim2.new(0, 285, 0, 195) styleCustomButton(S.rBtn, "СБРОС")

S.guiTextLbl = lbl("gui:", UDim2.new(0, 52, 0, 13), UDim2.new(0, 320, 0, 235), S.mainContent, Enum.Font.GothamBold) S.guiTextLbl.TextXAlignment = Enum.TextXAlignment.Right
S.guiTextLbl.TextColor3 = Color3.fromRGB(150, 130, 160)

S.guiBindBtn = Instance.new("TextButton", S.mainContent) S.guiBindBtn.Size = UDim2.new(0, 60, 0, 30) S.guiBindBtn.Position = UDim2.new(0, 375, 0, 227)
S.guiBindBtn.BackgroundColor3 = Color3.fromRGB(30, 28, 42) S.guiBindBtn.Font = Enum.Font.GothamBold S.guiBindBtn.TextSize = 14 S.guiBindBtn.TextColor3 = Color3.fromRGB(255, 255, 255) S.guiBindBtn.Text = "Insert"
Instance.new("UICorner", S.guiBindBtn).CornerRadius = UDim.new(0, 6)
S.gStroke = Instance.new("UIStroke", S.guiBindBtn) S.gStroke.Thickness = 1.2 S.gStroke.Color = Color3.fromRGB(65, 60, 80)
attachButtonHover(S.guiBindBtn, Color3.fromRGB(30, 28, 42), Color3.fromRGB(42, 36, 56))

S.guiBindBtn.MouseButton1Click:Connect(function()
    smoothTween(S.gStroke, S.TI_FAST, { Color = S.NeonColor1 })
    S.isGuiBind = true
    S.guiBindBtn.Text = "..."
end)

S.espTranspPercent = 50
S.espTranspDragging = false
S.espTargetUserId = nil
S.espTargetLabelText = "Все игроки"
S.espPlayerMenuOpen = false
S.espPlayerListConns = {}
S.layoutVisualSections = nil

S.visualHeaderLbl = lbl("ВИЗУАЛЬНЫЕ НАСТРОЙКИ", UDim2.new(0, 420, 0, 20), UDim2.new(0, 15, 0, 0), S.visualContent, Enum.Font.GothamBold)
S.visualHeaderLbl.TextColor3 = Color3.fromRGB(140, 130, 160)

S.espBtn = Instance.new("TextButton", S.visualContent)
S.espBtn.Size = UDim2.new(0, 376, 0, 35)
S.espBtn.Position = UDim2.new(0, 15, 0, 25)
styleCustomButton(S.espBtn, "ESP УЛЬТРА: ВЫКЛ")

S.espPlayerDropBtn = Instance.new("TextButton", S.visualContent)
S.espPlayerDropBtn.Name = "EspPlayerDropdownBtn"
S.espPlayerDropBtn.Size = UDim2.new(0, 40, 0, 35)
S.espPlayerDropBtn.Position = UDim2.new(0, 395, 0, 25)
styleCustomButton(S.espPlayerDropBtn, "▼")
S.espPlayerDropBtn.TextSize = 13

S.espPlayerPanel = Instance.new("Frame", S.visualContent)
S.espPlayerPanel.Name = "EspInlinePlayerList"
S.espPlayerPanel.Size = UDim2.new(0, 420, 0, 0)
S.espPlayerPanel.Position = UDim2.new(0, 15, 0, 65)
S.espPlayerPanel.BackgroundColor3 = Color3.fromRGB(24, 21, 33)
S.espPlayerPanel.BorderSizePixel = 0
S.espPlayerPanel.Visible = false
S.espPlayerPanel.ClipsDescendants = true
Instance.new("UICorner", S.espPlayerPanel).CornerRadius = UDim.new(0, 8)
S.espPanelStroke = Instance.new("UIStroke", S.espPlayerPanel)
S.espPanelStroke.Thickness = 1.3
S.espPanelStroke.Transparency = 1
table.insert(S.strokeRegistry, S.espPanelStroke)

S.espPlayerScroll = Instance.new("ScrollingFrame", S.espPlayerPanel)
S.espPlayerScroll.Size = UDim2.new(1, -8, 1, -8)
S.espPlayerScroll.Position = UDim2.new(0, 4, 0, 4)
S.espPlayerScroll.BackgroundTransparency = 1
S.espPlayerScroll.BorderSizePixel = 0
S.espPlayerScroll.ScrollBarThickness = 3
S.espPlayerScroll.ScrollBarImageColor3 = Color3.fromRGB(138, 43, 226)
S.espPlayerScroll.CanvasSize = UDim2.new(0, 0, 0, 0)

S.espTranspLabel = lbl("ПРОЗРАЧНОСТЬ ESP: " .. tostring(S.espTranspPercent) .. "%", UDim2.new(0, 420, 0, 20), UDim2.new(0, 15, 0, 66), S.visualContent, Enum.Font.GothamBold)
S.espTranspLabel.TextXAlignment = Enum.TextXAlignment.Left
S.espTranspLabel.TextColor3 = Color3.fromRGB(140, 130, 160)

S.espTranspSliderBack = Instance.new("Frame", S.visualContent)
S.espTranspSliderBack.Size = UDim2.new(0, 420, 0, 8)
S.espTranspSliderBack.Position = UDim2.new(0, 15, 0, 92)
S.espTranspSliderBack.BackgroundColor3 = Color3.fromRGB(35, 30, 45)
S.espTranspSliderBack.BorderSizePixel = 0
S.espTranspSliderBack.Active = true
Instance.new("UICorner", S.espTranspSliderBack).CornerRadius = UDim.new(0.5, 0)

S.espTranspSliderFill = Instance.new("Frame", S.espTranspSliderBack)
S.espTranspSliderFill.Size = UDim2.new(S.espTranspPercent / 100, 0, 1, 0)
S.espTranspSliderFill.BackgroundColor3 = Color3.fromRGB(138, 43, 226)
S.espTranspSliderFill.BorderSizePixel = 0
Instance.new("UICorner", S.espTranspSliderFill).CornerRadius = UDim.new(0.5, 0)

S.espTranspSliderKnob = Instance.new("TextButton", S.espTranspSliderBack)
S.espTranspSliderKnob.Size = UDim2.new(0, 16, 0, 16)
S.espTranspSliderKnob.AnchorPoint = Vector2.new(0.5, 0.5)
S.espTranspSliderKnob.Position = UDim2.new(S.espTranspPercent / 100, 0, 0.5, 0)
S.espTranspSliderKnob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
S.espTranspSliderKnob.Text = ""
S.espTranspSliderKnob.AutoButtonColor = false
Instance.new("UICorner", S.espTranspSliderKnob).CornerRadius = UDim.new(0.5, 0)
S.espTranspKnobStroke = Instance.new("UIStroke", S.espTranspSliderKnob)
S.espTranspKnobStroke.Thickness = 1.5
table.insert(S.strokeRegistry, S.espTranspKnobStroke)

S.fovTglBtn = Instance.new("TextButton", S.visualContent) S.fovTglBtn.Size = UDim2.new(0, 420, 0, 35) S.fovTglBtn.Position = UDim2.new(0, 15, 0, 114) styleCustomButton(S.fovTglBtn, "КАСТОМНЫЙ FOV: ВЫКЛ")
S.fovLabel = lbl("Поле зрения (FOV): 70", UDim2.new(0, 200, 0, 20), UDim2.new(0, 15, 0, 159), S.visualContent, Enum.Font.GothamBold) S.fovLabel.TextXAlignment = Enum.TextXAlignment.Left
S.sliderBack = Instance.new("Frame", S.visualContent) S.sliderBack.Size = UDim2.new(0, 420, 0, 8) S.sliderBack.Position = UDim2.new(0, 15, 0, 185) S.sliderBack.BackgroundColor3 = Color3.fromRGB(35, 30, 45) S.sliderBack.BorderSizePixel = 0
Instance.new("UICorner", S.sliderBack).CornerRadius = UDim.new(0.5, 0)
S.sliderFill = Instance.new("Frame", S.sliderBack) S.sliderFill.Size = UDim2.new(0, 0, 1, 0) S.sliderFill.BackgroundColor3 = Color3.fromRGB(138, 43, 226) S.sliderFill.BorderSizePixel = 0
Instance.new("UICorner", S.sliderFill).CornerRadius = UDim.new(0.5, 0)
S.sliderMainBtn = Instance.new("TextButton", S.sliderBack) S.sliderMainBtn.Size = UDim2.new(0, 16, 0, 16) S.sliderMainBtn.AnchorPoint = Vector2.new(0.5, 0.5) S.sliderMainBtn.Position = UDim2.new(0, 0, 0.5, 0) S.sliderMainBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255) S.sliderMainBtn.Text = ""
Instance.new("UICorner", S.sliderMainBtn).CornerRadius = UDim.new(0.5, 0)
S.slStroke = Instance.new("UIStroke", S.sliderMainBtn) S.slStroke.Thickness = 1.5 table.insert(S.strokeRegistry, S.slStroke)

-- Локальная погода: эффекты видны только на клиенте игрока.
S.weatherSectionLabel = lbl("ПОГОДА", UDim2.new(0, 135, 0, 20), UDim2.new(0, 10, 0, 207), S.visualContent, Enum.Font.GothamBold)
S.weatherSectionLabel.TextXAlignment = Enum.TextXAlignment.Left
S.weatherSectionLabel.TextColor3 = Color3.fromRGB(140, 130, 160)

S.Lighting = game:GetService("Lighting")
S.Terrain = workspace:FindFirstChildOfClass("Terrain")
S.weatherMode = "ЯСНО"
S.selectedWeatherMode = "ЯСНО"
S.weatherEnabled = true
S.snowCount = 420
S.rainCount = 120
S.fogPercent = 35
S.fogMinPercent, S.fogMaxPercent = 1, 100
S.weatherToggleButton = nil
S.weatherParticles = {}
S.weatherConn = nil
S.weatherLastCenter = nil
S.weatherFolder = Instance.new("Folder")
S.weatherFolder.Name = "YnSc_Local3DWeather"
S.weatherFolder.Parent = workspace

S.weatherColor = Instance.new("ColorCorrectionEffect")
S.weatherColor.Name = "YnScWeatherColor"
S.weatherColor.Enabled = false
S.weatherColor.Parent = S.Lighting
S.weatherAtmos = Instance.new("Atmosphere")
S.weatherAtmos.Name = "YnScWeatherAtmosphere"
S.weatherAtmos.Density = 0
S.weatherAtmos.Parent = S.Lighting

-- Ползунок времени теперь меняет только яркость, не двигая солнце и не меняя небо.
S.timeDarknessEffect = Instance.new("ColorCorrectionEffect")
S.timeDarknessEffect.Name = "YnScTimeDarkness"
S.timeDarknessEffect.Brightness = 0
S.timeDarknessEffect.Contrast = 0
S.timeDarknessEffect.Saturation = 0
S.timeDarknessEffect.Parent = S.Lighting

S.selectedTimeClock = S.Lighting.ClockTime

local function formatFogDisplayPercent(value)
    if value <= S.fogMinPercent then
        return "0%"
    end
    return tostring(value) .. "%"
end

local function applyTimeDarkness(clockTime)
    S.selectedTimeClock = clockTime

    if not S.weatherEnabled then
        smoothTween(S.timeDarknessEffect, S.TI_MED, { Brightness = 0 })
        S.timeDarknessEffect.Enabled = false
        return
    end
    S.timeDarknessEffect.Enabled = true

    if S.weatherMode == "ЯСНО" then
        smoothTween(S.timeDarknessEffect, S.TI_MED, { Brightness = 0 })
        S.Lighting.ClockTime = clockTime
        return
    end

    local isSnowOrRain = S.weatherMode == "СНЕГ" or S.weatherMode == "ДОЖДЬ"

    if not isSnowOrRain then
        smoothTween(S.timeDarknessEffect, S.TI_MED, { Brightness = 0 })
        return
    end

    local daylight = (math.cos((clockTime - 12) / 12 * math.pi) + 1) / 2
    local nightFactor = 1 - daylight
    local targetBrightness = -0.28 * (nightFactor ^ 1.35)
    smoothTween(S.timeDarknessEffect, S.TI_MED, { Brightness = targetBrightness })
end

S.savedLighting = {
    Brightness = S.Lighting.Brightness,
    Ambient = S.Lighting.Ambient,
    OutdoorAmbient = S.Lighting.OutdoorAmbient,
    FogColor = S.Lighting.FogColor,
    FogStart = S.Lighting.FogStart,
    FogEnd = S.Lighting.FogEnd,
    ClockTime = S.Lighting.ClockTime
}
S.savedClouds = nil
S.savedSkyStates = {}
S.savedSunRaysStates = {}
for _, effect in ipairs(S.Lighting:GetChildren()) do
    if effect:IsA("SunRaysEffect") then
        table.insert(S.savedSunRaysStates, {effect = effect, Enabled = effect.Enabled})
    end
end
for _, sky in ipairs(S.Lighting:GetChildren()) do
    if sky:IsA("Sky") then
        table.insert(S.savedSkyStates, {sky = sky, CelestialBodiesShown = sky.CelestialBodiesShown})
    end
end
local function setWeatherCelestialBodiesShown(shown)
    for _, state in ipairs(S.savedSkyStates) do
        if state.sky and state.sky.Parent then
            pcall(function() state.sky.CelestialBodiesShown = shown and state.CelestialBodiesShown or false end)
        end
    end
    for _, state in ipairs(S.savedSunRaysStates) do
        if state.effect and state.effect.Parent then
            pcall(function() state.effect.Enabled = shown and state.Enabled or false end)
        end
    end
end
S.weatherClouds = S.Terrain and S.Terrain:FindFirstChildOfClass("Clouds")
S.createdClouds = false
if S.Terrain and not S.weatherClouds then
    S.weatherClouds = Instance.new("Clouds")
    S.weatherClouds.Name = "YnScWeatherClouds"
    S.weatherClouds.Parent = S.Terrain
    S.createdClouds = true
end
if S.weatherClouds then
    S.savedClouds = {Cover = S.weatherClouds.Cover, Density = S.weatherClouds.Density, Color = S.weatherClouds.Color}
end

-- Туманность работает во всех погодных режимах (ЯСНО, ОБЛАЧНО, СНЕГ, ДОЖДЬ), пока включена кнопка ПОГОДА.
local function applyGlobalFog()
    if not S.weatherEnabled then
        smoothTween(S.weatherAtmos, S.TI_MED, { Density = 0, Haze = 0, Glare = 0 })
        S.Lighting.FogColor = S.savedLighting.FogColor
        S.Lighting.FogStart = S.savedLighting.FogStart
        S.Lighting.FogEnd = S.savedLighting.FogEnd
        return
    end

    local clampedFog = math.clamp(S.fogPercent, S.fogMinPercent, S.fogMaxPercent)
    local ratio = (clampedFog - S.fogMinPercent) / math.max(1, S.fogMaxPercent - S.fogMinPercent)

    local fogColor = Color3.fromRGB(185, 192, 200)
    local decayColor = Color3.fromRGB(135, 142, 150)
    if S.weatherMode == "ОБЛАЧНО" then
        fogColor = Color3.fromRGB(165, 165, 165)
        decayColor = Color3.fromRGB(125, 125, 125)
    elseif S.weatherMode == "ДОЖДЬ" then
        fogColor = Color3.fromRGB(145, 150, 158)
        decayColor = Color3.fromRGB(105, 110, 118)
    elseif S.weatherMode == "СНЕГ" then
        fogColor = Color3.fromRGB(175, 180, 188)
        decayColor = Color3.fromRGB(125, 130, 138)
    end

    smoothTween(S.weatherAtmos, S.TI_MED, {
        Color = fogColor,
        Decay = decayColor,
        Density = 0.15 + ratio * 0.65,
        Haze = 0.5 + ratio * 3.5,
        Glare = 0
    })

    S.Lighting.FogColor = fogColor
    S.Lighting.FogStart = 0
    S.Lighting.FogEnd = math.floor(1800 - ratio * 1550)
end

local function getWeatherCenter()
    local character = S.lp.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if root then return root.Position end
    local camera = workspace.CurrentCamera
    return camera and camera.CFrame.Position or Vector3.new(0, 10, 0)
end

local function clearWeatherParticles()
    for _, particle in ipairs(S.weatherParticles) do
        if particle.part then particle.part:Destroy() end
    end
    safeClearTable(S.weatherParticles)
end

local function spawnSingleWeatherParticle(kind, center)
    local part = Instance.new("Part")
    part.Name = kind == "snow" and "YnScSnowflake3D" or "YnScRaindrop3D"
    part.Anchored = true
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    part.CastShadow = false
    part.Massless = true
    part.Material = Enum.Material.Neon
    local isFarSnow = kind == "snow" and math.random() < 0.58
    if kind == "snow" then
        local diameter = isFarSnow and math.random(7, 13) / 100 or math.random(14, 24) / 100
        part.Shape = Enum.PartType.Ball
        part.Size = Vector3.new(diameter, diameter, diameter)
        part.Color = Color3.fromRGB(245, 250, 255)
        part.Transparency = isFarSnow and 0.22 or 0.08
    else
        part.Shape = Enum.PartType.Block
        part.Size = Vector3.new(0.045, math.random(12, 20) / 10, 0.045)
        part.Color = Color3.fromRGB(190, 195, 200)
        part.Transparency = 0.58
    end

    local x, z, y
    if kind == "snow" then
        local angle = math.random() * math.pi * 2
        local distance
        if isFarSnow then
            distance = math.random(95, 220)
            y = math.random(45, 135)
        else
            distance = math.sqrt(math.random()) * 105
            y = math.random(18, 105)
        end
        x = math.cos(angle) * distance
        z = math.sin(angle) * distance
    else
        local angle = math.random() * math.pi * 2
        local distance = math.sqrt(math.random()) * 95
        x = math.cos(angle) * distance
        z = math.sin(angle) * distance
        y = math.random(25, 90)
    end

    local position = center + Vector3.new(x, y, z)
    local rotation = math.random(-8, 8)
    part.CFrame = CFrame.new(position) * CFrame.Angles(math.rad(8), 0, math.rad(rotation))
    part.Parent = S.weatherFolder

    return {
        part = part,
        kind = kind,
        pos = position,
        speed = kind == "snow" and math.random(10, 16) or math.random(85, 125),
        drift = kind == "snow" and math.random(-5, 5) or math.random(-2, 2),
        phase = math.random() * 6.28,
        rotation = rotation
    }
end

local function setWeatherParticleCount(kind, amount)
    amount = math.max(0, math.floor(amount))
    if #S.weatherParticles > 0 and S.weatherParticles[1].kind ~= kind then
        clearWeatherParticles()
    end

    if amount == 0 then
        clearWeatherParticles()
        return
    end

    local currentCount = #S.weatherParticles
    if currentCount > amount then
        for i = currentCount, amount + 1, -1 do
            local particle = S.weatherParticles[i]
            if particle and particle.part then
                particle.part:Destroy()
            end
            S.weatherParticles[i] = nil
        end
    elseif currentCount < amount then
        local center = getWeatherCenter()
        S.weatherLastCenter = center
        for _ = currentCount + 1, amount do
            table.insert(S.weatherParticles, spawnSingleWeatherParticle(kind, center))
        end
    end
end

local function makeWeatherParticles(kind, amount)
    clearWeatherParticles()
    if amount <= 0 then return end
    setWeatherParticleCount(kind, amount)
end

local function restoreWeather()
    S.weatherMode = "ЯСНО"
    smoothTween(S.timeDarknessEffect, S.TI_MED, { Brightness = 0 })
    S.timeDarknessEffect.Enabled = S.weatherEnabled
    S.Lighting.ClockTime = S.weatherEnabled and S.selectedTimeClock or S.savedLighting.ClockTime
    clearWeatherParticles()
    S.weatherColor.Enabled = false
    setWeatherCelestialBodiesShown(true)
    smoothTween(S.Lighting, S.TI_MED, {
        Brightness = S.savedLighting.Brightness,
        Ambient = S.savedLighting.Ambient,
        OutdoorAmbient = S.savedLighting.OutdoorAmbient
    })
    applyGlobalFog()
    if S.weatherClouds and S.weatherClouds.Parent and S.savedClouds then
        pcall(function()
            smoothTween(S.weatherClouds, S.TI_MED, {
                Cover = S.savedClouds.Cover,
                Density = S.savedClouds.Density,
                Color = S.savedClouds.Color
            })
        end)
    end
end

S.fogLabel = nil
S.fogSliderBack = nil
S.particleSliderLabel = nil
S.particleSliderBack = nil
S.particleSliderFill = nil
S.particleSliderKnob = nil
S.updateFogSliderUI = nil
S.updateParticleSliderUI = nil
S.syncVisualCanvasSize = nil

local function setWeather(mode)
    S.selectedWeatherMode = mode
    S.weatherEnabled = true
    restoreWeather()
    S.weatherMode = mode
    applyTimeDarkness(S.selectedTimeClock)
    if S.weatherToggleButton then S.weatherToggleButton.Text = "ПОГОДА: ВКЛ" end
    if S.updateFogSliderUI then S.updateFogSliderUI() end
    if S.updateParticleSliderUI then S.updateParticleSliderUI() end

    if mode == "ЯСНО" then
        if S.weatherClouds then
            pcall(function()
                smoothTween(S.weatherClouds, S.TI_MED, {
                    Cover = 0.38,
                    Density = 0.48,
                    Color = Color3.fromRGB(235, 235, 232)
                })
            end)
        end
        S.weatherColor.Enabled = false
        setWeatherCelestialBodiesShown(true)
        applyGlobalFog()
        return
    end

    S.weatherColor.Enabled = true
    setWeatherCelestialBodiesShown(false)
    if S.weatherClouds then
        smoothTween(S.weatherClouds, S.TI_MED, {
            Cover = 0.85,
            Density = 0.8,
            Color = Color3.fromRGB(175, 175, 175)
        })
    end

    if mode == "ОБЛАЧНО" then
        smoothTween(S.Lighting, S.TI_MED, {
            Brightness = math.max(1, S.savedLighting.Brightness * 0.78),
            Ambient = Color3.fromRGB(115, 115, 115),
            OutdoorAmbient = Color3.fromRGB(140, 140, 140)
        })
        S.weatherColor.TintColor = Color3.fromRGB(195, 195, 195)
        S.weatherColor.Saturation = -0.28
        S.weatherColor.Contrast = -0.04
        applyGlobalFog()
    elseif mode == "ДОЖДЬ" then
        smoothTween(S.Lighting, S.TI_MED, {
            Brightness = math.max(1, S.savedLighting.Brightness * 0.62),
            Ambient = Color3.fromRGB(95, 95, 95),
            OutdoorAmbient = Color3.fromRGB(115, 115, 115)
        })
        S.weatherColor.TintColor = Color3.fromRGB(180, 180, 180)
        S.weatherColor.Saturation = -0.48
        S.weatherColor.Contrast = 0.02
        applyGlobalFog()
        makeWeatherParticles("rain", S.rainCount)
    elseif mode == "СНЕГ" then
        smoothTween(S.Lighting, S.TI_MED, {
            Brightness = math.max(1, S.savedLighting.Brightness * 0.78),
            Ambient = Color3.fromRGB(115, 115, 115),
            OutdoorAmbient = Color3.fromRGB(140, 140, 140)
        })
        S.weatherColor.TintColor = Color3.fromRGB(185, 185, 185)
        S.weatherColor.Saturation = -0.42
        S.weatherColor.Contrast = -0.03
        if S.weatherClouds then
            smoothTween(S.weatherClouds, S.TI_MED, {
                Cover = 0.97,
                Density = 0.92,
                Color = Color3.fromRGB(165, 165, 165)
            })
        end
        applyGlobalFog()
        makeWeatherParticles("snow", S.snowCount)
    end
end

S.weatherButtons = {}
local function weatherButton(text, x, y, w, mode)
    local b = Instance.new("TextButton", S.visualContent)
    b.Size = UDim2.new(0, w, 0, 30)
    b.Position = UDim2.new(0, x, 0, y)
    styleCustomButton(b, text)
    table.insert(S.weatherButtons, b)
    b:SetAttribute("WeatherMode", mode)
    b.MouseButton1Click:Connect(function()
        setWeather(mode)
        for _, other in ipairs(S.weatherButtons) do
            smoothTween(other, S.TI_FAST, {
                BackgroundColor3 = (other == b) and Color3.fromRGB(48, 32, 68) or Color3.fromRGB(30, 26, 40)
            })
        end
    end)
    return b
end
weatherButton("ЯСНО", 15, 242, 100, "ЯСНО")
weatherButton("ОБЛАЧНО", 121, 242, 100, "ОБЛАЧНО")
weatherButton("СНЕГ", 227, 242, 100, "СНЕГ")
weatherButton("ДОЖДЬ", 333, 242, 102, "ДОЖДЬ")

S.weatherToggleButton = Instance.new("TextButton", S.visualContent)
S.weatherToggleButton.Size = UDim2.new(0, 132, 0, 25)
S.weatherToggleButton.Position = UDim2.new(0, 303, 0, 206)
styleCustomButton(S.weatherToggleButton, "ПОГОДА: ВКЛ")
S.weatherToggleButton.MouseButton1Click:Connect(function()
    if S.weatherEnabled then
        if S.weatherMode ~= "ЯСНО" then S.selectedWeatherMode = S.weatherMode end
        S.weatherEnabled = false
        restoreWeather()
        S.weatherToggleButton.Text = "ПОГОДА: ВЫКЛ"
        for _, other in ipairs(S.weatherButtons) do
            smoothTween(other, S.TI_FAST, { BackgroundColor3 = Color3.fromRGB(30, 26, 40) })
        end
        if S.updateFogSliderUI then S.updateFogSliderUI() end
        if S.updateParticleSliderUI then S.updateParticleSliderUI() end
    else
        S.weatherEnabled = true
        S.weatherToggleButton.Text = "ПОГОДА: ВКЛ"
        setWeather(S.selectedWeatherMode)
        for _, other in ipairs(S.weatherButtons) do
            local active = (other:GetAttribute("WeatherMode") == S.selectedWeatherMode)
            smoothTween(other, S.TI_FAST, {
                BackgroundColor3 = active and Color3.fromRGB(48, 32, 68) or Color3.fromRGB(30, 26, 40)
            })
        end
    end
end)

-- Ползунок игрового времени: 0–1439 минут (00:00–23:59).
S.timeOfDayLabel = lbl("ВРЕМЯ СУТОК: " .. string.format("%02d:%02d", math.floor(S.Lighting.ClockTime), math.floor((S.Lighting.ClockTime % 1) * 60)), UDim2.new(0, 420, 0, 20), UDim2.new(0, 15, 0, 284), S.visualContent, Enum.Font.GothamBold)
S.timeOfDayLabel.TextXAlignment = Enum.TextXAlignment.Left
S.timeOfDayLabel.TextColor3 = Color3.fromRGB(140, 130, 160)
S.timeSliderBack = Instance.new("Frame", S.visualContent)
S.timeSliderBack.Size = UDim2.new(0, 330, 0, 8)
S.timeSliderBack.Position = UDim2.new(0, 15, 0, 318)
S.timeSliderBack.BackgroundColor3 = Color3.fromRGB(35, 30, 45)
S.timeSliderBack.BorderSizePixel = 0
S.timeSliderBack.Active = true
Instance.new("UICorner", S.timeSliderBack).CornerRadius = UDim.new(0.5, 0)
S.timeSliderFill = Instance.new("Frame", S.timeSliderBack)
S.timeSliderFill.Size = UDim2.new(math.clamp(S.Lighting.ClockTime / 24, 0, 1), 0, 1, 0)
S.timeSliderFill.BackgroundColor3 = Color3.fromRGB(138, 43, 226)
S.timeSliderFill.BorderSizePixel = 0
Instance.new("UICorner", S.timeSliderFill).CornerRadius = UDim.new(0.5, 0)
S.timeSliderKnob = Instance.new("TextButton", S.timeSliderBack)
S.timeSliderKnob.Size = UDim2.new(0, 16, 0, 16)
S.timeSliderKnob.AnchorPoint = Vector2.new(0.5, 0.5)
S.timeSliderKnob.Position = UDim2.new(math.clamp(S.Lighting.ClockTime / 24, 0, 1), 0, 0.5, 0)
S.timeSliderKnob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
S.timeSliderKnob.Text = ""
S.timeSliderKnob.AutoButtonColor = false
Instance.new("UICorner", S.timeSliderKnob).CornerRadius = UDim.new(0.5, 0)
S.timeKnobStroke = Instance.new("UIStroke", S.timeSliderKnob)
S.timeKnobStroke.Thickness = 1.5
table.insert(S.strokeRegistry, S.timeKnobStroke)

S.resetTimeButton = Instance.new("TextButton", S.visualContent)
S.resetTimeButton.Name = "ResetTimeButton"
S.resetTimeButton.Size = UDim2.new(0, 82, 0, 28)
S.resetTimeButton.Position = UDim2.new(0, 353, 0, 308)
S.resetTimeButton.BackgroundColor3 = Color3.fromRGB(30, 26, 40)
S.resetTimeButton.BorderSizePixel = 0
S.resetTimeButton.Font = Enum.Font.GothamBold
S.resetTimeButton.Text = "СБРОС"
S.resetTimeButton.TextSize = 11
S.resetTimeButton.TextColor3 = Color3.fromRGB(255, 255, 255)
S.resetTimeButton.AutoButtonColor = true
Instance.new("UICorner", S.resetTimeButton).CornerRadius = UDim.new(0, 6)
S.resetTimeStroke = Instance.new("UIStroke", S.resetTimeButton)
S.resetTimeStroke.Thickness = 1.2
table.insert(S.strokeRegistry, S.resetTimeStroke)
attachButtonHover(S.resetTimeButton, Color3.fromRGB(30, 26, 40), Color3.fromRGB(42, 35, 58))

S.timeSliderDragging = false
applyTimeDarkness(S.Lighting.ClockTime)
local function setTimeSliderVisual(normalized, instant)
    local ti = instant and TweenInfo.new(0) or S.TI_FAST
    smoothTween(S.timeSliderKnob, ti, { Position = UDim2.new(normalized, 0, 0.5, 0) })
    smoothTween(S.timeSliderFill, ti, { Size = UDim2.new(normalized, 0, 1, 0) })
end
local function updateTimeSlider(input, instant)
    local width = math.max(1, S.timeSliderBack.AbsoluteSize.X)
    local percent = math.clamp((input.Position.X - S.timeSliderBack.AbsolutePosition.X) / width, 0, 1)
    local totalMinutes = math.clamp(math.floor(percent * 1439 + 0.5), 0, 1439)
    local hours = math.floor(totalMinutes / 60)
    local minutes = totalMinutes % 60
    local clockTime = hours + minutes / 60
    S.selectedTimeClock = clockTime
    if S.weatherEnabled then
        applyTimeDarkness(clockTime)
    end
    local normalized = totalMinutes / 1439
    setTimeSliderVisual(normalized, instant)
    S.timeOfDayLabel.Text = string.format("ВРЕМЯ СУТОК: %02d:%02d", hours, minutes)
end
S.resetTimeButton.MouseButton1Click:Connect(function()
    local clockTime = S.savedLighting.ClockTime
    local totalMinutes = math.clamp(math.floor(clockTime * 60 + 0.5), 0, 1439)
    local hours = math.floor(totalMinutes / 60)
    local minutes = totalMinutes % 60
    local normalized = totalMinutes / 1439
    S.selectedTimeClock = clockTime
    if S.weatherEnabled then
        applyTimeDarkness(clockTime)
    end
    setTimeSliderVisual(normalized, false)
    S.timeOfDayLabel.Text = string.format("ВРЕМЯ СУТОК: %02d:%02d", hours, minutes)
end)
S.timeSliderBack.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        S.timeSliderDragging = true
        updateTimeSlider(input, true)
    end
end)
S.timeSliderKnob.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        S.timeSliderDragging = true
    end
end)
S.U.InputChanged:Connect(function(input)
    if S.timeSliderDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        updateTimeSlider(input, true)
    end
end)
S.U.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        S.timeSliderDragging = false
    end
end)

-- Ползунок туманности: внутренне 1–100% (значение 1 отображается как 0%, но работает как 1%),
-- плавно выезжает/скрывается при включении/выключении кнопки ПОГОДА.
S.fogPercent = math.clamp(S.fogPercent, S.fogMinPercent, S.fogMaxPercent)
S.initialFogRatio = (S.fogPercent - S.fogMinPercent) / (S.fogMaxPercent - S.fogMinPercent)
S.fogLabel = lbl("ТУМАННОСТЬ: " .. formatFogDisplayPercent(S.fogPercent), UDim2.new(0, 420, 0, 20), UDim2.new(0, 15, 0, 347), S.visualContent, Enum.Font.GothamBold)
S.fogLabel.TextXAlignment = Enum.TextXAlignment.Left
S.fogLabel.TextColor3 = Color3.fromRGB(140, 130, 160)

S.fogSliderBack = Instance.new("Frame", S.visualContent)
S.fogSliderBack.ZIndex = 1
S.fogSliderBack.Size = UDim2.new(0, 420, 0, 8)
S.fogSliderBack.Position = UDim2.new(0, 15, 0, 377)
S.fogSliderBack.BackgroundColor3 = Color3.fromRGB(35, 30, 45)
S.fogSliderBack.BorderSizePixel = 0
S.fogSliderBack.Active = true
Instance.new("UICorner", S.fogSliderBack).CornerRadius = UDim.new(0.5, 0)

S.fogSliderFill = Instance.new("Frame", S.fogSliderBack)
S.fogSliderFill.ZIndex = 2
S.fogSliderFill.Size = UDim2.new(S.initialFogRatio, 0, 1, 0)
S.fogSliderFill.BackgroundColor3 = Color3.fromRGB(138, 43, 226)
S.fogSliderFill.BorderSizePixel = 0
Instance.new("UICorner", S.fogSliderFill).CornerRadius = UDim.new(0.5, 0)

S.fogSliderKnob = Instance.new("TextButton", S.fogSliderBack)
S.fogSliderKnob.ZIndex = 3
S.fogSliderKnob.Size = UDim2.new(0, 16, 0, 16)
S.fogSliderKnob.AnchorPoint = Vector2.new(0.5, 0.5)
S.fogSliderKnob.Position = UDim2.new(S.initialFogRatio, 0, 0.5, 0)
S.fogSliderKnob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
S.fogSliderKnob.Text = ""
S.fogSliderKnob.AutoButtonColor = false
Instance.new("UICorner", S.fogSliderKnob).CornerRadius = UDim.new(0.5, 0)
S.fogKnobStroke = Instance.new("UIStroke", S.fogSliderKnob)
S.fogKnobStroke.Thickness = 1.5
table.insert(S.strokeRegistry, S.fogKnobStroke)

-- Контекстный ползунок частиц: плавно выезжает/скрывается при включении СНЕГ или ДОЖДЬ (10–1500, шаг 10).
S.particleMinCount, S.particleMaxCount, S.particleStep = 10, 1500, 10
S.particleSliderLabel = lbl("КОЛ-ВО СНЕЖИНОК: " .. tostring(S.snowCount), UDim2.new(0, 420, 0, 20), UDim2.new(0, 15, 0, 404), S.visualContent, Enum.Font.GothamBold)
S.particleSliderLabel.TextXAlignment = Enum.TextXAlignment.Left
S.particleSliderLabel.TextColor3 = Color3.fromRGB(140, 130, 160)
S.particleSliderLabel.Visible = false
S.particleSliderLabel.TextTransparency = 1

S.particleSliderBack = Instance.new("Frame", S.visualContent)
S.particleSliderBack.ZIndex = 1
S.particleSliderBack.Size = UDim2.new(0, 420, 0, 8)
S.particleSliderBack.Position = UDim2.new(0, 15, 0, 434)
S.particleSliderBack.BackgroundColor3 = Color3.fromRGB(35, 30, 45)
S.particleSliderBack.BorderSizePixel = 0
S.particleSliderBack.Active = true
S.particleSliderBack.Visible = false
Instance.new("UICorner", S.particleSliderBack).CornerRadius = UDim.new(0.5, 0)

S.particleSliderFill = Instance.new("Frame", S.particleSliderBack)
S.particleSliderFill.ZIndex = 2
S.particleSliderFill.Size = UDim2.new(0, 0, 1, 0)
S.particleSliderFill.BackgroundColor3 = Color3.fromRGB(138, 43, 226)
S.particleSliderFill.BorderSizePixel = 0
Instance.new("UICorner", S.particleSliderFill).CornerRadius = UDim.new(0.5, 0)

S.particleSliderKnob = Instance.new("TextButton", S.particleSliderBack)
S.particleSliderKnob.ZIndex = 3
S.particleSliderKnob.Size = UDim2.new(0, 16, 0, 16)
S.particleSliderKnob.AnchorPoint = Vector2.new(0.5, 0.5)
S.particleSliderKnob.Position = UDim2.new(0, 0, 0.5, 0)
S.particleSliderKnob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
S.particleSliderKnob.Text = ""
S.particleSliderKnob.AutoButtonColor = false
Instance.new("UICorner", S.particleSliderKnob).CornerRadius = UDim.new(0.5, 0)
S.particleKnobStroke = Instance.new("UIStroke", S.particleSliderKnob)
S.particleKnobStroke.Thickness = 1.5
table.insert(S.strokeRegistry, S.particleKnobStroke)

S.fogAnimToken = 0
S.particleAnimToken = 0

local function animateSliderSlideIn(labelObj, barObj, targetLabelPos, targetBarPos, tokenGetter)
    local token = tokenGetter()
    labelObj.Visible = true
    barObj.Visible = true
    barObj.Size = UDim2.new(0, 420, 0, 8)
    labelObj.Position = UDim2.new(targetLabelPos.X.Scale, targetLabelPos.X.Offset - 18, targetLabelPos.Y.Scale, targetLabelPos.Y.Offset + 6)
    labelObj.TextTransparency = 1
    barObj.Position = UDim2.new(targetBarPos.X.Scale, targetBarPos.X.Offset - 18, targetBarPos.Y.Scale, targetBarPos.Y.Offset + 6)
    barObj.BackgroundTransparency = 1

    for _, child in ipairs(barObj:GetDescendants()) do
        if child:IsA("GuiObject") then
            if child == S.particleSliderFill or child == S.fogSliderFill then
                child.ZIndex = math.max(barObj.ZIndex + 1, 2)
            elseif child == S.particleSliderKnob or child == S.fogSliderKnob then
                child.ZIndex = math.max(barObj.ZIndex + 2, 3)
            end
            child.BackgroundTransparency = 0
            smoothTween(child, S.TI_SLIDE, { BackgroundTransparency = 0 })
        elseif child:IsA("UIStroke") then
            child.Transparency = 0
            smoothTween(child, S.TI_SLIDE, { Transparency = 0 })
        end
    end

    smoothTween(labelObj, S.TI_SLIDE, {
        Position = targetLabelPos,
        TextTransparency = 0
    })
    smoothTween(barObj, S.TI_SLIDE, {
        Position = targetBarPos,
        BackgroundTransparency = 0
    })
    return token
end

local function animateSliderSlideOut(labelObj, barObj, baseLabelPos, baseBarPos, tokenGetter)
    local token = tokenGetter()
    smoothTween(labelObj, S.TI_FAST, {
        Position = UDim2.new(baseLabelPos.X.Scale, baseLabelPos.X.Offset - 14, baseLabelPos.Y.Scale, baseLabelPos.Y.Offset + 6),
        TextTransparency = 1
    })
    local tBar = smoothTween(barObj, S.TI_FAST, {
        Position = UDim2.new(baseBarPos.X.Scale, baseBarPos.X.Offset - 14, baseBarPos.Y.Scale, baseBarPos.Y.Offset + 6),
        BackgroundTransparency = 1
    })
    task.delay(0.16, function()
        if tokenGetter() == token then
            labelObj.Visible = false
            barObj.Visible = false
            barObj.Position = baseBarPos
            labelObj.Position = baseLabelPos
        end
    end)
    return tBar
end

local function getEspPanelHeight()
    if not S.espPlayerMenuOpen then return 0 end
    local totalRows = 1 + #S.P:GetPlayers()
    return math.clamp(totalRows * 28 + 10, 42, 136)
end

S.layoutVisualSections = function(instant)
    local ti = instant and TweenInfo.new(0) or S.TI_FAST
    local panelH = getEspPanelHeight()
    local gapAfterEsp = S.espPlayerMenuOpen and (panelH + 10) or 6

    local transpLblY = 66 + gapAfterEsp
    local transpBarY = transpLblY + 26
    local fovBtnY = transpBarY + 22
    local fovLblY = fovBtnY + 45
    local fovBarY = fovLblY + 26
    local weatherSecY = fovBarY + 22
    local weatherTglY = weatherSecY - 1
    local weatherBtnsY = weatherSecY + 32
    local timeLblY = weatherBtnsY + 42
    local timeBarY = timeLblY + 34
    local timeBtnY = timeBarY - 10
    local fogLblY = timeBarY + 29
    local fogBarY = fogLblY + 30
    local partLblY = fogBarY + 27
    local partBarY = partLblY + 30

    if S.espPlayerPanel then
        S.espPlayerPanel.Position = UDim2.new(0, 15, 0, 65)
        if S.espPlayerMenuOpen then
            S.espPlayerPanel.Visible = true
            smoothTween(S.espPlayerPanel, ti, { Size = UDim2.new(0, 420, 0, panelH), BackgroundTransparency = 0 })
            smoothTween(S.espPanelStroke, ti, { Transparency = 0.25 })
        else
            smoothTween(S.espPlayerPanel, ti, { Size = UDim2.new(0, 420, 0, 0), BackgroundTransparency = 1 })
            smoothTween(S.espPanelStroke, ti, { Transparency = 1 })
            task.delay(0.15, function()
                if not S.espPlayerMenuOpen and S.espPlayerPanel then
                    S.espPlayerPanel.Visible = false
                end
            end)
        end
    end

    if S.espTranspLabel then smoothTween(S.espTranspLabel, ti, { Position = UDim2.new(0, 15, 0, transpLblY) }) end
    if S.espTranspSliderBack then smoothTween(S.espTranspSliderBack, ti, { Position = UDim2.new(0, 15, 0, transpBarY) }) end
    if S.fovTglBtn then smoothTween(S.fovTglBtn, ti, { Position = UDim2.new(0, 15, 0, fovBtnY) }) end
    if S.fovLabel then smoothTween(S.fovLabel, ti, { Position = UDim2.new(0, 15, 0, fovLblY) }) end
    if S.sliderBack then smoothTween(S.sliderBack, ti, { Position = UDim2.new(0, 15, 0, fovBarY) }) end
    if S.weatherSectionLabel then smoothTween(S.weatherSectionLabel, ti, { Position = UDim2.new(0, 10, 0, weatherSecY) }) end
    if S.weatherToggleButton then smoothTween(S.weatherToggleButton, ti, { Position = UDim2.new(0, 303, 0, weatherTglY) }) end
    for _, b in ipairs(S.weatherButtons) do
        smoothTween(b, ti, { Position = UDim2.new(b.Position.X.Scale, b.Position.X.Offset, 0, weatherBtnsY) })
    end
    if S.timeOfDayLabel then smoothTween(S.timeOfDayLabel, ti, { Position = UDim2.new(0, 15, 0, timeLblY) }) end
    if S.timeSliderBack then smoothTween(S.timeSliderBack, ti, { Position = UDim2.new(0, 15, 0, timeBarY) }) end
    if S.resetTimeButton then smoothTween(S.resetTimeButton, ti, { Position = UDim2.new(0, 353, 0, timeBtnY) }) end

    S._fogTargetLabelPos = UDim2.new(0, 15, 0, fogLblY)
    S._fogTargetBarPos = UDim2.new(0, 15, 0, fogBarY)
    S._partTargetLabelPos = UDim2.new(0, 15, 0, partLblY)
    S._partTargetBarPos = UDim2.new(0, 15, 0, partBarY)

    if S.fogLabel and S.fogLabel.Visible then
        smoothTween(S.fogLabel, ti, { Position = S._fogTargetLabelPos })
    end
    if S.fogSliderBack and S.fogSliderBack.Visible then
        smoothTween(S.fogSliderBack, ti, { Position = S._fogTargetBarPos })
    end
    if S.particleSliderLabel and S.particleSliderLabel.Visible then
        smoothTween(S.particleSliderLabel, ti, { Position = S._partTargetLabelPos })
    end
    if S.particleSliderBack and S.particleSliderBack.Visible then
        smoothTween(S.particleSliderBack, ti, { Position = S._partTargetBarPos })
    end

    if S.syncVisualCanvasSize then
        S.syncVisualCanvasSize()
    end
end

S.syncVisualCanvasSize = function()
    local showFog = S.weatherEnabled == true
    local showParticles = S.weatherEnabled and (S.weatherMode == "СНЕГ" or S.weatherMode == "ДОЖДЬ")
    local panelH = getEspPanelHeight()
    local gapAfterEsp = S.espPlayerMenuOpen and (panelH + 10) or 6

    local transpLblY = 66 + gapAfterEsp
    local transpBarY = transpLblY + 26
    local fovBtnY = transpBarY + 22
    local fovLblY = fovBtnY + 45
    local fovBarY = fovLblY + 26
    local weatherSecY = fovBarY + 22
    local weatherBtnsY = weatherSecY + 32
    local timeLblY = weatherBtnsY + 42
    local timeBarY = timeLblY + 34
    local fogLblY = timeBarY + 29
    local fogBarY = fogLblY + 30
    local partLblY = fogBarY + 27
    local partBarY = partLblY + 30

    local bottomY = timeBarY + 24
    if showFog then
        bottomY = math.max(bottomY, fogBarY + 24)
    end
    if showParticles then
        bottomY = math.max(bottomY, partBarY + 24)
    end

    local targetHeight = bottomY + 28
    S.visualContent.CanvasSize = UDim2.new(0, 0, 0, targetHeight)
end

S.updateFogSliderUI = function()
    S.fogAnimToken = S.fogAnimToken + 1
    local showFogSlider = S.weatherEnabled == true
    local lblPos = S._fogTargetLabelPos or UDim2.new(0, 15, 0, 347)
    local barPos = S._fogTargetBarPos or UDim2.new(0, 15, 0, 377)
    if showFogSlider then
        S.fogLabel.Text = "ТУМАННОСТЬ: " .. formatFogDisplayPercent(S.fogPercent)
        animateSliderSlideIn(
            S.fogLabel,
            S.fogSliderBack,
            lblPos,
            barPos,
            function() return S.fogAnimToken end
        )
    else
        animateSliderSlideOut(
            S.fogLabel,
            S.fogSliderBack,
            lblPos,
            barPos,
            function() return S.fogAnimToken end
        )
    end
    S.syncVisualCanvasSize()
end

S.updateParticleSliderUI = function()
    S.particleAnimToken = S.particleAnimToken + 1
    local showSlider = S.weatherEnabled and (S.weatherMode == "СНЕГ" or S.weatherMode == "ДОЖДЬ")
    local lblPos = S._partTargetLabelPos or UDim2.new(0, 15, 0, 404)
    local barPos = S._partTargetBarPos or UDim2.new(0, 15, 0, 434)
    if showSlider then
        local isSnow = (S.weatherMode == "СНЕГ")
        local currentCount = isSnow and S.snowCount or S.rainCount
        local normalized = math.clamp((currentCount - S.particleMinCount) / (S.particleMaxCount - S.particleMinCount), 0, 1)
        S.particleSliderKnob.Position = UDim2.new(normalized, 0, 0.5, 0)
        S.particleSliderFill.Size = UDim2.new(normalized, 0, 1, 0)
        S.particleSliderLabel.Text = (isSnow and "КОЛ-ВО СНЕЖИНОК: " or "КОЛ-ВО КАПЕЛЬ ДОЖДЯ: ") .. tostring(currentCount)

        animateSliderSlideIn(
            S.particleSliderLabel,
            S.particleSliderBack,
            lblPos,
            barPos,
            function() return S.particleAnimToken end
        )
    else
        animateSliderSlideOut(
            S.particleSliderLabel,
            S.particleSliderBack,
            lblPos,
            barPos,
            function() return S.particleAnimToken end
        )
    end
    S.syncVisualCanvasSize()
end

S.fogSliderDragging = false
local function updateFogSlider(input)
    if not S.weatherEnabled then return end
    local width = math.max(1, S.fogSliderBack.AbsoluteSize.X)
    local percent = math.clamp((input.Position.X - S.fogSliderBack.AbsolutePosition.X) / width, 0, 1)
    local rawFog = S.fogMinPercent + percent * (S.fogMaxPercent - S.fogMinPercent)
    S.fogPercent = math.clamp(math.floor(rawFog + 0.5), S.fogMinPercent, S.fogMaxPercent)
    local normalized = (S.fogPercent - S.fogMinPercent) / (S.fogMaxPercent - S.fogMinPercent)
    S.fogSliderKnob.Position = UDim2.new(normalized, 0, 0.5, 0)
    S.fogSliderFill.Size = UDim2.new(normalized, 0, 1, 0)
    S.fogLabel.Text = "ТУМАННОСТЬ: " .. formatFogDisplayPercent(S.fogPercent)
    applyGlobalFog()
end

S.fogSliderBack.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        S.fogSliderDragging = true
        updateFogSlider(input)
    end
end)
S.fogSliderKnob.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        S.fogSliderDragging = true
    end
end)
S.U.InputChanged:Connect(function(input)
    if S.fogSliderDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        updateFogSlider(input)
    end
end)
S.U.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        S.fogSliderDragging = false
    end
end)

S.particleSliderDragging = false
local function updateParticleSlider(input)
    if not S.weatherEnabled or (S.weatherMode ~= "СНЕГ" and S.weatherMode ~= "ДОЖДЬ") then return end
    local width = math.max(1, S.particleSliderBack.AbsoluteSize.X)
    local percent = math.clamp((input.Position.X - S.particleSliderBack.AbsolutePosition.X) / width, 0, 1)
    local rawVal = S.particleMinCount + percent * (S.particleMaxCount - S.particleMinCount)
    local snapped = math.floor((rawVal / S.particleStep) + 0.5) * S.particleStep
    local newCount = math.clamp(snapped, S.particleMinCount, S.particleMaxCount)
    local normalized = (newCount - S.particleMinCount) / (S.particleMaxCount - S.particleMinCount)

    S.particleSliderKnob.Position = UDim2.new(normalized, 0, 0.5, 0)
    S.particleSliderFill.Size = UDim2.new(normalized, 0, 1, 0)

    if S.weatherMode == "СНЕГ" then
        S.particleSliderLabel.Text = "КОЛ-ВО СНЕЖИНОК: " .. tostring(newCount)
        if newCount ~= S.snowCount then
            S.snowCount = newCount
            setWeatherParticleCount("snow", S.snowCount)
        end
    elseif S.weatherMode == "ДОЖДЬ" then
        S.particleSliderLabel.Text = "КОЛ-ВО КАПЕЛЬ ДОЖДЯ: " .. tostring(newCount)
        if newCount ~= S.rainCount then
            S.rainCount = newCount
            setWeatherParticleCount("rain", S.rainCount)
        end
    end
end

S.particleSliderBack.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        S.particleSliderDragging = true
        updateParticleSlider(input)
    end
end)
S.particleSliderKnob.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        S.particleSliderDragging = true
    end
end)
S.U.InputChanged:Connect(function(input)
    if S.particleSliderDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        updateParticleSlider(input)
    end
end)
S.U.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        S.particleSliderDragging = false
    end
end)

applyGlobalFog()
S.updateFogSliderUI()
S.updateParticleSliderUI()

S.weatherPartsBatch = safeCreateArray(1500)
S.weatherCFramesBatch = safeCreateArray(1500)
S.weatherConn = S.R.RenderStepped:Connect(function(dt)
    local count = #S.weatherParticles
    if count == 0 or not S.weatherEnabled then return end

    local frameDt = math.min(dt, 0.1)
    local center = getWeatherCenter()
    S.weatherLastCenter = center

    local batchIndex = 0
    for i = 1, count do
        local particle = S.weatherParticles[i]
        local part = particle.part
        if part and part.Parent then
            local phase = particle.phase + frameDt
            particle.phase = phase
            local current = particle.pos or part.Position

            local isSnow = particle.kind == "snow"
            local driftX = particle.drift + math.sin(phase) * (isSnow and 1.8 or 0.35)
            local nextPosition = Vector3.new(
                current.X + driftX * frameDt,
                current.Y - particle.speed * frameDt,
                current.Z + math.cos(phase) * (isSnow and 1.0 or 0.15) * frameDt
            )

            if isSnow then
                local dx = nextPosition.X - center.X
                local dy = nextPosition.Y - center.Y
                local dz = nextPosition.Z - center.Z
                if dy < -12 or dy > 145 or (dx * dx + dz * dz) > 60025 then
                    local angle = math.random() * math.pi * 2
                    local distance
                    local height
                    if math.random() < 0.58 then
                        distance = math.random(95, 220)
                        height = math.random(45, 135)
                    else
                        distance = math.random(15, 105)
                        height = math.random(20, 105)
                    end
                    nextPosition = Vector3.new(
                        center.X + math.cos(angle) * distance,
                        center.Y + height,
                        center.Z + math.sin(angle) * distance
                    )
                end
            else
                local dx = nextPosition.X - center.X
                local dy = nextPosition.Y - center.Y
                local dz = nextPosition.Z - center.Z
                if dy < -12 or (dx * dx + dz * dz) > 12100 then
                    local angle = math.random() * math.pi * 2
                    local distance = math.sqrt(math.random()) * 95
                    nextPosition = Vector3.new(
                        center.X + math.cos(angle) * distance,
                        center.Y + math.random(35, 90),
                        center.Z + math.sin(angle) * distance
                    )
                end
            end

            particle.pos = nextPosition
            batchIndex = batchIndex + 1
            S.weatherPartsBatch[batchIndex] = part
            S.weatherCFramesBatch[batchIndex] = CFrame.new(nextPosition) * CFrame.Angles(math.rad(8), 0, math.rad(particle.rotation))
        end
    end

    for i = batchIndex + 1, #S.weatherPartsBatch do
        S.weatherPartsBatch[i] = nil
        S.weatherCFramesBatch[i] = nil
    end

    if batchIndex > 0 then
        pcall(function() workspace:BulkMoveTo(S.weatherPartsBatch, S.weatherCFramesBatch, Enum.BulkMoveMode.FireCFrameChanged) end)
    end
end)

S.logoFrame = Instance.new("TextButton", S.mainBar)
S.logoFrame.Size = UDim2.new(0, 26, 0, 26)
S.logoFrame.Position = UDim2.new(0, 8, 0.5, -13)
S.logoFrame.BackgroundColor3 = Color3.fromRGB(24, 20, 32)
S.logoFrame.Text = ""
S.logoFrame.AutoButtonColor = false
S.logoFrame.Active = true
S.logoFrame.ZIndex = 11
Instance.new("UICorner", S.logoFrame).CornerRadius = UDim.new(1, 0)
S.logoStroke = Instance.new("UIStroke", S.logoFrame)
S.logoStroke.Thickness = 1.2
table.insert(S.strokeRegistry, S.logoStroke)
attachButtonHover(S.logoFrame, Color3.fromRGB(24, 20, 32), Color3.fromRGB(36, 30, 48))

S.logoText = Instance.new("TextLabel", S.logoFrame)
S.logoText.ZIndex = 12
S.logoText.Active = false
S.logoText.Size = UDim2.new(1, 0, 1, 0)
S.logoText.BackgroundTransparency = 1
S.logoText.Font = Enum.Font.GothamBold
S.logoText.TextSize = 9
S.logoText.TextColor3 = Color3.fromRGB(255, 255, 255)
S.logoText.Text = "YnSc"

S.hudDragMoved = false

local function startHudDrag(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        S.hudDragging = true
        S.hudDragMoved = false
        S.hudDragStart = Vector2.new(input.Position.X, input.Position.Y)
        local parentPos = S.sgHud.AbsolutePosition
        S.hudStartPosition = S.mainBar.AbsolutePosition - parentPos
    end
end

S.mainBar.InputBegan:Connect(startHudDrag)
S.logoFrame.InputBegan:Connect(startHudDrag)

S.U.InputChanged:Connect(function(input)
    if not S.hudDragging then return end
    if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
        if not S.hudDragStart or not S.hudStartPosition then return end
        local curPos = Vector2.new(input.Position.X, input.Position.Y)
        local delta = curPos - S.hudDragStart
        if delta.Magnitude > 4 then
            S.hudDragMoved = true
        end
        local hudSize = S.mainBar.AbsoluteSize
        local containerSize = S.sgHud.AbsoluteSize
        local targetX = S.hudStartPosition.X + delta.X
        local targetY = S.hudStartPosition.Y + delta.Y

        local maxX = math.max(0, containerSize.X - hudSize.X)
        local maxY = math.max(0, containerSize.Y - hudSize.Y)

        targetX = math.clamp(targetX, 0, maxX)
        targetY = math.clamp(targetY, 0, maxY)

        S.mainBar.Position = UDim2.fromOffset(math.round(targetX), math.round(targetY))
    end
end)

S.U.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        S.hudDragging = false
        S.hudDragStart = nil
        S.hudStartPosition = nil
    end
end)

local function createSegment(text, sizeX, posX, iconText, iconColor, withDot)
    local f = Instance.new("Frame", S.mainBar)
    f.Size = UDim2.new(0, sizeX, 1, 0)
    f.Position = UDim2.new(0, posX, 0, 0)
    f.BackgroundTransparency = 1
    f.Active = false

    local textOffsetX = 4
    if iconText then
        local ico = Instance.new("TextLabel", f)
        ico.Size = UDim2.new(0, 14, 1, 0)
        ico.Position = UDim2.new(0, 2, 0, 0)
        ico.BackgroundTransparency = 1
        ico.Font = Enum.Font.GothamBold
        ico.TextSize = 12
        ico.TextColor3 = iconColor or Color3.fromRGB(140, 120, 255)
        ico.Text = iconText
        ico.TextXAlignment = Enum.TextXAlignment.Center
        ico.TextYAlignment = Enum.TextYAlignment.Center
        textOffsetX = 19
    end

    local dotWidth = withDot and 10 or 2
    local textObject = Instance.new("TextLabel", f)
    textObject.Size = UDim2.new(1, -(textOffsetX + dotWidth), 1, 0)
    textObject.Position = UDim2.new(0, textOffsetX, 0, 0)
    textObject.BackgroundTransparency = 1
    textObject.Font = Enum.Font.GothamBold
    textObject.TextSize = 13
    textObject.TextColor3 = Color3.fromRGB(240, 240, 240)
    textObject.Text = text
    textObject.TextXAlignment = Enum.TextXAlignment.Left
    textObject.TextYAlignment = Enum.TextYAlignment.Center
    textObject.TextTruncate = Enum.TextTruncate.AtEnd

    if withDot then
        local dot = Instance.new("TextLabel", f)
        dot.Size = UDim2.new(0, 10, 1, 0)
        dot.Position = UDim2.new(1, -10, 0, -1)
        dot.BackgroundTransparency = 1
        dot.Font = Enum.Font.GothamBold
        dot.TextSize = 14
        dot.TextColor3 = Color3.fromRGB(60, 55, 75)
        dot.Text = "·"
        dot.TextXAlignment = Enum.TextXAlignment.Center
        dot.TextYAlignment = Enum.TextYAlignment.Center
    end
    return textObject, f
end
S.lblPlayer = createSegment(S.playerName, 124, 75, "■", Color3.fromRGB(165, 110, 255), true)
S.lblFps, S.fFrame = createSegment("000 FPS", 92, 202, "▲", Color3.fromRGB(255, 180, 50), true)
S.lblPing, S.pFrame = createSegment("00 MS", 96, 297, "↔", Color3.fromRGB(80, 160, 255), false)

S.guiCapturedTransparencies = setmetatable({}, {__mode = "k"})
S.tabCapturedTransparencies = setmetatable({}, {__mode = "k"})

local function isHiddenContextualSliderObj(obj)
    if not obj then return false end
    local showFog = S.weatherEnabled == true
    local showParticles = S.weatherEnabled and (S.weatherMode == "СНЕГ" or S.weatherMode == "ДОЖДЬ")
    if not showFog and (obj == S.fogLabel or obj == S.fogSliderBack or (S.fogSliderBack and obj:IsDescendantOf(S.fogSliderBack))) then
        return true
    end
    if not showParticles and (obj == S.particleSliderLabel or obj == S.particleSliderBack or (S.particleSliderBack and obj:IsDescendantOf(S.particleSliderBack))) then
        return true
    end
    return false
end

local function enforceContextualSlidersVisibility()
    local showFog = S.weatherEnabled == true
    local showParticles = S.weatherEnabled and (S.weatherMode == "СНЕГ" or S.weatherMode == "ДОЖДЬ")

    if S.fogLabel and S.fogSliderBack then
        S.fogLabel.Visible = showFog
        S.fogSliderBack.Visible = showFog
        if showFog then
            S.fogLabel.TextTransparency = 0
            S.fogSliderBack.BackgroundTransparency = 0
            if S.fogSliderFill then S.fogSliderFill.BackgroundTransparency = 0 end
            if S.fogSliderKnob then S.fogSliderKnob.BackgroundTransparency = 0 end
            if S.fogKnobStroke then S.fogKnobStroke.Transparency = 0 end
        else
            S.fogLabel.TextTransparency = 1
            S.fogSliderBack.BackgroundTransparency = 1
            if S.fogSliderFill then S.fogSliderFill.BackgroundTransparency = 1 end
            if S.fogSliderKnob then S.fogSliderKnob.BackgroundTransparency = 1 end
            if S.fogKnobStroke then S.fogKnobStroke.Transparency = 1 end
        end
    end

    if S.particleSliderLabel and S.particleSliderBack then
        S.particleSliderLabel.Visible = showParticles
        S.particleSliderBack.Visible = showParticles
        if showParticles then
            local isSnow = (S.weatherMode == "СНЕГ")
            local currentCount = isSnow and S.snowCount or S.rainCount
            local normalized = math.clamp((currentCount - S.particleMinCount) / (S.particleMaxCount - S.particleMinCount), 0, 1)
            S.particleSliderLabel.TextTransparency = 0
            S.particleSliderBack.BackgroundTransparency = 0
            if S.particleSliderFill then
                S.particleSliderFill.ZIndex = math.max(S.particleSliderBack.ZIndex + 1, 2)
                S.particleSliderFill.BackgroundTransparency = 0
                S.particleSliderFill.Size = UDim2.new(normalized, 0, 1, 0)
            end
            if S.particleSliderKnob then
                S.particleSliderKnob.ZIndex = math.max(S.particleSliderBack.ZIndex + 2, 3)
                S.particleSliderKnob.BackgroundTransparency = 0
                S.particleSliderKnob.Position = UDim2.new(normalized, 0, 0.5, 0)
            end
            if S.particleKnobStroke then S.particleKnobStroke.Transparency = 0 end
        else
            S.particleSliderLabel.TextTransparency = 1
            S.particleSliderBack.BackgroundTransparency = 1
            if S.particleSliderFill then S.particleSliderFill.BackgroundTransparency = 1 end
            if S.particleSliderKnob then S.particleSliderKnob.BackgroundTransparency = 1 end
            if S.particleKnobStroke then S.particleKnobStroke.Transparency = 1 end
        end
    end
end

local function captureAndTweenContainerFade(container, fadeOut, tweenInfo, preserveHidden)
    if not container then return end
    for _, obj in ipairs(container:GetDescendants()) do
        if isHiddenContextualSliderObj(obj) then
            if obj:IsA("GuiObject") then obj.BackgroundTransparency = 1 end
            if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then obj.TextTransparency = 1 end
            if obj:IsA("ScrollingFrame") then obj.ScrollBarImageTransparency = 1 end
            if obj:IsA("UIStroke") then obj.Transparency = 1 end
        elseif fadeOut then
            if not S.guiCapturedTransparencies[obj] then
                local saved = {}
                if obj:IsA("GuiObject") then
                    saved.bg = obj.BackgroundTransparency
                end
                if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
                    saved.text = obj.TextTransparency
                elseif obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
                    saved.image = obj.ImageTransparency
                end
                if obj:IsA("ScrollingFrame") then
                    saved.scroll = obj.ScrollBarImageTransparency
                end
                if obj:IsA("UIStroke") then
                    saved.stroke = obj.Transparency
                end
                S.guiCapturedTransparencies[obj] = saved
            end
            local props = {}
            if obj:IsA("GuiObject") and obj.BackgroundTransparency < 1 then
                props.BackgroundTransparency = 1
            end
            if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
                props.TextTransparency = 1
            elseif obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
                props.ImageTransparency = 1
            end
            if obj:IsA("ScrollingFrame") then
                props.ScrollBarImageTransparency = 1
            end
            if obj:IsA("UIStroke") then
                props.Transparency = 1
            end
            if next(props) then
                smoothTween(obj, tweenInfo, props)
            end
        else
            local saved = S.guiCapturedTransparencies[obj]
            if saved then
                local props = {}
                if obj:IsA("GuiObject") and saved.bg ~= nil then
                    props.BackgroundTransparency = saved.bg
                end
                if (obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox")) and saved.text ~= nil then
                    props.TextTransparency = saved.text
                elseif (obj:IsA("ImageLabel") or obj:IsA("ImageButton")) and saved.image ~= nil then
                    props.ImageTransparency = saved.image
                end
                if obj:IsA("ScrollingFrame") and saved.scroll ~= nil then
                    props.ScrollBarImageTransparency = saved.scroll
                end
                if obj:IsA("UIStroke") and saved.stroke ~= nil then
                    props.Transparency = saved.stroke
                end
                if next(props) then
                    smoothTween(obj, tweenInfo, props)
                end
            end
        end
    end
    if not preserveHidden then
        if fadeOut then
            smoothTween(container, tweenInfo, { BackgroundTransparency = 1 })
        else
            smoothTween(container, tweenInfo, { BackgroundTransparency = 0 })
        end
    end
    if not fadeOut then
        enforceContextualSlidersVisibility()
    end
end

local function restoreContainerInstant(container)
    if not container then return end
    container.BackgroundTransparency = 0
    for _, obj in ipairs(container:GetDescendants()) do
        if not isHiddenContextualSliderObj(obj) then
            local saved = S.guiCapturedTransparencies[obj]
            if saved then
                if obj:IsA("GuiObject") and saved.bg ~= nil then
                    obj.BackgroundTransparency = saved.bg
                end
                if (obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox")) and saved.text ~= nil then
                    obj.TextTransparency = saved.text
                elseif (obj:IsA("ImageLabel") or obj:IsA("ImageButton")) and saved.image ~= nil then
                    obj.ImageTransparency = saved.image
                end
                if obj:IsA("ScrollingFrame") and saved.scroll ~= nil then
                    obj.ScrollBarImageTransparency = saved.scroll
                end
                if obj:IsA("UIStroke") and saved.stroke ~= nil then
                    obj.Transparency = saved.stroke
                end
            end
        end
    end
    enforceContextualSlidersVisibility()
end

local function setTabFade(tabFrame, fadeOut, tweenInfo)
    if not tabFrame then return end
    for _, obj in ipairs(tabFrame:GetDescendants()) do
        if isHiddenContextualSliderObj(obj) then
            if obj:IsA("GuiObject") then obj.BackgroundTransparency = 1 end
            if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then obj.TextTransparency = 1 end
            if obj:IsA("ScrollingFrame") then obj.ScrollBarImageTransparency = 1 end
            if obj:IsA("UIStroke") then obj.Transparency = 1 end
        elseif fadeOut then
            if not S.tabCapturedTransparencies[obj] then
                local saved = {}
                if obj:IsA("GuiObject") then saved.bg = obj.BackgroundTransparency end
                if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then saved.text = obj.TextTransparency end
                if obj:IsA("ScrollingFrame") then saved.scroll = obj.ScrollBarImageTransparency end
                if obj:IsA("UIStroke") then saved.stroke = obj.Transparency end
                S.tabCapturedTransparencies[obj] = saved
            end
            local props = {}
            if obj:IsA("GuiObject") and obj.BackgroundTransparency < 1 then props.BackgroundTransparency = 1 end
            if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then props.TextTransparency = 1 end
            if obj:IsA("ScrollingFrame") then props.ScrollBarImageTransparency = 1 end
            if obj:IsA("UIStroke") then props.Transparency = 1 end
            if next(props) then smoothTween(obj, tweenInfo, props) end
        else
            local saved = S.tabCapturedTransparencies[obj]
            if saved then
                local props = {}
                if obj:IsA("GuiObject") and saved.bg ~= nil then props.BackgroundTransparency = saved.bg end
                if (obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox")) and saved.text ~= nil then props.TextTransparency = saved.text end
                if obj:IsA("ScrollingFrame") and saved.scroll ~= nil then props.ScrollBarImageTransparency = saved.scroll end
                if obj:IsA("UIStroke") and saved.stroke ~= nil then props.Transparency = saved.stroke end
                if next(props) then smoothTween(obj, tweenInfo, props) end
            end
        end
    end
    if tabFrame:IsA("ScrollingFrame") then
        if fadeOut then
            smoothTween(tabFrame, tweenInfo, { ScrollBarImageTransparency = 1 })
        else
            local saved = S.tabCapturedTransparencies[tabFrame]
            smoothTween(tabFrame, tweenInfo, { ScrollBarImageTransparency = (saved and saved.scroll) or 0 })
        end
    end
    if not fadeOut then
        enforceContextualSlidersVisibility()
    end
end

local function prepareTabTransparent(tabFrame)
    if not tabFrame then return end
    for _, obj in ipairs(tabFrame:GetDescendants()) do
        if not isHiddenContextualSliderObj(obj) then
            if not S.tabCapturedTransparencies[obj] then
                local saved = {}
                if obj:IsA("GuiObject") then saved.bg = obj.BackgroundTransparency end
                if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then saved.text = obj.TextTransparency end
                if obj:IsA("ScrollingFrame") then saved.scroll = obj.ScrollBarImageTransparency end
                if obj:IsA("UIStroke") then saved.stroke = obj.Transparency end
                S.tabCapturedTransparencies[obj] = saved
            end
        end
        if obj:IsA("GuiObject") and obj.BackgroundTransparency < 1 then obj.BackgroundTransparency = 1 end
        if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then obj.TextTransparency = 1 end
        if obj:IsA("ScrollingFrame") then obj.ScrollBarImageTransparency = 1 end
        if obj:IsA("UIStroke") then obj.Transparency = 1 end
    end
    if tabFrame:IsA("ScrollingFrame") then
        tabFrame.ScrollBarImageTransparency = 1
    end
end

S.guiAnimToken = 0
S.toggleGui = function()
    S.guiVisible = not S.guiVisible
    S.guiAnimToken = S.guiAnimToken + 1
    local token = S.guiAnimToken

    if S.guiVisible then
        S.mf.Visible = true
        S.mf.BackgroundTransparency = 1
        S.mfScale.Scale = 0.95
        for _, obj in ipairs(S.mf:GetDescendants()) do
            if S.guiCapturedTransparencies[obj] then
                if obj:IsA("GuiObject") and obj.BackgroundTransparency < 1 then obj.BackgroundTransparency = 1 end
                if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then obj.TextTransparency = 1 end
                if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then obj.ImageTransparency = 1 end
                if obj:IsA("ScrollingFrame") then obj.ScrollBarImageTransparency = 1 end
                if obj:IsA("UIStroke") then obj.Transparency = 1 end
            end
        end
        smoothTween(S.mfScale, S.TI_MED, { Scale = 1 })
        smoothTween(S.mf, S.TI_MED, { BackgroundTransparency = 0 })
        captureAndTweenContainerFade(S.mf, false, S.TI_MED, true)
        enforceContextualSlidersVisibility()
        task.delay(0.25, function()
            if S.guiAnimToken == token and S.guiVisible then
                restoreContainerInstant(S.mf)
                S.mfScale.Scale = 1
            end
        end)
    else
        smoothTween(S.mfScale, S.TI_MED, { Scale = 0.94 })
        smoothTween(S.mf, S.TI_MED, { BackgroundTransparency = 1 })
        captureAndTweenContainerFade(S.mf, true, S.TI_MED, true)
        task.delay(0.25, function()
            if S.guiAnimToken == token and not S.guiVisible then
                S.mf.Visible = false
                restoreContainerInstant(S.mf)
                S.mfScale.Scale = 1
            end
        end)
    end
end

local function updT() S.timeLabel.Text = string.format("Время АФК: %02d:%02d:%02d", math.floor(S.afkSeconds / 3600), math.floor((S.afkSeconds % 3600) / 60), S.afkSeconds % 60) end

S.activeTab = "Main"
S.tabAnimToken = 0
local function switchTab(tab)
    if tab == S.activeTab and S.mainContent.Visible == (tab == "Main") and S.visualContent.Visible == (tab == "Visuals") then
        return
    end
    S.activeTab = tab
    S.tabAnimToken = S.tabAnimToken + 1
    local token = S.tabAnimToken

    smoothTween(S.mainTabBtn, S.TI_FAST, {
        BackgroundColor3 = (tab == "Main") and Color3.fromRGB(48, 32, 68) or Color3.fromRGB(30, 26, 40)
    })
    smoothTween(S.visualTabBtn, S.TI_FAST, {
        BackgroundColor3 = (tab == "Visuals") and Color3.fromRGB(48, 32, 68) or Color3.fromRGB(30, 26, 40)
    })

    local incoming = (tab == "Main") and S.mainContent or S.visualContent
    local outgoing = (tab == "Main") and S.visualContent or S.mainContent

    outgoing.Position = UDim2.new(0, 0, 0, 0)
    incoming.Position = UDim2.new(0, 0, 0, 0)

    if outgoing.Visible and outgoing ~= incoming then
        setTabFade(outgoing, true, S.TI_FAST)
        task.delay(0.15, function()
            if S.tabAnimToken == token and S.activeTab ~= ((outgoing == S.mainContent) and "Main" or "Visuals") then
                outgoing.Visible = false
                setTabFade(outgoing, false, TweenInfo.new(0))
            end
        end)
    end

    prepareTabTransparent(incoming)
    incoming.Visible = true
    setTabFade(incoming, false, S.TI_MED)
end

-- Полет оставлен горизонтальным: только W/A/S/D, без подъема и снижения.
local function toggleFly()
    local c = S.lp.Character if not c then return end
    local r = c:FindFirstChild("HumanoidRootPart") local h = c:FindFirstChildOfClass("Humanoid") if not r or not h then return end
    S.fly = not S.fly
    if S.fly then
        S.btn.Text = "ВЫКЛЮЧИТЬ ПОЛЕТ"
        smoothTween(S.btn, S.TI_FAST, { BackgroundColor3 = Color3.fromRGB(48, 32, 68) })
        h.PlatformStand = true
        S.bg = Instance.new("BodyGyro", r) S.bg.P = 9e4 S.bg.maxTorque = Vector3.new(9e9, 9e9, 9e9)
        S.bv = Instance.new("BodyVelocity", r) S.bv.velocity = Vector3.new(0,0,0) S.bv.maxForce = Vector3.new(9e9, 9e9, 9e9)
        task.spawn(function()
            while S.fly and task.wait() and _G.XenoScriptID == S.currentScriptID do
                local cam = workspace.CurrentCamera
                if S.bg and S.bv and r then
                    S.bg.cframe = cam.CFrame local dir = Vector3.new(0,0,0)
                    if S.U:IsKeyDown(Enum.KeyCode.W) then dir = dir + cam.CFrame.LookVector end
                    if S.U:IsKeyDown(Enum.KeyCode.S) then dir = dir - cam.CFrame.LookVector end
                    if S.U:IsKeyDown(Enum.KeyCode.A) then dir = dir - cam.CFrame.RightVector end
                    if S.U:IsKeyDown(Enum.KeyCode.D) then dir = dir + cam.CFrame.RightVector end
                    local targetVel = dir.Magnitude > 0 and dir.Unit * S.fSpd or Vector3.new(0,0,0)
                    S.bv.velocity = S.bv.velocity:Lerp(targetVel, 0.25)
                end
            end
        end)
    else
        S.btn.Text = "ВКЛЮЧИТЬ ПОЛЕТ"
        smoothTween(S.btn, S.TI_FAST, { BackgroundColor3 = Color3.fromRGB(30, 26, 40) })
        h.PlatformStand = false
        if S.bv then S.bv:Destroy() S.bv = nil end if S.bg then S.bg:Destroy() S.bg = nil end
        restoreCharacterCollisions()
        if h then h:ChangeState(Enum.HumanoidStateType.GettingUp) end
    end
end
local function clearPlayerESP(p)
    if p and p.Character then
        local s = p.Character:FindFirstChild("XenoSkinESP")
        local t = p.Character:FindFirstChild("XenoTextESP")
        if s then pcall(function() s:Destroy() end) end
        if t then pcall(function() t:Destroy() end) end
    end
end

local function clearESP()
    for _, p in ipairs(S.P:GetPlayers()) do
        clearPlayerESP(p)
    end
end

local function isEspTargetPlayer(p)
    if not p or p == S.lp then return false end
    if S.espTargetUserId == nil then return true end
    return p.UserId == S.espTargetUserId
end

local function updateESP()
    if _G.XenoScriptID ~= S.currentScriptID or not S.espToggle then clearESP() return end
    local myRoot = S.lp.Character and S.lp.Character:FindFirstChild("HumanoidRootPart")
    local fillTransp = math.clamp((S.espTranspPercent or 50) / 100, 0, 1)
    for _, p in ipairs(S.P:GetPlayers()) do
        if p ~= S.lp and p.Character then
            if not isEspTargetPlayer(p) then
                clearPlayerESP(p)
            else
                local tHum, tRoot = p.Character:FindFirstChildOfClass("Humanoid"), p.Character:FindFirstChild("HumanoidRootPart")
                if tHum and tHum.Health > 0 and tRoot then
                    local hl = p.Character:FindFirstChild("XenoSkinESP") or Instance.new("Highlight", p.Character)
                    hl.Name = "XenoSkinESP"
                    hl.FillColor = Color3.fromRGB(138, 43, 226)
                    hl.FillTransparency = fillTransp
                    hl.OutlineTransparency = math.clamp(fillTransp * 0.4, 0, 0.8)
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    local bb = p.Character:FindFirstChild("XenoTextESP") or Instance.new("BillboardGui", p.Character)
                    bb.Name = "XenoTextESP" bb.AlwaysOnTop = true bb.Size = UDim2.new(5, 0, 2, 0) bb.ExtentsOffset = Vector3.new(0, 3, 0) bb.Adornee = tRoot
                    local tl = bb:FindFirstChildOfClass("TextLabel") or Instance.new("TextLabel", bb)
                    tl.Size = UDim2.new(1, 0, 1, 0) tl.BackgroundTransparency = 1 tl.Font = Enum.Font.GothamBold tl.TextSize = 12 tl.TextColor3 = Color3.fromRGB(255, 255, 255)
                    local dist = myRoot and math.floor((myRoot.Position - tRoot.Position).Magnitude) or 0
                    tl.Text = string.format("%s\n[%d HP] [%dm]", p.Name, math.floor(tHum.Health), dist)
                else
                    clearPlayerESP(p)
                end
            end
        end
    end
end

local function refreshEspPlayerList()
    if not S.espPlayerScroll then return end
    for _, child in ipairs(S.espPlayerScroll:GetChildren()) do
        if child:IsA("GuiObject") then
            child:Destroy()
        end
    end

    local players = S.P:GetPlayers()
    local targetFound = (S.espTargetUserId == nil)
    if not targetFound then
        for _, pl in ipairs(players) do
            if pl ~= S.lp and pl.UserId == S.espTargetUserId then
                targetFound = true
                S.espTargetLabelText = pl.Name
                break
            end
        end
        if not targetFound then
            S.espTargetUserId = nil
            S.espTargetLabelText = "Все игроки"
        end
    end

    local yOffset = 2
    local function addChoice(titleText, isSelected, onPick)
        local rowBtn = Instance.new("TextButton", S.espPlayerScroll)
        rowBtn.Size = UDim2.new(1, -6, 0, 24)
        rowBtn.Position = UDim2.new(0, 3, 0, yOffset)
        rowBtn.BackgroundColor3 = isSelected and Color3.fromRGB(48, 32, 68) or Color3.fromRGB(32, 28, 44)
        rowBtn.BorderSizePixel = 0
        rowBtn.Font = Enum.Font.GothamBold
        rowBtn.TextSize = 12
        rowBtn.TextColor3 = isSelected and Color3.fromRGB(255, 130, 210) or Color3.fromRGB(235, 235, 245)
        rowBtn.Text = (isSelected and "● " or "○ ") .. titleText
        rowBtn.TextXAlignment = Enum.TextXAlignment.Left
        rowBtn.AutoButtonColor = false
        Instance.new("UICorner", rowBtn).CornerRadius = UDim.new(0, 5)
        attachButtonHover(
            rowBtn,
            isSelected and Color3.fromRGB(48, 32, 68) or Color3.fromRGB(32, 28, 44),
            Color3.fromRGB(58, 38, 82)
        )
        rowBtn.MouseButton1Click:Connect(onPick)
        yOffset = yOffset + 28
    end

    addChoice("Все игроки", S.espTargetUserId == nil, function()
        S.espTargetUserId = nil
        S.espTargetLabelText = "Все игроки"
        refreshEspPlayerList()
        if S.espToggle then updateESP() end
    end)

    for _, pl in ipairs(players) do
        if pl ~= S.lp then
            local selected = (S.espTargetUserId == pl.UserId)
            addChoice(pl.Name, selected, function()
                S.espTargetUserId = pl.UserId
                S.espTargetLabelText = pl.Name
                refreshEspPlayerList()
                if S.espToggle then updateESP() end
            end)
        end
    end

    S.espPlayerScroll.CanvasSize = UDim2.new(0, 0, 0, math.max(0, yOffset))
    if S.espPlayerMenuOpen and S.layoutVisualSections then
        S.layoutVisualSections(false)
    end
end
S.mainTabBtn.MouseButton1Click:Connect(function() switchTab("Main") end) S.visualTabBtn.MouseButton1Click:Connect(function() switchTab("Visuals") end)

-- Перетаскивание кнопки YnSc без задержки твина на каждый кадр движения
S.circleDragging = false
S.circleDragMoved = false
S.circleDragStart = nil
S.circleStartPosition = nil

S.circleBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        S.circleDragging = true
        S.circleDragMoved = false
        S.circleDragStart = input.Position
        S.circleStartPosition = S.circleBtn.Position
        smoothTween(S.circleBtn, S.TI_FAST, { Size = UDim2.new(0, 52, 0, 42) })
    end
end)

S.U.InputChanged:Connect(function(input)
    if not S.circleDragging then return end
    if input.UserInputType ~= Enum.UserInputType.MouseMovement
        and input.UserInputType ~= Enum.UserInputType.Touch then
        return
    end

    local delta = input.Position - S.circleDragStart
    if delta.Magnitude > 6 then
        S.circleDragMoved = true
        S.circleBtn.Position = UDim2.new(
            S.circleStartPosition.X.Scale,
            S.circleStartPosition.X.Offset + delta.X,
            S.circleStartPosition.Y.Scale,
            S.circleStartPosition.Y.Offset + delta.Y
        )
    end
end)

S.U.InputEnded:Connect(function(input)
    if not S.circleDragging then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        S.circleDragging = false
        smoothTween(S.circleBtn, S.TI_FAST, { Size = UDim2.new(0, 55, 0, 45) })
        if not S.circleDragMoved then
            S.toggleGui()
        end
        S.circleDragStart = nil
        S.circleStartPosition = nil
    end
end)

S.btn.MouseButton1Click:Connect(toggleFly)
S.fInp.FocusLost:Connect(function() S.fSpd = tonumber(S.fInp.Text) or S.fSpd S.fInp.Text = tostring(S.fSpd) end)
S.sInp.FocusLost:Connect(function() S.wSpd = tonumber(S.sInp.Text) or S.wSpd S.sInp.Text = tostring(S.wSpd) end)
jInp.FocusLost:Connect(function() S.jPwr = tonumber(jInp.Text) or S.jPwr jInp.Text = tostring(S.jPwr) end)
S.bBtn.MouseButton1Click:Connect(function()
    S.isBind = true
    S.bBtn.Text = "Нажмите клавишу..."
    smoothTween(S.bBtn, S.TI_FAST, { BackgroundColor3 = Color3.fromRGB(48, 32, 68) })
end)
local function updateToggleVisual(tglObj, state)
    tglObj.Text = state and "✔" or "X"
    smoothTween(tglObj, S.TI_FAST, {
        TextColor3 = state and Color3.fromRGB(100, 255, 100) or Color3.fromRGB(255, 100, 100),
        BackgroundColor3 = state and Color3.fromRGB(25, 45, 30) or Color3.fromRGB(35, 25, 35)
    })
end
S.sTgl.MouseButton1Click:Connect(function() S.speedToggle = not S.speedToggle updateToggleVisual(S.sTgl, S.speedToggle) end)
jTgl.MouseButton1Click:Connect(function() S.jumpToggle = not S.jumpToggle updateToggleVisual(jTgl, S.jumpToggle) end)
S.afkBtn.MouseButton1Click:Connect(function()
    S.afkToggle = not S.afkToggle
    smoothTween(S.afkBtn, S.TI_FAST, { BackgroundColor3 = S.afkToggle and Color3.fromRGB(48, 32, 68) or Color3.fromRGB(30, 26, 40) })
    S.afkBtn.Text = S.afkToggle and "АНТИ-АФК: РАБОТАЕТ" or "ВКЛЮЧИТЬ АНТИ-АФК"
    updT()
end)
S.espBtn.MouseButton1Click:Connect(function()
    S.espToggle = not S.espToggle
    S.espBtn.Text = S.espToggle and "ESP УЛЬТРА: ВКЛ" or "ESP УЛЬТРА: ВЫКЛ"
    smoothTween(S.espBtn, S.TI_FAST, { BackgroundColor3 = S.espToggle and Color3.fromRGB(48, 32, 68) or Color3.fromRGB(30, 26, 40) })
    updateESP()
end)

S.espPlayerDropBtn.MouseButton1Click:Connect(function()
    S.espPlayerMenuOpen = not S.espPlayerMenuOpen
    S.espPlayerDropBtn.Text = S.espPlayerMenuOpen and "▲" or "▼"
    smoothTween(S.espPlayerDropBtn, S.TI_FAST, { BackgroundColor3 = S.espPlayerMenuOpen and Color3.fromRGB(48, 32, 68) or Color3.fromRGB(30, 26, 40) })
    refreshEspPlayerList()
    if S.layoutVisualSections then
        S.layoutVisualSections(false)
    end
end)

local function updateEspTranspSlider(input)
    local width = math.max(1, S.espTranspSliderBack.AbsoluteSize.X)
    local percentage = math.clamp((input.Position.X - S.espTranspSliderBack.AbsolutePosition.X) / width, 0, 1)
    S.espTranspSliderKnob.Position = UDim2.new(percentage, 0, 0.5, 0)
    S.espTranspSliderFill.Size = UDim2.new(percentage, 0, 1, 0)
    S.espTranspPercent = math.floor(percentage * 100 + 0.5)
    S.espTranspLabel.Text = "ПРОЗРАЧНОСТЬ ESP: " .. tostring(S.espTranspPercent) .. "%"
    if S.espToggle then
        updateESP()
    end
end

S.espTranspSliderBack.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        S.espTranspDragging = true
        updateEspTranspSlider(input)
    end
end)
S.espTranspSliderKnob.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        S.espTranspDragging = true
    end
end)
S.U.InputChanged:Connect(function(input)
    if S.espTranspDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        updateEspTranspSlider(input)
    end
end)
S.U.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        S.espTranspDragging = false
    end
end)

table.insert(S.espPlayerListConns, S.P.PlayerAdded:Connect(function()
    if _G.XenoScriptID == S.currentScriptID then
        refreshEspPlayerList()
    end
end))
table.insert(S.espPlayerListConns, S.P.PlayerRemoving:Connect(function(removedPlayer)
    if _G.XenoScriptID == S.currentScriptID then
        if S.espTargetUserId == removedPlayer.UserId then
            S.espTargetUserId = nil
            S.espTargetLabelText = "Все игроки"
        end
        refreshEspPlayerList()
        if S.espToggle then updateESP() end
    end
end))
refreshEspPlayerList()
if S.layoutVisualSections then
    S.layoutVisualSections(true)
end
S.fovTglBtn.MouseButton1Click:Connect(function()
    setFovEnabled(not S.fovToggle)
    S.fovTglBtn.Text = S.fovToggle and "КАСТОМНЫЙ FOV: ВКЛ" or "КАСТОМНЫЙ FOV: ВЫКЛ"
    smoothTween(S.fovTglBtn, S.TI_FAST, { BackgroundColor3 = S.fovToggle and Color3.fromRGB(48, 32, 68) or Color3.fromRGB(30, 26, 40) })
end)
local function updateSlider(input)
    local width = math.max(1, S.sliderBack.AbsoluteSize.X)
    local percentage = math.clamp((input.Position.X - S.sliderBack.AbsolutePosition.X) / width, 0, 1)
    S.sliderMainBtn.Position = UDim2.new(percentage, 0, 0.5, 0)
    S.sliderFill.Size = UDim2.new(percentage, 0, 1, 0)
    S.fovValue = math.floor(70 + (percentage * 50))
    S.fovLabel.Text = "Поле зрения (FOV): " .. tostring(S.fovValue)

    if S.fovToggle then
        S.fovOffset = S.fovValue - 70
        applySmartFov()
    end
end
S.sliderMainBtn.InputBegan:Connect(function(input) if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then S.sliderDragging = true end end)
S.U.InputChanged:Connect(function(input) if S.sliderDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then updateSlider(input) end end)
S.U.InputEnded:Connect(function(input) if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then S.sliderDragging = false end end)
S.rBtn.MouseButton1Click:Connect(function()
    if not S.afkToggle then
        S.afkSeconds = 0 updT()
    else
        if not S.resetConfirm then
            S.resetConfirm = true S.confirmTime = tick()
            S.rBtn.Size = UDim2.new(0, 150, 0, 25)
            S.rBtn.Position = UDim2.new(0, 285, 0, 195)
            smoothTween(S.rBtn, S.TI_FAST, { BackgroundColor3 = Color3.fromRGB(150, 40, 40) })
            S.rBtn.TextSize = 11
            S.rBtn.Text = "Точно сбросить время?"
        else
            S.resetConfirm = false S.afkSeconds = 0 updT()
            S.rBtn.Size = UDim2.new(0, 150, 0, 25)
            S.rBtn.Position = UDim2.new(0, 285, 0, 195)
            smoothTween(S.rBtn, S.TI_FAST, { BackgroundColor3 = Color3.fromRGB(30, 26, 40) })
            S.rBtn.TextSize = 13 S.rBtn.Text = "СБРОС"
        end
    end
end)
S.fpsCount, S.lastTick = 0, tick()
S.ev = S.R.RenderStepped:Connect(function()
    if _G.XenoScriptID ~= S.currentScriptID then return end
    S.fpsCount = S.fpsCount + 1 local currentTick = tick()
    if currentTick - S.lastTick >= 1 then
        if S.lblFps and pcall(function() local t = S.lblFps.Parent end) then S.lblFps.Text = tostring(S.fpsCount) .. " FPS" end
        S.fpsCount = 0
        S.lastTick = currentTick
        local pingValue
        pcall(function()
            if S.lp and type(S.lp.GetNetworkPing) == "function" then
                local netPingSec = S.lp:GetNetworkPing()
                if type(netPingSec) == "number" and netPingSec > 0 then
                    pingValue = math.floor(netPingSec * 1000 + 0.5)
                end
            end
            if not pingValue then
                local network = S.Stats:FindFirstChild("Network")
                local serverStats = network and network:FindFirstChild("ServerStatsItem")
                local dataPing = serverStats and serverStats:FindFirstChild("Data Ping")
                if dataPing then pingValue = math.floor(dataPing:GetValue() + 0.5) end
            end
        end)
        if S.lblPing and pcall(function() local t = S.lblPing.Parent end) then
            S.lblPing.Text = pingValue and string.format("%d MS", pingValue) or "PING: --"
        end
    end
    local cam = workspace.CurrentCamera
    if cam ~= S.fovCamera then
        bindFovCamera(cam)
    end
    local c = S.lp.Character
    if c and S.fly then
        for _, object in ipairs(c:GetDescendants()) do
            if object:IsA("BasePart") and S.collisionStates[object] == nil then
                S.collisionStates[object] = object.CanCollide
                pcall(function() object.CanCollide = false end)
            elseif object:IsA("BasePart") and object.CanCollide then
                pcall(function() object.CanCollide = false end)
            end
        end
    end
end)
_G.XenoToggleGuiConn = S.U.InputBegan:Connect(function(i, gameProcessed)
    if S.isBind and i.UserInputType == Enum.UserInputType.Keyboard then
        S.flyKey = i.KeyCode S.isBind = false
        S.bBtn.Text = "Бинд Fly: [ " .. S.flyKey.Name .. " ]"
        smoothTween(S.bBtn, S.TI_FAST, { BackgroundColor3 = Color3.fromRGB(30, 26, 40) })
        return
    end
    if S.isGuiBind and i.UserInputType == Enum.UserInputType.Keyboard then
        S.toggleGuiKey = i.KeyCode S.isGuiBind = false
        S.guiBindBtn.Text = S.toggleGuiKey.Name
        smoothTween(S.gStroke, S.TI_FAST, { Color = Color3.fromRGB(65, 60, 80) })
        return
    end
    if not S.U:GetFocusedTextBox() then
        if i.KeyCode == S.toggleGuiKey then
            S.toggleGui()
        elseif i.KeyCode == S.flyKey and not S.isBind then
            toggleFly()
        end
    end
end)
S.heartbeatConn = S.R.Heartbeat:Connect(function(step)
    if _G.XenoScriptID ~= S.currentScriptID then return end
    if S.espToggle then updateESP() end
    local c = S.lp.Character local h = c and c:FindFirstChildOfClass("Humanoid")
    if h then
        if S.speedToggle or S.jumpToggle then
            if not S.movementOriginals[h] then
                S.movementOriginals[h] = {
                    WalkSpeed = h.WalkSpeed,
                    UseJumpPower = h.UseJumpPower,
                    JumpPower = h.JumpPower,
                    JumpHeight = h.JumpHeight
                }
            end
            if S.speedToggle and not S.fly then
                pcall(function() h.WalkSpeed = math.clamp(S.wSpd, 0, 500) end)
            elseif not S.speedToggle then
                local saved = S.movementOriginals[h]
                if saved then pcall(function() h.WalkSpeed = saved.WalkSpeed end) end
            end
            if S.jumpToggle and not S.fly then
                pcall(function()
                    if h.UseJumpPower then h.JumpPower = math.clamp(S.jPwr, 0, 500)
                    else h.JumpHeight = math.clamp(S.jPwr, 0, 500) end
                end)
            else
                local saved = S.movementOriginals[h]
                if saved then
                    pcall(function()
                        if saved.UseJumpPower then h.JumpPower = saved.JumpPower
                        else h.JumpHeight = saved.JumpHeight end
                    end)
                end
            end
            if not S.speedToggle and not S.jumpToggle then S.movementOriginals[h] = nil end
        else
            restoreMovement(h)
        end
    end
end)
task.spawn(function() while task.wait(1) do if _G.XenoScriptID ~= S.currentScriptID then break end if S.afkToggle then S.afkSeconds = S.afkSeconds + 1 updT() end if S.timeLabelTop and pcall(function() local t = S.timeLabelTop.Parent end) then S.timeLabelTop.Text = os.date("%X") end end end)
task.spawn(function() while task.wait(0.5) do if _G.XenoScriptID ~= S.currentScriptID then break end if S.resetConfirm and (tick() - S.confirmTime > 3) then S.resetConfirm = false S.rBtn.Size = UDim2.new(0, 150, 0, 25) S.rBtn.Position = UDim2.new(0, 285, 0, 195) smoothTween(S.rBtn, S.TI_FAST, { BackgroundColor3 = Color3.fromRGB(30, 26, 40) }) S.rBtn.TextSize = 13 S.rBtn.Text = "СБРОС" end end end)
S.idledConn = S.lp.Idled:Connect(function() if S.afkToggle then S.VU:Button2Down(Vector2.new(0,0), workspace.CurrentCamera.CFrame) task.wait(0.5) S.VU:Button2Up(Vector2.new(0,0), workspace.CurrentCamera.CFrame) end end)
S.mainTabBtn.BackgroundColor3 = Color3.fromRGB(48, 32, 68)
S.visualTabBtn.BackgroundColor3 = Color3.fromRGB(30, 26, 40)
S.mainContent.Visible = true
S.visualContent.Visible = false

_G.XenoFlyDisconnect = function()
    _G.XenoScriptID = nil
    S.fly = false local c = S.lp.Character local h = c and c:FindFirstChildOfClass("Humanoid") if h then h.PlatformStand = false h:ChangeState(Enum.HumanoidStateType.GettingUp) end
    restoreCharacterCollisions()
    if h then restoreMovement(h) end
    S.Lighting.ClockTime = S.savedLighting.ClockTime
    if S.bv then S.bv:Destroy() S.bv = nil end if S.bg then S.bg:Destroy() S.bg = nil end pcall(function() S.ev:Disconnect() end) pcall(function() S.heartbeatConn:Disconnect() end) pcall(function() S.idledConn:Disconnect() end) pcall(function() _G.XenoToggleGuiConn:Disconnect() end)
    for _, c in ipairs(S.espPlayerListConns) do pcall(function() c:Disconnect() end) end
    safeClearTable(S.espPlayerListConns)
    setFovEnabled(false) clearESP() restoreWeather() if S.weatherConn then pcall(function() S.weatherConn:Disconnect() end) end if S.weatherFolder then S.weatherFolder:Destroy() end if S.weatherColor then S.weatherColor:Destroy() end if S.weatherAtmos then S.weatherAtmos:Destroy() end if S.timeDarknessEffect then S.timeDarknessEffect:Destroy() end if S.createdClouds and S.weatherClouds then S.weatherClouds:Destroy() end S.sg:Destroy() S.sgHud:Destroy()
end

