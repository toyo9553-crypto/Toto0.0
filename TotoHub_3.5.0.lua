--==================================================
-- TOTO HUB 3.5.0 (ALL-IN-ONE)
-- แท็บ 1 หลัก     : กินน้ำ / กินหญ้า-เนื้อ / กัด-สแกน-กินน้ำ-กินอาหาร อัตโนมัติ
-- แท็บ 2 ช่วยเล่น : ESP ผู้เล่น / ESP แถบเลือด / ESP อาหาร
-- แท็บ 3 ผู้เล่น  : ความเร็ว / แรงโน้มถ่วง / ทะลุกำแพง
--==================================================

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

--==================================================
-- SETTINGS
--==================================================

local WAIT_TIMEOUT = 3
local BITE_INTERVAL = 0.1 -- ช่วงเวลากัดอัตโนมัติแต่ละครั้ง (วินาที)
local SNIFF_INTERVAL = 1 -- ช่วงเวลาสแกนอัตโนมัติแต่ละครั้ง
local DRINK_INTERVAL = 1 -- ช่วงเวลากินน้ำอัตโนมัติแต่ละครั้ง
local EAT_INTERVAL = 1 -- ช่วงเวลากินอาหารอัตโนมัติแต่ละครั้ง

local MIN_SPEED = 1
local MAX_SPEED = 300
local SPEED_STEP = 5

local ESP_NEAR_DISTANCE = 50 -- ระยะที่แสดงแค่ชื่อ (ไกลกว่านี้เพิ่มเลขระยะ)

local MIN_GRAVITY = 0 -- 0 = ลอยนิ่งๆ
local MAX_GRAVITY = 2000
local GRAVITY_STEP = 10
local DEFAULT_GRAVITY = workspace.Gravity -- ค่าปกติของเกม ณ ตอนรันสคริปต์

local LOGO_IMAGE = "rbxassetid://83084419596017"

-- ESP อาหาร -----------------------------------------
local FOOD_PATHS = {
	{ "Map", "Details", "Essentials", "DownGrass" }, -- หญ้า
}
local FOOD_KEYWORDS = { "meat", "carcass", "corpse", "food", "fruit", "berry", "fish" }
local FOOD_MAX_MARKERS = 10
local FOOD_MAX_DISTANCE = 600
local FOOD_REFRESH_SECONDS = 10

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

-- แท็บ 1: หลัก (ออโต้ต่างๆ)
local autoBite = false
local biteToken = 0

-- แท็บ 2: ช่วยเล่น (ESP)
local espPlayersOn = false
local espHealthOn = false
local espFoodOn = false
local playerEsp = {}
local foodCandidates = {}
local foodMarkers = {}
local foodToken = 0

-- แท็บ 3: ผู้เล่น
local speedValue = 20
local speedActive = false

local gravityValue = DEFAULT_GRAVITY

local noclipOn = false
local noclipToken = 0

--==================================================
-- GUI LAYOUT (แท็บ 3 หน้า)
--==================================================

local gui = create("ScreenGui", {
	Name = "TotoMain",
	ResetOnSpawn = false,
}, playerGui)

-- ปุ่มลอย T เปิด/ปิดทั้งหมด
local toggleGuiButton = create("TextButton", {
	Name = "ToggleGui",
	Size = UDim2.fromOffset(50, 50),
	Position = UDim2.new(0, 12, 0.5, -25),
	BackgroundColor3 = COLOR_MAIN,
	TextColor3 = COLOR_WHITE,
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	Text = LOGO_IMAGE == "" and "T" or "",
}, gui)
style(toggleGuiButton, 25)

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

-- หน้าต่างหลัก
local root = create("Frame", {
	Name = "Root",
	Size = UDim2.fromOffset(320, 470),
	Position = UDim2.new(0, 72, 0.5, -235),
	BackgroundColor3 = COLOR_BG,
	BackgroundTransparency = 0.05,
	ClipsDescendants = true,
}, gui)
style(root, 12)

