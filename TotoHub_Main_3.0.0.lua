--==================================================
-- TOTO HUB - MAIN
-- ซ้าย: ปุ่มกดทำงานครั้งเดียว + ออโต้ทั้ง 4 / ขวา: ผู้เล่น (ความเร็ว, ESP ผู้เล่น, ESP อาหาร)
-- เวอร์ชัน 2.4.0: ขยายแผงให้ใหญ่ขึ้นอ่านง่าย + เพิ่มสวิตช์ สแกนอัตโนมัติ / กินน้ำอัตโนมัติ / กินอาหารอัตโนมัติ
--==================================================

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

--==================================================
-- SETTINGS
--==================================================

local WAIT_TIMEOUT = 3 -- รอหา remote/ของสูงสุดกี่วินาที
local BITE_INTERVAL = 0.1 -- ช่วงเวลาระหว่างการกัดอัตโนมัติแต่ละครั้ง (วินาที)
local SNIFF_INTERVAL = 1 -- ช่วงเวลาระหว่างการสแกนอัตโนมัติแต่ละครั้ง (วินาที)
local DRINK_INTERVAL = 1 -- ช่วงเวลาระหว่างการกินน้ำอัตโนมัติแต่ละครั้ง (วินาที)
local EAT_INTERVAL = 1 -- ช่วงเวลาระหว่างการกินอาหารอัตโนมัติแต่ละครั้ง (วินาที)

-- ความเร็วผู้เล่น
local MIN_SPEED = 1
local MAX_SPEED = 300
local SPEED_STEP = 5
local ESP_NEAR_DISTANCE = 50
local LOGO_IMAGE = "rbxassetid://83084419596017"

-- ESP อาหาร -----------------------------------------
-- 1) เส้นทางใน workspace ที่เก็บอาหาร (ทุกชิ้นข้างในจะถูกมาร์ก)
local FOOD_PATHS = {
	{ "Map", "Details", "Essentials", "DownGrass" }, -- หญ้า
	-- { "Map", "Details", "Essentials", "ชื่อโฟลเดอร์เนื้อ" }, -- เพิ่มได้ตามต้องการ
}

-- 2) คำในชื่อที่ถือว่าเป็นอาหาร (ตัวพิมพ์เล็กใหญ่ไม่สนใจ) แก้ให้ตรงกับเกมได้
local FOOD_KEYWORDS = { "meat", "carcass", "corpse", "food", "fruit", "berry", "fish" }

local FOOD_MAX_MARKERS = 10 -- แสดงอาหารที่ใกล้สุดกี่ชิ้น
local FOOD_MAX_DISTANCE = 600 -- ไกลสุดกี่ studs
local FOOD_REFRESH_SECONDS = 10 -- สแกนหาอาหารใหม่ทุกกี่วินาที

-- Blue theme
local COLOR_BG = Color3.fromRGB(10, 25, 60)
local COLOR_MAIN = Color3.fromRGB(30, 130, 255)
local COLOR_DARK = Color3.fromRGB(20, 60, 140)
local COLOR_PRESS = Color3.fromRGB(120, 190, 255)
local COLOR_LIGHT = Color3.fromRGB(150, 205, 255)
local COLOR_WHITE = Color3.new(1, 1, 1)

--==================================================
-- CLEANUP (รันซ้ำได้ ของเก่าจะถูกลบ)
--==================================================

if _G.TotoMainCleanup then
	pcall(_G.TotoMainCleanup)
end

local connections = {}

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
		TextColor3 = COLOR_WHITE,
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		Text = text,
	}, parent)
	style(button, 10)
	return button
end

local function makeLabel(parent, text, position, size, textSize)
	return create("TextLabel", {
		Size = size,
		Position = position,
		BackgroundTransparency = 1,
		TextColor3 = COLOR_LIGHT,
		Font = Enum.Font.GothamBold,
		TextSize = textSize or 14,
		TextWrapped = true,
		Text = text,
	}, parent)
end

--==================================================
-- STATE
--==================================================

local locked = true
local busy = false

local speedValue = 20
local speedActive = false

local espPlayersOn = false
local espFoodOn = false

local playerEsp = {}
local espConnections = {}

local foodCandidates = {}
local foodMarkers = {}
local foodToken = 0

