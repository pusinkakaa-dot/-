local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then return end

local TARGET_RECOIL = -1000
local CHECK_INTERVAL = 5

local TARGET_FOLDERS = {
	"12gaAP",
	"12gaBuckshot",
	"12gaFlechette",
	"12gaSlug",
	"338AP",
	"338T",
	"45AP",
	"45Tracer",
	"556x45AP",
	"556x45Tracer",
	"762x25AP",
	"762x25Tracer",
	"762x39AP",
	"762x39Tracer",
	"762x51AP",
	"762x51Tracer",
	"762x54AP",
	"762x54Tracer",
	"9x18AP",
	"9x18Tracer",
	"9x18Z",
	"9x19AP",
	"9x19Tracer",
	"9x39AP",
	"9x39Z",
}

local targetSet: { [string]: boolean } = {}
for _, name in ipairs(TARGET_FOLDERS) do
	targetSet[name] = true
end

local ammoTypesFolder = ReplicatedStorage:WaitForChild("AmmoTypes")

-- Храним исходные значения RecoilStrength и активное состояние модуля между перезапусками
_G.AmmoRecoilModState = _G.AmmoRecoilModState or {
	enabled = false,
	originals = {} :: { [string]: any },
	hasOriginal = {} :: { [string]: boolean },
	loopRunning = false,
	stopFlag = false,
}

local state = _G.AmmoRecoilModState

local function captureOriginalIfNeeded(folder: Folder, currentVal: any)
	if currentVal ~= nil and currentVal ~= TARGET_RECOIL and not state.hasOriginal[folder.Name] then
		state.originals[folder.Name] = currentVal
		state.hasOriginal[folder.Name] = true
	end
end

local function applyTargetRecoil(folder: Folder)
	local currentVal = folder:GetAttribute("RecoilStrength")
	captureOriginalIfNeeded(folder, currentVal)
	if currentVal ~= TARGET_RECOIL then
		folder:SetAttribute("RecoilStrength", TARGET_RECOIL)
	end
end

local function restoreOriginalRecoil(folder: Folder)
	if state.hasOriginal[folder.Name] then
		local orig = state.originals[folder.Name]
		if folder:GetAttribute("RecoilStrength") ~= orig then
			folder:SetAttribute("RecoilStrength", orig)
		end
	end
end

local function syncAllTargetFolders()
	for _, child in ipairs(ammoTypesFolder:GetChildren()) do
		if child:IsA("Folder") and targetSet[child.Name] then
			if state.enabled then
				applyTargetRecoil(child)
			else
				captureOriginalIfNeeded(child, child:GetAttribute("RecoilStrength"))
			end
		end
	end
end

local function startMonitorLoop()
	if state.loopRunning then
		state.stopFlag = false
		return
	end

	state.loopRunning = true
	state.stopFlag = false

	task.spawn(function()
		while not state.stopFlag do
			syncAllTargetFolders()
			task.wait(CHECK_INTERVAL)
		end
		state.loopRunning = false
	end)
end

-- Фиксируем исходные значения до первого переключения
for _, child in ipairs(ammoTypesFolder:GetChildren()) do
	if child:IsA("Folder") and targetSet[child.Name] then
		captureOriginalIfNeeded(child, child:GetAttribute("RecoilStrength"))
	end
end

if not state.enabled then
	state.enabled = true
	syncAllTargetFolders()
	startMonitorLoop()
	print("RestrictionMovementWeapons: 🟢 Enabled")
else
	state.enabled = false
	for _, child in ipairs(ammoTypesFolder:GetChildren()) do
		if child:IsA("Folder") and targetSet[child.Name] then
			restoreOriginalRecoil(child)
		end
	end
	state.stopFlag = true
	print("RestrictionMovementWeapons: 🔴 Disabled")
end
