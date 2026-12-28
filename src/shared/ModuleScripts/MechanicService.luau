local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local mechanics = script.Parent:WaitForChild("Mechanics")

-- Model mechanics use the same name as their folder in Workspace.MechanicParts.
-- Action-only modules have no constructor and are never started automatically.
local MechanicRegistry = table.freeze({
	SeamlessPortal = require(mechanics:WaitForChild("ViewportPortal")),
	Lights = require(mechanics:WaitForChild("LightMechanicService")),
})

local MechanicService = {}
local active = {}
local discovery

local function activate(name, player, model, ...)
	local entry = active[model]
	if entry then
		assert(entry.name == name, "Model already registered with a different mechanic")
		entry.controller:Start(...)
		return entry.controller
	end

	local controller = MechanicRegistry[name].new(player, model)
	controller:Start(...)
	active[model] = { name = name, controller = controller }
	return controller
end

local function remove(model)
	local entry = active[model]
	if not entry then return end
	active[model] = nil
	entry.controller:Destroy()
end

local function reconcile()
	local root = workspace:FindFirstChild("MechanicParts")
	for model, entry in active do
		local folder = root and root:FindFirstChild(entry.name)
		if not model:IsDescendantOf(workspace) or (entry.managed and model.Parent ~= folder) then
			remove(model)
		end
	end
	if not root then return end

	for name, module in MechanicRegistry do
		if not module.new then continue end
		local folder = root:FindFirstChild(name)
		if not folder then continue end
		for _, model in folder:GetChildren() do
			if not model:IsA("Model") then continue end
			if not active[model] then
				activate(name, Players.LocalPlayer, model)
			end
			active[model].managed = true
		end
	end
end

function MechanicService:SeamlessTeleportPlayer(
	player: Player,
	portal_instance: Model,
	portal_name: Part?,
	render_position_A: Part?,
	render_position_B: Part?,
	portal_exit_name: Part?
)
	assert(player == Players.LocalPlayer, "Portal rendering requires the local player")
	return activate("SeamlessPortal", player, portal_instance, portal_name,
		render_position_A, render_position_B, portal_exit_name)
end

function MechanicService:FlickerLights()
	MechanicRegistry.Lights.FlickerLights()
end

function MechanicService:OffLights()
	MechanicRegistry.Lights.OffLights()
end

function MechanicService.Start()
	if discovery then return end
	reconcile()
	local elapsed = 0
	discovery = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.5 then
			elapsed = 0
			reconcile()
		end
	end)
end

function MechanicService.Stop()
	if discovery then
		discovery:Disconnect()
		discovery = nil
	end
	for model in active do remove(model) end
end

return MechanicService
