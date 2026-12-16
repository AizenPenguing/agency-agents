--!strict
-- Config: the single source of truth for every tunable number and content id.
-- Server, client, models and animation all read from here. Change balance here only.

local Config = {}

----------------------------------------------------------------------
-- Rarity
----------------------------------------------------------------------
Config.Rarities = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }

Config.RarityColors = {
	Common = Color3.fromRGB(200, 200, 200),
	Uncommon = Color3.fromRGB(85, 220, 110),
	Rare = Color3.fromRGB(70, 150, 255),
	Epic = Color3.fromRGB(180, 90, 255),
	Legendary = Color3.fromRGB(255, 190, 40),
	Mythic = Color3.fromRGB(255, 70, 120),
}

----------------------------------------------------------------------
-- World layout (studs). Road runs along +Z from the red line.
----------------------------------------------------------------------
Config.World = {
	MaxPlayers = 6,
	PlotSize = Vector3.new(70, 1, 70),
	PlotSpacing = 90, -- center-to-center along X
	PlotRowZ = -80, -- plots sit behind the red line (negative Z = safe area)
	RedLineZ = 0, -- crossing Z < RedLineZ means "safe"
	RoadWidth = 80, -- wide so players can juke around guardians
	ZoneLength = 120, -- "every couple meters the road changes theme"
	HubSize = Vector3.new(600, 1, 160), -- safe area floor
}

----------------------------------------------------------------------
-- Road zones, in order from the red line outward. Deeper = harder & better eggs.
-- guardianSpeed is Humanoid.WalkSpeed while chasing (player base speed is 16).
----------------------------------------------------------------------
Config.Zones = {
	{ id = "Meadow", displayName = "Sunny Meadow", guardian = "MossTurtle", guardianSpeed = 12, eggPool = { Common = 70, Uncommon = 30 } },
	{ id = "Frost", displayName = "Frostbite Pass", guardian = "FrostYeti", guardianSpeed = 15, eggPool = { Common = 30, Uncommon = 50, Rare = 20 } },
	{ id = "Volcano", displayName = "Magma Rift", guardian = "MagmaDrake", guardianSpeed = 18, eggPool = { Uncommon = 30, Rare = 50, Epic = 20 } },
	{ id = "City", displayName = "Neon City Ruins", guardian = "MechRex", guardianSpeed = 21, eggPool = { Rare = 40, Epic = 45, Legendary = 15 } },
	{ id = "Void", displayName = "The Void Nest", guardian = "VoidWyrm", guardianSpeed = 24, eggPool = { Epic = 50, Legendary = 40, Mythic = 10 } },
}

Config.ZoneThemes = {
	Meadow = { ground = Color3.fromRGB(110, 190, 90), accent = Color3.fromRGB(240, 220, 120), material = Enum.Material.Grass },
	Frost = { ground = Color3.fromRGB(220, 240, 255), accent = Color3.fromRGB(120, 200, 255), material = Enum.Material.Snow },
	Volcano = { ground = Color3.fromRGB(60, 40, 40), accent = Color3.fromRGB(255, 100, 30), material = Enum.Material.Basalt },
	City = { ground = Color3.fromRGB(70, 70, 85), accent = Color3.fromRGB(0, 255, 220), material = Enum.Material.Concrete },
	Void = { ground = Color3.fromRGB(30, 15, 50), accent = Color3.fromRGB(200, 80, 255), material = Enum.Material.Slate },
}

----------------------------------------------------------------------
-- Eggs (stolen) and the creature each egg hatches into.
-- family: "Dragon" | "Dino"  (models: Models/Eggs + Models/Creatures)
----------------------------------------------------------------------
Config.EggsPerZone = 3
Config.EggRespawnSeconds = 20 -- pedestal refills this long after its egg is delivered
Config.DroppedEggReturnSeconds = 10 -- dropped & untouched -> back to pedestal
Config.CarrySpeedMultiplier = 0.85 -- carrying an egg slows you a bit

