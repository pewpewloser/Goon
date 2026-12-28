-- Replace StarterPlayerScripts.PortalViewport with this LocalScript.
-- ViewportElevator: anchored, noncolliding. Its Front face is the entrance.
-- Both SurfaceGuis, ViewportFrames and cameras are made in PlayerGui.
-- An optional PortalSurface supplies resolution and background only.
-- Both views use the client's Lighting for ambient and directional light.
-- PortalExit: anchored, invisible, noncolliding. Its CENTER is the destination
-- plane center. Point its Front (-Z) in the direction players should walk out.
-- PortalRegion_A/B: opposite corners of the scenery box beyond the exit.
-- Place both on the exit plane to use automatic corridor bounds instead.
-- Both directions are walkable. Keep the physical opening clear on both
-- sides, including space for the third-person camera behind each face.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local RANGE = 250
local CORRIDOR_DEPTH = 200
local STREAM_DISTANCE = 80
local STREAM_COOLDOWN = 12
local LIGHTING_DISTANCE = 10
local POINT_LIGHT_GAIN = 1 -- 0 disables simulated lamps
local SKY_NAME = false -- first Sky in Lighting, a specific name, or false for no sky
local NIGHT_SKY_TINT = Color3.fromRGB(36, 50, 82)
local HALF_TURN = CFrame.Angles(0, math.pi, 0)

local function hideMarker(part)
	part.LocalTransparencyModifier = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
end

local function isCharacterPart(part)
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") then return true end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return false
end

local function copyPart(part, parent)
	local copy = part:Clone()
	if not copy then return nil end
	-- Keep visual components, never scripts, joints or nested geometry.
	for _, item in copy:GetDescendants() do
		if not (item:IsA("DataModelMesh") or item:IsA("Decal")
			or item:IsA("SurfaceAppearance")) then
			item:Destroy()
		end
	end
	copy.Anchored = true
	copy.CanCollide = false
	copy.CanTouch = false
	copy.CanQuery = false
	copy.Parent = parent
	return copy
end

-- A Sky child only supplies reflections. Render its six textures behind
-- the transparent scene, without parallax or the room's ambient tint.
local function makeSky(surface, viewport)
	if not SKY_NAME then return end
	local sky = if SKY_NAME == "" then Lighting:FindFirstChildOfClass("Sky")
		else Lighting:FindFirstChild(SKY_NAME)
	if not sky or not sky:IsA("Sky") then return end
	local layer = Instance.new("ViewportFrame")
	layer.Name = "PortalSky"
	layer.Size = viewport.Size
	layer.BackgroundColor3 = viewport.BackgroundColor3
	layer.BorderSizePixel = 0
	-- Keep the decals neutral. syncLighting tints the final sky image,
	-- independently of the PointLights illuminating the foreground.
	layer.Ambient = Color3.new(1, 1, 1)
	layer.LightColor = Color3.new(0, 0, 0)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 90
	camera.Parent = layer
	layer.CurrentCamera = camera
	local angles = sky.SkyboxOrientation * (math.pi / 180)
	local rotation = CFrame.fromOrientation(angles.X, angles.Y, angles.Z)
	for key, normal in {Ft = Enum.NormalId.Front, Bk = Enum.NormalId.Back,
		Lf = Enum.NormalId.Left, Rt = Enum.NormalId.Right,
		Up = Enum.NormalId.Top, Dn = Enum.NormalId.Bottom} do
		local axis = Vector3.FromNormalId(normal)
		local up = if axis.Y == 0 then Vector3.yAxis else Vector3.zAxis * axis.Y
		local face = Instance.new("Part")
		face.Name = key
		face.Anchored = true
		face.Size = Vector3.new(200.05, 200.05, 0.1)
		face.CFrame = rotation * CFrame.lookAt(axis * 100.05, Vector3.zero, up)
		face.Transparency = 1
		local decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Front
		decal.Texture = sky["Skybox" .. key]
		decal.Parent = face
		face.Parent = layer
	end
	viewport.BackgroundTransparency = 1
	viewport.ZIndex = layer.ZIndex + 1
	layer.Parent = surface
	return layer
