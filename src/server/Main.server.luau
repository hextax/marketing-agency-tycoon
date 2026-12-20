-- Server entry point: player sessions, remotes, the income loop, and all purchases.
-- Every action is validated here; the client only asks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Format = require(Shared.Format)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)
local LeaderboardService = require(script.Parent.LeaderboardService)

-- Remotes ---------------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local StateEvent = Instance.new("RemoteEvent")
StateEvent.Name = "State"
StateEvent.Parent = remotes
local NotifyEvent = Instance.new("RemoteEvent")
NotifyEvent.Name = "Notify"
NotifyEvent.Parent = remotes
-- Tells the client to play a reward sound and show "+$X" popups.
local RewardEvent = Instance.new("RemoteEvent")
RewardEvent.Name = "Reward"
RewardEvent.Parent = remotes
local LeaderboardEvent = Instance.new("RemoteEvent")
LeaderboardEvent.Name = "Leaderboard"
LeaderboardEvent.Parent = remotes
local ActionFunction = Instance.new("RemoteFunction")
ActionFunction.Name = "Action"
ActionFunction.Parent = remotes
remotes.Parent = ReplicatedStorage

PlotService.init()
LeaderboardService.start(LeaderboardEvent)

-- Sessions (in-memory state that is not saved) --------------------------------
type Campaign = { clientId: string, channelId: string, startedAt: number, endsAt: number, pay: number, rep: number }
type EventState = { id: string, startedAt: number, endsAt: number, detail: string? }
type Session = {
	campaigns: { Campaign },
	cooldowns: { [string]: number },
	double: boolean,
	event: EventState?,
	nextEventAt: number,
}
local sessions: { [Player]: Session } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function activeEvent(s: Session): any
	return Economy.activeEvent(s.event, now())
end

local function eventInterval(): number
	if RunService:IsStudio() then
		return Config.Events.studioInterval
	end
	return math.random(Config.Events.minInterval, Config.Events.maxInterval)
end

local function addCash(data: any, amount: number)
	data.cash += amount
	data.totalEarned += amount
end

local function updateLeaderstats(player: Player, data: any)
	local stats = player:FindFirstChild("leaderstats")
	if stats then
		(stats:FindFirstChild("Cash") :: StringValue).Value = Format.money(data.cash);
		(stats:FindFirstChild("Rebirths") :: IntValue).Value = data.rebirths
	end
end

local function reward(player: Player, kind: string, cash: number, rep: number?)
	RewardEvent:FireClient(player, { kind = kind, cash = cash, rep = rep or 0 })
end

-- isTick marks the once-a-second update, so the client shows passive income once per tick.
local function pushState(player: Player, isTick: boolean?)
	local data = DataService.get(player)
	local s = sessions[player]
	if not data or not s then
		return
	end
	updateLeaderstats(player, data)
	StateEvent:FireClient(player, {
		data = data,
		campaigns = s.campaigns,
		cooldowns = s.cooldowns,
		double = s.double,
		event = s.event,
		income = Economy.incomePerSecond(data, s.double, activeEvent(s)),
		tick = isTick == true,
	})
end

-- Actions ---------------------------------------------------------------------
local Actions = {}

function Actions.BuyStaff(player: Player, data: any, _s: Session, staffId: any)
	local def = Economy.find(Config.Staff, staffId)
	if not def then
		return false, "Unknown staff"
	end
	local owned = data.staff[def.id] or 0
	if owned >= def.max then
		return false, "You have the maximum " .. def.name .. "s"
	end
	local cost = Economy.staffCost(def, owned)
	if data.cash < cost then
		return false, "Not enough cash"
	end
	data.cash -= cost
	data.staff[def.id] = owned + 1
	PlotService.refresh(player, data)
	return true, "Hired a " .. def.name .. "!"
end

function Actions.UnlockChannel(_player: Player, data: any, _s: Session, channelId: any)
	local channel = Economy.find(Config.Channels, channelId)
	if not channel then
		return false, "Unknown channel"
	end
	if data.channels[channel.id] then
		return false, "Already unlocked"
	end
	if data.cash < channel.cost then
		return false, "Not enough cash"
	end
	data.cash -= channel.cost
	data.channels[channel.id] = true
	return true, channel.name .. " unlocked!"
