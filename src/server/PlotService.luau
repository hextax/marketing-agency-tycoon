-- Builds the world and each player's agency plot from code, so the place needs no
-- hand-built map to run. Swap the placeholder parts for real models later.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Economy = require(ReplicatedStorage.Shared.Economy)

local PlotService = {}

local PLOT_COUNT = 6 -- set the place's Max Players to this number
local PLOT_SIZE = 70
local RADIUS = 110
local DESKS_SHOWN_PER_ROW = 10

type Plot = {
	model: Model,
	base: BasePart,
	signLabel: TextLabel,
	furniture: Folder,
	origin: CFrame,
	owner: Player?,
	briefcase: BasePart?,
}

local plots: { Plot } = {}

local function part(props: { [string]: any }, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

local function plotFor(player: Player): Plot?
	for _, plot in ipairs(plots) do
		if plot.owner == player then
			return plot
		end
	end
	return nil
end

function PlotService.init()
	if not workspace:FindFirstChild("Ground") then
		part({
			Name = "Ground",
			Size = Vector3.new(600, 2, 600),
			CFrame = CFrame.new(0, -1, 0),
			Color = Color3.fromRGB(90, 160, 80),
			Material = Enum.Material.Grass,
		}, workspace)
	end
	if not workspace:FindFirstChildWhichIsA("SpawnLocation") then
		local spawn = Instance.new("SpawnLocation")
		spawn.Anchored = true
		spawn.Size = Vector3.new(12, 1, 12)
		spawn.CFrame = CFrame.new(0, 0.5, 0)
		spawn.Color = Color3.fromRGB(255, 170, 40)
		spawn.Duration = 0
		spawn.Parent = workspace
	end

	local folder = Instance.new("Folder")
	folder.Name = "Plots"
	folder.Parent = workspace

	for i = 1, PLOT_COUNT do
		local angle = (i - 1) / PLOT_COUNT * math.pi * 2
		local position = Vector3.new(math.cos(angle) * RADIUS, 0, math.sin(angle) * RADIUS)
		-- LookVector points at the map center: that edge is the plot's front.
		local origin = CFrame.lookAt(position, Vector3.zero)

		local model = Instance.new("Model")
		model.Name = "Plot" .. i

		local base = part({
			Name = "Base",
			Size = Vector3.new(PLOT_SIZE, 1, PLOT_SIZE),
			CFrame = origin * CFrame.new(0, 0.5, 0),
			Color = Config.Office[1].color,
			Material = Enum.Material.SmoothPlastic,
		}, model)

		local sign = part({
			Name = "Sign",
			Size = Vector3.new(24, 7, 1),
			CFrame = origin * CFrame.new(0, 8, -(PLOT_SIZE / 2 + 2)),
			Color = Color3.fromRGB(30, 32, 40),
		}, model)
		for _, x in ipairs({ -10, 10 }) do
			part({
				Name = "SignPost",
				Size = Vector3.new(1, 5, 1),
				CFrame = origin * CFrame.new(x, 2.5, -(PLOT_SIZE / 2 + 2)),
				Color = Color3.fromRGB(30, 32, 40),
			}, model)
		end

		local surface = Instance.new("SurfaceGui")
		surface.Face = Enum.NormalId.Front
		surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		surface.PixelsPerStud = 40
		surface.Parent = sign
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(255, 170, 40)
		label.Text = "Available Agency"
		label.Parent = surface

		local furniture = Instance.new("Folder")
		furniture.Name = "Furniture"
		furniture.Parent = model

		model.PrimaryPart = base
		model.Parent = folder

		table.insert(plots, {
			model = model,
			base = base,
			signLabel = label,
			furniture = furniture,
			origin = origin,
			owner = nil,
			briefcase = nil,
		})
	end
end

function PlotService.assign(player: Player): boolean
	for _, plot in ipairs(plots) do
		if plot.owner == nil then
			plot.owner = player
			plot.signLabel.Text = player.DisplayName .. "'s Agency"
			return true
		end
	end
	warn("[PlotService] No free plot for " .. player.Name .. ". Set Max Players to " .. PLOT_COUNT .. ".")
	return false
end

function PlotService.removeBriefcase(player: Player)
	local plot = plotFor(player)
	if plot and plot.briefcase then
		plot.briefcase:Destroy()
		plot.briefcase = nil
	end
end

-- Spawns a spinning golden briefcase in the open front area of the plot.
-- onCollect runs once, when the plot's owner touches it.
function PlotService.spawnBriefcase(player: Player, onCollect: () -> ()): boolean
	local plot = plotFor(player)
	if not plot then
		return false
	end
	PlotService.removeBriefcase(player)

	local x = math.random(-28, 28)
	local z = math.random(-31, -25)
	local base = plot.origin * CFrame.new(x, 3.5, z)
	local case = part({
		Name = "Briefcase",
		Size = Vector3.new(3, 2.2, 1),
		CFrame = base,
		Color = Color3.fromRGB(255, 190, 40),
		Material = Enum.Material.Neon,
		CanCollide = false,
	}, plot.model)
	plot.briefcase = case

	local light = Instance.new("PointLight")
	light.Color = case.Color
	light.Range = 14
	light.Brightness = 3
	light.Parent = case

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(160, 40)
	billboard.StudsOffset = Vector3.new(0, 3, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = case
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(255, 220, 90)
	text.TextStrokeTransparency = 0
	text.Text = "GRAB ME!"
	text.Parent = billboard

	local collected = false
	case.Touched:Connect(function(hit)
		if collected or not player.Character or not hit:IsDescendantOf(player.Character) then
			return
		end
		collected = true
		PlotService.removeBriefcase(player)
		onCollect()
	end)

	task.spawn(function()
		local angle = 0
		while case.Parent do
			angle += math.rad(4)
			case.CFrame = base * CFrame.new(0, math.sin(angle * 2) * 0.5, 0) * CFrame.Angles(0, angle, 0)
			task.wait(1 / 30)
		end
	end)
	return true
end

function PlotService.release(player: Player)
	PlotService.removeBriefcase(player)
	local plot = plotFor(player)
	if plot then
		plot.owner = nil
		plot.furniture:ClearAllChildren()
		plot.base.Color = Config.Office[1].color
		plot.signLabel.Text = "Available Agency"
	end
end

function PlotService.spawnCFrame(player: Player): CFrame?
	local plot = plotFor(player)
	if not plot then
		return nil
	end
	-- Stand at the front edge, facing into the office.
	return plot.origin * CFrame.new(0, 4, -(PLOT_SIZE / 2 - 4)) * CFrame.Angles(0, math.pi, 0)
end

local function buildDesk(parent: Instance, cf: CFrame, color: Color3)
	local desk = Instance.new("Model")
	desk.Name = "Desk"
	part({ Name = "Top", Size = Vector3.new(4, 2.6, 2.4), CFrame = cf * CFrame.new(0, 2.3, 0), Color = Color3.fromRGB(235, 235, 240) }, desk)
	part({ Name = "Monitor", Size = Vector3.new(2.6, 1.6, 0.3), CFrame = cf * CFrame.new(0, 4.4, 0.7), Color = Color3.fromRGB(25, 25, 30) }, desk)
	part({ Name = "Screen", Size = Vector3.new(2.3, 1.3, 0.05), CFrame = cf * CFrame.new(0, 4.4, 0.52), Color = color, Material = Enum.Material.Neon }, desk)
	part({ Name = "Chair", Size = Vector3.new(1.8, 2.2, 1.8), CFrame = cf * CFrame.new(0, 2.1, -2.2), Color = color }, desk)
	desk.Parent = parent
end

function PlotService.refresh(player: Player, data: any)
	local plot = plotFor(player)
	if not plot then
		return
	end
	local office = Economy.office(data.officeTier)
	plot.base.Color = office.color
	plot.furniture:ClearAllChildren()

	-- Walls grow taller with each office upgrade. The front stays open.
	local height = 4 + data.officeTier * 3
	local half = PLOT_SIZE / 2
	local wallColor = Color3.fromRGB(245, 245, 250)
	part({ Name = "BackWall", Size = Vector3.new(PLOT_SIZE, height, 1), CFrame = plot.origin * CFrame.new(0, 1 + height / 2, half - 0.5), Color = wallColor, Transparency = 0.2 }, plot.furniture)
	part({ Name = "LeftWall", Size = Vector3.new(1, height, PLOT_SIZE), CFrame = plot.origin * CFrame.new(-half + 0.5, 1 + height / 2, 0), Color = wallColor, Transparency = 0.2 }, plot.furniture)
	part({ Name = "RightWall", Size = Vector3.new(1, height, PLOT_SIZE), CFrame = plot.origin * CFrame.new(half - 0.5, 1 + height / 2, 0), Color = wallColor, Transparency = 0.2 }, plot.furniture)

	-- One row of desks per staff type.
	for row, def in ipairs(Config.Staff) do
		local count = math.min(data.staff[def.id] or 0, DESKS_SHOWN_PER_ROW)
		local z = -20 + (row - 1) * 9
		for col = 1, count do
			local x = -27 + (col - 1) * 6
			-- Desks face the front so the player sees the monitors' backs and the chairs.
			buildDesk(plot.furniture, plot.origin * CFrame.new(x, 0, z) * CFrame.Angles(0, math.pi, 0), def.color)
		end
	end
end

return PlotService
