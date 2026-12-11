--==================================================
-- TOTO HUB - FLY
--==================================================

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

--==================================================
-- SETTINGS
--==================================================

local SPEED = 60
local MIN_SPEED = 10
local MAX_SPEED = 300
local SPEED_STEP = 10

-- อนิเมชันตอนบิน (ตัวละคร R15) ใส่เลข ID ของอนิเมชัน ถ้าไม่ต้องการให้ใส่ 0
local ANIM_IDLE_ID = 140069019806916 -- ตอนอยู่กับที่
local ANIM_FORWARD_ID = 140069019806916 -- ตอนบินไปข้างหน้า (เปลี่ยนเป็น ID ท่าอื่นได้)

-- ท่าสำรอง: ถ้า ID ข้างบนเล่นไม่ได้ในเกมนี้ จะใช้ท่านี้แทน (อนิเมชันตกของ Roblox เอง เล่นได้ทุกเกม)
local ANIM_FALLBACK_ID = 507767968

-- Blue theme
local COLOR_BG = Color3.fromRGB(10, 25, 60)
local COLOR_MAIN = Color3.fromRGB(30, 130, 255)
local COLOR_DARK = Color3.fromRGB(20, 60, 140)
local COLOR_LIGHT = Color3.fromRGB(150, 205, 255)

--==================================================
-- STATE
--==================================================

local flying = false
local bodyVelocity
local bodyGyro
local flyConnection

--==================================================
-- GUI HELPERS
--==================================================

local function create(class, props, parent)
	local obj = Instance.new(class)
	for key, value in pairs(props) do
		obj[key] = value
	end
	obj.Parent = parent
	return obj
end

local function style(obj, radius)
	create("UICorner", { CornerRadius = UDim.new(0, radius) }, obj)
	create("UIStroke", { Color = COLOR_LIGHT, Thickness = 1.5 }, obj)
end

--==================================================
-- GUI (fixed position, not draggable)
--==================================================

local old = playerGui:FindFirstChild("TotoHub")
if old then
	old:Destroy()
end

local gui = create("ScreenGui", {
	Name = "TotoHub",
	ResetOnSpawn = false,
}, playerGui)

-- Button to show / hide the panel
local toggleGuiButton = create("TextButton", {
	Name = "ToggleGui",
	Size = UDim2.fromOffset(44, 44),
	Position = UDim2.new(0, 10, 0.5, -22),
	BackgroundColor3 = COLOR_MAIN,
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	Text = "T",
}, gui)
style(toggleGuiButton, 22)

-- Main panel
local panel = create("Frame", {
	Name = "Panel",
	Size = UDim2.fromOffset(190, 210),
	Position = UDim2.new(0, 64, 0.5, -105),
	BackgroundColor3 = COLOR_BG,
	BackgroundTransparency = 0.1,
}, gui)
style(panel, 12)

create("TextLabel", {
	Size = UDim2.new(1, 0, 0, 30),
	BackgroundTransparency = 1,
	TextColor3 = COLOR_LIGHT,
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	Text = "TOTO HUB",
}, panel)

local flyButton = create("TextButton", {
	Name = "FlyButton",
	Size = UDim2.fromOffset(170, 40),
	Position = UDim2.fromOffset(10, 38),
	BackgroundColor3 = COLOR_MAIN,
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	Text = "บิน",
}, panel)
style(flyButton, 10)

local minusButton = create("TextButton", {
	Name = "SpeedDown",
	Size = UDim2.fromOffset(40, 40),
	Position = UDim2.fromOffset(10, 90),
	BackgroundColor3 = COLOR_DARK,
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	Text = "-",
}, panel)
style(minusButton, 10)

local speedLabel = create("TextLabel", {
	Name = "SpeedLabel",
	Size = UDim2.fromOffset(70, 40),
	Position = UDim2.fromOffset(60, 90),
	BackgroundTransparency = 1,
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	Text = tostring(SPEED),
}, panel)

local plusButton = create("TextButton", {
	Name = "SpeedUp",
	Size = UDim2.fromOffset(40, 40),
	Position = UDim2.fromOffset(140, 90),
	BackgroundColor3 = COLOR_DARK,
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	Text = "+",
}, panel)
style(plusButton, 10)

local lockButton = create("TextButton", {
	Name = "LockButton",
	Size = UDim2.fromOffset(170, 34),
	Position = UDim2.fromOffset(10, 142),
	BackgroundColor3 = COLOR_DARK,
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	Text = "LOCK: ON",
}, panel)
style(lockButton, 10)

local animStatus = create("TextLabel", {
	Name = "AnimStatus",
	Size = UDim2.new(1, -12, 0, 22),
	Position = UDim2.fromOffset(6, 184),
	BackgroundTransparency = 1,
	TextColor3 = COLOR_LIGHT,
	Font = Enum.Font.GothamBold,
	TextSize = 11,
	TextWrapped = true,
	Text = "อนิเมชัน: ยังไม่ได้เริ่ม",
}, panel)

