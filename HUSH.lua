if not LPH_OBFUSCATED then
	function LPH_NO_VIRTUALIZE(fn) return fn end
	function LPH_JIT(fn) return fn end
end

local rs = game:GetService("RunService")
if not rs:IsClient() then
	return
end

local p = game:GetService("Players")
local uis = game:GetService("UserInputService")
local http = game:GetService("HttpService")
local sg = game:GetService("StarterGui")
local player = p.LocalPlayer
if not player then
	return
end

local environment = _G
if type(getgenv) == "function" then
	local valid, sharedEnvironment = pcall(getgenv)
	if valid and type(sharedEnvironment) == "table" then
		environment = sharedEnvironment
	end
end

local previous = rawget(environment, "MoonCameraControls") or rawget(environment, "MoonCameraControls")
if type(previous) == "table" and type(previous.cleanup) == "function" then
	pcall(previous.cleanup)
end

local state = {
	active = true,
	firstPerson = false,
	extendedZoom = false,
	maxDistance = 320,
	fov = 75,
	sensitivity = 0.23,
	cursorFree = false,
	allowJump = false,
	yaw = 0,
	pitch = 0,
	cameraController = nil,
	inputController = nil,
	zoomEntry = nil,
	savedZoom = nil,
	savedForward = nil,
	savedRight = nil,
	savedCameraType = nil,
	savedFov = nil,
	savedMouseBehavior = nil,
	savedMouseIcon = nil,
	hidden = {},
	jumpStates = {},
	connections = {},
	window = nil,
	firstPersonToggle = nil
}

local function notify(message)
	pcall(function()
		sg:SetCore("SendNotification", {
			Title = "Moon",
			Text = tostring(message),
			Duration = 5
		})
	end)
end

local direction = LPH_NO_VIRTUALIZE(function()
	return Vector3.new(-math.sin(state.yaw), 0, -math.cos(state.yaw))
end)

local right = LPH_NO_VIRTUALIZE(function()
	local forward = direction()
	return Vector3.new(-forward.Z, 0, forward.X)
end)

-- Cache character parts; the camera and input loops call this on every frame.
local cachedCharacter, cachedRoot, cachedHead, cachedHumanoid
local currentParts = LPH_NO_VIRTUALIZE(function()
	local character = player.Character
	if not character or not character.Parent then
		cachedCharacter, cachedRoot, cachedHead, cachedHumanoid = nil, nil, nil, nil
		return nil, nil, nil, nil
	end
	if cachedCharacter ~= character then
		cachedCharacter, cachedRoot, cachedHead, cachedHumanoid = character, nil, nil, nil
	end
	if not cachedRoot or cachedRoot.Parent ~= character then
		cachedRoot = character:FindFirstChild("HumanoidRootPart")
	end
	if not cachedHead or cachedHead.Parent ~= character then
		cachedHead = character:FindFirstChild("Head")
	end
	if not cachedHumanoid or cachedHumanoid.Parent ~= character then
		cachedHumanoid = character:FindFirstChildOfClass("Humanoid")
	end
	return character, cachedRoot, cachedHead, cachedHumanoid
end)

local pose = LPH_NO_VIRTUALIZE(function()
	local character, root, head = currentParts()
	if not character or not root then
		return nil
	end
	local position = head and head.Position or root.Position + Vector3.new(0, 1.55, 0)
	return CFrame.new(position) * CFrame.fromOrientation(state.pitch, state.yaw, 0)
end)

local hiddenCharacter, hiddenAddedConnection

local function restoreAppearance()
	if hiddenAddedConnection then
		hiddenAddedConnection:Disconnect()
		hiddenAddedConnection = nil
	end
	hiddenCharacter = nil
	for part, value in pairs(state.hidden) do
		if part and part.Parent then
			pcall(function()
				part.LocalTransparencyModifier = value
			end)
		end
		state.hidden[part] = nil
	end
end

local hideHeadPart = LPH_NO_VIRTUALIZE(function(part)
	if part:IsA("BasePart") and (part.Name == "Head" or part:FindFirstAncestorWhichIsA("Accessory")) then
		if state.hidden[part] == nil then
			state.hidden[part] = part.LocalTransparencyModifier
		end
		if part.LocalTransparencyModifier ~= 1 then
			part.LocalTransparencyModifier = 1
		end
	end
end)

local hideHead = LPH_NO_VIRTUALIZE(function()
	local character = player.Character
	if not character then return end
	if hiddenCharacter ~= character then
		if hiddenAddedConnection then hiddenAddedConnection:Disconnect() end
		hiddenCharacter = character
		hiddenAddedConnection = character.DescendantAdded:Connect(function(part)
			if state.active and state.firstPerson then hideHeadPart(part) end
		end)
		for _, part in ipairs(character:GetDescendants()) do
			hideHeadPart(part)
		end
	end
	-- The default transparency controller can restore LTM, so reapply to the
	-- cached parts without traversing the entire avatar every 0.25 seconds.
	for part in pairs(state.hidden) do
		if part.Parent and part:IsDescendantOf(character) and part.LocalTransparencyModifier ~= 1 then
			part.LocalTransparencyModifier = 1
		end
	end
end)

local function restoreJump()
	for humanoid, enabled in pairs(state.jumpStates) do
		if humanoid and humanoid.Parent then
			pcall(function()
				humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, enabled)
			end)
		end
		state.jumpStates[humanoid] = nil
	end
end

