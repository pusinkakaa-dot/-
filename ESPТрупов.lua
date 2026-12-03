local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

-- ==========================================
-- НАСТРОЙКИ
-- ==========================================
local CHECK_INTERVAL = 3 -- Интервал повторной проверки в секундах
-- ==========================================

local TOGGLE_KEY = "_G_CorpseESP_Toggle"
local DATA_KEY = "_G_CorpseESP_Data"

local function cleanup()
	local data = _G[DATA_KEY]
	if data then
		if data.connections then
			for _, conn in ipairs(data.connections) do
				if typeof(conn) == "RBXScriptConnection" and conn.Connected then
					conn:Disconnect()
				end
			end
		end
		if data.visuals then
			for _, obj in ipairs(data.visuals) do
				if obj and obj.Parent then
					obj:Destroy()
				end
			end
		end
	end
	_G[DATA_KEY] = nil
end

if _G[TOGGLE_KEY] then
	_G[TOGGLE_KEY] = false
	cleanup()
	print("Corpse ESP: 🔴 Disabled")
	return
end

_G[TOGGLE_KEY] = true
cleanup()

local state = {
	connections = {},
	visuals = {},
	tracked = {}, -- [Instance] = BillboardGui
	allowedNames = {} -- [string] = true для ников из ReplicatedStorage.Players
}
_G[DATA_KEY] = state

-- Ищем туловище внутри трупа; если это BasePart или туловище не найдено — берём сам объект
local function getTorsoOrTarget(target)
	if target:IsA("BasePart") then
		return target
	end

	local torso = target:FindFirstChild("HumanoidRootPart")
		or target:FindFirstChild("UpperTorso")
		or target:FindFirstChild("Torso")

	return torso or target
end

local function removeVisualsFor(target)
	local billboard = state.tracked[target]
	if not billboard then
		return
	end
	state.tracked[target] = nil

	if billboard and billboard.Parent then
		billboard:Destroy()
	end
end

local function isTargetCorpse(obj)
	if not obj or not obj.Parent then
		return false
	end
	if not (obj:IsA("Model") or obj:IsA("BasePart")) then
		return false
	end

	local name = obj.Name
	if name == "Character" then
		return true
	end

	return state.allowedNames[name] == true
end

local function addVisuals(target)
	if not _G[TOGGLE_KEY] or state.tracked[target] then
		return
	end
	if not isTargetCorpse(target) then
		return
	end

	local adornee = getTorsoOrTarget(target)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "CorpseTag"
	billboard.Adornee = adornee
	billboard.Size = UDim2.new(0, 200, 0, 50)
	billboard.StudsOffset = Vector3.new(0, 0, 0) -- Прямо в центре туловища
	billboard.AlwaysOnTop = true
	billboard.Parent = adornee
	table.insert(state.visuals, billboard)

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = "Corpse: @" .. target.Name
	label.TextColor3 = Color3.fromRGB(0, 255, 0) -- Зеленый текст
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	label.Font = Enum.Font.FredokaOne
	label.TextSize = 15
	label.Parent = billboard

	state.tracked[target] = billboard
end

local function syncAllowedNames(playersFolder)
	table.clear(state.allowedNames)
	if not playersFolder then
		return
	end

	for _, child in ipairs(playersFolder:GetChildren()) do
		if child.Name ~= "" then
			state.allowedNames[child.Name] = true
		end
	end
end

local function refreshDroppedItems()
	if not _G[TOGGLE_KEY] then
		return
	end

	local droppedItems = Workspace:FindFirstChild("DroppedItems")
	if not droppedItems then
		return
	end

	for _, child in ipairs(droppedItems:GetChildren()) do
		if isTargetCorpse(child) then
			addVisuals(child)
		elseif state.tracked[child] then
			removeVisualsFor(child)
		end
	end

	for target in pairs(state.tracked) do
		if not target or not target.Parent or not isTargetCorpse(target) then
			removeVisualsFor(target)
		end
	end
end

local function setupPlayersFolder(playersFolder)
	syncAllowedNames(playersFolder)
	refreshDroppedItems()

	local addedConn = playersFolder.ChildAdded:Connect(function(child)
		if not _G[TOGGLE_KEY] then
			return
		end
		if child.Name ~= "" then
			state.allowedNames[child.Name] = true
			refreshDroppedItems()
		end
	end)
	table.insert(state.connections, addedConn)

	local removedConn = playersFolder.ChildRemoved:Connect(function(child)
		if not _G[TOGGLE_KEY] then
			return
		end
		state.allowedNames[child.Name] = nil
		refreshDroppedItems()
	end)
	table.insert(state.connections, removedConn)
end

local function setupDroppedItemsFolder(droppedFolder)
	refreshDroppedItems()

	local addedConn = droppedFolder.ChildAdded:Connect(function(child)
		if not _G[TOGGLE_KEY] then
			return
		end
		if isTargetCorpse(child) then
			addVisuals(child)
		end
	end)
	table.insert(state.connections, addedConn)

	local removedConn = droppedFolder.ChildRemoved:Connect(function(child)
		if state.tracked[child] then
			removeVisualsFor(child)
		end
	end)
	table.insert(state.connections, removedConn)
end

local rsPlayers = ReplicatedStorage:FindFirstChild("Players")
if rsPlayers then
	setupPlayersFolder(rsPlayers)
else
	local rsWaitConn
	rsWaitConn = ReplicatedStorage.ChildAdded:Connect(function(child)
		if _G[TOGGLE_KEY] and child.Name == "Players" then
			setupPlayersFolder(child)
			if rsWaitConn.Connected then
				rsWaitConn:Disconnect()
			end
		end
	end)
	table.insert(state.connections, rsWaitConn)
end

local droppedItems = Workspace:FindFirstChild("DroppedItems")
if droppedItems then
	setupDroppedItemsFolder(droppedItems)
else
	local wsWaitConn
	wsWaitConn = Workspace.ChildAdded:Connect(function(child)
		if _G[TOGGLE_KEY] and child.Name == "DroppedItems" then
			setupDroppedItemsFolder(child)
			if wsWaitConn.Connected then
				wsWaitConn:Disconnect()
			end
		end
	end)
	table.insert(state.connections, wsWaitConn)
end

local livePlayerAdded = Players.PlayerAdded:Connect(function()
	if not _G[TOGGLE_KEY] then
		return
	end
	refreshDroppedItems()
end)
table.insert(state.connections, livePlayerAdded)

-- Фоновая проверка каждые 3 секунды на случай пропуска событий или пересоздания папок
task.spawn(function()
	while _G[TOGGLE_KEY] do
		task.wait(CHECK_INTERVAL)
		if not _G[TOGGLE_KEY] then
			break
		end

		local currentRsPlayers = ReplicatedStorage:FindFirstChild("Players")
		if currentRsPlayers then
			syncAllowedNames(currentRsPlayers)
		end

		refreshDroppedItems()
	end
end)

print("Corpse ESP: 🟢 Enabled")
