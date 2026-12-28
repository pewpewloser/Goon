-- The client never supplies a crossing, portal ID, character or destination.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local shared = ReplicatedStorage:WaitForChild("Shared")
local portal = shared:WaitForChild("ModuleScripts"):WaitForChild("Mechanics"):WaitForChild("ViewportPortal")
local Config = require(portal:WaitForChild("Config"))
local PortalRoutes = require(portal:WaitForChild("PortalRoutes"))

local PortalService = {}
local history = {}
local pairsByModel = {}
local heartbeat, leaving, crossed

local function stepPlayer(player, now)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or root.Anchored or not character:IsDescendantOf(workspace)
		or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart then
		history[player] = nil
		return
	end
	local point = root.Position
	local state = history[player]
	if not state or state.root ~= root then
		history[player] = { root = root, position = point, nextTravel = 0 }
		return
	end
	local last = state.position
	state.position = point
	if now < state.nextTravel then return end
	local hit = PortalRoutes.firstHit(pairsByModel, last, point)
	if not hit then return end

	local transform = hit.transform
	local velocity, spin = root.AssemblyLinearVelocity, root.AssemblyAngularVelocity
	character:PivotTo(transform * character:GetPivot())
	root.AssemblyLinearVelocity = transform:VectorToWorldSpace(velocity)
	root.AssemblyAngularVelocity = transform:VectorToWorldSpace(spin)
	state.position = root.Position
	state.nextTravel = now + Config.COOLDOWN
	-- Notification only. The character move itself replicates from the server.
	crossed:FireClient(player, root, transform.Rotation, state.position, point)
end

function PortalService.Start()
	if heartbeat or not Config.ENABLED then return end
	crossed = Instance.new("RemoteEvent")
	crossed.Name = "PortalCrossed"
	crossed.Parent = shared
	leaving = Players.PlayerRemoving:Connect(function(player)
		history[player] = nil
	end)
	heartbeat = RunService.PostSimulation:Connect(function()
		PortalRoutes.refresh(pairsByModel)
		if not next(pairsByModel) then
			table.clear(history)
			return
		end
		local now = os.clock()
		for _, player in Players:GetPlayers() do stepPlayer(player, now) end
	end)
end

function PortalService.Stop()
	if not heartbeat then return end
	heartbeat:Disconnect()
	leaving:Disconnect()
	crossed:Destroy()
	heartbeat, leaving, crossed = nil, nil, nil
	table.clear(history)
	table.clear(pairsByModel)
end

return PortalService
