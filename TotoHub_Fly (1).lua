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

-- ท่าบินที่สร้างด้วยโค้ดเอง (ตัวละคร R15) ไม่ต้องใช้อนิเมชัน ID
local POSE_SPEED = 8 -- ความเร็วเปลี่ยนท่า (ยิ่งมากยิ่งเปลี่ยนเร็ว)
local FOLLOW_CAMERA_PITCH = false -- true = ตัวเอียงตามกล้องเวลามองขึ้น/ลง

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
	Text = "ท่า: ยังไม่ได้บิน",
}, panel)

--==================================================
-- FLY
--==================================================

-- ท่าบิน: ปรับข้อต่อ Motor6D ของ R15 ด้วยโค้ด
-- idle = อยู่กับที่ (เลี้ยวซ้าย/ขวา ขึ้น ลง ใช้ท่านี้ ไม่เอียง)
-- forward = เดินหน้า / backward = ถอยหลัง
-- มุมเป็นองศา {x, y, z} ของแต่ละข้อต่อ  lean = เอียงทั้งตัว (บวก = ไปข้างหน้า)
local POSES = {
	idle = {
		lean = 0,
		joints = {
			Neck = { 0, 0, 0 },
			Waist = { 0, 0, 0 },
			RightShoulder = { 8, 0, 20 },
			LeftShoulder = { 8, 0, -20 },
			RightElbow = { 20, 0, 0 },
			LeftElbow = { 20, 0, 0 },
			RightHip = { 0, 0, 4 },
			LeftHip = { 0, 0, -4 },
			RightKnee = { -14, 0, 0 },
			LeftKnee = { -14, 0, 0 },
		},
	},
	forward = {
		lean = 60,
		joints = {
			Neck = { 28, 0, 0 },
			Waist = { 6, 0, 0 },
			RightShoulder = { -40, 0, 10 },
			LeftShoulder = { -40, 0, -10 },
			RightElbow = { 6, 0, 0 },
			LeftElbow = { 6, 0, 0 },
			RightHip = { -22, 0, 0 },
			LeftHip = { -22, 0, 0 },
			RightKnee = { -22, 0, 0 },
			LeftKnee = { -22, 0, 0 },
		},
	},
	backward = {
		lean = -20,
		joints = {
			Neck = { -16, 0, 0 },
			Waist = { -4, 0, 0 },
			RightShoulder = { 40, 0, 25 },
			LeftShoulder = { 40, 0, -25 },
			RightElbow = { 30, 0, 0 },
			LeftElbow = { 30, 0, 0 },
			RightHip = { 16, 0, 0 },
			LeftHip = { 16, 0, 0 },
			RightKnee = { -24, 0, 0 },
			LeftKnee = { -24, 0, 0 },
		},
	},
}

local POSE_LABELS = {
	idle = "อยู่กับที่",
	forward = "เดินหน้า",
	backward = "ถอยหลัง",
}

local joints = {}
local poseCurrent = {}
local leanCurrent = 0
local lastFlat = Vector3.new(0, 0, -1)
local poseName = "idle"

local function setupPose(character)
	joints = {}
	poseCurrent = {}
	leanCurrent = 0
	poseName = "idle"

	local count = 0

	for jointName in pairs(POSES.idle.joints) do
		local motor = character:FindFirstChild(jointName, true)
		if motor and motor:IsA("Motor6D") then
			joints[jointName] = { motor = motor, c0 = motor.C0 }
			poseCurrent[jointName] = { 0, 0, 0 }
			count += 1
		end
	end

	if count > 0 then
		animStatus.Text = "ท่า: อยู่กับที่"
	else
		animStatus.Text = "ไม่พบข้อต่อ R15 (ตัวละครไม่ใช่ R15?)"
	end
end

local function resetPose()
	for _, joint in pairs(joints) do
		pcall(function()
			joint.motor.C0 = joint.c0
		end)
	end

	joints = {}
	poseCurrent = {}
	leanCurrent = 0
end

local function updatePose(dt, state)
	if state ~= poseName then
		poseName = state
		animStatus.Text = "ท่า: " .. POSE_LABELS[state]
	end

	local pose = POSES[state]
	local alpha = 1 - math.exp(-dt * POSE_SPEED)
	local sway = math.sin(os.clock() * 2) * 3 -- แขนแกว่งเบาๆ ให้ดูลอย

	for jointName, joint in pairs(joints) do
		local target = pose.joints[jointName]
		local current = poseCurrent[jointName]

		for i = 1, 3 do
			current[i] += (target[i] - current[i]) * alpha
		end

		local z = current[3]
		if jointName == "RightShoulder" then
			z += sway
		elseif jointName == "LeftShoulder" then
			z -= sway
		end

		joint.motor.C0 = joint.c0 * CFrame.Angles(math.rad(current[1]), math.rad(current[2]), math.rad(z))
	end

	leanCurrent += (pose.lean - leanCurrent) * alpha
end

local function stopFly()
	if not flying then
		return
	end

	flying = false
	resetPose()
	animStatus.Text = "ท่า: ปิดอยู่"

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
	setupPose(character)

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

	flyConnection = RunService.RenderStepped:Connect(function(dt)
		if not flying or not root.Parent then
			return
		end

		local camera = workspace.CurrentCamera
		local direction = Vector3.zero
		local forwardInput = false
		local backwardInput = false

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

			local forwardAmount = moveDirection:Dot(flatLook)
			if forwardAmount > 0.3 then
				forwardInput = true
			elseif forwardAmount < -0.3 then
				backwardInput = true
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
				backwardInput = true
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

		-- เลือกท่า: เดินหน้า / ถอยหลัง นอกนั้น (ซ้าย ขวา ขึ้น ลง) ใช้ท่าอยู่กับที่
		local poseState = "idle"
		if forwardInput and not backwardInput then
			poseState = "forward"
		elseif backwardInput and not forwardInput then
			poseState = "backward"
		end

		updatePose(dt, poseState)

		local lean = CFrame.Angles(math.rad(-leanCurrent), 0, 0)

		if FOLLOW_CAMERA_PITCH then
			bodyGyro.CFrame = camera.CFrame * lean
		else
			-- หันตามกล้องแค่ซ้าย/ขวา ไม่เอียงตามการมองขึ้น/ลง
			local look = camera.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude > 0.01 then
				lastFlat = flat.Unit
			end

			bodyGyro.CFrame = CFrame.lookAt(root.Position, root.Position + lastFlat) * lean
		end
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
