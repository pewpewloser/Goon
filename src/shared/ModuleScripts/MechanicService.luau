local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local portalModule = script.Parent:WaitForChild("Mechanics"):WaitForChild("ViewportPortal")
local Portal = require(portalModule)
local PortalLighting = require(portalModule.PortalLighting)
local Traversal = require(portalModule.PortalTraversal)

local MechanicService = {}
local controllers = {}
local heartbeat, unbind, lamps, stopTracking
local discover = false

local function getFolder()
	local mechanics = workspace:FindFirstChild("MechanicParts")
	local folder = mechanics and mechanics:FindFirstChild("SeamlessPortal")
	if folder then return folder end
	-- local legacy = workspace:FindFirstChild("MechanicParts")
	return mechanics and folder
end

local function remove(model)
	local controller = controllers[model]
	if not controller then return end
	controllers[model] = nil
	controller:Disconnect()
	if not next(controllers) then
		unbind()
		stopTracking()
		unbind, stopTracking, lamps = nil, nil, nil
	end
end

-- Reconcile once per half-second so late folders, replacement parts, streamed
-- models and PlayerGui resets all use the same setup and teardown path.
local function reconcile()
	local folder = if discover then getFolder() else nil
	for model, controller in controllers do
		if not model:IsDescendantOf(workspace) or (controller.managed and model.Parent ~= folder) then
			remove(model)
		else
			controller:Sync()
		end
	end
	if not folder then return end
	for _, model in folder:GetChildren() do
		if not model:IsA("Model") then continue end
		if not controllers[model] then
			MechanicService:RegisterPortal(Players.LocalPlayer, model)
		end
		controllers[model].managed = true
	end
end

local function ensureHeartbeat()
	if heartbeat then return end
	local elapsed = 0
	heartbeat = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.5 then
			elapsed = 0
			reconcile()
		end
		for _, controller in controllers do
			if controller.active then controller.active.pollScenes(lamps) end
		end
	end)
end

-- Mechanic Registry

-- Pass actual parts for custom layouts. Omitted arguments resolve inside
-- the model as Portal, RenderPositionA, RenderPositionB and PortalExit.

type Portal = Model & {
	Portal : Part,
	RenderPositionA : Part,
	RenderPositionB : Part,
	PortalExit: Part
}

local function getPortal(model: Model): Portal?
    for _, name in {
        "Portal",
        "RenderPositionA",
        "RenderPositionB",
        "PortalExit"
    } do
        local part = model:FindFirstChild(name)

        if not part or not part:IsA("BasePart") then
            return nil
        end
    end

    return model :: Portal
end

function MechanicService:RegisterPortal(
	player,
	portal_instance: Portal,
	portal_name: Part?,
	render_position_A: Part?,
	render_position_B: Part?,
	portal_exit_name: Part?
)
	assert(player == Players.LocalPlayer, "Portal rendering requires the local player")
	assert(typeof(portal_instance) == "Instance" and portal_instance:IsA("Model"), "Expected a portal Model")
	assert(getPortal(portal_instance), "Expected valid Portal Structure")
	for _, part in {portal_name, render_position_A, render_position_B, portal_exit_name} do
		assert(typeof(part) == "Instance" and part:IsA("BasePart") and part:IsDescendantOf(portal_instance),
			"Portal overrides must be parts inside the supplied model")
	end

	local controller = controllers[portal_instance]
	if not controller then
		controller = Portal.new(player, portal_instance)
		controllers[portal_instance] = controller
	end
	controller.entrance, controller.exit = portal_name or portal_instance.Portal, portal_exit_name or portal_instance.PortalExit
	controller.markerA, controller.markerB = render_position_A or portal_instance.RenderPositionA, render_position_B or portal_instance.RenderPositionB
	controller:Sync()
	if not unbind then
		lamps, stopTracking = PortalLighting.trackLamps()
		unbind = Traversal.bind(controllers)
	end
	ensureHeartbeat()
	return controller
end

function MechanicService.Start()
	if discover then return end
	discover = true
	reconcile()
	ensureHeartbeat()
end

function MechanicService.Stop()
	discover = false
	if heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
	for model in controllers do remove(model) end
end

return MechanicService
