local LightMechanicService = {} 

--[[
Tags used:
LightParts : All  light parts
Loaded : Loaded mechanic parts. 

]]

local CollectionService = game:GetService("CollectionService")

local mechanicParts = game.Workspace.MechanicParts
local lightParts  = CollectionService:GetTagged("LightPart")


-- Lights stuff idk

function LightMechanicService.FlickerLights() -- this is random and varies between all lights!
    for _, lights in ipairs(lightParts) do
        lights.PointLight.Enabled = false
        task.wait(math.random(0.01, 0.03))
        lights.PointLight.Enabled = true
    end
end

function LightMechanicService.OffLights() 
    for _, lights in ipairs(lightParts) do
        lights.PointLight.Enabled = false
    end
end



return LightMechanicService