Config.Eggs = {
	-- id = { family, hatches (creature id) }
	SproutDinoEgg = { family = "Dino", hatches = "Sproutosaur", displayName = "Sprout Dino Egg" },
	EmberDragonEgg = { family = "Dragon", hatches = "Emberling", displayName = "Ember Dragon Egg" },
	FrostDragonEgg = { family = "Dragon", hatches = "Frostwing", displayName = "Frost Dragon Egg" },
	StoneDinoEgg = { family = "Dino", hatches = "Rockhorn", displayName = "Stone Dino Egg" },
	MagmaDragonEgg = { family = "Dragon", hatches = "Cinderjaw", displayName = "Magma Dragon Egg" },
	VoltDinoEgg = { family = "Dino", hatches = "Voltraptor", displayName = "Volt Dino Egg" },
	VoidDragonEgg = { family = "Dragon", hatches = "Nyxdrake", displayName = "Void Dragon Egg" },
}

-- Which egg ids can appear in each zone (rarity is rolled separately from eggPool).
Config.ZoneEggs = {
	Meadow = { "SproutDinoEgg", "EmberDragonEgg" },
	Frost = { "FrostDragonEgg", "StoneDinoEgg" },
	Volcano = { "MagmaDragonEgg", "StoneDinoEgg" },
	City = { "VoltDinoEgg", "MagmaDragonEgg" },
	Void = { "VoidDragonEgg", "VoltDinoEgg" },
}

Config.HatchSeconds = { Common = 15, Uncommon = 25, Rare = 40, Epic = 60, Legendary = 90, Mythic = 120 }

----------------------------------------------------------------------
-- Creatures (hatched, placed on the tower). Base stats; rarity multiplies.
-- attack: "Bite" (single target) | "Breath" (cone/splash) | "Bolt" (projectile)
----------------------------------------------------------------------
Config.Creatures = {
	Sproutosaur = { family = "Dino", displayName = "Sproutosaur", hp = 100, damage = 8, range = 40, fireRate = 1.0, attack = "Bolt" },
	Emberling = { family = "Dragon", displayName = "Emberling", hp = 80, damage = 6, range = 45, fireRate = 1.2, attack = "Breath" },
	Frostwing = { family = "Dragon", displayName = "Frostwing", hp = 90, damage = 7, range = 50, fireRate = 1.0, attack = "Breath" },
	Rockhorn = { family = "Dino", displayName = "Rockhorn", hp = 160, damage = 12, range = 35, fireRate = 0.7, attack = "Bolt" },
	Cinderjaw = { family = "Dragon", displayName = "Cinderjaw", hp = 120, damage = 14, range = 50, fireRate = 0.9, attack = "Breath" },
	Voltraptor = { family = "Dino", displayName = "Voltraptor", hp = 110, damage = 10, range = 55, fireRate = 1.6, attack = "Bolt" },
	Nyxdrake = { family = "Dragon", displayName = "Nyxdrake", hp = 150, damage = 20, range = 60, fireRate = 1.0, attack = "Breath" },
}

Config.RarityStatMultiplier = { Common = 1, Uncommon = 1.3, Rare = 1.7, Epic = 2.3, Legendary = 3.2, Mythic = 4.5 }

-- Injury: a creature at 0 HP sits out for this many invasion waves ("turns").
Config.InjuryWaves = { Common = 1, Uncommon = 1, Rare = 2, Epic = 2, Legendary = 3, Mythic = 3 }

----------------------------------------------------------------------
-- Invasion cycle
----------------------------------------------------------------------
Config.Cycle = {
	OpenSeconds = 210, -- 3m30s of stealing
	InvasionSeconds = 60, -- road closes, monsters attack every tower
	WarningSeconds = 10, -- countdown banner before road closes
}

