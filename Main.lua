local cloneref = cloneref or function(object) return object end
local Players           = cloneref(game:GetService("Players"))
local ReplicatedStorage = cloneref(game:GetService("ReplicatedStorage"))
local RunService        = cloneref(game:GetService("RunService"))
local UserInputService  = cloneref(game:GetService("UserInputService"))
local HttpService       = cloneref(game:GetService("HttpService"))
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
if getgenv and getgenv().StopAura then pcall(getgenv().StopAura) end
local CONFIG_FILE = "ace_code_sniper_auto_redeem_test_config.json"
local savedConfig = {
    codeSniper = true,
    autoSubmit = true,
    submitAfter = 3,
    retypeInvalid = false,
    riddleSolver = false,
}
pcall(function()
    if type(isfile) == "function" and type(readfile) == "function"
    and isfile(CONFIG_FILE) then
        local decoded = HttpService:JSONDecode(readfile(CONFIG_FILE))
        if type(decoded) == "table" then
            if type(decoded.codeSniper) == "boolean" then
                savedConfig.codeSniper = decoded.codeSniper
            end
            if type(decoded.autoSubmit) == "boolean" then
                savedConfig.autoSubmit = decoded.autoSubmit
            end
            if type(decoded.submitAfter) == "number" then
                savedConfig.submitAfter = math.max(1, math.floor(decoded.submitAfter))
            end
            if type(decoded.retypeInvalid) == "boolean" then
                savedConfig.retypeInvalid = decoded.retypeInvalid
            end
            if type(decoded.riddleSolver) == "boolean" then
                savedConfig.riddleSolver = decoded.riddleSolver
            end
        end
    end
end)
local function saveConfig()
    if type(writefile) ~= "function" then return end
    pcall(function()
        writefile(CONFIG_FILE, HttpService:JSONEncode({
            codeSniper = savedConfig.codeSniper,
            autoSubmit = savedConfig.autoSubmit,
            submitAfter = savedConfig.submitAfter,
            retypeInvalid = savedConfig.retypeInvalid,
            riddleSolver = savedConfig.riddleSolver,
        }))
    end)
end
local _enabled              = savedConfig.codeSniper
local _seen                 = {}
local _focused              = nil
local _lastBox              = nil
local _autoAccept           = savedConfig.autoSubmit
local _submitAfter          = savedConfig.submitAfter
local _capturedParts        = {}
local _lastWatchedBox       = nil
local _boxTextConn          = nil
local _boxAncestryConn      = nil
local _boxVisibilityConns   = {}
local _retypeInvalid        = savedConfig.retypeInvalid
local _riddleSolver         = savedConfig.riddleSolver
local _lastNonBlankBoxText  = ""
local _pendingRejectedText  = nil
local _pendingRejectedBox   = nil
local _pendingRejectedUntil = 0
local _pendingRejectedToken = 0
local ACE_CASE_MODE      = "EXACT"
local ACE_WORD_COUNT     = 1
local KNOWN_CODE_BOX_PATH = {"Codes", "Codes", "CodeRedeem", "TextBox"}
local setStatus, flashCode, appendToBox
local rememberPendingSubmission, clearPendingSubmission, handleRedemptionFeedback
local clearAceCapture
local _lastStatusMsg = nil
local Net = ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Net")
local getupvalues = (debug and debug.getupvalues) or getupvalues
local getconns = getconnections or (debug and debug.getconnections)
local setupv = (debug and debug.setupvalue) or setupvalue
local REDEEM_GUID = "7d14a912-1040-4867-b005-98838eb9acc4"
local RedeemRemote
local function aceCodeBox()
    local gui = playerGui:FindFirstChild("Codes")
    if not gui then return nil end
    local root = gui:FindFirstChild("Codes") or gui
    local redeem = root:FindFirstChild("CodeRedeem")
    local box = redeem and redeem:FindFirstChild("TextBox")
    if box and box:IsA("TextBox") then return box end
    for _, obj in ipairs(gui:GetDescendants()) do
        if obj:IsA("TextBox") then return obj end
    end
end
local function resolveAceRedeemRemote()
    if RedeemRemote and RedeemRemote.Parent then return RedeemRemote end
    local ok, api = pcall(require, Net)
    if ok and type(api) == "table" then
        local rok, rf = pcall(function() return api:RemoteFunction(REDEEM_GUID) end)
        if rok and typeof(rf) == "Instance" then RedeemRemote = rf end
    end
    return RedeemRemote
