-- Distances are in studs. Cooldowns are in seconds.
return table.freeze({
	RANGE = 250,
	CORRIDOR_DEPTH = 80,
	STREAM_DISTANCE = 80,
	STREAM_COOLDOWN = 12,
	LIGHTING_DISTANCE = 5,
	POINT_LIGHT_GAIN = 1, -- 0 disables simulated lamps
	SKY_NAME = "", -- first Sky in Lighting, a specific name, or false for no sky
	NIGHT_SKY_TINT = Color3.fromRGB(36, 50, 82),
})
