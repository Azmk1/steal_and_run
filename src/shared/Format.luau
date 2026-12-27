--[[
	Format — the one number formatter for the HUD.

	What: Format.number(config, value) returns the only text the HUD shows for a
	number. Values under numberStep keep up to hudNumberDecimals decimals and
	drop trailing zeros; larger values divide by numberStep and add a suffix
	from hudNumberSuffixes (for example 1.2K, 3.4M). No Roblox APIs, so Lune
	tests the same function the client runs.
	Reads: config.hudNumberDecimals, config.numberStep, config.hudNumberSuffixes.
	Calls: no modules. Pure Luau only.
]]--

local Format = {}

local function trimZeros(text: string): string
	if string.find(text, ".", 1, true) == nil then
		return text
	end
	text = string.gsub(text, "0+$", "")
	text = string.gsub(text, "%.$", "")
	return text
end

local function fixed(config, value: number): string
	return string.format("%." .. tostring(config.hudNumberDecimals) .. "f", value)
end

function Format.number(config, value: number): string
	if type(value) ~= "number" or value ~= value then
		return "0"
	end
	local step = config.numberStep
	if math.abs(value) < step then
		if value % 1 == 0 then
			return string.format("%d", value)
		end
		return trimZeros(fixed(config, value))
	end
	local suffixes = config.hudNumberSuffixes
	local index = 1
	local scaled = value / step
	local text = trimZeros(fixed(config, scaled))
	while math.abs(tonumber(text) or 0) >= step and index < #suffixes do
		index += 1
		scaled = value / (step ^ index)
		text = trimZeros(fixed(config, scaled))
	end
	return text .. suffixes[index]
end

return Format