end
local function killAceDebounce(fn)
    if not (fn and setupv and getupvalues) then return end
    local ok, ups = pcall(getupvalues, fn)
    if ok and type(ups) == "table" then
        for i, v in pairs(ups) do if type(v) == "boolean" then pcall(setupv, fn, i, false) end end
    end
end
local function aceRedeemViaBox(code)
    if not getconns then return false, "no getconnections" end
    local box = aceCodeBox()
    if not box then return false, "no codebox" end
    local ok, conns = pcall(getconns, box.FocusLost)
    if not ok or type(conns) ~= "table" or #conns == 0 then return false, "no connection" end
    local fired = false
    for _, c in ipairs(conns) do
        local fn; pcall(function() fn = c.Function end)
        killAceDebounce(fn)
        box.Text = code; box.Active = true; box.Selectable = true
        local fok = pcall(function() if c.Enabled ~= false then c:Fire(true) end end)
        fired = fired or fok
    end
    return fired, fired and "sent" or "fire failed"
end
local function aceRedeemViaRemote(code)
    local rf = resolveAceRedeemRemote()
    if not rf then return false, "no remote" end
    local ok, result = pcall(function() return rf:InvokeServer(code) end)
    if not ok then return false, tostring(result) end
    return true, result
end
local function aceRedeem(code)
    local ok, res = aceRedeemViaBox(code)
    if ok then return true, res end
    if getconns then return false, res end
    return aceRedeemViaRemote(code)
end
local COLORS = {
    Window = Color3.fromRGB(6, 6, 7),
    Row = Color3.fromRGB(15, 15, 17),
    Control = Color3.fromRGB(35, 35, 39),
    Log = Color3.fromRGB(10, 10, 12),
    Border = Color3.fromRGB(82, 82, 89),
    White = Color3.fromRGB(245, 245, 245),
    Text = Color3.fromRGB(190, 190, 196),
    Dim = Color3.fromRGB(120, 120, 130),
    Accent = Color3.fromRGB(245, 245, 245),
    Green = Color3.fromRGB(70, 210, 100),
    Red = Color3.fromRGB(255, 70, 70),
}
local function addCorner(parent, radius)
    local value = Instance.new("UICorner")
    value.CornerRadius = UDim.new(0, radius)
    value.Parent = parent
    return value
end
local function addStroke(parent, color, thickness, transparency)
    local value = Instance.new("UIStroke")
    value.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    value.Color = color
    value.Thickness = thickness or 1
    value.Transparency = transparency or 0
    value.Parent = parent
    return value
end
local function makeLabel(parent, name, text, size, position, textSize, color, font)
    local label = Instance.new("TextLabel")
    label.Name = name
    label.Size = size
    label.Position = position
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextSize = textSize
    label.TextColor3 = color
    label.Font = font or Enum.Font.GothamMedium
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextYAlignment = Enum.TextYAlignment.Center
    label.Parent = parent
    return label
end
pcall(function()
    for _, name in ipairs({"ACECodeSniperUI", "AutoTypeCodesUI", "ACEPaste"}) do
        local previous = game.CoreGui:FindFirstChild(name)
        if previous then previous:Destroy() end
    end
end)
for _, name in ipairs({"ACECodeSniperUI", "AutoTypeCodesUI", "ACEPaste"}) do
    local previous = playerGui:FindFirstChild(name)
    if previous then previous:Destroy() end
end
local GUI = Instance.new("ScreenGui")
GUI.Name = "ACECodeSniperUI"
GUI.ResetOnSpawn = false
GUI.IgnoreGuiInset = true
GUI.DisplayOrder = 999
if not pcall(function()
    GUI.Parent = game.CoreGui
end) then
    GUI.Parent = playerGui
end
local Window = Instance.new("Frame")
Window.Name = "Window"
Window.Size = UDim2.fromOffset(310, 370)
Window.AnchorPoint = Vector2.new(1, 0)
Window.Position = UDim2.new(1, -8, 0, 8)
Window.BackgroundColor3 = COLORS.Window
Window.BorderSizePixel = 0
Window.ClipsDescendants = true
Window.Parent = GUI
addCorner(Window, 14)
addStroke(Window, COLORS.White, 1, 0.58)
local InterfaceScale = Instance.new("UIScale")
InterfaceScale.Name = "InterfaceScale"
InterfaceScale.Scale = 0.92
InterfaceScale.Parent = Window
local viewportConnection
local function updateInterfaceScale()
    local camera = workspace.CurrentCamera
    if not camera then
        InterfaceScale.Scale = 0.92
        return
    end
    local viewport = camera.ViewportSize
    local fitScale = math.min(
        (viewport.X - 16) / 310,
        (viewport.Y - 16) / 370
    )
    if UserInputService.TouchEnabled then
        -- 0.57 made several controls smaller than a comfortable touch target.
        local mobileTarget = 0.72
        InterfaceScale.Scale = math.max(0.45, math.min(mobileTarget, fitScale))
    else
        InterfaceScale.Scale = 0.92
    end