local function applyZoom()
	local controller = state.cameraController
	local levels = controller and controller.ZOOM_LEVELS
	if type(levels) ~= "table" or #levels == 0 then
		return false
	end
	if state.extendedZoom then
		if not state.zoomEntry then
			if type(controller.zoomLevel) == "function" then
				local success, zoom = pcall(controller.zoomLevel)
				if success and type(zoom) == "number" then
					state.savedZoom = zoom
				end
			end
			local last = levels[#levels]
			local entry = {dist = state.maxDistance, fov = last and last.fov or 22}
			table.insert(levels, entry)
			state.zoomEntry = entry
		else
			state.zoomEntry.dist = state.maxDistance
		end
		if type(controller.setZoom) == "function" then
			pcall(controller.setZoom, #levels)
		end
	elseif state.zoomEntry then
		for index = #levels, 1, -1 do
			if levels[index] == state.zoomEntry then
				table.remove(levels, index)
				break
			end
		end
		state.zoomEntry = nil
		if type(controller.setZoom) == "function" then
			pcall(controller.setZoom, math.clamp(state.savedZoom or 2, 1, #levels))
		end
		state.savedZoom = nil
	end
	return true
end

local function patchInput()
	local controller = state.cameraController
	if not controller or type(controller.forward) ~= "function" or type(controller.right) ~= "function" then
		return
	end
	if not state.savedForward then
		state.savedForward = controller.forward
		state.savedRight = controller.right
	end
	controller.forward = direction
	controller.right = right
end

local function restoreInput()
	local controller = state.cameraController
	if controller and state.savedForward then
		controller.forward = state.savedForward
		controller.right = state.savedRight
	end
	state.savedForward = nil
	state.savedRight = nil
	local input = state.inputController
	if input and type(input.setAimOverride) == "function" then
		pcall(input.setAimOverride, nil)
	end
end

local function setFirstPerson(enabled)
	enabled = enabled == true
	if state.firstPerson == enabled then
		return
	end
	state.firstPerson = enabled
	if enabled then
		local character, root = currentParts()
		if root then
			local look = root.CFrame.LookVector
			state.yaw = math.atan2(-look.X, -look.Z)
		end
		state.pitch = 0
		state.cursorFree = false
		local camera = workspace.CurrentCamera
		if camera then
			state.savedCameraType = camera.CameraType
			state.savedFov = camera.FieldOfView
		end
		state.savedMouseBehavior = uis.MouseBehavior
		state.savedMouseIcon = uis.MouseIconEnabled
		patchInput()
	else
		restoreInput()
		restoreAppearance()
		restoreJump()
		uis.MouseBehavior = state.savedMouseBehavior or Enum.MouseBehavior.Default
		if state.savedMouseIcon ~= nil then
			uis.MouseIconEnabled = state.savedMouseIcon
		end
		local camera = workspace.CurrentCamera
		if camera then
			if not state.cameraController then
				camera.CameraType = state.savedCameraType or Enum.CameraType.Custom
			end
			if state.savedFov then
				camera.FieldOfView = state.savedFov
			end
		end
		state.savedCameraType = nil
		state.savedFov = nil
	end
end

local function findControllers()
	if player:GetAttribute("ClientBooted") ~= true then
		return
	end
	local playerScripts = player:FindFirstChildOfClass("PlayerScripts")
	if not playerScripts then
		return
	end
	for _, instance in ipairs(playerScripts:GetDescendants()) do
		if instance:IsA("ModuleScript") and instance.Parent and (instance.Name == "Camera" or instance.Name == "Input") then
			local sameFolder = instance.Parent:FindFirstChild("Camera") and instance.Parent:FindFirstChild("Input")
			if sameFolder then
				local success, module = pcall(require, instance)
				if success and type(module) == "table" then
					if instance.Name == "Camera" and type(module.setZoom) == "function" and type(module.zoomLevel) == "function" then
						state.cameraController = module
					elseif instance.Name == "Input" and type(module.aimPoint) == "function" and type(module.setAimOverride) == "function" then
						state.inputController = module
					end
				end
			end
		end
	end
	if state.firstPerson then
		patchInput()
	end
	if state.extendedZoom then
		applyZoom()
	end
end

local lastHead = 0
local renderFirstPerson = LPH_NO_VIRTUALIZE(function()
	if not state.active or not state.firstPerson then
		return
	end
	local camera = workspace.CurrentCamera
	local cameraPose = pose()
	if not camera or not cameraPose then
		return
	end
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	camera.CFrame = cameraPose
	camera.Focus = CFrame.new(cameraPose.Position + cameraPose.LookVector * 15)
	if camera.FieldOfView ~= state.fov then
		camera.FieldOfView = state.fov
	end
	local free = state.cursorFree or uis:GetFocusedTextBox() ~= nil
	local behavior = free and Enum.MouseBehavior.Default or Enum.MouseBehavior.LockCenter
	if uis.MouseBehavior ~= behavior then uis.MouseBehavior = behavior end
	if uis.MouseIconEnabled ~= free then uis.MouseIconEnabled = free end
	if os.clock() - lastHead >= 0.25 then
		lastHead = os.clock()
		hideHead()
	end
end)

local lastAim = 0
local inputStep = LPH_NO_VIRTUALIZE(function()
	if not state.active or not state.firstPerson then
		return
	end
	local character, root, _, humanoid = currentParts()
	if not character or not root or not humanoid then
		return
	end
	local input = state.inputController
	if input and type(input.setAimOverride) == "function" then
		if os.clock() - lastAim >= 0.05 then
			lastAim = os.clock()
			pcall(input.setAimOverride, root.Position + direction() * 180)
		end
	else
		local move = Vector3.zero
		if uis:GetFocusedTextBox() == nil then
			if uis:IsKeyDown(Enum.KeyCode.W) then
				move += direction()
			end
			if uis:IsKeyDown(Enum.KeyCode.S) then
				move -= direction()
			end
			if uis:IsKeyDown(Enum.KeyCode.A) then
				move -= right()
			end
			if uis:IsKeyDown(Enum.KeyCode.D) then
				move += right()
			end
		end
		humanoid:Move(move.Magnitude > 1 and move.Unit or move, false)
	end
	if state.allowJump then
		if state.jumpStates[humanoid] == nil then
			state.jumpStates[humanoid] = humanoid:GetStateEnabled(Enum.HumanoidStateType.Jumping)
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		end
		if uis:GetFocusedTextBox() == nil and uis:IsKeyDown(Enum.KeyCode.Space) then
			humanoid.Jump = true
		end
	end
end)

table.insert(state.connections, uis.InputChanged:Connect(LPH_NO_VIRTUALIZE(function(input)
	if not state.active or not state.firstPerson or state.cursorFree or uis:GetFocusedTextBox() then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		local rate = math.rad(state.sensitivity)
		state.yaw -= input.Delta.X * rate
		state.pitch = math.clamp(state.pitch - input.Delta.Y * rate, -1.45, 1.45)
	end
end)))

table.insert(state.connections, uis.InputBegan:Connect(function(input)
	if state.firstPerson and input.KeyCode == Enum.KeyCode.LeftAlt then
		state.cursorFree = not state.cursorFree
	end
end))

table.insert(state.connections, player.CharacterAdded:Connect(function()
	restoreAppearance()
	restoreJump()
end))

table.insert(state.connections, player:GetAttributeChangedSignal("Place"):Connect(function()
	local place = player:GetAttribute("Place")
	if state.firstPerson and (place == "Menu" or place == "Transit") then
		setFirstPerson(false)
		if state.firstPersonToggle then
			pcall(function()
				state.firstPersonToggle:Set(false, true)
			end)
		end
	end
end))

rs:BindToRenderStep("MoonFirstPerson", Enum.RenderPriority.Camera.Value + 4, renderFirstPerson)
table.insert(state.connections, rs.Heartbeat:Connect(inputStep))

local function cleanup()
	if not state.active then
		return
	end
	if type(state.addonCleanup) == "function" then
		pcall(state.addonCleanup)
	end
	if type(state.visualCleanup) == "function" then
		pcall(state.visualCleanup)
	end
	setFirstPerson(false)
	state.extendedZoom = false
	applyZoom()
	state.active = false
	rs:UnbindFromRenderStep("MoonFirstPerson")
	for _, connection in ipairs(state.connections) do
		connection:Disconnect()
	end
	if state.window then
		pcall(function()
			state.window:Unload()
		end)
	end
	if rawget(environment, "MoonCameraControls") == state then
		environment.MoonCameraControls = nil
	end
end

state.cleanup = cleanup
environment.MoonCameraControls = state

task.spawn(function()
	for _ = 1, 100 do
		if not state.active then
			return
		end
		if player:GetAttribute("ClientBooted") == true then
			findControllers()
			if state.cameraController and state.inputController then
				return
			end
		end
		task.wait(0.3)
	end
end)

local function getLibrary()
	local address = "https://sirius.menu/gen2"
	local content
	if type(request) == "function" then
		local success, response = pcall(request, {Url = address, Method = "GET"})
		if success and type(response) == "table" and response.Success == true and tonumber(response.StatusCode) == 200 and type(response.Body) == "string" and #response.Body > 0 then
			content = response.Body
		end
	end
	if not content then
		local success, body = pcall(function()
			return game:HttpGet(address)
		end)
		if success and type(body) == "string" and #body > 0 then
			content = body
		else
			success, body = pcall(function()
				return http:GetAsync(address)
			end)
			if success and type(body) == "string" and #body > 0 then
				content = body
			end
		end
	end
	if not content or type(loadstring) ~= "function" then
		return nil
	end
	local success, compiled = pcall(loadstring, content)
	if not success or type(compiled) ~= "function" then
		return nil
	end
	local valid, library = pcall(compiled)
	if valid and type(library) == "table" then
		return library
	end
	return nil
end

local Rayfield = getLibrary()
if not Rayfield then
	notify("Rayfield Gen2 could not load in this execution context.")
	cleanup()
	return
end

local valid, window = pcall(function()
	return Rayfield:CreateWindow({
		name = "Moon",
		subtitle = "discord.gg/moonhub",
		sidebarLayout = true,
		theme = "default",
		showName = "Moon"
	})
end)

if not valid or not window then
	notify("Rayfield Gen2 window could not be created.")
	cleanup()
	return
end

state.window = window

local tab = window:CreateTab({name = "Visual"})
tab:CreateSection({name = "Distance"})

state.zoomToggle = tab:CreateToggle({
	name = "Max Distance Zoom",
	flag = "MoonMaxZoom",
	forgetState = true,
	value = false,
	callback = function(value)
		state.extendedZoom = value == true
		if not applyZoom() then
			findControllers()
			applyZoom()
		end
	end
})

state.zoomSlider = tab:CreateSlider({
	name = "Maximum Distance",
	flag = "MoonZoomDistance",
	forgetState = true,
	range = {176, 5000},
	increment = 4,
	value = state.maxDistance,
	suffix = " studs",
	callback = function(value)
		state.maxDistance = math.clamp(tonumber(value) or 320, 176, 5000)
		if state.extendedZoom then
			applyZoom()
		end
	end
})

tab:CreateSection({name = "First Person"})

state.firstPersonToggle = tab:CreateToggle({
	name = "First Person Camera + Controls",
	flag = "MoonFirstPerson",
	forgetState = true,
	value = false,
	callback = function(value)
		setFirstPerson(value)
	end
})

state.fovSlider = tab:CreateSlider({
	name = "First Person FOV",
	range = {55, 110},
	increment = 1,
	value = state.fov,
	suffix = " deg",
	forgetState = true,
	callback = function(value)
		state.fov = tonumber(value) or 75
	end
})

state.sensitivitySlider = tab:CreateSlider({
	name = "Mouse Sensitivity",
	range = {0.08, 0.6},
	increment = 0.01,
	value = state.sensitivity,
	forgetState = true,
	callback = function(value)
		state.sensitivity = tonumber(value) or 0.23
	end
})

tab:CreateButton({
	name = "Restore Camera",
	callback = function()
		setFirstPerson(false)
		state.extendedZoom = false
		applyZoom()
		if state.zoomToggle then state.zoomToggle:Set(false, true) end
		if state.firstPersonToggle then state.firstPersonToggle:Set(false, true) end
	end
})
tab:CreateButton({
	name = "Reset All",
	callback = function()
		if type(state.resetAll) == "function" then
			state.resetAll()
		else
			cleanup()
		end
	end
})


local cs = game:GetService("CollectionService")
local ov = {
	active = true,
	root = Instance.new("Folder"),
	entries = {},
	ids = setmetatable({}, {__mode = "k"}),
	healthSources = setmetatable({}, {__mode = "k"}),
	promptCache = setmetatable({}, {__mode = "k"}),
	taggedContainers = {},
	containerConnections = {},
	enemyTags = {},
	enemyTagConnections = {},
	containerParts = setmetatable({}, {__mode = "k"}),
	nextId = 0,
	limits = {players = 16, enemies = 55, containers = 45},
	libraryLimit = 0,
	highlights = 28,
	lib = nil,
	libTried = false,
	settings = {
		players = {enabled = false, health = true, range = 5000, color = Color3.fromRGB(70, 190, 255)},
		enemies = {enabled = false, health = true, range = 5000, color = Color3.fromRGB(255, 85, 85)},
		containers = {enabled = false, health = false, range = 3500, color = Color3.fromRGB(255, 195, 75)}
	},
	controls = {players = {}, enemies = {}, containers = {}}
}
ov.root.Name = "MoonVisuals"
ov.root.Parent = workspace

local function forgetContainerPrompts(target)
	local cache = ov.promptCache[target]
	if not cache then return end
	for _, connection in ipairs(cache.connections or {}) do connection:Disconnect() end
	ov.promptCache[target] = nil
end

for _, item in ipairs(cs:GetTagged("HushContainer")) do
	ov.taggedContainers[item] = true
end
table.insert(ov.containerConnections, cs:GetInstanceAddedSignal("HushContainer"):Connect(function(item)
	ov.taggedContainers[item] = true
	if ov.settings.containers.enabled and type(ov.requestScan) == "function" then ov.requestScan() end
end))
table.insert(ov.containerConnections, cs:GetInstanceRemovedSignal("HushContainer"):Connect(function(item)
	ov.taggedContainers[item] = nil
	forgetContainerPrompts(item)
	ov.containerParts[item] = nil
	if ov.settings.containers.enabled and type(ov.requestScan) == "function" then ov.requestScan() end
end))

for _, tag in ipairs({"HushEnemy", "HushZombie", "HuntEnemy", "Zombie", "Enemy"}) do
    for _, item in ipairs(cs:GetTagged(tag)) do
        ov.enemyTags[item] = (ov.enemyTags[item] or 0) + 1
    end
    table.insert(ov.enemyTagConnections, cs:GetInstanceAddedSignal(tag):Connect(function(item)
        ov.enemyTags[item] = (ov.enemyTags[item] or 0) + 1
    end))
    table.insert(ov.enemyTagConnections, cs:GetInstanceRemovedSignal(tag):Connect(function(item)
        local remaining = (ov.enemyTags[item] or 1) - 1
        if remaining <= 0 then ov.enemyTags[item] = nil else ov.enemyTags[item] = remaining end
    end))
end

local function loadEspLibrary()
	if ov.libTried then return ov.lib end
	ov.libTried = true
	local cached = rawget(environment, "mstudio45_ESP")
	if type(cached) == "table" and type(cached.Add) == "function" and cached.Destroyed ~= true then
		ov.lib = cached
		if type(cached.GlobalConfig) == "table" then cached.GlobalConfig.Distance = false end
		return cached
	end
	local url = "https://raw.githubusercontent.com/mstudio45/MSESP/refs/heads/main/source.luau"
	local source
	if type(request) == "function" then
		local ok, result = pcall(request, {Url = url, Method = "GET"})
		if ok and type(result) == "table" and tonumber(result.StatusCode) == 200 and type(result.Body) == "string" then
			source = result.Body
		end
	end
	if not source then
		local ok, body = pcall(function() return game:HttpGet(url) end)
		if ok and type(body) == "string" then source = body end
	end
	if not source then
		local ok, body = pcall(function() return http:GetAsync(url) end)
		if ok and type(body) == "string" then source = body end
	end
	if type(source) ~= "string" or type(loadstring) ~= "function" then return nil end
	local ok, chunk = pcall(loadstring, source)
	if not ok or type(chunk) ~= "function" then return nil end
	local ran, result = pcall(chunk)
	if ran and type(result) == "table" and type(result.Add) == "function" then
		ov.lib = result
		if type(result.GlobalConfig) == "table" then result.GlobalConfig.Distance = false end
	end
	return ov.lib
end

local bodyPart = LPH_JIT(function(target)
	if not target or not target.Parent then return nil end
	if target:IsA("BasePart") then return target end
	if target:IsA("Model") then
		local part = target:FindFirstChild("HumanoidRootPart", true) or target:FindFirstChild("Head", true) or target.PrimaryPart
		if part and part:IsA("BasePart") then return part end
		return target:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end)

local healthAttributePairs = {
	{"Hp", "MaxHp"}, {"HP", "MaxHP"},
	{"Health", "MaxHealth"}, {"ZombieHp", "ZombieMaxHp"}
}

local readHealth = LPH_JIT(function(target, kind)
    if not target or not target.Parent then return nil, nil end
    local now = os.clock()
    local cached = ov.healthSources[target]
    if not cached or now > cached.expires then
        local sources = {target}
        if target:IsA("Model") then
            for _, name in ipairs({"HumanoidRootPart", "Head", "Health", "Stats", "Attributes"}) do
                local child = target:FindFirstChild(name, true)
                if child then table.insert(sources, child) end
            end
        end
        if kind == "players" then
            local other = p:GetPlayerFromCharacter(target)
            if other then table.insert(sources, other) end
        end
        cached = {expires = now + 3, sources = setmetatable(sources, {__mode = "v"})}
        ov.healthSources[target] = cached
    end
    for _, object in ipairs(cached.sources) do
        if object.Parent then
            for _, keys in ipairs(healthAttributePairs) do
                local hp = object:GetAttribute(keys[1])
                local maximum = object:GetAttribute(keys[2])
                if type(hp) == "number" and type(maximum) == "number" and maximum > 0 and hp == hp then
                    return math.clamp(hp, 0, maximum), maximum
                end
            end
            if object:IsA("Folder") then
                local hp = object:FindFirstChild("Hp") or object:FindFirstChild("Health")
                local maximum = object:FindFirstChild("MaxHp") or object:FindFirstChild("MaxHealth")
                if hp and maximum and (hp:IsA("NumberValue") or hp:IsA("IntValue")) and (maximum:IsA("NumberValue") or maximum:IsA("IntValue")) and maximum.Value > 0 then
                    return math.clamp(hp.Value, 0, maximum.Value), maximum.Value
                end
            end
        end
    end
    if kind == "players" and target:IsA("Model") then
        local humanoid = target:FindFirstChildOfClass("Humanoid")
        if humanoid and humanoid.MaxHealth > 0 then
            return math.clamp(humanoid.Health, 0, humanoid.MaxHealth), humanoid.MaxHealth
        end
    end
    return nil, nil
end)

local deadEnemy = LPH_JIT(function(target)
	if not target or not target.Parent then return true end
	for _, object in ipairs({target, target.Parent}) do
		if object and (object:GetAttribute("Corpse") == true or object:GetAttribute("Dead") == true or object:GetAttribute("IsDead") == true or object:GetAttribute("State") == "Dead") then
			return true
		end
	end
	if target:IsA("Model") then
		local humanoid = target:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health <= 0 then return true end
	end
	local hp = readHealth(target, "enemies")
	return type(hp) == "number" and hp <= 0
end)

local lootableContainer = LPH_JIT(function(target)
	if not target or not target:IsDescendantOf(workspace) then return false end
	if target:GetAttribute("Looted") == true or target:GetAttribute("Empty") == true or target:GetAttribute("Depleted") == true then return false end
	local locked = target:GetAttribute("Locked")
	if locked == true or type(locked) == "string" and locked ~= "" then return false end
	if target:GetAttribute("Cargo") == true and tonumber(target:GetAttribute("CargoOwner")) ~= player.UserId then return false end
	local cached = ov.promptCache[target]
	if not cached then
		cached = {prompts = {}, connections = {}}
		ov.promptCache[target] = cached
		table.insert(cached.connections, target.DescendantAdded:Connect(function(child)
			if child:IsA("ProximityPrompt") then cached.prompts[child] = true end
		end))
		table.insert(cached.connections, target.DescendantRemoving:Connect(function(child)
			if child:IsA("ProximityPrompt") then cached.prompts[child] = nil end
		end))
		for _, child in ipairs(target:GetDescendants()) do
			if child:IsA("ProximityPrompt") then cached.prompts[child] = true end
		end
	end
	local found = false
	for prompt in pairs(cached.prompts) do
		if prompt.Parent and prompt:IsDescendantOf(target) then
			found = true
			if prompt.Enabled then
				local action = string.lower(tostring(prompt.ActionText))
				if string.find(action, "search", 1, true) or string.find(action, "loot", 1, true) or string.find(action, "rummage", 1, true) or string.find(action, "open", 1, true) then
					return true
				end
			end
		end
	end
	if found then return false end
	return target:GetAttribute("Looted") == false
end)

local function clearEntry(entry)
	if entry.esp then
		pcall(entry.esp.Destroy, entry.esp)
		entry.esp = nil
	end
	if entry.highlight then entry.highlight:Destroy() entry.highlight = nil end
	if entry.outline then entry.outline:Destroy() entry.outline = nil end
	if entry.bar then entry.bar:Destroy() entry.bar = nil end
	if entry.nameLabel then entry.nameLabel:Destroy() entry.nameLabel = nil end
	if entry.lootLabel then entry.lootLabel:Destroy() entry.lootLabel = nil end
end

local function zombieTypeInfo()
	if not ov.zombieDefs then
		local rep = game:GetService("ReplicatedStorage")
		local hush = rep:FindFirstChild("Hush")
		local shared = hush and hush:FindFirstChild("Shared")
		local module = shared and shared:FindFirstChild("ZombieTypes")
		if module then
			local ok, result = pcall(require, module)
			if ok and type(result) == "table" then ov.zombieDefs = result end
		end
	end
	if not ov.zombieRender then
		local scripts = player:FindFirstChildOfClass("PlayerScripts")
		local module = scripts and scripts:FindFirstChild("ZombieRender", true)
		if module and module:IsA("ModuleScript") then
			local ok, result = pcall(require, module)
			if ok and type(result) == "table" and type(result.targets) == "function" then
				ov.zombieRender = result
			end
		end
	end
	if not ov.zombieRender then return nil end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then return nil end
	local ok, records = pcall(ov.zombieRender.targets, root.Position, ov.settings.enemies.range + 10)
	if ok and type(records) == "table" then return records end
	return nil
end

local zombieMaximum = LPH_JIT(function(part, records)
	if not records or not ov.zombieDefs or not part then return nil end
	local best, bestDistance
	for _, record in ipairs(records) do
		if type(record) == "table" and typeof(record.position) == "Vector3" then
			local delta = record.position - part.Position
			local horizontal = delta.X * delta.X + delta.Z * delta.Z
			if horizontal <= 25 and math.abs(delta.Y) < 9 then
				local distance = horizontal + delta.Y * delta.Y * 0.04
				if not bestDistance or distance < bestDistance then
					best = record.typeId
					bestDistance = distance
				end
			end
		end
	end
	if best == nil then return nil end
	local def = if type(best) == "number" then ov.zombieDefs.byIndex and ov.zombieDefs.byIndex[best] else ov.zombieDefs.byId and ov.zombieDefs.byId[best]
	if type(def) == "table" and type(def.hp) == "number" and def.hp > 0 then return def.hp end
	return nil
end)

local espTitle = LPH_JIT(function(choice, hp, max, precomputed)
	local name
	if choice.kind == "players" then
		local other = p:GetPlayerFromCharacter(choice.target)
		name = if other then other.DisplayName else "Player"
	elseif choice.kind == "enemies" then
		name = "Enemy"
	else
		return choice.target.Name
	end
	if not precomputed then hp, max = readHealth(choice.target, choice.kind) end
	if type(hp) == "number" and type(max) == "number" and max > 0 then
		return name .. " | HP " .. math.floor(hp + 0.5) .. "/" .. math.floor(max + 0.5)
	end
	local maximum = choice.maxHp
	return if type(maximum) == "number" then name .. " | HP ?/" .. tostring(math.floor(maximum)) else name .. " | HP ?"
end)

local function useLibrary(entry, choice, color)
	if not ov.lib or ov.lib.Destroyed == true then return false end
	if entry.esp and entry.esp.Deleted == true then entry.esp = nil end
	if not entry.esp then
		local settings = {
			Name = espTitle(choice),
			Model = choice.target,
			TextModel = choice.part,
			ESPType = "Highlight",
			Color = color,
			FillColor = color,
			OutlineColor = color,
			FillTransparency = 0.89,
			OutlineTransparency = 0.08,
			MaxDistance = 100000,
			StudsOffset = Vector3.new(0, 3.3, 0),
			TextSize = 12,
			Box2D = {Enabled = false},
			Tracer = {Enabled = false},
			Arrow = {Enabled = false},
			Box3D = {Enabled = false},
			Skeleton = {Enabled = false}
		}
		local ok, result = pcall(ov.lib.Add, ov.lib, settings)
		if not ok or type(result) ~= "table" then return false end
		entry.esp = result
		if type(result.Render) == "function" then
			entry.render = result.Render
			result.Render = function() end
		end
		entry.espColor = color
	end
	local e = entry.esp
	if e.CurrentSettings then
		e.CurrentSettings.MaxDistance = 100000
		if entry.espColor ~= color then
			pcall(e.SetEveryColor, e, color, true)
			entry.espColor = color
		end
	end
	return true
end

local function ensureBillboard(entry)
	if entry.bar then return end
	local pg = player:FindFirstChildOfClass("PlayerGui")
	if not pg then return end
	local gui = Instance.new("BillboardGui")
	gui.Name = "MoonHP"
	gui.Size = UDim2.fromOffset(98, 22)
	gui.AlwaysOnTop = true
	gui.Enabled = false
	gui.MaxDistance = 100000
	gui.ResetOnSpawn = false
	gui.Parent = pg
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(10, 15, 24)
	bg.BackgroundTransparency = 0.12
	bg.BorderSizePixel = 0
	bg.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 5)
	corner.Parent = bg
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(105, 120, 145)
	stroke.Transparency = 0.3
	stroke.Thickness = 1
	stroke.Parent = bg
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Position = UDim2.fromOffset(2, 2)
	fill.Size = UDim2.fromOffset(94, 18)
	fill.BackgroundColor3 = Color3.fromRGB(65, 210, 125)
	fill.BorderSizePixel = 0
	fill.Parent = bg
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, 4)
	round.Parent = fill
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 11
	label.TextStrokeTransparency = 0.48
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.Text = "HP —"
	label.ZIndex = 3
	label.Parent = bg
	entry.bar = gui
	entry.barFill = fill
	entry.barLabel = label
end

local function ensureEnemyName(entry, choice, color)
	if not entry.nameLabel then
		local pg = player:FindFirstChildOfClass("PlayerGui")
		if not pg then return end
		local gui = Instance.new("BillboardGui")
		gui.Name = "MoonEnemyName"
		gui.Size = UDim2.fromOffset(190, 22)
		gui.AlwaysOnTop = true
		gui.MaxDistance = 100000
		gui.ResetOnSpawn = false
		gui.StudsOffsetWorldSpace = Vector3.new(0, 4.2, 0)
		gui.Parent = pg
		local label = Instance.new("TextLabel")
		label.Name = "Name"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.TextSize = 12
		label.Font = Enum.Font.GothamBold
		label.TextColor3 = color
		label.TextStrokeTransparency = 0.27
		label.Parent = gui
		entry.nameLabel = gui
		entry.nameText = label
	end
	local anchor = choice.part
	if entry.nameLabel.Adornee ~= anchor then entry.nameLabel.Adornee = anchor end
	if entry.nameText.TextColor3 ~= color then entry.nameText.TextColor3 = color end
	local title = espTitle(choice)
	if entry.nameText.Text ~= title then entry.nameText.Text = title end
end

local function ensureLootLabel(entry, choice, color)
	if not entry.lootLabel then
		local pg = player:FindFirstChildOfClass("PlayerGui")
		if not pg then return end
		local gui = Instance.new("BillboardGui")
		gui.Name = "MoonLootLabel"
		gui.Size = UDim2.fromOffset(154, 24)
		gui.AlwaysOnTop = true
		gui.MaxDistance = 100000
		gui.ResetOnSpawn = false
		gui.StudsOffsetWorldSpace = Vector3.new(0, 2.4, 0)
		gui.Parent = pg
		local textLabel = Instance.new("TextLabel")
		textLabel.Name = "Name"
		textLabel.Size = UDim2.fromScale(1, 1)
		textLabel.BackgroundTransparency = 1
		textLabel.Font = Enum.Font.GothamBold
		textLabel.TextSize = 12
		textLabel.TextStrokeTransparency = 0.28
		textLabel.TextColor3 = color
		textLabel.Parent = gui
		entry.lootLabel = gui
		entry.lootText = textLabel
	end
	if entry.lootLabel.Adornee ~= choice.part then entry.lootLabel.Adornee = choice.part end
	if entry.lootText.Text ~= choice.target.Name then entry.lootText.Text = choice.target.Name end
	if entry.lootText.TextColor3 ~= color then entry.lootText.TextColor3 = color end
end

local candidate = LPH_JIT(function(list, found, target, kind)
	if not target or not target:IsDescendantOf(workspace) or found[target] then return end
	local settings = ov.settings[kind]
	if not settings or not settings.enabled then return end
	if kind == "enemies" and deadEnemy(target) then return end
	if kind == "containers" and not lootableContainer(target) then return end
	local part = bodyPart(target)
	local camera = workspace.CurrentCamera
	if not camera or not part or part.Position.Y < -1000 then return end
	local own = player.Character
	local root = own and own:FindFirstChild("HumanoidRootPart")
	local reference = if root then root.Position else camera.CFrame.Position
	local distance = (reference - part.Position).Magnitude
	if distance > settings.range then return end
	if not ov.ids[target] then
		ov.nextId += 1
		ov.ids[target] = ov.nextId
	end
	table.insert(list, {target = target, part = part, kind = kind, distance = distance, id = ov.ids[target]})
	found[target] = true
end)

local addContainerCandidate = LPH_JIT(function(list, found, target, reference)
	if found[target] or not target:IsDescendantOf(workspace) then return end
	local part
	local position
	if target:IsA("BasePart") then
		part = target
		position = part.Position
	elseif target:IsA("Model") then
		part = target.PrimaryPart
		position = if part then part.Position else target:GetPivot().Position
	else
		return
	end
	if position.Y < -1000 then return end
	local settings = ov.settings.containers
	local distance = (reference - position).Magnitude
	if distance > settings.range then return end
	if target:GetAttribute("Looted") == true or target:GetAttribute("Empty") == true or target:GetAttribute("Depleted") == true then return end
	if not ov.ids[target] then
		ov.nextId += 1
		ov.ids[target] = ov.nextId
	end
	table.insert(list, {target = target, part = part, kind = "containers", distance = distance, id = ov.ids[target]})
	found[target] = true
end)

local scanOnce = LPH_JIT(function()
	if not ov.active or not state.active then return end
	if not ov.settings.containers.enabled then
		for target in pairs(ov.promptCache) do forgetContainerPrompts(target) end
	end
	local found, choices = {}, {}
	if ov.settings.containers.enabled then
		for target in pairs(ov.promptCache) do
			if not ov.taggedContainers[target] or not target:IsDescendantOf(workspace) then
				forgetContainerPrompts(target)
				ov.containerParts[target] = nil
			end
		end
	end
    local zombieRecords
    if ov.settings.enemies.enabled then
        if not ov.zombieRecords or os.clock() > (ov.nextZombieRefresh or 0) then
            ov.zombieRecords = zombieTypeInfo()
            ov.nextZombieRefresh = os.clock() + 1.6
        end
        zombieRecords = ov.zombieRecords
    end
	if ov.settings.players.enabled then
		for _, other in ipairs(p:GetPlayers()) do
			if other ~= player and other.Character then
				candidate(choices, found, other.Character, "players")
			end
		end
	end
	if ov.settings.enemies.enabled then
		local hush = workspace:FindFirstChild("HushLocal")
		local zombies = hush and hush:FindFirstChild("Zombies")
		if zombies then
			for _, item in ipairs(zombies:GetChildren()) do
				if item:IsA("Model") then
					candidate(choices, found, item, "enemies")
				elseif item:IsA("Folder") then
					for _, nested in ipairs(item:GetChildren()) do
						if nested:IsA("Model") then
							candidate(choices, found, nested, "enemies")
						end
					end
				end
			end
		end
		for tagged in pairs(ov.enemyTags) do
            local model = tagged:IsA("Model") and tagged or tagged:FindFirstAncestorWhichIsA("Model")
            if model and not p:GetPlayerFromCharacter(model) then
                candidate(choices, found, model, "enemies")
            end
        end
	end
	if ov.settings.containers.enabled then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local camera = workspace.CurrentCamera
		if root or camera then
			local reference = if root then root.Position else camera.CFrame.Position
			local checked = 0
			for item in pairs(ov.taggedContainers) do
				addContainerCandidate(choices, found, item, reference)
				checked += 1
				if checked % 300 == 0 then task.wait() end
				if not ov.active or not state.active then return end
			end
		end
	end
	local priority = {players = 1, enemies = 2, containers = 3}
	table.sort(choices, function(a, b)
		local first = priority[a.kind] or 4
		local second = priority[b.kind] or 4
		if first ~= second then return first < second end
		if math.abs(a.distance - b.distance) > 3 then return a.distance < b.distance end
		return a.id < b.id
	end)
	local chosen = {}
	local used = {players = 0, enemies = 0, containers = 0}
	local combatIndex = 0
	local newContainerVisuals = 0
	for _, choice in ipairs(choices) do
		if not ov.active or not state.active then return end
		local kind = choice.kind
		if used[kind] >= ov.limits[kind] then continue end
		if kind == "containers" then
			if not lootableContainer(choice.target) then continue end
			if not choice.part then
				local cachedPart = ov.containerParts[choice.target]
				if cachedPart and cachedPart:IsDescendantOf(choice.target) then
					choice.part = cachedPart
				else
					choice.part = bodyPart(choice.target)
					ov.containerParts[choice.target] = choice.part
				end
			end
			if not choice.part then continue end
		end
		used[kind] += 1
		if kind ~= "containers" then combatIndex += 1 end
		chosen[choice.target] = true
		local entry = ov.entries[choice.target]
		if not entry then
			entry = {target = choice.target}
			ov.entries[choice.target] = entry
			if kind == "containers" then
				newContainerVisuals += 1
			end
		end
		entry.kind = choice.kind
		entry.part = choice.part
		if choice.kind == "enemies" then
			if not entry.maxHp or os.clock() > (entry.nextMaxHpCheck or 0) then
                entry.maxHp = zombieMaximum(choice.part, zombieRecords)
                entry.nextMaxHpCheck = os.clock() + (entry.maxHp and 8 or 2)
            end
            choice.maxHp = entry.maxHp
		else
			entry.maxHp = nil
		end
		local settings = ov.settings[choice.kind]
		local libraryUsed = kind ~= "containers" and combatIndex <= ov.libraryLimit and useLibrary(entry, choice, settings.color)
		if not libraryUsed and entry.esp then
			pcall(entry.esp.Destroy, entry.esp)
			entry.esp = nil
		end
		if libraryUsed then
			if entry.highlight then entry.highlight:Destroy() entry.highlight = nil end
			if entry.outline then entry.outline:Destroy() entry.outline = nil end
		elseif kind ~= "containers" and combatIndex <= ov.highlights then
			if entry.outline then entry.outline:Destroy() entry.outline = nil end
			if not entry.highlight then
				entry.highlight = Instance.new("Highlight")
				entry.highlight.Name = "MoonHighlight"
				entry.highlight.FillTransparency = 0.88
				entry.highlight.OutlineTransparency = 0.08
				entry.highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				entry.highlight.Parent = ov.root
			end
			entry.highlight.Adornee = choice.target
			entry.highlight.FillColor = settings.color
			entry.highlight.OutlineColor = settings.color
		else
			if entry.highlight then entry.highlight:Destroy() entry.highlight = nil end
			if not entry.outline then
				entry.outline = Instance.new("SelectionBox")
				entry.outline.Name = "MoonOutline"
				entry.outline.LineThickness = 0.04
				entry.outline.SurfaceTransparency = 1
				entry.outline.Parent = ov.root
			end
			if entry.outline.Adornee ~= choice.part then entry.outline.Adornee = choice.part end
			if entry.outline.Color3 ~= settings.color then entry.outline.Color3 = settings.color end
		end
		if kind == "containers" then
			ensureLootLabel(entry, choice, settings.color)
			if entry.nameLabel then entry.nameLabel:Destroy() entry.nameLabel = nil entry.nameText = nil end
		else
			ensureEnemyName(entry, choice, settings.color)
		end
		if kind ~= "containers" and entry.lootLabel then
			entry.lootLabel:Destroy()
			entry.lootLabel = nil
			entry.lootText = nil
		end
		if entry.kind ~= "containers" and settings.health then
			ensureBillboard(entry)
		elseif entry.bar then
			entry.bar.Enabled = false
		end
		if newContainerVisuals >= 7 then
			newContainerVisuals = 0
			task.wait()
		end
	end
	for target, entry in pairs(ov.entries) do
		if not chosen[target] then
			clearEntry(entry)
			ov.entries[target] = nil
		end
	end
end)

local function scan()
	if not ov.active or not state.active then return end
	if ov.scanning then
		ov.scanAgain = true
		return
	end
	ov.scanning = true
	pcall(scanOnce)
	ov.scanning = false
	if ov.scanAgain and ov.active then
		ov.scanAgain = false
		task.defer(scan)
	end
end

ov.requestScan = function()
	if not ov.active or ov.scanScheduled then return end
	ov.scanScheduled = true
	task.defer(function()
		ov.scanScheduled = false
		if ov.active and state.active then scan() end
	end)
end

local updateHealth = LPH_JIT(function()
	for target, entry in pairs(ov.entries) do
		local settings = ov.settings[entry.kind]
		local locked = entry.kind == "containers" and target:GetAttribute("Locked")
		local invalidContainer = entry.kind == "containers" and (target:GetAttribute("Looted") == true or target:GetAttribute("Empty") == true or target:GetAttribute("Depleted") == true or locked == true or type(locked) == "string" and locked ~= "" or target:GetAttribute("Cargo") == true and tonumber(target:GetAttribute("CargoOwner")) ~= player.UserId)
		if entry.kind == "enemies" and deadEnemy(target) or invalidContainer then
			clearEntry(entry)
			ov.entries[target] = nil
		else
			local hp, maximum
			if entry.kind ~= "containers" then
				hp, maximum = readHealth(entry.target, entry.kind)
				if entry.nameText then
					local label = espTitle(entry, hp, maximum, true)
					if entry.nameText.Text ~= label then entry.nameText.Text = label end
				end
			end
			if entry.bar then
				local enabled = settings and settings.enabled and settings.health and entry.part and entry.part.Parent
				local visible = enabled == true
				if entry.bar.Enabled ~= visible then entry.bar.Enabled = visible end
				if enabled then
					local head = entry.healthHead
					if head and (not head.Parent or not head:IsDescendantOf(entry.target)) then
						head = nil
						entry.healthHead = nil
					end
					if not head and entry.target:IsA("Model") then
						local found = entry.target:FindFirstChild("Head", true)
						if found and found:IsA("BasePart") then
							head = found
							entry.healthHead = head
						end
					end
					local anchor = head or entry.part
					if entry.bar.Adornee ~= anchor then entry.bar.Adornee = anchor end
					local offset = if head then Vector3.new(0, head.Size.Y * 0.5 + 1.2, 0) else Vector3.new(0, 4, 0)
					if entry.bar.StudsOffsetWorldSpace ~= offset then entry.bar.StudsOffsetWorldSpace = offset end
					if hp and maximum and maximum > 0 then
						if entry.lastBarHp ~= hp or entry.lastBarMax ~= maximum then
							local fraction = math.clamp(hp / maximum, 0, 1)
							entry.barFill.Size = UDim2.fromOffset(math.floor(94 * fraction + 0.5), 18)
							entry.barFill.BackgroundColor3 = Color3.fromRGB(math.floor(225 * (1 - fraction) + 30), math.floor(175 * fraction + 45), 75)
							entry.barLabel.Text = "HP " .. math.floor(hp + 0.5) .. " / " .. math.floor(maximum + 0.5)
							entry.lastBarHp, entry.lastBarMax = hp, maximum
						end
					elseif entry.lastBarHp ~= false or entry.lastBarMax ~= entry.maxHp then
						entry.barFill.Size = UDim2.fromOffset(0, 18)
						entry.barLabel.Text = if type(entry.maxHp) == "number" then "HP ? / " .. tostring(math.floor(entry.maxHp)) else "HP ?"
						entry.lastBarHp, entry.lastBarMax = false, entry.maxHp
					end
				end
			end
		end
	end
end)

tab:CreateSection({name = "Players"})
for _, definition in ipairs({{"players", "Players"}, {"enemies", "Enemies"}}) do
	local key, name = definition[1], definition[2]
	if key == "enemies" then tab:CreateSection({name = "Enemies"}) end
	local settings = ov.settings[key]
	local controls = ov.controls[key]
	controls.enabled = tab:CreateToggle({
		name = name .. " ESP",
		value = false,
		forgetState = true,
		callback = function(value)
			settings.enabled = value == true
			scan()
			updateHealth()
		end
	})
	controls.range = tab:CreateSlider({
		name = name .. " Distance",
		range = {100, 5000},
		increment = 50,
		value = settings.range,
		suffix = " studs",
		forgetState = true,
		callback = function(value)
			settings.range = tonumber(value) or 5000
		end
	})
	controls.color = tab:CreateColorPicker({
		name = name .. " Color",
		color = settings.color,
		forgetState = true,
		callback = function(color)
			if typeof(color) == "Color3" then settings.color = color end
		end
	})
	controls.health = tab:CreateToggle({
		name = name .. " HP Bars",
		value = true,
		forgetState = true,
		callback = function(value)
			settings.health = value == true
			updateHealth()
		end
	})
end

tab:CreateSection({name = "Lootable Containers"})
local containerSetting = ov.settings.containers
ov.controls.containers.enabled = tab:CreateToggle({
	name = "Lootable Container ESP",
	value = false,
	forgetState = true,
	callback = function(value)
		containerSetting.enabled = value == true
		ov.requestScan()
	end
})
ov.controls.containers.range = tab:CreateSlider({
	name = "Container Distance",
	range = {100, 5000},
	increment = 50,
	value = containerSetting.range,
	suffix = " studs",
	forgetState = true,
	callback = function(value)
		containerSetting.range = tonumber(value) or 3500
	end
})
ov.controls.containers.color = tab:CreateColorPicker({
	name = "Container Color",
	color = containerSetting.color,
	forgetState = true,
	callback = function(value)
		if typeof(value) == "Color3" then containerSetting.color = value end
	end
})

task.spawn(function()
	while state.active and ov.active do
		pcall(scan)
		task.wait(0.95)
	end
end)
task.spawn(function()
	while state.active and ov.active do
		pcall(updateHealth)
		task.wait(0.28)
	end
end)

task.spawn(function()
    while state.active and ov.active do
        if ov.settings.containers.enabled then
            local camera = workspace.CurrentCamera
            if camera then
                local view = camera.ViewportSize
                for _, entry in pairs(ov.entries) do
                    if entry.kind == "containers" and entry.part and entry.part.Parent then
                        local screen = camera:WorldToViewportPoint(entry.part.Position)
                        local visible = screen.Z > 0 and screen.X >= -160 and screen.Y >= -160 and screen.X <= view.X + 160 and screen.Y <= view.Y + 160
                        if entry.outline and entry.outline.Visible ~= visible then entry.outline.Visible = visible end
                        if entry.lootLabel and entry.lootLabel.Enabled ~= visible then entry.lootLabel.Enabled = visible end
                    end
                end
            end
            task.wait(0.08)
        else
            task.wait(0.35)
        end
    end
end)

state.visualCleanup = function()
	ov.active = false
	for _, connection in ipairs(ov.containerConnections) do
		connection:Disconnect()
	end
    for _, connection in ipairs(ov.enemyTagConnections) do connection:Disconnect() end
    table.clear(ov.enemyTags)
	table.clear(ov.taggedContainers)
	for target in pairs(ov.promptCache) do forgetContainerPrompts(target) end
	table.clear(ov.containerParts)
	table.clear(ov.healthSources)
	for target, entry in pairs(ov.entries) do
		clearEntry(entry)
		ov.entries[target] = nil
	end
	ov.root:Destroy()
end

local playerLab = {
	stamina = 100,
	jump = false,
	infiniteJump = false,
	lastJumpAt = 0,
	holdStamina = false,
	staminaUntil = 0,
	staminaBackend = "not installed",
	saved = setmetatable({}, {__mode = "k"}),
	active = true
}
local statsTab = window:CreateTab({name = "Misc"})

local function installStaminaHook()
	local registry = rawget(environment, "MoonStaminaHookV2")
	if type(registry) == "table" and registry.installed then
		registry.lab = playerLab
		registry.owner = player
		playerLab.staminaBackend = "hookmetamethod(GetAttribute)"
		return true
	end
	if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
		playerLab.staminaBackend = "hookmetamethod unavailable"
		return false
	end
	registry = {lab = playerLab, owner = player, installed = false}
	local intercept = LPH_NO_VIRTUALIZE(function(self, ...)
		local lab = registry.lab
		if lab and lab.active and (lab.holdStamina or (lab.staminaUntil ~= 0 and os.clock() < lab.staminaUntil))
			and self == registry.owner.Character and getnamecallmethod() == "GetAttribute" then
			local attribute = select(1, ...)
			do
				if attribute == "Stamina" then
					return lab.stamina
				end
				if attribute == "Exhausted" and lab.stamina > 1.5 then
					return false
				end
			end
		end
		return registry.original(self, ...)
	end)
	local wrapped = intercept
	if type(newcclosure) == "function" then
		local success, result = pcall(newcclosure, intercept)
		if success and type(result) == "function" then
			wrapped = result
		end
	end
	local success, original = pcall(hookmetamethod, game, "__namecall", wrapped)
	if success and type(original) == "function" then
		registry.original = original
		registry.installed = true
		environment.MoonStaminaHookV2 = registry
		playerLab.staminaBackend = "hookmetamethod(GetAttribute)"
		return true
	end
	playerLab.staminaBackend = "hookmetamethod failed"
	return false
end

local function setStamina()
	local character = player.Character
	if not character or not character.Parent then
		return false
	end
	if playerLab.saved[character] == nil then
		playerLab.saved[character] = {value = character:GetAttribute("Stamina"), exhausted = character:GetAttribute("Exhausted")}
	end
	if character:GetAttribute("Stamina") ~= playerLab.stamina then
		character:SetAttribute("Stamina", playerLab.stamina)
	end
	if playerLab.stamina > 1.5 and character:GetAttribute("Exhausted") ~= false then
		character:SetAttribute("Exhausted", false)
	end
	playerLab.staminaUntil = os.clock() + 8
	installStaminaHook()
	return true
end

local function applyJump()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or not (playerLab.jump or playerLab.infiniteJump) then
		return
	end
	if state.jumpStates[humanoid] == nil then
		state.jumpStates[humanoid] = humanoid:GetStateEnabled(Enum.HumanoidStateType.Jumping)
	end
	pcall(function()
		if not humanoid:GetStateEnabled(Enum.HumanoidStateType.Jumping) then
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		end
		if not humanoid.UseJumpPower then humanoid.UseJumpPower = true end
		if humanoid.JumpPower ~= 50 then humanoid.JumpPower = 50 end
	end)
end

statsTab:CreateSection({name = "Stamina"})
playerLab.staminaControl = statsTab:CreateSlider({
	name = "Stamina Value",
	range = {0, 100},
	increment = 1,
	value = 100,
	forgetState = true,
	callback = function(value)
		playerLab.stamina = tonumber(value) or 100
	end
})
statsTab:CreateButton({
	name = "Set Stamina",
	callback = function()
		local success = setStamina()
		notify(if success then "Stamina applied" else "Character unavailable")
	end
})
playerLab.lockControl = statsTab:CreateToggle({
	name = "Lock Stamina",
	value = false,
	forgetState = true,
	callback = function(value)
		playerLab.holdStamina = value == true
		if value then
			setStamina()
		else
			playerLab.staminaUntil = 0
		end
	end
})
statsTab:CreateSection({name = "Movement"})
playerLab.jumpControl = statsTab:CreateToggle({
	name = "Allow Jump",
	value = false,
	forgetState = true,
	callback = function(value)
		playerLab.jump = value == true
		state.allowJump = playerLab.jump or playerLab.infiniteJump
		if playerLab.jump or playerLab.infiniteJump then
			applyJump()
		else
			restoreJump()
		end
	end
})

playerLab.infiniteJumpControl = statsTab:CreateToggle({
	name = "Infinite Jump",
	value = false,
	forgetState = true,
	callback = function(value)
		playerLab.infiniteJump = value == true
		playerLab.lastJumpAt = 0
		state.allowJump = playerLab.jump or playerLab.infiniteJump
		if state.allowJump then
			applyJump()
		else
			restoreJump()
		end
	end
})

local function requestJump()
	if not playerLab.active or not (playerLab.jump or playerLab.infiniteJump) or uis:GetFocusedTextBox() then return end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or character:GetAttribute("Dead") == true or character:GetAttribute("Downed") == true then return end
	if playerLab.infiniteJump then
		local now = os.clock()
		if now - playerLab.lastJumpAt < 0.17 then return end
		playerLab.lastJumpAt = now
		applyJump()
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and humanoid.FloorMaterial == Enum.Material.Air then
			local v = root.AssemblyLinearVelocity
			local power = math.clamp(tonumber(humanoid.JumpPower) or 50, 38, 60)
			root.AssemblyLinearVelocity = Vector3.new(v.X, math.max(v.Y, power), v.Z)
		end
		pcall(humanoid.ChangeState, humanoid, Enum.HumanoidStateType.Jumping)
	end
	humanoid.Jump = true
end

local labConnections = {}
table.insert(labConnections, player.CharacterRemoving:Connect(function(character)
    playerLab.saved[character] = nil
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if humanoid then state.jumpStates[humanoid] = nil end
end))
table.insert(labConnections, uis.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.Space then
		requestJump()
	end
end))
table.insert(labConnections, uis.JumpRequest:Connect(requestJump))

task.spawn(function()
	while state.active and playerLab.active do
		if playerLab.holdStamina then
			pcall(setStamina)
		elseif playerLab.staminaUntil ~= 0 and os.clock() >= playerLab.staminaUntil then
			playerLab.staminaUntil = 0
		end
		if playerLab.jump or playerLab.infiniteJump then
			pcall(applyJump)
		end
		task.wait(0.2)
	end
end)

state.addonCleanup = function()
	playerLab.active = false
	playerLab.holdStamina = false
	playerLab.infiniteJump = false
	playerLab.staminaUntil = 0
	local registry = rawget(environment, "MoonStaminaHookV2")
	if type(registry) == "table" and registry.lab == playerLab then
		registry.lab = nil
	end
	for _, connection in ipairs(labConnections) do
		connection:Disconnect()
	end
	for character, saved in pairs(playerLab.saved) do
		if character and character.Parent then
			pcall(function()
				character:SetAttribute("Stamina", saved.value)
				character:SetAttribute("Exhausted", saved.exhausted)
			end)
		end
	end
	state.allowJump = false
	restoreJump()
end



local beta = {
	active = true,
	controllers = {},
	controls = {},
	settings = {
		autoSprint = false,
		antiSlowdown = false,
		instantProximity = false,
		lowGraphics = false,
		changeTime = false,
		clockTime = 12
	},
	connections = {},
	retryAt = {},
	savedEffects = setmetatable({}, {__mode = "k"}),
	effectWatches = setmetatable({}, {__mode = "k"}),
	qualitySaved = nil,
	timeMode = nil,
	timeRefresh = 0,
	sprintState = nil,
	initialClockTime = nil,
	profile = "default"
}

local lighting = game:GetService("Lighting")
beta.settings.clockTime = math.floor(lighting.ClockTime * 2 + 0.5) / 2

local function controller(name)
    if type(beta.controllers[name]) == "table" then return beta.controllers[name] end
    if name == "Input" and state.inputController then
        beta.controllers[name] = state.inputController
        return state.inputController
    end
    local now = os.clock()
    if now < (beta.retryAt[name] or 0) then return nil end
    beta.retryAt[name] = now + 1.5
    local scripts = player:FindFirstChildOfClass("PlayerScripts")
    if not scripts then return nil end
    local module = scripts:FindFirstChild(name, true)
    if not module or not module:IsA("ModuleScript") then return nil end
    local ok, result = pcall(require, module)
    if ok and type(result) == "table" then
        beta.controllers[name] = result
        return result
    end
    return nil
end

local movementHooks = rawget(environment, "MoonMovementHooks")
if type(movementHooks) ~= "table" then
	movementHooks = {speedInstalled = false, attributeInstalled = false}
	environment.MoonMovementHooks = movementHooks
end
movementHooks.owner = beta

local function installAntiSlowdown()
	local rep = game:GetService("ReplicatedStorage")
	local hush = rep:FindFirstChild("Hush")
	local shared = hush and hush:FindFirstChild("Shared")
	local module = shared and shared:FindFirstChild("Skills")
	if not module then return false end
	local ok, skills = pcall(require, module)
	if not ok or type(skills) ~= "table" or type(skills.moveSpeed) ~= "function" then return false end
	if not movementHooks.speedInstalled then
		local original = skills.moveSpeed
		local altered = LPH_NO_VIRTUALIZE(function(data, constants)
			local owner = movementHooks.owner
			if owner and owner.active and owner.settings.antiSlowdown and type(data) == "table" then
				local clean = table.clone(data)
				clean.fracture = false
				if type(clean.maxWeight) == "number" and clean.maxWeight > 0 and type(clean.weight) == "number" then
					clean.weight = math.min(clean.weight, clean.maxWeight)
				end
				if not clean.dead and not clean.downed then
					clean.action = ""
				end
				return movementHooks.speedOriginal(clean, constants)
			end
			return movementHooks.speedOriginal(data, constants)
		end)
		local installed = false
		if type(hookfunction) == "function" then
			local worked, previous = pcall(hookfunction, original, altered)
			if worked and type(previous) == "function" then
				movementHooks.speedOriginal = previous
				movementHooks.speedInstalled = true
				installed = true
			end
		end
		if not installed then
			movementHooks.speedOriginal = original
			skills.moveSpeed = altered
			movementHooks.speedInstalled = true
		end
	end
	if not movementHooks.attributeInstalled and type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
		local intercept = LPH_NO_VIRTUALIZE(function(self, ...)
			local owner = movementHooks.owner
			if owner and owner.active and owner.settings.antiSlowdown and self == player.Character and getnamecallmethod() == "GetAttribute" then
				local attr = select(1, ...)
				if attr == "SnareMul" or attr == "SwingSlowMul" or attr == "ExhaustedWalkMul" then
					return 1
				end
				if attr == "ChokeMul" then
					return nil
				end
			end
			return movementHooks.attributeOriginal(self, ...)
		end)
		local wrapper = intercept
		if type(newcclosure) == "function" then
			local wrapped, value = pcall(newcclosure, intercept)
			if wrapped and type(value) == "function" then wrapper = value end
		end
		local installed, previous = pcall(hookmetamethod, game, "__namecall", wrapper)
		if installed and type(previous) == "function" then
			movementHooks.attributeOriginal = previous
			movementHooks.attributeInstalled = true
		end
	end
	return movementHooks.speedInstalled
end

local promptLab = {saved = setmetatable({}, {__mode = "k"}), connections = {}}

local function forgetPrompt(prompt, restore)
    local saved = promptLab.saved[prompt]
    if not saved then return end
    if saved.connection then saved.connection:Disconnect() end
    promptLab.saved[prompt] = nil
    if restore and prompt and prompt.Parent then
        pcall(function() prompt.HoldDuration = saved.duration end)
    end
end

local function watchPrompt(prompt)
    if not beta.active or not beta.settings.instantProximity or not prompt:IsA("ProximityPrompt") then return end
    if promptLab.saved[prompt] then return end
    local saved = {duration = prompt.HoldDuration}
    promptLab.saved[prompt] = saved
    saved.connection = prompt:GetPropertyChangedSignal("HoldDuration"):Connect(function()
        if beta.active and beta.settings.instantProximity and prompt.Parent and prompt.HoldDuration ~= 0 then
            prompt.HoldDuration = 0
        end
    end)
    prompt.HoldDuration = 0
end

local function setInstantProximity(enabled)
    beta.settings.instantProximity = enabled == true
    if enabled then
        if #promptLab.connections == 0 then
            table.insert(promptLab.connections, workspace.DescendantAdded:Connect(function(instance)
                if instance:IsA("ProximityPrompt") then watchPrompt(instance) end
            end))
            table.insert(promptLab.connections, workspace.DescendantRemoving:Connect(function(instance)
                if promptLab.saved[instance] then forgetPrompt(instance, false) end
            end))
            table.insert(promptLab.connections, game:GetService("ProximityPromptService").PromptShown:Connect(watchPrompt))
        end
    else
        for _, connection in ipairs(promptLab.connections) do connection:Disconnect() end
        table.clear(promptLab.connections)
        for prompt in pairs(promptLab.saved) do forgetPrompt(prompt, true) end
    end
end

local function activeCharacter()
	local character = player.Character
	if not character or not character.Parent or character:GetAttribute("Dead") == true or character:GetAttribute("Downed") == true then
		return nil
	end
	return character
end

local function raidReady()
	return player:GetAttribute("Place") == "Raid" and activeCharacter() ~= nil
end

local function setAutoSprint(enabled)
	beta.settings.autoSprint = enabled == true
	if not beta.settings.autoSprint and beta.sprintState ~= nil then
		local input = controller("Input")
		if input and type(input.setToggle) == "function" then
			pcall(input.setToggle, "sprint", false)
		end
		beta.sprintState = nil
	end
end

local function stepAutoSprint()
	if not beta.settings.autoSprint then return end
	local input = controller("Input")
	if not raidReady() then
		if beta.sprintState == true and input and type(input.setToggle) == "function" then
			pcall(input.setToggle, "sprint", false)
		end
		beta.sprintState = nil
		return
	end
	if not input or type(input.moveVector) ~= "function" or type(input.setToggle) ~= "function" then
		return
	end
	local ok, move = pcall(input.moveVector)
	if not ok or typeof(move) ~= "Vector3" then return end
	local character = activeCharacter()
	local stamina = character and character:GetAttribute("Stamina")
	local blocked = character and (character:GetAttribute("Exhausted") == true or character:GetAttribute("Fracture") == true)
	local aiming = type(input.isAiming) == "function" and input.isAiming()
	local sneaking = type(input.isSneaking) == "function" and input.isSneaking()
	local desired = move.Magnitude > 0.12 and not blocked and not aiming and not sneaking and (type(stamina) ~= "number" or stamina > 5)
	if beta.sprintState ~= desired then
		local changed = pcall(input.setToggle, "sprint", desired)
		if changed then beta.sprintState = desired end
	end
end

local function suppressEffect(object)
    if not beta.active or not beta.settings.lowGraphics or not object.Parent then return end
    if not (object:IsA("ParticleEmitter") or object:IsA("Trail") or object:IsA("Beam")) then return end
    if object.Name == "MoonMeleeRange" then return end
    if beta.savedEffects[object] == nil then beta.savedEffects[object] = object.Enabled end
    if object.Enabled then object.Enabled = false end
end

local function setLowGraphics(enabled)
    enabled = enabled == true
    if beta.lowApplied == enabled then return end
    beta.lowApplied = enabled
    beta.settings.lowGraphics = enabled
    beta.lowGraphicsToken = (beta.lowGraphicsToken or 0) + 1
    local token = beta.lowGraphicsToken
    local atmo = controller("Atmosphere")
    if not enabled then
        if beta.lowAdded then beta.lowAdded:Disconnect() beta.lowAdded = nil end
        for object, original in pairs(beta.savedEffects) do
            if object and object.Parent and object.Enabled ~= original then
                pcall(function() object.Enabled = original end)
            end
            beta.savedEffects[object] = nil
        end
        if atmo and type(atmo.setQuality) == "function" then
            pcall(atmo.setQuality, beta.qualitySaved or "auto")
        end
        beta.qualitySaved = nil
        return
    end
    if atmo and type(atmo.setQuality) == "function" then
        if beta.qualitySaved == nil and type(atmo.quality) == "function" then
            local ok, value = pcall(atmo.quality)
            if ok and type(value) == "number" then beta.qualitySaved = value end
        end
        pcall(atmo.setQuality, 1)
    end
    beta.lowAdded = workspace.DescendantAdded:Connect(suppressEffect)
    task.spawn(function()
        local stack = {workspace}
        local count = 0
        while #stack > 0 and beta.active and beta.settings.lowGraphics and token == beta.lowGraphicsToken do
            local node = table.remove(stack)
            suppressEffect(node)
            for _, child in ipairs(node:GetChildren()) do
                table.insert(stack, child)
            end
            count += 1
            if count % 120 == 0 then task.wait() end
        end
    end)
    task.spawn(function()
        while beta.active and beta.settings.lowGraphics and token == beta.lowGraphicsToken do
            for object in pairs(beta.savedEffects) do
                if not object.Parent then
                    beta.savedEffects[object] = nil
                elseif object.Enabled then
                    object.Enabled = false
                end
            end
            task.wait(0.85)
        end
    end)
end

local timeHook = rawget(environment, "MoonTimePresets")
if type(timeHook) ~= "table" then
	timeHook = {installed = false, owner = nil}
	environment.MoonTimePresets = timeHook
end

local function installTimePresets()
	local rep = game:GetService("ReplicatedStorage")
	local hush = rep:FindFirstChild("Hush")
	local shared = hush and hush:FindFirstChild("Shared")
	local module = shared and shared:FindFirstChild("LightingPresets")
	if not module then return false end
	local ok, presets = pcall(require, module)
	if not ok or type(presets) ~= "table" or type(presets.resolve) ~= "function" then return false end
	if not timeHook.installed then
		timeHook.original = presets.resolve
		presets.resolve = function(...)
			local result = timeHook.original(...)
			local owner = timeHook.owner
			if owner and owner.active and owner.settings.changeTime and type(result) == "table" and type(result.Lighting) == "table" then
				result.Lighting.ClockTime = owner.settings.clockTime
			end
			return result
		end
		timeHook.installed = true
	end
	timeHook.owner = beta
	return true
end

local function timePreset(hour)
	if hour < 7 or hour >= 20 then return "Night" end
	if hour >= 17 then return "Dusk" end
	return "Day"
end

local function updateTimeMode()
	if not beta.settings.changeTime then return end
	local atmo = controller("Atmosphere")
	if atmo and type(atmo.setOverride) == "function" and installTimePresets() then
		local place = "Raid"
		local weather = "Clear"
		if type(atmo.current) == "function" then
			local ok, info = pcall(atmo.current)
			if ok and type(info) == "table" then
				if type(info.place) == "string" and info.place ~= "" then place = info.place end
				if type(info.weather) == "string" then weather = info.weather end
			end
		end
		local ok = pcall(atmo.setOverride, place, timePreset(beta.settings.clockTime), weather, 0.22)
		if ok then
			beta.timeMode = "native"
			return
		end
	end
	beta.timeMode = "fallback"
	if lighting.ClockTime ~= beta.settings.clockTime then
		lighting.ClockTime = beta.settings.clockTime
	end
end

local function setTimeOverride(enabled)
	enabled = enabled == true
	if enabled then
		if beta.timeMode == nil then
			beta.initialClockTime = lighting.ClockTime
		end
		beta.settings.changeTime = true
		updateTimeMode()
		return
	end
	beta.settings.changeTime = false
	if timeHook.owner == beta then timeHook.owner = nil end
	if beta.timeMode == "native" then
		local atmo = controller("Atmosphere")
		if atmo and type(atmo.clearOverride) == "function" then
			pcall(atmo.clearOverride, 0.35)
		end
	elseif beta.initialClockTime ~= nil then
		lighting.ClockTime = beta.initialClockTime
	end
	beta.initialClockTime = nil
	beta.timeMode = nil
end

local function normalizeProfile(value)
	local safe = tostring(value or ""):gsub("[^%w_-]", "")
	return string.sub(safe, 1, 28) ~= "" and string.sub(safe, 1, 28) or "default"
end

local function configPath()
	return "Moon_" .. normalizeProfile(beta.profile) .. ".json"
end

local function colorArray(color)
	return {math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5)}