--==================================================
-- GUI LAYOUT
--==================================================

local gui = create("ScreenGui", {
	Name = "TotoMain",
	ResetOnSpawn = false,
}, playerGui)

-- ปุ่ม T เปิด/ปิดทั้งหมด
local toggleGuiButton = create("TextButton", {
	Name = "ToggleGui",
	Size = UDim2.fromOffset(44, 44),
	Position = UDim2.new(0, 10, 0.5, -22),
	BackgroundColor3 = COLOR_MAIN,
	TextColor3 = COLOR_WHITE,
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	Text = LOGO_IMAGE == "" and "T" or "",
}, gui)
style(toggleGuiButton, 22)

if LOGO_IMAGE ~= "" then
	create("ImageLabel", {
		Name = "Logo",
		Size = UDim2.new(1, -10, 1, -10),
		Position = UDim2.fromOffset(5, 5),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Image = LOGO_IMAGE,
		Active = false,
	}, toggleGuiButton)
end

-- กรอบรวม (ลากทีเดียวขยับทั้งสองแผง)
local root = create("Frame", {
	Name = "Root",
	Size = UDim2.fromOffset(486, 340),
	Position = UDim2.new(0, 64, 0.5, -170),
	BackgroundTransparency = 1,
}, gui)

-- แผงซ้าย: Toto
local leftPanel = create("Frame", {
	Name = "LeftPanel",
	Size = UDim2.fromOffset(290, 340),
	Position = UDim2.fromOffset(0, 0),
	BackgroundColor3 = COLOR_BG,
	BackgroundTransparency = 0.1,
}, root)
style(leftPanel, 12)

local drinkButton = makeButton(leftPanel, "กินน้ำ", UDim2.fromOffset(10, 34), UDim2.fromOffset(270, 40), COLOR_MAIN)
local eatButton = makeButton(leftPanel, "กินหญ้า/เนื้อ", UDim2.fromOffset(10, 80), UDim2.fromOffset(270, 40), COLOR_MAIN)
local autoBiteButton = makeButton(leftPanel, "กัดอัตโนมัติ: ปิด", UDim2.fromOffset(10, 126), UDim2.fromOffset(270, 36), COLOR_DARK)
local autoSniffButton = makeButton(leftPanel, "สแกนอัตโนมัติ: ปิด", UDim2.fromOffset(10, 168), UDim2.fromOffset(270, 36), COLOR_DARK)
local autoDrinkButton = makeButton(leftPanel, "กินน้ำอัตโนมัติ: ปิด", UDim2.fromOffset(10, 210), UDim2.fromOffset(270, 36), COLOR_DARK)
local autoEatButton = makeButton(leftPanel, "กินอาหารอัตโนมัติ: ปิด", UDim2.fromOffset(10, 252), UDim2.fromOffset(270, 36), COLOR_DARK)
local lockButton = makeButton(leftPanel, "LOCK: ON", UDim2.fromOffset(10, 294), UDim2.fromOffset(270, 32), COLOR_DARK)
local statusLabel = makeLabel(leftPanel, "พร้อมใช้งาน", UDim2.fromOffset(8, 328), UDim2.new(1, -16, 0, 30), 13)

-- แผงขวา: ผู้เล่น
local rightPanel = create("Frame", {
	Name = "RightPanel",
	Size = UDim2.fromOffset(196, 340),
	Position = UDim2.fromOffset(290, 0),
	BackgroundColor3 = COLOR_BG,
	BackgroundTransparency = 0.1,
	ClipsDescendants = true,
}, root)
style(rightPanel, 12)

create("TextLabel", {
	Size = UDim2.new(1, -44, 0, 30),
	Position = UDim2.fromOffset(8, 0),
	BackgroundTransparency = 1,
	TextColor3 = COLOR_LIGHT,
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	Text = "ผู้เล่น",
}, rightPanel)

local collapseButton = makeButton(rightPanel, "-", UDim2.new(1, -36, 0, 4), UDim2.fromOffset(30, 22), COLOR_DARK)

local content = create("Frame", {
	Name = "Content",
	Size = UDim2.new(1, 0, 1, -30),
	Position = UDim2.fromOffset(0, 30),
	BackgroundTransparency = 1,
}, rightPanel)

