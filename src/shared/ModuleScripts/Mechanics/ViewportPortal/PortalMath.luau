local Config = require(script.Parent.Config)
local PortalMath = {}
local HALF_TURN = CFrame.Angles(0, math.pi, 0)

-- Custom endpoints are defined on the map, so both sides resolve the same
-- parts even when no player has the destination streamed in.
function PortalMath.endpoints(model)
	local doorName = model:GetAttribute("EntranceName")
	local exitName = model:GetAttribute("ExitName")
	local door = model:FindFirstChild(if type(doorName) == "string" then doorName else "Portal", true)
	if not door and not doorName then door = model:FindFirstChild("ViewportElevator", true) end
	local exit = model:FindFirstChild(if type(exitName) == "string" then exitName else "PortalExit", true)
	if door and not door:IsA("BasePart") then door = nil end
	if exit and not exit:IsA("BasePart") then exit = nil end
	return door, exit
end

function PortalMath.planes(door, exit)
	local entry = door.CFrame * CFrame.new(0, 0, -door.Size.Z / 2)
	return entry * HALF_TURN, exit.CFrame, exit.CFrame * HALF_TURN, entry
end

-- Both frames look along the direction of travel. Positive local Z
-- is the approach side. Intersect the segment with the actual rectangle.
function PortalMath.crossing(from, to, size)
	if from.Z <= 0 or to.Z > 0 then return nil end
	local fraction = from.Z / (from.Z - to.Z)
	local hit = from:Lerp(to, fraction)
	if math.abs(hit.X) <= size.X / 2 and math.abs(hit.Y) <= size.Y / 2 then return fraction end
	return nil
end

-- When the camera is about to pass through the opening, let Roblox
-- prioritize the real destination lights while the viewport is still visible.
function PortalMath.destinationFocus(window, view, size)
	local eye = window.source:PointToObjectSpace(view.Position)
	if eye.Z <= 0 or eye.Z > Config.LIGHTING_DISTANCE then return end
	local direction = window.source:VectorToObjectSpace(view.LookVector)
	if direction.Z >= -0.35 then return end
	local hit = eye - direction * (eye.Z / direction.Z)
	if math.abs(hit.X) > size.X / 2 or math.abs(hit.Y) > size.Y / 2 then return end
	return window.target * CFrame.new(hit + direction * 8), -eye.Z / direction.Z
end

function PortalMath.project(camera, target, eye, height)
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

return PortalMath