end

local function decodeColor(value, fallback)
	if type(value) ~= "table" then return fallback end
	local red = tonumber(value[1])
	local green = tonumber(value[2])
	local blue = tonumber(value[3])
	if not red or not green or not blue then return fallback end
	return Color3.fromRGB(math.clamp(red, 0, 255), math.clamp(green, 0, 255), math.clamp(blue, 0, 255))
end

local function safelySet(control, value)
	if control and type(control.Set) == "function" then
		pcall(control.Set, control, value, true)
	end
end

local function snapshotConfig()
	local visual = {}
	for key, value in pairs(ov.settings) do
		visual[key] = {enabled = value.enabled, health = value.health, range = value.range, color = colorArray(value.color)}
	end
	return {
		version = 1,
		beta = table.clone(beta.settings),
		camera = {extendedZoom = state.extendedZoom, maxDistance = state.maxDistance, fov = state.fov, sensitivity = state.sensitivity, firstPerson = state.firstPerson},
		visual = visual,
		misc = {stamina = playerLab.stamina, holdStamina = playerLab.holdStamina, jump = playerLab.jump, infiniteJump = playerLab.infiniteJump}
	}
end

local function applyConfig(config)
	if type(config) ~= "table" or config.version ~= 1 then return false end
	local camera = config.camera
	if type(camera) == "table" then
		state.maxDistance = math.clamp(tonumber(camera.maxDistance) or 320, 176, 5000)
		state.fov = math.clamp(tonumber(camera.fov) or 75, 55, 110)
		state.sensitivity = math.clamp(tonumber(camera.sensitivity) or 0.23, 0.08, 0.6)
		state.extendedZoom = camera.extendedZoom == true
		safelySet(state.zoomSlider, state.maxDistance)
		safelySet(state.fovSlider, state.fov)
		safelySet(state.sensitivitySlider, state.sensitivity)
		safelySet(state.zoomToggle, state.extendedZoom)
		applyZoom()
		setFirstPerson(camera.firstPerson == true)
		safelySet(state.firstPersonToggle, state.firstPerson)
	end
	if type(config.visual) == "table" then
		for name, values in pairs(config.visual) do
			local setting = ov.settings[name]
			if setting and type(values) == "table" then
				setting.enabled = values.enabled == true
				setting.health = values.health ~= false
				setting.range = math.clamp(tonumber(values.range) or 5000, 100, 5000)
				setting.color = decodeColor(values.color, setting.color)
				local controls = ov.controls and ov.controls[name]
				if controls then
					safelySet(controls.enabled, setting.enabled)
					safelySet(controls.health, setting.health)
					safelySet(controls.range, setting.range)
					safelySet(controls.color, setting.color)
				end
			end
		end
	end
	if type(config.misc) == "table" then
		playerLab.stamina = math.clamp(tonumber(config.misc.stamina) or 100, 0, 100)
		playerLab.holdStamina = config.misc.holdStamina == true
		playerLab.jump = config.misc.jump == true
		playerLab.infiniteJump = config.misc.infiniteJump == true
		state.allowJump = playerLab.jump or playerLab.infiniteJump
		safelySet(playerLab.staminaControl, playerLab.stamina)
		safelySet(playerLab.lockControl, playerLab.holdStamina)
		safelySet(playerLab.jumpControl, playerLab.jump)
		safelySet(playerLab.infiniteJumpControl, playerLab.infiniteJump)
		if playerLab.holdStamina then setStamina() end
		if playerLab.jump or playerLab.infiniteJump then applyJump() else restoreJump() end
	end
	if type(config.beta) == "table" then
		local values = config.beta
		for name, original in pairs(beta.settings) do
			local value = values[name]
			if type(original) == "boolean" and type(value) == "boolean" then
				beta.settings[name] = value
				safelySet(beta.controls[name], value)
			elseif type(original) == "number" and type(value) == "number" then
				beta.settings[name] = value
				safelySet(beta.controls[name], value)
			end
		end
		beta.settings.clockTime = math.clamp(beta.settings.clockTime, 0, 24)
		setAutoSprint(beta.settings.autoSprint)
		if beta.settings.antiSlowdown then installAntiSlowdown() end
		setInstantProximity(beta.settings.instantProximity)
		task.spawn(setLowGraphics, beta.settings.lowGraphics)
		setTimeOverride(beta.settings.changeTime)
	end
	return true
