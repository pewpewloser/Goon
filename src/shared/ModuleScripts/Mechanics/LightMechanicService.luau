local CollectionService = game:GetService("CollectionService")
local LightMechanicService = {}

-- Resolve tags on demand so lights added or streamed in after startup work.
local function getLights()
	local lights = {}
	for _, holder in CollectionService:GetTagged("LightPart") do
		if not holder:IsDescendantOf(workspace) then continue end
		local light = if holder:IsA("PointLight") then holder else holder:FindFirstChildOfClass("PointLight")
		if light then lights[light] = true end
	end
	return lights
end

local blackout = 0

function LightMechanicService.FlickerLights()
	local generation = blackout
	for light in getLights() do
		if not light.Enabled then continue end
		light.Enabled = false
		task.wait(math.random(1, 3) / 100)
		if generation ~= blackout then return end
		if light.Parent then light.Enabled = true end
	end
end

function LightMechanicService.OffLights()
	blackout += 1
	for light in getLights() do
		light.Enabled = false
	end
end

return LightMechanicService