-- Invading monsters (not guardians). coins = reward to the plot owner on kill.
-- behaviour: "Walker" | "Runner" | "Tank" | "Flyer"
Config.Monsters = {
	GoblinGrunt = { displayName = "Goblin Grunt", rarity = "Common", hp = 40, damage = 5, speed = 10, coins = 5, behaviour = "Walker" },
	BoneBat = { displayName = "Bone Bat", rarity = "Common", hp = 25, damage = 3, speed = 16, coins = 6, behaviour = "Flyer" },
	SlimeBlob = { displayName = "Slime Blob", rarity = "Uncommon", hp = 80, damage = 6, speed = 8, coins = 10, behaviour = "Walker" },
	ShadowWolf = { displayName = "Shadow Wolf", rarity = "Rare", hp = 70, damage = 10, speed = 18, coins = 20, behaviour = "Runner" },
	CrystalGolem = { displayName = "Crystal Golem", rarity = "Epic", hp = 300, damage = 20, speed = 6, coins = 60, behaviour = "Tank" },
	Hydraling = { displayName = "Hydraling", rarity = "Legendary", hp = 600, damage = 30, speed = 9, coins = 150, behaviour = "Tank" },
}

-- Wave composition scales with number of placed creatures (keeps it fair).
Config.Waves = {
	BaseCount = 3,
	PerCreature = 1,
	SpawnInterval = 1.5,
	-- spawn weights; deeper players face tougher waves via WaveLevel (see InvasionService)
	Weights = { GoblinGrunt = 40, BoneBat = 25, SlimeBlob = 18, ShadowWolf = 10, CrystalGolem = 5, Hydraling = 2 },
	WallAttackInterval = 1.0, -- monsters at the wall hit a random creature this often
	MaxAlivePerPlot = 8, -- spawning pauses while this many monsters are alive on one plot
}

----------------------------------------------------------------------
-- Guardians (sleep at their zone, chase egg thieves)
----------------------------------------------------------------------
Config.Guardians = {
	MossTurtle = { displayName = "Moss Turtle", zone = "Meadow" },
	FrostYeti = { displayName = "Frost Yeti", zone = "Frost" },
	MagmaDrake = { displayName = "Magma Drake", zone = "Volcano" },
	MechRex = { displayName = "Mech-Rex", zone = "City" },
	VoidWyrm = { displayName = "Void Wyrm", zone = "Void" },
}
Config.GuardianFling = {
	HorizontalForce = 90, -- studs/s applied away from guardian
	VerticalForce = 70,
	RagdollSeconds = 1.5,
	TouchCooldown = 2, -- per player
}
Config.GuardianReturnSpeed = 14

----------------------------------------------------------------------
-- Player & upgrades
----------------------------------------------------------------------
Config.Player = {
	BaseWalkSpeed = 16,
	BaseAttackDamage = 10,
	AttackCooldown = 0.45,
	AttackRange = 10,
	StartingCoins = 50,
}

Config.TowerSlots = { Start = 3, Max = 8 }
Config.HatchPads = 4
Config.MaxCreatures = 60 -- inventory cap (hatched creatures per player)

-- Each upgrade: list of { cost, value } per level. Level 0 = base (no purchase).
Config.Upgrades = {
	WalkSpeed = {
		displayName = "Swift Boots",
		description = "Run faster on the road.",
		levels = { { cost = 50, value = 18 }, { cost = 150, value = 20 }, { cost = 400, value = 22 }, { cost = 1000, value = 24 }, { cost = 2500, value = 27 } },
	},
	Defense = {
		displayName = "Fortified Tower",
		description = "Your creatures take less damage.",
		levels = { { cost = 75, value = 0.9 }, { cost = 250, value = 0.8 }, { cost = 700, value = 0.7 }, { cost = 1800, value = 0.6 }, { cost = 4000, value = 0.5 } },
	},
	Damage = {
		displayName = "Monster Masher",
		description = "You and your creatures deal more damage.",
		levels = { { cost = 75, value = 1.15 }, { cost = 250, value = 1.35 }, { cost = 700, value = 1.6 }, { cost = 1800, value = 2.0 }, { cost = 4000, value = 2.6 } },
	},
	TowerSlots = {
		displayName = "Tower Expansion",
		description = "One more creature spot on your tower.",
		levels = { { cost = 300, value = 4 }, { cost = 900, value = 5 }, { cost = 2200, value = 6 }, { cost = 5000, value = 7 }, { cost = 10000, value = 8 } },
	},
	HatchSpeed = {
		displayName = "Warm Nest",
		description = "Eggs hatch faster.",
		levels = { { cost = 100, value = 0.85 }, { cost = 400, value = 0.7 }, { cost = 1200, value = 0.55 } },
	},
}