end

local function saveConfig()
	if type(writefile) ~= "function" then
		notify("Config: writefile unavailable")
		return
	end
	local ok, data = pcall(http.JSONEncode, http, snapshotConfig())
	if not ok then
		notify("Config encoding failed")
		return
	end
	local saved = pcall(writefile, configPath(), data)
	notify(if saved then "Config saved: " .. normalizeProfile(beta.profile) else "Config save failed")
end

local function loadConfig()
	if type(readfile) ~= "function" then
		notify("Config: readfile unavailable")
		return
	end
	local success, content = pcall(readfile, configPath())
	if not success or type(content) ~= "string" then
		notify("Config not found: " .. normalizeProfile(beta.profile))
		return
	end
	local decoded, config = pcall(http.JSONDecode, http, content)
	if not decoded or not applyConfig(config) then
		notify("Config invalid")
		return
	end
	notify("Config loaded: " .. normalizeProfile(beta.profile))
end

tab:CreateSection({name = "Performance"})
beta.controls.lowGraphics = tab:CreateToggle({
	name = "Low Graphics Mode",
	value = false,
	forgetState = true,
	callback = function(value)
		task.spawn(setLowGraphics, value == true)
	end
})

tab:CreateSection({name = "Time"})
beta.controls.changeTime = tab:CreateToggle({
	name = "Change Time",
	value = false,
	forgetState = true,
	callback = setTimeOverride
})
beta.controls.clockTime = tab:CreateSlider({
	name = "Clock Time",
	range = {0, 24},
	increment = 0.5,
	value = beta.settings.clockTime,
	suffix = " h",
	forgetState = true,
	callback = function(value)
		beta.settings.clockTime = math.clamp(tonumber(value) or 12, 0, 24)
		if beta.settings.changeTime then
			updateTimeMode()
		end
	end
})

