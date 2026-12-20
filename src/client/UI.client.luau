-- All player-facing UI, built from code. Shows stats, shop tabs, active campaigns and toasts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
local MarketplaceService = game:GetService("MarketplaceService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Economy = require(Shared:WaitForChild("Economy"))
local Format = require(Shared:WaitForChild("Format"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StateEvent = Remotes:WaitForChild("State") :: RemoteEvent
local NotifyEvent = Remotes:WaitForChild("Notify") :: RemoteEvent
local Action = Remotes:WaitForChild("Action") :: RemoteFunction
local LeaderboardEvent = Remotes:WaitForChild("Leaderboard") :: RemoteEvent
local RewardEvent = Remotes:WaitForChild("Reward") :: RemoteEvent

local player = Players.LocalPlayer

local COLORS = {
	bg = Color3.fromRGB(24, 26, 34),
	panel = Color3.fromRGB(32, 35, 46),
	row = Color3.fromRGB(44, 48, 62),
	accent = Color3.fromRGB(255, 160, 30),
	good = Color3.fromRGB(70, 200, 110),
	bad = Color3.fromRGB(230, 80, 80),
	blue = Color3.fromRGB(80, 150, 255),
	purple = Color3.fromRGB(160, 100, 255),
	disabled = Color3.fromRGB(80, 84, 96),
	text = Color3.fromRGB(255, 255, 255),
	muted = Color3.fromRGB(170, 175, 190),
}

local state: any = nil
local leaderboard: any = nil -- { entries = { {rank, userId, name, value} }, global = bool }
local selectedChannel = Config.Channels[1].id
local currentTab: string? = nil
local rowUpdaters: { (any) -> () } = {}

-- Sounds ----------------------------------------------------------------------
local soundOn = true
local soundTemplates: { [string]: Sound } = {}
for name, def in pairs(Config.Sounds) do
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = def.id
	sound.Volume = def.volume
	sound.PlaybackSpeed = def.pitch
	soundTemplates[name] = sound
end
task.spawn(function()
	local list = {}
	for _, sound in pairs(soundTemplates) do
		table.insert(list, sound)
	end
	pcall(function()
		ContentProvider:PreloadAsync(list)
	end)
end)

local function play(name: string)
	local template = soundTemplates[name]
	if not soundOn or not template or template.Volume <= 0 then
		return
	end
	-- A fresh copy per play, so quick repeats overlap instead of cutting each other off.
	local sound = template:Clone()
	sound.Parent = SoundService
	sound:Play()
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	task.delay(5, function()
		sound:Destroy()
	end)
end

-- Helpers ---------------------------------------------------------------------
local function make(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	local parent = nil
	for k, v in pairs(props or {}) do
		if k == "Parent" then
			parent = v
		else
			(inst :: any)[k] = v
		end
	end
	for _, child in ipairs(children or {}) do
		child.Parent = inst
	end
	inst.Parent = parent
	return inst
end

local function corner(radius: number?): UICorner
	return make("UICorner", { CornerRadius = UDim.new(0, radius or 8) })
end

local function padding(px: number): UIPadding
	return make("UIPadding", {
		PaddingTop = UDim.new(0, px),
		PaddingBottom = UDim.new(0, px),
		PaddingLeft = UDim.new(0, px),
		PaddingRight = UDim.new(0, px),
	})
end

local function label(props: { [string]: any }): TextLabel
	local base = {
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextColor3 = COLORS.text,
		TextSize = 16,
	}
	for k, v in pairs(props) do
		base[k] = v
	end
	return make("TextLabel", base)
end

local function button(text: string, color: Color3, onClick: () -> ()): TextButton
	local b = make("TextButton", {
		Text = text,
		BackgroundColor3 = color,
		TextColor3 = COLORS.text,
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		AutoButtonColor = true,
		Size = UDim2.new(0, 120, 0, 40),
	}, { corner(8) })
	b.Activated:Connect(function()
		play("click")
		onClick()
	end)
	return b
end

local function setButton(b: TextButton, text: string, enabled: boolean, color: Color3?)
	b.Text = text
	b.AutoButtonColor = enabled
	b.BackgroundColor3 = if enabled then (color or COLORS.accent) else COLORS.disabled
end

-- Root GUI --------------------------------------------------------------------
local gui = make("ScreenGui", {
	Name = "TycoonUI",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = player:WaitForChild("PlayerGui"),
})

-- Shrink everything on small (phone) screens.
local uiScale = make("UIScale", { Parent = gui })
local function rescale()
	local camera = workspace.CurrentCamera
	if camera then
		uiScale.Scale = math.clamp(camera.ViewportSize.Y / 720, 0.55, 1)
	end
end
rescale()
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(rescale)
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
end

-- Toasts ----------------------------------------------------------------------
local toastHolder = make("Frame", {
	Size = UDim2.new(0, 420, 0, 200),
	Position = UDim2.new(0.5, 0, 0, 140),
	AnchorPoint = Vector2.new(0.5, 0),
	BackgroundTransparency = 1,
	Parent = gui,
}, {
	make("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center }),
})

local function toast(message: string, color: Color3?)
	local t = label({
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 0.1,
		BackgroundColor3 = color or COLORS.blue,
		Text = message,
		TextWrapped = true,
		Parent = toastHolder,
	})
	corner(8).Parent = t
	task.delay(3, function()
		local tween = TweenService:Create(t, TweenInfo.new(0.4), { BackgroundTransparency = 1, TextTransparency = 1 })
		tween:Play()
		tween.Completed:Wait()
		t:Destroy()
	end)
	local items = toastHolder:GetChildren()
	if #items > 5 then -- layout + 4 toasts
		for _, child in ipairs(items) do
			if child:IsA("TextLabel") then
				child:Destroy()
				break
			end
		end
	end
end

local busy = false
local function doAction(name: string, ...: any)
	if busy then
		return
	end
	busy = true
	local ok, success, message = pcall(Action.InvokeServer, Action, name, ...)
	busy = false
	if not ok then
		play("error")
		toast("Connection problem, try again", COLORS.bad)
		return
	end
	if not success then
		play("error")
	elseif name == "Rebirth" then
		play("rebirth")
	elseif name ~= "StartCampaign" and name ~= "ClaimDaily" then
		play("purchase") -- daily plays its reward sound instead
	end
	if message then
		toast(message, if success then COLORS.good else COLORS.bad)
	end
end

-- Top bar ---------------------------------------------------------------------
local topBar = make("Frame", {
	Size = UDim2.new(0, 640, 0, 48),
	Position = UDim2.new(0.5, 0, 0, 8),
	AnchorPoint = Vector2.new(0.5, 0),
	BackgroundColor3 = COLORS.bg,
	BackgroundTransparency = 0.1,
	Parent = gui,
}, {
	corner(12),
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 6),
	}),
})

local function stat(color: Color3, width: number): TextLabel
	return label({ Size = UDim2.new(0, width, 1, -8), TextColor3 = color, TextSize = 19, Text = "", Parent = topBar })
end
local cashLabel = stat(COLORS.good, 170)
local cashScale = make("UIScale", { Parent = cashLabel })
local displayedCash = 0 -- counts up smoothly toward the real amount
local incomeLabel = stat(COLORS.accent, 150)
local repLabel = stat(COLORS.blue, 150)
local multLabel = stat(COLORS.purple, 140)

-- Event banner ----------------------------------------------------------------
local banner = make("Frame", {
	Size = UDim2.new(0, 460, 0, 70),
	Position = UDim2.new(0.5, 0, 0, 64),
	AnchorPoint = Vector2.new(0.5, 0),
	BackgroundColor3 = COLORS.bg,
	Visible = false,
	Parent = gui,
}, { corner(12) })
local bannerStroke = make("UIStroke", { Thickness = 3, Parent = banner })
local bannerScale = make("UIScale", { Parent = banner })
local bannerTitle = label({
	Size = UDim2.new(1, -90, 0, 28),
	Position = UDim2.new(0, 14, 0, 6),
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.GothamBlack,
	TextSize = 24,
	Parent = banner,
})
local bannerText = label({
	Size = UDim2.new(1, -28, 0, 18),
	Position = UDim2.new(0, 14, 0, 34),
	TextXAlignment = Enum.TextXAlignment.Left,
	Font = Enum.Font.Gotham,
	TextSize = 15,
	TextColor3 = COLORS.muted,
	Parent = banner,
})
local bannerTime = label({
	Size = UDim2.new(0, 70, 0, 28),
	Position = UDim2.new(1, -14, 0, 6),
	AnchorPoint = Vector2.new(1, 0),
	TextXAlignment = Enum.TextXAlignment.Right,
	TextSize = 20,
	Parent = banner,
})
local bannerTrack = make("Frame", {
	Size = UDim2.new(1, -28, 0, 6),
	Position = UDim2.new(0, 14, 1, -12),
	BackgroundColor3 = COLORS.row,
	Parent = banner,
}, { corner(3) })
local bannerBar = make("Frame", { Size = UDim2.fromScale(1, 1), Parent = bannerTrack }, { corner(3) })
local shownEventKey: string? = nil

local function updateBanner(st: any)
	local ev = st and st.event
	local def = ev and Economy.activeEvent(ev, workspace:GetServerTimeNow())
	if not def then
		banner.Visible = false
		shownEventKey = nil
		return
	end
	local key = ev.id .. tostring(ev.startedAt)
	if key ~= shownEventKey then
		shownEventKey = key
		bannerTitle.Text = def.name
		bannerText.Text = if ev.detail then def.description .. "  (" .. ev.detail .. ")" else def.description
		bannerTitle.TextColor3 = def.color
		bannerStroke.Color = def.color
		bannerBar.BackgroundColor3 = def.color
		banner.Visible = true
		play("event")
		bannerScale.Scale = 0.6
		TweenService:Create(bannerScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end

-- Main panel ------------------------------------------------------------------
local panel = make("Frame", {
	Size = UDim2.new(0, 500, 0, 440),
	Position = UDim2.new(0.5, 40, 0.5, 20),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = COLORS.panel,
	Visible = false,
	Parent = gui,
}, { corner(14) })

local panelTitle = label({
	Size = UDim2.new(1, -70, 0, 44),
	Position = UDim2.new(0, 16, 0, 6),
	TextXAlignment = Enum.TextXAlignment.Left,
	TextSize = 24,
	Font = Enum.Font.GothamBlack,
	Parent = panel,
})

local closeButton = button("X", COLORS.bad, function() end)
closeButton.Size = UDim2.new(0, 36, 0, 36)
closeButton.Position = UDim2.new(1, -12, 0, 10)
closeButton.AnchorPoint = Vector2.new(1, 0)
closeButton.Parent = panel

local list = make("ScrollingFrame", {
	Size = UDim2.new(1, -16, 1, -64),
	Position = UDim2.new(0, 8, 0, 56),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	Parent = panel,
}, {
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	padding(4),
})

local function makeRow(height: number?): Frame
	return make("Frame", {
		Size = UDim2.new(1, -8, 0, height or 66),
		BackgroundColor3 = COLORS.row,
		Parent = list,
	}, { corner(10) })
end

local function rowText(row: Frame): (TextLabel, TextLabel)
	local title = label({
		Position = UDim2.new(0, 12, 0, 8),
		Size = UDim2.new(1, -160, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextSize = 17,
		Parent = row,
	})
	local sub = label({
		Position = UDim2.new(0, 12, 0, 31),
		Size = UDim2.new(1, -160, 1, -36),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Font = Enum.Font.Gotham,
		TextSize = 14,
		TextColor3 = COLORS.muted,
		Parent = row,
	})
	return title, sub
end

local function rowButton(row: Frame, onClick: () -> ()): TextButton
	local b = button("", COLORS.accent, onClick)
	b.Size = UDim2.new(0, 135, 0, 42)
	b.Position = UDim2.new(1, -12, 0.5, 0)
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Parent = row
	return b
end

-- Tabs ------------------------------------------------------------------------
local tabs: { [string]: () -> () } = {}
local refreshRows: () -> ()

tabs.Staff = function()
	for _, def in ipairs(Config.Staff) do
		local row = makeRow()
		local title, sub = rowText(row)
		local b = rowButton(row, function()
			doAction("BuyStaff", def.id)
		end)
		table.insert(rowUpdaters, function(st)
			local owned = st.data.staff[def.id] or 0
			title.Text = ("%s  x%d"):format(def.name, owned)
			sub.Text = ("+%s/s each - %s"):format(Format.money(def.income), def.description)
			if owned >= def.max then
				setButton(b, "MAXED", false)
			else
				local cost = Economy.staffCost(def, owned)
				setButton(b, "Hire " .. Format.money(cost), st.data.cash >= cost)
			end
		end)
	end
end

tabs.Clients = function()
	-- Channel picker
	local picker = make("Frame", {
		Size = UDim2.new(1, -8, 0, 96),
		BackgroundColor3 = COLORS.bg,
		LayoutOrder = -1,
		Parent = list,
	}, {
		corner(10),
		padding(8),
		make("UIGridLayout", { CellSize = UDim2.new(0.333, -6, 0, 34), CellPadding = UDim2.new(0, 6, 0, 6) }),
	})
	for _, channel in ipairs(Config.Channels) do
		local b = button(channel.name, COLORS.row, function()
			if state and state.data.channels[channel.id] then
				selectedChannel = channel.id
				refreshRows()
			else
				toast("Unlock " .. channel.name .. " in the Channels tab", COLORS.bad)
			end
		end)
		b.TextSize = 14
		b.Parent = picker
		table.insert(rowUpdaters, function(st)
			if not st.data.channels[channel.id] then
				setButton(b, "Locked: " .. channel.name, false)
			elseif selectedChannel == channel.id then
				setButton(b, "> " .. channel.name, true, COLORS.accent)
			else
				setButton(b, channel.name, true, COLORS.row)
			end
		end)
	end

	for _, client in ipairs(Config.Clients) do
		local row = makeRow()
		local title, sub = rowText(row)
		title.Text = client.name
		local b = rowButton(row, function()
			doAction("StartCampaign", client.id, selectedChannel)
		end)
		table.insert(rowUpdaters, function(st)
			local channel = Economy.find(Config.Channels, selectedChannel)
			local event = Economy.activeEvent(st.event, workspace:GetServerTimeNow())
			if st.data.reputation < client.repRequired then
				sub.Text = ("Needs %s reputation"):format(Format.number(client.repRequired))
				setButton(b, "Locked", false)
				return
			end
			local pay, rep = Economy.campaignReward(st.data, client, channel, st.double, event)
			local tag = ""
			if event and event.payMult then
				tag = ("  [%dx PAY]"):format(event.payMult)
			elseif event and event.durationMult then
				tag = "  [FAST]"
			end
			sub.Text = ("Pays %s  +%d rep  (%s) via %s%s"):format(
				Format.money(pay),
				rep,
				Format.time(Economy.campaignDuration(client, channel, event)),
				channel.name,
				tag
			)
			local running = false
			for _, c in ipairs(st.campaigns) do
				if c.clientId == client.id then
					running = true
				end
			end
			local cooldown = (st.cooldowns[client.id] or 0) - workspace:GetServerTimeNow()
			if running then
				setButton(b, "Running...", false)
			elseif cooldown > 0 then
				setButton(b, "Rest " .. Format.time(cooldown), false)
			else
				local full = #st.campaigns >= Economy.office(st.data.officeTier).slots
				setButton(b, if full then "Slots full" else "Launch", not full, COLORS.good)
			end
		end)
	end
end

tabs.Channels = function()
	for _, channel in ipairs(Config.Channels) do
		local row = makeRow()
		local title, sub = rowText(row)
		title.Text = channel.name
		sub.Text = ("x%s pay  x%s rep  x%s time"):format(
			tostring(channel.payMult),
			tostring(channel.repMult),
			tostring(channel.durationMult)
		)
		local b = rowButton(row, function()
			doAction("UnlockChannel", channel.id)
		end)
		table.insert(rowUpdaters, function(st)
			if st.data.channels[channel.id] then
				setButton(b, "Unlocked", false)
				b.BackgroundColor3 = COLORS.good
			else
				setButton(b, "Unlock " .. Format.money(channel.cost), st.data.cash >= channel.cost)
			end
		end)
	end
end

tabs.Office = function()
	for tier, office in ipairs(Config.Office) do
		local row = makeRow()
		local title, sub = rowText(row)
		title.Text = office.name
		sub.Text = ("%d campaign slot%s  x%s staff income"):format(
			office.slots,
			if office.slots == 1 then "" else "s",
			tostring(office.incomeMult)
		)
		local b = rowButton(row, function()
			doAction("UpgradeOffice")
		end)
		table.insert(rowUpdaters, function(st)
			local current = st.data.officeTier
			if tier <= current then
				setButton(b, if tier == current then "Current" else "Owned", false)
				b.BackgroundColor3 = COLORS.good
			elseif tier == current + 1 then
				setButton(b, "Move " .. Format.money(office.cost), st.data.cash >= office.cost)
			else
				setButton(b, "Locked", false)
			end
		end)
	end
end

tabs.Rebirth = function()
	local row = makeRow(170)
	local title, sub = rowText(row)
	sub.Size = UDim2.new(1, -24, 0, 80)
	title.Size = UDim2.new(1, -24, 0, 22)
	local b = button("Rebirth", COLORS.purple, function()
		doAction("Rebirth")
	end)
	b.Size = UDim2.new(1, -24, 0, 44)
	b.Position = UDim2.new(0, 12, 1, -54)
	b.Parent = row
	table.insert(rowUpdaters, function(st)
		local d = st.data
		local cost = Economy.rebirthCost(d.rebirths)
		title.Text = ("Rebirths: %d  (earnings x%.1f)"):format(d.rebirths, Economy.rebirthMultiplier(d.rebirths))
		sub.Text = ("Sell your agency to a big company and start over with a permanent x%.1f boost to all earnings.\n"
			.. "Resets cash, staff, channels, office and reputation.\nCost: %s"):format(
			Economy.rebirthMultiplier(d.rebirths + 1),
			Format.money(cost)
		)
		setButton(b, if d.cash >= cost then "Rebirth now!" else "Need " .. Format.money(cost), d.cash >= cost, COLORS.purple)
	end)
end

tabs.Leaderboard = function()
	local info = makeRow(44)
	info.BackgroundColor3 = COLORS.bg
	info.LayoutOrder = -1
	local infoText = label({
		Size = UDim2.new(1, -24, 1, 0),
		Position = UDim2.new(0, 12, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.Gotham,
		TextSize = 14,
		TextColor3 = COLORS.muted,
		TextWrapped = true,
		Parent = info,
	})
	if not leaderboard then
		infoText.Text = "Loading the leaderboard..."
		return
	end
	infoText.Text = if leaderboard.global
		then "Lifetime earnings across all servers. Rebirths don't reset it."
		else "Showing this server only (DataStores unavailable)."

	local rankColors = { Color3.fromRGB(255, 200, 40), Color3.fromRGB(200, 205, 215), Color3.fromRGB(215, 140, 80) }
	local foundSelf = false
	for _, entry in ipairs(leaderboard.entries) do
		local isSelf = entry.userId == player.UserId
		foundSelf = foundSelf or isSelf
		local row = makeRow(42)
		row.LayoutOrder = entry.rank
		if isSelf then
			row.BackgroundColor3 = Color3.fromRGB(70, 60, 30)
			make("UIStroke", { Color = COLORS.accent, Thickness = 2, Parent = row })
		end
		label({
			Size = UDim2.new(0, 50, 1, 0),
			Position = UDim2.new(0, 10, 0, 0),
			Text = "#" .. entry.rank,
			TextSize = 18,
			TextColor3 = rankColors[entry.rank] or COLORS.text,
			Parent = row,
		})
		label({
			Size = UDim2.new(1, -220, 1, 0),
			Position = UDim2.new(0, 66, 0, 0),
			Text = entry.name .. (if isSelf then "  (you)" else ""),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
		label({
			Size = UDim2.new(0, 140, 1, 0),
			Position = UDim2.new(1, -12, 0, 0),
			AnchorPoint = Vector2.new(1, 0),
			Text = Format.money(entry.value),
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = COLORS.good,
			Parent = row,
		})
	end

	-- Not in the top list yet: show the player's own total at the bottom.
	if not foundSelf then
		local row = makeRow(42)
		row.LayoutOrder = 100000
		row.BackgroundColor3 = Color3.fromRGB(70, 60, 30)
		local text = label({
			Size = UDim2.new(1, -24, 1, 0),
			Position = UDim2.new(0, 12, 0, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = row,
		})
		table.insert(rowUpdaters, function(st)
			text.Text = ("You: %s lifetime - keep going to make the top %d!"):format(
				Format.money(st.data.totalEarned),
				#leaderboard.entries
			)
		end)
	end
end

refreshRows = function()
	if state then
		for _, update in ipairs(rowUpdaters) do
			update(state)
		end
	end
end

local function closePanel()
	currentTab = nil
	panel.Visible = false
end
closeButton.Activated:Connect(closePanel)

local TAB_TITLES = {
	Staff = "Hire Staff",
	Clients = "Clients & Campaigns",
	Channels = "Ad Channels",
	Office = "Office Upgrades",
	Rebirth = "Rebirth",
	Leaderboard = "Top Agencies",
}

local function renderTab(name: string)
	currentTab = name
	panelTitle.Text = TAB_TITLES[name]
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	rowUpdaters = {}
	tabs[name]()
	panel.Visible = true
	refreshRows()
end

local function openTab(name: string)
	if currentTab == name then
		closePanel()
		return
	end
	renderTab(name)
	list.CanvasPosition = Vector2.zero
end

-- Sidebar ---------------------------------------------------------------------
local sidebar = make("Frame", {
	Size = UDim2.new(0, 150, 0, 540),
	Position = UDim2.new(0, 12, 0.5, 0),
	AnchorPoint = Vector2.new(0, 0.5),
	BackgroundTransparency = 1,
	Parent = gui,
}, {
	make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
})

local function sideButton(text: string, color: Color3, onClick: () -> ()): TextButton
	local b = button(text, color, onClick)
	b.Size = UDim2.new(1, 0, 0, 46)
	b.TextSize = 17
	b.Parent = sidebar
	return b
end

sideButton("Clients", COLORS.good, function()
	openTab("Clients")
end)
sideButton("Staff", COLORS.blue, function()
	openTab("Staff")
end)
sideButton("Channels", COLORS.accent, function()
	openTab("Channels")
end)
sideButton("Office", Color3.fromRGB(90, 110, 140), function()
	openTab("Office")
end)
sideButton("Rebirth", COLORS.purple, function()
	openTab("Rebirth")
end)
sideButton("Top Agencies", Color3.fromRGB(40, 170, 190), function()
	openTab("Leaderboard")
end)
local dailyButton = sideButton("Daily Reward", Color3.fromRGB(230, 90, 150), function()
	doAction("ClaimDaily")
end)
local doubleButton = sideButton("2x Cash", Color3.fromRGB(240, 200, 40), function()
	local passId = Config.GamePasses.DoubleCash
	if passId == 0 then
		toast("Game pass not set up yet (Config.GamePasses)", COLORS.bad)
	elseif not (state and state.double) then
		MarketplaceService:PromptGamePassPurchase(player, passId)
	end
end)
doubleButton.TextColor3 = Color3.fromRGB(40, 30, 0)
local soundButton: TextButton
soundButton = sideButton("Sound: On", Color3.fromRGB(70, 75, 90), function()
	soundOn = not soundOn
	soundButton.Text = if soundOn then "Sound: On" else "Sound: Off"
end)

-- Campaign tracker ------------------------------------------------------------
local tracker = make("Frame", {
	Size = UDim2.new(0, 280, 0, 300),
	Position = UDim2.new(1, -12, 1, -12),
	AnchorPoint = Vector2.new(1, 1),
	BackgroundTransparency = 1,
	Parent = gui,
}, {
	make("UIListLayout", {
		Padding = UDim.new(0, 6),
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})
local trackerTitle = label({
	Size = UDim2.new(1, 0, 0, 24),
	TextXAlignment = Enum.TextXAlignment.Right,
	TextStrokeTransparency = 0.5,
	LayoutOrder = -1,
	Parent = tracker,
})

type Entry = { frame: Frame, bar: Frame, time: TextLabel, startedAt: number, endsAt: number }
local entries: { Entry } = {}

local function rebuildTracker(st: any)
	for _, e in ipairs(entries) do
		e.frame:Destroy()
	end
	entries = {}
	for i, c in ipairs(st.campaigns) do
		local client = Economy.find(Config.Clients, c.clientId)
		local channel = Economy.find(Config.Channels, c.channelId)
		local frame = make("Frame", {
			Size = UDim2.new(1, 0, 0, 52),
			BackgroundColor3 = COLORS.bg,
			BackgroundTransparency = 0.1,
			LayoutOrder = i,
			Parent = tracker,
		}, { corner(8) })
		label({
			Size = UDim2.new(1, -16, 0, 20),
			Position = UDim2.new(0, 8, 0, 4),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextSize = 14,
			Text = ("%s (%s)  %s"):format(client.name, channel.name, Format.money(c.pay)),
			Parent = frame,
		})
		local track = make("Frame", {
			Size = UDim2.new(1, -70, 0, 12),
			Position = UDim2.new(0, 8, 0, 30),
			BackgroundColor3 = COLORS.row,
			Parent = frame,
		}, { corner(6) })
		local bar = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = COLORS.good, Parent = track }, { corner(6) })
		local time = label({
			Size = UDim2.new(0, 56, 0, 20),
			Position = UDim2.new(1, -8, 0, 26),
			AnchorPoint = Vector2.new(1, 0),
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = frame,
		})
		table.insert(entries, { frame = frame, bar = bar, time = time, startedAt = c.startedAt, endsAt = c.endsAt })
	end
	trackerTitle.Text = ("Campaigns %d/%d"):format(#st.campaigns, Economy.office(st.data.officeTier).slots)
end

-- Cash popups -----------------------------------------------------------------
-- Small "+$X" under the cash counter (passive income, and rewards in big gold text).
local function hudPopup(text: string, color: Color3, big: boolean)
	local popup = label({
		Size = UDim2.new(1, 40, 0, if big then 30 else 20),
		Position = UDim2.new(0.5, math.random(-12, 12), 1, 4),
		AnchorPoint = Vector2.new(0.5, 0),
		Text = text,
		TextSize = if big then 24 else 15,
		Font = if big then Enum.Font.GothamBlack else Enum.Font.GothamBold,
		TextColor3 = color,
		TextStrokeTransparency = 0.4,
		ZIndex = 5,
		Parent = cashLabel,
	})
	local duration = if big then 1.6 else 0.9
	TweenService:Create(popup, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = popup.Position + UDim2.fromOffset(0, if big then 46 else 26),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	task.delay(duration, function()
		popup:Destroy()
	end)
end

-- Big "+$X" floating up from the player's character, seen only by that player.
local function worldPopup(text: string, color: Color3)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local billboard = make("BillboardGui", {
		Adornee = root,
		Size = UDim2.fromOffset(260, 56),
		StudsOffset = Vector3.new(math.random(-10, 10) / 10, 3, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local text_ = label({
		Size = UDim2.fromScale(1, 1),
		Text = text,
		TextScaled = true,
		Font = Enum.Font.GothamBlack,
		TextColor3 = color,
		TextStrokeTransparency = 0,
		Parent = billboard,
	})
	local scale = make("UIScale", { Scale = 0.4, Parent = text_ })
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(billboard, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffset = billboard.StudsOffset + Vector3.new(0, 4, 0),
	}):Play()
	TweenService:Create(text_, TweenInfo.new(0.6, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 1), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	task.delay(1.7, function()
		billboard:Destroy()
	end)
end

local function bumpCash()
	cashScale.Scale = 1.3
	TweenService:Create(cashScale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

RewardEvent.OnClientEvent:Connect(function(r)
	play(if r.kind == "campaign" then "campaign" else "bigReward")
	local gold = Color3.fromRGB(255, 210, 60)
	if r.cash > 0 then
		local text = "+" .. Format.money(r.cash)
		hudPopup(text, gold, true)
		worldPopup(text, if r.kind == "campaign" then COLORS.good else gold)
		bumpCash()
	end
	if r.rep > 0 then
		task.delay(if r.cash > 0 then 0.2 else 0, function()
			worldPopup("+" .. Format.number(r.rep) .. " rep", COLORS.blue)
		end)
	end
end)

RunService.RenderStepped:Connect(function(dt: number)
	local t = workspace:GetServerTimeNow()
	if state then
		local target = state.data.cash
		if target < displayedCash or target - displayedCash < 1 then
			displayedCash = target -- spending snaps down instantly
		else
			displayedCash += (target - displayedCash) * math.min(1, dt * 8)
		end
		cashLabel.Text = Format.money(displayedCash)
	end
	updateBanner(state)
	if banner.Visible and state and state.event then
		local ev = state.event
		bannerBar.Size = UDim2.fromScale(math.clamp((ev.endsAt - t) / math.max(ev.endsAt - ev.startedAt, 0.01), 0, 1), 1)
		bannerTime.Text = Format.time(ev.endsAt - t)
	end
	for _, e in ipairs(entries) do
		local alpha = math.clamp((t - e.startedAt) / math.max(e.endsAt - e.startedAt, 0.01), 0, 1)
		e.bar.Size = UDim2.fromScale(alpha, 1)
		e.time.Text = Format.time(e.endsAt - t)
	end
end)

-- State updates ---------------------------------------------------------------
StateEvent.OnClientEvent:Connect(function(st)
	state = st
	local d = st.data
	if st.tick and st.income >= 1 then
		hudPopup("+" .. Format.money(st.income * Config.IncomeTick), Color3.fromRGB(150, 230, 170), false)
	end
	incomeLabel.Text = Format.money(st.income) .. "/s"
	repLabel.Text = Format.number(d.reputation) .. " rep"
	multLabel.Text = ("x%.1f boost"):format(Economy.rebirthMultiplier(d.rebirths) * (if st.double then 2 else 1))

	local remaining = d.lastDaily + Config.DailyCooldown - workspace:GetServerTimeNow()
	dailyButton.Text = if remaining > 0 then "Daily: " .. Format.time(remaining) else "Daily Reward!"
	doubleButton.Text = if st.double then "2x Cash: ON" else "2x Cash"

	-- If the selected channel got reset (rebirth), fall back to the free one.
	if not d.channels[selectedChannel] then
		selectedChannel = Config.Channels[1].id
	end

	rebuildTracker(st)
	refreshRows()
end)

LeaderboardEvent.OnClientEvent:Connect(function(payload)
	leaderboard = payload
	if currentTab == "Leaderboard" then
		local scroll = list.CanvasPosition
		renderTab("Leaderboard") -- rebuild rows, keep the scroll position
		list.CanvasPosition = scroll
	end
end)

NotifyEvent.OnClientEvent:Connect(function(message: string, kind: string?)
	toast(message, if kind == "good" then COLORS.good elseif kind == "bad" then COLORS.bad else COLORS.blue)
end)

-- First-time hint
task.delay(2, function()
	if state and state.data.totalEarned == 0 then
		toast("Welcome! Open Clients and launch your first campaign.", COLORS.blue)
	end
end)