-- ความเร็ว: [-] [ค่า] [+]
local speedMinus = makeButton(content, "-", UDim2.fromOffset(10, 10), UDim2.fromOffset(40, 40), COLOR_DARK)

local speedBox = create("TextBox", {
	Name = "SpeedBox",
	Size = UDim2.fromOffset(70, 40),
	Position = UDim2.fromOffset(60, 10),
	BackgroundColor3 = COLOR_DARK,
	TextColor3 = COLOR_WHITE,
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	ClearTextOnFocus = false,
	Text = tostring(speedValue),
}, content)
style(speedBox, 8)

local speedPlus = makeButton(content, "+", UDim2.fromOffset(140, 10), UDim2.fromOffset(40, 40), COLOR_DARK)

local espPlayersButton = makeButton(content, "ESP ผู้เล่น: ปิด", UDim2.fromOffset(10, 60), UDim2.fromOffset(176, 44), COLOR_DARK)
local espFoodButton = makeButton(content, "ESP อาหาร: ปิด", UDim2.fromOffset(10, 114), UDim2.fromOffset(176, 44), COLOR_DARK)
local foodStatus = makeLabel(content, "", UDim2.fromOffset(8, 164), UDim2.new(1, -16, 0, 40), 12)

--==================================================
-- HELPERS (ตัวละคร / path)
--==================================================

local function setStatus(text)
	statusLabel.Text = text
end

local function getHumanoid()
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function getRootPart()
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

-- หาของตามลำดับชื่อ แบบรอได้ (ใช้กับ remote)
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

-- หาของตามลำดับชื่อ แบบไม่รอ (ใช้กับ ESP อาหาร)
local function findPath(start, names)
	local current = start

	for _, name in ipairs(names) do
		current = current:FindFirstChild(name)
		if not current then
			return nil
		end
	end

	return current
end

--==================================================
-- ACTIONS ซ้าย (กดทีเดียว ส่งคำสั่งครั้งเดียว)
--==================================================

local function flash(button)
	local original = button.BackgroundColor3
	button.BackgroundColor3 = COLOR_PRESS

	task.delay(0.15, function()
		if button.Parent then
			button.BackgroundColor3 = original
		end
	end)
end

local function getRemote(remoteName)
	local character = player.Character
	if not character then
		return nil, "Character"
	end

	return waitPath(character, { "CreatureConfigs", "BaseMoveScript", "ClientRemotes", remoteName })
end

local function runAction(button, doAction)
	if busy then
		return
	end

	busy = true
	flash(button)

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
	setStatus("ส่งคำสั่งกินน้ำแล้ว")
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
	setStatus("ส่งคำสั่งกินแล้ว")
end

drinkButton.Activated:Connect(function()
	runAction(drinkButton, drink)
end)

