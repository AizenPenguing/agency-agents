--!nonstrict
-- Models: procedural part-built models (no asset ids). See README.md in this folder.
--   Models.Egg(eggId, rarity)            -> Model (PrimaryPart "Shell", pivot at the egg's bottom)
--   Models.Creature(creatureId, rarity)  -> Model (Humanoid rig, pivot at the feet)
--   Models.Monster(monsterId)            -> Model (Humanoid rig, pivot at the feet)
--   Models.Guardian(guardianId)          -> Model (Humanoid rig, pivot at the feet)
--   Models.Props.*                       -> anchored scenery used by WorldBuilder
-- All returned models are unparented, have PrimaryPart set and the CollectionService tag
-- "Animated" (except props).

local Eggs = require(script.Eggs)
local Creatures = require(script.Creatures)
local Monsters = require(script.Monsters)
local Guardians = require(script.Guardians)
local Props = require(script.Props)
local Rig = require(script.Rig)

local Models = {}

Models.Props = Props
Models.Rig = Rig

function Models.Egg(eggId: string, rarity: string): Model
	return Eggs.build(eggId, rarity)
end

function Models.Creature(creatureId: string, rarity: string): Model
	return Creatures.build(creatureId, rarity)
end

function Models.Monster(monsterId: string): Model
	return Monsters.build(monsterId)
end

function Models.Guardian(guardianId: string): Model
	return Guardians.build(guardianId)
end

return Models