end

function Actions.UpgradeOffice(player: Player, data: any, _s: Session)
	local nextTier = Config.Office[data.officeTier + 1]
	if not nextTier then
		return false, "Your office is fully upgraded"
	end
	if data.cash < nextTier.cost then
		return false, "Not enough cash"
	end
	data.cash -= nextTier.cost
	data.officeTier += 1
	PlotService.refresh(player, data)
	return true, "Moved into the " .. nextTier.name .. "!"
end

function Actions.StartCampaign(_player: Player, data: any, s: Session, clientId: any, channelId: any)
	local client = Economy.find(Config.Clients, clientId)
	local channel = Economy.find(Config.Channels, channelId)
	if not client or not channel then
		return false, "Invalid campaign"
	end
	if data.reputation < client.repRequired then
		return false, "You need more reputation"
	end
	if not data.channels[channel.id] then
		return false, "That channel is locked"
	end
	if #s.campaigns >= Economy.office(data.officeTier).slots then
		return false, "All campaign slots busy. Upgrade your office!"
	end
	local t = now()
	if (s.cooldowns[client.id] or 0) > t then
		return false, client.name .. " needs a break"
	end
	for _, c in ipairs(s.campaigns) do
		if c.clientId == client.id then
			return false, "Already running for " .. client.name
		end
	end
	local event = activeEvent(s)
	local pay, rep = Economy.campaignReward(data, client, channel, s.double, event)
	table.insert(s.campaigns, {
		clientId = client.id,
		channelId = channel.id,
		startedAt = t,
		endsAt = t + Economy.campaignDuration(client, channel, event),
		pay = pay,
		rep = rep,
	})
	return true, nil
end

function Actions.Rebirth(player: Player, data: any, s: Session)
	local cost = Economy.rebirthCost(data.rebirths)
	if data.cash < cost then
		return false, "You need " .. Format.money(cost) .. " to rebirth"
	end
	data.rebirths += 1
	data.cash = Config.StartingCash
	data.reputation = 0
	data.staff = {}
	data.channels = { [Config.Channels[1].id] = true }
	data.officeTier = 1
	s.campaigns = {}
	s.cooldowns = {}
	PlotService.refresh(player, data)
	return true, ("Rebirth complete! Earnings are now x%.1f"):format(Economy.rebirthMultiplier(data.rebirths))
end

function Actions.ClaimDaily(player: Player, data: any, _s: Session)
	local t = now()
	local remaining = data.lastDaily + Config.DailyCooldown - t
	if remaining > 0 then
		return false, "Next daily reward in " .. Format.time(remaining)
	end
	local amount = Economy.dailyReward(data)
	addCash(data, amount)
	data.lastDaily = t
	reward(player, "daily", amount)
	return true, "Daily reward: +" .. Format.money(amount)
end

ActionFunction.OnServerInvoke = function(player: Player, name: any, ...: any)
	if type(name) ~= "string" then
		return false, nil
	end
	local handler = (Actions :: any)[name]
	local data = DataService.get(player)
	local s = sessions[player]
	if not handler or not data or not s then
		return false, "Still loading..."
	end
	local ok, success, message = pcall(handler, player, data, s, ...)
	if not ok then
		warn("[Action] " .. name .. " failed: " .. tostring(success))
		return false, "Something went wrong"
	end
	pushState(player)
	return success, message
end

-- Players ---------------------------------------------------------------------
local function onPlayerAdded(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local cash = Instance.new("StringValue")
	cash.Name = "Cash"
	cash.Parent = stats
	local rebirths = Instance.new("IntValue")
	rebirths.Name = "Rebirths"
	rebirths.Parent = stats
	stats.Parent = player

	local data = DataService.load(player)
	if not player.Parent then
		DataService.release(player) -- left while loading
		return
	end

	local s: Session = {
		campaigns = {},
		cooldowns = {},
		double = false,
		event = nil,
		nextEventAt = now() + (if RunService:IsStudio() then Config.Events.studioInterval else Config.Events.firstDelay),
	}
	local passId = Config.GamePasses.DoubleCash
	if passId ~= 0 then
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
		end)
		s.double = ok and owns == true
	end
	sessions[player] = s

	PlotService.assign(player)
	PlotService.refresh(player, data)

	local function onCharacter(character: Model)
		local root = character:WaitForChild("HumanoidRootPart", 10)
		local cf = PlotService.spawnCFrame(player)
		if root and cf then
			task.wait()
			character:PivotTo(cf)
		end
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end

	pushState(player)
