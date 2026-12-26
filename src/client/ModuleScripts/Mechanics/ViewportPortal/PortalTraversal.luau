-- All portals share a single camera handoff and a single movement history.
local RunService = game:GetService("RunService")
local PortalMath = require(script.Parent.PortalMath)
local PortalView = require(script.Parent.PortalView)
local Traversal = {}

local function firstCrossing(windows, from, to, requireHistory)
	local first, nearest = nil, math.huge
	for _, window in windows do
		if requireHistory and not window.tracked then continue end
		local source = window.source
		local start = source:PointToObjectSpace(from)
		if not requireHistory and start.Z >= -0.0001 then
			start = Vector3.new(start.X, start.Y, math.max(start.Z, 0.0001))
		end
		local fraction = PortalMath.crossing(start, source:PointToObjectSpace(to), window.aperture)
		if fraction and fraction < nearest then
			first, nearest = window, fraction
		end
	end
	return first
end

local function cross(window, character, root, real)
	local transform = window.target * window.source:Inverse()
	local velocity, spin = root.AssemblyLinearVelocity, root.AssemblyAngularVelocity
	local view, focus = real.CFrame, real.Focus
	character:PivotTo(transform * character:GetPivot())
	root.AssemblyLinearVelocity = transform:VectorToWorldSpace(velocity)
	root.AssemblyAngularVelocity = transform:VectorToWorldSpace(spin)
	real.CFrame, real.Focus = transform * view, transform * focus
end

function Traversal.bind(player, controllers)
	local previousRoot, previousPosition
	local windows = {}
	-- The camera controller and movement input operate in the body's room.
	-- Present the opposite view only for rendering, then undo it before input.
	local heldCamera, heldView, heldFocus
	local function restore()
		if heldCamera then
			if heldView then heldCamera.CFrame = heldView end
			heldCamera.Focus = heldFocus
			heldCamera, heldView, heldFocus = nil, nil, nil
		end
	end
	local function cameraWindow(root, real)
		local near = real.CFrame:PointToWorldSpace(Vector3.new(0, 0, real.NearPlaneZ))
		local window = firstCrossing(windows, root.Position, near, false)
		if window then
			local transform = window.target * window.source:Inverse()
			heldCamera, heldView, heldFocus = real, real.CFrame, real.Focus
			real.CFrame, real.Focus = transform * heldView, transform * heldFocus
		end
		local bestFocus, nearest = nil, math.huge
		for _, candidate in windows do
			local focus, distance = PortalMath.destinationFocus(candidate, real.CFrame, candidate.aperture)
			if focus and distance < nearest then
				bestFocus, nearest = focus, distance
			end
		end
		if bestFocus then
			if not heldCamera then heldCamera, heldFocus = real, real.Focus end
			real.Focus = bestFocus
		end
		return window and window.opposite
	end

	RunService:BindToRenderStep("SeamlessPortalRestore", Enum.RenderPriority.First.Value, restore)
	RunService:BindToRenderStep("SeamlessPortalView", Enum.RenderPriority.Camera.Value + 1, function()
		local real = workspace.CurrentCamera
		if not real then previousRoot = nil return end
		table.clear(windows)
		for _, controller in controllers do
			local active = controller.active
			if not active or not controller.model:IsDescendantOf(workspace)
				or not active.portal:IsDescendantOf(controller.model)
				or not active.exit:IsDescendantOf(controller.model) then continue end
			local moved = active.align()
			for _, window in active.windows do
				if moved then window.tracked = false end
				table.insert(windows, window)
			end
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local split
		if root and humanoid and humanoid.Health > 0 and not humanoid.SeatPart then
			if root == previousRoot then
				local hit = firstCrossing(windows, previousPosition, root.Position, true)
				if hit then cross(hit, character, root, real) end
			end
			previousRoot, previousPosition = root, root.Position
			if real.CameraType ~= Enum.CameraType.Scriptable and
				(real.CameraSubject == humanoid or real.CameraSubject == root) then
				split = cameraWindow(root, real)
			end
		else
			previousRoot = nil
		end
		for _, window in windows do
			window.tracked = true
			PortalView.draw(window, real, window.aperture, if split == window then character else nil)
		end
	end)

	return function()
		RunService:UnbindFromRenderStep("SeamlessPortalRestore")
		RunService:UnbindFromRenderStep("SeamlessPortalView")
		restore()
	end
end

return Traversal
