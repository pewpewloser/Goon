-- The original lobby has an empty ElevatorPortal model and four loose
-- markers. Group these only at runtime, keeping their world transforms.
local mechanics = workspace:FindFirstChild("MechanicParts")
local folder = mechanics and mechanics:FindFirstChild("SeamlessPortal")
local model = folder and folder:FindFirstChild("ElevatorPortal")
if not model or not model:IsA("Model") or #model:GetChildren() > 0 then return end

local door = workspace:FindFirstChild("ViewportElevator")
local exit = workspace:FindFirstChild("PortalExit")
if not door or not exit then return end
for _, name in {"ViewportElevator", "PortalExit", "PortalRegion_A", "PortalRegion_B"} do
	local part = workspace:FindFirstChild(name)
	if part and part:IsA("BasePart") then
		part.CanCollide = false
		part.Transparency = 1
		part.Parent = model
	end
end