end

local function onPlayerRemoving(player: Player)
	sessions[player] = nil
	PlotService.release(player)
	LeaderboardService.submit(player)
	DataService.release(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
	if purchased and passId == Config.GamePasses.DoubleCash and sessions[player] then
		sessions[player].double = true
		NotifyEvent:FireClient(player, "2x Cash activated! Thank you!", "good")
		pushState(player)
	end
end)

-- Random events ---------------------------------------------------------------
local function pickEvent(): any
	local total = 0
	for _, def in ipairs(Config.Events.list) do
		total += def.weight
	end
	local roll = math.random() * total
	for _, def in ipairs(Config.Events.list) do
		roll -= def.weight
		if roll <= 0 then
			return def
		end
	end
	return Config.Events.list[1]
end

local function startEvent(player: Player, data: any, s: Session)
	local def = pickEvent()
	local t = now()
	local eventState: EventState = { id = def.id, startedAt = t, endsAt = t + def.duration, detail = nil }

	if def.id == "Award" then
		local rep = Economy.awardReputation(data)
		data.reputation += rep
		reward(player, "award", 0, rep)
		eventState.detail = ("+%s reputation"):format(Format.number(rep))
	elseif def.id == "Briefcase" then
		local amount = Economy.briefcaseReward(data)
		eventState.detail = "Worth " .. Format.money(amount)
		local spawned = PlotService.spawnBriefcase(player, function()
			local current = DataService.get(player)
			if not current or sessions[player] ~= s then
				return
			end
			addCash(current, amount)
			s.event = nil -- hide the banner
			reward(player, "briefcase", amount)
			NotifyEvent:FireClient(player, "Mystery client signed! +" .. Format.money(amount), "good")
			pushState(player)
		end)
		if not spawned then
			return
		end
	end

	s.event = eventState -- the client shows a banner for it
end

local function updateEvents(player: Player, data: any, s: Session, t: number)
	if s.event and t >= s.event.endsAt then
		if s.event.id == "Briefcase" then
			PlotService.removeBriefcase(player)
		end
		s.event = nil
	end
	if not s.event and t >= s.nextEventAt then
		startEvent(player, data, s)
		s.nextEventAt = t + eventInterval() + (if s.event then s.event.endsAt - t else 0)
	end
end

-- Main loop: passive income + finishing campaigns ------------------------------
task.spawn(function()
	while true do
		task.wait(Config.IncomeTick)
		local t = now()
		for player, s in pairs(sessions) do
			local data = DataService.get(player)
			if data then
				updateEvents(player, data, s, t)
				local income = Economy.incomePerSecond(data, s.double, activeEvent(s)) * Config.IncomeTick
				if income > 0 then
					addCash(data, income)
				end
				for i = #s.campaigns, 1, -1 do
					local c = s.campaigns[i]
					if t >= c.endsAt then
						table.remove(s.campaigns, i)
						addCash(data, c.pay)
						data.reputation += c.rep
						local client = Economy.find(Config.Clients, c.clientId)
						s.cooldowns[c.clientId] = t + client.cooldown
						reward(player, "campaign", c.pay, c.rep)
						NotifyEvent:FireClient(
							player,
							("%s campaign done! +%s  +%d rep"):format(client.name, Format.money(c.pay), c.rep),
							"good"
						)
					end
				end
				pushState(player, true)
			end
		end
	end
end)

-- Saving ----------------------------------------------------------------------
task.spawn(function()
	while true do
		task.wait(Config.AutoSaveInterval)
		for _, player in ipairs(DataService.players()) do
			task.spawn(DataService.save, player)
		end
	end
end)

game:BindToClose(function()
	if RunService:IsStudio() then
		return
	end
	local pending = 0
	for _, player in ipairs(DataService.players()) do
		pending += 1
		task.spawn(function()
			DataService.save(player)
			pending -= 1
		end)
	end
	local deadline = os.clock() + 25
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end)
