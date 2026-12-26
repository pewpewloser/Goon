local modules = script:WaitForChild("ModuleScripts")
local MechanicService = require(modules:WaitForChild("MechanicService"))

script.Destroying:Connect(MechanicService.Stop)
MechanicService.Start()