end
local function watchViewport()
    if viewportConnection then
        viewportConnection:Disconnect()
        viewportConnection = nil
    end
    local camera = workspace.CurrentCamera
    if camera then
        viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateInterfaceScale)
    end
    updateInterfaceScale()
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchViewport)
watchViewport()
local BackgroundImage = Instance.new("ImageLabel")
BackgroundImage.Name = "ACEBackground"
BackgroundImage.Size = UDim2.new(1, 0, 1, 0)
BackgroundImage.Position = UDim2.fromOffset(0, 0)
BackgroundImage.BackgroundTransparency = 1
BackgroundImage.Image = "rbxassetid://137692455767789"
BackgroundImage.ImageTransparency = 0
BackgroundImage.ScaleType = Enum.ScaleType.Stretch
BackgroundImage.ZIndex = 1
BackgroundImage.Parent = Window
addCorner(BackgroundImage, 14)
local Header = Instance.new("Frame")
Header.Name = "Header"
Header.Size = UDim2.new(1, 0, 0, 64)
Header.BackgroundTransparency = 1
Header.Active = true
Header.ZIndex = 3
Header.Parent = Window
local Console
local ConsoleOutput
local updateConsoleCanvas
local featureStates = {}
local CONSOLE_COLORS = {
    Dim = "rgb(124,127,135)",
    Amber = "rgb(214,158,92)",
    Green = "rgb(105,190,132)",
    Red = "rgb(218,105,105)",
    Cyan = "rgb(101,174,183)",
}
local function scrollConsoleToBottom()
    task.defer(function()
        task.wait()
        if not Console then return end
        if updateConsoleCanvas then updateConsoleCanvas() end
        local bottom = math.max(
            0,
            Console.AbsoluteCanvasSize.Y - Console.AbsoluteWindowSize.Y
        )
        Console.CanvasPosition = Vector2.new(0, bottom)
    end)
end
local function appendConsoleStatus(name, activated)
    if not ConsoleOutput then return end
    local state = activated and "ON" or "OFF"
    local stateColor = activated and CONSOLE_COLORS.Green or CONSOLE_COLORS.Red
    local line = '<font color="' .. CONSOLE_COLORS.Dim .. '">[setting]</font> '
        .. '<font color="' .. CONSOLE_COLORS.Amber .. '">' .. name .. "</font> "
        .. '<font color="' .. CONSOLE_COLORS.Dim .. '">-&gt;</font> '
        .. '<font color="' .. stateColor .. '">' .. state .. "</font>"
    if ConsoleOutput.Text == "" then
        ConsoleOutput.Text = line
    else
        ConsoleOutput.Text = ConsoleOutput.Text .. "\n\n" .. line
    end
    scrollConsoleToBottom()