statsTab:CreateSection({name = "Movement Helpers"})
beta.controls.autoSprint = statsTab:CreateToggle({
	name = "Auto Sprint",
	value = false,
	forgetState = true,
	callback = setAutoSprint
})

beta.controls.antiSlowdown = statsTab:CreateToggle({
	name = "Anti Slowdown",
	value = false,
	forgetState = true,
	callback = function(value)
		beta.settings.antiSlowdown = value == true
		if beta.settings.antiSlowdown and not installAntiSlowdown() then
			beta.settings.antiSlowdown = false
			notify("Anti Slowdown unavailable")
		end
	end
})
beta.controls.instantProximity = statsTab:CreateToggle({
	name = "Instant Proximity",
	value = false,
	forgetState = true,
	callback = function(value)
		setInstantProximity(value == true)
	end
})

statsTab:CreateSection({name = "Configurations"})
statsTab:CreateInput({
	name = "Profile Name",
	placeholder = "default",
	value = "default",
	forgetState = true,
	callback = function(value)
		beta.profile = normalizeProfile(value)
	end
})
statsTab:CreateButton({
	name = "Save Config",
	callback = saveConfig
})
statsTab:CreateButton({
	name = "Load Config",
	callback = loadConfig
})

task.spawn(function()
	local nextSprint = 0
	local nextTime = 0
	while state.active and beta.active do
		local now = os.clock()
		if now >= nextSprint then
			nextSprint = now + 0.18
			pcall(stepAutoSprint)
		end
		if now >= nextTime then
			nextTime = now + 2.5
			if beta.settings.changeTime then
				local atmo = controller("Atmosphere")
				if beta.timeMode ~= "native" then
					pcall(updateTimeMode)
				elseif atmo and type(atmo.current) == "function" then
					local ok, info = pcall(atmo.current)
					if ok and type(info) == "table" and (type(info.override) ~= "table" or info.override.time ~= timePreset(beta.settings.clockTime) or info.override.place ~= info.place) then
						pcall(updateTimeMode)
					end
				end
			end
		end
		task.wait(0.06)
	end
end)

