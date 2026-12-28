-- Shared geometry only. Each side maintains its own snapshot of the map.
local Config = require(script.Parent.Config)
local PortalMath = require(script.Parent.PortalMath)
local PortalRoutes = {}

function PortalRoutes.refresh(pairsByModel)
	local root = workspace:FindFirstChild("MechanicParts")
	local folder = root and root:FindFirstChild("SeamlessPortal")
	for model in pairsByModel do
		if not folder or model.Parent ~= folder then pairsByModel[model] = nil end
	end
	if not folder then return end
	for _, model in folder:GetChildren() do
		if not model:IsA("Model") then continue end
		local door, exit = PortalMath.endpoints(model)
		if model:GetAttribute("PortalEnabled") == false or not door or not exit
			or door == exit or not door.Anchored or not exit.Anchored then
			pairsByModel[model] = nil
			continue
		end
		local pair = pairsByModel[model]
		if pair and pair.door == door and pair.exit == exit and pair.entryFrame == door.CFrame
			and pair.exitFrame == exit.CFrame and pair.size == door.Size then
			pair.ready = true
			continue
		end
		-- Never treat the portal moving across a stationary player as travel.
		local source, target, reverse, entry = PortalMath.planes(door, exit)
		pairsByModel[model] = {
			door = door, exit = exit, entryFrame = door.CFrame, exitFrame = exit.CFrame,
			size = door.Size, ready = false,
			forward = { model = model, source = source, transform = target * source:Inverse() },
			reverse = { model = model, source = reverse, transform = entry * reverse:Inverse() },
		}
	end
end

local function fraction(side, from, to, size)
	local source = side.source
	return PortalMath.crossing(source:PointToObjectSpace(from), source:PointToObjectSpace(to), size)
end

function PortalRoutes.firstHit(pairsByModel, from, to)
	if from == to or (to - from).Magnitude > Config.MAX_STEP then return nil end
	local best, nearest = nil, math.huge
	for _, pair in pairsByModel do
		if not pair.ready then continue end
		local forward = fraction(pair.forward, from, to, pair.size)
		local reverse = fraction(pair.reverse, from, to, pair.size)
		if forward and forward < nearest then best, nearest = pair.forward, forward end
		if reverse and reverse < nearest then best, nearest = pair.reverse, reverse end
	end
	return best
end

return PortalRoutes