end

local function makeWindow(playerGui, name, part, template)
	local surface = Instance.new("SurfaceGui")
	surface.Name = name
	surface.Adornee = part
	surface.ResetOnSpawn = false
	surface.Face = Enum.NormalId.Front
	surface.AlwaysOnTop = false
	surface.ClipsDescendants = true
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = if template then template.PixelsPerStud else 50
	surface.LightInfluence = 0
	surface.Enabled = false
	local viewport = Instance.new("ViewportFrame")
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.BorderSizePixel = 0
	viewport.BackgroundTransparency = 0
	local style = template and template:FindFirstChildWhichIsA("ViewportFrame")
	viewport.BackgroundColor3 = if style then style.BackgroundColor3 else Lighting.FogColor
	viewport.Parent = surface

	local camera = Instance.new("Camera")
	camera.Name = "RegionCamera"
	camera.FieldOfViewMode = Enum.FieldOfViewMode.Vertical
	camera.FieldOfView = 90
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	local content = Instance.new("Folder")
	content.Name = "RegionContent"
	content.Parent = viewport
	local sky = makeSky(surface, viewport)
	surface.Parent = playerGui
	return {
		surface = surface, viewport = viewport, camera = camera, content = content,
		sky = sky, background = viewport.BackgroundColor3, lamps = {}, dirty = true,
		copies = {}, moving = {}, avatar = {}, nextRefresh = 0,
	}
end

local function syncLighting(windows)
	local sun = Lighting:GetSunDirection()
	local day = sun.Y > 0
	-- Fade through twilight as the sun crosses the horizon. The room's
	-- Brightness can be zero even during the day, so use elevation here.
	local t = math.clamp((sun.Y + 0.18) / 0.48, 0, 1)
	local skyTint = NIGHT_SKY_TINT:Lerp(Color3.new(1, 1, 1), t * t * (3 - 2 * t))
	-- The cloned scenery keeps its world orientation. Light travels away
	-- from the sun or moon, opposite to the vector toward it.
	local source = if day then sun else Lighting:GetMoonDirection()
	local shift = Lighting.ColorShift_Top
	-- A ViewportFrame has one directional color and no brightness control.
	-- Compress brightness into 0..1, fading at the horizon and after sunset.
	local strength = Lighting.Brightness / (1 + Lighting.Brightness)
	strength *= math.clamp(source.Y * 8, 0, 1)
	local tint = if day then Color3.new(1, 1, 1) else Color3.fromRGB(160, 185, 230)
	if not day then strength *= 0.2 end
	local gain = strength / (1 + math.max(shift.R, shift.G, shift.B))
	local color = Color3.new(
		(tint.R + shift.R) * gain,
		(tint.G + shift.G) * gain,
		(tint.B + shift.B) * gain
	)
	for _, window in windows do
		local bg = window.background
		local backdrop = window.sky or window.viewport
		backdrop.BackgroundColor3 = Color3.new(bg.R * skyTint.R, bg.G * skyTint.G, bg.B * skyTint.B)
		if window.sky then window.sky.ImageColor3 = skyTint end
		window.dirty = true
		if not next(window.lamps) then window.viewport.Ambient = Lighting.Ambient end
		window.viewport.LightColor = color
		window.viewport.LightDirection = -source
	end
end

-- Track emitters separately from the scenery: lamp holders can be invisible,
-- non-queryable or outside the region while still illuminating a surface.
local function trackLamps()
	local lamps = {}
	local function add(item)
		if item:IsA("PointLight") then lamps[item] = true end
	end
	local added = workspace.DescendantAdded:Connect(add)
	local removed = workspace.DescendantRemoving:Connect(function(item)
		lamps[item] = nil
	end)
	for _, item in workspace:GetDescendants() do add(item) end
	return lamps, function()
		added:Disconnect()
		removed:Disconnect()
	end