-- Cosmetics: type "Trail" | "Hat" | "BaseColor"
Config.Cosmetics = {
	FlameTrail = { type = "Trail", displayName = "Flame Trail", cost = 200, color = Color3.fromRGB(255, 120, 30) },
	FrostTrail = { type = "Trail", displayName = "Frost Trail", cost = 200, color = Color3.fromRGB(140, 220, 255) },
	RainbowTrail = { type = "Trail", displayName = "Rainbow Trail", cost = 1500, color = Color3.fromRGB(255, 255, 255) },
	EggHat = { type = "Hat", displayName = "Egg-shell Helmet", cost = 300, color = Color3.fromRGB(250, 240, 210) },
	DragonHorns = { type = "Hat", displayName = "Dragon Horns", cost = 800, color = Color3.fromRGB(180, 40, 40) },
	CrownOfEggs = { type = "Hat", displayName = "Crown of Eggs", cost = 3000, color = Color3.fromRGB(255, 200, 50) },
	BaseMint = { type = "BaseColor", displayName = "Mint Base", cost = 150, color = Color3.fromRGB(120, 230, 180) },
	BaseLava = { type = "BaseColor", displayName = "Lava Base", cost = 400, color = Color3.fromRGB(230, 80, 40) },
	BaseRoyal = { type = "BaseColor", displayName = "Royal Base", cost = 1200, color = Color3.fromRGB(110, 70, 220) },
}

----------------------------------------------------------------------
-- Persistence
----------------------------------------------------------------------
----------------------------------------------------------------------
-- Tower HP (per plot). Monsters at the wall damage the tower AND pets on it.
-- If tower HP reaches 0 the owner loses coins once per invasion. Amounts are placeholders.
----------------------------------------------------------------------
Config.Tower = {
	MaxHp = 500,
	DestroyedCoinLossPercent = 0.10, -- of current coins
	DestroyedCoinLossMin = 10,
	DestroyedCoinLossMax = 1000,
}

----------------------------------------------------------------------
-- Pet healing ("creatures" in code = "Pets" in every player-facing text).
-- Injured pets recover by themselves after Config.InjuryWaves invasions, or the player can pay
-- coins to start a heal timer, or pay Robux (developer product) to heal instantly.
----------------------------------------------------------------------
Config.Heal = {
	CoinCost = { Common = 15, Uncommon = 30, Rare = 60, Epic = 120, Legendary = 250, Mythic = 500 },
	Seconds = { Common = 30, Uncommon = 45, Rare = 75, Epic = 120, Legendary = 180, Mythic = 240 },
}

-- Developer products. Create them in the Creator Dashboard (Monetization > Developer Products)
-- and paste the ids here. 0 = not set up: the button explains that instead of prompting.
Config.DevProducts = {
	InstantHeal = 0, -- heals one injured pet instantly (suggested price: 15-25 Robux)
}

----------------------------------------------------------------------
-- Background music. Ids must be audio you are allowed to use: your own uploads, or tracks from
-- Roblox's licensed library in the Creator Store (Audio, made by "Roblox"). See docs/MUSIC.md.
----------------------------------------------------------------------
Config.Music = {
	Volume = 0.3,
	Playlist = {} :: { { id: number, name: string } },
	InvasionTrack = nil :: { id: number, name: string }?, -- optional, plays during invasions
}

----------------------------------------------------------------------
-- Debug menu (playtesting). Only these players can open it or call debug actions.
-- In Studio, whoever is testing is allowed when AllowInStudio is true.
----------------------------------------------------------------------
Config.Debug = {
	AllowInStudio = true,
	AllowGameOwner = true, -- game.CreatorId (user-owned games) / group owner rank 255
	AllowedUserIds = {} :: { number }, -- add your Roblox UserId here for live servers
	ToggleKey = Enum.KeyCode.F2,
}

Config.DataStoreName = "EggHeist_PlayerData_v1"
Config.AutosaveSeconds = 120

return Config
