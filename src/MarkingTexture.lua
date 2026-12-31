--[[
	MarkingTexture: Markings As: Texture: the marking image, baked into an EditableImage and uploaded once (cached by what it
	shows). One asked for that couldn't be uploaded is owed: made before the next road that needs it (makeOwed). state: whether there's
	one for some settings, for the panel to say.
]]

local PluginRef = require(script.Parent.PluginRef)
local Config = require(script.Parent.Config)
local Mirror = require(script.Parent.Mirror)
local CustomMaterials = require(script.Parent.CustomMaterials)
local Lanes = require(script.Parent.Lanes)
local PieceTemplates = require(script.Parent.PieceTemplates)
local RoadData = require(script.Parent.RoadData)

local plugin = PluginRef.plugin
local AssetService = Config.AssetService
local DEFAULTS = Config.DEFAULTS
local S = Config.S
local toColor = Config.toColor
local Materials = CustomMaterials.Materials
local laneLayout = Lanes.laneLayout
local markingLines = Lanes.markingLines
local ARROW_STROKES = Lanes.BIKE_ARROW
local barrierWidths = PieceTemplates.barrierWidths

local TEXTURE_CACHE_KEY = "RoadBuilder_MarkingTextures_v1"
-- the images asked for and not made yet, by their settings' keys; and those made since Studio started
local owed: { [string]: boolean } = {}
local made: { [string]: string } = {}

-- What a marking texture shows across the road (see bakeMarkingImage): bands { lo, hi (lateral offsets, + right), color,
-- dashed, line (none for paint) }, the bike lanes' paint first (Bike Lanes In Texture), then the lines over it. bw, mbw as
-- for laneLayout.
function Materials.markingContent(bw: number?, mbw: number?): { any }
	local lines: any, layout: any = markingLines(bw, mbw)
	local out: { any } = {}
	if S.BikeLanesInTexture and S.BikeLanePaint then
		for _, side in { 1, -1 } do
			local b = layout.spans[side].bike
			if b then
				table.insert(out, {
					lo = if side > 0 then b[1] else -b[2], hi = if side > 0 then b[2] else -b[1], color = toColor(S.BikeLaneColor),
					dashed = false,
				})
			end
		end
	end
	for _, line in lines do
		local half = line.width / 2
		table.insert(out, {
			lo = line[1] - half, hi = line[1] + half, line = true,
			color = toColor(if line[3] or line.centerColor then S.CenterColor else S.MarkingColor), dashed = line[2] == "Dashed",
		})
	end
	return out
end