end

local function boxDistance(point, frame, size)
	local outside = frame:PointToObjectSpace(point):Abs() - size * 0.5
	return outside:Max(Vector3.zero).Magnitude
end

local function sampleLamps(window, lamps)
	for light, state in window.lamps do
		state.seen = false
	end
	for light in lamps do
		local holder = light.Parent
		if not holder or not light.Enabled or light.Range <= 0 or light.Brightness <= 0 then continue end
		local pos
		if holder:IsA("Attachment") then pos = holder.WorldPosition
		elseif holder:IsA("BasePart") then pos = holder.Position end
		if not pos or boxDistance(pos, window.center, window.size) >= light.Range then continue end
		local state = window.lamps[light]
		if not state or state.pos ~= pos or state.color ~= light.Color
			or state.range ~= light.Range or state.power ~= light.Brightness then
			state = {pos = pos, color = light.Color, range = light.Range, power = light.Brightness}
			window.lamps[light] = state
			window.dirty = true
		end
		state.seen = true
	end
	for light, state in window.lamps do
		if not state.seen then
			window.lamps[light] = nil
			window.dirty = true
		end
	end
end

-- Reserve a limited amount of brightness for lamps in each color channel.
-- Zero world brightness must not turn the whole room white.
local function lampAmbient(window)
	local base = Lighting.Ambient
	local r, g, b = 0, 0, 0
	for _, lamp in window.lamps do
		local power = lamp.power * POINT_LIGHT_GAIN
		r += lamp.color.R * power
		g += lamp.color.G * power
		b += lamp.color.B * power
	end
	local function channel(value, power)
		return value + (1 - value) * 0.5 * power / (0.4 + power)
	end
	return Color3.new(channel(base.R, r), channel(base.G, g), channel(base.B, b))
end

-- Preserve unlit colors when compensating for the shared viewport ambient.
-- A channel with no ambient or lamp power needs no adjustment.
local function compensate(value, light, ambient)
	if ambient <= 0 then return value end
	return value * math.min(1, light / ambient)
end

local function shade(window, parts)
	local base = Lighting.Ambient
	local ambient = window.viewport.Ambient
	for part, copy in parts do
		local color = part.Color
		if not next(window.lamps) or part.Transparency == 1 or part.Material == Enum.Material.Neon then
			copy.Color = color
			continue
		end
		local r, g, b = base.R, base.G, base.B
		local frame, size = part.CFrame, part.Size
		local span = math.max(size.X, size.Y, size.Z)
		for _, lamp in window.lamps do
			local distance = boxDistance(lamp.pos, frame, size)
			if distance >= lamp.range then continue end
			local falloff = 1 - (distance / lamp.range)^2
			-- A single large floor can extend far past the lamp's radius.
			local coverage = math.min(1, 2 * lamp.range / span)
			local gain = POINT_LIGHT_GAIN * lamp.power * falloff^2 * coverage
			r += lamp.color.R * gain
			g += lamp.color.G * gain
			b += lamp.color.B * gain
		end
		copy.Color = Color3.new(
			compensate(color.R, r, ambient.R),
			compensate(color.G, g, ambient.G),
			compensate(color.B, b, ambient.B)
		)
	end
end

local function updateLamps(window, lamps)
	if POINT_LIGHT_GAIN <= 0 then return end
	sampleLamps(window, lamps)
	if window.dirty then
		window.dirty = false
		window.viewport.Ambient = lampAmbient(window)
		shade(window, window.copies)
	elseif next(window.lamps) then
		shade(window, window.moving)
	end
	shade(window, window.avatar)
end