-- หัวโปรแกรม
create("TextLabel", {
	Size = UDim2.new(1, -100, 0, 30),
	Position = UDim2.fromOffset(12, 6),
	BackgroundTransparency = 1,
	TextColor3 = COLOR_WHITE,
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	Text = "TOTO HUB 3.5.0",
}, root)

local lockButton = makeButton(root, "LOCK: ON", UDim2.new(1, -86, 0, 5), UDim2.fromOffset(76, 26), COLOR_DARK)

-- แถบแท็บ (3 แท็บ)
local tabBar = create("Frame", {
	Name = "TabBar",
	Size = UDim2.new(1, -20, 0, 34),
	Position = UDim2.fromOffset(10, 40),
	BackgroundTransparency = 1,
}, root)

local tabButtons = {}
local tabPages = {}

local TAB_DEFS = {
	{ name = "หลัก", index = 1 },
	{ name = "ช่วยเล่น", index = 2 },
	{ name = "ผู้เล่น", index = 3 },
}

for _, def in ipairs(TAB_DEFS) do
	tabButtons[def.index] = makeButton(
		tabBar,
		def.name,
		UDim2.new(1/3 * (def.index - 1), 4 * (def.index - 1), 0, 0),
		UDim2.new(1/3, -2, 1, 0),
		COLOR_DARK
	)
end

-- พื้นที่เนื้อหาของแต่ละแท็บ
for index = 1, 3 do
	tabPages[index] = create("Frame", {
		Name = "Page" .. index,
		Size = UDim2.new(1, -20, 1, -86),
		Position = UDim2.fromOffset(10, 80),
		BackgroundTransparency = 1,
		Visible = index == 1,
	}, root)
end

local selectedTab = 1

local function selectTab(index)
	selectedTab = index

	for i = 1, 3 do
		tabPages[i].Visible = (i == index)
		tabButtons[i].BackgroundColor3 = (i == index) and COLOR_MAIN or COLOR_DARK
	end
end

for index = 1, 3 do
	tabButtons[index].Activated:Connect(function()
		selectTab(index)
	end)
end

--==================================================
-- แท็บ 1: หลัก (กิน + ออโต้ทั้งหมด)
--==================================================

local pageMain = tabPages[1]

local drinkButton = makeButton(pageMain, "กินน้ำ", UDim2.fromOffset(10, 10), UDim2.fromOffset(280, 40), COLOR_MAIN)
local eatButton = makeButton(pageMain, "กินหญ้า/เนื้อ", UDim2.fromOffset(10, 56), UDim2.fromOffset(280, 40), COLOR_MAIN)
local autoBiteButton = makeButton(pageMain, "กัดอัตโนมัติ: ปิด", UDim2.fromOffset(10, 106), UDim2.fromOffset(280, 34), COLOR_DARK)
local autoSniffButton = makeButton(pageMain, "สแกนอัตโนมัติ: ปิด", UDim2.fromOffset(10, 146), UDim2.fromOffset(280, 34), COLOR_DARK)
local autoDrinkButton = makeButton(pageMain, "กินน้ำอัตโนมัติ: ปิด", UDim2.fromOffset(10, 186), UDim2.fromOffset(280, 34), COLOR_DARK)
local autoEatButton = makeButton(pageMain, "กินอาหารอัตโนมัติ: ปิด", UDim2.fromOffset(10, 226), UDim2.fromOffset(280, 34), COLOR_DARK)
local statusLabel = makeLabel(pageMain, "พร้อมใช้งาน", UDim2.fromOffset(10, 268), UDim2.new(1, -20, 0, 30), 13)
local mainHint = makeLabel(
	pageMain,
	"ปุ่มออโต้ = สวิตช์เปิด/ปิด กดเปิดแล้ววนซ้ำเองจนกดปิด\nปรับความเร็วการวนได้ที่หัวไฟล์ (INTERVAL ต่างๆ)",
	UDim2.fromOffset(10, 300),
	UDim2.new(1, -20, 0, 60),
	12
)