-- bw, mbw = width of the edge and median barriers in use (they can move the lines; see laneLayout). symbols: the key of
-- the bike symbols' image instead (Bike Lanes In Texture, see bakeMarkingImage).
local function markingTextureKey(bw: number?, mbw: number?, symbols: boolean?): string
	if symbols then
		local layout: any = laneLayout(bw, mbw)
		local parts = { "bike symbols", S.Width, math.max(S.BikeSymbolSpacing, 10), tostring(S.TwoWay), table.concat(S.MarkingColor, ",") }
		for _, side in { 1, -1 } do
			local b = layout.spans[side].bike
			table.insert(parts, if b
				then string.format("%.4f %.4f", b[1], b[2]) .. (if layout.spans[side].twoWay then " both ways" else "")
				else "-")
		end
		-- (a bicycle has a front: for a road built mirrored, drawn flipped)
		if Mirror.active then
			table.insert(parts, "flipped")
		end
		return table.concat(parts, "|")
	end
	local key = table.concat({
		S.Width, S.LineWidth, S.EdgeInset, tostring(S.TwoWay), S.LanesPerDirection, S.CenterLine, S.LaneLines,
		tostring(S.EdgeLines), S.DashLength, S.GapLength, table.concat(S.CenterColor, ","), table.concat(S.MarkingColor, ","),
	}, "|")
	-- (each kind of line's width, where any has its own: see Lanes.lineWidth)
	local widths, own = {}, false
	for i, kind in { "Center", "Lane", "Edge" } do
		local wide = Lanes.lineWidth(kind)
		widths[i], own = string.format("%.4f", wide), own or wide ~= S.LineWidth
	end
	if own then
		key ..= "|line widths " .. table.concat(widths, " ")
	end
	-- barriers, emergency lanes and a median can move the lines (see laneLayout)
	if S.TwoWay and S.MedianType ~= "None" then
		key ..= "|" .. S.MedianType .. "|" .. S.MedianWidth
	end
	if not S.TwoWay and S.OneWayLeftEdge == "Center Color" then
		key ..= "|left edge in center color"
	end
	if bw or mbw or S.LeftShoulder or S.RightShoulder or S.LeftBikeLane or S.RightBikeLane or S.LeftParking or S.RightParking then
		local layout: any = laneLayout(bw, mbw)
		key ..= string.format("|%.4f|%.4f", layout.innerR :: number, layout.median :: number)
	end
	-- (a parking lane always has its edge line beside it; with one, each side laid out as its own, see laneLayout)
	if S.LeftParking or S.RightParking then
		key ..= string.format("|parking %s %s %.4f", tostring(S.LeftParking), tostring(S.RightParking),
			laneLayout(bw, mbw).innerL :: number)
	end
	-- (a transit or HOV lane's own line, in place of a lane line: where its lines lie, how wide, solid or dashed)
	if S.LeftTransitLane or S.RightTransitLane or S.LeftHOVLane or S.RightHOVLane then
		local bands = {}
		for _, c in Materials.markingContent(bw, mbw) do
			table.insert(bands, string.format("%.3f %.3f %s %s", c.lo, c.hi, c.color:ToHex(), tostring(c.dashed)))
		end
		key ..= "|reserved bands " .. table.concat(bands, ";")
	end
	if S.LeftBikeLane or S.RightBikeLane then
		key ..= string.format("|bike %s %s", tostring(S.LeftBikeLane), tostring(S.RightBikeLane))
		local content = Materials.markingContent(bw, mbw)
		if S.BikeLanePosition ~= DEFAULTS.BikeLanePosition or S.BikeLanesInTexture or S.BikeBufferWidth >= 0.05
			or S.LeftBikeDirection == "Two-Way" or S.RightBikeDirection == "Two-Way"
		then
			-- (where its lines and paint lie: past an emergency lane or a buffer, painted in, or down a two-way one's middle)
			local bands = {}
			for _, c in content do
				table.insert(bands, string.format("%.3f %.3f %s", c.lo, c.hi, c.color:ToHex()))
			end
			key ..= "|bike bands " .. table.concat(bands, ";")
		end
	end
	-- (not the same mirrored: drawn as the face shows it, since this was put right; see bakeMarkingImage)
	local function seen(mirror: boolean): string
		local list = {}
		for _, c in Materials.markingContent(bw, mbw) do
			local lo, hi = if mirror then -c.hi else c.lo, if mirror then -c.lo else c.hi
			table.insert(list, string.format("%.3f %.3f %s %s", lo, hi, c.color:ToHex(), tostring(c.dashed)))
		end
		table.sort(list)
		return table.concat(list, ";")
	end
	local asymmetric = seen(false) ~= seen(true)
	if asymmetric then
		key ..= "|as seen"
	end
	-- (for a road built mirrored, drawn flipped: see bakeMarkingImage)
	if asymmetric and Mirror.active then
		key ..= "|flipped"
	end
	return key
end

-- That key as it's kept (see Config.keptKey), and every image there is by those: what's kept, and what was made since Studio started (several Studio windows at once,
-- and Studio may say for a moment that nothing's kept).
local function imageKey(bw: number?, mbw: number?, symbols: boolean?): string
	return Config.keptKey(markingTextureKey(bw, mbw, symbols))
end
local function images(): { [string]: any }
	local all: { [string]: any } = {}
	local kept = plugin:GetSetting(TEXTURE_CACHE_KEY)
	for _, list in { if type(kept) == "table" then kept else {}, made } do
		for key, uri in list do
			all[Config.keptKey(tostring(key))] = uri
		end
	end
	return all
end

local function cachedMarkingTexture(bw: number?, mbw: number?, symbols: boolean?)
	return images()[imageKey(bw, mbw, symbols)]
end

-- One tile = full road width x one dash period: across from the road's right edge to its left, as a Front-face Texture
-- shows it on a road piece laid face up (see emitStrip: the image's left at the piece's right, its top at its start),
-- the dashes centred in it (so either way along suits). symbols: instead the bike symbols' image (Bike Lanes In
-- Texture): one tile = full road width x Symbol Every studs, a bicycle in each bike lane in the middle of it, upright to
-- its traffic (a two-way one's each way in its own half, an arrow ahead of each), see buildGenerated's bikeSymbols:
-- white strokes and wheel rings, the paint showing through the rest. For
-- a road built mirrored (see Mirror), flipped across: its pieces, mirrored back, show it flipped again.
local function bakeMarkingImage(bw: number?, mbw: number?, symbols: boolean?): any
	local W: number = S.Width
	local period: number = S.DashLength + S.GapLength
	local content: { any } = if symbols then {} else Materials.markingContent(bw, mbw)
	local dashed = false
	for _, c in content do
		dashed = dashed or c.dashed
	end
	local size = Vector2.new(1024, if symbols then 1024 elseif dashed then 512 else 8)
	local img = AssetService:CreateEditableImage({ Size = size })
	if not img then
		error("Not enough memory to create the marking image.", 0)
	end
	img:DrawRectangle(Vector2.zero, size, Color3.new(), 1, Enum.ImageCombineType.Overwrite)
	local flip = Mirror.active
	local function rect(x: number, y: number, w: number, h: number, color: Color3)
		img:DrawRectangle(Vector2.new(if flip then size.X - x - w else x, y), Vector2.new(w, h), color, 0,
			Enum.ImageCombineType.Overwrite)
	end
	for _, c in content do
		local x0 = math.clamp(math.round((W / 2 - c.hi) / W * size.X), 0, size.X - 1)
		local x1 = math.clamp(math.round((W / 2 - c.lo) / W * size.X), x0 + 1, size.X)
		if c.line then
			-- (each as many pixels as its width alone rounds to: on a wide road, where that's one or two, some would be twice as
			-- wide as others. Grown on the side away from the road's middle, trimmed on the one toward it: two side by side
			-- stay apart, and paint beside one still touches it)
			local more = math.max(math.round((c.hi - c.lo) / W * size.X), 1) - (x1 - x0)
			if (c.lo + c.hi > (if flip then -1e-6 else 1e-6)) == (more > 0) then
				x0 = math.max(x0 - more, 0)
			else
				x1 = math.min(x1 + more, size.X)
			end
		end
		local y0, y1 = 0, size.Y
		if c.dashed then
			y0 = math.round(S.GapLength / 2 / period * size.Y)
			y1 = math.max(y0 + 1, math.round((S.GapLength / 2 + S.DashLength) / period * size.Y))
		end
		rect(x0, y0, x1 - x0, y1 - y0, c.color)
	end
	if symbols then
		local layout: any = laneLayout(bw, mbw)
		local tile = math.max(S.BikeSymbolSpacing, 10)
		local white = toColor(S.MarkingColor)
		-- (as bikeSymbols draws them, in units: wheels' middles at x = -1 and 1, y up the bicycle; strokes 0.2 wide)
		local strokes = {
			{ -1, 0, -0.1, -0.02 }, { -0.36, 0.74, 0.695, 0.74 }, { 0.38, 1.02, 0.7, 1.02 }, { -0.64, 0.96, -0.24, 0.96 },
			{ -1, 0, -0.36, 0.74 }, { -0.1, -0.02, 0.769, 0.56 }, { -0.1, -0.02, -0.43, 0.95 }, { 1, 0, 0.6, 1.02 },
		}
		local function inside(x: number, y: number, arrow: boolean?): boolean
			for _, w in { -1, 1 } do
				local d2 = (x - w) * (x - w) + y * y
				if d2 <= 0.72 * 0.72 and d2 >= 0.52 * 0.52 then
					return true
				end
			end
			for _, st in strokes do
				local dx, dy = st[3] - st[1], st[4] - st[2]
				local len = math.sqrt(dx * dx + dy * dy)
				if len > 1e-6 then
					local t = ((x - st[1]) * dx + (y - st[2]) * dy) / len
					local n = math.abs((x - st[1]) * dy - (y - st[2]) * dx) / len
					if t >= -0.1 and t <= len + 0.1 and n <= 0.1 then
						return true
					end
				end
			end
			-- (and an arrow ahead of it, its strokes half as wide again)
			for _, st in (if arrow then ARROW_STROKES else {}) do
				local dx, dy = st[3] - st[1], st[4] - st[2]
				local len = math.sqrt(dx * dx + dy * dy)
				local t = ((x - st[1]) * dx + (y - st[2]) * dy) / len
				local n = math.abs((x - st[1]) * dy - (y - st[2]) * dx) / len
				if t >= -0.15 and t <= len + 0.15 and n <= 0.15 then
					return true
				end
			end
			return false
		end
		for _, side in { 1, -1 } do
			local sp = layout.spans[side]
			local b = sp.bike
			if b then
				-- (upright to its traffic: the way the road runs, or on a two-way road's left back the other way; a two-way bike
				-- lane's riders each way in their own half, keeping to their right, an arrow ahead of each bicycle)
				local marks = { { lo = b[1], hi = b[2], travel = if side > 0 or not S.TwoWay then 1 else -1 } }
				if sp.twoWay then
					local m = (b[1] + b[2]) / 2
					marks = { { lo = m, hi = b[2], travel = side, arrow = true }, { lo = b[1], hi = m, travel = -side, arrow = true } }
				end
				for _, mk in marks do
					local sc = 0.75 * (mk.hi - mk.lo) / 3.44
					local mid = side * (mk.lo + mk.hi) / 2
					local travel = mk.travel
					local top = if mk.arrow then 3.3 else 1.2
					-- its pixels row by row along the road (from its start), in runs across it
					for row = 0, size.Y - 1 do
						local y = travel * ((row + 0.5) / size.Y * tile - tile / 2) / sc + 0.2
						if y >= -0.8 and y <= top then
							local from: number? = nil
							local c0 = math.max(math.floor((W / 2 - mid - 1.8 * sc) / W * size.X), 0)
							local c1 = math.min(math.ceil((W / 2 - mid + 1.8 * sc) / W * size.X), size.X - 1)
							for col = c0, c1 + 1 do
								local on = false
								if col <= c1 then
									local off = W / 2 - (col + 0.5) / size.X * W
									on = inside(travel * (off - mid) / sc, y, mk.arrow)
								end
								if on and not from then
									from = col
								elseif not on and from then
									rect(from, row, col - from, 1, white)
									from = nil
								end
							end
						end
					end
				end
			end
		end
	end
	return img
end

-- fn() with the settings as a build sees them: traffic keeping left, as its mirror image is built (the sides things are
-- on swapped: see Mirror). Returns what fn does.
local function asBuilt(fn: () -> any): any
	if Mirror.active or not Mirror.left(S) then
		return fn()
	end
	return RoadData.withSettings(Mirror.swapped(S), function(): any
		return Mirror.building(true, fn)
	end)
end

-- Uploads a baked image (job.img) as an Image asset, as a Generated Mesh is uploaded: while Roblox's upload limit holds,
-- tried again after each of Config.UPLOAD_WAITS seconds in turn (progress told of each wait); after any other failure,
-- once more after Config.UPLOAD_RETRY; refused (not allowed to upload), not again. Returns its asset ID; errors saying
-- why it failed.
local function uploadImage(job: any, progress: (string) -> ()): string
	local waits, tries = 0, 0
	while true do
		local ok, result, idOrError = pcall(function()
			return AssetService:CreateAssetAsync(job.img, Enum.AssetType.Image, {
				Name = if job.symbols then "RoadBuilder Bike Symbols" else "RoadBuilder Markings",
				Description = "Road marking texture generated by the Road Builder plugin.",
			})
		end)
		if ok and result == Enum.CreateAssetResult.Success then
			return tostring(idOrError)
		end
		local why = if ok then tostring(result) .. ": " .. tostring(idOrError) else tostring(result)
		local barred = Config.uploadBarred(why)
		if barred then
			error("No marking texture was made. " .. barred .. ". Then build your road, or press Create Marking Texture again: it's made "
				.. "either way.", 0)
		elseif ok and result == Enum.CreateAssetResult.PermissionDenied then
			error("Upload failed: Roblox refused it (" .. why .. "). You can paste your own texture ID instead.", 0)
		elseif Config.uploadLimited(why) then
			waits += 1
			local WAITS = Config.UPLOAD_WAITS
			if waits > #WAITS then
				error("Upload failed: Roblox's upload limit was still reached after waiting (" .. why .. "). Try again in a "
					.. "few minutes, or paste your own texture ID instead.", 0)
			end
			progress(string.format("Roblox's upload limit was reached: waiting %d seconds before trying again (%d of %d)...",
				WAITS[waits], waits, #WAITS))
			task.wait(WAITS[waits])
		else
			tries += 1
			if tries >= 2 then
				error("Upload failed (" .. why .. "). You can paste your own texture ID instead.", 0)
			end
			progress("The upload failed (" .. why .. "): trying once more...")
			task.wait(Config.UPLOAD_RETRY)
		end
	end
end

-- The images the settings take: { key, symbols } of each, the lines' first.
local function wanted(): { any }
	local bw, mbw = barrierWidths()
	local list: { any } = { { key = imageKey(bw, mbw) } }
	if S.BikeLanesInTexture and S.BikeSymbols and (S.LeftBikeLane or S.RightBikeLane) then
		table.insert(list, { key = imageKey(bw, mbw, true), symbols = true })
	end
	return list
end

-- Bakes and uploads the marking texture for the settings (or settings `set`; and, with bike symbols painted in, theirs too), keeping
-- each by its settings' key, as the build looks for it (see uploadImage; progress, optional, told of each wait). Where one of them is
-- missing, or was asked for before and couldn't be made, that alone; with both there, both anew. Returns their asset URIs.
local function uploadMarkingTexture(progress: ((string) -> ())?, set: any?): (string, string?)
	-- (baked and keyed before anything uploads, which waits: the settings as the build sees them only meanwhile)
	local function bake(): any
		return asBuilt(function(): any
			local bw, mbw = barrierWidths()
			local list, there = wanted(), images()
			local some = false
			for _, job in list do
				job.due = owed[job.key] == true or type(there[job.key]) ~= "string"
				some = some or job.due
			end
			for _, job in list do
				if job.due or not some then
					job.img = bakeMarkingImage(bw, mbw, job.symbols)
					owed[job.key] = true
				end
			end
			return list
		end)
	end
	local jobs = if set then RoadData.withSettings(set, bake) else bake()
	local done, why = pcall(function()
		for _, job in jobs do
			if job.img then
				local uri = "rbxassetid://" .. uploadImage(job, progress or function() end)
				made[job.key], owed[job.key] = uri, nil
				plugin:SetSetting(TEXTURE_CACHE_KEY, images())
			end
		end
	end)
	for _, job in jobs do
		if job.img then
			job.img:Destroy()
		end
	end
	if not done then
		error(why, 0)
	end
	local all = images()
	return all[jobs[1].key], jobs[2] and all[jobs[2].key]
end

-- Whether a road with settings `set` takes a marking texture of the plugin's making (none with one pasted, or lines as parts).
local function takes(set: any): boolean
	return (set.Style or DEFAULTS.Style) == "Generated" and set.MarkingStyle == "Texture" and (set.MarkingTextureId or "") == ""
		and not Config.CLOUD_PLUGIN
end

-- Makes the images a road about to be built with settings `set` takes that were asked for and couldn't be made (see uploadMarkingTexture), if
-- any: what stood in the way may be out of it by now. (It waits for Roblox.)
local function makeOwed(set: any, progress: (string) -> ())
	if next(owed) == nil or not takes(set) then
		return
	end
	-- (settings that can't be built from as they are: the build says why)
	local ok, due = pcall(RoadData.withSettings, set, function(): any
		return asBuilt(function(): any
			for _, one in wanted() do
				if owed[one.key] then
					return true
				end
			end
			return false
		end)
	end)
	if ok and due then
		progress("Making the marking texture you asked for first...")
		uploadMarkingTexture(progress, set)
	end
end

-- What there is for the panel's settings as they are: "parts" (no texture wanted), "pasted", "made" or "none"; "unset", and why, where no road
-- can be built with them yet (barriers of your own, say, with no model chosen).
local function state(): (string, string?)
	if (S.Style or DEFAULTS.Style) ~= "Generated" or S.MarkingStyle ~= "Texture" then
		return "parts"
	elseif not takes(S) then
		return if S.MarkingTextureId ~= "" then "pasted" else "none"
	end
	local ok, found = pcall(asBuilt, function(): any
		local all = images()
		for _, one in wanted() do
			if type(all[one.key]) ~= "string" then
				return "none"
			end
		end
		return "made"
	end)
	if not ok then
		return "unset", tostring(found)
	end
	return found
end

return {
	cachedMarkingTexture = cachedMarkingTexture,
	uploadMarkingTexture = uploadMarkingTexture,
	makeOwed = makeOwed,
	state = state,
}
