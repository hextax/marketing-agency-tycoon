-- Global leaderboard of lifetime earnings (totalEarned never resets, even on rebirth).
-- Scores go to an OrderedDataStore shared by every server. Players in this server are
-- merged in live, so their own score moves right away. Without DataStore access
-- (Studio with API services off) it falls back to "this server only".

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local DataService = require(script.Parent.DataService)

local LeaderboardService = {}

export type Entry = { rank: number, userId: number, name: string, value: number }

local SETTINGS = Config.Leaderboard

local store: OrderedDataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(SETTINGS.storeName)
	end)
	if ok then
		store = result
	end
end

local entries: { Entry } = {}
local isGlobal = false
local lastGlobalScores: { [number]: number }? = nil
local nameCache: { [number]: string } = {}
local remote: RemoteEvent
local boardRows: { { frame: Frame, rank: TextLabel, name: TextLabel, value: TextLabel } } = {}
local boardStatus: TextLabel

-- OrderedDataStores only hold integers up to 2^53, but earnings can grow far past
-- that after rebirths. Store log10(value + 1) with 12 decimal places instead; the order
-- is the same and the value decodes with negligible error.
local SCALE = 1e12
local function encode(value: number): number
	return math.floor(math.log10(math.max(value, 0) + 1) * SCALE)
end
local function decode(stored: number): number
	return math.max(0, math.floor(10 ^ (stored / SCALE) - 1 + 0.5))
end

local function nameFor(userId: number): string
	local player = Players:GetPlayerByUserId(userId)
	if player then
		nameCache[userId] = player.DisplayName
		return player.DisplayName
	end
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok and name then name else "Player"
	nameCache[userId] = result
	return result
end

function LeaderboardService.submit(player: Player)
	local data = DataService.get(player)
	if not store or not data or player.UserId <= 0 then
		return
	end
	local ok, err = pcall(function()
		store:SetAsync(tostring(player.UserId), encode(data.totalEarned))
	end)
	if not ok then
		warn("[Leaderboard] Submit failed for " .. player.Name .. ": " .. tostring(err))
	end
end

local function fetchGlobal(): { [number]: number }?
	if not store then
		return nil
	end
	local ok, result = pcall(function()
		local pages = store:GetSortedAsync(false, SETTINGS.size)
		return pages:GetCurrentPage()
	end)
	if not ok then
		warn("[Leaderboard] Fetch failed: " .. tostring(result))
		return nil
	end
	local scores = {}
	for _, item in ipairs(result) do
		local userId = tonumber(item.key)
		if userId then
			scores[userId] = decode(item.value)
		end
	end
	return scores
end

-- Builds the ranked list from the global scores plus everyone in this server.
local function rebuild(globalScores: { [number]: number }?)
	local scores: { [number]: number } = {}
	if globalScores then
		for userId, value in pairs(globalScores) do
			scores[userId] = value
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local data = DataService.get(player)
		if data then
			scores[player.UserId] = math.max(scores[player.UserId] or 0, data.totalEarned)
		end
	end

	local list: { Entry } = {}
	for userId, value in pairs(scores) do
		table.insert(list, { rank = 0, userId = userId, name = nameFor(userId), value = value })
	end
	table.sort(list, function(a, b)
		return a.value > b.value
	end)
	while #list > SETTINGS.size do
		table.remove(list)
	end
	for i, entry in ipairs(list) do
		entry.rank = i
	end
	entries = list
end

local RANK_COLORS = {
	Color3.fromRGB(255, 200, 40),
	Color3.fromRGB(200, 205, 215),
	Color3.fromRGB(215, 140, 80),
}

local function updateBoard()
	for i, row in ipairs(boardRows) do
		local entry = entries[i]
		row.frame.Visible = entry ~= nil
		if entry then
			row.rank.Text = "#" .. entry.rank
			row.rank.TextColor3 = RANK_COLORS[entry.rank] or Color3.new(1, 1, 1)
			row.name.Text = entry.name
			row.value.Text = Format.money(entry.value)
		end
	end
	boardStatus.Text = if isGlobal then "All servers - updates every minute" else "This server only (no DataStore access)"
end

local function broadcast(target: Player?)
	local payload = { entries = entries, global = isGlobal }
	if target then
		remote:FireClient(target, payload)
	else
		remote:FireAllClients(payload)
	end
