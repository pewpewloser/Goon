-- One controller per portal model. PortalRuntime shares the camera and lamps.
local Lighting = game:GetService("Lighting")
local Config = require(script.Config)
local PortalEffects = require(script.PortalEffects)
local PortalLighting = require(script.PortalLighting)
local PortalRuntime = require(script.PortalRuntime)
local PortalStreaming = require(script.PortalStreaming)
local PortalView = require(script.PortalView)
local PortalMath = require(script.PortalMath)

local Portal = {}
Portal.__index = Portal

local function hideMarker(part)
	part.LocalTransparencyModifier = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
end

local function connectPortal(playerGui, portal, exit, a, b, template, stream, label, effects)
	local wasEnabled = template and template.Enabled
	if template then template.Enabled = false end
	local originals = {}
	for _, part in {portal, exit, a, b} do
		originals[part] = {
			alpha = part.LocalTransparencyModifier, collide = part.CanCollide,
			query = part.CanQuery, touch = part.CanTouch,
		}
		hideMarker(part)
	end

	-- The return window uses the same aperture regardless of marker size.
	-- Its Front face coincides with the center of PortalExit.
	local back = Instance.new("Part")
	back.Name = "PortalReturnSurface_" .. label
	back.Anchored = true
	back.Transparency = 1
	back.CastShadow = false
	hideMarker(back)
	local forward = PortalView.new(playerGui, "PortalEntranceGui_" .. label, portal, template, effects)
	local reverse = PortalView.new(playerGui, "PortalReturnGui_" .. label, back, template, effects)
	forward.stream, reverse.stream = stream.exit, stream.entrance
	local windows = { forward, reverse }
	forward.opposite, reverse.opposite = reverse, forward
	PortalLighting.sync(windows)
	local lightingChanged = Lighting.LightingChanged:Connect(function()
		PortalLighting.sync(windows)
	end)
	local lastEntry, lastExit, lastSize
	local function align()
		if lastEntry == portal.CFrame and lastExit == exit.CFrame and lastSize == portal.Size then return false end
		lastEntry, lastExit, lastSize = portal.CFrame, exit.CFrame, portal.Size
		forward.source, forward.target, reverse.source, reverse.target = PortalMath.planes(portal, exit)
		forward.aperture, reverse.aperture = portal.Size, portal.Size
		back.Size = Vector3.new(portal.Size.X, portal.Size.Y, 0.05)
		back.CFrame = exit.CFrame * CFrame.new(0, 0, back.Size.Z / 2)
		return true
	end
	align()
	back.Parent = workspace

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excluded = {portal, exit, back}
	if a then table.insert(excluded, a) end
	if b then table.insert(excluded, b) end
	params.FilterDescendantsInstances = excluded
	local function updateScene(window, center, size, position, lamps)
		if (position - window.source.Position).Magnitude > Config.RANGE then return end
		local now = os.clock()
		if now >= window.nextRefresh or center ~= window.center or size ~= window.size
			or window.revision ~= window.stream.revision then
			window.revision = window.stream.revision
			window.center, window.size = center, size
			window.nextRefresh = now + 1
			PortalView.refresh(window, center, size, params)
		end
		PortalLighting.update(window, lamps)
	end
	local function captureCorridor(window, position, lamps)
		local center = window.target * CFrame.new(0, 0, -Config.CORRIDOR_DEPTH / 2)
		local size = Vector3.new(portal.Size.X + 80, portal.Size.Y + 40, Config.CORRIDOR_DEPTH)
		updateScene(window, center, size, position, lamps)
	end
	local function pollScenes(lamps)
		local real = workspace.CurrentCamera
		if not real then return end
		local position = real.CFrame.Position
		captureCorridor(reverse, position, lamps)
		if a and b then
			local bounds = (a.Position - b.Position):Abs()
			local onPlane = math.abs(forward.target:PointToObjectSpace(a.Position).Z) < 0.05
				and math.abs(forward.target:PointToObjectSpace(b.Position).Z) < 0.05
			if not onPlane and math.min(bounds.X, bounds.Y, bounds.Z) >= 0.05 then
				updateScene(forward, CFrame.new((a.Position + b.Position) / 2), bounds, position, lamps)
				return
			end
		end
		-- Missing or flat region markers use the same corridor as the return view.
		captureCorridor(forward, position, lamps)
	end

	local function disconnect()
		lightingChanged:Disconnect()
		for _, window in windows do window.surface:Destroy() end
		back:Destroy()
		if template and template.Parent then template.Enabled = wasEnabled end
		for part, original in originals do
			if not part.Parent then continue end
			part.LocalTransparencyModifier = original.alpha
			part.CanQuery = original.query
			part.CanCollide = original.collide
			part.CanTouch = original.touch
		end
	end
	return {
		windows = windows, align = align, pollScenes = pollScenes, effects = effects,
		playerGui = playerGui, portal = portal, exit = exit, a = a, b = b,
		template = template, forward = forward.surface, reverse = reverse.surface,
		back = back, disconnect = disconnect,
	}