--==================================================
-- แท็บ 2: ช่วยเล่น (ESP ทั้งหมด)
--==================================================

local pageAssist = tabPages[2]

local espPlayersButton = makeButton(pageAssist, "ESP ผู้เล่น: ปิด", UDim2.fromOffset(10, 10), UDim2.fromOffset(280, 40), COLOR_DARK)
local espHealthButton = makeButton(pageAssist, "ESP แถบเลือด: ปิด", UDim2.fromOffset(10, 56), UDim2.fromOffset(280, 40), COLOR_DARK)
local espFoodButton = makeButton(pageAssist, "ESP อาหาร: ปิด", UDim2.fromOffset(10, 102), UDim2.fromOffset(280, 40), COLOR_DARK)
local assistStatus = makeLabel(pageAssist, "", UDim2.fromOffset(10, 148), UDim2.new(1, -20, 0, 50), 12)

-- แถบเลือด ESP (สร้าง/ทำลายตามสถานะ espHealthOn)
local healthBars = {} -- [plr] = { frame = <BillboardGui>, fill = <Frame> }

--==================================================
-- แท็บ 3: ผู้เล่น (ความเร็ว / แรงโน้มถ่วง / ทะลุกำแพง)
--==================================================

local pagePlayer = tabPages[3]

-- ความเร็ว
makeLabel(pagePlayer, "ความเร็วเดิน", UDim2.fromOffset(10, 8), UDim2.fromOffset(280, 22), 13)
local speedMinus = makeButton(pagePlayer, "-", UDim2.fromOffset(10, 32), UDim2.fromOffset(45, 38), COLOR_DARK)

local speedBox = create("TextBox", {
	Name = "SpeedBox",
	Size = UDim2.fromOffset(180, 38),
	Position = UDim2.fromOffset(60, 32),
	BackgroundColor3 = COLOR_DARK,
	TextColor3 = COLOR_WHITE,
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	ClearTextOnFocus = false,
	Text = tostring(speedValue),
}, pagePlayer)
style(speedBox, 8)

local speedPlus = makeButton(pagePlayer, "+", UDim2.fromOffset(245, 32), UDim2.fromOffset(45, 38), COLOR_DARK)

-- แรงโน้มถ่วง
makeLabel(pagePlayer, "แรงโน้มถ่วง (ลด = ลอยสูงขึ้น)", UDim2.fromOffset(10, 80), UDim2.fromOffset(280, 22), 13)
local gravityMinus = makeButton(pagePlayer, "-", UDim2.fromOffset(10, 104), UDim2.fromOffset(45, 38), COLOR_DARK)

local gravityBox = create("TextBox", {
	Name = "GravityBox",
	Size = UDim2.fromOffset(180, 38),
	Position = UDim2.fromOffset(60, 104),
	BackgroundColor3 = COLOR_DARK,
	TextColor3 = COLOR_WHITE,
	Font = Enum.Font.GothamBold,
	TextScaled = true,
	ClearTextOnFocus = false,
	Text = tostring(gravityValue),
}, pagePlayer)
style(gravityBox, 8)

local gravityPlus = makeButton(pagePlayer, "+", UDim2.fromOffset(245, 104), UDim2.fromOffset(45, 38), COLOR_DARK)

-- ทะลุกำแพง
local noclipButton = makeButton(pagePlayer, "ทะลุกำแพง: ปิด", UDim2.fromOffset(10, 156), UDim2.fromOffset(280, 40), COLOR_DARK)
local playerStatus = makeLabel(pagePlayer, "", UDim2.fromOffset(10, 204), UDim2.new(1, -20, 0, 60), 12)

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
-- แท็บ 1 — ACTIONS (กดครั้งเดียว + ออโต้วนซ้ำ)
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

-- กัดอัตโนมัติ (วน AOE ตามช่วงเวลา)
local function updateSwitchButton(button, textPrefix, state)
	if state then
		button.Text = textPrefix .. ": เปิด"
		button.BackgroundColor3 = COLOR_MAIN
	else
		button.Text = textPrefix .. ": ปิด"
		button.BackgroundColor3 = COLOR_DARK
	end