eatButton.Activated:Connect(function()
	runAction(eatButton, eat)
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
-- ออโต้เพิ่มเติม (สแกน / กินน้ำ / กินอาหาร) แบบสวิตช์เปิด-ปิด วนซ้ำเอง
--==================================================

local function updateSwitchButton(button, textPrefix, state)
	if state then
		button.Text = textPrefix .. ": เปิด"
		button.BackgroundColor3 = COLOR_MAIN
	else
		button.Text = textPrefix .. ": ปิด"
		button.BackgroundColor3 = COLOR_DARK
	end
end

-- สร้างสวิตช์ออโต้แบบใช้ซ้ำได้ (ส่ง remote ซ้ำๆ ตามช่วงเวลา)
local function makeAutoSwitch(button, textPrefix, interval, fire)
	local active = false
	local token = 0

	button.Activated:Connect(function()
		active = not active
		token += 1
		local myToken = token

		updateSwitchButton(button, textPrefix, active)

		if not active then
			setStatus(textPrefix .. ": ปิดแล้ว")
			return
		end

		setStatus(textPrefix .. ": เปิด")

		task.spawn(function()
			while active and token == myToken do
				pcall(fire)
				task.wait(interval)
			end
		end)
	end)

	-- คืนฟังก์ชันสั่งปิดสำหรับ cleanup
	return function()
		if active then
			active = false
			token += 1
			updateSwitchButton(button, textPrefix, false)
		end
	end
end

local function sniffOnce()
	local remote, missing = getRemote("Sniff")
	if not remote then
		setStatus("สแกนอัตโนมัติ รอตัวละคร... (ไม่พบ: " .. tostring(missing) .. ")")
		return
	end

	remote:FireServer()
end

local function drinkOnce()
	local remote, missing = getRemote("Drink")
	if not remote then
		setStatus("กินน้ำอัตโนมัติ รอตัวละคร... (ไม่พบ: " .. tostring(missing) .. ")")
		return
	end

	remote:FireServer(true)
end

local function eatOnce()
	local remote, missing = getRemote("Eat")
	if not remote then
		setStatus("กินอาหารอัตโนมัติ รอตัวละคร... (ไม่พบ: " .. tostring(missing) .. ")")
		return
	end

	local grass, missingGrass = waitPath(workspace, { "Map", "Details", "Essentials", "DownGrass", "DownGrass" })
	if not grass then
		setStatus("กินอาหารอัตโนมัติ รออาหาร... (ไม่พบ: " .. tostring(missingGrass) .. ")")
		return
	end

	remote:FireServer(grass)
end

local stopAutoSniff = makeAutoSwitch(autoSniffButton, "สแกนอัตโนมัติ", SNIFF_INTERVAL, sniffOnce)
local stopAutoDrink = makeAutoSwitch(autoDrinkButton, "กินน้ำอัตโนมัติ", DRINK_INTERVAL, drinkOnce)
local stopAutoEat = makeAutoSwitch(autoEatButton, "กินอาหารอัตโนมัติ", EAT_INTERVAL, eatOnce)

--==================================================
-- ความเร็วผู้เล่น
--==================================================

local function setSpeed(value)
	speedValue = math.clamp(math.floor(value + 0.5), MIN_SPEED, MAX_SPEED)
	speedActive = true
	speedBox.Text = tostring(speedValue)

	local humanoid = getHumanoid()
	if humanoid then
		humanoid.WalkSpeed = speedValue
	end
end

connect(player.CharacterAdded, function(character)
	character:WaitForChild("Humanoid", 5)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if speedActive and humanoid then
		humanoid.WalkSpeed = speedValue
		humanoid:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
			if speedActive and humanoid.WalkSpeed ~= speedValue then
				humanoid.WalkSpeed = speedValue
			end
		end)
	end
end)

-- เริ่มต้นแสดงความเร็วปัจจุบันของตัวละคร (ยังไม่แก้จนกว่าจะกดปุ่ม)
do
	local humanoid = getHumanoid()
	if humanoid then
		speedValue = math.clamp(math.floor(humanoid.WalkSpeed + 0.5), MIN_SPEED, MAX_SPEED)
		speedBox.Text = tostring(speedValue)
	end
end

speedMinus.Activated:Connect(function()
	setSpeed(speedValue - SPEED_STEP)
end)

speedPlus.Activated:Connect(function()
	setSpeed(speedValue + SPEED_STEP)
end)

speedBox.FocusLost:Connect(function()
	local typed = tonumber(speedBox.Text)
	if typed then
		setSpeed(typed)
	else
		speedBox.Text = tostring(speedValue)
	end
end)

--==================================================
-- ESP ผู้เล่น
--==================================================

local function removePlayerEsp(plr)
	local data = playerEsp[plr]
	if not data then
		return
	end

	for _, obj in ipairs(data.objects) do
		pcall(function()
			obj:Destroy()
		end)
	end

	playerEsp[plr] = nil
end

local function addPlayerEsp(plr)
	removePlayerEsp(plr)

	if plr == player then
		return
	end

	local character = plr.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if not rootPart then
		return
	end

	local tag = create("BillboardGui", {
		Adornee = rootPart,
		AlwaysOnTop = true,
		Size = UDim2.fromOffset(120, 18),
		StudsOffset = Vector3.new(0, 3.5, 0),
	}, playerGui)

	local label = create("TextLabel", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		TextColor3 = COLOR_WHITE,
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		TextStrokeTransparency = 0.4,
		Text = plr.DisplayName,
	}, tag)

	playerEsp[plr] = {
		objects = { tag },
		label = label,
		root = rootPart,
		name = plr.DisplayName,
	}
end

local function clearEspConnections()
	for _, connection in ipairs(espConnections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	espConnections = {}
end

local function hookPlayer(plr)
	if plr == player then
		return
	end

	addPlayerEsp(plr)

	table.insert(espConnections, plr.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 5)
		if espPlayersOn then
			addPlayerEsp(plr)
		end
	end))
