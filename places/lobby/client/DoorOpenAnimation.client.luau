local TweenService = game:GetService("TweenService")

local model = script.Parent
local left = model.LeftDoor
local right = model.RightDoor
local prompt = model.Trigger.ProximityPrompt

local leftClosed = left.CFrame
local rightClosed = right.CFrame

local distance = 4

local leftOpen = leftClosed * CFrame.new(-distance, 0, 0)
local rightOpen = rightClosed * CFrame.new(distance, 0, 0)

local tweenInfo = TweenInfo.new(
    1,
    Enum.EasingStyle.Quad,
    Enum.EasingDirection.InOut
)

local isOpen = false
local busy = false

local function setOpen(open: boolean)
    if busy or isOpen == open then return end
    busy = true

    local leftTween = TweenService:Create(left, tweenInfo, {
        CFrame = open and leftOpen or leftClosed
    })

    local rightTween = TweenService:Create(right, tweenInfo, {
        CFrame = open and rightOpen or rightClosed
    })

    leftTween:Play()
    rightTween:Play()

    leftTween.Completed:Wait()

    isOpen = open
    busy = false
end

prompt.Triggered:Connect(function()
    setOpen(not isOpen)
end)