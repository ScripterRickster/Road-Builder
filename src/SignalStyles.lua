--[[
	SignalStyles: What traffic lights look like around the world (Light Models on the Traffic Lights tab): NAMES, in the order the menu shows them (SR
	Studios' own come before them, Simple Parts after), and of(name), a style's record, by which LightParts builds its pieces, of SR Studios' meshes
	where those are to be had. Sizes in studs, a 12 inch lamp being 1.29 across; colors as red, green, blue.
	  lamps    each lamp's color, dark and lit: { Red, Yellow, Green }
	  color    its housings' and visors' (a set's own Light Head Color goes before it, once that was changed); black: its visors are black all the same
	  pole     its poles' (the same with Light Pole Color); button: its push buttons' (nil: yellow, as all of them)
	  head     a light for cars on a post; over: one over the road (nil: the same): { lamp (how big), apart (from one to the next), wide, high, deep (its
	           housing), round (that has round ends), face (the color round its lamps), visor ("Cut": a tube open below, "Cap": over the upper half,
	           "Hood": a flat one), out (how long that is), board (behind it: { wide, high, how round its corners are, how wide its white edge is, its
	           color }), row (what's in it, from the red end; nil: Red, Yellow, Green; Arrow: where an arrow goes), shapes (Square, Diamond: not round) }
	  arrows   an arrow light's: "All" (all three are arrows, in color on black), "Green" (only that one is), "Dark" (red and yellow ones are black on the
	           lit lamp), "Place" (a place of its own in the row), "Box" (a box of its own under the light)
	  small    a little one more for whoever stops right below it, on the same post: { lamp, apart }
	  people   its pedestrian signals: hand (a hand and a white walking person; else a red and a green one), round (its lamps are), dark (with Walk Ends
	           With: Nothing it's dark for a while, see LightScript)
	  theirs   it's SR Studios' own models, in its colors
]]

local Config = require(script.Parent.Config)

local SignalStyles: any = {}

local RED, YELLOW, BLUISH = { 255, 28, 22 }, { 255, 160, 10 }, { 0, 255, 204 }
-- (lamps with that green, in those colors while they're dark)
local function lamps(green: any, red: any?, yellow: any?, off: any?): any
	return {
		Red = { off or { 58, 22, 24 }, red or RED }, Yellow = { off or { 64, 48, 22 }, yellow or YELLOW }, Green = { off or { 18, 50, 46 }, green },
	}
end
local AMERICAN = lamps({ 40, 255, 130 }, { 255, 44, 38 }, { 255, 190, 36 })
local INK, PITCH = { 18, 18, 20 }, { 20, 20, 22 }

local STYLES: { [string]: any } = {
	["United Kingdom"] = {
		lamps = lamps(BLUISH), color = { 26, 27, 29 }, pole = { 122, 126, 130 }, arrows = "Green", people = { dark = true },
		head = { lamp = 0.86, apart = 1.42, wide = 1.25, high = 4.3, deep = 0.5, visor = "Cut", out = 0.9, board = { 1.94, 4.8, 0.25, 0.12, INK } },
	},
	Europe = {
		lamps = lamps(BLUISH), color = { 30, 31, 33 }, pole = { 150, 153, 156 }, arrows = "Dark", people = { round = true },
		head = { lamp = 0.86, apart = 1.25, wide = 1.2, high = 3.75, deep = 0.45, visor = "Cap", out = 0.8 },
		over = { lamp = 1.29, apart = 1.6, wide = 1.55, high = 4.8, deep = 0.5, visor = "Cap", out = 0.8, board = { 2.6, 5.6, 0.25, 0.18, PITCH } },
	},
	France = {
		lamps = lamps(BLUISH), color = { 28, 29, 31 }, pole = { 120, 124, 126 }, arrows = "All", people = {}, small = { lamp = 0.43, apart = 0.6 },
		head = { lamp = 0.86, apart = 1.25, wide = 1.2, high = 3.75, deep = 0.45, visor = "Cap", out = 0.7 },
		over = { lamp = 0.86, apart = 1.25, wide = 1.2, high = 3.75, deep = 0.45, visor = "Cap", out = 0.7, board = { 2.3, 4.8, 0.3, 0.2, PITCH } },
	},
	Netherlands = {
		lamps = lamps(BLUISH), color = { 24, 25, 27 }, pole = { 24, 25, 27 }, arrows = "All", people = { round = true }, small = { lamp = 0.34, apart = 0.5 },
		head = { lamp = 0.86, apart = 1.25, wide = 1.2, high = 3.75, deep = 0.45, visor = "Cap", out = 0.8, board = { 2.3, 4.8, 0.5, 0.18, INK } },
		over = { lamp = 1.29, apart = 1.6, wide = 1.55, high = 4.8, deep = 0.5, visor = "Cap", out = 0.8, board = { 2.7, 5.9, 0.55, 0.2, INK } },
	},
	Nordic = {
		lamps = lamps(BLUISH), color = { 26, 27, 28 }, pole = { 150, 153, 154 }, button = { 40, 60, 150 }, arrows = "All", people = {},
		head = { lamp = 0.86, apart = 1.25, wide = 1.2, high = 3.8, deep = 0.5, visor = "Cut", out = 1 },
		over = { lamp = 0.86, apart = 1.25, wide = 1.2, high = 3.8, deep = 0.5, visor = "Cut", out = 1, board = { 2.2, 4.8, 0.25, 0.15, PITCH } },
	},
	Australia = {
		lamps = lamps({ 0, 252, 193 }), color = { 24, 25, 27 }, pole = { 158, 162, 164 }, arrows = "All", people = {},
		head = { lamp = 0.86, apart = 1.2, wide = 1.15, high = 3.6, deep = 0.45, visor = "Cut", out = 1.1, board = { 2.3, 4.7, 0.3, 0.12, PITCH } },
		over = { lamp = 1.29, apart = 1.6, wide = 1.6, high = 4.8, deep = 0.5, visor = "Cut", out = 1.1, board = { 2.9, 6, 0.35, 0.14, PITCH } },
	},
	Japan = {
		lamps = lamps({ 0, 236, 244 }, nil, nil, { 72, 74, 74 }), color = { 196, 198, 196 }, pole = { 200, 202, 200 }, arrows = "Box", people = {},
		head = { lamp = 1.29, apart = 1.75, wide = 1.8, high = 5.4, deep = 0.45, round = true, visor = "Cap", out = 0.85 },
	},
	["South Korea"] = {
		lamps = lamps(BLUISH), color = { 28, 30, 32 }, pole = { 160, 163, 165 }, arrows = "Place", people = {},
		head = {
			lamp = 1.29, apart = 1.55, wide = 1.6, high = 6.4, deep = 0.5, visor = "Cap", out = 1, row = { "Red", "Yellow", "Arrow", "Green" },
		},
	},
	China = {
		lamps = lamps(BLUISH), color = { 30, 31, 33 }, pole = { 205, 207, 205 }, arrows = "All", people = {},
		head = { lamp = 1.29, apart = 1.65, wide = 1.6, high = 5, deep = 0.5, visor = "Cut", out = 1.6 },
	},
	Canada = { lamps = AMERICAN, color = { 246, 190, 0 }, black = true, pole = { 150, 153, 156 }, people = { hand = true }, theirs = true },
	Quebec = {
		lamps = AMERICAN, color = { 240, 186, 20 }, black = true, pole = { 150, 153, 156 }, arrows = "Place", people = { hand = true },
		head = {
			lamp = 1.29, apart = 1.55, wide = 1.7, high = 6.4, deep = 0.5, face = { 26, 27, 29 }, visor = "Hood", out = 0.8,
			row = { "Red", "Yellow", "Green", "Red" }, shapes = { "Square", "Diamond", "Round", "Square" },
		},
	},
}
-- (Germany's are Europe's in green)
STYLES.Germany = table.clone(STYLES.Europe)
STYLES.Germany.color = { 39, 53, 42 }

SignalStyles.NAMES = {}
for _, name in Config.LIGHTS.MODELS do
	if STYLES[name] then
		table.insert(SignalStyles.NAMES, name)
	end
end

-- The style called `name`; nil: it's none (SR Studios' own, or plain parts).
function SignalStyles.of(name: any): any
	return if type(name) == "string" then STYLES[name] else nil
end

return SignalStyles