end

local function setEspPlayers(state)
	espPlayersOn = state

	if state then
		espPlayersButton.Text = "ESP ผู้เล่น: เปิด"
		espPlayersButton.BackgroundColor3 = COLOR_MAIN

		for _, plr in ipairs(Players:GetPlayers()) do
			hookPlayer(plr)
		end

		table.insert(espConnections, Players.PlayerAdded:Connect(hookPlayer))
		table.insert(espConnections, Players.PlayerRemoving:Connect(removePlayerEsp))
	else
		espPlayersButton.Text = "ESP ผู้เล่น: ปิด"
		espPlayersButton.BackgroundColor3 = COLOR_DARK

		clearEspConnections()

		for plr in pairs(playerEsp) do
			removePlayerEsp(plr)
		end
	end
end

espPlayersButton.Activated:Connect(function()
	setEspPlayers(not espPlayersOn)
end)

--==================================================
-- ESP อาหาร
--==================================================

-- แปลงของที่เจอให้เป็น Part ที่ใช้ชี้ตำแหน่งได้
local function toPart(instance)
	if instance:IsA("BasePart") then
		return instance
	end

	if instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
	end

	return nil
end

local function collectFood()
	local found = {}
	local seen = {}

	local function add(instance)
		local part = toPart(instance)
		if part and not seen[part] then
			seen[part] = true
			table.insert(found, { part = part, name = instance.Name })
		end
	end

	-- 1) จากเส้นทางที่กำหนด
	for _, path in ipairs(FOOD_PATHS) do
		local folder = findPath(workspace, path)

		if folder then
			if folder:IsA("BasePart") or folder:IsA("Model") then
				add(folder)
			end

			for _, child in ipairs(folder:GetChildren()) do
				add(child)
			end
		end
	end

	-- 2) จากคำในชื่อ (สแกนทั้ง workspace แบบเว้นจังหวะไม่ให้กระตุก)
	local count = 0

	for _, instance in ipairs(workspace:GetDescendants()) do
		count += 1
		if count % 3000 == 0 then
			task.wait()
		end

		if instance:IsA("BasePart") or instance:IsA("Model") then
			local lowerName = string.lower(instance.Name)

			for _, keyword in ipairs(FOOD_KEYWORDS) do
				if string.find(lowerName, keyword, 1, true) then
					add(instance)
					break
				end
			end
		end
	end

	return found
end

local function createFoodMarker()
	local tag = create("BillboardGui", {
		AlwaysOnTop = true,
		Size = UDim2.fromOffset(100, 14),
		StudsOffset = Vector3.new(0, 2, 0),
		Enabled = false,
	}, playerGui)

	-- ไม่มีกรอบพื้นหลัง ใช้ขอบตัวอักษรช่วยให้อ่านง่าย
	local label = create("TextLabel", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		TextColor3 = COLOR_LIGHT,
		Font = Enum.Font.GothamBold,
		TextSize = 10,
		TextStrokeTransparency = 0.3,
		Text = "",
	}, tag)

	return { tag = tag, label = label }
end

local function clearFoodMarkers()
	for _, marker in ipairs(foodMarkers) do
		pcall(function()
			marker.tag:Destroy()
		end)
	end
	foodMarkers = {}
end

