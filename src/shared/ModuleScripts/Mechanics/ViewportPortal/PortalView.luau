local Lighting = game:GetService("Lighting")
local Config = require(script.Parent.Config)
local PortalMath = require(script.Parent.PortalMath)
local PortalView = {}

local function isCharacterPart(part)
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") then return true end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return false
end

local function copyPart(part, window)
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
	if window.effects then window.effects:prepareCopy(copy) end
	copy.Parent = window.content
	return copy
end

-- A Sky child only supplies reflections. Render its six textures behind
-- the transparent scene, without parallax or the room's ambient tint.
local function makeSky(surface, viewport)
	if not Config.SKY_NAME then return end
	local sky = if Config.SKY_NAME == "" then Lighting:FindFirstChildOfClass("Sky")
		else Lighting:FindFirstChild(Config.SKY_NAME)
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

function PortalView.new(playerGui, name, part, template, effects)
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
	local sky = if effects.stripTextures then nil else makeSky(surface, viewport)
	effects:attach(surface, viewport)
	surface.Parent = playerGui
	return {
		surface = surface, viewport = viewport, camera = camera, content = content,
		sky = sky, effects = effects, background = viewport.BackgroundColor3, lamps = {}, dirty = true,
		copies = {}, moving = {}, avatar = {}, nextRefresh = 0,
	}
end

function PortalView.refresh(window, center, size, params)
	window.dirty = true
	local seen = {}
	table.clear(window.moving)
	for _, part in workspace:GetPartBoundsInBox(center, size, params) do
		if part:IsA("Terrain") or not part.Archivable or isCharacterPart(part) then continue end
		seen[part] = true
		local copy = window.copies[part]
		if not copy then
			copy = copyPart(part, window)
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
function PortalView.showAvatar(window, character, transform)
	if window.character ~= character then
		for _, copy in window.avatar do copy:Destroy() end
		table.clear(window.avatar)
		window.character = character
		if character then
			for _, part in character:GetDescendants() do
				if part:IsA("BasePart") and part.Archivable then
					window.avatar[part] = copyPart(part, window)
				end
			end
		end
	end
	for part, copy in window.avatar do
		copy.CFrame = if transform then transform * part.CFrame else part.CFrame
		copy.LocalTransparencyModifier = part.LocalTransparencyModifier
		copy.Transparency = part.Transparency
	end
end

function PortalView.draw(window, real, size, character, transform)
	local eye = window.source:PointToObjectSpace(real:GetRenderCFrame().Position)
	local visible = eye.Z > 0.001 and eye.Magnitude <= Config.RANGE
	window.surface.Enabled = visible
	PortalView.showAvatar(window, visible and character or nil, transform)
	if not visible then return end
	PortalMath.project(window.camera, window.target, eye, size.Y)
	if window.sky then window.sky.CurrentCamera.CFrame = window.camera.CFrame.Rotation end
	for part, copy in window.moving do
		copy.CFrame = part.CFrame
	end
end

return PortalView
