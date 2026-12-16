-- AnimationPreview: test the procedural animator without gameplay code.
-- Studio: press Play, then in the command bar (Server context is fine, attributes replicate):
--   local P = require(game.ReplicatedStorage.Shared.Animation.AnimationPreview)
--   local stop = P.cycle(workspace.SomeGuardian)   -- loops states every 3 s
--   stop()                                          -- stop cycling
--   P.cycleAll()                                    -- every model tagged "Animated"
-- Eggs cycle: idle rock -> HatchProgress 0..1 (wobble, crack-shake, hop+sparkles) -> Carried bob.

local CollectionService = game:GetService("CollectionService")

local AnimationPreview = {}

AnimationPreview.Sequence = { "Idle", "Walk", "Run", "Attack", "Idle", "Hurt", "Sleep", "Wake", "Idle", "Dead" }

local function isEgg(model: Model): boolean
	return model:GetAttribute("Rig") == "Egg" or model:GetAttribute("Kind") == "Egg"
end

function AnimationPreview.cycle(model: Model, interval: number?): () -> ()
	local period = interval or 3
	local running = true
	task.spawn(function()
		if isEgg(model) then
			while running and model.Parent do
				model:SetAttribute("Carried", false)
				model:SetAttribute("HatchProgress", 0)
				task.wait(period)
				local steps = math.floor(period * 3 / 0.1)
				for i = 1, steps do
					if not running then
						return
					end
					model:SetAttribute("HatchProgress", i / steps)
					task.wait(0.1)
				end
				task.wait(period)
				model:SetAttribute("HatchProgress", 0)
				model:SetAttribute("Carried", true)
				task.wait(period)
			end
		else
			local i = 0
			while running and model.Parent do
				i = i % #AnimationPreview.Sequence + 1
				model:SetAttribute("AnimState", AnimationPreview.Sequence[i])
				task.wait(period)
			end
		end
	end)
	return function()
		running = false
	end
end

function AnimationPreview.cycleAll(interval: number?): () -> ()
	local stops = {}
	for _, inst in CollectionService:GetTagged("Animated") do
		if inst:IsA("Model") then
			table.insert(stops, AnimationPreview.cycle(inst, interval))
		end
	end
	return function()
		for _, stop in stops do
			stop()
		end
	end
end

return AnimationPreview
