--==================================================
-- TOTO HUB - ACTIONS (ปุ่มกดครั้งเดียว: ดื่มน้ำ / กินหญ้า)
--==================================================

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

--==================================================
-- SETTINGS
--==================================================

local WAIT_TIMEOUT = 3 -- รอหาของสูงสุดกี่วินาที
local BITE_INTERVAL = 0.1 -- ช่วงเวลาระหว่างการกัดอัตโนมัติแต่ละครั้ง (วินาที)

-- Blue theme
local COLOR_BG = Color3.fromRGB(10, 25, 60)
local COLOR_MAIN = Color3.fromRGB(30, 130, 255)
local COLOR_DARK = Color3.fromRGB(20, 60, 140)
local COLOR_PRESS = Color3.fromRGB(120, 190, 255)
local COLOR_LIGHT = Color3.fromRGB(150, 205, 255)

--==================================================
-- STATE / CLEANUP
--==================================================

local locked = true
local connections = {}

if _G.TotoActionsCleanup then
	pcall(_G.TotoActionsCleanup)
end

local function connect(signal, callback)
	local connection = signal:Connect(callback)
	table.insert(connections, connection)
	return connection
end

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

local function makeButton(parent, text, position, size, color)
	local button = create("TextButton", {
		Size = size,
		Position = position,
		BackgroundColor3 = color,
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		Text = text,
	}, parent)
	style(button, 10)
	return button
end

--==================================================
-- GUI
--==================================================

local gui = create("ScreenGui", {
	Name = "TotoActions",
	ResetOnSpawn = false,
}, playerGui)

-- ปุ่มเปิด/ปิดแผง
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

