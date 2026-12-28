-- Portal-only photo treatments. Override DEFAULT_STYLE on an individual
-- portal model with a string attribute named PortalEffect.
local AssetService = game:GetService("AssetService")
local PortalEffects = {}
PortalEffects.__index = PortalEffects

local DEFAULT_STYLE = "Sepia" -- "Sepia", "Monochrome", "Off"
local VIGNETTE = 0.34
local PAPER_FADE = 0.065
local GRAIN = 0.055
local WHITE = Color3.new(1, 1, 1)
local profiles = {
	Sepia = setmetatable({ ink = Color3.fromRGB(255, 225, 181) }, PortalEffects),
	Monochrome = setmetatable({ ink = WHITE, stripTextures = true }, PortalEffects),
	Off = setmetatable({ ink = WHITE, disabled = true }, PortalEffects),
}

function PortalEffects.forModel(model)
	return profiles[model:GetAttribute("PortalEffect")] or profiles[DEFAULT_STYLE] or profiles.Off
end

-- Convert source colors before multiplying by the paper tint. Multiplying
-- a colored image by another color alone cannot remove saturation.
function PortalEffects:color(color)
	if self.disabled then return color end
	local value = color.R * 0.299 + color.G * 0.587 + color.B * 0.114
	return Color3.new(value, value, value)
end

function PortalEffects:ambient(color)
	if self.disabled then return color end
	-- Lift shadow detail slightly so the opening stays readable at midnight.
	return self:color(color):Lerp(WHITE, 0.14)
end

function PortalEffects:tint(color)
	local gray = self:color(color)
	return Color3.new(gray.R * self.ink.R, gray.G * self.ink.G, gray.B * self.ink.B)
end

function PortalEffects:prepareCopy(copy)
	if self.disabled then return end
	copy.Color = self:color(copy.Color)
	-- Strict monochrome sacrifices baked color textures. Sepia keeps their
	-- detail and lets a little of their original color show through.
	if self.stripTextures then
		if copy:IsA("MeshPart") then copy.TextureID = "" end
		if copy:IsA("PartOperation") then copy.UsePartColor = true end
		copy.MaterialVariant = ""
		if copy.Material ~= Enum.Material.Neon then copy.Material = Enum.Material.SmoothPlastic end
	end
	for _, item in copy:GetChildren() do
		if item:IsA("Decal") or item:IsA("SurfaceAppearance") then
			if self.stripTextures then
				item:Destroy()
			elseif item:IsA("SurfaceAppearance") then
				item.Color = self:color(item.Color)
			else
				item.Color3 = self:color(item.Color3)
			end
		elseif item:IsA("SpecialMesh") and self.stripTextures then
			item.TextureId = ""
			item.VertexColor = Vector3.one
		end
	end
end

local function overlay(surface, name, color, opacity, z)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = UDim2.fromScale(1, 1)
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = 1 - opacity
	frame.ZIndex = z
	frame.Parent = surface
	return frame
end

-- All portal faces share one small, static noise tile. No per-frame image
-- work or asset downloads. The rest of the treatment works without it.
local grainImage
local attemptedGrain = false
local function makeGrain()
	local side = 128
	local size = Vector2.new(side, side)
	local image = AssetService:CreateEditableImage({ Size = size })
	if not image then return nil end
	local random = Random.new(417)
	local data = buffer.create(side * side * 4)
	for i = 0, side * side - 1 do
		local shade = random:NextInteger(0, 255)
		buffer.writeu32(data, i * 4, 0xff000000 + shade * 0x010101)
	end
	image:WritePixelsBuffer(Vector2.zero, size, data)
	return image
end

function PortalEffects:attach(surface, viewport)
	if self.disabled then return end
	viewport.ImageColor3 = self.ink
	local z = viewport.ZIndex + 1
	overlay(surface, "Paper", self.ink, PAPER_FADE, z)
	for _, angle in {0, 90} do
		local edge = overlay(surface, "Vignette", Color3.new(), VIGNETTE, z + 1)
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = angle
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.09, 0.7),
			NumberSequenceKeypoint.new(0.25, 1),
			NumberSequenceKeypoint.new(0.75, 1),
			NumberSequenceKeypoint.new(0.91, 0.7),
			NumberSequenceKeypoint.new(1, 0),
		})
		gradient.Parent = edge
	end
	if GRAIN <= 0 then return end
	if not attemptedGrain then
		attemptedGrain = true
		local ok, image = pcall(makeGrain)
		if ok then grainImage = image end
	end
	if not grainImage then return end
	local grain = Instance.new("ImageLabel")
	grain.Name = "FilmGrain"
	grain.Size = UDim2.fromScale(1, 1)
	grain.BackgroundTransparency = 1
	grain.ImageContent = Content.fromObject(grainImage)
	grain.ImageColor3 = self.ink
	grain.ImageTransparency = 1 - GRAIN
	grain.ScaleType = Enum.ScaleType.Tile
	grain.TileSize = UDim2.fromOffset(192, 192)
	grain.ZIndex = z + 2
	grain.Parent = surface
end

return PortalEffects
