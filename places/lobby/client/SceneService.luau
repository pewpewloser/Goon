local SceneService = {}

-- SCENE SERVICE
-- Handles loading and unloading of scenes and respective atmospherics changes.
-- Current scenes: Lobby, Scene2, Scene3, Scene4. 
-- Default scene is Lobby. To add a scene, add it to the 'scenes' table below. Use "Lobby" as a reference.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")

local Assets = ReplicatedStorage:WaitForChild("Assets")
local musicfolder = Assets:WaitForChild("MusicFolder")
local skyfolder = Assets:WaitForChild("SkyFolder")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SceneRE = Remotes:WaitForChild("SceneRE")

type SceneConfig = {
	CurrentSky: Sky?,
	Music: Sound?,
	Lighting: {[string]: any}?,
	Atmosphere: {[string]: any}?,
	Sky: {[string]: any}?,
}

local scenes: {[string]: SceneConfig} = {
	Lobby = {
		Music = musicfolder:WaitForChild("LobbyMusic"),

		Lighting = {
			Ambient = Color3.fromRGB(93, 63, 3),
			OutdoorAmbient = Color3.fromRGB(160, 168, 156),
			Brightness = 0,
			EnvironmentDiffuseScale = 1,
			EnvironmentSpecularScale = 1,
			ExposureCompensation = 0,
			FogColor = Color3.fromRGB(192, 192, 192),
			FogEnd = 100000,
			FogStart = 0,
		},

		Atmosphere = {
			Color = Color3.fromRGB(255, 255, 255),
			Decay = Color3.fromRGB(255, 255, 255),
			Density = 0.3,
			Glare = 0.5,
			Haze = 0,
			Offset = 0,
		},

		Sky = {
			CelestialBodiesShown = true,
			MoonAngularSize = 1,
		},

		CurrentSky = skyfolder:WaitForChild("DefaultSky"),
	},

	Scene2 = {},
	Scene3 = {},
	Scene4 = {},
}

local CurrentScene = "Lobby"

-- Private utility

local function applyProperties(instance, properties)
	if not instance or not properties then return end

	for property, value in properties do
		instance[property] = value
	end
end

-- Individual scene effects

function SceneService.ApplyLighting(scene)
	applyProperties(Lighting, scenes[scene].Lighting)
end

function SceneService.ApplyAtmosphere(scene)
	local properties = scenes[scene].Atmosphere
	if not properties then return end

	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")

	if not atmosphere then
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Parent = Lighting
	end

	applyProperties(atmosphere, properties)
end

function SceneService.ApplySky(scene)
	local config = scenes[scene]
	local sky = Lighting:FindFirstChildOfClass("Sky")

	if config.CurrentSky then
		if sky then
			sky:Destroy()
		end

		sky = config.CurrentSky:Clone()
		sky.Parent = Lighting
	end

	applyProperties(sky, config.Sky)
end

function SceneService.ApplyMusic(scene)
	local music = scenes[scene].Music
	if not music then return end

	local player = SoundService:WaitForChild("Music")

	player:Stop()
	player.SoundId = music.SoundId
	player:Play()
end

-- Combined scene effects

function SceneService.ApplyAllLightingEffects(scene)
	SceneService.ApplyLighting(scene)
	SceneService.ApplyAtmosphere(scene)
	SceneService.ApplySky(scene)
end

function SceneService.ApplyAllSceneEffects(scene)
	if not scenes[scene] then
		warn("Invalid scene:", scene)
		return
	end

	SceneService.ApplyMusic(scene)
	SceneService.ApplyAllLightingEffects(scene)
end

-- Scene management

function SceneService.ChangeScene(scene)
	if not RunService:IsServer() then
		warn("ChangeScene must be called on the server")
		return
	end

	if not scenes[scene] then
		warn("Invalid scene:", scene)
		return
	end

	CurrentScene = scene

	Remotes:SetAttribute("CurrentScene", scene)
	SceneRE:FireAllClients(scene)
end

function SceneService.GetCurrentScene()
	if RunService:IsServer() then
		return CurrentScene
	end

	return Remotes:GetAttribute("CurrentScene")
end

function SceneService.Init()
	if not RunService:IsClient() then return end

	local function update()
		local scene = SceneService.GetCurrentScene()

		if scene then
			SceneService.ApplyAllSceneEffects(scene)
		end
	end

	Remotes:GetAttributeChangedSignal("CurrentScene"):Connect(update)

	update()
end

return SceneService