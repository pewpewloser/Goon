local Players = game:GetService("Players")
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local modules = shared:WaitForChild("ModuleScripts")
local portal = modules:WaitForChild("Mechanics"):WaitForChild("ViewportPortal")
local MechanicService = require(modules:WaitForChild("MechanicService"))
local Config = require(portal:WaitForChild("Config"))

local stopCamera
script.Destroying:Connect(function()
	if stopCamera then stopCamera() end
	MechanicService.Stop()
end)

MechanicService.Start()
if Config.ENABLED then
	local traversal = require(portal:WaitForChild("PortalTraversal"))
	stopCamera = traversal.listen(Players.LocalPlayer, shared:WaitForChild("PortalCrossed"))
end