end

local function resolve(model, override, defaultName, alias)
	if override and override:IsDescendantOf(model) then return override end
	-- A streamed-in replacement can be a different Instance with the same name.
	local part = model:FindFirstChild(if override then override.Name else defaultName, true)
	if not part and not override and alias then part = model:FindFirstChild(alias, true) end
	return if part and part:IsA("BasePart") then part else nil
end

function Portal.new(player, model)
	assert(typeof(model) == "Instance" and model:IsA("Model"), "Expected a portal Model")
	return setmetatable({
		player = player, model = model, stream = PortalStreaming.new(),
	}, Portal)
end

function Portal:Start(entrance: Part?, markerA: Part?, markerB: Part?, exit: Part?)
	for _, part in {entrance, markerA, markerB, exit} do
		assert(typeof(part) == "Instance" and part:IsA("BasePart") and part:IsDescendantOf(self.model),
			"Portal overrides must be parts inside the supplied model")
	end
	local door, destination = PortalMath.endpoints(self.model)
	assert(not entrance or entrance == door, "Set EntranceName on the server's portal model to match this part")
	assert(not exit or exit == destination, "Set ExitName on the server's portal model to match this part")
	self.markerA, self.markerB = markerA, markerB
	self:Sync()
	if Config.ENABLED then PortalRuntime.add(self) end
end

function Portal:Destroy()
	PortalRuntime.remove(self)
	self:Disconnect()
end

function Portal:Disconnect()
	if self.active then
		self.active.disconnect()
		self.active = nil
	end
end

function Portal:Sync()
	local model = self.model
	if not Config.ENABLED or model:GetAttribute("PortalEnabled") == false then
		self:Disconnect()
		return
	end
	local playerGui = self.player:FindFirstChildOfClass("PlayerGui")
	local portal, exit = PortalMath.endpoints(model)
	PortalStreaming.preload(self.stream, self.player, portal, exit)
	if not Config.SHOW_PREVIEWS or model:GetAttribute("ShowPreview") == false or not (playerGui and portal and exit)
		or portal == exit or not portal.Anchored or not exit.Anchored then
		self:Disconnect()
		return
	end
	-- Don't retain cloned rooms for every portal in a large map. Leave a
	-- buffer around the render range so walking along its edge is cheap.
	local camera = workspace.CurrentCamera
	local range = Config.RANGE + (if self.active then 60 else 20)
	if camera and (camera.CFrame.Position - portal.Position).Magnitude > range
		and (camera.CFrame.Position - exit.Position).Magnitude > range then
		self:Disconnect()
		return
	end
	local a = resolve(model, self.markerA, "RenderPositionA", "PortalRegion_A")
	local b = resolve(model, self.markerB, "RenderPositionB", "PortalRegion_B")
	local template = portal:FindFirstChild("PortalSurface")
	if template and not template:IsA("SurfaceGui") then template = nil end
	local active = self.active
	local effects = PortalEffects.forModel(model)
	if active and active.effects == effects and active.playerGui == playerGui and active.portal == portal
		and active.exit == exit and active.a == a and active.b == b
		and active.template == template and active.back.Parent == workspace
		and active.forward.Parent == playerGui and active.reverse.Parent == playerGui then
		return
	end
	self:Disconnect()
	self.active = connectPortal(playerGui, portal, exit, a, b, template, self.stream, model.Name, effects)
end

return Portal