local function updateFoodMarkers()
	local myRoot = getRootPart()
	if not myRoot then
		return
	end

	local origin = myRoot.Position
	local nearby = {}

	for _, item in ipairs(foodCandidates) do
		if item.part.Parent then
			local distance = (item.part.Position - origin).Magnitude

			if distance <= FOOD_MAX_DISTANCE then
				table.insert(nearby, { item = item, distance = distance })
			end
		end
	end

	table.sort(nearby, function(a, b)
		return a.distance < b.distance
	end)

	for index = 1, FOOD_MAX_MARKERS do
		local marker = foodMarkers[index]
		local entry = nearby[index]

		if marker then
			if entry then
				marker.tag.Adornee = entry.item.part
				marker.label.Text = string.format("%s  %d", entry.item.name, entry.distance)
				marker.tag.Enabled = true
			else
				marker.tag.Enabled = false
			end
		end
	end

	foodStatus.Text = "อาหารใกล้ตัว: " .. math.min(#nearby, FOOD_MAX_MARKERS) .. " (พบทั้งหมด " .. #foodCandidates .. ")"
end

local function setEspFood(state)
	espFoodOn = state
	foodToken += 1
	local token = foodToken

	if not state then
		espFoodButton.Text = "ESP อาหาร: ปิด"
		espFoodButton.BackgroundColor3 = COLOR_DARK
		foodStatus.Text = ""
		clearFoodMarkers()
		foodCandidates = {}
		return
	end

	espFoodButton.Text = "ESP อาหาร: เปิด"
	espFoodButton.BackgroundColor3 = COLOR_MAIN
	foodStatus.Text = "กำลังสแกนหาอาหาร..."

	clearFoodMarkers()
	for _ = 1, FOOD_MAX_MARKERS do
		table.insert(foodMarkers, createFoodMarker())
	end

	-- สแกนหาอาหารตอนเปิด แล้วสแกนใหม่เป็นระยะ
	task.spawn(function()
		while espFoodOn and token == foodToken do
			local found = collectFood()

			if not (espFoodOn and token == foodToken) then
				return
			end

			foodCandidates = found

			if #found == 0 then
				foodStatus.Text = "ไม่พบอาหาร (แก้ FOOD_PATHS / FOOD_KEYWORDS)"
			end

			local waited = 0
			while espFoodOn and token == foodToken and waited < FOOD_REFRESH_SECONDS do
				task.wait(0.5)
				waited += 0.5

				if #foodCandidates > 0 then
					updateFoodMarkers()
				end
			end
		end
	end)
end

espFoodButton.Activated:Connect(function()
	setEspFood(not espFoodOn)
end)

--==================================================
-- LOOPS (ความเร็ว + ป้ายชื่อผู้เล่น)
--==================================================

local accumulator = 0

connect(RunService.Heartbeat, function(dt)
	accumulator += dt

	if accumulator < 0.05 then
		return
	end

	accumulator = 0

	-- คงความเร็วทุกเฟรมเพื่อไม่ให้เกมหรือการเกิดใหม่รีเซ็ตค่า
	if speedActive then
		local humanoid = getHumanoid()
		if humanoid then
			humanoid.WalkSpeed = speedValue
		end
	end

	-- อัปเดตระยะห่างของ ESP ผู้เล่น
	if espPlayersOn then
		local myRoot = getRootPart()

		for plr, data in pairs(playerEsp) do
			if not data.root.Parent then
				removePlayerEsp(plr)
			elseif myRoot then
				local distance = (data.root.Position - myRoot.Position).Magnitude
				if distance <= ESP_NEAR_DISTANCE then
					data.label.Text = data.name
				else
					data.label.Text = string.format("%s  %d", data.name, distance)
				end
			end
		end
	end
end)

--==================================================
-- ยุบ/ขยายแผงผู้เล่น
--==================================================

local collapsed = false

collapseButton.Activated:Connect(function()
	collapsed = not collapsed

	content.Visible = not collapsed
	collapseButton.Text = collapsed and "+" or "-"
	rightPanel.Size = UDim2.fromOffset(196, collapsed and 34 or 340)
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

-- ลากทั้งสองแผงพร้อมกัน (จับที่พื้นหลัง/หัวข้อ)
makeDraggable(root, leftPanel, nil)
makeDraggable(root, rightPanel, nil)

-- ปุ่ม T: กดสั้น = เปิด/ปิดทั้งหมด, ลาก (เมื่อปลดล็อก) = ย้ายปุ่ม
makeDraggable(toggleGuiButton, toggleGuiButton, function()
	root.Visible = not root.Visible
end)

--==================================================
-- CLEANUP FUNCTION
--==================================================

_G.TotoMainCleanup = function()
	autoBite = false
	biteToken += 1
	stopAutoSniff()
	stopAutoDrink()
	stopAutoEat()
	espFoodOn = false
	foodToken += 1
	espPlayersOn = false

	clearEspConnections()

	for plr in pairs(playerEsp) do
		removePlayerEsp(plr)
	end

	clearFoodMarkers()

	for _, connection in ipairs(connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end

	pcall(function()
		gui:Destroy()
	end)
end
