-- Shared formulas so the client previews exactly what the server will award.

local Config = require(script.Parent.Config)

local Economy = {}

function Economy.find(list: { any }, id: any): any
	for _, entry in ipairs(list) do
		if entry.id == id then
			return entry
		end
	end
	return nil
end

function Economy.staffCost(def: any, owned: number): number
	return math.floor(def.baseCost * def.costGrowth ^ owned)
end

function Economy.office(tier: number): any
	return Config.Office[math.clamp(tier, 1, #Config.Office)]
end

function Economy.rebirthMultiplier(rebirths: number): number
	return 1 + rebirths * Config.Rebirth.bonusPerRebirth
end

function Economy.rebirthCost(rebirths: number): number
	return math.floor(Config.Rebirth.baseCost * Config.Rebirth.costGrowth ^ rebirths)
end

-- Returns the event's definition while it is running, otherwise nil.
function Economy.activeEvent(eventState: any, now: number): any
	if eventState and eventState.endsAt > now then
		return Economy.find(Config.Events.list, eventState.id)
	end
	return nil
end

function Economy.incomePerSecond(data: any, hasDouble: boolean, event: any?): number
	local base = 0
	for _, def in ipairs(Config.Staff) do
		base += (data.staff[def.id] or 0) * def.income
	end
	local mult = Economy.rebirthMultiplier(data.rebirths) * Economy.office(data.officeTier).incomeMult
	if hasDouble then
		mult *= 2
	end
	if event and event.incomeMult then
		mult *= event.incomeMult
	end
	return base * mult
end

function Economy.campaignReward(data: any, client: any, channel: any, hasDouble: boolean, event: any?): (number, number)
	local mult = Economy.rebirthMultiplier(data.rebirths) * channel.payMult
	if hasDouble then
		mult *= 2
	end
	if event and event.payMult then
		mult *= event.payMult
	end
	local pay = math.floor(client.basePay * mult)
	local rep = math.max(1, math.floor(client.baseRep * channel.repMult))
	return pay, rep
end

function Economy.campaignDuration(client: any, channel: any, event: any?): number
	local duration = client.duration * channel.durationMult
	if event and event.durationMult then
		duration *= event.durationMult
	end
	return duration
end

function Economy.briefcaseReward(data: any): number
	-- About 2 minutes of passive income, never less than $250.
	return math.floor(math.max(250, Economy.incomePerSecond(data, false) * 120))
end

function Economy.awardReputation(data: any): number
	return math.max(5, math.floor(data.reputation * 0.1))
end

function Economy.dailyReward(data: any): number
	-- Worth about 3 minutes of passive income, never less than $100.
	return math.floor(math.max(100, Economy.incomePerSecond(data, false) * 180))
end

return Economy