local function refresh(window, center, size, params)
	window.dirty = true
	local seen = {}
	table.clear(window.moving)
	for _, part in workspace:GetPartBoundsInBox(center, size, params) do
		if part:IsA("Terrain") or not part.Archivable or isCharacterPart(part) then continue end
		seen[part] = true
		local copy = window.copies[part]
		if not copy then
			copy = copyPart(part, window.content)
			window.copies[part] = copy
		end
		if copy then
			copy.CFrame = part.CFrame
			copy.Size = part.Size
			copy.Transparency = part.Transparency
			if not part.Anchored then window.moving[part] = copy end
		end
	end
	for part, copy in window.copies do
		if not seen[part] then
			copy:Destroy()
			window.copies[part] = nil
		end
	end
end

-- When the body and camera straddle the threshold, show the live pose
-- inside the window until the camera also reaches the other room.
local function showAvatar(window, character)
	if window.character ~= character then
		for _, copy in window.avatar do copy:Destroy() end
		table.clear(window.avatar)
		window.character = character
		if character then
			for _, part in character:GetDescendants() do
				if part:IsA("BasePart") and part.Archivable then
					window.avatar[part] = copyPart(part, window.content)
				end
			end
		end
	end
	for part, copy in window.avatar do
		copy.CFrame = part.CFrame
		copy.LocalTransparencyModifier = part.LocalTransparencyModifier
		copy.Transparency = part.Transparency
	end
end

-- Both frames look along the direction of travel. Positive local Z
-- is the approach side. Intersect the segment with the actual rectangle.
local function through(from, to, size)
	if from.Z <= 0 or to.Z > 0 then return false end
	local hit = from:Lerp(to, from.Z / (from.Z - to.Z))
	return math.abs(hit.X) <= size.X / 2 and math.abs(hit.Y) <= size.Y / 2
end

-- When the camera is about to pass through the opening, let Roblox
-- prioritize the real destination lights while the viewport is still visible.
local function destinationFocus(window, view, size)
	local eye = window.source:PointToObjectSpace(view.Position)
	if eye.Z <= 0 or eye.Z > LIGHTING_DISTANCE then return end
	local direction = window.source:VectorToObjectSpace(view.LookVector)
	if direction.Z >= -0.35 then return end
	local hit = eye - direction * (eye.Z / direction.Z)
	if math.abs(hit.X) > size.X / 2 or math.abs(hit.Y) > size.Y / 2 then return end
	return window.target * CFrame.new(hit + direction * 8)
end

local function project(camera, target, eye, height)
	-- Off-axis perspective. The camera basis projects the four corners
	-- to the edges of the viewport even when the eye is off center.
	-- Keep the optical center at the mapped eye, including at arm's length.
	local half = height / 2
	local scale = math.max(half, eye.Z, math.abs(eye.X), math.abs(eye.Y))
	local d = eye.Z / scale
	camera.CFrame = target * CFrame.new(eye.X, eye.Y, eye.Z,
		d, 0, 0,
		0, d, 0,
		-eye.X / scale, -eye.Y / scale, half / scale)
end

local function draw(window, real, size, character)
	local eye = window.source:PointToObjectSpace(real:GetRenderCFrame().Position)
	local visible = eye.Z > 0.001 and eye.Magnitude <= RANGE
	window.surface.Enabled = visible
	showAvatar(window, visible and character or nil)
	if not visible then return end
	project(window.camera, window.target, eye, size.Y)
	if window.sky then window.sky.CurrentCamera.CFrame = window.camera.CFrame.Rotation end
	for part, copy in window.moving do
		copy.CFrame = part.CFrame
	end
end

-- Keep the last known destinations so a streamed-out marker can be
-- requested again before all four parts are present. No render-step waits.
local entranceStream = { nextRequest = 0, revision = 0 }
local exitStream = { nextRequest = 0, revision = 0 }
local function requestRoom(state, source, position)
	if not source or not state.target or state.pending then return end
	if (position - source.Position).Magnitude > STREAM_DISTANCE then return end
	local now = os.clock()
	if now < state.nextRequest then return end
	state.pending = true
	state.nextRequest = now + STREAM_COOLDOWN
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

