--!strict
-- All game balance lives here. Tweak numbers freely; client and server both read this.

local Config = {}

Config.SaveKey = "MarketingAgencyTycoon_v1"
Config.StartingCash = 50
Config.IncomeTick = 1 -- seconds between passive income payouts
Config.AutoSaveInterval = 120 -- seconds
Config.DailyCooldown = 20 * 60 * 60 -- 20 hours

-- Put your real game pass ID here after creating it on the Creator Dashboard (0 = disabled).
Config.GamePasses = {
	DoubleCash = 0,
}

-- Staff generate passive income. Each hire costs more than the last.
Config.Staff = {
	{ id = "Intern", name = "Intern", description = "Fetches coffee, posts flyers", baseCost = 25, income = 1, costGrowth = 1.15, max = 25, color = Color3.fromRGB(180, 180, 180) },
	{ id = "Copywriter", name = "Copywriter", description = "Writes catchy slogans", baseCost = 300, income = 8, costGrowth = 1.15, max = 25, color = Color3.fromRGB(90, 160, 255) },
	{ id = "Designer", name = "Graphic Designer", description = "Makes ads look amazing", baseCost = 2500, income = 45, costGrowth = 1.15, max = 25, color = Color3.fromRGB(255, 110, 180) },
	{ id = "SocialManager", name = "Social Media Manager", description = "Grows followers daily", baseCost = 20000, income = 250, costGrowth = 1.15, max = 25, color = Color3.fromRGB(80, 220, 160) },
	{ id = "AccountExec", name = "Account Executive", description = "Lands big contracts", baseCost = 175000, income = 1500, costGrowth = 1.15, max = 25, color = Color3.fromRGB(255, 200, 60) },
	{ id = "CreativeDirector", name = "Creative Director", description = "Award-winning ideas", baseCost = 1500000, income = 9000, costGrowth = 1.15, max = 25, color = Color3.fromRGB(170, 100, 255) },
}

-- Ad channels multiply campaign rewards. The first one is free and always unlocked.
Config.Channels = {
	{ id = "Flyers", name = "Flyers", cost = 0, payMult = 1, repMult = 1, durationMult = 1 },
	{ id = "Social", name = "Social Media", cost = 500, payMult = 2.5, repMult = 2, durationMult = 1.2 },
	{ id = "Radio", name = "Radio", cost = 6000, payMult = 6, repMult = 3, durationMult = 1.5 },
	{ id = "Billboard", name = "Billboards", cost = 40000, payMult = 15, repMult = 5, durationMult = 2 },
	{ id = "TV", name = "TV Commercials", cost = 300000, payMult = 40, repMult = 8, durationMult = 2.5 },
	{ id = "Viral", name = "Viral Stunt", cost = 2500000, payMult = 120, repMult = 15, durationMult = 3 },
}

-- Clients unlock with reputation. Campaigns pay cash + reputation, then the client rests (cooldown).
Config.Clients = {
	{ id = "Bakery", name = "Corner Bakery", repRequired = 0, basePay = 20, baseRep = 2, duration = 8, cooldown = 4 },
	{ id = "Gym", name = "Neighborhood Gym", repRequired = 15, basePay = 70, baseRep = 3, duration = 12, cooldown = 6 },
	{ id = "PetSpa", name = "Pet Grooming Spa", repRequired = 50, basePay = 250, baseRep = 5, duration = 15, cooldown = 8 },
	{ id = "Sneakers", name = "Sneaker Startup", repRequired = 150, basePay = 900, baseRep = 8, duration = 20, cooldown = 10 },
	{ id = "Pizza", name = "Pizza Chain", repRequired = 400, basePay = 3500, baseRep = 12, duration = 25, cooldown = 12 },
	{ id = "App", name = "Mobile App Studio", repRequired = 1000, basePay = 14000, baseRep = 20, duration = 30, cooldown = 15 },
	{ id = "Energy", name = "Energy Drink Brand", repRequired = 2500, basePay = 60000, baseRep = 35, duration = 40, cooldown = 20 },
	{ id = "EV", name = "Electric Car Maker", repRequired = 7000, basePay = 250000, baseRep = 60, duration = 50, cooldown = 25 },
	{ id = "Movie", name = "Movie Studio", repRequired = 20000, basePay = 1100000, baseRep = 100, duration = 60, cooldown = 30 },
	{ id = "TechGiant", name = "Global Tech Giant", repRequired = 27000, basePay = 5500000, baseRep = 180, duration = 75, cooldown = 40 },
}

