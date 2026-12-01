local ReplicatedStorage = game:GetService("ReplicatedStorage")
local env = getgenv and getgenv() or _G

local weaponsFolder = ReplicatedStorage:FindFirstChild("RangedWeapons")
if not weaponsFolder then
	return
end

local weaponNames = {
	"ADAR15",
	"AKM",
	"AKMN",
	"AsVal",
	"FAL",
	"GoldenMakarov",
	"Groza",
	"IZh12",
	"IZh81",
	"M4",
	"MK23",
	"MP443",
	"MP5SD",
	"Makarov",
	"Mosin",
	"NagantRevolver",
	"PKM",
	"PPSH41",
	"R700",
	"SKS",
	"SVD",
	"Saiga12",
	"TFZ0",
	"TFZ98S",
	"TOZ106",
	"TOZ87",
	"TT33",
	"VZ61",
}

-- Если MuzzleEffect сейчас выключен — включаем обратно (true), иначе выключаем (false)
local isDisabled = env.KurkaMuzzleDisabled or false
local nextEnabledState = isDisabled -- true при повторном запуске, false при первом

for _, weaponName in ipairs(weaponNames) do
	local weaponFolder = weaponsFolder:FindFirstChild(weaponName)
	if weaponFolder then
		weaponFolder:SetAttribute("MuzzleEffect", nextEnabledState)
	end
end

env.KurkaMuzzleDisabled = not isDisabled

if nextEnabledState then
	print("MuzzleEffect: 🟢 Enabled")
else
	print("MuzzleEffect: 🔴 Disabled")
end
