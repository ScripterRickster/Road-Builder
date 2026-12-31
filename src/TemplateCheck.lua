--[[
	TemplateCheck: A model of the user's own, for something to be built of it: what's selected instead of one, and what to do about that (selected);
	and what would be wrong with a road made of it (study, wrong), a barrier, a bridge, a car or a road's mesh. The buttons that take one for roads
	say so, and the tutorial, before anything's built.
]]

local Config = require(script.Parent.Config)
local RoadData = require(script.Parent.RoadData)
local TemplateAnalysis = require(script.Parent.TemplateAnalysis)

local S = Config.S
local analyzeTemplate = TemplateAnalysis.analyzeTemplate
local analyzeRoad = TemplateAnalysis.analyzeRoad
local wayOf = TemplateAnalysis.wayOf
local bounds = TemplateAnalysis.bounds

local TemplateCheck: any = {}

-- What Road Builder has built itself that inst is, or is a part of; nil: nothing.
function TemplateCheck.built(inst: any): any
	while inst and inst ~= workspace and inst ~= game do
		if inst:GetAttribute(RoadData.ID_ATTR) then
			return inst
		end
		inst = inst.Parent
	end
	return nil
end

-- What's selected, for `what` ("roads", say) to be made of: want: "model": a Model, all of it; "piece": a Model, or a part that's in none (a mesh or
-- a union too); "part": a part. Returns that; or nil, and what's selected instead and what to do about it.
function TemplateCheck.selected(want: string, what: string): (any, string?)
	local list = Config.Selection:Get()
	local one = list[1]
	if not one then
		return nil, "Nothing is selected yet: click your " .. (if want == "part" then "MeshPart" else "model") .. " in the Explorer."
	elseif #list > 1 then
		return nil, string.format("Selected: %d things. %s", #list, if want == "part" then "Select one part alone." else "Press Ctrl+G to put them in one Model.")
	elseif one == workspace then
		-- (it's a Model as well, for Roblox)
		return nil, "Selected: Workspace, with all there is in it. Open it in the Explorer and click your model."
	elseif TemplateCheck.built(one) then
		return nil, string.format("Selected: something Road Builder built. Select the model you want %s to be made of.", what)
	end
	-- (the nearest Model it's in)
	local whole, at = nil, one.Parent
	while at and at ~= workspace and at ~= game do
		whole = whole or (if at:IsA("Model") then at else nil)
		at = at.Parent
	end
	if one:IsA("BasePart") then
		if want == "part" or (want == "piece" and not whole) then
			return one, nil
		elseif whole then
			return nil, string.format("Selected: '%s', a part of the Model '%s'. Select the whole Model.", one.Name, whole.Name)
		end
		return nil, string.format("Selected: '%s', a part that's in no Model. Select all parts of it and press Ctrl+G.", one.Name)
	elseif one:IsA("Model") then
		if want ~= "part" then
			return one, nil
		end
		return nil, string.format("Selected: '%s', a Model. Open it in the Explorer and select the MeshPart in it.", one.Name)
	elseif one:IsA("Folder") and want ~= "part" then
		return nil, string.format("Selected: '%s', a Folder. Select all that's in it and press Ctrl+G to make it a Model.", one.Name)
	end
	return nil, string.format("Selected: '%s'. It has to be a %s.", one.Name, if want == "part" then "MeshPart" else "Model")
end

-- How a road made of `model` would come out, with Custom Length Axis as it's set (looked at again once it, its pivot or that has changed, or it's two
-- seconds old, or more where looking takes long). loose: nothing in it is as long as all of it, so it'd be single pieces one after another (short ones, a
-- boardwalk's planks, are fine so); aside, under: how far its pivot is from the middle of it, and how far over its road (less than 0: under it), in studs;
-- each 0 where that's fine; short, gap: a part of the road's surface that leaves gaps, being shorter than the rest, and by how much. (Which way it lies, and
-- how its pivot is turned, is no matter: see TemplateAnalysis.) given (optional): it, analyzed just now.
local seen: any = {}
function TemplateCheck.study(model: any, given: any?): any
	local pivot, axis = model:GetPivot(), S.TemplateAxis
	if not given and seen.model == model and seen.pivot == pivot and seen.axis == axis and os.clock() - seen.at < seen.keeps then
		return seen
	end
	local began = os.clock()
	local ok, tpl = true, given
	if not given then
		ok, tpl = pcall(analyzeRoad, model, axis)
	end
	seen = {
		model = model, pivot = pivot, axis = axis, at = os.clock(), keeps = math.max(2, 20 * (os.clock() - began)), loose = false, aside = 0, under = 0,
		short = nil, gap = 0,
	}
	if not ok then
		return seen
	elseif #tpl.strips == 0 then
		for _, r in tpl.repeats do
			seen.loose = seen.loose or (r.front + r.back > 4 and (r.isModel or r.hi - r.lo >= 3))
		end
		return seen
	end
	-- (road: the widest of what runs through; top: the highest of those that aren't much narrower, a road on its bed say; low: the lowest of all)
	local lo, hi, low, road = math.huge, -math.huge, math.huge, tpl.strips[1]
	for _, s in tpl.strips do
		lo, hi, low = math.min(lo, s.lo), math.max(hi, s.hi), math.min(low, 2 * s.y - s.top)
		road = if s.hi - s.lo > road.hi - road.lo then s else road
	end
	local top = road.top
	for _, s in tpl.strips do
		top = if (s.hi - s.lo) * 3 > road.hi - road.lo then math.max(top, s.top) else top
	end
	-- (whether something else runs through at that height, over most of its width: then no gap is seen)
	local function over(one: any): boolean
		for _, s in tpl.strips do
			if s ~= one and math.abs(s.top - one.top) <= 0.05 and math.min(s.hi, one.hi) - math.max(s.lo, one.lo) >= (one.hi - one.lo) / 2 then
				return true
			end
		end
		return false
	end
	-- (a single piece that's shorter than the rest runs along with it as it stands, with a gap after each)
	for _, s in tpl.strips do
		local piece = if s.row and #s.row == 1 then s.row[1] else nil
		local gap = if piece then tpl.length - (piece.to - piece.from) else 0
		if gap > 0.05 and s.hi - s.lo > tpl.halfWidth and not over(s) then
			seen.short, seen.gap = s.base.Name, gap
		end
	end
	for _, r in tpl.repeats do
		lo, hi = math.min(lo, r.lo), math.max(hi, r.hi)
		-- (as wide as a road, and it stops a little short of the end; what's much shorter, a hump, a crosswalk or a beam, lies across the road)
		local long, wide = r.front + r.back, r.hi - r.lo
		if not r.isModel and wide > tpl.halfWidth and r.spacing == tpl.length and tpl.length - long > 0.05 and 2 * long > tpl.length then
			if not over(r) then
				seen.short, seen.gap = r.base.Name, tpl.length - long
			end
		end
	end
	-- (in the middle of all of it, or of its road: either will do)
	local aside = math.min(math.abs(lo + hi), math.abs(road.lo + road.hi)) / 2
	seen.aside = if aside > math.max(1, 0.1 * (hi - lo)) then aside else 0
	seen.under = if top < -0.05 then -top elseif low > 0.5 then -low else 0
	-- (where it belongs: on the middle of the road's surface)
	seen.middle = if tpl.frame then tpl.frame * Vector3.new((road.lo + road.hi) / 2, top, 0) else nil
	return seen
end

-- Where the pivot of a model that's been studied is, if that's no good.
function TemplateCheck.pivot(it: any): string?
	local list = {}
	if it.aside > 0 then
		table.insert(list, string.format("%.1f studs beside its middle", it.aside))
	end
	if it.under ~= 0 then
		table.insert(list, string.format("%.1f studs %s its road", math.abs(it.under), if it.under > 0 then "above" else "under"))
	end
	return if #list > 0 then "The pivot is now " .. table.concat(list, " and ") .. "." else nil
end

-- What's wrong with a road made of a model that's been studied, and what cures it, in a sentence or two; nil: nothing that can be told.
function TemplateCheck.wrong(it: any): string?
	if it.loose then
		return "Nothing in your model is as long as all of it, so the road comes out in separate pieces: make the parts of its road that long."
	elseif it.short then
		return string.format("Your model leaves gaps: '%s' is %.1f studs shorter than the rest. Make it as long, or shorten what sticks out.", it.short, it.gap)
	end
	local off = TemplateCheck.pivot(it)
	return if off then off .. " Move it to the middle of the road's surface (Edit Pivot or Pivot, Studio's Model tab)." else nil
end

-- What's said once a model is taken for roads to be made of: one that will come out wrong, or that's a road Road Builder built; "": nothing. tpl (optional):
-- it, analyzed just now.
function TemplateCheck.said(model: any, tpl: any?): string
	if TemplateCheck.built(model) then
		return string.format(" '%s' is a road you've built: roads are made of that now. For another model, press Clear Custom Template, select it, and "
			.. "press Use Selected As Custom Template.", model.Name)
	end
	local why = TemplateCheck.wrong(TemplateCheck.study(model, tpl))
	return if why then " " .. why else ""
end

-- How a bridge made of `inst` would come out (looked at again as in study): lacks: a piece it has by one of its names (Pier, Tower, Abutment), if it
-- has none named Span: only that is built then; off: what's wrong with where its pivot is, in a sentence, and middle: where it belongs; legs: a part that
-- reaches far under its deck, if it has no piece named Pier: the usual piers are built as well then. Each nil where that's fine.
local crossed: any = {}
function TemplateCheck.bridge(inst: any): any
	local pivot = if inst:IsA("BasePart") then inst.CFrame else inst:GetPivot()
	if crossed.inst == inst and crossed.pivot == pivot and os.clock() - crossed.at < 2 then
		return crossed
	end
	crossed = { inst = inst, pivot = pivot, at = os.clock(), lacks = nil, off = nil }
	local span = if inst:IsA("BasePart") then inst else inst:FindFirstChild("Span")
	if not span then
		for _, name in { "Pier", "Tower", "Abutment" } do
			crossed.lacks = crossed.lacks or (if inst:FindFirstChild(name) then name else nil)
		end
		if crossed.lacks then
			return crossed
		end
	end
	-- (what runs along the bridge, by the whole model's pivot: as Bridges takes it)
	local model: any = Instance.new("Model")
	for _, c in if not span then inst:GetChildren() elseif span:IsA("BasePart") then { span } else span:GetChildren() do
		local copy = c:Clone()
		if copy then
			copy.Parent = model
		end
	end
	model.WorldPivot = pivot
	model.WorldPivot = wayOf(model)
	local ok, tpl = pcall(analyzeTemplate, model, "Z")
	if not ok or #tpl.strips == 0 then
		return crossed
	end
	local lo, hi, deck = math.huge, -math.huge, tpl.strips[1]
	for _, s in tpl.strips do
		lo, hi = math.min(lo, s.lo), math.max(hi, s.hi)
		deck = if s.hi - s.lo > deck.hi - deck.lo then s else deck
	end
	local top = deck.top
	for _, s in tpl.strips do
		top = if (s.hi - s.lo) * 3 > deck.hi - deck.lo then math.max(top, s.top) else top
	end
	local list = {}
	local aside = math.min(math.abs(lo + hi), math.abs(deck.lo + deck.hi)) / 2
	if aside > math.max(1, 0.1 * (hi - lo)) then
		table.insert(list, string.format("%.1f studs beside its middle", aside))
	end
	-- (the road lies on it, as thick as it's set: with its deck higher it comes up through that, much lower there's a gap)
	if top > 0.3 - S.Thickness or top < -S.Thickness - 2 then
		table.insert(list, string.format("%.1f studs %s its deck", math.abs(top), if top < 0 then "over" else "under"))
	end
	crossed.off = if #list > 0 then "The pivot is now " .. table.concat(list, " and ") .. "." else nil
	crossed.middle = if tpl.frame then tpl.frame * Vector3.new((deck.lo + deck.hi) / 2, top + S.Thickness, 0) else nil
	if tpl.frame and not inst:IsA("BasePart") and not inst:FindFirstChild("Pier") then
		local inv, bottom = tpl.frame:Inverse(), 2 * deck.y - deck.top
		for _, d in (span or inst):GetDescendants() do
			local a, b = Vector3.zero, Vector3.zero
			if d:IsA("BasePart") then
				a, b = bounds(inv * d.CFrame, d.Size)
			end
			crossed.legs = crossed.legs or (if a.Y < bottom - 10 and b.Z - a.Z < tpl.length / 2 then d.Name else nil)
		end
	end
	return crossed
end

-- Whether a car made of `model` would drive sideways: it's wider than long, as its pivot looks.
function TemplateCheck.sideways(model: any): boolean
	local inv = model:GetPivot():Inverse()
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local a, b = bounds(inv * d.CFrame, d.Size)
			lo, hi = lo:Min(a), hi:Max(b)
		end
	end
	return hi.X - lo.X > 1.15 * (hi.Z - lo.Z)
end

-- How a road's surface made of part `inst` would come out: turned: it's longer the other way than Mesh Length Axis says; standing: it's thinner to a
-- side than upward, so it's squashed.
function TemplateCheck.mesh(inst: any): any
	local size = inst.Size
	local long = if size.X > 1.05 * size.Z then "X" elseif size.Z > 1.05 * size.X then "Z" else S.MeshAxis
	return { turned = long ~= S.MeshAxis, standing = size.Y > math.min(size.X, size.Z) }
end

return TemplateCheck