-- Office tiers: more simultaneous campaigns + an income multiplier. Tier 1 is the starting office.
Config.Office = {
	{ name = "Garage", cost = 0, slots = 1, incomeMult = 1, color = Color3.fromRGB(120, 110, 100) },
	{ name = "Small Office", cost = 1500, slots = 2, incomeMult = 1.1, color = Color3.fromRGB(150, 160, 170) },
	{ name = "Downtown Suite", cost = 30000, slots = 3, incomeMult = 1.25, color = Color3.fromRGB(90, 130, 190) },
	{ name = "Skyscraper Floor", cost = 500000, slots = 4, incomeMult = 1.5, color = Color3.fromRGB(60, 70, 90) },
	{ name = "HQ Tower", cost = 8000000, slots = 5, incomeMult = 2, color = Color3.fromRGB(230, 190, 80) },
}

-- Random events: each player gets one every few minutes. All of them are good news.
Config.Events = {
	firstDelay = 90, -- seconds after joining before the first event
	minInterval = 180, -- seconds between events (random in this range)
	maxInterval = 360,
	studioInterval = 25, -- when testing in Studio, events come this often
	list = {
		{ id = "Viral", name = "Gone Viral!", description = "Campaigns you launch now pay 3x", duration = 60, weight = 3, payMult = 3, color = Color3.fromRGB(255, 80, 120) },
		{ id = "Rush", name = "Rush Hour", description = "Campaigns you launch now finish 2x faster", duration = 60, weight = 3, durationMult = 0.5, color = Color3.fromRGB(80, 170, 255) },
		{ id = "Influencer", name = "Influencer Shoutout", description = "Staff income is doubled", duration = 45, weight = 3, incomeMult = 2, color = Color3.fromRGB(80, 210, 140) },
		{ id = "Briefcase", name = "Mystery Client", description = "A golden briefcase appeared at your agency. Grab it!", duration = 30, weight = 2, color = Color3.fromRGB(255, 190, 40) },
		{ id = "Award", name = "Ad Award Won!", description = "Instant reputation bonus", duration = 6, weight = 1, color = Color3.fromRGB(170, 110, 255) },
	},
}

-- Sounds. The defaults are classic sounds built into every Roblox client, reused at
-- different pitches. For better sounds, pick free ones in the Creator Store
-- (Toolbox > Audio) and paste "rbxassetid://<id>" here. A sound that fails to load is
-- simply skipped.
local PING = "rbxasset://sounds/electronicpingshort.wav"
local CLICK = "rbxasset://sounds/button.wav"
local SWOOSH = "rbxasset://sounds/swoosh.wav"
Config.Sounds = {
	click = { id = CLICK, volume = 0.4, pitch = 1.2 },
	purchase = { id = PING, volume = 0.6, pitch = 1.6 }, -- hired, unlocked, upgraded
	error = { id = PING, volume = 0.5, pitch = 0.5 },
	campaign = { id = PING, volume = 0.7, pitch = 1.25 }, -- campaign finished
	bigReward = { id = PING, volume = 0.8, pitch = 2 }, -- briefcase, daily, award
	event = { id = SWOOSH, volume = 0.8, pitch = 1 }, -- random event starts
	rebirth = { id = SWOOSH, volume = 1, pitch = 0.6 },
}

Config.Leaderboard = {
	storeName = "LifetimeEarnings_v1",
	size = 50, -- entries fetched and shown in the menu
	boardRows = 10, -- rows on the physical board in the world
	refreshInterval = 60, -- seconds between global refreshes
}

Config.Rebirth = {
	baseCost = 1000000000, -- cash needed for the first rebirth ($1B)
	costGrowth = 4, -- each rebirth costs this many times more
	bonusPerRebirth = 0.5, -- +50% to all earnings per rebirth
}

return Config
