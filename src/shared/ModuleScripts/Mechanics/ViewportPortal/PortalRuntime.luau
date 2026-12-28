-- All active portals share one camera handoff, lamp index and update loop.
local RunService = game:GetService("RunService")
local PortalLighting = require(script.Parent.PortalLighting)
local Traversal = require(script.Parent.PortalTraversal)

local PortalRuntime = {}
local controllers = {}
local heartbeat, unbind, lamps, stopTracking

local function updateRenderer()
	for _, controller in controllers do
		if controller.active then
			if not unbind then
				lamps, stopTracking = PortalLighting.trackLamps()
				unbind = Traversal.bind(controllers)
			end
			return
		end
	end
	if unbind then
		unbind()
		stopTracking()
		unbind, stopTracking, lamps = nil, nil, nil
	end
end

function PortalRuntime.add(controller)
	controllers[controller] = controller
	updateRenderer()
	if heartbeat then return end

	local elapsed = 0
	heartbeat = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= 0.5 then
			elapsed = 0
			for _, portal in controllers do portal:Sync() end
			updateRenderer()
		end
		if not unbind then return end
		for _, portal in controllers do
			if portal.active then portal.active.pollScenes(lamps) end
		end
	end)
end

function PortalRuntime.remove(controller)
	controllers[controller] = nil
	updateRenderer()
	if next(controllers) or not heartbeat then return end
	heartbeat:Disconnect()
	heartbeat = nil
end

return PortalRuntime
