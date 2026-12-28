-- Local presentation prediction. Moving the network-owned root here would
-- hide the original crossing from the server's independent position samples.
local Config = require(script.Parent.Config)
local Routes = require(script.Parent.PortalRoutes)
local Prediction = {}
Prediction.__index = Prediction

function Prediction.new()
	return setmetatable({ routes = {}, nextTravel = 0 }, Prediction)
end

function Prediction:confirm(root, rotation, landing, origin)
	self.confirmation = {
		root = root, rotation = rotation, landing = landing, origin = origin,
		expires = os.clock() + 1,
	}
end

-- The character and the RemoteEvent can replicate in either order.
local function arrived(point, landing, origin)
	local distance = (point - landing).Magnitude
	return distance <= Config.MAX_STEP and distance < (point - origin).Magnitude
end

function Prediction.rotationAt(camera, rotation)
	local center = CFrame.new(camera.Focus.Position)
	return center * rotation * center:Inverse()
end

function Prediction:step(root, camera)
	local now = os.clock()
	if self.root ~= root then
		self.root, self.last, self.pending = root, nil, nil
		self.nextTravel = 0
	end
	if not root then
		self.confirmation = nil
		return
	end

	local last, point = self.last, root.Position
	self.last = point
	local confirmation = self.confirmation
	if confirmation then
		if confirmation.root ~= root or now > confirmation.expires then
			self.confirmation = nil
		elseif arrived(point, confirmation.landing, confirmation.origin) then
			-- The temporary view was restored before this step. Apply only
			-- the authoritative rotation. The camera controller follows the root.
			if camera then
				camera.CFrame = Prediction.rotationAt(camera, confirmation.rotation) * camera.CFrame
			end
			self.confirmation, self.pending = nil, nil
			self.nextTravel = now + Config.COOLDOWN
			return
		end
	end
	if not Config.PREDICT_CROSSINGS or not camera then
		self.pending = nil
		return
	end

	Routes.refresh(self.routes)
	local pending = self.pending
	if pending then
		-- An approved crossing can still be waiting on character replication.
		if not self.confirmation and now >= pending.expires then
			self.pending = nil
			return
		end
		if arrived(point, pending.landing, pending.origin) then
			-- The body arrived first. Temporarily rotate around the new focus
			-- without translating it to the destination a second time.
			return nil, pending.transform.Rotation
		end
		if not self.confirmation and (self.routes[pending.model] ~= pending.pair
			or pending.source:PointToObjectSpace(point).Z > 0.1
			or (last - point).Magnitude > Config.MAX_STEP) then
			self.pending = nil
			return
		end
		return pending.transform
	end
	if not last or now < self.nextTravel then return end
	local hit = Routes.firstHit(self.routes, last, point)
	if not hit then return end
	self.pending = {
		model = hit.model, pair = self.routes[hit.model], source = hit.source,
		transform = hit.transform, origin = point, landing = hit.transform * point,
		expires = now + Config.PREDICTION_TIMEOUT,
	}
	self.nextTravel = now + Config.COOLDOWN
	return hit.transform
end

return Prediction