end
local BrandMark = Instance.new("Frame")
BrandMark.Name = "BrandMark"
BrandMark.Size = UDim2.fromOffset(30, 30)
BrandMark.Position = UDim2.fromOffset(17, 15)
BrandMark.BackgroundColor3 = COLORS.Window
BrandMark.BackgroundTransparency = 1
BrandMark.BorderSizePixel = 0
BrandMark.ClipsDescendants = true
BrandMark.Parent = Header
addCorner(BrandMark, 15)
local BrandImage = Instance.new("ImageLabel")
BrandImage.Name = "Logo"
BrandImage.Size = UDim2.fromScale(1, 1)
BrandImage.BackgroundTransparency = 1
BrandImage.Image = "rbxassetid://71891923282375"
BrandImage.ScaleType = Enum.ScaleType.Fit
BrandImage.Parent = BrandMark
addCorner(BrandImage, 15)
makeLabel(
    Header,
    "Title",
    "ACE CODE SNIPER",
    UDim2.fromOffset(180, 25),
    UDim2.fromOffset(56, 17),
    15,
    COLORS.White,
    Enum.Font.GothamBold
)
local AutoWriteButton = Instance.new("TextButton")
AutoWriteButton.Name = "AutoWrite"
AutoWriteButton.Size = UDim2.fromOffset(47, 24)
AutoWriteButton.Position = UDim2.new(1, -64, 0, 18)
AutoWriteButton.BackgroundColor3 = COLORS.Accent
AutoWriteButton.BorderSizePixel = 0
AutoWriteButton.AutoButtonColor = false
AutoWriteButton.Text = ""
AutoWriteButton.Parent = Header
addCorner(AutoWriteButton, 12)
local AutoWriteStroke = addStroke(AutoWriteButton, COLORS.White, 1, 0.62)
local AutoWriteKnob = Instance.new("Frame")
AutoWriteKnob.Name = "Knob"
AutoWriteKnob.Size = UDim2.fromOffset(20, 20)
AutoWriteKnob.Position = UDim2.new(1, -22, 0.5, -10)
AutoWriteKnob.BackgroundColor3 = COLORS.Window
AutoWriteKnob.BorderSizePixel = 0
AutoWriteKnob.Parent = AutoWriteButton
addCorner(AutoWriteKnob, 10)
local autoWriteEnabled = _enabled
_enabled = autoWriteEnabled
AutoWriteButton.BackgroundColor3 = autoWriteEnabled and COLORS.Accent or COLORS.Control
AutoWriteStroke.Transparency = autoWriteEnabled and 0.62 or 0.88
AutoWriteKnob.BackgroundColor3 = autoWriteEnabled and COLORS.Window or COLORS.White
AutoWriteKnob.Position = autoWriteEnabled
    and UDim2.new(1, -22, 0.5, -10)
    or UDim2.new(0, 2, 0.5, -10)
local function toggleAutoWrite()
    autoWriteEnabled = not autoWriteEnabled
    _enabled = autoWriteEnabled
    if not autoWriteEnabled and clearAceCapture then
        clearAceCapture()
    end
    savedConfig.codeSniper = autoWriteEnabled
    saveConfig()
    _lastStatusMsg = nil
    AutoWriteButton.BackgroundColor3 = autoWriteEnabled and COLORS.Accent or COLORS.Control
    AutoWriteStroke.Transparency = autoWriteEnabled and 0.62 or 0.88
    AutoWriteKnob.BackgroundColor3 = autoWriteEnabled and COLORS.Window or COLORS.White
    AutoWriteKnob.Position = autoWriteEnabled
        and UDim2.new(1, -22, 0.5, -10)
        or UDim2.new(0, 2, 0.5, -10)
    if ConsoleOutput then
        if autoWriteEnabled then
            local scanningLine = '<font color="' .. CONSOLE_COLORS.Amber .. '">&gt;</font> '
                .. '<font color="' .. CONSOLE_COLORS.Dim .. '">scanning for codes...</font>'
            ConsoleOutput.Text = scanningLine
            for _, featureName in ipairs({"Auto submit", "Riddle solver", "Retype invalid"}) do
                if featureStates[featureName] then
                    appendConsoleStatus(featureName, true)
                end
            end
        else
            ConsoleOutput.Text = '<font color="' .. CONSOLE_COLORS.Dim .. '">status:</font> '
                .. '<font color="' .. CONSOLE_COLORS.Red .. '">OFF</font>\n'
                .. '<font color="' .. CONSOLE_COLORS.Dim .. '">code sniper paused</font>'
        end
        scrollConsoleToBottom()
    end
end
AutoWriteButton.MouseButton1Click:Connect(toggleAutoWrite)
if UserInputService.TouchEnabled then
    -- Keep the visual switch compact while giving it a finger-sized hit area.
    local AutoWriteTouchTarget = Instance.new("TextButton")
    AutoWriteTouchTarget.Name = "AutoWriteTouchTarget"
    AutoWriteTouchTarget.Size = UDim2.fromOffset(62, 62)
    AutoWriteTouchTarget.Position = UDim2.new(1, -70, 0, 1)
    AutoWriteTouchTarget.BackgroundTransparency = 1
    AutoWriteTouchTarget.Text = ""
    AutoWriteTouchTarget.AutoButtonColor = false
    AutoWriteTouchTarget.ZIndex = 10
    AutoWriteTouchTarget.Parent = Header
    AutoWriteTouchTarget.Activated:Connect(toggleAutoWrite)
