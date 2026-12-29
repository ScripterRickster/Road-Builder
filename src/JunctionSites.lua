--[[
	JunctionSites: The intersections of the roads there are, for what stands at them (traffic lights, stop and yield signs): every way in to
	one, where each of its lanes stops, which ways it may go, and where the edges of the pavement lie (see TrafficGraph.sites, which says what
	each has). all finds them, at the one that was clicked.
]]

local RoadData = require(script.Parent.RoadData)
local TrafficGraph = require(script.Parent.TrafficGraph)

local JunctionSites: any = {}

-- how far off its own height a click on one may be, and how far out past where its traffic stops
local LEVEL, PAST = 8, 6

-- Every intersection there is; ids (optional, { [id] = true }): those any of these roads meet at.
function JunctionSites.all(ids: any?): { any }
	return TrafficGraph.sites(RoadData.storedRoads(), RoadData.storedTracks(), ids)
end

-- The one of `sites` point q is in, or right by; nil: none.
function JunctionSites.at(sites: { any }, q: any): any
	local best: any, least = nil, math.huge
	for _, site in sites do
		local off = q - site.middle
		local far = Vector3.new(off.X, 0, off.Z).Magnitude
		if math.abs(off.Y) < LEVEL and far < site.reach + PAST and far < least then
			best, least = site, far
		end
	end
	return best
end

-- The number of the way straight across from way i of `site`, or nil.
function JunctionSites.across(site: any, i: number): number?
	for _, lane in site.ways[i].lanes do
		if lane.goes.Straight then
			return lane.goes.Straight
		end
	end
	-- (none come in there: whoever goes straight on out by it)
	for k, way in site.ways do
		for _, lane in way.lanes do
			if lane.goes.Straight == i then
				return k
			end
		end
	end
	return nil
end

return JunctionSites