end

function LeaderboardService.refresh()
	local globalScores = fetchGlobal()
	isGlobal = globalScores ~= nil
	lastGlobalScores = globalScores
	rebuild(globalScores)
	updateBoard()
	broadcast()
end

local function buildBoard()
	-- Stands near the middle of the map, between plots 1 and 2, facing the center.
	local angle = math.rad(30)
	local position = Vector3.new(math.cos(angle) * 48, 0, math.sin(angle) * 48)
	local origin = CFrame.lookAt(position, Vector3.zero)

	local model = Instance.new("Model")
	model.Name = "GlobalLeaderboard"

	local board = Instance.new("Part")
	board.Name = "Board"
	board.Anchored = true
	board.Size = Vector3.new(20, 26, 1)
	board.CFrame = origin * CFrame.new(0, 16, 0)
	board.Color = Color3.fromRGB(24, 26, 34)
	board.Parent = model
	for _, x in ipairs({ -8, 8 }) do
		local post = Instance.new("Part")
		post.Anchored = true
		post.Size = Vector3.new(1.2, 3, 1.2)
		post.CFrame = origin * CFrame.new(x, 1.5, 0)
		post.Color = Color3.fromRGB(24, 26, 34)
		post.Parent = model
	end

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Parent = board

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = gui
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 20)
	padding.PaddingLeft = UDim.new(0, 20)
	padding.PaddingRight = UDim.new(0, 20)
	padding.Parent = gui

	local function text(props: { [string]: any }): TextLabel
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBold
		l.TextScaled = true
		l.TextColor3 = Color3.new(1, 1, 1)
		for k, v in pairs(props) do
			(l :: any)[k] = v
		end
		return l
	end

	text({ Size = UDim2.new(1, 0, 0, 70), Text = "TOP AGENCIES", Font = Enum.Font.GothamBlack, TextColor3 = Color3.fromRGB(255, 170, 40), LayoutOrder = 1, Parent = gui })
	text({ Size = UDim2.new(1, 0, 0, 30), Text = "Lifetime earnings", TextColor3 = Color3.fromRGB(170, 175, 190), LayoutOrder = 2, Parent = gui })
	boardStatus = text({ Size = UDim2.new(1, 0, 0, 22), Text = "", Font = Enum.Font.Gotham, TextColor3 = Color3.fromRGB(120, 125, 140), LayoutOrder = 999, Parent = gui })

	for i = 1, SETTINGS.boardRows do
		local frame = Instance.new("Frame")
		frame.Size = UDim2.new(1, 0, 0, 48)
		frame.BackgroundColor3 = if i % 2 == 0 then Color3.fromRGB(36, 39, 50) else Color3.fromRGB(44, 48, 62)
		frame.LayoutOrder = 10 + i
		frame.Visible = false
		frame.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = frame
		local rank = text({ Size = UDim2.new(0.15, 0, 0.7, 0), Position = UDim2.new(0.02, 0, 0.15, 0), Parent = frame })
		local name = text({ Size = UDim2.new(0.5, 0, 0.6, 0), Position = UDim2.new(0.19, 0, 0.2, 0), TextXAlignment = Enum.TextXAlignment.Left, Parent = frame })
		local value = text({ Size = UDim2.new(0.3, 0, 0.6, 0), Position = UDim2.new(0.68, 0, 0.2, 0), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = Color3.fromRGB(70, 200, 110), Parent = frame })
		table.insert(boardRows, { frame = frame, rank = rank, name = name, value = value })
	end

	model.Parent = workspace
end

function LeaderboardService.start(leaderboardEvent: RemoteEvent)
	remote = leaderboardEvent
	buildBoard()

	Players.PlayerAdded:Connect(function(player)
		-- Send the latest list as soon as the newcomer's data has loaded.
		task.delay(5, function()
			if player.Parent then
				rebuild(lastGlobalScores) -- reuse the last global fetch, merge in live players
				updateBoard()
				broadcast(player)
			end
		end)
	end)

	task.spawn(function()
		task.wait(3)
		while true do
			for _, player in ipairs(Players:GetPlayers()) do
				task.spawn(LeaderboardService.submit, player)
			end
			task.wait(2)
			LeaderboardService.refresh()
			task.wait(SETTINGS.refreshInterval)
		end
	end)
end

return LeaderboardService
