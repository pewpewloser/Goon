local RS = game:GetService("ReplicatedStorage")
local ByteNet = require(RS.Shared.ExternalLibs.ByteNetMax)

local Network = {}

Network.Mechanics = ByteNet.defineNamespace("Mechanics", function()
    return {
        packets = {
            TestPacket = ByteNet.definePacket({
                value = ByteNet.string
            }) 
        }
    }
end)

return Network