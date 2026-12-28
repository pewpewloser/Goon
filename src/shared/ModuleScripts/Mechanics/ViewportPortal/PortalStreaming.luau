local Config = require(script.Parent.Config)
local PortalStreaming = {}

-- Keep the last known destinations so a streamed-out marker can be
-- requested again before all four parts are present. No render-step waits.
function PortalStreaming.new()
	return {
		entrance = { nextRequest = 0, revision = 0 },
		exit = { nextRequest = 0, revision = 0 },
	}
end

local function requestRoom(player, state, source, position)
	if not source or not state.target or state.pending then return end
	if (position - source.Position).Magnitude > Config.STREAM_DISTANCE then return end
	local now = os.clock()
	if now < state.nextRequest then return end
	state.pending = true
	state.nextRequest = now + Config.STREAM_COOLDOWN
	local target = state.target
	task.spawn(function()
		local ok, err = pcall(function()
			player:RequestStreamAroundAsync(target, 4)
		end)
		state.pending = false
		state.revision += 1
		if not ok and not state.warned then
			state.warned = true
			warn("Portal streaming request failed", err)
		end
	end)
end

function PortalStreaming.preload(stream, player, portal, exit)
	local entranceStream, exitStream = stream.entrance, stream.exit
	if not workspace.StreamingEnabled then return end
	local camera = workspace.CurrentCamera
	if not camera then return end
	-- Aim inside the room so the exit and the first stretch of floor load together.
	if portal and portal:IsA("BasePart") then
		entranceStream.target = portal.Position + portal.CFrame.LookVector * (portal.Size.Z / 2 + 24)
	else
		portal = nil
	end
	if exit and exit:IsA("BasePart") then
		exitStream.target = exit.Position + exit.CFrame.LookVector * 24
	else
		exit = nil
	end
	requestRoom(player, exitStream, portal, camera.CFrame.Position)
	requestRoom(player, entranceStream, exit, camera.CFrame.Position)
end

return PortalStreaming
