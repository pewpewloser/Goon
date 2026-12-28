-- Client presentation only. PortalService owns all character movement.
local RunService = game:GetService("RunService")
local PortalMath = require(script.Parent.PortalMath)
local PortalView = require(script.Parent.PortalView)
local Prediction = require(script.Parent.PortalPrediction)
local Traversal = {}
local viewControllers = {}

-- The camera can still predict travel when portal previews are disabled.
function Traversal.bind(controllers)
	viewControllers = controllers
	return function() viewControllers = {} end
end

local function firstCrossing(windows, from, to)
	local first, nearest = nil, math.huge
	for _, window in windows do
		local source = window.source
		local start = source:PointToObjectSpace(from)
		if start.Z >= -0.0001 then
			start = Vector3.new(start.X, start.Y, math.max(start.Z, 0.0001))
		end
		local fraction = PortalMath.crossing(start, source:PointToObjectSpace(to), window.aperture)
		if fraction and fraction < nearest then
			first, nearest = window, fraction
		end
	end
	return first
end

local function controlledRoot(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and not root.Anchored and humanoid and humanoid.Health > 0 and not humanoid.SeatPart then
		return root, humanoid
	end
end

local function cameraWindow(windows, position, camera)
	local near = camera.CFrame:PointToWorldSpace(Vector3.new(0, 0, camera.NearPlaneZ))
	local window = firstCrossing(windows, position, near)
	if window then
		local transform = window.target * window.source:Inverse()
		camera.CFrame, camera.Focus = transform * camera.CFrame, transform * camera.Focus
	end
	local bestFocus, nearest = nil, math.huge
	for _, candidate in windows do
		local focus, distance = PortalMath.destinationFocus(candidate, camera.CFrame, candidate.aperture)
		if focus and distance < nearest then
			bestFocus, nearest = focus, distance
		end
	end
	if bestFocus then camera.Focus = bestFocus end
	return window and window.opposite
end

function Traversal.listen(player, crossed)
	local prediction = Prediction.new()
	local windows = {}
	local bodyTransform, rotationOnly
	local heldCamera, heldView, heldFocus
	local proxy
	local function clearProxy()
		if proxy then
			proxy.content:Destroy()
			proxy = nil
		end
	end

	local connection = crossed.OnClientEvent:Connect(function(root, rotation, landing, origin)
		if root and root.Parent == player.Character then
			prediction:confirm(root, rotation, landing, origin)
		end
	end)

	-- Restore the camera before movement input runs. This keeps controls in
	-- the actual room's coordinates until the server move replicates.
	local function restore()
		if heldCamera then
			heldCamera.CFrame, heldCamera.Focus = heldView, heldFocus
			heldCamera = nil
		end
	end
	RunService:BindToRenderStep("SeamlessPortalRestore", Enum.RenderPriority.First.Value, restore)
	RunService:BindToRenderStep("SeamlessPortalTurn", Enum.RenderPriority.First.Value + 1, function()
		local camera = workspace.CurrentCamera
		local root, humanoid = controlledRoot(player)
		if camera and (camera.CameraType == Enum.CameraType.Scriptable
			or (camera.CameraSubject ~= root and camera.CameraSubject ~= humanoid)) then
			camera = nil
		end
		bodyTransform, rotationOnly = prediction:step(root, camera)
	end)

	RunService:BindToRenderStep("SeamlessPortalView", Enum.RenderPriority.Camera.Value + 1, function()
		local real = workspace.CurrentCamera
		if not real then clearProxy() return end
		table.clear(windows)
		for _, controller in viewControllers do
			local active = controller.active
			if not active or not controller.model:IsDescendantOf(workspace)
				or not active.portal:IsDescendantOf(controller.model)
				or not active.exit:IsDescendantOf(controller.model) then continue end
			active.align()
			for _, window in active.windows do table.insert(windows, window) end
		end
		local root, humanoid = controlledRoot(player)
		local split, showProxy
		if root and real.CameraType ~= Enum.CameraType.Scriptable
			and (real.CameraSubject == humanoid or real.CameraSubject == root) then
			local position = root.Position
			local view, focus = real.CFrame, real.Focus
			if bodyTransform then
				real.CFrame, real.Focus = bodyTransform * view, bodyTransform * focus
				position = bodyTransform * position
			elseif rotationOnly then
				real.CFrame = Prediction.rotationAt(real, rotationOnly) * view
			end
			split = cameraWindow(windows, position, real)
			if view ~= real.CFrame or focus ~= real.Focus then
				heldCamera, heldView, heldFocus = real, view, focus
			end
			showProxy = bodyTransform and not split and (view.Position - focus.Position).Magnitude > 1
		end
		if proxy and (not showProxy or proxy.content.Parent ~= real) then clearProxy() end
		if showProxy then
			if not proxy then
				proxy = {avatar = {}, content = Instance.new("Folder")}
				proxy.content.Name = "PortalPredictedAvatar"
				proxy.content.Parent = real
			end
			PortalView.showAvatar(proxy, player.Character, bodyTransform)
		end
		for _, window in windows do
			PortalView.draw(window, real, window.aperture,
				if split == window then player.Character else nil, bodyTransform)
		end
	end)

	return function()
		connection:Disconnect()
		RunService:UnbindFromRenderStep("SeamlessPortalRestore")
		RunService:UnbindFromRenderStep("SeamlessPortalTurn")
		RunService:UnbindFromRenderStep("SeamlessPortalView")
		restore()
		clearProxy()
	end
end

return Traversal
