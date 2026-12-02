local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local env = getgenv and getgenv() or _G

-- ==========================================
-- НАСТРОЙКИ
-- ==========================================
local LINE_TRANSPARENCY = 0.7 -- Прозрачность линии: 0 = полностью видна, 0.5 = полупрозрачная, 1 = полностью невидима
local LINE_LENGTH = 2000     -- Длина видимой линии в стадах (не влияет на проверку попадания)
local RAY_DISTANCE = 100000  -- Дальность самой проверки взгляда (сквозь стены)
local COOLDOWN_TIME = 12.5   -- Перезарядка уведомлений от одного игрока (в секундах)
local MARKER_LINGER = 4      -- Сколько секунд знак "⁉️" висит после того, как игрок отвёл взгляд
-- ==========================================

-- Переключатель: если скрипт уже работает — выключаем и всё чистим
if env.KurkaLookDetector and env.KurkaLookDetector.Active then
	env.KurkaLookDetector.Active = false

	for _, conn in ipairs(env.KurkaLookDetector.Connections) do
		if conn.Connected then
			conn:Disconnect()
		end
	end

	for _, marker in pairs(env.KurkaLookDetector.Markers) do
		if marker and marker.Parent then
			marker:Destroy()
		end
	end

	for _, line in pairs(env.KurkaLookDetector.SightLines) do
		if line and line.Parent then
			line:Destroy()
		end
	end

	env.KurkaLookDetector = nil
	print("Look Detector: 🔴 Disabled")
	return
end

-- Инициализация состояния при включении
local state = {
	Active = true,
	Connections = {},
	Cooldowns = {},        -- [Player] = время последнего уведомления (os.clock)
	IsLooking = {},        -- [Player] = true/false (смотрит ли сейчас)
	Markers = {},          -- [Player] = BillboardGui с "⁉️"
	RemoveTimers = {},     -- [Player] = токен отмены таймера на 4 секунды
	SightLines = {},       -- [Player] = видимая Part-линия взгляда
}
env.KurkaLookDetector = state

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = true

local function sendAlert(targetPlayer)
	pcall(function()
		StarterGui:SetCore("SendNotification", {
			Title = "Sight Alert",
			Text = "Attention: Someone has set their sights on you (User: @" .. targetPlayer.Name .. ")",
			Duration = 4,
		})
	end)
end

local function updateSightLine(targetPlayer, origin, directionUnit)
	if LINE_TRANSPARENCY >= 0 then
		local existing = state.SightLines[targetPlayer]
		if existing then
			existing:Destroy()
			state.SightLines[targetPlayer] = nil
		end
		return
	end

	local line = state.SightLines[targetPlayer]
	if not line or not line.Parent then
		line = Instance.new("Part")
		line.Name = "KurkaSightLine"
		line.Anchored = true
		line.CanCollide = false
		line.CanQuery = false
		line.CanTouch = false
		line.Material = Enum.Material.Neon
		line.Color = Color3.fromRGB(255, 60, 60)
		line.Size = Vector3.new(0.08, 0.08, LINE_LENGTH)
		line.Parent = Workspace
		state.SightLines[targetPlayer] = line
	end

	line.Transparency = LINE_TRANSPARENCY
	local midPoint = origin + directionUnit * (LINE_LENGTH * 0.5)
	line.CFrame = CFrame.lookAt(midPoint, midPoint + directionUnit)
end

local function removeSightLine(targetPlayer)
	local line = state.SightLines[targetPlayer]
	if line and line.Parent then
		line:Destroy()
	end
	state.SightLines[targetPlayer] = nil
end

local function showHeadMarker(targetPlayer)
	-- Отменяем таймер удаления, если игрок снова посмотрел до истечения 4 секунд
	state.RemoveTimers[targetPlayer] = nil

	local char = targetPlayer.Character
	local head = char and char:FindFirstChild("Head")
	if not head then
		return
	end

	local existing = state.Markers[targetPlayer]
	if existing and existing.Parent == head then
		return
	end

	if existing then
		existing:Destroy()
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "KurkaSightMarker"
	billboard.Adornee = head
	billboard.Size = UDim2.new(0, 80, 0, 50)
	billboard.StudsOffset = Vector3.new(0, 2.8, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = head

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = "⁉️"
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.Parent = billboard

	state.Markers[targetPlayer] = billboard
end

local function scheduleRemoveHeadMarker(targetPlayer)
	if not state.Markers[targetPlayer] then
		return
	end

	local token = {}
	state.RemoveTimers[targetPlayer] = token

	task.delay(MARKER_LINGER, function()
		if not state.Active then
			return
		end
		-- Удаляем только если за эти 4 секунды игрок снова не посмотрел
		if state.RemoveTimers[targetPlayer] == token and not state.IsLooking[targetPlayer] then
			local marker = state.Markers[targetPlayer]
			if marker and marker.Parent then
				marker:Destroy()
			end
			state.Markers[targetPlayer] = nil
			state.RemoveTimers[targetPlayer] = nil
		end
	end)
end

local function cleanupPlayer(player)
	state.Cooldowns[player] = nil
	state.IsLooking[player] = nil
	state.RemoveTimers[player] = nil

	local marker = state.Markers[player]
	if marker and marker.Parent then
		marker:Destroy()
	end
	state.Markers[player] = nil

	removeSightLine(player)
end

local playerRemovingConn = Players.PlayerRemoving:Connect(cleanupPlayer)
table.insert(state.Connections, playerRemovingConn)

-- Основной цикл проверки взгляда всех игроков
local heartbeatConn = RunService.Heartbeat:Connect(function()
	if not state.Active then
		return
	end

	local myChar = LocalPlayer.Character
	if not myChar then
		return
	end

	-- Луч проверяет пересечение ТОЛЬКО с частями твоего персонажа (сквозь стены и карту)
	rayParams.FilterDescendantsInstances = { myChar }
	local now = os.clock()

	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			local char = player.Character
			local head = char and char:FindFirstChild("Head")

			if head and head:IsA("BasePart") then
				local origin = head.Position
				local lookDir = head.CFrame.LookVector

				-- Обновляем видимую линию (если LINE_TRANSPARENCY < 1)
				updateSightLine(player, origin, lookDir)

				local result = Workspace:Raycast(origin, lookDir * RAY_DISTANCE, rayParams)
				local currentlyLooking = (result ~= nil)

				if currentlyLooking then
					if not state.IsLooking[player] then
						state.IsLooking[player] = true
						showHeadMarker(player)

						-- Проверка перезарядки 12.5 секунд для конкретного игрока
						local lastAlert = state.Cooldowns[player] or 0
						if (now - lastAlert) >= COOLDOWN_TIME then
							state.Cooldowns[player] = now
							sendAlert(player)
						end
					end
				else
					if state.IsLooking[player] then
						state.IsLooking[player] = false
						scheduleRemoveHeadMarker(player)
					end
				end
			else
				removeSightLine(player)
				if state.IsLooking[player] then
					state.IsLooking[player] = false
					scheduleRemoveHeadMarker(player)
				end
			end
		end
	end
end)
table.insert(state.Connections, heartbeatConn)

print("Look Detector: 🟢 Enabled")
