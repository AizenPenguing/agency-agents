-- AnimationController: boots the client-side procedural animator (see src/shared/Animation/README.md).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProceduralAnimator = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Animation"):WaitForChild("ProceduralAnimator"))

ProceduralAnimator.start()
