local PortalService = require(script:WaitForChild("PortalService"))

script.Destroying:Connect(PortalService.Stop)
PortalService.Start()