local oldAddonCleanup = state.addonCleanup
state.addonCleanup = function()
	beta.active = false
	beta.settings.antiSlowdown = false
	setInstantProximity(false)
	if movementHooks.owner == beta then movementHooks.owner = nil end
	setAutoSprint(false)
	setTimeOverride(false)
	setLowGraphics(false)
	for _, connection in ipairs(beta.connections) do
		connection:Disconnect()
	end
	if type(oldAddonCleanup) == "function" then
		oldAddonCleanup()
	end
end


local weaponTab = window:CreateTab({name = "Weapon"})
local wc = {
	active = true,
	accuracy = false,
	spread = false,
	autoMelee = false,
	showMeleeRange = true,
	targetRange = 850,
	targetPosition = nil,
	meleeDirection = nil,
	meleeUntil = 0,
	nextSwing = 0,
	nextHookCheck = 0,
	lastDirection = nil,
	lastShot = 0,
	library = nil
}
local retiredHooks = rawget(environment, "MoonCombatHooks")
if type(retiredHooks) == "table" then retiredHooks.current = nil end
local hooks = rawget(environment, "MoonCombatHooksV2")
if type(hooks) ~= "table" then
	hooks = {namecallInstalled = false, shotInstalled = false, pelletsInstalled = false}
	environment.MoonCombatHooksV2 = hooks
end
hooks.current = wc

local function weaponDefinitions()
	if wc.library then return wc.library end
	local rep = game:GetService("ReplicatedStorage")
	local hush = rep:FindFirstChild("Hush")
	local shared = hush and hush:FindFirstChild("Shared")
	local module = shared and shared:FindFirstChild("Weapons")
	if not module then return nil end
	local ok, value = pcall(require, module)
	if ok and type(value) == "table" then
		wc.library = value
		return value
	end
	return nil
end

local aimRay = RaycastParams.new()
aimRay.FilterType = Enum.RaycastFilterType.Exclude
aimRay.IgnoreWater = true
aimRay.RespectCanCollide = true

