--[[
	Speeds: How fast something goes, as a speed limit sign says it. What's kept (a road's speed limit, the nodes' SpeedLimit) is in studs a second; on the
	panel it's typed, shown and said in what the signs are in: their unit, and how many studs a second each 1 on them is (Speed Unit, Studs Per Second For
	Each 1, Road Signs tab). So 70 is the same speed wherever it's typed.
]]

local Config = require(script.Parent.Config)

local S, DEFAULTS = Config.S, Config.DEFAULTS

local Speeds: any = {}

-- How many studs a second each 1 on a sign is.
function Speeds.per(): number
	local n = tonumber(S.SignStuds)
	return if n and n > 0 then n else DEFAULTS.SignStuds
end

-- `studs` a second as a sign says it: "35 mph".
function Speeds.say(studs: number): string
	return string.format("%.4g %s", studs / Speeds.per(), tostring(S.SignUnit))
end

-- A field for the speed in setting `key` (studs a second, `least` to `most`), laid out with ui's field makers; text: its label, %s in it where the signs'
-- unit goes. It follows those two settings of the signs'.
function Speeds.field(ui: any, text: string, key: string, least: number, most: number)
	local function named(): string
		return string.format(text, tostring(S.SignUnit))
	end
	local label = ui.numberField(named(), key, least, most, nil, nil, Speeds.per)
	for _, by in { "SignUnit", "SignStuds" } do
		local before = ui.refreshField[by]
		ui.refreshField[by] = function()
			if before then
				before()
			end
			label.Text = named()
			ui.refreshField[key]()
		end
	end
end

return Speeds