--==================================================
-- FLY
--==================================================

-- อนิเมชัน: idle = อยู่กับที่ / forward = บินไปข้างหน้า
local animTracks = {}
local currentAnim

local function stopAnimations()
	local seen = {}

	for _, track in pairs(animTracks) do
		if not seen[track] then
			seen[track] = true
			pcall(function()
				track:Stop(0.2)
				track:Destroy()
			end)
		end
	end

	animTracks = {}
	currentAnim = nil
end

local function loadAnimation(humanoid, id)
	if not id or id == 0 then
		return nil
	end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end

	local animation = Instance.new("Animation")
	animation.AnimationId = "rbxassetid://" .. id

	local ok, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)

	if not ok or not track then
		return nil
	end

	track.Priority = Enum.AnimationPriority.Action4
	track.Looped = true

	return track
end

local function setAnimation(state)
	if state == currentAnim then
		return
	end

	currentAnim = state

	local target = animTracks[state]

	for _, track in pairs(animTracks) do
		if track ~= target then
			track:Stop(0.2)
		end
	end

	if target and not target.IsPlaying then
		target:Play(0.2)
	end
end

local animToken = 0

local function startAnimations(humanoid)
	stopAnimations()

	animToken += 1
	local token = animToken

	animTracks.idle = loadAnimation(humanoid, ANIM_IDLE_ID)

	if ANIM_FORWARD_ID == ANIM_IDLE_ID then
		animTracks.forward = animTracks.idle
	else
		animTracks.forward = loadAnimation(humanoid, ANIM_FORWARD_ID)
	end

	animStatus.Text = "อนิเมชัน: กำลังโหลด..."
	setAnimation("idle")

	-- เช็คหลัง 1.5 วิ ว่าอนิเมชันโหลดได้จริงไหม (Length = 0 แปลว่าโหลดไม่ได้)
	task.delay(1.5, function()
		if token ~= animToken or not flying then
			return
		end

		local failed = false

		for name, track in pairs(animTracks) do
			if track.Length <= 0 then
				failed = true
			end
		end

		if next(animTracks) == nil then
			failed = true
		end

		if not failed then
			animStatus.Text = "อนิเมชัน: เล่นอยู่"
			return
		end

		-- ID เล่นไม่ได้ (มักเพราะเป็นของคนอื่น/ไม่ใช่ R15) -> ใช้ท่าสำรองของ Roblox
		warn("[Toto] อนิเมชัน ID " .. tostring(ANIM_IDLE_ID) .. " เล่นไม่ได้ในเกมนี้ ใช้ท่าสำรองแทน")

		local state = currentAnim or "idle"
		stopAnimations()

		local fallback = loadAnimation(humanoid, ANIM_FALLBACK_ID)
		if fallback then
			animTracks.idle = fallback
			animTracks.forward = fallback
			setAnimation(state)
			animStatus.Text = "อนิเมชัน: ID นี้เล่นไม่ได้ ใช้ท่าสำรอง"
		else
			animStatus.Text = "อนิเมชัน: เล่นไม่ได้เลย (ไม่พบ Animator)"
		end
	end)
end

local function stopFly()
	if not flying then
		return
	end

	flying = false
	stopAnimations()
	animStatus.Text = "อนิเมชัน: ปิดอยู่"

	if flyConnection then
		flyConnection:Disconnect()
		flyConnection = nil
	end

	if bodyVelocity then
		bodyVelocity:Destroy()
		bodyVelocity = nil
	end

	if bodyGyro then
		bodyGyro:Destroy()
		bodyGyro = nil
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.PlatformStand = false
	end

	flyButton.Text = "บิน"
	flyButton.BackgroundColor3 = COLOR_MAIN
end