local zombieAlive = LPH_NO_VIRTUALIZE(function(entry)
	if type(entry) ~= "table" or typeof(entry.position) ~= "Vector3" then return false end
	if entry.dead == true or entry.corpse == true or entry.alive == false then return false end
	if entry.state == "dead" or entry.state == "Dead" then return false end
	return true
end)

local rayIgnore = {}
local rayLastCharacter
local rayLastRigs
local rayLastEffects
local zombieVisibleFrom = LPH_NO_VIRTUALIZE(function(origin, target)
    if typeof(origin) ~= "Vector3" or typeof(target) ~= "Vector3" then return false end
    local delta = target - origin
    if delta.Magnitude <= 0.2 then return true end
    local character = player.Character
    local hush = workspace:FindFirstChild("HushLocal")
    local rigs = hush and hush:FindFirstChild("Zombies")
    local effects = workspace:FindFirstChild("HushWeaponVisuals")
    if character ~= rayLastCharacter or rigs ~= rayLastRigs or effects ~= rayLastEffects then
        table.clear(rayIgnore)
        if character then table.insert(rayIgnore, character) end
        if rigs then table.insert(rayIgnore, rigs) end
        if effects then table.insert(rayIgnore, effects) end
        aimRay.FilterDescendantsInstances = rayIgnore
        rayLastCharacter, rayLastRigs, rayLastEffects = character, rigs, effects
    end
    local ok, hit = pcall(workspace.Raycast, workspace, origin, delta, aimRay)
    return ok and hit == nil
end)

local function clearMeleeAim()
	if not wc.meleeAimSet then return end
	wc.meleeAimSet = false
	if wc.accuracy then return end
	local input = controller("Input")
	if input and type(input.setAimOverride) == "function" then
		pcall(input.setAimOverride, nil)
	end
end

local cachedZombies = LPH_JIT(function(origin, range)
    local cache = wc.zombieCache
    local now = os.clock()
    if cache and cache.data and now - cache.time <= 0.11 and cache.range >= range and (cache.origin - origin).Magnitude <= 3 then
        return cache.data
    end
    local zombies = controller("ZombieRender")
    if not zombies or type(zombies.targets) ~= "function" then return nil end
    local queryRange = if wc.accuracy then math.max(range, wc.targetRange) else range
    local ok, entries = pcall(zombies.targets, origin, queryRange)
    if not ok or type(entries) ~= "table" then return nil end
    wc.zombieCache = {data = entries, origin = origin, range = queryRange, time = now}
    return entries
end)

local function aliveZombieTarget(origin, range)
	local zombies = controller("ZombieRender")
	if not zombies or type(zombies.targets) ~= "function" then return nil end
	local ok, entries = pcall(zombies.targets, origin, range)
	if not ok or type(entries) ~= "table" then return nil end
	local best, bestDistance
	for _, entry in pairs(entries) do
		if zombieAlive(entry) and entry.visible ~= false and zombieVisibleFrom(origin, entry.position) then
			local distance = (entry.position - origin).Magnitude
			if distance > 0.5 and distance <= range and (not bestDistance or distance < bestDistance) then
				best = entry.position
				bestDistance = distance
			end
		end
	end
	return best
end

local zombieHead = LPH_JIT(function(entry)
	local position = entry.position
	if typeof(position) ~= "Vector3" then return nil end
	local cache = wc.zombieTypes
	if cache == nil then
		local rep = game:GetService("ReplicatedStorage")
		local hush = rep:FindFirstChild("Hush")
		local shared = hush and hush:FindFirstChild("Shared")
		local module = shared and shared:FindFirstChild("ZombieTypes")
		if module then
			local ok, result = pcall(require, module)
			if ok and type(result) == "table" then
				cache = result
				wc.zombieTypes = cache
			end
		end
	end
	local definition
	if type(cache) == "table" then
		if type(cache.byIndex) == "table" then
			definition = cache.byIndex[entry.typeId]
		end
		if not definition and type(cache.byId) == "table" then
			definition = cache.byId[entry.typeId]
		end
	end
	local height = if type(definition) == "table" then tonumber(definition.height) or 5.9 else 5.9
	local headY = if type(definition) == "table" then tonumber(definition.headY) or height * 0.9 else 5.35
	local offset = math.clamp(headY - height * 0.62, -0.5, 3)
	return position + Vector3.new(0, offset, 0)
end)