end

local function setAutoBite(state)
	autoBite = state
	biteToken += 1
	local token = biteToken

	updateSwitchButton(autoBiteButton, "กัดอัตโนมัติ", autoBite)

	if not state then
		setStatus("หยุดกัดอัตโนมัติแล้ว")
		return
	end

	setStatus("กัดอัตโนมัติ: เปิด")

	task.spawn(function()
		local remote

		while autoBite and token == biteToken do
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

-- ออโต้ทั่วไป (สแกน / กินน้ำ / กินอาหาร) แบบใช้ซ้ำได้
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
-- แท็บ 2 — ESP ผู้เล่น / แถบเลือด / อาหาร
--==================================================

-- ---------- ป้ายชื่อ + แถบเลือด ----------

local function removePlayerEsp(plr)
	local data = playerEsp[plr]
	if data then
		for _, obj in ipairs(data.objects) do
			pcall(function()
				obj:Destroy()
			end)
		end
		playerEsp[plr] = nil
	end

	local bar = healthBars[plr]
	if bar then
		pcall(function()
			bar.frame:Destroy()
		end)
		healthBars[plr] = nil
	end
end

-- สร้าง/รีเฟรช ESP ของผู้เล่นหนึ่งคนตามสถานะที่เปิดอยู่
local function refreshPlayerEsp(plr)
	removePlayerEsp(plr)

	if plr == player then
		return
	end

	local character = plr.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not rootPart then
		return
	end

	-- ป้ายชื่อ (ESP ผู้เล่น)
	if espPlayersOn then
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

	-- แถบเลือด (ESP เลือด)
	if espHealthOn and humanoid then
		local bar = create("BillboardGui", {
			Adornee = rootPart,
			AlwaysOnTop = true,
			Size = UDim2.fromOffset(90, 8),
			StudsOffset = Vector3.new(0, 2.4, 0),
		}, playerGui)

		local back = create("Frame", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundColor3 = Color3.fromRGB(0, 0, 0),
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
		}, bar)

		create("UICorner", { CornerRadius = UDim.new(1, 0) }, back)

		local fill = create("Frame", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundColor3 = Color3.fromRGB(80, 255, 90),
			BorderSizePixel = 0,
		}, back)

		create("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)

		healthBars[plr] = {
			frame = bar,
			fill = fill,
			humanoid = humanoid,
		}
	end
end

-- ติดตามผู้เล่นทุกคนตั้งแต่เริ่มสคริปต์ (แสดงเฉพาะเมื่อเปิด ESP)
local espPlayerConnections = {}

local function clearEspPlayerConnections()
	for _, connection in ipairs(espPlayerConnections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	espPlayerConnections = {}
end

local function hookPlayer(plr)
	if plr == player then
		return
	end

	table.insert(espPlayerConnections, plr.CharacterAdded:Connect(function()
		task.wait(0.5)
		refreshPlayerEsp(plr)
	end))

	if plr.Character then
		refreshPlayerEsp(plr)
	end
end

for _, plr in ipairs(Players:GetPlayers()) do
	hookPlayer(plr)
end
table.insert(espPlayerConnections, Players.PlayerAdded:Connect(hookPlayer))
table.insert(espPlayerConnections, Players.PlayerRemoving:Connect(removePlayerEsp))

local function setEspPlayers(state)
	espPlayersOn = state
	updateSwitchButton(espPlayersButton, "ESP ผู้เล่น", state)

	for _, plr in ipairs(Players:GetPlayers()) do
		refreshPlayerEsp(plr)
	end

	assistStatus.Text = "ESP ผู้เล่น: " .. (state and "เปิด" or "ปิด")
end

espPlayersButton.Activated:Connect(function()
	setEspPlayers(not espPlayersOn)
end)

local function setEspHealth(state)
	espHealthOn = state
	updateSwitchButton(espHealthButton, "ESP แถบเลือด", state)

	for _, plr in ipairs(Players:GetPlayers()) do
		refreshPlayerEsp(plr)
	end

	assistStatus.Text = "ESP แถบเลือด: " .. (state and "เปิด" or "ปิด")
end

espHealthButton.Activated:Connect(function()
	setEspHealth(not espHealthOn)
end)

-- ---------- ESP อาหาร ----------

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

	assistStatus.Text = "อาหารใกล้ตัว: " .. math.min(#nearby, FOOD_MAX_MARKERS) .. " (พบทั้งหมด " .. #foodCandidates .. ")"
end

local function setEspFood(state)
	espFoodOn = state
	foodToken += 1
	local token = foodToken

	if not state then
		updateSwitchButton(espFoodButton, "ESP อาหาร", false)
		assistStatus.Text = ""
		clearFoodMarkers()
		foodCandidates = {}
		return
	end

	updateSwitchButton(espFoodButton, "ESP อาหาร", true)
	assistStatus.Text = "กำลังสแกนหาอาหาร..."

	clearFoodMarkers()
	for _ = 1, FOOD_MAX_MARKERS do
		table.insert(foodMarkers, createFoodMarker())
	end

	task.spawn(function()
		while espFoodOn and token == foodToken do
			local found = collectFood()

			if not (espFoodOn and token == foodToken) then
				return
			end

			foodCandidates = found

			if #found == 0 then
				assistStatus.Text = "ไม่พบอาหาร (แก้ FOOD_PATHS / FOOD_KEYWORDS)"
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
-- แท็บ 3 — ความเร็ว / แรงโน้มถ่วง / ทะลุกำแพง
--==================================================

-- ---------- ความเร็ว ----------
local function setSpeed(value)
	speedValue = math.clamp(math.floor(value + 0.5), MIN_SPEED, MAX_SPEED)
	speedActive = true
	speedBox.Text = tostring(speedValue)

	local humanoid = getHumanoid()
	if humanoid then
		humanoid.WalkSpeed = speedValue
	end
end

-- ---------- แรงโน้มถ่วง ----------
local function setGravity(value)
	gravityValue = math.clamp(math.floor(value + 0.5), MIN_GRAVITY, MAX_GRAVITY)
	gravityBox.Text = tostring(gravityValue)
	workspace.Gravity = gravityValue
end

-- ---------- ทะลุกำแพง ----------
local function setNoclip(state)
	noclipOn = state
	noclipToken += 1
	local token = noclipToken

	updateSwitchButton(noclipButton, "ทะลุกำแพง", state)

	if not state then
		-- คืนการชนกลับ
		local character = player.Character
		if character then
			for _, part in ipairs(character:GetDescendants()) do
				if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
					pcall(function()
						part.CanCollide = true
					end)
				end
			end
		end
		playerStatus.Text = "ทะลุกำแพง: ปิดแล้ว"
		return
	end

	playerStatus.Text = "ทะลุกำแพง: เปิด (เดินทะลุได้ ระวังตกแมพ)"

	task.spawn(function()
		while noclipOn and token == noclipToken do
			local character = player.Character

			if character then
				for _, part in ipairs(character:GetDescendants()) do
					if part:IsA("BasePart") then
						pcall(function()
							part.CanCollide = false
						end)
					end
				end
			end

			task.wait(0.05)
		end
	end)
end

-- เริ่มต้นแสดงค่าปัจจุบันของตัวละคร
do
	local humanoid = getHumanoid()
	if humanoid then
		speedValue = math.clamp(math.floor(humanoid.WalkSpeed + 0.5), MIN_SPEED, MAX_SPEED)
		speedBox.Text = tostring(speedValue)
	end

	gravityBox.Text = tostring(gravityValue)
end

-- เกิดใหม่: คงความเร็ว และหยุด noclip (ตัวละครใหม่ชนปกติ)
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

	if noclipOn then
		noclipToken += 1
		noclipOn = false
		updateSwitchButton(noclipButton, "ทะลุกำแพง", false)
		playerStatus.Text = "เกิดใหม่: ทะลุกำแพงถูกปิดอัตโนมัติ"
	end
end)

-- ปุ่มความเร็ว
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

-- ปุ่มแรงโน้มถ่วง
gravityMinus.Activated:Connect(function()
	setGravity(gravityValue - GRAVITY_STEP)
end)

gravityPlus.Activated:Connect(function()
	setGravity(gravityValue + GRAVITY_STEP)
end)

gravityBox.FocusLost:Connect(function()
	local typed = tonumber(gravityBox.Text)
	if typed then
		setGravity(typed)
	else
		gravityBox.Text = tostring(gravityValue)
	end
end)

noclipButton.Activated:Connect(function()
	setNoclip(not noclipOn)
end)

--==================================================
-- LOOPS (คงค่าต่างๆ + อัปเดต ESP)
--==================================================

local accumulator = 0

connect(RunService.Heartbeat, function(dt)
	accumulator += dt

	if accumulator < 0.05 then
		return
	end

	accumulator = 0

	-- คงความเร็ว
	if speedActive then
		local humanoid = getHumanoid()
		if humanoid then
			humanoid.WalkSpeed = speedValue
		end
	end

	-- อัปเดตป้ายชื่อ ESP ผู้เล่น (เพิ่มเลขระยะเมื่อไกล)
	if espPlayersOn then
		local myRoot = getRootPart()

		for plr, data in pairs(playerEsp) do
			if not data.root.Parent then
				refreshPlayerEsp(plr)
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

	-- อัปเดตแถบเลือด (ขนาด + สีตามเปอร์เซ็นต์ HP)
	if espHealthOn then
		for plr, bar in pairs(healthBars) do
			local humanoid = bar.humanoid

			if not humanoid or not humanoid.Parent then
				local character = plr.Character
				humanoid = character and character:FindFirstChildOfClass("Humanoid")

				if humanoid then
					bar.humanoid = humanoid
				else
					removePlayerEsp(plr)
				end
			end

			if humanoid then
				local maxHealth = math.max(humanoid.MaxHealth, 1)
				local ratio = math.clamp(humanoid.Health / maxHealth, 0, 1)
				bar.fill.Size = UDim2.new(ratio, 0, 1, 0)

				if ratio > 0.6 then
					bar.fill.BackgroundColor3 = Color3.fromRGB(80, 255, 90) -- เขียว
				elseif ratio > 0.25 then
					bar.fill.BackgroundColor3 = Color3.fromRGB(255, 200, 60) -- เหลือง
				else
					bar.fill.BackgroundColor3 = Color3.fromRGB(255, 70, 70) -- แดง
				end
			end
		end
	end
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

local function makeDraggable(target, handle, onTap)
	local pressed = false
	local dragStarted = false
	local dragInput
	local dragStart
	local startPosition

	connect(handle.InputBegan, function(input)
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

makeDraggable(root, root, nil)
makeDraggable(toggleGuiButton, toggleGuiButton, function()
	root.Visible = not root.Visible
end)

--==================================================
-- CLEANUP FUNCTION
--==================================================

_G.TotoMainCleanup = function()
	-- หยุดออโต้ทั้งหมด
	autoBite = false
	biteToken += 1
	stopAutoSniff()
	stopAutoDrink()
	stopAutoEat()

	-- ปิด ESP ทั้งหมด
	espFoodOn = false
	foodToken += 1
	espPlayersOn = false
	espHealthOn = false

	clearEspPlayerConnections()
	clearFoodMarkers()

	for plr in pairs(playerEsp) do
		removePlayerEsp(plr)
	end

	for plr in pairs(healthBars) do
		removePlayerEsp(plr)
	end

	-- คืนค่าเกม
	noclipOn = false
	noclipToken += 1
	workspace.Gravity = DEFAULT_GRAVITY

	for _, connection in ipairs(connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end

	pcall(function()
		gui:Destroy()
	end)
end
