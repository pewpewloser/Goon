local SCALE = 1.8

game:GetService("Players").PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function(character)
		local humanoid = character:WaitForChild("Humanoid")
		for _, name in ipairs({
			"BodyDepthScale",
			"BodyHeightScale",
			"BodyWidthScale",
			"HeadScale",
			}) do
			local scaleVal = humanoid:FindFirstChild(name)
			if scaleVal then
				scaleVal.Value = SCALE
			end
		end
		
		humanoid.WalkSpeed = 29
		humanoid.JumpPower = 100
		
	end)
end)

local music_lobby = game:GetService("ReplicatedStorage").Assets.Music.LobbyMusic
music_lobby:Play()

local StarterPlayer = game:GetService("StarterPlayer")
StarterPlayer.CameraMode = "LockFirstPerson"