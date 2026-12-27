local Lighting = game:GetService("Lighting")
local Config = require(script.Parent.Config)
local PortalLighting = {}

function PortalLighting.sync(windows)
	local sun = Lighting:GetSunDirection()
	local day = sun.Y > 0
	-- Fade through twilight as the sun crosses the horizon. The room's
	-- Brightness can be zero even during the day, so use elevation here.
	local t = math.clamp((sun.Y + 0.18) / 0.48, 0, 1)
	local skyTint = Config.NIGHT_SKY_TINT:Lerp(Color3.new(1, 1, 1), t * t * (3 - 2 * t))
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
		local effects = window.effects
		backdrop.BackgroundColor3 = effects:tint(Color3.new(bg.R * skyTint.R, bg.G * skyTint.G, bg.B * skyTint.B))
		if window.sky then window.sky.ImageColor3 = effects:tint(skyTint) end
		window.dirty = true
		if not next(window.lamps) then window.viewport.Ambient = effects:ambient(Lighting.Ambient) end
		window.viewport.LightColor = effects:color(color)
		window.viewport.LightDirection = -source
	end
end

-- Track emitters separately from the scenery: lamp holders can be invisible,
-- non-queryable or outside the region while still illuminating a surface.
function PortalLighting.trackLamps()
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
			state = {
				pos = pos, color = light.Color, tint = window.effects:color(light.Color),
				range = light.Range, power = light.Brightness,
			}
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
	local base = window.effects:ambient(Lighting.Ambient)
	local r, g, b = 0, 0, 0
	for _, lamp in window.lamps do
		local power = lamp.power * Config.POINT_LIGHT_GAIN
		r += lamp.tint.R * power
		g += lamp.tint.G * power
		b += lamp.tint.B * power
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
	local base = window.effects:ambient(Lighting.Ambient)
	local ambient = window.viewport.Ambient
	for part, copy in parts do
		local color = window.effects:color(part.Color)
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
			local gain = Config.POINT_LIGHT_GAIN * lamp.power * falloff^2 * coverage
			r += lamp.tint.R * gain
			g += lamp.tint.G * gain
			b += lamp.tint.B * gain
		end
		copy.Color = Color3.new(
			compensate(color.R, r, ambient.R),
			compensate(color.G, g, ambient.G),
			compensate(color.B, b, ambient.B)
		)
	end
end

function PortalLighting.update(window, lamps)
	if Config.POINT_LIGHT_GAIN <= 0 then return end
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

return PortalLighting