-- แผงควบคุม
local panel = create("Frame", {
	Name = "Panel",
	Size = UDim2.fromOffset(190, 254),
	Position = UDim2.new(0, 64, 0.5, -127),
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

local drinkButton = makeButton(panel, "ดื่มน้ำ", UDim2.fromOffset(10, 38), UDim2.fromOffset(170, 40), COLOR_MAIN)
local eatButton = makeButton(panel, "กินหญ้า", UDim2.fromOffset(10, 86), UDim2.fromOffset(170, 40), COLOR_MAIN)
local autoBiteButton = makeButton(panel, "กัดอัตโนมัติ: ปิด", UDim2.fromOffset(10, 134), UDim2.fromOffset(170, 40), COLOR_DARK)
local lockButton = makeButton(panel, "LOCK: ON", UDim2.fromOffset(10, 182), UDim2.fromOffset(170, 34), COLOR_DARK)

local statusLabel = create("TextLabel", {
	Name = "Status",
	Size = UDim2.new(1, -16, 0, 26),
	Position = UDim2.fromOffset(8, 222),
	BackgroundTransparency = 1,
	TextColor3 = COLOR_LIGHT,
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextWrapped = true,
	Text = "พร้อมใช้งาน",
}, panel)

--==================================================
-- ACTIONS (กดทีเดียว ส่งคำสั่งครั้งเดียว)
--==================================================

local function setStatus(text)
	statusLabel.Text = text
end

-- เอฟเฟกต์กดปุ่มสั้นๆ
local function flash(button, color)
	button.BackgroundColor3 = COLOR_PRESS

	task.delay(0.15, function()
		if button.Parent then
			button.BackgroundColor3 = color
		end
	end)
end

-- หาของตามลำดับชื่อ (รอได้ไม่เกิน WAIT_TIMEOUT ต่อชั้น)
local function waitPath(start, names)
	local current = start

	for _, name in ipairs(names) do
		current = current:WaitForChild(name, WAIT_TIMEOUT)
		if not current then
			return nil, name
		end
	end

	return current
end

-- หา remote ของตัวละคร: Character > CreatureConfigs > BaseMoveScript > ClientRemotes > <ชื่อ>
local function getRemote(remoteName)
	local character = player.Character
	if not character then
		return nil, "Character"
	end

	return waitPath(character, { "CreatureConfigs", "BaseMoveScript", "ClientRemotes", remoteName })
end

local busy = false

local function runAction(button, color, doAction)
	if busy then
		return
	end

	busy = true
	flash(button, color)

	task.spawn(function()
		local ok, err = pcall(doAction)

		if not ok then
			setStatus("เกิดข้อผิดพลาด")
			warn("[Toto] " .. tostring(err))
		end

		busy = false
	end)
end

local function drink()
	local remote, missing = getRemote("Drink")
	if not remote then
		setStatus("ไม่พบ: " .. tostring(missing))
		return
	end

	remote:FireServer(true)
	setStatus("ส่งคำสั่งดื่มน้ำแล้ว")
end

local function eat()
	local remote, missing = getRemote("Eat")
	if not remote then
		setStatus("ไม่พบ: " .. tostring(missing))
		return
	end

	local grass, missingGrass = waitPath(workspace, { "Map", "Details", "Essentials", "DownGrass", "DownGrass" })
	if not grass then
		setStatus("ไม่พบ: " .. tostring(missingGrass))
		return
	end

	remote:FireServer(grass)
	setStatus("ส่งคำสั่งกินหญ้าแล้ว")
end

drinkButton.Activated:Connect(function()
	runAction(drinkButton, COLOR_MAIN, drink)
end)

eatButton.Activated:Connect(function()
	runAction(eatButton, COLOR_MAIN, eat)
end)

-- กัดอัตโนมัติ (สวิตช์เปิด/ปิด): ส่งคำสั่ง AOE ซ้ำๆ ตามช่วงเวลาที่ตั้งไว้
local autoBite = false
local biteToken = 0

local function updateAutoBiteButton()
	if autoBite then
		autoBiteButton.Text = "กัดอัตโนมัติ: เปิด"
		autoBiteButton.BackgroundColor3 = COLOR_MAIN
	else
		autoBiteButton.Text = "กัดอัตโนมัติ: ปิด"
		autoBiteButton.BackgroundColor3 = COLOR_DARK
	end
end

local function setAutoBite(state)
	autoBite = state
	biteToken += 1
	local token = biteToken

	updateAutoBiteButton()

	if not state then
		setStatus("หยุดกัดอัตโนมัติแล้ว")
		return
	end

	setStatus("กัดอัตโนมัติ: เปิด")

	task.spawn(function()
		local remote

		while autoBite and token == biteToken do
			-- หา remote ใหม่ถ้ายังไม่มี หรือเกิดใหม่แล้ว remote เก่าหายไป
			if not remote or not remote.Parent then
				local missing
				remote, missing = getRemote("AOE")

				if not remote then
					setStatus("รอตัวละคร... (ไม่พบ: " .. tostring(missing) .. ")")
				elseif autoBite and token == biteToken then
					setStatus("กัดอัตโนมัติ: เปิด")
				end
			end

			if remote then
				pcall(function()
					remote:FireServer()
				end)
				task.wait(BITE_INTERVAL)
			else
				task.wait(1)
			end
		end
	end)
end

autoBiteButton.Activated:Connect(function()
	setAutoBite(not autoBite)
end)

--==================================================
-- LOCK / DRAG
--==================================================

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

local DRAG_DISTANCE = 8

-- ลาก "target" โดยกดที่ "handle" ใช้ได้เมื่อปลดล็อก
-- กดสั้นๆ (ไม่ลาก) = เรียก onTap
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

	connect(UserInputService.InputChanged, function(input)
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

-- ลากแผงโดยจับที่พื้นหลัง/หัวข้อ
makeDraggable(panel, panel, nil)

-- ปุ่ม T: กดสั้น = เปิด/ปิดแผง, ลาก (เมื่อปลดล็อก) = ย้ายปุ่ม
makeDraggable(toggleGuiButton, toggleGuiButton, function()
	panel.Visible = not panel.Visible
end)

--==================================================
-- CLEANUP FUNCTION
--==================================================

_G.TotoActionsCleanup = function()
	autoBite = false
	biteToken += 1

	for _, connection in ipairs(connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end

	pcall(function()
		gui:Destroy()
	end)
end