local function startFly()
	if flying then
		return
	end

	local character = player.Character
	if not character then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root then
		return
	end

	flying = true
	humanoid.PlatformStand = true
	startAnimations(humanoid)

	bodyVelocity = create("BodyVelocity", {
		Name = "FlyVelocity",
		MaxForce = Vector3.new(math.huge, math.huge, math.huge),
		Velocity = Vector3.zero,
	}, root)

	bodyGyro = create("BodyGyro", {
		Name = "FlyGyro",
		MaxTorque = Vector3.new(math.huge, math.huge, math.huge),
		P = 9000,
		D = 500,
		CFrame = workspace.CurrentCamera.CFrame,
	}, root)

	flyConnection = RunService.RenderStepped:Connect(function()
		if not flying or not root.Parent then
			return
		end

		local camera = workspace.CurrentCamera
		local direction = Vector3.zero
		local forwardInput = false

		-- Mobile joystick
		local moveDirection = humanoid.MoveDirection
		if moveDirection.Magnitude > 0 then
			local look = camera.CFrame.LookVector
			local flatLook = Vector3.new(look.X, 0, look.Z)
			if flatLook.Magnitude > 0 then
				flatLook = flatLook.Unit
			end

			local right = camera.CFrame.RightVector
			local flatRight = Vector3.new(right.X, 0, right.Z)
			if flatRight.Magnitude > 0 then
				flatRight = flatRight.Unit
			end

			direction = look * moveDirection:Dot(flatLook) + flatRight * moveDirection:Dot(flatRight)

			if moveDirection:Dot(flatLook) > 0.3 then
				forwardInput = true
			end
		end

		-- PC keyboard
		if not UserInputService:GetFocusedTextBox() then
			if UserInputService:IsKeyDown(Enum.KeyCode.W) then
				direction += camera.CFrame.LookVector
				forwardInput = true
			end
			if UserInputService:IsKeyDown(Enum.KeyCode.S) then
				direction -= camera.CFrame.LookVector
			end
			if UserInputService:IsKeyDown(Enum.KeyCode.A) then
				direction -= camera.CFrame.RightVector
			end
			if UserInputService:IsKeyDown(Enum.KeyCode.D) then
				direction += camera.CFrame.RightVector
			end
			if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
				direction += Vector3.yAxis
			end
			if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then
				direction -= Vector3.yAxis
			end
		end

		if direction.Magnitude > 0 then
			bodyVelocity.Velocity = direction.Unit * SPEED
		else
			bodyVelocity.Velocity = Vector3.zero
		end

		bodyGyro.CFrame = camera.CFrame

		setAnimation(forwardInput and "forward" or "idle")
	end)

	flyButton.Text = "หยุด"
	flyButton.BackgroundColor3 = COLOR_DARK
end

local function toggleFly()
	if flying then
		stopFly()
	else
		startFly()
	end
end

--==================================================
-- SPEED
--==================================================

local function changeSpeed(amount)
	SPEED = math.clamp(SPEED + amount, MIN_SPEED, MAX_SPEED)
	speedLabel.Text = tostring(SPEED)
end

--==================================================
-- BUTTON EVENTS
--==================================================

flyButton.Activated:Connect(toggleFly)

plusButton.Activated:Connect(function()
	changeSpeed(SPEED_STEP)
end)

minusButton.Activated:Connect(function()
	changeSpeed(-SPEED_STEP)
end)

--==================================================
-- LOCK / DRAG
--==================================================

local locked = true
local DRAG_DISTANCE = 8

lockButton.Activated:Connect(function()
	locked = not locked

	if locked then
		lockButton.Text = "LOCK: ON"
		lockButton.BackgroundColor3 = COLOR_DARK
	else
		lockButton.Text = "LOCK: OFF"
		lockButton.BackgroundColor3 = COLOR_MAIN
	end
end)

-- Drag "target" by pressing on "handle". Works only when unlocked.
-- A short tap (no drag) calls onTap.
local function makeDraggable(target, handle, onTap)
	local pressed = false
	local dragStarted = false
	local dragInput
	local dragStart
	local startPosition

	handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			pressed = true
			dragStarted = false
			dragInput = input
			dragStart = input.Position
			startPosition = target.Position
		end
	end)

	handle.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch then
			dragInput = input
		end
	end)

	handle.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			if pressed and not dragStarted and onTap then
				onTap()
			end
			pressed = false
			dragStarted = false
			dragInput = nil
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if not pressed or locked or input ~= dragInput then
			return
		end

		local delta = input.Position - dragStart

		if delta.Magnitude >= DRAG_DISTANCE then
			dragStarted = true
		end

		if dragStarted then
			target.Position = UDim2.new(
				startPosition.X.Scale,
				startPosition.X.Offset + delta.X,
				startPosition.Y.Scale,
				startPosition.Y.Offset + delta.Y
			)
		end
	end)
end

-- Drag the panel by its background / title
makeDraggable(panel, panel, nil)

-- T button: tap = show/hide panel, drag (when unlocked) = move button
makeDraggable(toggleGuiButton, toggleGuiButton, function()
	panel.Visible = not panel.Visible
end)

-- Press E on PC to toggle fly
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or UserInputService:GetFocusedTextBox() then
		return
	end

	if input.KeyCode == Enum.KeyCode.E then
		toggleFly()
	end
end)

--==================================================
-- CHARACTER
--==================================================

local function onCharacter(character)
	stopFly()

	local humanoid = character:WaitForChild("Humanoid")
	humanoid.Died:Connect(stopFly)
end

player.CharacterAdded:Connect(onCharacter)

if player.Character then
	onCharacter(player.Character)
end