local shotDirection = LPH_JIT(function(origin, original, active)
    if typeof(origin) ~= "Vector3" then return nil end
    local entries = cachedZombies(origin, active.targetRange)
    if not entries then return nil end
    local choices = {}
    local maxSq = active.targetRange * active.targetRange
    for _, item in pairs(entries) do
        if zombieAlive(item) and item.visible ~= false then
            local delta = item.position - origin
            local dist = delta:Dot(delta)
            if dist > 1 and dist <= maxSq then
                table.insert(choices, {entry = item, distance = dist})
            end
        end
    end
    table.sort(choices, function(a, b) return a.distance < b.distance end)
    for index = 1, math.min(#choices, 10) do
        local head = zombieHead(choices[index].entry)
        local delta = head - origin
        if zombieVisibleFrom(origin, head) then
            return delta.Unit, head
        end
    end
    return nil
end)

hooks.resolveShot = shotDirection

local refreshShotTarget = LPH_JIT(function()
	wc.precomputed = nil
	wc.targetPosition = nil
	local input = controller("Input")
	if not wc.active or not wc.accuracy then
		if wc.aimSet and input and type(input.setAimOverride) == "function" then
			pcall(input.setAimOverride, nil)
		end
		wc.aimSet = false
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not input then
		if wc.aimSet and input and type(input.setAimOverride) == "function" then
			pcall(input.setAimOverride, nil)
		end
		wc.aimSet = false
		wc.lastAim = nil
		return
	end
	local equipped = character:GetAttribute("Weapon")
	if type(equipped) ~= "string" or equipped == "" or equipped == "fists" then
		if wc.aimSet and type(input.setAimOverride) == "function" then pcall(input.setAimOverride, nil) end
		wc.aimSet = false
		wc.lastAim = nil
		return
	end
	local origin = root.Position + Vector3.new(0, 1.2, 0)
	local direction, position = shotDirection(origin, nil, wc)
	wc.precomputed = direction
	wc.targetPosition = position
	if type(input.setAimOverride) == "function" then
		if position then
			if not wc.aimSet or not wc.lastAim or (wc.lastAim - position).Magnitude > 0.2 or os.clock() - (wc.lastAimAt or 0) > 0.3 then
				local success = pcall(input.setAimOverride, position)
				if success then
					wc.aimSet = true
					wc.lastAim = position
					wc.lastAimAt = os.clock()
				end
			end
		elseif wc.aimSet then
			pcall(input.setAimOverride, nil)
			wc.aimSet = false
			wc.lastAim = nil
		end
	end
end)

task.spawn(function()
	while wc.active and state.active do
		if wc.accuracy then
            pcall(refreshShotTarget)
            task.wait(0.11)
        else
            if wc.aimSet then pcall(refreshShotTarget) end
            task.wait(0.4)
        end
	end
end)


local weaponFx = Instance.new("Folder")
weaponFx.Name = "HushWeaponVisuals"
weaponFx.Parent = workspace
local function drawShotBeam(origin, target)
	if not wc.active or typeof(origin) ~= "Vector3" or typeof(target) ~= "Vector3" then return end
	local folder = Instance.new("Folder")
	folder.Parent = weaponFx
	local a = Instance.new("Part")
	a.Anchored = true
	a.CanCollide = false
	a.CanQuery = false
	a.CanTouch = false
	a.Transparency = 1
	a.Size = Vector3.new(0.1, 0.1, 0.1)
	a.Position = origin
	a.Parent = folder
	local b = a:Clone()
	b.Position = target
	b.Parent = folder
	local at0 = Instance.new("Attachment")
	at0.Parent = a
	local at1 = Instance.new("Attachment")
	at1.Parent = b
	local beam = Instance.new("Beam")
	beam.Attachment0 = at0
	beam.Attachment1 = at1
	beam.Width0 = 0.12
	beam.Width1 = 0.04
	beam.FaceCamera = true
	beam.Color = ColorSequence.new(Color3.fromRGB(100, 230, 255))
	beam.LightEmission = 1
	beam.Parent = folder
	game:GetService("Debris"):AddItem(folder, 0.3)
end

local function installNamecall()
	if hooks.namecallInstalled then return true end
	if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then return false end
	local wrapper = LPH_NO_VIRTUALIZE(function(self, ...)
		local active = hooks.current
		if not active or not active.active or (not active.accuracy and not active.autoMelee) then
			return hooks.namecallOriginal(self, ...)
		end
		if getnamecallmethod() == "FireServer" and typeof(self) == "Instance" and self.ClassName == "RemoteEvent" and (self.Name == "combat.fire" or self.Name == "combat.melee") then
			local args = table.pack(...)
			local payload = args[1]
			if type(payload) == "table" then
				if self.Name == "combat.fire" and active.accuracy then
					local modified = table.clone(payload)
					active.lastDirection = nil
					local direction = active.precomputed
					if typeof(direction) == "Vector3" then
						modified.d = direction
						if type(modified.ay) == "number" then
							modified.ay = math.atan2(-direction.X, -direction.Z)
						end
						active.lastDirection = direction
						active.lastShot = os.clock()
						args[1] = modified
						return hooks.namecallOriginal(self, table.unpack(args, 1, args.n))
					end
				elseif self.Name == "combat.melee" and active.autoMelee and active.meleeDirection and os.clock() <= active.meleeUntil then
					local modified = table.clone(payload)
					modified.d = active.meleeDirection
					active.meleeDirection = nil
					active.lastMeleeSent = os.clock()
					args[1] = modified
					return hooks.namecallOriginal(self, table.unpack(args, 1, args.n))
				end
			end
		end
		return hooks.namecallOriginal(self, ...)
	end)
	if type(newcclosure) == "function" then
		local ok, value = pcall(newcclosure, wrapper)
		if ok and type(value) == "function" then wrapper = value end
	end
	local ok, original = pcall(hookmetamethod, game, "__namecall", wrapper)
	if ok and type(original) == "function" then
		hooks.namecallOriginal = original
		hooks.namecallInstalled = true
	end
	return hooks.namecallInstalled
end

local function installSpreadHook()
	local library = weaponDefinitions()
	if not library then return false end
	if not hooks.shotInstalled and type(library.shotDir) == "function" then
		local original = library.shotDir
		local shotWrapper = LPH_JIT(function(direction, amount, seed)
			local active = hooks.current
			if active and active.active then
				if active.accuracy and active.lastDirection and os.clock() - active.lastShot < 0.3 then
					return active.lastDirection
				end
				if active.spread and typeof(direction) == "Vector3" and direction.Magnitude > 0.01 then
					return direction.Unit
				end
			end
			return hooks.shotOriginal(direction, amount, seed)
		end)
		if type(hookfunction) == "function" then
			local ok, previous = pcall(hookfunction, original, shotWrapper)
			if ok and type(previous) == "function" then
				hooks.shotOriginal = previous
				hooks.shotInstalled = true
			end
		end
		if not hooks.shotInstalled then
			hooks.shotOriginal = original
			library.shotDir = shotWrapper
			hooks.shotInstalled = true
		end
	end
	if not hooks.pelletsInstalled and type(library.pelletDirs) == "function" then
		local original = library.pelletDirs
		local pelletWrapper = LPH_JIT(function(direction, amount, count, seed)
			local active = hooks.current
			if active and active.active and active.spread and typeof(direction) == "Vector3" and direction.Magnitude > 0.01 then
				local rays = {}
				for i = 1, math.clamp(math.floor(tonumber(count) or 1), 1, 24) do
					rays[i] = direction.Unit
				end
				return rays
			end
			return hooks.pelletsOriginal(direction, amount, count, seed)
		end)
		if type(hookfunction) == "function" then
			local ok, previous = pcall(hookfunction, original, pelletWrapper)
			if ok and type(previous) == "function" then
				hooks.pelletsOriginal = previous
				hooks.pelletsInstalled = true
			end
		end
		if not hooks.pelletsInstalled then
			hooks.pelletsOriginal = original
			library.pelletDirs = pelletWrapper
			hooks.pelletsInstalled = true
		end
	end
	return hooks.shotInstalled
end

local function meleeCallbacks()
	if wc.cachedMeleeCallbacks and wc.cachedCharacter == player.Character then
		return wc.cachedMeleeCallbacks
	end
	if os.clock() < (wc.nextMeleeSearch or 0) then return nil end
	wc.nextMeleeSearch = os.clock() + 0.35
	local gun = controller("WeaponClient")
	if gun and type(gun.init) == "function" and type(debug) == "table" and type(debug.getupvalues) == "function" then
		local ok, values = pcall(debug.getupvalues, gun.init)
		if ok and type(values) == "table" then
			for name, value in pairs(values) do
				if name == "swing" and type(value) == "function" then
					wc.cachedMeleeCallbacks = {{b = value}}
					wc.cachedCharacter = player.Character
					return wc.cachedMeleeCallbacks
				end
			end
		end
	end
	local input = controller("Input")
	if not input or type(input.bind) ~= "function" or type(debug) ~= "table" then return nil end
	if type(debug.getupvalues) == "function" then
		local ok, values = pcall(debug.getupvalues, input.bind)
		if ok and type(values) == "table" then
			for _, value in pairs(values) do
				if type(value) == "table" and type(value.melee) == "table" then
					wc.cachedMeleeCallbacks = value.melee
					wc.cachedCharacter = player.Character
					return wc.cachedMeleeCallbacks
				end
			end
		end
	end
	if type(debug.getupvalue) == "function" then
		for index = 1, 12 do
			local ok, first, second = pcall(debug.getupvalue, input.bind, index)
			if ok then
				if type(first) == "table" and type(first.melee) == "table" then
					wc.cachedMeleeCallbacks = first.melee
					wc.cachedCharacter = player.Character
					return wc.cachedMeleeCallbacks
				end
				if type(second) == "table" and type(second.melee) == "table" then
					wc.cachedMeleeCallbacks = second.melee
					wc.cachedCharacter = player.Character
					return wc.cachedMeleeCallbacks
				end
			end
		end
	end
	return nil
end

local autoMeleeStep = LPH_JIT(function()
	if not wc.autoMelee or not beta.active or player:GetAttribute("Place") ~= "Raid" then
		clearMeleeAim()
		return
	end
	if os.clock() < wc.nextSwing then return end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or character:GetAttribute("Dead") == true or character:GetAttribute("Downed") == true then
		clearMeleeAim()
		return
	end
	local library = weaponDefinitions()
	if not library then
		clearMeleeAim()
		return
	end
	local weaponId = character:GetAttribute("Weapon")
	local stats = library.SHOVE
	if type(weaponId) == "string" and type(library.stats) == "function" then
		local ok, candidate = pcall(library.stats, weaponId, character:GetAttribute("WeaponMods"))
		if ok and type(candidate) == "table" and candidate.kind == "melee" then
			stats = candidate
		end
	end
	if type(stats) ~= "table" then return end
	local stamina = character.GetAttribute(character, "Stamina")
	if character.GetAttribute(character, "Exhausted") == true or (type(stamina) == "number" and stamina < (tonumber(stats.staminaCost) or 10) * 0.5) then
		clearMeleeAim()
		return
	end
	local range = tonumber(stats.meleeRange) or tonumber(stats.range) or 4.5
	local entries = cachedZombies(root.Position, range + 3)
	if not entries then
	    clearMeleeAim()
	    return
	end
	local bestDirection, bestDistance, bestPosition
	local rangeSq = (range + 1.4) * (range + 1.4)
	for _, entry in pairs(entries) do
	    if zombieAlive(entry) and entry.visible ~= false then
	        local relative = entry.position - root.Position
	        local planar = Vector3.new(relative.X, 0, relative.Z)
	        local distSq = planar:Dot(planar)
	        if distSq <= rangeSq and math.abs(relative.Y) <= 9 and (not bestDistance or distSq < bestDistance) then
	            local direction = if distSq > 0.003 then planar.Unit else root.CFrame.LookVector
	            local accepted, inRange = pcall(library.meleeInArc, stats, relative, direction, 1.2)
	            if accepted and inRange then
	                bestDistance = distSq
	                bestDirection = direction
	                bestPosition = entry.position
	            end
	        end
	    end
	end
	if bestDirection and not zombieVisibleFrom(root.Position + Vector3.new(0, 1.15, 0), bestPosition) then
	    bestDirection = nil
	end
	if not bestDirection then
		wc.meleeDirection = nil
		wc.meleeUntil = 0
		clearMeleeAim()
		return
	end
	local input = controller("Input")
	if input and type(input.setAimOverride) == "function" and not wc.accuracy then
		local ok = pcall(input.setAimOverride, root.Position + bestDirection * 8)
		if ok then wc.meleeAimSet = true end
	end
	local callbacks = meleeCallbacks()
	if not callbacks then return end
	for _, entry in ipairs(callbacks) do
		if type(entry) == "table" and type(entry.b) == "function" then
			wc.meleeDirection = bestDirection
			wc.meleeUntil = os.clock() + math.max(0.5, tonumber(stats.meleeTime) or 0.8)
			local previousSent = wc.lastMeleeSent
			local success = pcall(entry.b)
			local actuallyFired = not hooks.namecallInstalled or (wc.lastMeleeSent ~= nil and wc.lastMeleeSent ~= previousSent)
			if success and actuallyFired then
				local cycle = tonumber(stats.meleeTime) or 0.9
				if type(library.meleeCycle) == "function" then
					local valid, delayValue = pcall(library.meleeCycle, stats, stamina)
					if valid and type(delayValue) == "number" then cycle = delayValue end
				end
				wc.nextSwing = os.clock() + math.clamp(cycle * 0.92, 0.18, 2)
				return
			end
		end
	end
	wc.nextSwing = os.clock() + 0.16
end)

weaponTab:CreateSection({name = "Shooting"})
wc.accuracyControl = weaponTab:CreateToggle({
	name = "Shot Accuracy",
	value = false,
	forgetState = true,
	callback = function(value)
		wc.accuracy = value == true
		if value and not installNamecall() then
			wc.accuracy = false
			notify("Shot Accuracy requires hookmetamethod")
		end
		if value then installSpreadHook() end
	end
})
wc.spreadControl = weaponTab:CreateToggle({
	name = "Remove Spread (Client)",
	value = false,
	forgetState = true,
	callback = function(value)
		wc.spread = value == true
		if value then
			local netReady = installNamecall()
			local localReady = installSpreadHook()
			if not netReady or not localReady then
				wc.spread = false
				notify("Remove Spread unavailable in this runtime")
			end
		end
	end
})
task.spawn(function()
	local lastGun, lastAmmo
	while state.active and wc.active do
		if wc.accuracy and typeof(wc.targetPosition) == "Vector3" then
			local gun = controller("WeaponClient")
			if gun and type(gun.state) == "function" then
				local ok, result = pcall(gun.state)
				if ok and type(result) == "table" then
					local ammo = tonumber(result.ammo)
					local name = result.weapon
					if name == lastGun and ammo and lastAmmo and ammo < lastAmmo then
						local c = player.Character
						local root = c and c:FindFirstChild("HumanoidRootPart")
						if root then
							task.defer(drawShotBeam, root.Position + Vector3.new(0, 1.3, 0), wc.targetPosition)
						end
					end
					lastAmmo = ammo
					lastGun = name
				end
			end
		else
			lastGun = nil
			lastAmmo = nil
		end
		task.wait(wc.accuracy and 0.12 or 0.4)
	end
end)

local ring = {}
local ringAttachments = {}
local ringRoot
local ringRadius

local function hideMeleeRing()
    for _, beam in ipairs(ring) do
        if beam.Enabled then beam.Enabled = false end
    end
end

local function destroyMeleeRing()
    for _, beam in ipairs(ring) do beam:Destroy() end
    for _, attachment in ipairs(ringAttachments) do attachment:Destroy() end
    table.clear(ring)
    table.clear(ringAttachments)
    ringRoot = nil
    ringRadius = nil
end

local function showMeleeRing()
    if not wc.showMeleeRange then hideMeleeRing() return end
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then hideMeleeRing() return end
    local lib = weaponDefinitions()
    if not lib then hideMeleeRing() return end
    local id = character:GetAttribute("Weapon")
    local stats = lib.SHOVE
    if type(id) == "string" and id ~= "" and id ~= "fists" then
        local ok, value = pcall(lib.stats, id, character:GetAttribute("WeaponMods"))
        if not ok or type(value) ~= "table" or value.kind ~= "melee" then
            hideMeleeRing()
            return
        end
        stats = value
    end
    if not stats then hideMeleeRing() return end
    local radius = (tonumber(stats.meleeRange) or 4.5) + 1.1
    if ringRoot ~= root then
        destroyMeleeRing()
        ringRoot = root
        for index = 1, 36 do
            local attachment = Instance.new("Attachment")
            attachment.Name = "MoonMeleePoint"
            attachment.Parent = root
            ringAttachments[index] = attachment
        end
        for index = 1, 36 do
            local beam = Instance.new("Beam")
            beam.Name = "MoonMeleeRange"
            beam.Attachment0 = ringAttachments[index]
            beam.Attachment1 = ringAttachments[index % 36 + 1]
            beam.Width0 = 0.085
            beam.Width1 = 0.085
            beam.LightEmission = 0.7
            beam.FaceCamera = true
            beam.Color = ColorSequence.new(Color3.fromRGB(95, 220, 170))
            beam.Parent = root
            ring[index] = beam
        end
    end
    if ringRadius ~= radius then
        ringRadius = radius
        for index, attachment in ipairs(ringAttachments) do
            local angle = (index - 1) * (2 * math.pi / 36)
            attachment.Position = Vector3.new(math.cos(angle) * radius, -2.6, math.sin(angle) * radius)
        end
    end
    for _, beam in ipairs(ring) do
        if not beam.Enabled then beam.Enabled = true end
    end
end

task.spawn(function()
    while state.active and wc.active do
        if wc.showMeleeRange then
            pcall(showMeleeRing)
            task.wait(0.24)
        else
            task.wait(0.6)
        end
    end
end)

weaponTab:CreateSection({name = "Melee"})
wc.rangeControl = weaponTab:CreateToggle({
	name = "Show Melee Range",
	value = true,
	forgetState = true,
	callback = function(value)
		wc.showMeleeRange = value == true
		if not wc.showMeleeRange then hideMeleeRing() end
	end
})
wc.meleeControl = weaponTab:CreateToggle({
	name = "Melee Aura",
	value = false,
	forgetState = true,
	callback = function(value)
		wc.autoMelee = value == true
		wc.nextSwing = 0
		wc.meleeDirection = nil
		if not value then clearMeleeAim() end
		if not value and not wc.accuracy then
			local input = controller("Input")
			if input and type(input.setAimOverride) == "function" then
				pcall(input.setAimOverride, nil)
			end
		end
		if value then
			if not installNamecall() then
				notify("360 melee targeting requires hookmetamethod")
			end
			if not meleeCallbacks() then
				notify("Auto Melee requires initialized Input callbacks")
			end
		end
	end
})
task.spawn(function()
	while state.active and wc.active do
		if wc.autoMelee then
            pcall(autoMeleeStep)
            task.wait(0.08)
        else
            task.wait(0.4)
        end
	end
end)

local previousWeaponCleanup = state.addonCleanup
state.addonCleanup = function()
	wc.active = false
	wc.accuracy = false
	wc.spread = false
	wc.autoMelee = false
	wc.meleeDirection = nil
	clearMeleeAim()
	local input = controller("Input")
	if input and type(input.setAimOverride) == "function" then
		pcall(input.setAimOverride, nil)
	end
	destroyMeleeRing()
	weaponFx:Destroy()
	if hooks.current == wc then hooks.current = nil end
	if type(previousWeaponCleanup) == "function" then
		previousWeaponCleanup()
	end
end


state.resetAll = function()
	wc.accuracy = false
	wc.spread = false
	wc.autoMelee = false
	wc.showMeleeRange = false
	wc.targetPosition = nil
	wc.meleeDirection = nil
	wc.nextSwing = 0
	local input = controller("Input")
	if input and type(input.setAimOverride) == "function" then
		pcall(input.setAimOverride, nil)
	end
	hideMeleeRing()
	safelySet(wc.accuracyControl, false)
	safelySet(wc.spreadControl, false)
	safelySet(wc.meleeControl, false)
	safelySet(wc.rangeControl, false)

	for key, settings in pairs(ov.settings) do
		settings.enabled = false
		settings.range = if key == "containers" then 3500 else 5000
		settings.color = if key == "players" then Color3.fromRGB(70, 190, 255) elseif key == "enemies" then Color3.fromRGB(255, 85, 85) else Color3.fromRGB(255, 195, 75)
		settings.health = key ~= "containers"
		local controls = ov.controls[key]
		if controls then
			safelySet(controls.enabled, false)
			safelySet(controls.range, settings.range)
			safelySet(controls.color, settings.color)
			safelySet(controls.health, settings.health)
		end
	end
	pcall(scan)

	playerLab.holdStamina = false
	playerLab.staminaUntil = 0
	playerLab.stamina = 100
	playerLab.jump = false
	playerLab.infiniteJump = false
	for character, saved in pairs(playerLab.saved) do
		if character and character.Parent then
			pcall(function()
				character:SetAttribute("Stamina", saved.value)
				character:SetAttribute("Exhausted", saved.exhausted)
			end)
		end
		playerLab.saved[character] = nil
	end
	state.allowJump = false
	restoreJump()
	safelySet(playerLab.staminaControl, 100)
	safelySet(playerLab.lockControl, false)
	safelySet(playerLab.jumpControl, false)
	safelySet(playerLab.infiniteJumpControl, false)

	setAutoSprint(false)
	beta.settings.antiSlowdown = false
	setInstantProximity(false)
	setTimeOverride(false)
	setLowGraphics(false)
	beta.settings.autoSprint = false
	beta.settings.changeTime = false
	beta.settings.lowGraphics = false
	beta.settings.clockTime = 12
	safelySet(beta.controls.autoSprint, false)
	safelySet(beta.controls.antiSlowdown, false)
	safelySet(beta.controls.instantProximity, false)
	safelySet(beta.controls.changeTime, false)
	safelySet(beta.controls.lowGraphics, false)
	safelySet(beta.controls.clockTime, 12)

	setFirstPerson(false)
	state.extendedZoom = false
	state.maxDistance = 320
	state.fov = 75
	state.sensitivity = 0.23
	applyZoom()
	safelySet(state.firstPersonToggle, false)
	safelySet(state.zoomToggle, false)
	safelySet(state.zoomSlider, 320)
	safelySet(state.fovSlider, 75)
	safelySet(state.sensitivitySlider, 0.23)
	notify("All Moon settings reset")
end