end
local HeaderAccent = Instance.new("Frame")
HeaderAccent.Name = "TitleDivider"
HeaderAccent.Size = UDim2.new(1, -34, 0, 1)
HeaderAccent.Position = UDim2.fromOffset(17, 54)
HeaderAccent.BackgroundColor3 = COLORS.White
HeaderAccent.BackgroundTransparency = 0.72
HeaderAccent.BorderSizePixel = 0
HeaderAccent.Parent = Header
local Settings = Instance.new("Frame")
Settings.Name = "Settings"
Settings.Size = UDim2.new(1, 0, 0, 154)
Settings.Position = UDim2.fromOffset(0, 65)
Settings.BackgroundTransparency = 1
Settings.ZIndex = 3
Settings.Parent = Window
local function makeCard(name, position, size)
    local card = Instance.new("Frame")
    card.Name = name
    card.Position = position
    card.Size = size
    card.BackgroundColor3 = COLORS.Row
    card.BackgroundTransparency = 0.68
    card.BorderSizePixel = 0
    card.Parent = Settings
    addCorner(card, 9)
    addStroke(card, COLORS.White, 1, 0.76)
    return card
end
local function makeStateButton(parent, enabled, consoleName, onToggle)
    parent.Active = true
    featureStates[consoleName] = enabled
    local button = Instance.new("TextButton")
    button.Name = "State"
    button.Size = UDim2.fromOffset(42, 20)
    button.Position = UDim2.new(1, -50, 0.5, -10)
    button.BackgroundColor3 = enabled and COLORS.Accent or COLORS.Control
    button.BorderSizePixel = 0
    button.AutoButtonColor = false
    button.Text = enabled and "ON" or "OFF"
    button.TextSize = 8
    button.TextColor3 = enabled and COLORS.Window or COLORS.Dim
    button.Font = Enum.Font.GothamBold
    button.Parent = parent
    addCorner(button, 6)
    local outline = addStroke(button, COLORS.White, 1, enabled and 0.62 or 0.88)
    local state = enabled
    local function toggleState()
        state = not state
        featureStates[consoleName] = state
        button.Text = state and "ON" or "OFF"
        button.BackgroundColor3 = state and COLORS.Accent or COLORS.Control
        button.TextColor3 = state and COLORS.Window or COLORS.Dim
        outline.Transparency = state and 0.62 or 0.88
        if autoWriteEnabled then
            appendConsoleStatus(consoleName, state)
        end
        if onToggle then onToggle(state) end
    end
    button.MouseButton1Click:Connect(toggleState)
    parent.InputBegan:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1
        and input.UserInputType ~= Enum.UserInputType.Touch then
            return
        end
        local pointer = input.Position
        local buttonPosition = button.AbsolutePosition
        local buttonSize = button.AbsoluteSize
        local clickedButton = pointer.X >= buttonPosition.X
            and pointer.X <= buttonPosition.X + buttonSize.X
            and pointer.Y >= buttonPosition.Y
            and pointer.Y <= buttonPosition.Y + buttonSize.Y
        if not clickedButton then
            toggleState()
        end
    end)
    return button
end
local AutoCard = makeCard("AutoSubmit", UDim2.fromOffset(17, 0), UDim2.fromOffset(135, 50))
makeLabel(
    AutoCard,
    "Title",
    "Auto submit",
    UDim2.new(1, -58, 1, 0),
    UDim2.fromOffset(12, 0),
    11,
    COLORS.White,
    Enum.Font.GothamMedium
)
makeStateButton(AutoCard, _autoAccept, "Auto submit", function(state)
    _autoAccept = state
    savedConfig.autoSubmit = state
    saveConfig()
end)
local AICard = makeCard("AIRiddles", UDim2.fromOffset(158, 0), UDim2.fromOffset(135, 50))
local AITitle = makeLabel(
    AICard,
    "Title",
    "Riddle solver",
    UDim2.new(1, -58, 1, 0),
    UDim2.fromOffset(12, 0),
    11,
    COLORS.White,
    Enum.Font.GothamMedium
)
makeStateButton(AICard, _riddleSolver, "Riddle solver", function(state)
    _riddleSolver = state
    savedConfig.riddleSolver = state
    saveConfig()
end)
local DelayCard = makeCard("SubmitAfter", UDim2.fromOffset(17, 57), UDim2.fromOffset(276, 43))
makeLabel(
    DelayCard,
    "Title",
    "Submit after msgs",
    UDim2.fromOffset(145, 43),
    UDim2.fromOffset(12, 0),
    11,
    COLORS.White,
    Enum.Font.GothamMedium
)
local CounterShell = Instance.new("Frame")
CounterShell.Name = "Counter"
CounterShell.Size = UDim2.fromOffset(96, 31)
CounterShell.Position = UDim2.new(1, -105, 0.5, -15)
CounterShell.Backgrou
