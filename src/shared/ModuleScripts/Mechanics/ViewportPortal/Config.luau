-- Distances are in studs. Cooldowns are in seconds.
return table.freeze({
	ENABLED = true, -- turn off portal travel and previews in all places
	SHOW_PREVIEWS = true, -- false keeps server travel without the viewport renderer
	PREDICT_CROSSINGS = true, -- immediate local view, server still moves the character
	PREDICTION_TIMEOUT = 0.45,
	MAX_STEP = 12,
	COOLDOWN = 0.15,
	RANGE = 250,
	CORRIDOR_DEPTH = 80,
	STREAM_DISTANCE = 80,
	STREAM_COOLDOWN = 12,
	LIGHTING_DISTANCE = 5,
	POINT_LIGHT_GAIN = 1, -- 0 disables simulated lamps
	SKY_NAME = "", -- first Sky in Lighting, a specific name, or false for no sky
	NIGHT_SKY_TINT = Color3.fromRGB(36, 50, 82),
})