local function preloadRooms(portal, exit)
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
	requestRoom(exitStream, portal, camera.CFrame.Position)
	requestRoom(entranceStream, exit, camera.CFrame.Position)
end

local function connectPortal(playerGui, portal, exit, a, b, template)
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
	back.Name = "PortalReturnSurface"
	back.Anchored = true
	back.Transparency = 1
	back.CastShadow = false
	hideMarker(back)
	local forward = makeWindow(playerGui, "PortalEntranceGui", portal, template)
	local reverse = makeWindow(playerGui, "PortalReturnGui", back, template)
	forward.stream, reverse.stream = exitStream, entranceStream
	local windows = { forward, reverse }
	local lamps, stopTracking = trackLamps()
	syncLighting(windows)
	local lightingChanged = Lighting.LightingChanged:Connect(function()
		syncLighting(windows)
	end)
	local lastEntry, lastExit, lastSize
	local function align()
		if lastEntry == portal.CFrame and lastExit == exit.CFrame and lastSize == portal.Size then return end
		lastEntry, lastExit, lastSize = portal.CFrame, exit.CFrame, portal.Size
		local entry = portal.CFrame * CFrame.new(0, 0, -portal.Size.Z / 2)
		forward.source, forward.target = entry * HALF_TURN, exit.CFrame
		reverse.source, reverse.target = exit.CFrame * HALF_TURN, entry
		back.Size = Vector3.new(portal.Size.X, portal.Size.Y, 0.05)
		back.CFrame = exit.CFrame * CFrame.new(0, 0, back.Size.Z / 2)
	end
	align()
	back.Parent = workspace

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { portal, exit, a, b, back }
	local function updateScene(window, center, size, position)
		if (position - window.source.Position).Magnitude > RANGE then return end
		local now = os.clock()
		if now >= window.nextRefresh or center ~= window.center or size ~= window.size
			or window.revision ~= window.stream.revision then
			window.revision = window.stream.revision
			window.center, window.size = center, size
			window.nextRefresh = now + 1
			refresh(window, center, size, params)
		end
		updateLamps(window, lamps)
	end
	local function captureCorridor(window, position)
		local center = window.target * CFrame.new(0, 0, -CORRIDOR_DEPTH / 2)
		local size = Vector3.new(portal.Size.X + 80, portal.Size.Y + 40, CORRIDOR_DEPTH)
		updateScene(window, center, size, position)
	end
	local function pollScenes()
		local real = workspace.CurrentCamera
		if not real then return end
		local position = real.CFrame.Position
		local bounds = (a.Position - b.Position):Abs()
		-- Two corners on a doorway describe an opening with no scene depth.
		-- Check the exit's local plane too, for doorways rotated off-axis.
		local onPlane = math.abs(forward.target:PointToObjectSpace(a.Position).Z) < 0.05
			and math.abs(forward.target:PointToObjectSpace(b.Position).Z) < 0.05
		if onPlane or math.min(bounds.X, bounds.Y, bounds.Z) < 0.05 then
			captureCorridor(forward, position)
		else
			updateScene(forward, CFrame.new((a.Position + b.Position) / 2), bounds, position)
		end
		captureCorridor(reverse, position)
	end
	pollScenes()
	local poll = RunService.Heartbeat:Connect(pollScenes)

	local previousRoot, previousPosition, previousEntry, previousExit
	local function cross(character, root, real)
		local last = previousPosition
		local tracked = root == previousRoot and previousEntry == forward.source and previousExit == reverse.source
		previousEntry, previousExit = forward.source, reverse.source
		previousRoot, previousPosition = root, root.Position
		if not tracked then return end
		for _, window in windows do
			local source = window.source
			if not through(source:PointToObjectSpace(last),
				source:PointToObjectSpace(root.Position), portal.Size) then continue end
			local transform = window.target * source:Inverse()
			local velocity, spin = root.AssemblyLinearVelocity, root.AssemblyAngularVelocity
			local view, focus = real.CFrame, real.Focus
			character:PivotTo(transform * character:GetPivot())
			root.AssemblyLinearVelocity = transform:VectorToWorldSpace(velocity)
			root.AssemblyAngularVelocity = transform:VectorToWorldSpace(spin)
			real.CFrame, real.Focus = transform * view, transform * focus
			previousPosition = root.Position
			break
		end
	end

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
		-- Switch at the near clip plane, so the SurfaceGui cannot disappear
		-- for several frames before the eye itself reaches the threshold.
		local near = real.CFrame:PointToWorldSpace(Vector3.new(0, 0, real.NearPlaneZ))
		for _, window in windows do
			local source = window.source
			local body = source:PointToObjectSpace(root.Position)
			local eye = source:PointToObjectSpace(near)
			if body.Z >= -0.0001 then
				body = Vector3.new(body.X, body.Y, math.max(body.Z, 0.0001))
			end
			if through(body, eye, portal.Size) then
				local transform = window.target * source:Inverse()
				heldCamera, heldView, heldFocus = real, real.CFrame, real.Focus
				real.CFrame, real.Focus = transform * heldView, transform * heldFocus
				return if window == forward then reverse else forward
			end
		end
		return nil
	end

	RunService:BindToRenderStep("PortalRestore", Enum.RenderPriority.First.Value, restore)
	RunService:BindToRenderStep("PortalViewport", Enum.RenderPriority.Camera.Value + 1, function()
		local real = workspace.CurrentCamera
		if not real then return end
		align()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local split
		if root and humanoid and humanoid.Health > 0 and not humanoid.SeatPart then
			cross(character, root, real)
			if real.CameraType ~= Enum.CameraType.Scriptable and
				(real.CameraSubject == humanoid or real.CameraSubject == root) then
				split = cameraWindow(root, real)
				for _, window in windows do
					local focus = destinationFocus(window, real.CFrame, portal.Size)
					if focus then
						-- Preserve the controller's original view if cameraWindow
						-- already moved the camera back across the threshold.
						if not heldCamera then heldCamera, heldFocus = real, real.Focus end
						real.Focus = focus
						break
					end
				end
			end
		else
			previousRoot = nil
		end
		for _, window in windows do
			draw(window, real, portal.Size, if split == window then character else nil)
		end
	end)

	local function disconnect()
		RunService:UnbindFromRenderStep("PortalRestore")
		RunService:UnbindFromRenderStep("PortalViewport")
		restore()
		poll:Disconnect()
		lightingChanged:Disconnect()
		stopTracking()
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
		playerGui = playerGui, portal = portal, exit = exit, a = a, b = b,
		template = template, forward = forward.surface, reverse = reverse.surface,
		back = back, disconnect = disconnect,
	}
end

-- Streaming can remove and later replace the markers, doorway or GUI.
local active
local function stop()
	if active then
		active.disconnect()
		active = nil
	end
end

local function checkSetup()
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local portal = workspace:FindFirstChild("ViewportElevator")
	local exit = workspace:FindFirstChild("PortalExit")
	preloadRooms(portal, exit)
	local a = workspace:FindFirstChild("PortalRegion_A")
	local b = workspace:FindFirstChild("PortalRegion_B")
	local template = portal and portal:FindFirstChild("PortalSurface")
	if template and not template:IsA("SurfaceGui") then template = nil end
	if active and active.playerGui == playerGui and active.portal == portal
		and active.exit == exit and active.a == a and active.b == b
		and active.template == template and active.back.Parent == workspace
		and active.forward.Parent == playerGui and active.reverse.Parent == playerGui then
		return
	end
	stop()
	if not (playerGui and portal and exit and a and b) then return end
	for _, part in {portal, exit, a, b} do
		if not part:IsA("BasePart") then return end
	end
	active = connectPortal(playerGui, portal, exit, a, b, template)
end

script.Destroying:Connect(stop)
while true do
	checkSetup()
	task.wait(0.5)
end
